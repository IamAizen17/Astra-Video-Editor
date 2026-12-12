import CoreImage
import CoreGraphics

struct RenderGraph {
    typealias Operation = (CIImage, RenderContext) -> CIImage

    private enum Node {
        case operation(Operation)
        case package(PackageEffectNode)
        case astraPackage(AstraEffectInstance)
    }

    private(set) var nodeCount = 0
    private var nodes: [Node] = []

    mutating func append(_ operation: @escaping Operation) {
        nodes.append(.operation(operation))
        nodeCount += 1
    }

    mutating func appendPackageEffect(
        _ package: CompiledEffectPackage,
        overrides: [String: Double] = [:],
        typedOverrides: [String: EffectParameterValue] = [:],
        renderPlan: EffectPackageRenderPlan? = nil,
        resolvedInputs: EffectPackageResolvedInputs? = nil
    ) {
        appendPackageEffect(PackageEffectNode(
            package: package,
            parameterOverrides: overrides,
            typedParameterOverrides: typedOverrides,
            renderPlan: renderPlan,
            resolvedInputs: resolvedInputs
        ))
    }

    mutating func appendPackageEffect(_ effect: PackageEffectNode) {
        nodes.append(.package(effect))
        nodeCount += 1
    }

    mutating func appendAstraPackageEffect(_ effect: AstraEffectInstance) {
        nodes.append(.astraPackage(effect))
        nodeCount += 1
    }

    func execute(
        input: CIImage,
        context: RenderContext,
        requestedOutputBounds: CGRect? = nil
    ) throws -> CIImage {
        try executeThrowing(
            input: input,
            context: context,
            packageExecutor: nil,
            requestedOutputBounds: requestedOutputBounds
        )
    }

    func executeThrowing(
        input: CIImage,
        context: RenderContext,
        packageExecutor: MetalPackageEffectExecutor?,
        astraPackageExecutor: AstraMetalPackageEffectExecutor? = nil,
        requestedOutputBounds: CGRect? = nil
    ) throws -> CIImage {
        var output = input
        var index = 0
        while index < nodes.count {
            switch nodes[index] {
            case .operation(let operation):
                output = operation(output, context)
                index += 1
            case .astraPackage:
                guard let astraPackageExecutor else { throw MetalExecutionError.deviceUnavailable }
                var batch: [AstraEffectInstance] = []
                while index < nodes.count {
                    guard case .astraPackage(let effect) = nodes[index] else { break }
                    batch.append(effect)
                    index += 1
                }
                output = try astraPackageExecutor.apply(output, packages: batch, context: context, requestedOutputBounds: requestedOutputBounds)
            case .package:
                guard let packageExecutor else { throw MetalExecutionError.deviceUnavailable }
                var batch: [PackageEffectNode] = []
                while index < nodes.count {
                    guard case .package(let effect) = nodes[index] else { break }
                    batch.append(effect)
                    index += 1
                }
                output = try packageExecutor.apply(
                    output,
                    packages: batch,
                    context: context,
                    requestedOutputBounds: requestedOutputBounds
                )
            }
        }
        return output
    }

    func executeThrowingAsync(
        input: CIImage,
        context: RenderContext,
        packageExecutor: MetalPackageEffectExecutor,
        astraPackageExecutor: AstraMetalPackageEffectExecutor? = nil,
        requestedOutputBounds: CGRect? = nil
    ) async throws -> CIImage {
        var output = input
        var index = 0
        while index < nodes.count {
            switch nodes[index] {
            case .operation(let operation):
                output = operation(output, context)
                index += 1
            case .astraPackage:
                guard let astraPackageExecutor else { throw MetalExecutionError.deviceUnavailable }
                var batch: [AstraEffectInstance] = []
                while index < nodes.count {
                    guard case .astraPackage(let effect) = nodes[index] else { break }
                    batch.append(effect)
                    index += 1
                }
                output = try await astraPackageExecutor.applyAsync(output, packages: batch, context: context, requestedOutputBounds: requestedOutputBounds)
            case .package:
                var batch: [PackageEffectNode] = []
                while index < nodes.count {
                    guard case .package(let effect) = nodes[index] else { break }
                    batch.append(effect)
                    index += 1
                }
                output = try await packageExecutor.applyAsync(
                    output,
                    packages: batch,
                    context: context,
                    requestedOutputBounds: requestedOutputBounds
                )
            }
        }
        return output
    }
}

final class AstraRenderEngine {
    private let packageExecutor = MetalPackageEffectExecutor()
    private let astraPackageExecutor = AstraMetalPackageEffectExecutor()

    func render(
        input: CIImage,
        graph: RenderGraph,
        context: RenderContext,
        requestedOutputBounds: CGRect? = nil
    ) -> CGImage? {
        try? renderThrowing(
            input: input,
            graph: graph,
            context: context,
            requestedOutputBounds: requestedOutputBounds
        )
    }

    func renderImageThrowing(
        input: CIImage,
        graph: RenderGraph,
        context: RenderContext,
        requestedOutputBounds: CGRect? = nil
    ) async throws -> CIImage {
        try await graph.executeThrowingAsync(
            input: input,
            context: context,
            packageExecutor: packageExecutor,
            astraPackageExecutor: astraPackageExecutor,
            requestedOutputBounds: requestedOutputBounds
        )
    }

    func renderThrowing(
        input: CIImage,
        graph: RenderGraph,
        context: RenderContext,
        requestedOutputBounds: CGRect? = nil
    ) throws -> CGImage? {
        let output = try graph.executeThrowing(
            input: input,
            context: context,
            packageExecutor: packageExecutor,
            astraPackageExecutor: astraPackageExecutor,
            requestedOutputBounds: requestedOutputBounds
        )
        let extent = output.extent.integral
        guard !extent.isNull, !extent.isInfinite, extent.width > 0, extent.height > 0 else { return nil }
        return context.imageContext.createCGImage(output, from: extent)
    }
}
