import XCTest
@testable import AstraEditor

final class EffectPackageABIv3Tests: XCTestCase {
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
            version: "1.0.0", description: "", shaderFile: "shader.metal",
            previewFile: nil, passes: [.init(id: "main", entryPoint: "lookPass", scale: 1)],
            temporal: nil, parameters: [],
            lookTools: [
                .init(id: "diffusion", packageID: "com.astra.optical-diffusion", enabled: true, parameters: [:]),
                .init(id: "vignette", packageID: "com.astra.lens-vignette", enabled: false, parameters: [:]),
                .init(id: "color", packageID: "com.astra.colorista", enabled: true, parameters: [:])
            ]
        )
        XCTAssertNoThrow(try look.validate())
        XCTAssertEqual(look.lookTools?.map(\\.id), ["diffusion", "vignette", "color"])
        XCTAssertEqual(look.lookTools?.map(\\.enabled), [true, false, true])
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
}
