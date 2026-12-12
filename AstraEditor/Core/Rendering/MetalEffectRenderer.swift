import CoreImage
import CoreImage.CIFilterBuiltins
import Metal
import UIKit

final class MetalEffectRenderer {
    private let deviceManager: MetalDeviceManager
    private let renderEngine = AstraRenderEngine()
    private let packageService: EffectPackageService?
    private let packageCacheLock = NSLock()
    private var bundledEffectPackages: [String: AstraCompiledEffectPackage]?

    init(device: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        deviceManager = MetalDeviceManager(device: device)
        packageService = try? EffectPackageService(device: device)
    }

    var isGPUAvailable: Bool { deviceManager.isGPUAvailable }
    var pooledTextureBytes: Int { deviceManager.pooledTextureBytes }

    func updateMemoryBudget(maximumPooledBytes: Int) {
        deviceManager.updateMemoryBudget(maximumPooledBytes: maximumPooledBytes)
    }

    func releaseResources() {
        deviceManager.clearCaches()
        reloadBundledEffectPackages()
    }

    func reloadBundledEffectPackages() {
        packageCacheLock.lock()
        bundledEffectPackages = nil
        packageCacheLock.unlock()
    }

    func render(
        image: UIImage,
        effects: [TimelineEffect],
        packageEffects: [PackageEffectNode] = [],
        astraPackageEffects: [AstraEffectInstance] = [],
        atFrame: Int = 0,
        backend: RenderingBackend = .automatic,
        textureQuality: MetalTextureQuality = .preview
    ) -> UIImage? {
        try? renderThrowing(image: image, effects: effects, packageEffects: packageEffects, astraPackageEffects: astraPackageEffects, atFrame: atFrame, backend: backend, textureQuality: textureQuality)
    }

    func renderThrowing(
        image: UIImage,
        effects: [TimelineEffect],
        packageEffects: [PackageEffectNode] = [],
        astraPackageEffects: [AstraEffectInstance] = [],
        atFrame: Int = 0,
        backend: RenderingBackend = .automatic,
        textureQuality: MetalTextureQuality = .preview,
        requestedOutputBounds: CGRect? = nil
    ) throws -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        let context = try deviceManager.makeRenderContext(backend: backend, textureQuality: textureQuality)
        let graph = try makeGraph(effects: effects, packageEffects: packageEffects, astraPackageEffects: astraPackageEffects, context: context, atFrame: atFrame)
        guard let rendered = try renderEngine.renderThrowing(
            input: CIImage(cgImage: cgImage),
            graph: graph,
            context: context,
            requestedOutputBounds: requestedOutputBounds
        ) else { return nil }
        return UIImage(cgImage: rendered, scale: image.scale, orientation: image.imageOrientation)
    }

    func renderImageThrowing(
        image: CIImage,
        effects: [TimelineEffect],
        packageEffects: [PackageEffectNode] = [],
        astraPackageEffects: [AstraEffectInstance] = [],
        atFrame: Int = 0,
        backend: RenderingBackend = .automatic,
        textureQuality: MetalTextureQuality = .preview,
        requestedOutputBounds: CGRect? = nil
    ) async throws -> CIImage {
        let context = try deviceManager.makeRenderContext(backend: backend, textureQuality: textureQuality)
        let graph = try makeGraph(effects: effects, packageEffects: packageEffects, astraPackageEffects: astraPackageEffects, context: context, atFrame: atFrame)
        return try await renderEngine.renderImageThrowing(
            input: image,
            graph: graph,
            context: context,
            requestedOutputBounds: requestedOutputBounds
        )
    }

    private func makeGraph(
        effects: [TimelineEffect],
        packageEffects: [PackageEffectNode],
        astraPackageEffects: [AstraEffectInstance] = [],
        context: RenderContext,
        atFrame: Int
    ) throws -> RenderGraph {
        let useMetalPackages = context.backend != .cpu && deviceManager.isGPUAvailable
        var graph = RenderGraph()
        if useMetalPackages {
            let enabledEffects = effects.filter(\.isEnabled)
            if !enabledEffects.isEmpty {
                let packages = try builtInEffectPackages()
                for effect in enabledEffects {
                    let packageID = effect.kind.builtInPackageID.replacingOccurrences(of: "com.aether.", with: "com.astra.")
                    guard let package = packages[packageID] else {
                        NSLog("Astra skipped unavailable built-in effect package %@", packageID)
                        continue
                    }
                    var typedOverrides = normalizedAstraParameters(for: effect, manifest: package.manifest, atFrame: atFrame)
                    if effect.kind == .radialBlur {
                        typedOverrides["type"] = .enumeration("zoom")
                    }
                    graph.appendAstraPackageEffect(
                        AstraEffectInstance(
                            package: package,
                            parameterOverrides: typedOverrides,
                            frame: atFrame
                        )
                    )
                }
            }
        } else {
            if !packageEffects.isEmpty {
                NSLog("Astra skipped \(packageEffects.count) custom package effect(s) because the Metal backend is unavailable.")
            }
            appendLegacyCoreImageEffects(effects, atFrame: atFrame, to: &graph)
        }
        if useMetalPackages {
            for packageEffect in packageEffects {
                graph.appendPackageEffect(packageEffect)
            }
            for packageEffect in astraPackageEffects {
                graph.appendAstraPackageEffect(packageEffect)
            }
        }
        return graph
    }

    private func builtInEffectPackages() throws -> [String: AstraCompiledEffectPackage] {
        packageCacheLock.lock()
        let cached = bundledEffectPackages
        packageCacheLock.unlock()
        if let cached { return cached }

        guard let packageService else {
            throw EffectPackageError.fileOperation("Bundled effect storage is unavailable.")
        }
        let legacyPackages = try packageService.bundledPackages()
            .filter { $0.manifest.id.hasPrefix("com.aether.builtin.") }
        var packages: [String: AstraCompiledEffectPackage] = [:]
        for legacy in legacyPackages {
            do {
                let package = try AstraEffectLegacyMigrator.compile(legacy)
                guard packages[package.manifest.id] == nil else {
                    NSLog("Astra ignored duplicate migrated effect identifier %@", package.manifest.id)
                    continue
                }
                packages[package.manifest.id] = package
            } catch {
                NSLog("Astra skipped effect %@ during ABI v1 migration: %@", legacy.manifest.name, error.localizedDescription)
            }
        }

        packageCacheLock.lock()
        if bundledEffectPackages == nil { bundledEffectPackages = packages }
        let result = bundledEffectPackages ?? packages
        packageCacheLock.unlock()
        return result
    }

    private func normalizedAstraParameters(
        for effect: TimelineEffect,
        manifest: AstraEffectPackageManifest,
        atFrame frame: Int
    ) -> [String: AstraEffectParameterValue] {
        let animated = effect.evaluatedParameters(atFrame: frame)
        var result: [String: AstraEffectParameterValue] = [:]
        for definition in AstraEffectParameterPacker.flatten(manifest.parameters) {
            guard let number = animated[definition.key], number.isFinite else { continue }
            let bounded = min(max(number, definition.minimum ?? -Double.greatestFiniteMagnitude),
                              definition.maximum ?? Double.greatestFiniteMagnitude)
            switch definition.type {
            case .float: result[definition.key] = .float(bounded)
            case .angle: result[definition.key] = .angle(bounded)
            case .integer: result[definition.key] = .integer(Int(bounded.rounded()))
            case .boolean: result[definition.key] = .boolean(bounded >= 0.5)
            default: break
            }
        }
        return result
    }

    private func appendLegacyCoreImageEffects(_ effects: [TimelineEffect], atFrame frame: Int, to graph: inout RenderGraph) {
        for sourceEffect in effects where sourceEffect.isEnabled {
            var effect = sourceEffect
            effect.parameters = effect.evaluatedParameters(atFrame: frame)
            graph.append { input, _ in
                switch effect.kind {
                case .radialBlur:
                    let filter = CIFilter.zoomBlur()
                    filter.inputImage = input
                    filter.amount = Float(min(max(effect.parameters["radius"] ?? 18, 0), 100))
                    filter.center = CGPoint(x: input.extent.midX, y: input.extent.midY)
                    return filter.outputImage?.cropped(to: input.extent) ?? input
                case .gaussianBlur:
                    let filter = CIFilter.gaussianBlur()
                    filter.inputImage = input
                    filter.radius = Float(min(max(effect.parameters["radius"] ?? 8, 0), 80))
                    return filter.outputImage?.cropped(to: input.extent) ?? input
                case .brightnessContrast:
                    let filter = CIFilter.colorControls()
                    filter.inputImage = input
                    filter.brightness = Float(min(max(effect.parameters["brightness"] ?? 0, -1), 1))
                    filter.contrast = Float(min(max(effect.parameters["contrast"] ?? 1, 0), 3))
                    return filter.outputImage?.cropped(to: input.extent) ?? input
                case .saturation:
                    let filter = CIFilter.colorControls()
                    filter.inputImage = input
                    filter.saturation = Float(min(max(effect.parameters["saturation"] ?? 1, 0), 2))
                    return filter.outputImage?.cropped(to: input.extent) ?? input
                case .vignette:
                    let filter = CIFilter.vignette()
                    filter.inputImage = input
                    filter.intensity = Float(min(max(effect.parameters["intensity"] ?? 0.7, 0), 2))
                    filter.radius = Float(min(max(effect.parameters["radius"] ?? 1.2, 0), 3))
                    return filter.outputImage?.cropped(to: input.extent) ?? input
                case .hueShift:
                    let filter = CIFilter.hueAdjust()
                    filter.inputImage = input
                    filter.angle = Float((effect.parameters["angle"] ?? 0) * .pi / 180)
                    return filter.outputImage?.cropped(to: input.extent) ?? input
                case .colorInvert:
                    let filter = CIFilter.colorInvert()
                    filter.inputImage = input
                    return filter.outputImage?.cropped(to: input.extent) ?? input
                }
            }
        }
    }
}
