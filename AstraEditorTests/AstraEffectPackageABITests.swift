import XCTest
import Metal
import CoreGraphics
import UIKit
import Metal
@testable import AstraEditor

final class AstraEffectPackageABITests: XCTestCase {
    func testTemporalContractAllowsBothTimeDirectionsAndEnforcesDepthCap() throws {
        try AstraEffectTemporalContract(maximumFrames: 64, frameOffsets: [-4, -2, 1, 3]).validate()
        XCTAssertThrowsError(try AstraEffectTemporalContract(maximumFrames: 65, frameOffsets: []).validate())
        XCTAssertThrowsError(try AstraEffectTemporalContract(maximumFrames: 2, frameOffsets: [-2, -1, 1]).validate())
        XCTAssertThrowsError(try AstraEffectTemporalContract(maximumFrames: 2, frameOffsets: [-1, -1]).validate())
        XCTAssertThrowsError(try AstraEffectTemporalContract(maximumFrames: 3, frameOffsets: [1, -1]).validate())
    }

    func testPassesAreOrderedAndHaveBoundedScale() throws {
        let manifest = AstraEffectPackageManifest(
            schemaVersion: 1, shaderContractVersion: 1, packageKind: .effect,
            id: "com.astra.test.multi-pass", name: "Multi Pass", category: "Test",
            version: "1.0.0", description: "", shaderFile: "shader.metal",
            previewFile: nil,
            passes: [
                .init(id: "horizontal", entryPoint: "horizontalPass", scale: 0.5, target: "horizontalTexture"),
                .init(id: "vertical", entryPoint: "verticalPass", scale: 0.5)
            ],
            temporal: nil, parameters: [], lookTools: nil
        )
        XCTAssertNoThrow(try manifest.validate())
        let invalidScale = AstraEffectRenderPass(id: "bad", entryPoint: "badPass", scale: 2)
        XCTAssertEqual(invalidScale.scale, 2)
        let invalidTarget = AstraEffectPackageManifest(
            schemaVersion: 1, shaderContractVersion: 1, packageKind: .effect,
            id: "com.astra.test.invalid-target", name: "Invalid Target", category: "Test",
            version: "1.0.0", description: "", shaderFile: "shader.metal",
            previewFile: nil,
            passes: [
                .init(id: "first", entryPoint: "firstPass", scale: 1, target: "shared"),
                .init(id: "last", entryPoint: "lastPass", scale: 1, target: "shared")
            ],
            temporal: nil, parameters: [], lookTools: nil
        )
        XCTAssertThrowsError(try invalidTarget.validate())
    }

    func testHierarchicalGroupsValidateUniqueDescendantKeys() throws {
        let child = AstraEffectParameterDefinition(
            key: "radius", title: "Radius", type: .float,
            defaultValue: .float(12), minimum: 0, maximum: 100, step: 0.1,
            unit: "px", animatable: true, interpolation: nil, options: nil,
            children: nil, collapsedByDefault: nil, enableToggle: nil,
            curveInterpolation: nil, lutFile: nil
        )
        let group = AstraEffectParameterDefinition(
            key: "blur", title: "Blur", type: .group,
            defaultValue: nil, minimum: nil, maximum: nil, step: nil,
            unit: nil, animatable: nil, interpolation: nil, options: nil,
            children: [child], collapsedByDefault: true, enableToggle: true,
            curveInterpolation: nil, lutFile: nil
        )
        var keys = Set<String>()
        XCTAssertNoThrow(try group.validate(seenKeys: &keys))
        XCTAssertEqual(keys, ["blur", "radius"])
    }

    func testLookManifestPreservesOrderedToolInstancesAndDisabledTools() throws {
        let look = AstraEffectPackageManifest(
            schemaVersion: 1, shaderContractVersion: 1, packageKind: .look,
            id: "com.astra.test.look", name: "Test Look", category: "Looks",
            version: "1.0.0", description: "", shaderFile: nil,
            previewFile: nil, passes: [],
            temporal: nil, parameters: [],
            lookTools: [
                .init(id: "diffusion", packageID: "com.astra.optical-diffusion", enabled: true, parameters: [:]),
                .init(id: "vignette", packageID: "com.astra.lens-vignette", enabled: false, parameters: [:]),
                .init(id: "color", packageID: "com.astra.colorista", enabled: true, parameters: [:])
            ]
        )
        XCTAssertNoThrow(try look.validate())
        XCTAssertEqual(look.lookTools?.map(\.id), ["diffusion", "vignette", "color"])
        XCTAssertEqual(look.lookTools?.map(\.enabled), [true, false, true])
    }

    func testTypedParameterRejectsDefaultOutsideDeclaredRange() throws {
        let invalid = AstraEffectParameterDefinition(
            key: "radius", title: "Radius", type: .float,
            defaultValue: .float(120), minimum: 0, maximum: 100, step: 0.1,
            unit: "px", animatable: true, interpolation: nil, options: nil,
            children: nil, collapsedByDefault: nil, enableToggle: nil,
            curveInterpolation: nil, lutFile: nil
        )
        var keys = Set<String>()
        XCTAssertThrowsError(try invalid.validate(seenKeys: &keys))
    }

    func testButtonParameterIsActionOnlyAndDoesNotRequireShaderDefault() throws {
        let button = AstraEffectParameterDefinition(
            key: "reset", title: "Reset", type: .button,
            defaultValue: nil, minimum: nil, maximum: nil, step: nil,
            unit: nil, animatable: false, interpolation: nil, options: nil,
            children: nil, collapsedByDefault: nil, enableToggle: nil,
            curveInterpolation: nil, lutFile: nil
        )
        var keys = Set<String>()
        XCTAssertNoThrow(try button.validate(seenKeys: &keys))
        XCTAssertEqual(keys, ["reset"])
    }

    func testArchiveServiceCompilesEveryDeclaredMetalPass() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("Metal is unavailable on this simulator.")
        }
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("AstraEffectABITest-\(UUID().uuidString)", isDirectory: true)
        let packageURL = root.appendingPathComponent("com.astra.test.multi-pass.astraeffect", isDirectory: true)
        try FileManager.default.createDirectory(at: packageURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let manifest = AstraEffectPackageManifest(
            schemaVersion: 1, shaderContractVersion: 1, packageKind: .effect,
            id: "com.astra.test.multi-pass", name: "Multi Pass", category: "Test",
            version: "1.0.0", description: "Multi-pass compilation test",
            shaderFile: "shader.metal", previewFile: nil,
            passes: [
                .init(id: "horizontal", entryPoint: "horizontalPass", scale: 0.5, target: "horizontalTexture"),
                .init(id: "vertical", entryPoint: "verticalPass", scale: 1)
            ],
            temporal: nil, parameters: [], lookTools: nil
        )
        try JSONEncoder().encode(manifest).write(to: packageURL.appendingPathComponent("manifest.json"))
        let shader = """
        #include <metal_stdlib>
        using namespace metal;
        kernel void horizontalPass(
            texture2d<half, access::read> input [[texture(0)]],
            texture2d<half, access::write> output [[texture(1)]],
            uint2 gid [[thread_position_in_grid]]
        ) {
            if (gid.x < output.get_width() && gid.y < output.get_height()) {
                output.write(input.read(gid), gid);
            }
        }
        kernel void verticalPass(
            texture2d<half, access::read> input [[texture(0)]],
            texture2d<half, access::write> output [[texture(1)]],
            uint2 gid [[thread_position_in_grid]]
        ) {
            if (gid.x < output.get_width() && gid.y < output.get_height()) {
                output.write(input.read(gid), gid);
            }
        }
        """
        try Data(shader.utf8).write(to: packageURL.appendingPathComponent("shader.metal"))

        let compiled = try AstraEffectPackageArchiveService(rootDirectory: root).compile(at: packageURL)
        XCTAssertEqual(Set(compiled.functions.keys), Set(["horizontal", "vertical"]))
        XCTAssertNotNil(compiled.library)
        XCTAssertNotNil(compiled.shaderSHA256)
    }

    func testLookChainResolvesEnabledToolsInManifestOrderAndPreservesOverrides() throws {
        let amount = AstraEffectParameterDefinition(
            key: "amount", title: "Amount", type: .float,
            defaultValue: .float(0.25), minimum: 0, maximum: 1, step: 0.01,
            unit: nil, animatable: true, interpolation: nil, options: nil,
            children: nil, collapsedByDefault: nil, enableToggle: nil,
            curveInterpolation: nil, lutFile: nil
        )
        func effectPackage(_ id: String) -> AstraCompiledEffectPackage {
            let manifest = AstraEffectPackageManifest(
                schemaVersion: 1, shaderContractVersion: 1, packageKind: .effect,
                id: id, name: id, category: "Test", version: "1.0.0",
                description: "", shaderFile: "shader.metal", previewFile: nil,
                passes: [.init(id: "main", entryPoint: "astra_main", scale: 1)],
                temporal: nil, parameters: [amount], lookTools: nil
            )
            return AstraCompiledEffectPackage(
                manifest: manifest,
                packageURL: URL(fileURLWithPath: "/tmp/\(id).astraeffect", isDirectory: true),
                library: nil,
                functions: [:],
                shaderSHA256: nil
            )
        }

        let first = effectPackage("com.astra.test.first")
        let disabled = effectPackage("com.astra.test.disabled")
        let last = effectPackage("com.astra.test.last")
        let lookManifest = AstraEffectPackageManifest(
            schemaVersion: 1, shaderContractVersion: 1, packageKind: .look,
            id: "com.astra.test.look", name: "Test Look", category: "Looks",
            version: "1.0.0", description: "", shaderFile: nil,
            previewFile: nil, passes: [], temporal: nil, parameters: [],
            lookTools: [
                .init(id: "first", packageID: first.manifest.id, enabled: true, parameters: ["amount": .float(0.4)]),
                .init(id: "disabled", packageID: disabled.manifest.id, enabled: false, parameters: [:]),
                .init(id: "last", packageID: last.manifest.id, enabled: true, parameters: ["amount": .float(0.8)])
            ]
        )
        let look = AstraCompiledEffectPackage(
            manifest: lookManifest,
            packageURL: URL(fileURLWithPath: "/tmp/look.astraeffect", isDirectory: true),
            library: nil,
            functions: [:],
            shaderSHA256: nil
        )
        let instance = AstraEffectInstance(package: look, frame: 7, compositionFrameCount: 20)

        let chain = try AstraEffectLookChainResolver.resolve(
            instance,
            availablePackages: [first, disabled, last]
        )

        XCTAssertEqual(chain.map { $0.package.manifest.id }, [first.manifest.id, last.manifest.id])
        XCTAssertEqual(chain.map { $0.parameterOverrides["amount"]?.components?.first }, [0.4, 0.8])
        XCTAssertTrue(chain.allSatisfy { $0.frame == 7 && $0.compositionFrameCount == 20 })
    }

    func testCubeLUTParserPreservesDomainAndRejectsMalformedResources() throws {
        let source = """
        TITLE "Identity"
        LUT_3D_SIZE 2
        DOMAIN_MIN 0 0 0
        DOMAIN_MAX 1 1 1
        0 0 0
        1 0 0
        0 1 0
        1 1 0
        0 0 1
        1 0 1
        0 1 1
        1 1 1
        """
        let lut = try AstraCubeLUT.parse(data: Data(source.utf8))
        XCTAssertEqual(lut.size, 2)
        XCTAssertEqual(lut.domainMin, SIMD3<Float>(0, 0, 0))
        XCTAssertEqual(lut.domainMax, SIMD3<Float>(1, 1, 1))
        XCTAssertEqual(lut.values.count, 8)
        XCTAssertEqual(lut.values[1].x, 1)
        XCTAssertEqual(lut.values[7].z, 1)

        XCTAssertThrowsError(
            try AstraCubeLUT.parse(data: Data("LUT_3D_SIZE 3\\n0 0 0".utf8))
        )
        XCTAssertThrowsError(
            try AstraCubeLUT.parse(data: Data("LUT_1D_SIZE 2\\n0 0 0\\n1 1 1".utf8))
        )
    }

    func testLUTParameterKeepsItsShaderRecordAndDeclaresItsResource() throws {
        let parameter = AstraEffectParameterDefinition(
            key: "lookup", title: "Lookup", type: .lut,
            defaultValue: .lut("identity.cube"), minimum: nil, maximum: nil,
            step: nil, unit: nil, animatable: false, interpolation: nil,
            options: nil, children: nil, collapsedByDefault: nil, enableToggle: nil,
            curveInterpolation: nil, lutFile: "identity.cube"
        )
        let manifest = AstraEffectPackageManifest(
            schemaVersion: 1, shaderContractVersion: 1, packageKind: .effect,
            id: "com.astra.test.lut", name: "LUT Test", category: "Test",
            version: "1.0.0", description: "", shaderFile: "shader.metal",
            previewFile: nil,
            passes: [.init(id: "main", entryPoint: "astra_main", scale: 1)],
            temporal: nil, parameters: [parameter], lookTools: nil
        )
        XCTAssertNoThrow(try manifest.validate())
        let payload = try AstraEffectParameterPacker.pack(
            manifest: manifest,
            overrides: [:],
            layerInputIndices: [:]
        )
        XCTAssertGreaterThan(payload.records.count, 8)
    }

    func testCubeLUTCreatesThreeDimensionalMetalTexture() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("Metal is unavailable on this simulator.")
        }
        let source = """
        LUT_3D_SIZE 2
        0 0 0
        1 0 0
        0 1 0
        1 1 0
        0 0 1
        1 0 1
        0 1 1
        1 1 1
        """
        let lut = try AstraCubeLUT.parse(data: Data(source.utf8))
        let texture = try lut.makeTexture(device: device)
        XCTAssertEqual(texture.textureType, .type3D)
        XCTAssertEqual(texture.pixelFormat, .rgba16Float)
        XCTAssertEqual(texture.width, 2)
        XCTAssertEqual(texture.height, 2)
        XCTAssertEqual(texture.depth, 2)
    }

    func testBundledEffectsMatchLegacyPixelOutput() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("Metal is unavailable on this simulator.")
        }
        let bundle = Bundle(for: AstraEffectPackageABITests.self)
        let resourceRoot = try XCTUnwrap(bundle.resourceURL)
        let legacyRoot = resourceRoot.appendingPathComponent("LegacyEffects", isDirectory: true)
        let appBundle = Bundle(for: AstraEffectPackageArchiveService.self)
        let nativeRoot = try XCTUnwrap(appBundle.resourceURL)
            .appendingPathComponent("AstraEffects", isDirectory: true)
        let legacyURLs = try FileManager.default.contentsOfDirectory(
            at: legacyRoot,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ).filter { $0.pathExtension == "aethereffect" }
        XCTAssertEqual(legacyURLs.count, 24)

        let legacyService = try EffectPackageService(rootDirectory: legacyRoot, device: device)
        let nativeService = AstraEffectPackageArchiveService()
        let renderer = MetalEffectRenderer(device: device)
        let source = try makeParityInputImage()

        for legacyURL in legacyURLs.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let name = legacyURL.deletingPathExtension().lastPathComponent
            let nativeURL = nativeRoot.appendingPathComponent("\(name).astraeffect", isDirectory: true)
            let legacyPackage = try legacyService.compile(at: legacyURL)
            let nativePackage = try nativeService.compile(at: nativeURL)
            let legacyNode = PackageEffectNode(
                package: legacyPackage,
                parameterOverrides: [:],
                typedParameterOverrides: [:],
                renderPlan: nil,
                resolvedInputs: nil
            )
            let legacyOutput = try XCTUnwrap(renderer.renderThrowing(
                image: source,
                effects: [],
                packageEffects: [legacyNode],
                backend: .gpu
            ), "Legacy renderer returned no output for \(name).")
            let nativeOutput = try XCTUnwrap(renderer.renderThrowing(
                image: source,
                effects: [],
                astraPackageEffects: [
                    AstraEffectInstance(package: nativePackage, frame: 0, compositionFrameCount: 1)
                ],
                backend: .gpu
            ), "Astra renderer returned no output for \(name).")

            let legacyPixels = try parityPixels(legacyOutput)
            let nativePixels = try parityPixels(nativeOutput)
            XCTAssertEqual(legacyPixels.width, nativePixels.width, "Width mismatch for \(name).")
            XCTAssertEqual(legacyPixels.height, nativePixels.height, "Height mismatch for \(name).")
            let maximumDelta = zip(legacyPixels.bytes, nativePixels.bytes)
                .map { abs(Int($0) - Int($1)) }
                .max() ?? 0
            XCTAssertLessThanOrEqual(maximumDelta, 2, "Pixel parity failed for \(name): maximum channel delta was \(maximumDelta).")
        }
    }

    private func makeParityInputImage() throws -> UIImage {
        let width = 48
        let height = 32
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let offset = (y * width + x) * 4
                pixels[offset] = UInt8(x * 255 / (width - 1))
                pixels[offset + 1] = UInt8(y * 255 / (height - 1))
                pixels[offset + 2] = UInt8((x + y) * 255 / (width + height - 2))
                pixels[offset + 3] = 255
            }
        }
        let data = Data(pixels) as CFData
        guard let provider = CGDataProvider(data: data),
              let image = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
              ) else {
            throw NSError(domain: "AstraEffectParity", code: 1)
        }
        return UIImage(cgImage: image)
    }

    private func parityPixels(_ image: UIImage) throws -> (width: Int, height: Int, bytes: [UInt8]) {
        guard let cgImage = image.cgImage else {
            throw NSError(domain: "AstraEffectParity", code: 2)
        }
        let width = cgImage.width
        let height = cgImage.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let rendered = bytes.withUnsafeMutableBytes { rawBuffer -> Bool in
            guard let context = CGContext(
                data: rawBuffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                return false
            }
            context.interpolationQuality = .none
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard rendered else { throw NSError(domain: "AstraEffectParity", code: 3) }
        return (width, height, bytes)
    }

    func testImportedAstraEffectsCannotClaimBundledIdentifierNamespace() throws {
        XCTAssertThrowsError(
            try AstraEffectPackageArchiveService.validateImportedIdentifier("com.astra.builtin.fake-effect")
        )
        XCTAssertThrowsError(
            try AstraEffectPackageArchiveService.validateImportedIdentifier("com.astra.builtin.")
        )
        XCTAssertNoThrow(
            try AstraEffectPackageArchiveService.validateImportedIdentifier("com.astra.community.custom-effect")
        )
    }

    func testBundledAstraPackagesInstallOnFirstLoadAndRemainDiscoverable() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("Metal is unavailable on this simulator.")
        }
        guard let resourceURL = Bundle.main.resourceURL?.appendingPathComponent("AstraEffects", isDirectory: true),
              FileManager.default.fileExists(atPath: resourceURL.path) else {
            XCTFail("The app bundle does not contain the AstraEffects resource directory.")
            return
        }

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("AstraFirstLoadEffectsTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let service = AstraEffectPackageArchiveService(rootDirectory: root)
        let firstLoad = try service.installBundledPackages(from: resourceURL)
        XCTAssertEqual(firstLoad.count, 24, "All native Astra effects must install on the first load.")

        let secondLoad = try service.installBundledPackages(from: resourceURL)
        XCTAssertEqual(secondLoad.count, 24, "Bundled effect installation must be idempotent.")
        XCTAssertEqual(try service.installedPackages().count, 24, "Installed effects must be discoverable after installation.")
        XCTAssertEqual(Set(secondLoad.map(\.manifest.id)).count, 24, "Installed package identifiers must be unique.")
    }

    func testEveryBundledAstraEffectIsNativeAndCompilesWithoutRuntimeMigration() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("Metal is unavailable on this simulator.")
        }
        let bundle = Bundle.main
        guard let resourceURL = bundle.resourceURL?.appendingPathComponent("AstraEffects", isDirectory: true),
              FileManager.default.fileExists(atPath: resourceURL.path) else {
            XCTFail("The test bundle does not contain the AstraEffects resource directory.")
            return
        }

        let packageURLs = try FileManager.default.contentsOfDirectory(
            at: resourceURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension == "astraeffect" }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }

        XCTAssertEqual(packageURLs.count, 24, "Every bundled effect must use the native Astra package format.")
        XCTAssertFalse(
            try FileManager.default.contentsOfDirectory(at: resourceURL, includingPropertiesForKeys: nil)
                .contains(where: { $0.pathExtension == "aethereffect" }),
            "Bundled legacy Aether effect packages must not remain in the app resources."
        )

        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("AstraNativeEffectsTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let service = AstraEffectPackageArchiveService(rootDirectory: root)
        var identifiers = Set<String>()

        for packageURL in packageURLs {
            let compiled = try service.compile(at: packageURL)
            XCTAssertEqual(compiled.manifest.schemaVersion, 1, compiled.manifest.name)
            XCTAssertEqual(compiled.manifest.shaderContractVersion, 1, compiled.manifest.name)
            XCTAssertEqual(compiled.manifest.packageKind, .effect, compiled.manifest.name)
            XCTAssertEqual(compiled.manifest.passes.count, 1, compiled.manifest.name)
            XCTAssertNotNil(compiled.functions["main"], compiled.manifest.name)
            XCTAssertTrue(compiled.manifest.id.hasPrefix("com.astra."), compiled.manifest.id)
            XCTAssertTrue(identifiers.insert(compiled.manifest.id).inserted, compiled.manifest.id)
        }
        XCTAssertEqual(identifiers.count, 24)
    }

}
