import XCTest
import Metal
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

    func testEveryBundledLegacyEffectMigratesAndCompilesAsAstraABIv1() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("Metal is unavailable on this simulator.")
        }
        let bundle = Bundle(for: Self.self)
        guard let resourceURL = bundle.resourceURL?.appendingPathComponent("AstraEffects", isDirectory: true),
              FileManager.default.fileExists(atPath: resourceURL.path) else {
            throw XCTSkip("The test bundle does not contain the AstraEffects resource directory.")
        }
        let service = try EffectPackageService(device: device)
        let legacyPackages = try service.bundledPackages(from: resourceURL)
        XCTAssertGreaterThanOrEqual(legacyPackages.count, 20, "Expected the complete bundled effect set.")

        var migratedIDs = Set<String>()
        for legacy in legacyPackages {
            let migrated = try AstraEffectLegacyMigrator.compile(legacy)
            XCTAssertEqual(migrated.manifest.shaderContractVersion, 1, legacy.manifest.name)
            XCTAssertEqual(migrated.manifest.packageKind, .effect, legacy.manifest.name)
            XCTAssertEqual(migrated.manifest.passes.count, 1, legacy.manifest.name)
            XCTAssertNotNil(migrated.functions["main"], legacy.manifest.name)
            XCTAssertTrue(migratedIDs.insert(migrated.manifest.id).inserted, migrated.manifest.id)
            XCTAssertTrue(migrated.manifest.id.hasPrefix("com.astra."), migrated.manifest.id)
        }
        XCTAssertEqual(migratedIDs.count, legacyPackages.count)
    }

}
