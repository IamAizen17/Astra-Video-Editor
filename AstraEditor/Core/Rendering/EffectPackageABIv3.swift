import Foundation

enum AstraEffectPackageKind: String, Codable {
    case effect
    case look
}

enum AstraEffectParameterKind: String, Codable {
    case float, integer, boolean, angle, color, point, point3D
    case enumeration, path, layer, group, button
    case gradientCurve, lut, qualifier, channelSelector
}

enum AstraEffectCurveInterpolation: String, Codable {
    case linear
    case smooth
}

struct AstraEffectRenderPass: Codable, Equatable, Identifiable {
    let id: String
    let entryPoint: String
    let scale: Double
    let target: String?

    init(id: String, entryPoint: String, scale: Double, target: String? = nil) {
        self.id = id
        self.entryPoint = entryPoint
        self.scale = scale
        self.target = target
    }

    var isFullResolution: Bool { scale == 1 }
}

struct AstraEffectTemporalContract: Codable, Equatable {
    static let maximumArrayDepth = 64

    let maximumFrames: Int
    let frameOffsets: [Int]?

    func validate() throws {
        guard (0...Self.maximumArrayDepth).contains(maximumFrames) else {
            throw EffectPackageError.invalidPackage("Temporal array depth must be between 0 and 64.")
        }
        if let frameOffsets {
            guard frameOffsets.count <= maximumFrames,
                  frameOffsets.allSatisfy({ $0 != 0 }),
                  frameOffsets == frameOffsets.sorted(),
                  Set(frameOffsets).count == frameOffsets.count else {
                throw EffectPackageError.invalidPackage("Temporal offsets must be unique, non-zero and within the declared array depth.")
            }
        }
    }
}

struct AstraEffectCurvePoint: Codable, Equatable {
    let position: Double
    let value: Double
}

struct AstraEffectParameterDefinition: Codable, Equatable, Identifiable {
    let key: String
    let title: String
    let type: AstraEffectParameterKind
    let defaultValue: EffectParameterValue?
    let minimum: Double?
    let maximum: Double?
    let step: Double?
    let unit: String?
    let animatable: Bool?
    let interpolation: TimelineInterpolation?
    let options: [EffectPackageOption]?
    let children: [AstraEffectParameterDefinition]?
    let collapsedByDefault: Bool?
    let enableToggle: Bool?
    let curveInterpolation: AstraEffectCurveInterpolation?
    let lutFile: String?

    var id: String { key }
    var isContainer: Bool { type == .group }

    func validate(depth: Int = 0, seenKeys: inout Set<String>) throws {
        guard depth <= 8,
              key.range(of: "^[A-Za-z][A-Za-z0-9_]{0,63}$", options: .regularExpression) != nil,
              seenKeys.insert(key).inserted,
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              title.count <= 80 else {
            throw EffectPackageError.invalidPackage("Effect parameter identity, nesting depth or title is invalid.")
        }

        if type == .button {
            guard defaultValue == nil, children == nil, minimum == nil, maximum == nil, step == nil,
                  options == nil, curveInterpolation == nil, lutFile == nil else {
                throw EffectPackageError.invalidPackage("A button is an action control and cannot declare a shader value or child parameters.")
            }
            return
        }

        if type == .group {
            guard defaultValue == nil, let children, !children.isEmpty, children.count <= 128,
                  minimum == nil, maximum == nil, step == nil, options == nil, curveInterpolation == nil, lutFile == nil else {
                throw EffectPackageError.invalidPackage("A group must contain 1 to 128 child parameter definitions and no shader value.")
            }
            for child in children {
                try child.validate(depth: depth + 1, seenKeys: &seenKeys)
            }
            return
        }

        guard children == nil, let defaultValue else {
            throw EffectPackageError.invalidPackage("Non-group parameters cannot contain children and require a typed default.")
        }
        if let minimum, let maximum {
            guard minimum.isFinite, maximum.isFinite, minimum < maximum,
                  let step, step.isFinite, step > 0 else {
                throw EffectPackageError.invalidPackage("Parameter numeric bounds are invalid.")
            }
        } else if minimum != nil || maximum != nil || step != nil {
            throw EffectPackageError.invalidPackage("Parameter numeric bounds must be declared together.")
        }

        if let minimum, let maximum {
            let scalar: Double?
            switch type {
            case .float, .angle:
                scalar = defaultValue.components?.first
            case .integer:
                scalar = defaultValue.integer.map(Double.init)
            default:
                scalar = nil
            }
            if let scalar {
                guard scalar.isFinite, scalar >= minimum, scalar <= maximum else { throw invalidValue() }
            }
        }

        switch type {
        case .float:
            guard defaultValue.validated(for: .float) else { throw invalidValue() }
        case .integer:
            guard defaultValue.validated(for: .integer) else { throw invalidValue() }
        case .boolean:
            guard defaultValue.validated(for: .boolean) else { throw invalidValue() }
        case .angle:
            guard defaultValue.validated(for: .angle) else { throw invalidValue() }
        case .color:
            guard defaultValue.validated(for: .color) else { throw invalidValue() }
        case .point:
            guard defaultValue.validated(for: .point) else { throw invalidValue() }
        case .point3D:
            guard defaultValue.validated(for: .point3D) else { throw invalidValue() }
        case .enumeration:
            guard defaultValue.validated(for: .enumeration), !(options ?? []).isEmpty,
                  (options ?? []).contains(where: { $0.id == defaultValue.string }) else { throw invalidValue() }
        case .path:
            guard defaultValue.validated(for: .path) else { throw invalidValue() }
        case .layer:
            guard defaultValue.validated(for: .layer) else { throw invalidValue() }
        case .gradientCurve:
            guard let points = defaultValue.points, (2...256).contains(points.count),
                  points.allSatisfy({ $0.count == 2 && $0.allSatisfy(\.isFinite) && (0...1).contains($0[0]) }),
                  zip(points, points.dropFirst()).allSatisfy({ $0.0[0] < $0.1[0] }),
                  curveInterpolation != nil else { throw invalidValue() }
        case .lut:
            guard let lutFile, Self.isSafeRelativeResourcePath(lutFile),
                  defaultValue.string == lutFile else { throw invalidValue() }
        case .qualifier:
            guard defaultValue.type == .color, defaultValue.components?.count == 4,
                  defaultValue.components?.allSatisfy(\.isFinite) == true else { throw invalidValue() }
        case .channelSelector:
            let channels = Set(["rgba", "luminance", "red", "green", "blue", "alpha"])
            guard defaultValue.type == .enumeration, let channel = defaultValue.string,
                  channels.contains(channel) else { throw invalidValue() }
        case .group, .button:
            throw invalidValue()
        }
    }

    private func invalidValue() -> EffectPackageError {
        .invalidPackage("Parameter \(key) has a value that does not match its declared type.")
    }

    private static func isSafeRelativeResourcePath(_ path: String) -> Bool {
        !path.isEmpty && !path.hasPrefix("/") &&
        !path.split(separator: "/").contains("..") &&
        path.utf8.count <= 240
    }
}

struct AstraEffectPackageManifest: Codable, Equatable {
    static let schemaVersion = 1
    static let shaderContractVersion = 1
    static let maximumPasses = 16

    let schemaVersion: Int
    let shaderContractVersion: Int
    let packageKind: AstraEffectPackageKind
    let id: String
    let name: String
    let category: String
    let version: String
    let description: String
    let shaderFile: String
    let previewFile: String?
    let passes: [AstraEffectRenderPass]
    let temporal: AstraEffectTemporalContract?
    let parameters: [AstraEffectParameterDefinition]

    func validate() throws {
        guard schemaVersion == Self.schemaVersion else {
            throw EffectPackageError.unsupportedSchema(schemaVersion)
        }
        guard shaderContractVersion == Self.shaderContractVersion else {
            throw EffectPackageError.unsupportedShaderContract(shaderContractVersion)
        }
        guard id.range(of: "^[a-z0-9]+(?:[.-][a-z0-9]+)*$", options: .regularExpression) != nil,
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, name.count <= 80,
              !category.isEmpty, category.count <= 48,
              !version.isEmpty, version.count <= 32, description.count <= 500,
              shaderFile == "shader.metal" else {
            throw EffectPackageError.invalidPackage("Package identity or resource metadata is invalid.")
        }
        guard !passes.isEmpty, passes.count <= Self.maximumPasses,
              Set(passes.map(\.id)).count == passes.count,
              passes.allSatisfy({
                  $0.id.range(of: "^[a-z][a-z0-9-]{0,31}$", options: .regularExpression) != nil &&
                  $0.entryPoint.range(of: "^[A-Za-z_][A-Za-z0-9_]{0,63}$", options: .regularExpression) != nil &&
                  $0.scale.isFinite && (0.0625...1).contains($0.scale)
              }) else {
            throw EffectPackageError.invalidPackage("Render passes must be unique, ordered, named kernels with scales from 1/16 to 1.")
        }
        var intermediateTargets = Set<String>()
        for (index, pass) in passes.enumerated() {
            if index == passes.count - 1 {
                guard pass.target == nil else {
                    throw EffectPackageError.invalidPackage("The final render pass must write directly to the requested output.")
                }
            } else {
                guard let target = pass.target,
                      target.range(of: "^[A-Za-z][A-Za-z0-9_]{0,63}$", options: .regularExpression) != nil,
                      intermediateTargets.insert(target).inserted else {
                    throw EffectPackageError.invalidPackage("Every non-final render pass must declare a unique intermediate target.")
                }
            }
        }
        if let previewFile, previewFile != "preview.png" {
            throw EffectPackageError.invalidPackage("The preview resource must be preview.png.")
        }
        try temporal?.validate()
        var keys = Set<String>()
        for parameter in parameters {
            try parameter.validate(seenKeys: &keys)
        }
    }
}
