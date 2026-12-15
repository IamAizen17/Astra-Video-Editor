import Foundation

struct TimelineClip: Codable, Identifiable, Equatable {
    var id: UUID
    var mediaID: UUID
    var trackIndex: Int
    var startFrame: Int
    var sourceStartFrame: Int
    var sourceFramePhase: Double
    var durationFrames: Int
    var playbackRate: Double
    var isReversed: Bool?
    var isHoldFrame: Bool?
    var sourceDurationFrames: Int?

    var reversesPlayback: Bool { isReversed == true }
    var holdsSourceFrame: Bool { isHoldFrame == true }
    var endFrame: Int {
        let (end, overflow) = max(startFrame, 0).addingReportingOverflow(max(durationFrames, 0))
        return overflow ? Int.max : end
    }

    private var safePlaybackRate: Double {
        guard playbackRate.isFinite, playbackRate > 0 else { return 1 }
        return min(max(playbackRate, 0.05), 16)
    }

    private enum CodingKeys: String, CodingKey {
        case id, mediaID, trackIndex, startFrame, sourceStartFrame, sourceFramePhase, durationFrames
        case playbackRate, isReversed, isHoldFrame, sourceDurationFrames
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        mediaID = try values.decode(UUID.self, forKey: .mediaID)
        trackIndex = try values.decodeIfPresent(Int.self, forKey: .trackIndex) ?? 0
        startFrame = max(try values.decodeIfPresent(Int.self, forKey: .startFrame) ?? 0, 0)
        sourceStartFrame = max(try values.decodeIfPresent(Int.self, forKey: .sourceStartFrame) ?? 0, 0)
        let decodedPhase = try values.decodeIfPresent(Double.self, forKey: .sourceFramePhase) ?? 0
        sourceFramePhase = decodedPhase.isFinite ? min(max(decodedPhase, -0.5), 0.5) : 0
        durationFrames = max(try values.decodeIfPresent(Int.self, forKey: .durationFrames) ?? 1, 1)
        let decodedRate = try values.decodeIfPresent(Double.self, forKey: .playbackRate) ?? 1
        playbackRate = decodedRate.isFinite ? min(max(decodedRate, 0.05), 16) : 1
        isReversed = try values.decodeIfPresent(Bool.self, forKey: .isReversed)
        isHoldFrame = try values.decodeIfPresent(Bool.self, forKey: .isHoldFrame)
        sourceDurationFrames = try values.decodeIfPresent(Int.self, forKey: .sourceDurationFrames).map { max($0, 1) }
    }

    func sourceFrame(atDestinationOffset offset: Int) -> Int? {
        guard offset >= 0 else { return nil }
        return sourceFrame(atSignedDestinationOffset: offset)
    }

    fileprivate func sourcePosition(atSignedDestinationOffset offset: Int) -> (frame: Int, phase: Double)? {
        guard sourceStartFrame >= 0, sourceFramePhase.isFinite else { return nil }
        if holdsSourceFrame {
            guard sourceDurationFrames.map({ sourceStartFrame < $0 }) ?? true else { return nil }
            return (sourceStartFrame, 0)
        }
        guard playbackRate.isFinite, playbackRate > 0 else { return nil }
        let scaledOffset = Double(offset) * safePlaybackRate
        guard scaledOffset.isFinite else { return nil }
        let direction = reversesPlayback ? -1.0 : 1.0
        let exactSourcePosition = Double(sourceStartFrame) + sourceFramePhase + direction * scaledOffset
        guard exactSourcePosition.isFinite else { return nil }
        let roundedSourcePosition = exactSourcePosition.rounded()
        guard roundedSourcePosition >= 0,
              roundedSourcePosition < Double(Int.max) else { return nil }
        let frame = Int(roundedSourcePosition)
        guard sourceDurationFrames.map({ frame < $0 }) ?? true else { return nil }
        return (frame, exactSourcePosition - roundedSourcePosition)
    }

    func sourceFrame(atSignedDestinationOffset offset: Int) -> Int? {
        sourcePosition(atSignedDestinationOffset: offset)?.frame
    }

    var maximumLeadingExtensionFrames: Int {
        guard startFrame > 0 else { return 0 }
        if reversesPlayback, !holdsSourceFrame, sourceDurationFrames == nil { return 0 }

        var lower = 0
        var upper = startFrame
        while lower < upper {
            let distance = upper - lower
            let midpoint = lower + distance / 2 + distance % 2
            if sourceFrame(atSignedDestinationOffset: -midpoint) != nil {
                lower = midpoint
            } else {
                upper = midpoint - 1
            }
        }
        return lower
    }

    var minimumStartFrame: Int {
        max(startFrame - maximumLeadingExtensionFrames, 0)
    }

    var maximumEndFrame: Int {
        let (end, overflow) = startFrame.addingReportingOverflow(maximumSourceBoundedDurationFrames)
        return overflow ? Int.max : end
    }

    var maximumPlayableDurationFrames: Int {
        var lower = 0
        var upper = max(durationFrames, 0)
        while lower < upper {
            let midpoint = lower + (upper - lower) / 2
            if sourceFrame(atDestinationOffset: midpoint) != nil {
                lower = midpoint + 1
            } else {
                upper = midpoint
            }
        }
        return lower
    }

    var maximumSourceBoundedDurationFrames: Int {
        if holdsSourceFrame {
            guard sourceFrame(atDestinationOffset: 0) != nil else { return 0 }
            return Int.max - max(startFrame, 0)
        }
        guard playbackRate.isFinite, playbackRate > 0 else { return 0 }

        let availableSourceFrames: Int
        if reversesPlayback {
            if let sourceDurationFrames, sourceStartFrame >= sourceDurationFrames { return 0 }
            let (available, overflow) = sourceStartFrame.addingReportingOverflow(1)
            guard !overflow else { return 0 }
            availableSourceFrames = available
        } else {
            guard let sourceDurationFrames else { return max(durationFrames, 0) }
            guard sourceStartFrame < sourceDurationFrames else { return 0 }
            availableSourceFrames = sourceDurationFrames - sourceStartFrame
        }

        guard availableSourceFrames > 0 else { return 0 }
        let estimate = ceil(Double(availableSourceFrames) / safePlaybackRate) + 2
        guard estimate.isFinite, estimate < Double(Int.max) else { return 0 }
        var boundedClip = self
        boundedClip.durationFrames = max(Int(estimate), 1)
        return boundedClip.maximumPlayableDurationFrames
    }

    init(
        id: UUID = UUID(),
        mediaID: UUID,
        trackIndex: Int,
        startFrame: Int = 0,
        sourceStartFrame: Int = 0,
        sourceFramePhase: Double = 0,
        durationFrames: Int,
        playbackRate: Double = 1,
        isReversed: Bool = false,
        isHoldFrame: Bool = false,
        sourceDurationFrames: Int? = nil
    ) {
        self.id = id
        self.mediaID = mediaID
        self.trackIndex = trackIndex
        self.startFrame = max(startFrame, 0)
        self.sourceStartFrame = max(sourceStartFrame, 0)
        self.sourceFramePhase = sourceFramePhase.isFinite ? min(max(sourceFramePhase, -0.5), 0.5) : 0
        self.durationFrames = max(durationFrames, 1)
        self.playbackRate = playbackRate.isFinite ? min(max(playbackRate, 0.05), 16) : 1
        self.isReversed = isReversed ? true : nil
        self.isHoldFrame = isHoldFrame ? true : nil
        self.sourceDurationFrames = sourceDurationFrames.map { max($0, 1) }
    }
}

struct TimelineMarker: Codable, Identifiable, Equatable {
    var id: UUID
    var frame: Int
    var title: String
    var color: String

    var positionInFrames: Int { frame }

    init(id: UUID = UUID(), frame: Int, title: String = "", color: String = "Orange") {
        self.id = id
        self.frame = max(frame, 0)
        self.title = title
        self.color = color
    }

    func timeSeconds(frameRate: Int) -> Double {
        TimelineTimebase.seconds(for: frame, frameRate: frameRate)
    }
}

enum TimelineTimebase {
    static func normalizedFrameRate(_ frameRate: Int) -> Int {
        min(max(frameRate, 1), 240)
    }

    static func frame(for seconds: Double, frameRate: Int) -> Int {
        guard seconds.isFinite else { return 0 }
        let scaledFrame = max(seconds, 0) * Double(normalizedFrameRate(frameRate))
        guard scaledFrame.isFinite, scaledFrame < Double(Int.max) else { return Int.max }
        return max(Int(scaledFrame.rounded()), 0)
    }

    static func seconds(for frame: Int, frameRate: Int) -> Double {
        Double(max(frame, 0)) / Double(normalizedFrameRate(frameRate))
    }

    static func timecode(for frame: Int, frameRate: Int) -> String {
        let fps = normalizedFrameRate(frameRate)
        let safeFrame = max(frame, 0)
        let totalSeconds = safeFrame / fps
        return String(format: "%02d:%02d:%02d:%02d", totalSeconds / 3600, (totalSeconds / 60) % 60, totalSeconds % 60, safeFrame % fps)
    }
}

/// Legacy easing names are retained only for decoding and source compatibility.
/// New animation data is represented by per-dimension temporal handles.
enum TimelineInterpolation: String, Codable, CaseIterable {
    case hold
    case linear
    case easeIn
    case easeOut
    case easeInOut
}

enum TimelineSpatialBezierMode: String, Codable, CaseIterable, Identifiable {
    case linear
    case independent
    case continuous
    case auto

    var id: String { rawValue }

    var title: String {
        switch self {
        case .linear: return "Linear"
        case .independent: return "Bezier"
        case .continuous: return "Continuous Bezier"
        case .auto: return "Auto Bezier"
        }
    }
}

enum TimelineTemporalBezierMode: String, Codable, CaseIterable, Identifiable {
    case independent
    case continuous
    case auto

    var id: String { rawValue }

    var title: String {
        switch self {
        case .independent: return "Independent"
        case .continuous: return "Continuous"
        case .auto: return "Auto Bezier"
        }
    }
}

enum TimelineEasingPreset: String, Codable, CaseIterable, Identifiable {
    case custom
    case hold
    case linear
    case easeIn
    case easeOut
    case easeInOut
    case bounce
    case elastic
    case back
    case steps
    case cyclic
    case random
    case spring

    var id: String { rawValue }

    var title: String {
        switch self {
        case .custom: return "Custom Bezier"
        case .hold: return "Hold"
        case .linear: return "Linear"
        case .easeIn: return "Ease In"
        case .easeOut: return "Ease Out"
        case .easeInOut: return "Ease In-Out"
        case .bounce: return "Bounce"
        case .elastic: return "Elastic"
        case .back: return "Back / Overshoot"
        case .steps: return "Steps"
        case .cyclic: return "Cyclic"
        case .random: return "Random"
        case .spring: return "Spring"
        }
    }
}

struct TimelineKeyframe: Codable, Identifiable, Equatable {
    var id: UUID
    var frame: Int
    var property: String
    var values: [Double]
    var easeInSpeed: [Double]
    var easeInInfluence: [Double]
    var easeOutSpeed: [Double]
    var easeOutInfluence: [Double]
    var isHold: Bool
    var legacyInterpolation: TimelineInterpolation?
    var easingPreset: TimelineEasingPreset?
    var isRoving: Bool?
    var spatialInTangent: [Double]?
    var spatialOutTangent: [Double]?
    var spatialBezierMode: TimelineSpatialBezierMode?
    var temporalBezierMode: TimelineTemporalBezierMode?
    var spatialEaseInSpeed: Double?
    var spatialEaseInInfluence: Double?
    var spatialEaseOutSpeed: Double?
    var spatialEaseOutInfluence: Double?

    /// Compatibility adapter for older call sites and v1 project data.
    /// The renderer evaluates the handle arrays, never this enum.
    var interpolation: TimelineInterpolation {
        get { legacyInterpolation ?? (isHold ? .hold : .linear) }
        set {
            legacyInterpolation = newValue
            isHold = newValue == .hold
            easingPreset = nil
            easeInSpeed = []
            easeInInfluence = []
            easeOutSpeed = []
            easeOutInfluence = []
            spatialEaseInSpeed = nil
            spatialEaseInInfluence = nil
            spatialEaseOutSpeed = nil
            spatialEaseOutInfluence = nil
        }
    }

    init(
        id: UUID = UUID(),
        frame: Int,
        property: String,
        values: [Double],
        interpolation: TimelineInterpolation = .linear,
        easeInSpeed: [Double] = [],
        easeInInfluence: [Double] = [],
        easeOutSpeed: [Double] = [],
        easeOutInfluence: [Double] = [],
        isHold: Bool = false,
        easingPreset: TimelineEasingPreset? = nil,
        isRoving: Bool = false,
        spatialInTangent: [Double]? = nil,
        spatialOutTangent: [Double]? = nil,
        spatialBezierMode: TimelineSpatialBezierMode? = nil,
        temporalBezierMode: TimelineTemporalBezierMode? = nil,
        spatialEaseInSpeed: Double? = nil,
        spatialEaseInInfluence: Double? = nil,
        spatialEaseOutSpeed: Double? = nil,
        spatialEaseOutInfluence: Double? = nil
    ) {
        self.id = id
        self.frame = max(frame, 0)
        self.property = property
        self.values = values.map { $0.isFinite ? $0 : 0 }
        self.easeInSpeed = Self.finiteValues(easeInSpeed)
        self.easeInInfluence = Self.normalizedInfluences(easeInInfluence)
        self.easeOutSpeed = Self.finiteValues(easeOutSpeed)
        self.easeOutInfluence = Self.normalizedInfluences(easeOutInfluence)
        self.isHold = isHold || interpolation == .hold
        self.legacyInterpolation = interpolation
        self.easingPreset = easingPreset
        self.isRoving = isRoving ? true : nil
        self.spatialInTangent = spatialInTangent.map(Self.finiteValues)
        self.spatialOutTangent = spatialOutTangent.map(Self.finiteValues)
        self.spatialBezierMode = spatialBezierMode
        self.temporalBezierMode = temporalBezierMode
        self.spatialEaseInSpeed = spatialEaseInSpeed.flatMap { $0.isFinite ? $0 : nil }
        self.spatialEaseInInfluence = spatialEaseInInfluence.flatMap { $0.isFinite ? min(max($0, 0), 1) : nil }
        self.spatialEaseOutSpeed = spatialEaseOutSpeed.flatMap { $0.isFinite ? $0 : nil }
        self.spatialEaseOutInfluence = spatialEaseOutInfluence.flatMap { $0.isFinite ? min(max($0, 0), 1) : nil }
        if !easeInSpeed.isEmpty || !easeInInfluence.isEmpty || !easeOutSpeed.isEmpty || !easeOutInfluence.isEmpty
            || spatialEaseInSpeed != nil || spatialEaseInInfluence != nil
            || spatialEaseOutSpeed != nil || spatialEaseOutInfluence != nil {
            self.legacyInterpolation = nil
        }
    }

    private enum CodingKeys: String, CodingKey {
        case id, frame, property, values, interpolation
        case easeInSpeed, easeInInfluence, easeOutSpeed, easeOutInfluence, isHold
        case easingPreset, isRoving, spatialInTangent, spatialOutTangent, spatialBezierMode, temporalBezierMode
        case spatialEaseInSpeed, spatialEaseInInfluence, spatialEaseOutSpeed, spatialEaseOutInfluence
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        frame = max(try container.decodeIfPresent(Int.self, forKey: .frame) ?? 0, 0)
        property = try container.decodeIfPresent(String.self, forKey: .property) ?? ""
        values = Self.finiteValues(try container.decodeIfPresent([Double].self, forKey: .values) ?? [])
        easeInSpeed = Self.finiteValues(try container.decodeIfPresent([Double].self, forKey: .easeInSpeed) ?? [])
        easeInInfluence = Self.normalizedInfluences(try container.decodeIfPresent([Double].self, forKey: .easeInInfluence) ?? [])
        easeOutSpeed = Self.finiteValues(try container.decodeIfPresent([Double].self, forKey: .easeOutSpeed) ?? [])
        easeOutInfluence = Self.normalizedInfluences(try container.decodeIfPresent([Double].self, forKey: .easeOutInfluence) ?? [])
        isHold = try container.decodeIfPresent(Bool.self, forKey: .isHold) ?? false
        legacyInterpolation = try container.decodeIfPresent(TimelineInterpolation.self, forKey: .interpolation)
        easingPreset = try container.decodeIfPresent(TimelineEasingPreset.self, forKey: .easingPreset)
        isRoving = try container.decodeIfPresent(Bool.self, forKey: .isRoving)
        spatialInTangent = Self.finiteValues(try container.decodeIfPresent([Double].self, forKey: .spatialInTangent) ?? [])
        spatialOutTangent = Self.finiteValues(try container.decodeIfPresent([Double].self, forKey: .spatialOutTangent) ?? [])
        spatialBezierMode = try container.decodeIfPresent(TimelineSpatialBezierMode.self, forKey: .spatialBezierMode)
        temporalBezierMode = try container.decodeIfPresent(TimelineTemporalBezierMode.self, forKey: .temporalBezierMode)
        spatialEaseInSpeed = try container.decodeIfPresent(Double.self, forKey: .spatialEaseInSpeed).flatMap { $0.isFinite ? $0 : nil }
        spatialEaseInInfluence = try container.decodeIfPresent(Double.self, forKey: .spatialEaseInInfluence).flatMap { $0.isFinite ? min(max($0, 0), 1) : nil }
        spatialEaseOutSpeed = try container.decodeIfPresent(Double.self, forKey: .spatialEaseOutSpeed).flatMap { $0.isFinite ? $0 : nil }
        spatialEaseOutInfluence = try container.decodeIfPresent(Double.self, forKey: .spatialEaseOutInfluence).flatMap { $0.isFinite ? min(max($0, 0), 1) : nil }
        if spatialInTangent?.isEmpty == true { spatialInTangent = nil }
        if spatialOutTangent?.isEmpty == true { spatialOutTangent = nil }
        if legacyInterpolation == .hold {
            isHold = true
        } else if !easeInSpeed.isEmpty || !easeInInfluence.isEmpty || !easeOutSpeed.isEmpty || !easeOutInfluence.isEmpty
            || spatialEaseInSpeed != nil || spatialEaseInInfluence != nil
            || spatialEaseOutSpeed != nil || spatialEaseOutInfluence != nil {
            legacyInterpolation = nil
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(frame, forKey: .frame)
        try container.encode(property, forKey: .property)
        try container.encode(values, forKey: .values)
        try container.encodeIfPresent(legacyInterpolation ?? (isHold ? .hold : nil), forKey: .interpolation)
        try container.encodeIfPresent(easeInSpeed.isEmpty ? nil : easeInSpeed, forKey: .easeInSpeed)
        try container.encodeIfPresent(easeInInfluence.isEmpty ? nil : easeInInfluence, forKey: .easeInInfluence)
        try container.encodeIfPresent(easeOutSpeed.isEmpty ? nil : easeOutSpeed, forKey: .easeOutSpeed)
        try container.encodeIfPresent(easeOutInfluence.isEmpty ? nil : easeOutInfluence, forKey: .easeOutInfluence)
        try container.encodeIfPresent(isHold ? true : nil, forKey: .isHold)
        try container.encodeIfPresent(easingPreset, forKey: .easingPreset)
        try container.encodeIfPresent(isRoving, forKey: .isRoving)
        try container.encodeIfPresent(spatialInTangent, forKey: .spatialInTangent)
        try container.encodeIfPresent(spatialOutTangent, forKey: .spatialOutTangent)
        try container.encodeIfPresent(spatialBezierMode, forKey: .spatialBezierMode)
        try container.encodeIfPresent(temporalBezierMode, forKey: .temporalBezierMode)
        try container.encodeIfPresent(spatialEaseInSpeed, forKey: .spatialEaseInSpeed)
        try container.encodeIfPresent(spatialEaseInInfluence, forKey: .spatialEaseInInfluence)
        try container.encodeIfPresent(spatialEaseOutSpeed, forKey: .spatialEaseOutSpeed)
        try container.encodeIfPresent(spatialEaseOutInfluence, forKey: .spatialEaseOutInfluence)
    }

    mutating func setEase(
        dimension: Int,
        incomingSpeed: Double? = nil,
        incomingInfluence: Double? = nil,
        outgoingSpeed: Double? = nil,
        outgoingInfluence: Double? = nil
    ) {
        guard dimension >= 0 else { return }
        func assign(_ array: inout [Double], _ value: Double?) {
            guard let value, value.isFinite else { return }
            if array.count <= dimension { array.append(contentsOf: repeatElement(0, count: dimension + 1 - array.count)) }
            array[dimension] = value
        }
        assign(&easeInSpeed, incomingSpeed)
        assign(&easeInInfluence, incomingInfluence.map { min(max($0, 0), 1) })
        assign(&easeOutSpeed, outgoingSpeed)
        assign(&easeOutInfluence, outgoingInfluence.map { min(max($0, 0), 1) })
        isHold = false
        easingPreset = nil
        legacyInterpolation = nil
        temporalBezierMode = .independent
        spatialEaseInSpeed = nil
        spatialEaseInInfluence = nil
        spatialEaseOutSpeed = nil
        spatialEaseOutInfluence = nil
    }

    mutating func setSpatialEase(
        incomingSpeed: Double? = nil,
        incomingInfluence: Double? = nil,
        outgoingSpeed: Double? = nil,
        outgoingInfluence: Double? = nil
    ) {
        if let incomingSpeed, incomingSpeed.isFinite { spatialEaseInSpeed = incomingSpeed }
        if let incomingInfluence, incomingInfluence.isFinite { spatialEaseInInfluence = min(max(incomingInfluence, 0), 1) }
        if let outgoingSpeed, outgoingSpeed.isFinite { spatialEaseOutSpeed = outgoingSpeed }
        if let outgoingInfluence, outgoingInfluence.isFinite { spatialEaseOutInfluence = min(max(outgoingInfluence, 0), 1) }
        isHold = false
        easingPreset = nil
        legacyInterpolation = nil
    }

    private static func finiteValues(_ values: [Double]) -> [Double] {
        values.map { $0.isFinite ? $0 : 0 }
    }

    private static func normalizedInfluences(_ values: [Double]) -> [Double] {
        values.map { $0.isFinite ? min(max($0, 0), 1) : 1.0 / 3.0 }
    }
}

struct TimelineTransform: Codable, Equatable {
    var anchorX: Double = 0.5
    var anchorY: Double = 0.5
    var positionX: Double = 0
    var positionY: Double = 0
    var scaleX: Double = 100
    var scaleY: Double = 100
    var rotation: Double = 0
    var opacity: Double = 100
    var skewX: Double = 0
    var skewY: Double = 0

    private enum CodingKeys: String, CodingKey {
        case anchorX, anchorY, positionX, positionY, scaleX, scaleY, rotation, opacity, skewX, skewY
    }

    init(
        anchorX: Double = 0.5,
        anchorY: Double = 0.5,
        positionX: Double = 0,
        positionY: Double = 0,
        scaleX: Double = 100,
        scaleY: Double = 100,
        rotation: Double = 0,
        opacity: Double = 100,
        skewX: Double = 0,
        skewY: Double = 0
    ) {
        self.anchorX = anchorX
        self.anchorY = anchorY
        self.positionX = positionX
        self.positionY = positionY
        self.scaleX = scaleX
        self.scaleY = scaleY
        self.rotation = rotation
        self.opacity = opacity
        self.skewX = skewX
        self.skewY = skewY
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        func value(_ key: CodingKeys, fallback: Double) throws -> Double {
            let decoded = try container.decodeIfPresent(Double.self, forKey: key) ?? fallback
            return decoded.isFinite ? decoded : fallback
        }
        anchorX = try value(.anchorX, fallback: 0.5)
        anchorY = try value(.anchorY, fallback: 0.5)
        positionX = try value(.positionX, fallback: 0)
        positionY = try value(.positionY, fallback: 0)
        scaleX = try value(.scaleX, fallback: 100)
        scaleY = try value(.scaleY, fallback: 100)
        rotation = try value(.rotation, fallback: 0)
        opacity = try value(.opacity, fallback: 100)
        skewX = try value(.skewX, fallback: 0)
        skewY = try value(.skewY, fallback: 0)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(anchorX, forKey: .anchorX)
        try container.encode(anchorY, forKey: .anchorY)
        try container.encode(positionX, forKey: .positionX)
        try container.encode(positionY, forKey: .positionY)
        try container.encode(scaleX, forKey: .scaleX)
        try container.encode(scaleY, forKey: .scaleY)
        try container.encode(rotation, forKey: .rotation)
        try container.encode(opacity, forKey: .opacity)
        try container.encode(skewX, forKey: .skewX)
        try container.encode(skewY, forKey: .skewY)
    }

    static let identity = TimelineTransform()
}

enum TimelineShapeKind: String, Codable, CaseIterable, Identifiable {
    case rectangle
    case roundedRectangle
    case ellipse
    case triangle
    case rightTriangle
    case diamond
    case pentagon
    case hexagon
    case octagon
    case star
    case starburst
    case heart
    case arrow
    case chevron
    case cross
    case plus
    case ring
    case line
    case speechBubble
    case trapezoid
    case parallelogram
    case polygon
    case path

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rectangle: return "Rectangle"
        case .roundedRectangle: return "Rounded Rectangle"
        case .ellipse: return "Ellipse"
        case .triangle: return "Triangle"
        case .rightTriangle: return "Right Triangle"
        case .diamond: return "Diamond"
        case .pentagon: return "Pentagon"
        case .hexagon: return "Hexagon"
        case .octagon: return "Octagon"
        case .star: return "Star"
        case .starburst: return "Starburst"
        case .heart: return "Heart"
        case .arrow: return "Arrow"
        case .chevron: return "Chevron"
        case .cross: return "Cross"
        case .plus: return "Plus"
        case .ring: return "Ring"
        case .line: return "Line"
        case .speechBubble: return "Speech Bubble"
        case .trapezoid: return "Trapezoid"
        case .parallelogram: return "Parallelogram"
        case .polygon: return "Polygon"
        case .path: return "Path"
        }
    }

    var defaultPoints: [[Double]] {
        func regular(_ count: Int, radius: Double = 0.48, rotation: Double = -.pi / 2) -> [[Double]] {
            (0..<count).map { index in
                let angle = Double(index) * 2 * .pi / Double(count) + rotation
                return [0.5 + cos(angle) * radius, 0.5 + sin(angle) * radius]
            }
        }
        switch self {
        case .triangle: return [[0.5, 0.02], [0.98, 0.96], [0.02, 0.96]]
        case .rightTriangle: return [[0.04, 0.04], [0.04, 0.96], [0.96, 0.96]]
        case .diamond: return [[0.5, 0.02], [0.98, 0.5], [0.5, 0.98], [0.02, 0.5]]
        case .pentagon: return regular(5)
        case .hexagon, .polygon: return regular(6)
        case .octagon: return regular(8)
        case .star:
            return (0..<10).map { index in
                let angle = Double(index) * .pi / 5 - .pi / 2
                let radius = index.isMultiple(of: 2) ? 0.49 : 0.21
                return [0.5 + cos(angle) * radius, 0.5 + sin(angle) * radius]
            }
        case .starburst:
            return (0..<24).map { index in
                let angle = Double(index) * .pi / 12 - .pi / 2
                let radius = index.isMultiple(of: 2) ? 0.49 : 0.32
                return [0.5 + cos(angle) * radius, 0.5 + sin(angle) * radius]
            }
        case .heart: return [[0.5, 0.92], [0.08, 0.52], [0.05, 0.28], [0.18, 0.08], [0.36, 0.08], [0.5, 0.27], [0.64, 0.08], [0.82, 0.08], [0.95, 0.28], [0.92, 0.52]]
        case .arrow: return [[0.5, 0.02], [0.98, 0.48], [0.68, 0.48], [0.68, 0.98], [0.32, 0.98], [0.32, 0.48], [0.02, 0.48]]
        case .chevron: return [[0.12, 0.02], [0.58, 0.02], [0.98, 0.5], [0.58, 0.98], [0.12, 0.98], [0.52, 0.5]]
        case .cross, .plus: return [[0.38, 0.02], [0.62, 0.02], [0.62, 0.38], [0.98, 0.38], [0.98, 0.62], [0.62, 0.62], [0.62, 0.98], [0.38, 0.98], [0.38, 0.62], [0.02, 0.62], [0.02, 0.38], [0.38, 0.38]]
        case .speechBubble: return [[0.08, 0.08], [0.92, 0.08], [0.92, 0.72], [0.58, 0.72], [0.38, 0.98], [0.38, 0.72], [0.08, 0.72]]
        case .trapezoid: return [[0.25, 0.04], [0.75, 0.04], [0.98, 0.96], [0.02, 0.96]]
        case .parallelogram: return [[0.25, 0.04], [0.98, 0.04], [0.75, 0.96], [0.02, 0.96]]
        case .rectangle, .roundedRectangle, .ellipse, .ring, .line, .path: return regular(6)
        }
    }

    var symbol: String {
        switch self {
        case .rectangle: return "square"
        case .roundedRectangle: return "rectangle.roundedtop"
        case .ellipse: return "circle"
        case .triangle: return "triangle"
        case .rightTriangle: return "triangle.lefthalf.filled"
        case .diamond: return "diamond"
        case .pentagon: return "pentagon"
        case .hexagon: return "hexagon"
        case .octagon: return "octagon"
        case .star: return "star"
        case .starburst: return "sun.max"
        case .heart: return "heart"
        case .arrow: return "arrow.up"
        case .chevron: return "chevron.right"
        case .cross, .plus: return "plus"
        case .ring: return "circle"
        case .line: return "line.diagonal"
        case .speechBubble: return "bubble.left"
        case .trapezoid: return "trapezoid.and.line.vertical"
        case .parallelogram: return "parallelogram"
        case .polygon, .path: return "point.topleft.down.to.point.bottomright.curvepath"
        }
    }
}

enum TimelineShapeOperatorKind: String, Codable, CaseIterable {
    case trimPaths
}

struct TimelineShapeOperator: Codable, Identifiable, Equatable {
    var id: UUID
    var kind: TimelineShapeOperatorKind
    var isEnabled: Bool
    var startPercent: Double
    var endPercent: Double
    var offsetPercent: Double
    var keyframes: [TimelineKeyframe]?

    init(
        id: UUID = UUID(),
        kind: TimelineShapeOperatorKind = .trimPaths,
        isEnabled: Bool = true,
        startPercent: Double = 0,
        endPercent: Double = 100,
        offsetPercent: Double = 0,
        keyframes: [TimelineKeyframe] = []
    ) {
        self.id = id
        self.kind = kind
        self.isEnabled = isEnabled
        self.startPercent = Self.percent(startPercent)
        self.endPercent = Self.percent(endPercent)
        self.offsetPercent = offsetPercent.isFinite ? offsetPercent.truncatingRemainder(dividingBy: 100) : 0
        self.keyframes = keyframes.isEmpty ? nil : keyframes.sorted { $0.frame < $1.frame }
    }

    private static func percent(_ value: Double) -> Double {
        min(max(value.isFinite ? value : 0, 0), 100)
    }
}

struct TimelineShape: Codable, Equatable {
    var kind: TimelineShapeKind
    var width: Double
    var height: Double
    var fillHex: String
    var strokeHex: String?
    var strokeWidth: Double
    var cornerRadius: Double
    var points: [[Double]]
    var operators: [TimelineShapeOperator]?

    init(
        kind: TimelineShapeKind,
        width: Double = 400,
        height: Double = 400,
        fillHex: String = "#57E99A",
        strokeHex: String? = nil,
        strokeWidth: Double = 0,
        cornerRadius: Double = 24,
        points: [[Double]] = [],
        operators: [TimelineShapeOperator] = []
    ) {
        self.kind = kind
        self.width = max(width, 1)
        self.height = max(height, 1)
        self.fillHex = fillHex
        self.strokeHex = strokeHex
        self.strokeWidth = max(strokeWidth, 0)
        self.cornerRadius = max(cornerRadius, 0)
        self.points = points.filter { $0.count >= 2 && $0.allSatisfy(\.isFinite) }
        self.operators = operators.isEmpty ? nil : operators
    }
}

enum TimelineTextRangeUnits: String, Codable, CaseIterable {
    case percentage
    case characters
}

struct TimelineTextRangeSelector: Codable, Equatable {
    var start: Double
    var end: Double
    var offset: Double
    var units: TimelineTextRangeUnits

    init(start: Double = 0, end: Double = 100, offset: Double = 0, units: TimelineTextRangeUnits = .percentage) {
        self.start = start.isFinite ? start : 0
        self.end = end.isFinite ? end : 100
        self.offset = offset.isFinite ? offset : 0
        self.units = units
    }

    func amount(atCharacterIndex characterIndex: Int, characterCount: Int) -> Double {
        guard characterCount > 0, characterIndex >= 0, characterIndex < characterCount else { return 0 }
        switch units {
        case .percentage:
            let span = end - start
            if span >= 100 { return 1 }
            if span <= -100 || span == 0 { return 0 }
            func wrap(_ value: Double) -> Double {
                let remainder = value.truncatingRemainder(dividingBy: 100)
                return remainder < 0 ? remainder + 100 : remainder
            }
            let position = (Double(characterIndex) + 0.5) / Double(characterCount) * 100
            let wrappedStart = wrap(start + offset)
            let wrappedEnd = wrap(end + offset)
            if wrappedStart <= wrappedEnd {
                return position >= wrappedStart && position < wrappedEnd ? 1 : 0
            }
            return position >= wrappedStart || position < wrappedEnd ? 1 : 0
        case .characters:
            let count = Double(characterCount)
            let lower = min(max(start + offset, 0), count)
            let upper = min(max(end + offset, 0), count)
            guard upper > lower else { return 0 }
            let position = Double(characterIndex)
            return position >= lower && position < upper ? 1 : 0
        }
    }
}

struct TimelineTextAnimator: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var isEnabled: Bool
    var rangeSelector: TimelineTextRangeSelector
    var opacity: Double
    var positionX: Double
    var positionY: Double
    var scaleX: Double
    var scaleY: Double
    var tracking: Double
    var keyframes: [TimelineKeyframe]?

    init(
        id: UUID = UUID(),
        name: String = "Animator",
        isEnabled: Bool = true,
        rangeSelector: TimelineTextRangeSelector = TimelineTextRangeSelector(),
        opacity: Double = 100,
        positionX: Double = 0,
        positionY: Double = 0,
        scaleX: Double = 100,
        scaleY: Double = 100,
        tracking: Double = 0,
        keyframes: [TimelineKeyframe] = []
    ) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.rangeSelector = rangeSelector
        self.opacity = min(max(opacity.isFinite ? opacity : 100, 0), 100)
        self.positionX = positionX.isFinite ? positionX : 0
        self.positionY = positionY.isFinite ? positionY : 0
        self.scaleX = min(max(scaleX.isFinite ? scaleX : 100, 0), 500)
        self.scaleY = min(max(scaleY.isFinite ? scaleY : 100, 0), 500)
        self.tracking = tracking.isFinite ? tracking : 0
        self.keyframes = keyframes.isEmpty ? nil : keyframes.sorted { $0.frame < $1.frame }
    }
}

enum TimelineLayerSource: String, Codable {
    case media
    case shape
    case text
    case precomposition
    case null
    case adjustment
    case group
    case camera
}

enum TimelineEffectKind: String, Codable, CaseIterable, Identifiable {
    case radialBlur
    case gaussianBlur
    case brightnessContrast
    case saturation
    case vignette
    case hueShift
    case colorInvert

    var id: String { rawValue }

    var builtInPackageID: String {
        let slug = rawValue.replacingOccurrences(
            of: "([a-z0-9])([A-Z])",
            with: "$1-$2",
            options: .regularExpression
        ).lowercased()
        return "com.aether.builtin.\(slug)"
    }

    var title: String {
        switch self {
        case .radialBlur: return "Radial Blur"
        case .gaussianBlur: return "Gaussian Blur"
        case .brightnessContrast: return "Brightness & Contrast"
        case .saturation: return "Saturation"
        case .vignette: return "Vignette"
        case .hueShift: return "Hue/Saturation"
        case .colorInvert: return "Invert"
        }
    }

    var categoryGroup: TimelineEffectCategory {
        switch self {
        case .radialBlur, .gaussianBlur: return .blurAndSharpen
        case .colorInvert: return .channel
        case .vignette: return .stylize
        case .brightnessContrast, .saturation, .hueShift: return .colorCorrection
        }
    }

    var category: String { categoryGroup.rawValue }

    var symbol: String {
        switch self {
        case .radialBlur: return "camera.filters"
        case .gaussianBlur: return "drop.halffull"
        case .brightnessContrast: return "sun.max"
        case .saturation: return "slider.horizontal.3"
        case .vignette: return "circle.dashed"
        case .hueShift: return "paintpalette"
        case .colorInvert: return "circle.lefthalf.filled"
        }
    }

    var defaultParameters: [String: Double] {
        switch self {
        case .radialBlur: return ["radius": 18]
        case .gaussianBlur: return ["radius": 8]
        case .brightnessContrast: return ["brightness": 0, "contrast": 1]
        case .saturation: return ["saturation": 1]
        case .vignette: return ["intensity": 0.7, "radius": 1.2]
        case .hueShift: return ["angle": 0]
        case .colorInvert: return [:]
        }
    }

    var parameterDefinitions: [EffectParameterDefinition] {
        switch self {
        case .radialBlur: return [.init(key: "radius", title: "Amount", range: 0...100, step: 1, suffix: "")]
        case .gaussianBlur: return [.init(key: "radius", title: "Blurriness", range: 0...80, step: 0.5, suffix: " px")]
        case .brightnessContrast:
            return [.init(key: "brightness", title: "Brightness", range: -1...1, step: 0.01, suffix: ""),
                    .init(key: "contrast", title: "Contrast", range: 0...3, step: 0.01, suffix: "")]
        case .saturation: return [.init(key: "saturation", title: "Saturation", range: 0...2, step: 0.01, suffix: "")]
        case .vignette:
            return [.init(key: "intensity", title: "Intensity", range: 0...2, step: 0.01, suffix: ""),
                    .init(key: "radius", title: "Radius", range: 0...3, step: 0.01, suffix: "")]
        case .hueShift: return [.init(key: "angle", title: "Angle", range: -180...180, step: 1, suffix: "°")]
        case .colorInvert: return []
        }
    }
}

struct EffectParameterDefinition: Identifiable {
    let key: String
    let title: String
    let range: ClosedRange<Double>
    let step: Double
    let suffix: String
    var supportsAnimation: Bool = true
    var id: String { key }
}

struct TimelineEffect: Codable, Identifiable, Equatable {
    var id: UUID
    var kind: TimelineEffectKind
    var isEnabled: Bool
    var parameters: [String: Double]
    var keyframes: [TimelineKeyframe]?

    init(
        id: UUID = UUID(),
        kind: TimelineEffectKind,
        isEnabled: Bool = true,
        parameters: [String: Double]? = nil,
        keyframes: [TimelineKeyframe]? = nil
    ) {
        self.id = id
        self.kind = kind
        self.isEnabled = isEnabled
        self.parameters = parameters ?? kind.defaultParameters
        self.keyframes = keyframes?.isEmpty == true ? nil : keyframes
    }

    func evaluatedParameters(atFrame frame: Int) -> [String: Double] {
        var evaluated = kind.defaultParameters.merging(parameters) { _, supplied in supplied }
        guard let keyframes, !keyframes.isEmpty else { return evaluated }
        let animatedKeys = Set(keyframes.map(\.property))
        let allKeys = Set(evaluated.keys).union(animatedKeys)
        for key in allKeys {
            let value = evaluated[key] ?? kind.defaultParameters[key] ?? 0
            let result = TimelineGraphEngine.evaluate(
                keyframes: keyframes,
                property: key,
                at: Double(frame),
                fallback: [value]
            )
            if let first = result.first, first.isFinite {
                evaluated[key] = first
            }
        }
        return evaluated
    }
}

enum TimelineTextAlignment: String, Codable, CaseIterable, Hashable {
    case left
    case center
    case right
}

struct TimelineTextStyle: Codable, Equatable {
    var fontSize: Double = 72
    var fontFamilyName: String? = nil
    var fontPostScriptName: String? = nil
    var colorHex: String = "#FFFFFF"
    var isBold = true
    var isItalic = false
    var alignment: TimelineTextAlignment = .center
    var letterSpacing: Double = 0
    var lineSpacing: Double = 1
    var shadowEnabled = false
}

enum TimelineMatteMode: String, Codable {
    case alpha
    case alphaInverted
    case luma
    case lumaInverted
}

enum AudioEffectPackageKind: String, Codable, CaseIterable, Identifiable {
    case parametricEQ
    case reverb
    case delay

    var id: String { rawValue }

    var packageID: String {
        "com.aether.audio.\(rawValue)"
    }

    var title: String {
        switch self {
        case .parametricEQ: return "Parametric EQ"
        case .reverb: return "Reverb"
        case .delay: return "Delay"
        }
    }
}

struct AudioEffectPackage: Codable, Identifiable, Equatable {
    var id: UUID
    var packageID: String
    var packageVersion: String
    var kind: AudioEffectPackageKind
    var isEnabled: Bool
    var parameters: [String: Double]

    init(
        id: UUID = UUID(),
        kind: AudioEffectPackageKind,
        packageVersion: String = "1.0.0",
        isEnabled: Bool = true,
        parameters: [String: Double]? = nil
    ) {
        self.id = id
        self.packageID = kind.packageID
        self.packageVersion = packageVersion
        self.kind = kind
        self.isEnabled = isEnabled
        self.parameters = parameters ?? Self.defaults(for: kind)
    }

    private static func defaults(for kind: AudioEffectPackageKind) -> [String: Double] {
        switch kind {
        case .parametricEQ:
            return [
                "band1Enabled": 1, "band1Frequency": 120, "band1Bandwidth": 1, "band1BoostCut": 0,
                "band2Enabled": 1, "band2Frequency": 1_000, "band2Bandwidth": 1, "band2BoostCut": 0,
                "band3Enabled": 1, "band3Frequency": 8_000, "band3Bandwidth": 1, "band3BoostCut": 0
            ]
        case .reverb:
            return ["preset": 1, "wetDryMix": 25]
        case .delay:
            return ["delayTime": 0.35, "feedback": 20, "lowPassCutoff": 15_000, "wetDryMix": 25]
        }
    }
}

struct TimelineAudioSettings: Codable, Equatable {
    var volume: Double
    var isMuted: Bool
    var fadeInFrames: Int
    var fadeOutFrames: Int
    var volumeKeyframes: [TimelineKeyframe]?
    var effects: [AudioEffectPackage]?

    init(
        volume: Double = 1,
        isMuted: Bool = false,
        fadeInFrames: Int = 0,
        fadeOutFrames: Int = 0,
        volumeKeyframes: [TimelineKeyframe]? = nil,
        effects: [AudioEffectPackage]? = nil
    ) {
        self.volume = volume.isFinite ? min(max(volume, 0), 4) : 1
        self.isMuted = isMuted
        self.fadeInFrames = max(fadeInFrames, 0)
        self.fadeOutFrames = max(fadeOutFrames, 0)
        self.volumeKeyframes = volumeKeyframes?.isEmpty == false ? volumeKeyframes : nil
        self.effects = effects?.isEmpty == false ? effects : nil
    }
}

struct TimelinePackageEffect: Codable, Identifiable, Equatable {
    var id: UUID
    var packageID: String
    var packageVersion: String
    var isEnabled: Bool
    var parameters: [String: Double]
    var typedParameters: [String: EffectParameterValue]?
    var keyframes: [TimelineKeyframe]?

    init(
        id: UUID = UUID(),
        packageID: String,
        packageVersion: String,
        isEnabled: Bool = true,
        parameters: [String: Double] = [:],
        typedParameters: [String: EffectParameterValue]? = nil,
        keyframes: [TimelineKeyframe] = []
    ) {
        self.id = id
        self.packageID = packageID
        self.packageVersion = packageVersion
        self.isEnabled = isEnabled
        self.parameters = parameters
        self.typedParameters = typedParameters
        self.keyframes = keyframes.isEmpty ? nil : keyframes
    }
}

enum TimelineBlendMode: String, Codable, CaseIterable, Identifiable {
    case normal
    case multiply
    case screen
    case overlay
    case darken
    case lighten
    case difference
    case add

    var id: String { rawValue }

    var title: String {
        switch self {
        case .normal: return "Normal"
        case .multiply: return "Multiply"
        case .screen: return "Screen"
        case .overlay: return "Overlay"
        case .darken: return "Darken"
        case .lighten: return "Lighten"
        case .difference: return "Difference"
        case .add: return "Add"
        }
    }
}

struct TimelineLayerBorder: Codable, Equatable {
    var colorHex: String
    var width: Double
    var cornerRadius: Double

    init(colorHex: String = "#FFFFFF", width: Double = 2, cornerRadius: Double = 0) {
        self.colorHex = colorHex
        self.width = max(width.isFinite ? width : 0, 0)
        self.cornerRadius = max(cornerRadius.isFinite ? cornerRadius : 0, 0)
    }
}

struct TimelineLayerShadow: Codable, Equatable {
    var colorHex: String
    var opacity: Double
    var blurRadius: Double
    var offsetX: Double
    var offsetY: Double
    var isEnabled: Bool

    init(colorHex: String = "#000000", opacity: Double = 0.65, blurRadius: Double = 18, offsetX: Double = 0, offsetY: Double = 8, isEnabled: Bool = true) {
        self.colorHex = colorHex
        self.opacity = min(max(opacity.isFinite ? opacity : 0.65, 0), 1)
        self.blurRadius = max(blurRadius.isFinite ? blurRadius : 0, 0)
        self.offsetX = offsetX.isFinite ? offsetX : 0
        self.offsetY = offsetY.isFinite ? offsetY : 0
        self.isEnabled = isEnabled
    }
}

struct TimelineLayerPreset: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var transform: TimelineTransform
    var border: TimelineLayerBorder?
    var shadow: TimelineLayerShadow?
    var blendMode: TimelineBlendMode?
    var effects: [TimelineEffect]?
    var packageEffects: [TimelinePackageEffect]?
    var shape: TimelineShape?
    var textStyle: TimelineTextStyle?
    var createdAt: Date

    init(name: String, from layer: TimelineLayer) {
        self.id = UUID()
        self.name = name
        self.transform = layer.transform
        self.border = layer.border
        self.shadow = layer.shadow
        self.blendMode = layer.blendMode
        self.effects = layer.effects
        self.packageEffects = layer.packageEffects
        self.shape = layer.source == .shape ? layer.shape : nil
        self.textStyle = layer.source == .text ? layer.textStyle : nil
        self.createdAt = Date()
    }
}

enum TimelineTimeRemapInterpolation: String, Codable, CaseIterable {
    case nearest
    case frameBlend
}

struct TimelineLayer: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var trackIndex: Int
    var source: TimelineLayerSource
    var sourceMediaID: UUID?
    var precompositionID: UUID?
    var followsPrecompositionDuration: Bool?
    var shape: TimelineShape?
    var text: String?
    var clips: [TimelineClip]
    var transform: TimelineTransform
    var keyframes: [TimelineKeyframe]
    var timeRemapKeyframes: [TimelineKeyframe]?
    var timeRemapInterpolation: TimelineTimeRemapInterpolation?
    var textAnimators: [TimelineTextAnimator]?
    var startFrame: Int
    var durationFrames: Int
    var isVisible: Bool
    var isLocked: Bool
    var isSolo: Bool?
    var isShy: Bool?
    var parentLayerID: UUID?
    var matteSourceLayerID: UUID?
    var matteMode: TimelineMatteMode?
    var effects: [TimelineEffect]?
    var packageEffects: [TimelinePackageEffect]?
    var audioSettings: TimelineAudioSettings?
    var textStyle: TimelineTextStyle?
    var blendMode: TimelineBlendMode?
    var border: TimelineLayerBorder?
    var shadow: TimelineLayerShadow?

    init(
        id: UUID = UUID(),
        name: String,
        trackIndex: Int,
        source: TimelineLayerSource,
        sourceMediaID: UUID? = nil,
        precompositionID: UUID? = nil,
        followsPrecompositionDuration: Bool? = nil,
        shape: TimelineShape? = nil,
        text: String? = nil,
        clips: [TimelineClip] = [],
        transform: TimelineTransform = .identity,
        keyframes: [TimelineKeyframe] = [],
        timeRemapKeyframes: [TimelineKeyframe]? = nil,
        timeRemapInterpolation: TimelineTimeRemapInterpolation? = nil,
        textAnimators: [TimelineTextAnimator]? = nil,
        startFrame: Int = 0,
        durationFrames: Int = 900,
        isVisible: Bool = true,
        isLocked: Bool = false,
        isSolo: Bool = false,
        isShy: Bool = false,
        parentLayerID: UUID? = nil,
        matteSourceLayerID: UUID? = nil,
        matteMode: TimelineMatteMode? = nil,
        effects: [TimelineEffect]? = [],
        packageEffects: [TimelinePackageEffect]? = [],
        audioSettings: TimelineAudioSettings? = nil,
        textStyle: TimelineTextStyle? = nil,
        blendMode: TimelineBlendMode? = nil,
        border: TimelineLayerBorder? = nil,
        shadow: TimelineLayerShadow? = nil
    ) {
        self.id = id
        self.name = name
        self.trackIndex = trackIndex
        self.source = source
        self.sourceMediaID = sourceMediaID
        self.precompositionID = precompositionID
        self.followsPrecompositionDuration = followsPrecompositionDuration
        self.shape = shape
        self.text = text
        self.clips = clips
        self.transform = transform
        self.keyframes = keyframes.sorted { $0.frame < $1.frame }
        self.timeRemapKeyframes = timeRemapKeyframes?.sorted { $0.frame < $1.frame }
        self.timeRemapInterpolation = timeRemapKeyframes?.isEmpty == false ? (timeRemapInterpolation ?? .nearest) : nil
        self.textAnimators = textAnimators?.isEmpty == false ? textAnimators : nil
        self.startFrame = max(startFrame, 0)
        self.durationFrames = max(durationFrames, 1)
        self.isVisible = isVisible
        self.isLocked = isLocked
        self.isSolo = isSolo ? true : nil
        self.isShy = isShy ? true : nil
        self.parentLayerID = parentLayerID
        self.matteSourceLayerID = matteSourceLayerID
        self.matteMode = matteMode
        self.effects = effects
        self.packageEffects = packageEffects
        self.audioSettings = audioSettings
        self.textStyle = textStyle
        self.blendMode = blendMode
        self.border = border
        self.shadow = shadow
    }

    var endFrame: Int {
        let (durationEnd, overflow) = max(startFrame, 0).addingReportingOverflow(max(durationFrames, 0))
        let baseEnd = overflow ? Int.max : durationEnd
        return max(baseEnd, clips.map(\.endFrame).max() ?? baseEnd)
    }

    var displayKeyframes: [TimelineKeyframe] {
        let builtInEffectKeyframes = (effects ?? []).flatMap { effect in
            (effect.keyframes ?? []).map { keyframe in
                var displayKeyframe = keyframe
                displayKeyframe.property = "effect:\(effect.id.uuidString):\(effect.kind.rawValue):\(keyframe.property)"
                return displayKeyframe
            }
        }
        let packageEffectKeyframes = (packageEffects ?? []).flatMap { effect in
            (effect.keyframes ?? []).map { keyframe in
                var displayKeyframe = keyframe
                displayKeyframe.property = "effect:\(effect.id.uuidString):\(effect.packageID):\(keyframe.property)"
                return displayKeyframe
            }
        }
        let remapKeyframes = (timeRemapKeyframes ?? []).map { keyframe in
            var displayKeyframe = keyframe
            displayKeyframe.property = "timeRemap:\(keyframe.property)"
            return displayKeyframe
        }
        let audioKeyframes = (audioSettings?.volumeKeyframes ?? []).map { keyframe in
            var displayKeyframe = keyframe
            displayKeyframe.property = "audio:\(keyframe.property)"
            return displayKeyframe
        }
        let animatorKeyframes = (textAnimators ?? []).flatMap { animator in
            (animator.keyframes ?? []).map { keyframe in
                var displayKeyframe = keyframe
                displayKeyframe.property = "textAnimator:\(animator.id.uuidString):\(keyframe.property)"
                return displayKeyframe
            }
        }
        let shapeKeyframes = (shape?.operators ?? []).flatMap { operation in
            (operation.keyframes ?? []).map { keyframe in
                var displayKeyframe = keyframe
                displayKeyframe.property = "shapeOperator:\(operation.id.uuidString):\(keyframe.property)"
                return displayKeyframe
            }
        }
        return TimelineKeyframeEditing.canonicalized(
            keyframes
                + builtInEffectKeyframes
                + packageEffectKeyframes
                + remapKeyframes
                + audioKeyframes
                + animatorKeyframes
                + shapeKeyframes
        )
    }

    mutating func applyDisplayKeyframes(_ inputKeyframes: [TimelineKeyframe]) {
        let displayKeyframes = TimelineKeyframeEditing.canonicalized(inputKeyframes)
        var base: [TimelineKeyframe] = []
        var remap: [TimelineKeyframe] = []
        var audio: [TimelineKeyframe] = []
        var builtInEffects: [UUID: [TimelineKeyframe]] = [:]
        var packageEffectsByID: [UUID: [TimelineKeyframe]] = [:]
        var animators: [UUID: [TimelineKeyframe]] = [:]
        var shapeOperators: [UUID: [TimelineKeyframe]] = [:]

        for displayKeyframe in displayKeyframes {
            let parts = displayKeyframe.property.split(separator: ":", omittingEmptySubsequences: false)
            if parts.count >= 4, parts[0] == "effect",
               let effectID = UUID(uuidString: String(parts[1])) {
                var keyframe = displayKeyframe
                keyframe.property = parts.dropFirst(3).joined(separator: ":")
                if (effects ?? []).contains(where: { $0.id == effectID }) {
                    builtInEffects[effectID, default: []].append(keyframe)
                } else if (packageEffects ?? []).contains(where: { $0.id == effectID }) {
                    packageEffectsByID[effectID, default: []].append(keyframe)
                }
            } else if parts.count >= 2, parts[0] == "timeRemap" {
                var keyframe = displayKeyframe
                keyframe.property = parts.dropFirst().joined(separator: ":")
                remap.append(keyframe)
            } else if parts.count >= 2, parts[0] == "audio" {
                var keyframe = displayKeyframe
                keyframe.property = parts.dropFirst().joined(separator: ":")
                audio.append(keyframe)
            } else if parts.count >= 3, parts[0] == "textAnimator",
                      let animatorID = UUID(uuidString: String(parts[1])) {
                var keyframe = displayKeyframe
                keyframe.property = parts.dropFirst(2).joined(separator: ":")
                animators[animatorID, default: []].append(keyframe)
            } else if parts.count >= 3, parts[0] == "shapeOperator",
                      let operatorID = UUID(uuidString: String(parts[1])) {
                var keyframe = displayKeyframe
                keyframe.property = parts.dropFirst(2).joined(separator: ":")
                shapeOperators[operatorID, default: []].append(keyframe)
            } else {
                base.append(displayKeyframe)
            }
        }

        func ordered(_ values: [TimelineKeyframe]) -> [TimelineKeyframe] {
            values.sorted {
                if $0.frame != $1.frame { return $0.frame < $1.frame }
                if $0.property != $1.property { return $0.property < $1.property }
                return $0.id.uuidString < $1.id.uuidString
            }
        }

        keyframes = ordered(base)
        timeRemapKeyframes = remap.isEmpty ? nil : ordered(remap)
        timeRemapInterpolation = remap.isEmpty ? nil : (timeRemapInterpolation ?? .nearest)

        if audioSettings != nil || !audio.isEmpty {
            var settings = audioSettings ?? TimelineAudioSettings()
            settings.volumeKeyframes = audio.isEmpty ? nil : ordered(audio)
            audioSettings = settings
        }

        effects = effects?.map { effect in
            var updated = effect
            let values = builtInEffects[effect.id] ?? []
            updated.keyframes = values.isEmpty ? nil : ordered(values)
            return updated
        }
        packageEffects = packageEffects?.map { effect in
            var updated = effect
            let values = packageEffectsByID[effect.id] ?? []
            updated.keyframes = values.isEmpty ? nil : ordered(values)
            return updated
        }
        textAnimators = textAnimators?.map { animator in
            var updated = animator
            let values = animators[animator.id] ?? []
            updated.keyframes = values.isEmpty ? nil : ordered(values)
            return updated
        }
        if var updatedShape = shape {
            updatedShape.operators = updatedShape.operators?.map { operation in
                var updated = operation
                let values = shapeOperators[operation.id] ?? []
                updated.keyframes = values.isEmpty ? nil : ordered(values)
                return updated
            }
            shape = updatedShape
        }
    }

    mutating func rebaseKeyframes(from oldStartFrame: Int, to newStartFrame: Int) {
        let localFrameDelta = oldStartFrame - newStartFrame
        guard localFrameDelta != 0 else { return }

        func rebase(_ values: [TimelineKeyframe]?) -> [TimelineKeyframe]? {
            guard let values, !values.isEmpty else { return values }
            if localFrameDelta > 0 {
                let shifted = values.map { keyframe in
                    var updated = keyframe
                    updated.frame = TimelineEngine.destinationFrame(startFrame: keyframe.frame, offset: localFrameDelta)
                    return updated
                }
                return TimelineKeyframeEditing.canonicalized(shifted)
            }
            return TimelineKeyframeEditing.canonicalized(
                TimelineGraphEngine.rebasedKeyframes(values, after: -localFrameDelta)
            )
        }

        keyframes = rebase(keyframes) ?? []
        timeRemapKeyframes = rebase(timeRemapKeyframes)
        textAnimators = textAnimators?.map { animator in
            var updated = animator
            updated.keyframes = rebase(animator.keyframes)
            return updated
        }
        effects = effects?.map { effect in
            var updated = effect
            updated.keyframes = rebase(effect.keyframes)
            return updated
        }
        packageEffects = packageEffects?.map { effect in
            var updated = effect
            updated.keyframes = rebase(effect.keyframes)
            return updated
        }
        if var settings = audioSettings {
            settings.volumeKeyframes = rebase(settings.volumeKeyframes)
            audioSettings = settings
        }
        if var updatedShape = shape {
            updatedShape.operators = updatedShape.operators?.map { operation in
                var updated = operation
                updated.keyframes = rebase(operation.keyframes)
                return updated
            }
            shape = updatedShape
        }
    }

    mutating func regenerateKeyframeIDs() {
        func regenerated(_ values: [TimelineKeyframe]?) -> [TimelineKeyframe]? {
            values?.map { keyframe in
                var updated = keyframe
                updated.id = UUID()
                return updated
            }
        }

        keyframes = regenerated(keyframes) ?? []
        timeRemapKeyframes = regenerated(timeRemapKeyframes)
        textAnimators = textAnimators?.map { animator in
            var updated = animator
            updated.keyframes = regenerated(animator.keyframes)
            return updated
        }
        effects = effects?.map { effect in
            var updated = effect
            updated.keyframes = regenerated(effect.keyframes)
            return updated
        }
        packageEffects = packageEffects?.map { effect in
            var updated = effect
            updated.keyframes = regenerated(effect.keyframes)
            return updated
        }
        if var settings = audioSettings {
            settings.volumeKeyframes = regenerated(settings.volumeKeyframes)
            audioSettings = settings
        }
        if var updatedShape = shape {
            updatedShape.operators = updatedShape.operators?.map { operation in
                var updated = operation
                updated.keyframes = regenerated(operation.keyframes)
                return updated
            }
            shape = updatedShape
        }
    }

}

struct TimelineComposition: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var width: Int
    var height: Int
    var frameRate: Int
    var durationFrames: Int
    var minimumDurationFrames: Int
    var userDurationFrames: Int?
    var revision: Int
    var layers: [TimelineLayer]

    init(
        id: UUID = UUID(),
        name: String,
        width: Int,
        height: Int,
        frameRate: Int,
        durationFrames: Int,
        minimumDurationFrames: Int = 1,
        userDurationFrames: Int? = nil,
        revision: Int = 0,
        layers: [TimelineLayer] = []
    ) {
        self.id = id
        self.name = name
        self.width = min(max(width, 1), 3840)
        self.height = min(max(height, 1), 3840)
        self.frameRate = TimelineTimebase.normalizedFrameRate(frameRate)
        self.durationFrames = max(durationFrames, 1)
        self.minimumDurationFrames = max(minimumDurationFrames, 1)
        self.userDurationFrames = userDurationFrames.map { max($0, 1) }
        self.revision = max(revision, 0)
        self.layers = Self.stableTrackOrder(layers)
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, width, height, frameRate, durationFrames, minimumDurationFrames, userDurationFrames, revision, layers
    }

    var contentExtentFrames: Int {
        max(layers.map(\.endFrame).max() ?? 0, 1)
    }

    mutating func recalculateDuration() {
        durationFrames = max(max(contentExtentFrames, minimumDurationFrames), max(userDurationFrames ?? 0, 1))
    }

    static func stableTrackOrder(_ layers: [TimelineLayer]) -> [TimelineLayer] {
        layers.enumerated().sorted {
            if $0.element.trackIndex != $1.element.trackIndex {
                return $0.element.trackIndex < $1.element.trackIndex
            }
            return $0.offset < $1.offset
        }.map(\.element)
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        width = min(max(try values.decodeIfPresent(Int.self, forKey: .width) ?? 1, 1), 3840)
        height = min(max(try values.decodeIfPresent(Int.self, forKey: .height) ?? 1, 1), 3840)
        frameRate = TimelineTimebase.normalizedFrameRate(try values.decodeIfPresent(Int.self, forKey: .frameRate) ?? 30)
        durationFrames = max(try values.decodeIfPresent(Int.self, forKey: .durationFrames) ?? 1, 1)
        minimumDurationFrames = max(try values.decodeIfPresent(Int.self, forKey: .minimumDurationFrames) ?? 1, 1)
        userDurationFrames = try values.decodeIfPresent(Int.self, forKey: .userDurationFrames).map { max($0, 1) }
        if !values.contains(.userDurationFrames) {
            userDurationFrames = durationFrames
        }
        revision = max(try values.decodeIfPresent(Int.self, forKey: .revision) ?? 0, 0)
        layers = Self.stableTrackOrder(try values.decodeIfPresent([TimelineLayer].self, forKey: .layers) ?? [])
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(name, forKey: .name)
        try values.encode(width, forKey: .width)
        try values.encode(height, forKey: .height)
        try values.encode(frameRate, forKey: .frameRate)
        try values.encode(durationFrames, forKey: .durationFrames)
        try values.encode(minimumDurationFrames, forKey: .minimumDurationFrames)
        try values.encode(userDurationFrames, forKey: .userDurationFrames)
        try values.encode(revision, forKey: .revision)
        try values.encode(layers, forKey: .layers)
    }
}

struct TimelineProjectHistoryMemoryReport: Equatable {
    let undoSnapshotCount: Int
    let redoSnapshotCount: Int
    let estimatedSerializedBytes: Int
    let largestSnapshotBytes: Int
}

struct TimelineProjectHistory {
    private(set) var undoSnapshots: [EditorProject] = []
    private(set) var redoSnapshots: [EditorProject] = []

    private let maximumSnapshotCount = 60

    var canUndo: Bool { !undoSnapshots.isEmpty }
    var canRedo: Bool { !redoSnapshots.isEmpty }

    mutating func record(_ project: EditorProject) {
        guard undoSnapshots.last != project else { return }
        appendBounded(project, to: &undoSnapshots)
        redoSnapshots.removeAll(keepingCapacity: true)
    }

    mutating func recordTransaction(before: EditorProject, after: EditorProject) {
        guard before != after else { return }
        record(before)
    }

    mutating func undo(current: EditorProject) -> EditorProject? {
        guard let snapshot = undoSnapshots.popLast() else { return nil }
        if redoSnapshots.last != current {
            appendBounded(current, to: &redoSnapshots)
        }
        return snapshot
    }

    mutating func redo(current: EditorProject) -> EditorProject? {
        guard let snapshot = redoSnapshots.popLast() else { return nil }
        if undoSnapshots.last != current {
            appendBounded(current, to: &undoSnapshots)
        }
        return snapshot
    }

    mutating func reset() {
        undoSnapshots.removeAll(keepingCapacity: false)
        redoSnapshots.removeAll(keepingCapacity: false)
    }

    /// Diagnostic serialized-size estimate. This measures retained project payload size,
    /// not Swift heap usage or copy-on-write page sharing.
    func memoryReport() throws -> TimelineProjectHistoryMemoryReport {
        let encoder = JSONEncoder()
        var totalBytes = 0
        var largestSnapshotBytes = 0
        for snapshot in undoSnapshots + redoSnapshots {
            let byteCount = try encoder.encode(snapshot).count
            totalBytes += byteCount
            largestSnapshotBytes = max(largestSnapshotBytes, byteCount)
        }
        return TimelineProjectHistoryMemoryReport(
            undoSnapshotCount: undoSnapshots.count,
            redoSnapshotCount: redoSnapshots.count,
            estimatedSerializedBytes: totalBytes,
            largestSnapshotBytes: largestSnapshotBytes
        )
    }

    private func appendBounded(_ project: EditorProject, to snapshots: inout [EditorProject]) {
        snapshots.append(project)
        if snapshots.count > maximumSnapshotCount {
            snapshots.removeFirst(snapshots.count - maximumSnapshotCount)
        }
    }
}

enum TimelineEngine {
    static func nextAvailableTrackIndex(occupied: Set<Int>) -> Int {
        if let maximum = occupied.max(), maximum < Int.max {
            return max(maximum + 1, 0)
        }
        var candidate = 0
        while occupied.contains(candidate), candidate < Int.max {
            candidate += 1
        }
        return candidate
    }

    static func nextAvailableAudioTrackIndex(occupied: Set<Int>) -> Int {
        guard let minimum = occupied.min() else { return 0 }
        if minimum > Int.min { return minimum - 1 }
        var candidate = -1
        while occupied.contains(candidate), candidate > Int.min {
            candidate -= 1
        }
        return candidate
    }

    static func ensureClips(
        media: [MediaAsset],
        existing: [TimelineClip],
        frameRate: Int,
        defaultDurationFrames: Int,
        startFrame: Int = 0,
        reservedTrackIndices: Set<Int> = []
    ) -> [TimelineClip] {
        let fps = TimelineTimebase.normalizedFrameRate(frameRate)
        let duration = max(defaultDurationFrames, fps)
        let validMediaIDs = Set(media.map(\.id))
        let retained = existing.filter { validMediaIDs.contains($0.mediaID) }
        let grouped = Dictionary(grouping: retained, by: \.mediaID)
        var occupied = reservedTrackIndices.union(retained.map(\.trackIndex))

        return media.flatMap { asset -> [TimelineClip] in
            guard let existingClips = grouped[asset.id], !existingClips.isEmpty else {
                let trackIndex = nextAvailableTrackIndex(occupied: occupied)
                occupied.insert(trackIndex)
                return [TimelineClip(
                    mediaID: asset.id,
                    trackIndex: trackIndex,
                    startFrame: max(startFrame, 0),
                    durationFrames: duration
                )]
            }
            return existingClips.map { clip in
                var normalized = clip
                normalized.durationFrames = max(normalized.durationFrames, 1)
                normalized.playbackRate = normalized.playbackRate.isFinite
                    ? min(max(normalized.playbackRate, 0.05), 16)
                    : 1
                return normalized
            }
        }
    }

    static func toggleMarker(_ markers: [TimelineMarker], at frame: Int) -> [TimelineMarker] {
        let target = max(frame, 0)
        if markers.contains(where: { $0.frame == target }) {
            return markers.filter { $0.frame != target }.sorted { $0.frame < $1.frame }
        }
        return (markers + [TimelineMarker(frame: target)]).sorted { $0.frame < $1.frame }
    }

    static func isPreviewFrameFresh(renderedFrame: Int, playheadFrame: Int, frameRate: Int) -> Bool {
        guard renderedFrame >= 0, renderedFrame <= playheadFrame else { return false }
        return playheadFrame - renderedFrame <= max(frameRate / 15, 1)
    }

    static func timelineDurationFrames(for composition: TimelineComposition, minimumFrames: Int = 0) -> Int {
        let layerEnd = composition.layers.map(\.endFrame).max() ?? 0
        let clipEnd = composition.layers.flatMap(\.clips).map(\.endFrame).max() ?? 0
        return max(max(composition.durationFrames, layerEnd), max(clipEnd, max(minimumFrames, 1)))
    }

    static func insertionIndex(before targetID: UUID, movingLayerID: UUID, in displayOrder: [UUID]) -> Int? {
        guard let sourceIndex = displayOrder.firstIndex(of: movingLayerID),
              let targetIndex = displayOrder.firstIndex(of: targetID) else { return nil }
        return targetIndex - (sourceIndex < targetIndex ? 1 : 0)
    }

    static func reorderLayers(
        _ layers: [TimelineLayer],
        displayOrder: [UUID],
        movingLayerID: UUID,
        toIndex destinationIndex: Int
    ) -> [TimelineLayer] {
        let layerIDs = Set(layers.map(\.id))
        var order = displayOrder.filter { layerIDs.contains($0) }
        guard order.count == layers.count,
              let sourceIndex = order.firstIndex(of: movingLayerID) else { return layers }
        let movedID = order.remove(at: sourceIndex)
        order.insert(movedID, at: min(max(destinationIndex, 0), order.count))
        let trackIndices = Dictionary(uniqueKeysWithValues: order.enumerated().map {
            ($0.element, order.count - $0.offset - 1)
        })
        return layers.map { layer in
            var updated = layer
            guard let trackIndex = trackIndices[layer.id] else { return updated }
            updated.trackIndex = trackIndex
            updated.clips = layer.clips.map { clip in
                var updatedClip = clip
                updatedClip.trackIndex = trackIndex
                return updatedClip
            }
            return updated
        }.sorted { $0.trackIndex < $1.trackIndex }
    }

    static func destinationFrame(startFrame: Int, offset: Int) -> Int {
        let (result, overflow) = max(startFrame, 0).addingReportingOverflow(offset)
        if overflow { return offset >= 0 ? Int.max : 0 }
        return max(result, 0)
    }

    static func move(_ clip: TimelineClip, to startFrame: Int) -> TimelineClip {
        var moved = clip
        moved.startFrame = max(startFrame, 0)
        return moved
    }

    static func move(_ clip: TimelineClip, by offset: Int) -> TimelineClip {
        move(clip, to: destinationFrame(startFrame: clip.startFrame, offset: offset))
    }

    static func move(
        _ clip: TimelineClip,
        to startFrame: Int,
        adjacentClips: [TimelineClip],
        allowsOverlap: Bool = false
    ) -> TimelineClip? {
        guard !allowsOverlap else { return move(clip, to: startFrame) }
        let siblings = adjacentClips.filter { $0.id != clip.id }
        guard !siblings.contains(where: {
            $0.startFrame < clip.endFrame && $0.endFrame > clip.startFrame
        }) else { return nil }

        let previousEnd = siblings
            .filter { $0.endFrame <= clip.startFrame }
            .map(\.endFrame)
            .max() ?? 0
        let nextStart = siblings
            .filter { $0.startFrame >= clip.endFrame }
            .map(\.startFrame)
            .min() ?? Int.max
        let minimumStart = max(previousEnd, 0)
        let (maximumStart, overflow) = nextStart.subtractingReportingOverflow(max(clip.durationFrames, 1))
        guard !overflow else { return nil }
        let upperBound = max(maximumStart, 0)
        guard upperBound >= minimumStart else { return nil }
        return move(clip, to: min(max(startFrame, minimumStart), upperBound))
    }

    static func trimStart(
        _ clip: TimelineClip,
        to frame: Int,
        adjacentClips: [TimelineClip] = [],
        allowsOverlap: Bool = false
    ) -> TimelineClip? {
        let previousBoundary = allowsOverlap ? 0 : (adjacentClips
            .filter { $0.id != clip.id && $0.startFrame < clip.startFrame }
            .map(\.endFrame)
            .max() ?? 0)
        let newStartFrame = max(max(frame, 0), previousBoundary)
        guard newStartFrame >= clip.minimumStartFrame,
              newStartFrame < clip.endFrame else { return nil }
        let destinationDelta = newStartFrame - clip.startFrame
        if destinationDelta < 0, clip.reversesPlayback, clip.sourceDurationFrames == nil {
            return nil
        }
        guard let sourcePosition = clip.sourcePosition(atSignedDestinationOffset: destinationDelta) else {
            return nil
        }

        var trimmed = clip
        trimmed.startFrame = newStartFrame
        trimmed.sourceStartFrame = sourcePosition.frame
        trimmed.sourceFramePhase = sourcePosition.phase
        let requestedDuration = clip.endFrame - newStartFrame
        trimmed.durationFrames = requestedDuration
        if trimmed.sourceDurationFrames != nil {
            trimmed.durationFrames = min(requestedDuration, trimmed.maximumSourceBoundedDurationFrames)
        } else if destinationDelta >= 0 {
            trimmed.durationFrames = min(requestedDuration, max(clip.durationFrames - destinationDelta, 0))
        }
        guard trimmed.durationFrames > 0 else { return nil }
        return trimmed
    }

    static func trimEnd(
        _ clip: TimelineClip,
        to frame: Int,
        adjacentClips: [TimelineClip] = [],
        allowsOverlap: Bool = false
    ) -> TimelineClip? {
        let nextBoundary = allowsOverlap ? Int.max : (adjacentClips
            .filter { $0.id != clip.id && $0.startFrame > clip.startFrame }
            .map(\.startFrame)
            .min() ?? Int.max)
        let boundedFrame = min(frame, nextBoundary)
        let (newDuration, overflow) = boundedFrame.subtractingReportingOverflow(max(clip.startFrame, 0))
        guard !overflow, newDuration > 0 else { return nil }
        if newDuration > clip.durationFrames,
           clip.sourceDurationFrames == nil,
           !clip.reversesPlayback,
           !clip.holdsSourceFrame {
            return nil
        }

        let boundedDuration = min(newDuration, clip.maximumSourceBoundedDurationFrames)
        guard boundedDuration > 0 else { return nil }
        var trimmed = clip
        trimmed.durationFrames = boundedDuration
        return trimmed
    }

    static func split(_ clip: TimelineClip, at frame: Int) -> (TimelineClip, TimelineClip)? {
        guard frame > clip.startFrame, frame < clip.endFrame else { return nil }
        let (leftDuration, overflow) = frame.subtractingReportingOverflow(max(clip.startFrame, 0))
        guard !overflow, leftDuration > 0,
              leftDuration <= clip.maximumPlayableDurationFrames,
              let rightSourcePosition = clip.sourcePosition(atSignedDestinationOffset: leftDuration) else { return nil }

        var left = clip
        left.durationFrames = leftDuration
        var right = clip
        right.id = UUID()
        right.startFrame = frame
        right.sourceStartFrame = rightSourcePosition.frame
        right.sourceFramePhase = rightSourcePosition.phase
        let remainingDuration = max(clip.durationFrames - leftDuration, 0)
        right.durationFrames = min(remainingDuration, right.maximumPlayableDurationFrames)
        guard right.durationFrames > 0 else { return nil }
        return (left, right)
    }

    static func splitClipIntoNewLayer(_ clipID: UUID, at frame: Int, in composition: inout TimelineComposition) -> UUID? {
        guard let sourceIndex = composition.layers.firstIndex(where: { $0.clips.contains(where: { $0.id == clipID }) }),
              let clipIndex = composition.layers[sourceIndex].clips.firstIndex(where: { $0.id == clipID }) else {
            return nil
        }

        let sourceLayer = composition.layers[sourceIndex]
        guard TimelineFrameScheduler.canEditLayer(sourceLayer.id, in: composition) else { return nil }
        let originalClip = sourceLayer.clips[clipIndex]
        let carriesLayerFadeOut = originalClip.endFrame >= (sourceLayer.clips.map(\.endFrame).max() ?? originalClip.endFrame)
        guard let (leftClip, rightClip) = split(originalClip, at: frame) else { return nil }
        let splitLocalFrame = TimelineKeyframeEditing.localFrame(
            compositionFrame: frame,
            layerStartFrame: sourceLayer.startFrame
        )

        var updatedSource = sourceLayer
        updatedSource.clips[clipIndex] = leftClip
        if carriesLayerFadeOut, var audioSettings = updatedSource.audioSettings {
            audioSettings.fadeOutFrames = 0
            updatedSource.audioSettings = audioSettings
        }
        let sourceStart = updatedSource.clips.map(\.startFrame).min() ?? leftClip.startFrame
        let sourceEnd = updatedSource.clips.map(\.endFrame).max() ?? leftClip.endFrame
        updatedSource.startFrame = sourceStart
        updatedSource.durationFrames = max(sourceEnd - sourceStart, 1)

        let newTrackIndex = sourceLayer.trackIndex < Int.max
            ? sourceLayer.trackIndex + 1
            : nextAvailableTrackIndex(occupied: Set(composition.layers.map(\.trackIndex)))
        for index in composition.layers.indices where index != sourceIndex && composition.layers[index].trackIndex >= newTrackIndex {
            let shiftedTrackIndex = composition.layers[index].trackIndex + 1
            composition.layers[index].trackIndex = shiftedTrackIndex
            composition.layers[index].clips = composition.layers[index].clips.map { clip in
                var updated = clip
                updated.trackIndex = shiftedTrackIndex
                return updated
            }
        }

        let newLayerID = UUID()
        var right = rightClip
        right.mediaID = newLayerID
        right.trackIndex = newTrackIndex
        var splitLayer = TimelineLayer(
            id: newLayerID,
            name: "\(sourceLayer.name) Split",
            trackIndex: newTrackIndex,
            source: sourceLayer.source,
            sourceMediaID: newLayerID,
            precompositionID: sourceLayer.precompositionID,
            shape: sourceLayer.shape.map { shape in
                var updatedShape = shape
                updatedShape.operators = shape.operators?.map { operation in
                    var updatedOperation = operation
                    updatedOperation.keyframes = operation.keyframes.map {
                        TimelineGraphEngine.rebasedKeyframes($0, after: splitLocalFrame)
                    }
                    return updatedOperation
                }
                return updatedShape
            },
            text: sourceLayer.text,
            clips: [right],
            transform: sourceLayer.transform,
            keyframes: TimelineGraphEngine.rebasedKeyframes(
                sourceLayer.keyframes,
                after: splitLocalFrame
            ),
            timeRemapKeyframes: sourceLayer.timeRemapKeyframes.map {
                TimelineGraphEngine.rebasedKeyframes($0, after: splitLocalFrame)
            },
            timeRemapInterpolation: sourceLayer.timeRemapInterpolation,
            textAnimators: sourceLayer.textAnimators?.map { animator in
                var updated = animator
                updated.keyframes = animator.keyframes.map {
                    TimelineGraphEngine.rebasedKeyframes($0, after: splitLocalFrame)
                }
                return updated
            },
            startFrame: right.startFrame,
            durationFrames: right.durationFrames,
            isVisible: sourceLayer.isVisible,
            isLocked: sourceLayer.isLocked,
            parentLayerID: sourceLayer.parentLayerID,
            matteSourceLayerID: sourceLayer.matteSourceLayerID,
            matteMode: sourceLayer.matteMode,
            effects: sourceLayer.effects?.map { effect in
                var updated = effect
                updated.keyframes = effect.keyframes.map {
                    TimelineGraphEngine.rebasedKeyframes($0, after: splitLocalFrame)
                }
                return updated
            },
            packageEffects: sourceLayer.packageEffects?.map { effect in
                var updated = effect
                updated.keyframes = effect.keyframes.map {
                    TimelineGraphEngine.rebasedKeyframes($0, after: splitLocalFrame)
                }
                return updated
            },
            audioSettings: sourceLayer.audioSettings.map { settings in
                var updated = settings
                updated.fadeInFrames = 0
                if !carriesLayerFadeOut {
                    updated.fadeOutFrames = 0
                }
                updated.volumeKeyframes = settings.volumeKeyframes.map {
                    TimelineGraphEngine.rebasedKeyframes($0, after: splitLocalFrame)
                }
                return updated
            },
            textStyle: sourceLayer.textStyle,
            blendMode: sourceLayer.blendMode,
            border: sourceLayer.border,
            shadow: sourceLayer.shadow
        )
        splitLayer.regenerateKeyframeIDs()

        updatedSource.clips = updatedSource.clips.map { clip in
            var updated = clip
            updated.trackIndex = sourceLayer.trackIndex
            return updated
        }
        composition.layers[sourceIndex] = updatedSource
        composition.layers.append(splitLayer)
        composition.layers = TimelineComposition.stableTrackOrder(composition.layers)
        return newLayerID
    }

    static func pullToPlayhead(_ clips: [TimelineClip], frame: Int, preserveSpacing: Bool) -> [TimelineClip] {
        guard let earliest = clips.map(\.startFrame).min() else { return clips }
        let delta = max(frame, 0) - earliest
        return clips.map { clip in
            move(clip, to: preserveSpacing ? clip.startFrame + delta : frame)
        }
    }

    static func align(_ clips: [TimelineClip], edge: String) -> [TimelineClip] {
        guard !clips.isEmpty else { return clips }
        let overallLeft = clips.map(\.startFrame).min() ?? 0
        let overallRight = clips.map(\.endFrame).max() ?? overallLeft
        let overallCenter = (overallLeft + overallRight) / 2
        let groups = Dictionary(grouping: clips, by: \.mediaID)
        var result: [TimelineClip] = []

        for layerClips in groups.values {
            let left = layerClips.map(\.startFrame).min() ?? 0
            let right = layerClips.map(\.endFrame).max() ?? left
            let center = (left + right) / 2
            var offset = 0
            if edge == "left" { offset = overallLeft - left }
            if edge == "center" { offset = overallCenter - center }
            if edge == "right" { offset = overallRight - right }
            offset = max(offset, -left)

            for clip in layerClips {
                result.append(move(clip, to: clip.startFrame + offset))
            }
        }

        result.sort { first, second in
            if first.trackIndex != second.trackIndex { return first.trackIndex < second.trackIndex }
            return first.startFrame < second.startFrame
        }
        return result
    }

    static func nearestSnapCandidateFrame(_ frame: Int, candidates: [Int], tolerance: Int) -> Int? {
        let threshold = max(tolerance, 0)
        let nearest = candidates
            .filter { $0 >= 0 }
            .min { left, right in
                let leftDistance = abs(left - frame)
                let rightDistance = abs(right - frame)
                return leftDistance == rightDistance ? left < right : leftDistance < rightDistance
            }
        guard let nearest, abs(nearest - frame) <= threshold else { return nil }
        return nearest
    }

    static func snappedFrame(_ frame: Int, candidates: [Int], tolerance: Int) -> Int {
        nearestSnapCandidateFrame(frame, candidates: candidates, tolerance: tolerance) ?? max(frame, 0)
    }
    static func hasEmptyGaps(in clips: [TimelineClip]) -> Bool {
        let ordered = clips.sorted {
            if $0.startFrame == $1.startFrame { return $0.id.uuidString < $1.id.uuidString }
            return $0.startFrame < $1.startFrame
        }
        guard ordered.count > 1 else { return false }
        return zip(ordered, ordered.dropFirst()).contains { pair in
            pair.1.startFrame > pair.0.endFrame
        }
    }

    static func removeEmptyGaps(from clips: [TimelineClip]) -> [TimelineClip] {
        var ordered = clips.sorted {
            if $0.startFrame == $1.startFrame { return $0.id.uuidString < $1.id.uuidString }
            return $0.startFrame < $1.startFrame
        }
        guard ordered.count > 1 else { return ordered }

        var cursor = ordered[0].endFrame
        for index in 1..<ordered.count {
            if ordered[index].startFrame > cursor {
                ordered[index].startFrame = cursor
            }
            cursor = max(cursor, ordered[index].endFrame)
        }
        return ordered
    }

    static func addTransformKeyframes(
        to layer: TimelineLayer,
        at frame: Int,
        interpolation: TimelineInterpolation = .easeInOut
    ) -> TimelineLayer {
        var updated = layer
        let transform = layer.transform
        updated.keyframes = TimelineGraphEngine.addKeyframe(
            updated.keyframes,
            property: "anchor",
            frame: frame,
            values: [transform.anchorX, transform.anchorY],
            interpolation: interpolation
        )
        updated.keyframes = TimelineGraphEngine.addKeyframe(
            updated.keyframes,
            property: "position",
            frame: frame,
            values: [transform.positionX, transform.positionY],
            interpolation: interpolation
        )
        updated.keyframes = TimelineGraphEngine.addKeyframe(
            updated.keyframes,
            property: "scale",
            frame: frame,
            values: [transform.scaleX, transform.scaleY],
            interpolation: interpolation
        )
        updated.keyframes = TimelineGraphEngine.addKeyframe(
            updated.keyframes,
            property: "rotation",
            frame: frame,
            values: [transform.rotation],
            interpolation: interpolation
        )
        updated.keyframes = TimelineGraphEngine.addKeyframe(
            updated.keyframes,
            property: "opacity",
            frame: frame,
            values: [transform.opacity],
            interpolation: interpolation
        )
        return updated
    }

}

enum TimelineGraphEngine {
    struct BezierSegment {
        let start: (time: Double, value: Double)
        let control1: (time: Double, value: Double)
        let control2: (time: Double, value: Double)
        let end: (time: Double, value: Double)
    }

    final class Evaluator {
        private let points: [TimelineKeyframe]
        private let fallback: [Double]
        private let lock = NSLock()
        private var segmentIndex = 0

        fileprivate init(points: [TimelineKeyframe], fallback: [Double]) {
            self.points = points
            self.fallback = fallback
        }

        var isEmpty: Bool { points.isEmpty }

        func value(at frame: Double) -> [Double] {
            lock.lock()
            defer { lock.unlock() }
            guard frame.isFinite, let first = points.first else { return fallback }
            if frame <= Double(first.frame) { return first.values }
            guard let last = points.last else { return fallback }
            if frame >= Double(last.frame) { return last.values }
            guard points.count > 1 else { return first.values }
            var index = min(max(segmentIndex, 0), points.count - 2)
            while index > 0 && frame < Double(points[index].frame) { index -= 1 }
            while index < points.count - 2 && frame > Double(points[index + 1].frame) { index += 1 }
            segmentIndex = index
            let start = points[index]
            let end = points[index + 1]
            if start.isHold || start.interpolation == .hold { return start.values }
            if TimelineGraphEngine.usesSpatialPath(from: start, to: end) {
                return TimelineGraphEngine.spatialValue(from: start, to: end, at: frame)
            }
            let localTime = frame - Double(start.frame)
            let span = Double(max(end.frame - start.frame, 1))
            let count = min(start.values.count, end.values.count)
            guard count > 0 else { return fallback }
            if let preset = start.easingPreset, preset != .custom {
                let progress = TimelineGraphEngine.easingValue(preset, progress: min(max(localTime / span, 0), 1))
                return (0..<count).map { start.values[$0] + (end.values[$0] - start.values[$0]) * progress }
            }
            return (0..<count).map { component in
                let segment = TimelineGraphEngine.bezierSegment(from: start, to: end, dimension: component)
                let parameter = TimelineGraphEngine.solveBezierTime(frame, segment: segment)
                return TimelineGraphEngine.cubic(segment.start.value, segment.control1.value, segment.control2.value, segment.end.value, parameter)
            }
        }
    }

    private struct CompiledEvaluatorKey: Hashable {
        let compositionID: UUID
        let compositionRevision: Int
        let layerID: UUID
        let property: String
        let fallback: [Double]
        let forceHold: Bool
    }

    private static let compiledEvaluatorLock = NSLock()
    private static var compiledEvaluators: [CompiledEvaluatorKey: Evaluator] = [:]
    private static var compiledEvaluatorOrder: [CompiledEvaluatorKey] = []
    private static let maximumCompiledEvaluatorCount = ProcessInfo.processInfo.physicalMemory <= 4 * 1_024 * 1_024 * 1_024 ? 1_024 : 4_096

    static func compiledEvaluator(
        compositionID: UUID,
        compositionRevision: Int,
        layerID: UUID,
        property: String,
        keyframes: [TimelineKeyframe],
        fallback: [Double],
        forceHold: Bool = false
    ) -> Evaluator {
        let key = CompiledEvaluatorKey(
            compositionID: compositionID,
            compositionRevision: compositionRevision,
            layerID: layerID,
            property: property,
            fallback: fallback,
            forceHold: forceHold
        )
        compiledEvaluatorLock.lock()
        if let cached = compiledEvaluators[key] {
            compiledEvaluatorLock.unlock()
            return cached
        }

        // A new composition revision retires only obsolete revision entries.
        // Layer/property/fallback variants remain reusable within the current revision.
        let staleKeys = compiledEvaluators.keys.filter {
            $0.compositionID == compositionID &&
            $0.compositionRevision != compositionRevision
        }
        for staleKey in staleKeys {
            compiledEvaluators.removeValue(forKey: staleKey)
        }
        compiledEvaluatorOrder.removeAll { staleKeys.contains($0) }

        let propertyKeyframes = keyframes.filter { $0.property == property }
        let compiledKeyframes = forceHold
            ? propertyKeyframes.map {
                TimelineKeyframe(frame: $0.frame, property: $0.property, values: $0.values, interpolation: .hold)
            }
            : propertyKeyframes
        let evaluator = Evaluator(
            points: TimelineKeyframeEditing.canonicalized(compiledKeyframes),
            fallback: fallback
        )
        compiledEvaluators[key] = evaluator
        compiledEvaluatorOrder.append(key)
        while compiledEvaluatorOrder.count > maximumCompiledEvaluatorCount {
            let evicted = compiledEvaluatorOrder.removeFirst()
            compiledEvaluators.removeValue(forKey: evicted)
        }
        compiledEvaluatorLock.unlock()
        return evaluator
    }

    static func invalidateCompiledEvaluators(compositionID: UUID, layerID: UUID? = nil) {
        compiledEvaluatorLock.lock()
        let staleKeys = compiledEvaluators.keys.filter {
            $0.compositionID == compositionID && (layerID == nil || $0.layerID == layerID)
        }
        for key in staleKeys {
            compiledEvaluators.removeValue(forKey: key)
        }
        compiledEvaluatorOrder.removeAll { staleKeys.contains($0) }
        compiledEvaluatorLock.unlock()
    }

    static func makeEvaluator(keyframes: [TimelineKeyframe], property: String, fallback: [Double]) -> Evaluator {
        Evaluator(points: TimelineKeyframeEditing.canonicalized(keyframes.filter { $0.property == property }), fallback: fallback)
    }

    static func evaluate(keyframes: [TimelineKeyframe], property: String, at frame: Int, fallback: [Double]) -> [Double] {
        makeEvaluator(keyframes: keyframes, property: property, fallback: fallback).value(at: Double(frame))
    }

    static func evaluate(keyframes: [TimelineKeyframe], property: String, at frame: Double, fallback: [Double]) -> [Double] {
        makeEvaluator(keyframes: keyframes, property: property, fallback: fallback).value(at: frame)
    }

    /// Returns the signed property velocity in value-units per frame.
    /// Custom Bezier tracks use the exact dy/dx derivative of the evaluated cubic segment.
    static func velocity(keyframes: [TimelineKeyframe], property: String, at frame: Double, dimension: Int) -> Double {
        let points = TimelineKeyframeEditing.canonicalized(keyframes.filter { $0.property == property })
        guard frame.isFinite, dimension >= 0, points.count > 1,
              let first = points.first, let last = points.last,
              frame >= Double(first.frame), frame <= Double(last.frame) else { return 0 }

        var segmentIndex = points.count - 2
        for index in 0..<(points.count - 1) where frame <= Double(points[index + 1].frame) {
            segmentIndex = index
            break
        }
        let start = points[segmentIndex]
        let end = points[segmentIndex + 1]
        guard !start.isHold, start.interpolation != .hold else { return 0 }
        guard start.values.indices.contains(dimension), end.values.indices.contains(dimension) else { return 0 }
        if usesSpatialPath(from: start, to: end) {
            let components = spatialVelocityVector(from: start, to: end, at: frame)
            return components.indices.contains(dimension) ? components[dimension] : 0
        }

        if let preset = start.easingPreset, preset != .custom {
            let span = Double(max(end.frame - start.frame, 1))
            let progress = min(max((frame - Double(start.frame)) / span, 0), 1)
            let derivative = easingDerivative(preset, progress: progress)
            return (end.values[dimension] - start.values[dimension]) * derivative / span
        }

        let segment = bezierSegment(from: start, to: end, dimension: dimension)
        let parameter = solveBezierTime(frame, segment: segment)
        let dx = cubicDerivative(segment.start.time, segment.control1.time, segment.control2.time, segment.end.time, parameter)
        let dy = cubicDerivative(segment.start.value, segment.control1.value, segment.control2.value, segment.end.value, parameter)
        guard dx.isFinite, dy.isFinite, abs(dx) > 0.000000001 else { return 0 }
        let result = dy / dx
        return result.isFinite ? result : 0
    }

    private static func cubicDerivative(_ p0: Double, _ p1: Double, _ p2: Double, _ p3: Double, _ t: Double) -> Double {
        let inverse = 1 - t
        return 3 * inverse * inverse * (p1 - p0)
            + 6 * inverse * t * (p2 - p1)
            + 3 * t * t * (p3 - p2)
    }

    static func applySpatialBezierMode(
        _ mode: TimelineSpatialBezierMode,
        to keyframes: [TimelineKeyframe],
        property: String = "position",
        keyframeIDs: Set<UUID>? = nil
    ) -> [TimelineKeyframe] {
        var result = keyframes
        let indices = result.indices.filter { result[$0].property == property }.sorted {
            result[$0].frame < result[$1].frame
        }
        guard indices.count > 1 else { return result }

        for position in indices.indices {
            let index = indices[position]
            guard keyframeIDs == nil || keyframeIDs?.contains(result[index].id) == true else { continue }
            let previous = position > 0 ? result[indices[position - 1]] : nil
            let next = position + 1 < indices.count ? result[indices[position + 1]] : nil
            result[index].spatialBezierMode = mode
            if mode == .linear {
                result[index].spatialInTangent = nil
                result[index].spatialOutTangent = nil
                continue
            }
            if mode == .independent { continue }

            let dimensions = result[index].values.count
            let current = result[index].values
            let previousValues = (0..<dimensions).map { dimension in
                previous?.values.indices.contains(dimension) == true
                    ? previous?.values[dimension] ?? current[dimension]
                    : current[dimension]
            }
            let nextValues = (0..<dimensions).map { dimension in
                next?.values.indices.contains(dimension) == true
                    ? next?.values[dimension] ?? current[dimension]
                    : current[dimension]
            }
            let direction = (0..<dimensions).map { nextValues[$0] - previousValues[$0] }
            let directionLength = sqrt(direction.reduce(0) { $0 + $1 * $1 })
            let previousDistance = sqrt((0..<dimensions).reduce(0.0) { total, dimension in
                let delta = current[dimension] - previousValues[dimension]
                return total + delta * delta
            })
            let nextDistance = sqrt((0..<dimensions).reduce(0.0) { total, dimension in
                let delta = nextValues[dimension] - current[dimension]
                return total + delta * delta
            })
            let existingIncomingLength = sqrt((result[index].spatialInTangent ?? []).reduce(0) { $0 + $1 * $1 })
            let existingOutgoingLength = sqrt((result[index].spatialOutTangent ?? []).reduce(0) { $0 + $1 * $1 })
            let incomingLength = mode == .continuous && existingIncomingLength > 0
                ? existingIncomingLength
                : previousDistance / 3
            let outgoingLength = mode == .continuous && existingOutgoingLength > 0
                ? existingOutgoingLength
                : nextDistance / 3
            let incoming = direction.map { directionLength > 0 ? -$0 / directionLength * incomingLength : 0 }
            let outgoing = direction.map { directionLength > 0 ? $0 / directionLength * outgoingLength : 0 }
            result[index].spatialInTangent = previous == nil ? nil : incoming
            result[index].spatialOutTangent = next == nil ? nil : outgoing
        }
        return result
    }

    static func applyTemporalBezierMode(
        _ mode: TimelineTemporalBezierMode,
        to keyframes: [TimelineKeyframe],
        property: String,
        keyframeIDs: Set<UUID>? = nil
    ) -> [TimelineKeyframe] {
        var result = keyframes
        let indices = result.indices.filter { result[$0].property == property }.sorted {
            result[$0].frame < result[$1].frame
        }
        guard !indices.isEmpty else { return result }

        for position in indices.indices {
            let index = indices[position]
            guard keyframeIDs == nil || keyframeIDs?.contains(result[index].id) == true else { continue }
            var keyframe = result[index]
            keyframe.temporalBezierMode = mode
            guard mode != .independent else {
                result[index] = keyframe
                continue
            }

            let previous = position > 0 ? result[indices[position - 1]] : nil
            let next = position + 1 < indices.count ? result[indices[position + 1]] : nil
            guard previous != nil || next != nil else {
                result[index] = keyframe
                continue
            }
            for dimension in keyframe.values.indices {
                let current = keyframe.values[dimension]
                let previousValue = previous?.values.indices.contains(dimension) == true
                    ? previous?.values[dimension] ?? current : current
                let nextValue = next?.values.indices.contains(dimension) == true
                    ? next?.values[dimension] ?? current : current
                let previousSpan = Double(max(keyframe.frame - (previous?.frame ?? keyframe.frame), 1))
                let nextSpan = Double(max((next?.frame ?? keyframe.frame) - keyframe.frame, 1))
                let previousSlope = previous.map { _ in (current - previousValue) / previousSpan }
                let nextSlope = next.map { _ in (nextValue - current) / nextSpan }

                let tangent: Double
                switch (previousSlope, nextSlope) {
                case let (left?, right?):
                    if mode == .auto {
                        if left == 0 || right == 0 || left.sign != right.sign {
                            tangent = 0
                        } else {
                            let w1 = 2 * nextSpan + previousSpan
                            let w2 = nextSpan + 2 * previousSpan
                            let denominator = w1 / left + w2 / right
                            tangent = denominator.isFinite && abs(denominator) > 0.000000001
                                ? (w1 + w2) / denominator : 0
                        }
                    } else {
                        tangent = (left * nextSpan + right * previousSpan) / (previousSpan + nextSpan)
                    }
                case let (left?, nil): tangent = left
                case let (nil, right?): tangent = right
                case (nil, nil): tangent = 0
                }

                let incomingInfluence = keyframe.easeInInfluence.indices.contains(dimension)
                    ? keyframe.easeInInfluence[dimension] : 1.0 / 3.0
                let outgoingInfluence = keyframe.easeOutInfluence.indices.contains(dimension)
                    ? keyframe.easeOutInfluence[dimension] : 1.0 / 3.0
                keyframe.setEase(
                    dimension: dimension,
                    incomingSpeed: tangent,
                    incomingInfluence: incomingInfluence,
                    outgoingSpeed: tangent,
                    outgoingInfluence: outgoingInfluence
                )
                keyframe.temporalBezierMode = mode
            }
            if keyframe.spatialBezierMode != nil || keyframe.spatialInTangent != nil || keyframe.spatialOutTangent != nil {
                keyframe.spatialEaseInSpeed = nil
                keyframe.spatialEaseInInfluence = nil
                keyframe.spatialEaseOutSpeed = nil
                keyframe.spatialEaseOutInfluence = nil
            }
            result[index] = keyframe
        }
        return result
    }

    private static func spatialArcLength(from start: TimelineKeyframe, to end: TimelineKeyframe) -> Double {
        let controls = spatialPathControls(from: start, to: end)
        let dimensions = min(start.values.count, end.values.count)
        guard dimensions > 0 else { return 0 }
        var previous = start.values
        var length = 0.0
        for sample in 1...64 {
            let progress = Double(sample) / 64
            let current = (0..<dimensions).map { dimension in
                let from = start.values[dimension]
                let to = end.values[dimension]
                return cubic(
                    from,
                    from + controls.outgoing[dimension],
                    to + controls.incoming[dimension],
                    to,
                    progress
                )
            }
            length += vectorMagnitude(zip(previous, current).map { $1 - $0 })
            previous = current
        }
        return length.isFinite ? length : 0
    }

    static func reflowRovingKeyframes(_ keyframes: [TimelineKeyframe], property: String) -> [TimelineKeyframe] {
        var result = keyframes
        let indices = result.indices.filter { result[$0].property == property }.sorted {
            result[$0].frame < result[$1].frame
        }
        guard indices.count > 2 else { return result }
        result[indices[0]].isRoving = nil
        result[indices[indices.count - 1]].isRoving = nil
        let anchors = indices.filter { result[$0].isRoving != true }
        guard anchors.count > 1 else { return result }

        for pair in zip(anchors, anchors.dropFirst()) {
            let startIndex = pair.0
            let endIndex = pair.1
            let movingIndices = indices.filter {
                $0 > startIndex && $0 < endIndex && result[$0].isRoving == true
            }
            guard !movingIndices.isEmpty else { continue }
            let segmentIndices = [startIndex] + movingIndices + [endIndex]
            var distances: [Double] = []
            for segment in zip(segmentIndices, segmentIndices.dropFirst()) {
                let first = result[segment.0]
                let second = result[segment.1]
                let distance = usesSpatialPath(from: first, to: second)
                    ? spatialArcLength(from: first, to: second)
                    : vectorMagnitude(zip(first.values, second.values).map { $1 - $0 })
                distances.append(distance.isFinite ? distance : 0)
            }
            let totalDistance = distances.reduce(0, +)
            let frameSpan = max(result[endIndex].frame - result[startIndex].frame, movingIndices.count + 1)
            var cumulative = 0.0
            for position in movingIndices.indices {
                cumulative += distances[position]
                let fraction = totalDistance > 0
                    ? cumulative / totalDistance
                    : Double(position + 1) / Double(movingIndices.count + 1)
                let minimumFrame = result[segmentIndices[position]].frame + 1
                let remaining = movingIndices.count - position
                let maximumFrame = result[endIndex].frame - remaining
                let proposed = result[startIndex].frame + Int((Double(frameSpan) * fraction).rounded())
                result[movingIndices[position]].frame = min(max(proposed, minimumFrame), maximumFrame)
            }
        }

        return result.sorted {
            $0.frame == $1.frame ? $0.property < $1.property : $0.frame < $1.frame
        }
    }

    static func adaptiveSampleFrames(
        between boundaries: [Int],
        maximumInterval: Int = 6,
        tolerance: Double = 0.001,
        valueAt: (Int) -> Double
    ) -> [Int] {
        let ordered = Array(Set(boundaries.map { max($0, 0) })).sorted()
        guard ordered.count > 1 else { return ordered }
        let maximumStep = max(maximumInterval, 1)
        let allowedError = max(tolerance.isFinite ? tolerance : 0.001, 0)
        var samples = Set(ordered)
        var valueCache: [Int: Double] = [:]
        func sample(_ frame: Int) -> Double {
            if let cached = valueCache[frame] { return cached }
            let value = valueAt(frame)
            valueCache[frame] = value
            return value
        }
        func refine(_ lower: Int, _ upper: Int, depth: Int) {
            let span = upper - lower
            guard span > 1, depth < 63 else { return }
            let midpoint = lower + span / 2
            let probes: [Int]
            if span <= maximumStep {
                probes = Array((lower + 1)..<upper)
            } else {
                probes = Array(Set([lower + span / 4, midpoint, upper - span / 4]))
                    .filter { $0 > lower && $0 < upper }.sorted()
            }
            let startValue = sample(lower)
            let endValue = sample(upper)
            func linearValue(_ frame: Int) -> Double {
                let progress = Double(frame - lower) / Double(span)
                return startValue + (endValue - startValue) * progress
            }
            let deviations = probes.map { abs(sample($0) - linearValue($0)) }
            let maximumDeviation = deviations.contains(where: { !$0.isFinite }) ? Double.infinity : (deviations.max() ?? 0)
            guard span > maximumStep || maximumDeviation > allowedError else { return }
            samples.insert(midpoint)
            refine(lower, midpoint, depth: depth + 1)
            refine(midpoint, upper, depth: depth + 1)
        }
        for pair in zip(ordered, ordered.dropFirst()) { refine(pair.0, pair.1, depth: 0) }
        return samples.sorted()
    }

    static func curveProgress(_ progress: Double, allowsOvershoot: Bool) -> Double {
        guard progress.isFinite else { return 0 }
        return allowsOvershoot ? progress : min(max(progress, 0), 1)
    }

    static func easingValue(_ preset: TimelineEasingPreset, progress: Double) -> Double {
        let t = min(max(progress.isFinite ? progress : 0, 0), 1)
        guard t > 0, t < 1 else { return t }
        switch preset {
        case .custom, .linear:
            return t
        case .hold:
            return t >= 1 ? 1 : 0
        case .easeIn:
            return t * t * t
        case .easeOut:
            return 1 - pow(1 - t, 3)
        case .easeInOut:
            return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
        case .bounce:
            let n1 = 7.5625
            let d1 = 2.75
            if t < 1 / d1 { return n1 * t * t }
            if t < 2 / d1 {
                let shifted = t - 1.5 / d1
                return n1 * shifted * shifted + 0.75
            }
            if t < 2.5 / d1 {
                let shifted = t - 2.25 / d1
                return n1 * shifted * shifted + 0.9375
            }
            let shifted = t - 2.625 / d1
            return n1 * shifted * shifted + 0.984375
        case .elastic:
            if t == 0 || t == 1 { return t }
            return 1 + pow(2, -10 * t) * sin((t * 10 - 0.75) * (2 * .pi / 3))
        case .back:
            let c1 = 1.70158
            let c3 = c1 + 1
            return 1 + c3 * pow(t - 1, 3) + c1 * pow(t - 1, 2)
        case .steps:
            return t >= 1 ? 1 : floor(t * 6) / 6
        case .cyclic:
            return 0.5 - 0.5 * cos(2 * .pi * t)
        case .random:
            return t + sin(t * 31.4159265359) * sin(t * 7.13) * 0.04
        case .spring:
            return 1 - exp(-7 * t) * cos(12 * t)
        }
    }

    static func isSpatialProperty(_ property: String) -> Bool {
        let normalized = property.lowercased()
        return normalized.contains("position")
            || normalized.contains("anchor")
            || normalized.contains("point")
    }

    static func usesSpatialPath(from start: TimelineKeyframe, to end: TimelineKeyframe) -> Bool {
        start.spatialBezierMode != nil || end.spatialBezierMode != nil
            || start.spatialOutTangent != nil || end.spatialInTangent != nil
    }

    private static func spatialPathControls(
        from start: TimelineKeyframe,
        to end: TimelineKeyframe
    ) -> (outgoing: [Double], incoming: [Double]) {
        let dimensions = min(start.values.count, end.values.count)
        var outgoing: [Double] = []
        var incoming: [Double] = []
        for dimension in 0..<dimensions {
            let delta = end.values[dimension] - start.values[dimension]
            let linearHandle = delta / 3
            let outgoingHandle = start.spatialBezierMode == .linear
                ? linearHandle
                : (start.spatialOutTangent?.indices.contains(dimension) == true
                    ? start.spatialOutTangent?[dimension] ?? linearHandle
                    : linearHandle)
            // Incoming spatial tangents point from the control handle toward the keyframe.
            // Convert that direction into the control-point offset used by the cubic curve.
            let incomingHandle = end.spatialBezierMode == .linear
                ? -linearHandle
                : (end.spatialInTangent?.indices.contains(dimension) == true
                    ? -(end.spatialInTangent?[dimension] ?? linearHandle)
                    : -linearHandle)
            outgoing.append(outgoingHandle)
            incoming.append(incomingHandle)
        }
        return (outgoing, incoming)
    }

    private static func vectorMagnitude(_ values: [Double]) -> Double {
        sqrt(values.reduce(0) { $0 + $1 * $1 })
    }

    private static func optionalVectorMagnitude(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let magnitude = vectorMagnitude(values)
        return magnitude.isFinite ? magnitude : nil
    }

    private static func averageInfluence(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let finite = values.filter(\.isFinite)
        guard !finite.isEmpty else { return nil }
        return finite.reduce(0, +) / Double(finite.count)
    }

    static func spatialPathEndpointDerivativeMagnitude(
        from start: TimelineKeyframe,
        to end: TimelineKeyframe,
        outgoing: Bool
    ) -> Double {
        let controls = spatialPathControls(from: start, to: end)
        let tangent = outgoing ? controls.outgoing : controls.incoming
        let magnitude = vectorMagnitude(tangent) * 3
        return magnitude.isFinite ? magnitude : 0
    }

    static func spatialProgressSegment(from start: TimelineKeyframe, to end: TimelineKeyframe) -> BezierSegment {
        let span = Double(max(end.frame - start.frame, 1))
        let pathDistance = vectorMagnitude(zip(start.values, end.values).map { $1 - $0 })
        let outgoingPathDerivative = spatialPathEndpointDerivativeMagnitude(from: start, to: end, outgoing: true)
        let incomingPathDerivative = spatialPathEndpointDerivativeMagnitude(from: start, to: end, outgoing: false)
        let defaultOutgoingSpeed = outgoingPathDerivative > 0.000000001 ? pathDistance / span : 0
        let defaultIncomingSpeed = incomingPathDerivative > 0.000000001 ? pathDistance / span : 0
        let outgoingSpeed = start.spatialEaseOutSpeed
            ?? optionalVectorMagnitude(start.easeOutSpeed)
            ?? defaultOutgoingSpeed
        let incomingSpeed = end.spatialEaseInSpeed
            ?? optionalVectorMagnitude(end.easeInSpeed)
            ?? defaultIncomingSpeed
        let outgoingInfluence = min(max(
            start.spatialEaseOutInfluence ?? averageInfluence(start.easeOutInfluence) ?? 1.0 / 3.0,
            0
        ), 1)
        let incomingInfluence = min(max(
            end.spatialEaseInInfluence ?? averageInfluence(end.easeInInfluence) ?? 1.0 / 3.0,
            0
        ), 1)
        let totalInfluence = outgoingInfluence + incomingInfluence
        let scale = totalInfluence > 1 ? 1 / totalInfluence : 1
        let outgoingTime = span * outgoingInfluence * scale
        let incomingTime = span * incomingInfluence * scale
        // Temporal progress must not depend on the spatial curve's tangent magnitude.
        // Normalize endpoint speed by the segment's value distance, not its cubic derivative.
        let outgoingProgress = min(max(outgoingSpeed * outgoingTime / max(pathDistance, 0.000000001), -8), 8)
        let incomingProgress = min(max(incomingSpeed * incomingTime / max(pathDistance, 0.000000001), -8), 8)
        return BezierSegment(
            start: (Double(start.frame), 0),
            control1: (Double(start.frame) + outgoingTime, outgoingProgress),
            control2: (Double(end.frame) - incomingTime, 1 - incomingProgress),
            end: (Double(end.frame), 1)
        )
    }

    private static func legacyEasingValue(_ interpolation: TimelineInterpolation, progress: Double) -> Double {
        let t = min(max(progress, 0), 1)
        switch interpolation {
        case .linear: return t
        case .easeIn: return t * t
        case .easeOut: return 1 - (1 - t) * (1 - t)
        case .easeInOut: return 3 * t * t - 2 * t * t * t
        case .hold: return t >= 1 ? 1 : 0
        }
    }

    private static func legacyEasingDerivative(_ interpolation: TimelineInterpolation, progress: Double) -> Double {
        let t = min(max(progress, 0), 1)
        switch interpolation {
        case .linear: return 1
        case .easeIn: return 2 * t
        case .easeOut: return 2 * (1 - t)
        case .easeInOut: return 6 * t * (1 - t)
        case .hold: return 0
        }
    }

    static func spatialProgress(from start: TimelineKeyframe, to end: TimelineKeyframe, at frame: Double) -> Double {
        let span = Double(max(end.frame - start.frame, 1))
        let linearProgress = min(max((frame - Double(start.frame)) / span, 0), 1)
        if let preset = start.easingPreset, preset != .custom {
            return easingValue(preset, progress: linearProgress)
        }
        if let legacy = start.legacyInterpolation {
            return legacyEasingValue(legacy, progress: linearProgress)
        }
        let segment = spatialProgressSegment(from: start, to: end)
        let parameter = solveBezierTime(frame, segment: segment)
        return cubic(segment.start.value, segment.control1.value, segment.control2.value, segment.end.value, parameter)
    }

    private static func spatialProgressRate(from start: TimelineKeyframe, to end: TimelineKeyframe, at frame: Double) -> Double {
        let span = Double(max(end.frame - start.frame, 1))
        let linearProgress = min(max((frame - Double(start.frame)) / span, 0), 1)
        if let preset = start.easingPreset, preset != .custom {
            return easingDerivative(preset, progress: linearProgress) / span
        }
        if let legacy = start.legacyInterpolation {
            return legacyEasingDerivative(legacy, progress: linearProgress) / span
        }
        let segment = spatialProgressSegment(from: start, to: end)
        let parameter = solveBezierTime(frame, segment: segment)
        let dx = cubicDerivative(segment.start.time, segment.control1.time, segment.control2.time, segment.end.time, parameter)
        let dy = cubicDerivative(segment.start.value, segment.control1.value, segment.control2.value, segment.end.value, parameter)
        guard dx.isFinite, dy.isFinite, abs(dx) > 0.000000001 else { return 0 }
        let rate = dy / dx
        return rate.isFinite ? rate : 0
    }

    static func spatialValue(from start: TimelineKeyframe, to end: TimelineKeyframe, at frame: Double) -> [Double] {
        let controls = spatialPathControls(from: start, to: end)
        let progress = spatialProgress(from: start, to: end, at: frame)
        let dimensions = min(start.values.count, end.values.count)
        return (0..<dimensions).map { dimension in
            let from = start.values[dimension]
            let to = end.values[dimension]
            return cubic(
                from,
                from + controls.outgoing[dimension],
                to + controls.incoming[dimension],
                to,
                progress
            )
        }
    }

    private static func spatialVelocityVector(from start: TimelineKeyframe, to end: TimelineKeyframe, at frame: Double) -> [Double] {
        let controls = spatialPathControls(from: start, to: end)
        let progress = spatialProgress(from: start, to: end, at: frame)
        let progressRate = spatialProgressRate(from: start, to: end, at: frame)
        let dimensions = min(start.values.count, end.values.count)
        return (0..<dimensions).map { dimension in
            let from = start.values[dimension]
            let to = end.values[dimension]
            let pathDerivative = cubicDerivative(
                from,
                from + controls.outgoing[dimension],
                to + controls.incoming[dimension],
                to,
                progress
            )
            let velocity = pathDerivative * progressRate
            return velocity.isFinite ? velocity : 0
        }
    }

    static func spatialSpeedMagnitude(keyframes: [TimelineKeyframe], property: String = "position", at frame: Double) -> Double {
        let points = TimelineKeyframeEditing.canonicalized(keyframes.filter { $0.property == property })
        guard frame.isFinite, points.count > 1,
              let first = points.first, let last = points.last,
              frame >= Double(first.frame), frame <= Double(last.frame) else { return 0 }
        var segmentIndex = points.count - 2
        for index in 0..<(points.count - 1) where frame <= Double(points[index + 1].frame) {
            segmentIndex = index
            break
        }
        let start = points[segmentIndex]
        let end = points[segmentIndex + 1]
        if usesSpatialPath(from: start, to: end) {
            return vectorMagnitude(spatialVelocityVector(from: start, to: end, at: frame))
        }
        let dimensions = max(points.map { $0.values.count }.max() ?? 1, 1)
        let components = (0..<dimensions).map {
            velocity(keyframes: keyframes, property: property, at: frame, dimension: $0)
        }
        return vectorMagnitude(components)
    }

    /// Analytic derivative of normalized easing progress with respect to normalized time.
    /// Hold and Steps report zero between their discontinuities.
    static func easingDerivative(_ preset: TimelineEasingPreset, progress: Double) -> Double {
        guard progress.isFinite else { return 0 }
        let t = min(max(progress, 0), 1)
        switch preset {
        case .custom, .linear:
            return 1
        case .hold, .steps:
            return 0
        case .easeIn:
            return 3 * t * t
        case .easeOut:
            return 3 * (1 - t) * (1 - t)
        case .easeInOut:
            return t < 0.5 ? 12 * t * t : 12 * (1 - t) * (1 - t)
        case .bounce:
            let n1 = 7.5625
            let d1 = 2.75
            if t < 1 / d1 { return 2 * n1 * t }
            if t < 2 / d1 { return 2 * n1 * (t - 1.5 / d1) }
            if t < 2.5 / d1 { return 2 * n1 * (t - 2.25 / d1) }
            return 2 * n1 * (t - 2.625 / d1)
        case .elastic:
            let decayRate = 10.0 * Foundation.log(2.0)
            let angularRate = 20.0 * Double.pi / 3.0
            let phase = (t * 10.0 - 0.75) * (2.0 * Double.pi / 3.0)
            let decay = Foundation.exp(-decayRate * t)
            let oscillation = angularRate * Foundation.cos(phase) - decayRate * Foundation.sin(phase)
            return decay * oscillation
        case .back:
            let c1 = 1.70158
            let c3 = c1 + 1
            return 3 * c3 * (t - 1) * (t - 1) + 2 * c1 * (t - 1)
        case .cyclic:
            return Double.pi * sin(2 * Double.pi * t)
        case .random:
            let a = 31.4159265359
            let b = 7.13
            return 1 + 0.04 * (a * cos(a * t) * sin(b * t) + b * sin(a * t) * cos(b * t))
        case .spring:
            return exp(-7 * t) * (7 * cos(12 * t) + 12 * sin(12 * t))
        }
    }

    static func bezierSegment(
        from start: TimelineKeyframe,
        to end: TimelineKeyframe,
        dimension: Int,
        includeSpatialTangents: Bool = true
    ) -> BezierSegment {
        let span = Double(max(end.frame - start.frame, 1))
        let from = start.values.indices.contains(dimension) ? start.values[dimension] : 0
        let to = end.values.indices.contains(dimension) ? end.values[dimension] : from
        let slope = (to - from) / span
        let legacy = start.legacyInterpolation
        let outgoingSpeed = value(start.easeOutSpeed, dimension) ?? legacyOutgoingSpeed(legacy, slope: slope)
        let incomingSpeed = value(end.easeInSpeed, dimension) ?? legacyIncomingSpeed(legacy, slope: slope)
        let outgoingInfluence = min(max(value(start.easeOutInfluence, dimension) ?? (1.0 / 3.0), 0), 1)
        let incomingInfluence = min(max(value(end.easeInInfluence, dimension) ?? (1.0 / 3.0), 0), 1)
        let totalInfluence = outgoingInfluence + incomingInfluence
        let scale = totalInfluence > 1 ? 1 / totalInfluence : 1
        let outDT = span * outgoingInfluence * scale
        let inDT = span * incomingInfluence * scale
        let spatialOutgoing = includeSpatialTangents && start.property == "position"
            ? value(start.spatialOutTangent ?? [], dimension)
            : nil
        let spatialIncoming = includeSpatialTangents && start.property == "position"
            ? value(end.spatialInTangent ?? [], dimension)
            : nil
        return BezierSegment(
            start: (Double(start.frame), from),
            control1: (Double(start.frame) + outDT, from + (spatialOutgoing ?? outgoingSpeed * outDT)),
            control2: (Double(end.frame) - inDT, to + (spatialIncoming ?? -incomingSpeed * inDT)),
            end: (Double(end.frame), to)
        )
    }

    /// Moves a property track's local time origin forward while preserving the value at the new origin.
    static func rebasedKeyframes(_ keyframes: [TimelineKeyframe], after frame: Int) -> [TimelineKeyframe] {
        let offset = max(frame, 0)
        guard offset > 0, !keyframes.isEmpty else { return keyframes }
        var result: [TimelineKeyframe] = []

        func interpolate(
            _ first: (time: Double, value: Double),
            _ second: (time: Double, value: Double),
            _ progress: Double
        ) -> (time: Double, value: Double) {
            (
                time: first.time + (second.time - first.time) * progress,
                value: first.value + (second.value - first.value) * progress
            )
        }

        func assign(_ value: Double, dimension: Int, to values: inout [Double]) {
            guard value.isFinite, dimension >= 0 else { return }
            if values.count <= dimension {
                values.append(contentsOf: repeatElement(0, count: dimension + 1 - values.count))
            }
            values[dimension] = value
        }

        for (property, points) in Dictionary(grouping: keyframes, by: \.property) {
            let ordered = TimelineKeyframeEditing.canonicalized(points)
            var future = ordered.filter { $0.frame > offset }.map { point -> TimelineKeyframe in
                var shifted = point
                shifted.frame -= offset
                return shifted
            }

            if let exact = ordered.first(where: { $0.frame == offset }) {
                var boundary = exact
                boundary.frame = 0
                result.append(boundary)
            } else {
                let previous = ordered.last(where: { $0.frame < offset })
                let next = ordered.first(where: { $0.frame > offset })
                let fallback = previous?.values ?? ordered.first?.values ?? []
                let valueAtOrigin = evaluate(
                    keyframes: ordered,
                    property: property,
                    at: offset,
                    fallback: fallback
                )
                let isHold = previous?.isHold == true || previous?.interpolation == .hold
                var boundary = TimelineKeyframe(
                    frame: 0,
                    property: property,
                    values: valueAtOrigin,
                    isHold: isHold
                )

                if let previous, let next, !isHold,
                   previous.easingPreset == nil || previous.easingPreset == .custom,
                   let futureIndex = future.firstIndex(where: { $0.id == next.id }) {
                    var shiftedNext = future[futureIndex]
                    var boundarySpatialOut = boundary.spatialOutTangent ?? []
                    var nextSpatialIn = shiftedNext.spatialInTangent ?? []
                    let dimensions = min(previous.values.count, next.values.count)
                    for dimension in 0..<dimensions {
                        let segment = bezierSegment(from: previous, to: next, dimension: dimension)
                        let parameter = solveBezierTime(Double(offset - previous.frame), segment: segment)
                        let first = interpolate(segment.start, segment.control1, parameter)
                        let second = interpolate(segment.control1, segment.control2, parameter)
                        let third = interpolate(segment.control2, segment.end, parameter)
                        let fourth = interpolate(first, second, parameter)
                        let fifth = interpolate(second, third, parameter)
                        let split = interpolate(fourth, fifth, parameter)

                        boundary.values[dimension] = split.value
                        let remainingTime = max(segment.end.time - split.time, 0.000001)
                        let outgoingTime = max(fifth.time - split.time, 0.000001)
                        let incomingTime = max(segment.end.time - third.time, 0.000001)
                        let outgoingInfluence = min(max(outgoingTime / remainingTime, 0), 1)
                        let incomingInfluence = min(max(incomingTime / remainingTime, 0), 1)
                        boundary.setEase(
                            dimension: dimension,
                            outgoingSpeed: (fifth.value - split.value) / outgoingTime,
                            outgoingInfluence: outgoingInfluence
                        )
                        assign(
                            (segment.end.value - third.value) / incomingTime,
                            dimension: dimension,
                            to: &shiftedNext.easeInSpeed
                        )
                        assign(
                            incomingInfluence,
                            dimension: dimension,
                            to: &shiftedNext.easeInInfluence
                        )

                        if property == "position" {
                            assign(
                                fifth.value - split.value,
                                dimension: dimension,
                                to: &boundarySpatialOut
                            )
                            assign(
                                third.value - segment.end.value,
                                dimension: dimension,
                                to: &nextSpatialIn
                            )
                        }
                    }
                    if property == "position" {
                        boundary.spatialOutTangent = boundarySpatialOut
                        shiftedNext.spatialInTangent = nextSpatialIn
                    }
                    boundary.spatialBezierMode = previous.spatialBezierMode
                    future[futureIndex] = shiftedNext
                } else if !isHold {
                    let nextFrame = offset < Int.max ? offset + 1 : offset
                    let valueAfterOrigin = evaluate(
                        keyframes: ordered,
                        property: property,
                        at: nextFrame,
                        fallback: valueAtOrigin
                    )
                    for dimension in valueAtOrigin.indices {
                        let nextValue = valueAfterOrigin.indices.contains(dimension)
                            ? valueAfterOrigin[dimension]
                            : valueAtOrigin[dimension]
                        boundary.setEase(
                            dimension: dimension,
                            outgoingSpeed: nextValue - valueAtOrigin[dimension],
                            outgoingInfluence: 1.0 / 3.0
                        )
                    }
                }
                result.append(boundary)
            }
            result.append(contentsOf: future)
        }

        return result.sorted {
            $0.frame == $1.frame ? $0.property < $1.property : $0.frame < $1.frame
        }
    }

    static func offsetKeyframes(
        _ keyframes: [TimelineKeyframe],
        ids: Set<UUID>,
        frameDelta: Int,
        valueDelta: Double,
        dimension: Int
    ) -> [TimelineKeyframe] {
        guard !ids.isEmpty else { return keyframes }
        var result = keyframes
        for index in result.indices where ids.contains(result[index].id) {
            result[index].frame = TimelineEngine.destinationFrame(startFrame: result[index].frame, offset: frameDelta)
            if valueDelta.isFinite, valueDelta != 0, dimension >= 0 {
                if result[index].values.count <= dimension {
                    result[index].values.append(contentsOf: repeatElement(0, count: dimension + 1 - result[index].values.count))
                }
                result[index].values[dimension] += valueDelta
            }
        }
        return TimelineKeyframeEditing.canonicalized(result, preferring: ids)
    }

    static func addKeyframe(
        _ keyframes: [TimelineKeyframe],
        property: String,
        frame: Int,
        values: [Double],
        interpolation: TimelineInterpolation = .linear
    ) -> [TimelineKeyframe] {
        var result = TimelineKeyframeEditing.canonicalized(keyframes)
        let spatialTrack = isSpatialProperty(property)
        let inheritedSpatialMode = result
            .filter { $0.property == property && $0.spatialBezierMode != nil }
            .min { abs($0.frame - frame) < abs($1.frame - frame) }?
            .spatialBezierMode
        let defaultSpatialMode = spatialTrack ? (inheritedSpatialMode ?? .auto) : nil
        let initializeSpatialTrack = spatialTrack && inheritedSpatialMode == nil
        if let existingIndex = result.firstIndex(where: { $0.property == property && $0.frame == frame }) {
            result[existingIndex].values = values
            if result[existingIndex].spatialBezierMode == nil {
                result[existingIndex].spatialBezierMode = defaultSpatialMode
            }
        } else {
            result.append(TimelineKeyframe(
                frame: frame,
                property: property,
                values: values,
                interpolation: interpolation,
                spatialBezierMode: defaultSpatialMode
            ))
        }
        if initializeSpatialTrack {
            for index in result.indices where result[index].property == property {
                result[index].spatialBezierMode = .auto
            }
        }
        // Recompute spatial handles before roving so time is distributed along the actual path.
        for mode in [TimelineSpatialBezierMode.continuous, .auto] {
            let affectedIDs = Set(result.filter {
                $0.property == property && $0.spatialBezierMode == mode
            }.map(\.id))
            if !affectedIDs.isEmpty {
                result = applySpatialBezierMode(mode, to: result, property: property, keyframeIDs: affectedIDs)
            }
        }
        result = reflowRovingKeyframes(result, property: property)
        for mode in [TimelineTemporalBezierMode.continuous, .auto] {
            let affectedIDs = Set(result.filter {
                $0.property == property && $0.temporalBezierMode == mode
            }.map(\.id))
            if !affectedIDs.isEmpty {
                result = applyTemporalBezierMode(mode, to: result, property: property, keyframeIDs: affectedIDs)
            }
        }
        return TimelineKeyframeEditing.canonicalized(result)
    }

    private static func value(_ values: [Double], _ dimension: Int) -> Double? {
        values.indices.contains(dimension) ? values[dimension] : nil
    }

    private static func legacyOutgoingSpeed(_ mode: TimelineInterpolation?, slope: Double) -> Double {
        switch mode {
        case .some(.easeIn), .some(.hold): return 0
        case .some(.easeOut): return 2 * slope
        case .some(.easeInOut): return 0
        case .some(.linear), .none: return slope
        }
    }

    private static func legacyIncomingSpeed(_ mode: TimelineInterpolation?, slope: Double) -> Double {
        switch mode {
        case .some(.easeIn): return 2 * slope
        case .some(.easeOut), .some(.easeInOut), .some(.hold): return 0
        case .some(.linear), .none: return slope
        }
    }

    static func solveBezierTime(_ time: Double, segment: BezierSegment) -> Double {
        let target = min(max(time, segment.start.time), segment.end.time)
        let duration = segment.end.time - segment.start.time
        guard duration > 0 else { return 0 }
        let tolerance = max(duration * 0.000_000_1, 0.000_000_01)
        var lower = 0.0
        var upper = 1.0
        var parameter = min(max((target - segment.start.time) / duration, 0), 1)
        for _ in 0..<8 {
            let candidate = cubic(segment.start.time, segment.control1.time, segment.control2.time, segment.end.time, parameter)
            let error = candidate - target
            if abs(error) <= tolerance { return parameter }
            if error < 0 { lower = parameter } else { upper = parameter }
            let inverse = 1 - parameter
            let derivative = 3 * inverse * inverse * (segment.control1.time - segment.start.time)
                + 6 * inverse * parameter * (segment.control2.time - segment.control1.time)
                + 3 * parameter * parameter * (segment.end.time - segment.control2.time)
            let next = abs(derivative) > 0.000_000_001 ? parameter - error / derivative : .nan
            parameter = next.isFinite && next > lower && next < upper ? next : (lower + upper) * 0.5
        }
        for _ in 0..<20 {
            parameter = (lower + upper) * 0.5
            let candidate = cubic(segment.start.time, segment.control1.time, segment.control2.time, segment.end.time, parameter)
            let error = candidate - target
            if abs(error) <= tolerance { break }
            if error < 0 { lower = parameter } else { upper = parameter }
        }
        return parameter
    }

    static func cubic(_ p0: Double, _ p1: Double, _ p2: Double, _ p3: Double, _ t: Double) -> Double {
        let inverse = 1 - t
        return inverse * inverse * inverse * p0
            + 3 * inverse * inverse * t * p1
            + 3 * inverse * t * t * p2
            + t * t * t * p3
    }

    static func makeShapeLayer(
        name: String,
        kind: TimelineShapeKind,
        trackIndex: Int,
        durationFrames: Int,
        width: Double,
        height: Double,
        startFrame: Int = 0
    ) -> TimelineLayer {
        let shape = TimelineShape(kind: kind, width: width, height: height)
        return TimelineLayer(name: name, trackIndex: trackIndex, source: .shape, shape: shape, startFrame: max(startFrame, 0), durationFrames: durationFrames)
    }

    static func precompose(
        parent: inout TimelineComposition,
        selectedLayerIDs: Set<UUID>,
        name: String,
        matteMode: TimelineMatteMode? = nil,
        excludeTopLayer: Bool = false
    ) -> TimelineComposition? {
        let selected = parent.layers.enumerated()
            .filter { selectedLayerIDs.contains($0.element.id) }
            .sorted {
                if $0.element.trackIndex != $1.element.trackIndex {
                    return $0.element.trackIndex > $1.element.trackIndex
                }
                return $0.offset < $1.offset
            }
            .map(\.element)
        guard selected.count >= 2 else { return nil }

        let nestedLayers: [TimelineLayer]
        if excludeTopLayer {
            nestedLayers = Array(selected.dropFirst())
        } else if matteMode != nil {
            nestedLayers = Array(selected.dropLast())
        } else {
            nestedLayers = selected
        }
        guard !nestedLayers.isEmpty else { return nil }

        let start = nestedLayers.map(\.startFrame).min() ?? 0
        let end = nestedLayers.map(\.endFrame).max() ?? start + 1
        let nestedLayerIDs = Set(nestedLayers.map(\.id))
        let rebasedLayers = nestedLayers.map { source -> TimelineLayer in
            var layer = source
            layer.startFrame = max(layer.startFrame - start, 0)
            // Property keyframes are layer-local. Only layer and clip placement are rebased
            // into the new composition's coordinate space.
            layer.clips = layer.clips.map { clip in
                var adjusted = clip
                adjusted.startFrame = max(clip.startFrame - start, 0)
                return adjusted
            }
            if let parentID = layer.parentLayerID, !nestedLayerIDs.contains(parentID) {
                layer.parentLayerID = nil
            }
            if let matteID = layer.matteSourceLayerID, !nestedLayerIDs.contains(matteID) {
                layer.matteSourceLayerID = nil
                layer.matteMode = nil
            }
            return layer
        }
        let externalParentIDs = Set(nestedLayers.compactMap(\.parentLayerID).filter { !nestedLayerIDs.contains($0) })
        let inheritedParentID = externalParentIDs.count == 1 ? externalParentIDs.first : nil
        let nested = TimelineComposition(
            name: name,
            width: parent.width,
            height: parent.height,
            frameRate: parent.frameRate,
            durationFrames: max(end - start, 1),
            layers: rebasedLayers
        )

        let replacementTrack = nestedLayers.map(\.trackIndex).min() ?? selected.map(\.trackIndex).min() ?? 0
        var replacement = TimelineLayer(
            name: name,
            trackIndex: replacementTrack,
            source: .precomposition,
            precompositionID: nested.id,
            followsPrecompositionDuration: true,
            startFrame: start,
            durationFrames: max(end - start, 1),
            parentLayerID: inheritedParentID,
            matteSourceLayerID: matteMode == nil ? nil : (excludeTopLayer ? selected.first?.id : selected.last?.id),
            matteMode: matteMode
        )

        let removedIDs = Set(nestedLayers.map(\.id))
        parent.layers.removeAll { removedIDs.contains($0.id) }
        if matteMode == nil && !excludeTopLayer, let first = selected.first {
            replacement.trackIndex = first.trackIndex
        }
        parent.layers.append(replacement)
        parent.layers = TimelineComposition.stableTrackOrder(parent.layers)
        return nested
    }

    private static func normalizeAudioTrackOrder(
        in composition: inout TimelineComposition,
        audioMediaIDs: Set<UUID>
    ) {
        let visualMinimum = composition.layers
            .filter { layer in
                guard let mediaID = layer.sourceMediaID else { return true }
                return !audioMediaIDs.contains(mediaID)
            }
            .map(\.trackIndex)
            .min()
        guard let visualMinimum else { return }

        let audioLayers = composition.layers.enumerated()
            .filter { $0.element.sourceMediaID.map(audioMediaIDs.contains) ?? false }
            .sorted {
                if $0.element.trackIndex != $1.element.trackIndex {
                    return $0.element.trackIndex < $1.element.trackIndex
                }
                return $0.offset < $1.offset
            }
        guard !audioLayers.isEmpty,
              let highestAudioTrack = audioLayers.last?.element.trackIndex,
              highestAudioTrack >= visualMinimum,
              visualMinimum > Int.min + audioLayers.count else { return }

        let firstAudioTrack = visualMinimum - audioLayers.count
        for (offset, entry) in audioLayers.enumerated() {
            guard let index = composition.layers.firstIndex(where: { $0.id == entry.element.id }) else { continue }
            let trackIndex = firstAudioTrack + offset
            composition.layers[index].trackIndex = trackIndex
            composition.layers[index].clips = composition.layers[index].clips.map { clip in
                var updated = clip
                updated.trackIndex = trackIndex
                return updated
            }
        }
        composition.layers = TimelineComposition.stableTrackOrder(composition.layers)
    }

    static func insertMediaClip(
        _ sourceClip: TimelineClip,
        for asset: MediaAsset,
        into project: inout EditorProject,
        compositionID: UUID
    ) -> Bool {
        guard let compositionIndex = project.compositions.firstIndex(where: { $0.id == compositionID }) else {
            return false
        }
        let existingLayerIndex = project.compositions[compositionIndex].layers.firstIndex {
            $0.source == .media && $0.sourceMediaID == asset.id
        }
        let occupiedTracks = Set(project.compositions[compositionIndex].layers.map(\.trackIndex))
        let trackIndex: Int
        if let existingLayerIndex {
            trackIndex = project.compositions[compositionIndex].layers[existingLayerIndex].trackIndex
        } else if asset.kind == .audio {
            trackIndex = TimelineEngine.nextAvailableAudioTrackIndex(occupied: occupiedTracks)
        } else {
            trackIndex = TimelineEngine.nextAvailableTrackIndex(occupied: occupiedTracks)
        }
        var clip = sourceClip
        clip.trackIndex = trackIndex

        if let existingLayerIndex {
            var layer = project.compositions[compositionIndex].layers[existingLayerIndex]
            layer.clips.append(clip)
            let first = layer.clips.map(\.startFrame).min() ?? clip.startFrame
            let last = layer.clips.map(\.endFrame).max() ?? clip.endFrame
            layer.startFrame = first
            layer.durationFrames = max(last - first, 1)
            project.compositions[compositionIndex].layers[existingLayerIndex] = layer
        } else {
            let layer = TimelineLayer(
                id: asset.id,
                name: asset.originalName,
                trackIndex: trackIndex,
                source: .media,
                sourceMediaID: asset.id,
                clips: [clip],
                startFrame: clip.startFrame,
                durationFrames: clip.durationFrames
            )
            project.compositions[compositionIndex].layers.append(layer)
        }
        project.compositions[compositionIndex].layers = TimelineComposition.stableTrackOrder(
            project.compositions[compositionIndex].layers
        )

        if compositionID == project.rootCompositionID {
            project.clips.append(clip)
        }
        return true
    }

    /// Reconciles the legacy root clip list with root media layers in one deterministic operation.
    /// Root media-layer placement is authoritative once a layer exists; clip arrays are mirrored
    /// into that layer and normalized to its track index before the project snapshot is persisted.
    static func synchronizeRoot(project: inout EditorProject, incrementRevision: Bool = true) {
        guard let rootIndex = project.compositions.firstIndex(where: { $0.id == project.rootCompositionID }) else { return }
        var root = project.compositions[rootIndex]
        let originalRoot = root

        let nestedMediaIDs = Set(project.compositions
            .filter { $0.id != project.rootCompositionID }
            .flatMap { $0.layers.compactMap(\.sourceMediaID) })
        let groupedClips = Dictionary(grouping: project.clips, by: \.mediaID)
        let existingMediaLayers = root.layers.filter { $0.source == .media }
        let existingLayerTracks = Set(root.layers.map(\.trackIndex))
        var occupiedTracks = existingLayerTracks.union(project.clips.map(\.trackIndex))
        var usedMediaTracks = Set<Int>()
        var mediaLayers: [TimelineLayer] = []
        var synchronizedClips: [TimelineClip] = []

        for asset in project.media where project.timelineSchemaVersion >= 1 || !nestedMediaIDs.contains(asset.id) {
            let existingLayer = existingMediaLayers.first(where: { $0.sourceMediaID == asset.id })
            guard let projectClips = groupedClips[asset.id], !projectClips.isEmpty || existingLayer != nil else {
                continue
            }
            let sourceClips: [TimelineClip]
            if let existingLayer, !existingLayer.clips.isEmpty {
                sourceClips = existingLayer.clips
            } else {
                sourceClips = groupedClips[asset.id] ?? existingLayer?.clips ?? []
            }

            let trackIndex: Int
            if let existingLayer {
                trackIndex = existingLayer.trackIndex
            } else {
                trackIndex = TimelineEngine.nextAvailableTrackIndex(occupied: occupiedTracks.union(usedMediaTracks))
            }
            usedMediaTracks.insert(trackIndex)
            occupiedTracks.insert(trackIndex)

            let normalizedClips = sourceClips.map { clip -> TimelineClip in
                var normalized = clip
                normalized.trackIndex = trackIndex
                normalized.durationFrames = max(normalized.durationFrames, 1)
                normalized.playbackRate = normalized.playbackRate.isFinite
                    ? min(max(normalized.playbackRate, 0.05), 16)
                    : 1
                return normalized
            }
            synchronizedClips.append(contentsOf: normalizedClips)

            let first = normalizedClips.map(\.startFrame).min() ?? 0
            let last = normalizedClips.map(\.endFrame).max() ?? max(root.durationFrames, 1)
            var layer = existingLayer ?? TimelineLayer(
                id: asset.id,
                name: asset.originalName,
                trackIndex: trackIndex,
                source: .media,
                sourceMediaID: asset.id,
                clips: normalizedClips,
                startFrame: first,
                durationFrames: max(last - first, 1)
            )
            layer.name = asset.originalName
            layer.trackIndex = trackIndex
            layer.clips = normalizedClips
            layer.startFrame = first
            layer.durationFrames = max(last - first, 1)
            mediaLayers.append(layer)
        }

        var unplacedMediaLayers = mediaLayers
        let retainedOrder = root.layers.compactMap { original -> TimelineLayer? in
            guard original.source == .media else { return original }
            guard let mediaID = original.sourceMediaID,
                  let index = unplacedMediaLayers.firstIndex(where: { $0.sourceMediaID == mediaID }) else {
                return nil
            }
            return unplacedMediaLayers.remove(at: index)
        }
        root.layers = TimelineComposition.stableTrackOrder(retainedOrder + unplacedMediaLayers)
        let audioMediaIDs = Set(project.media.filter { $0.kind == .audio }.map(\.id))
        normalizeAudioTrackOrder(in: &root, audioMediaIDs: audioMediaIDs)
        let synchronizedTrackIndices = Dictionary(
            root.layers.compactMap { layer -> (UUID, Int)? in
                guard let mediaID = layer.sourceMediaID else { return nil }
                return (mediaID, layer.trackIndex)
            },
            uniquingKeysWith: { first, _ in first }
        )
        synchronizedClips = synchronizedClips.map { clip in
            guard let trackIndex = synchronizedTrackIndices[clip.mediaID] else { return clip }
            var updated = clip
            updated.trackIndex = trackIndex
            return updated
        }
        project.clips = synchronizedClips
        root.width = project.width
        root.height = project.height
        root.frameRate = TimelineTimebase.normalizedFrameRate(project.frameRate)
        if root.userDurationFrames == nil {
            root.userDurationFrames = TimelineTimebase.frame(for: project.duration, frameRate: project.frameRate)
        }
        root.recalculateDuration()

        if incrementRevision, root != originalRoot {
            root.revision = originalRoot.revision + 1
        }
        project.compositions[rootIndex] = root
    }

    static func precomposeProject(
        _ project: inout EditorProject,
        selectedLayerIDs: Set<UUID>,
        name: String,
        compositionID: UUID? = nil,
        matteMode: TimelineMatteMode? = nil,
        excludeTopLayer: Bool = false
    ) -> UUID? {
        let targetID = compositionID ?? project.rootCompositionID
        guard let rootIndex = project.compositions.firstIndex(where: { $0.id == targetID }) else { return nil }
        var parent = project.compositions[rootIndex]
        guard let nested = precompose(
            parent: &parent,
            selectedLayerIDs: selectedLayerIDs,
            name: name,
            matteMode: matteMode,
            excludeTopLayer: excludeTopLayer
        ) else { return nil }
        project.compositions[rootIndex] = parent
        project.compositions.append(nested)
        let nestedMediaIDs = Set(nested.layers.compactMap(\.sourceMediaID))
        project.clips.removeAll { nestedMediaIDs.contains($0.mediaID) }
        synchronizeRoot(project: &project, incrementRevision: false)
        invalidateCompositionAndAncestors(project: &project, compositionID: nested.id)
        return nested.id
    }

    static func addShape(
        to project: inout EditorProject,
        kind: TimelineShapeKind,
        name: String,
        compositionID: UUID? = nil,
        atFrame: Int = 0
    ) -> UUID? {
        let targetID = compositionID ?? project.rootCompositionID
        guard let rootIndex = project.compositions.firstIndex(where: { $0.id == targetID }) else { return nil }
        var root = project.compositions[rootIndex]
        let nextTrack = TimelineEngine.nextAvailableTrackIndex(occupied: Set(root.layers.map(\.trackIndex)))
        let layer = makeShapeLayer(
            name: name,
            kind: kind,
            trackIndex: nextTrack,
            durationFrames: max(root.durationFrames - max(atFrame, 0), 1),
            width: Double(root.width) * 0.35,
            height: Double(root.height) * 0.35,
            startFrame: atFrame
        )
        root.layers.append(layer)
        root.layers = TimelineComposition.stableTrackOrder(root.layers)
        project.compositions[rootIndex] = root
        invalidateCompositionAndAncestors(project: &project, compositionID: targetID)
        return layer.id
    }




    static func addElement(
        to project: inout EditorProject,
        source: TimelineLayerSource,
        name: String,
        compositionID: UUID? = nil,
        atFrame: Int = 0
    ) -> UUID? {
        let targetID = compositionID ?? project.rootCompositionID
        guard let index = project.compositions.firstIndex(where: { $0.id == targetID }) else { return nil }
        var composition = project.compositions[index]
        let layer = TimelineLayer(
            name: name,
            trackIndex: TimelineEngine.nextAvailableTrackIndex(occupied: Set(composition.layers.map(\.trackIndex))),
            source: source,
            startFrame: max(atFrame, 0),
            durationFrames: max(composition.durationFrames - max(atFrame, 0), 1)
        )
        composition.layers.append(layer)
        composition.layers = TimelineComposition.stableTrackOrder(composition.layers)
        project.compositions[index] = composition
        invalidateCompositionAndAncestors(project: &project, compositionID: targetID)
        return layer.id
    }


    static func groupLayers(
        in project: inout EditorProject,
        selectedLayerIDs: Set<UUID>,
        name: String = "Group",
        compositionID: UUID? = nil
    ) -> UUID? {
        let targetID = compositionID ?? project.rootCompositionID
        guard selectedLayerIDs.count >= 2,
              let index = project.compositions.firstIndex(where: { $0.id == targetID }) else { return nil }
        var composition = project.compositions[index]
        let selected = composition.layers.filter { selectedLayerIDs.contains($0.id) }
        guard selected.count >= 2, Set(selected.map(\.id)) == selectedLayerIDs,
              TimelineFrameScheduler.canEditLayers(selectedLayerIDs, in: composition),
              TimelineFrameScheduler.hierarchyIsValid(in: composition) else { return nil }
        let parentIDs = Set(selected.map(\.parentLayerID))
        guard parentIDs.count == 1 else { return nil }
        let commonParentID = selected.first?.parentLayerID
        let start = selected.map(\.startFrame).min() ?? 0
        let end = selected.map(\.endFrame).max() ?? start + 1
        let groupTrackIndex = TimelineEngine.nextAvailableTrackIndex(occupied: Set(composition.layers.map(\.trackIndex)))
        let group = TimelineLayer(
            name: name,
            trackIndex: groupTrackIndex,
            source: .group,
            startFrame: start,
            durationFrames: max(end - start, 1),
            parentLayerID: commonParentID
        )
        for layerIndex in composition.layers.indices where selectedLayerIDs.contains(composition.layers[layerIndex].id) {
            composition.layers[layerIndex].parentLayerID = group.id
        }
        composition.layers.append(group)
        composition.layers = TimelineComposition.stableTrackOrder(composition.layers)
        project.compositions[index] = composition
        invalidateCompositionAndAncestors(project: &project, compositionID: targetID)
        return group.id
    }

    static func parentLayers(
        in project: inout EditorProject,
        childLayerIDs: Set<UUID>,
        to parentLayerID: UUID,
        compositionID: UUID? = nil
    ) -> Bool {
        let targetID = compositionID ?? project.rootCompositionID
        guard !childLayerIDs.isEmpty,
              !childLayerIDs.contains(parentLayerID),
              let index = project.compositions.firstIndex(where: { $0.id == targetID }) else { return false }
        var composition = project.compositions[index]
        guard TimelineFrameScheduler.hierarchyIsValid(in: composition),
              TimelineFrameScheduler.canEditLayer(parentLayerID, in: composition),
              TimelineFrameScheduler.canEditLayers(childLayerIDs, in: composition),
              let parent = composition.layers.first(where: { $0.id == parentLayerID }),
              parent.source == .group || parent.source == .null,
              childLayerIDs.allSatisfy({ id in composition.layers.contains(where: { $0.id == id }) }) else { return false }

        for childID in childLayerIDs {
            var ancestorID: UUID? = parentLayerID
            var visited = Set<UUID>()
            while let current = ancestorID {
                if current == childID { return false }
                guard visited.insert(current).inserted else { return false }
                ancestorID = composition.layers.first(where: { $0.id == current })?.parentLayerID
            }
        }

        let changesParent = composition.layers.contains {
            childLayerIDs.contains($0.id) && $0.parentLayerID != parentLayerID
        }
        guard changesParent else { return true }
        for layerIndex in composition.layers.indices where childLayerIDs.contains(composition.layers[layerIndex].id) {
            composition.layers[layerIndex].parentLayerID = parentLayerID
        }
        project.compositions[index] = composition
        invalidateCompositionAndAncestors(project: &project, compositionID: targetID)
        return true
    }

    static func ungroupLayers(in project: inout EditorProject, groupLayerID: UUID, compositionID: UUID? = nil) -> Bool {
        let targetID = compositionID ?? project.rootCompositionID
        guard let index = project.compositions.firstIndex(where: { $0.id == targetID }) else { return false }
        var composition = project.compositions[index]
        guard TimelineFrameScheduler.hierarchyIsValid(in: composition),
              let group = composition.layers.first(where: { $0.id == groupLayerID }),
              group.source == .group,
              TimelineFrameScheduler.canEditLayer(groupLayerID, in: composition),
              group.transform == .identity,
              group.keyframes.isEmpty,
              group.effects?.isEmpty != false,
              group.packageEffects?.isEmpty != false,
              group.border == nil,
              group.shadow == nil,
              group.blendMode == nil,
              group.audioSettings == nil,
              group.timeRemapKeyframes?.isEmpty != false,
              group.textAnimators?.isEmpty != false,
              group.matteSourceLayerID == nil,
              group.matteMode == nil,
              group.shape == nil,
              group.text == nil,
              group.sourceMediaID == nil,
              group.precompositionID == nil,
              group.clips.isEmpty,
              group.timeRemapInterpolation == nil,
              group.textStyle == nil else { return false }
        let children = composition.layers.filter { $0.parentLayerID == groupLayerID }
        guard children.allSatisfy({ TimelineFrameScheduler.canEditLayer($0.id, in: composition) }) else { return false }
        composition.layers.removeAll { $0.id == groupLayerID }
        for i in composition.layers.indices where composition.layers[i].parentLayerID == groupLayerID {
            composition.layers[i].parentLayerID = group.parentLayerID
            if !group.isVisible { composition.layers[i].isVisible = false }
            if group.isSolo == true { composition.layers[i].isSolo = true }
            if group.isShy == true { composition.layers[i].isShy = true }
        }
        composition.layers = TimelineComposition.stableTrackOrder(composition.layers)
        guard TimelineFrameScheduler.hierarchyIsValid(in: composition) else { return false }
        project.compositions[index] = composition
        invalidateCompositionAndAncestors(project: &project, compositionID: targetID)
        return true
    }

    static func unparentLayers(
        in project: inout EditorProject,
        layerIDs: Set<UUID>,
        compositionID: UUID? = nil
    ) {
        let targetID = compositionID ?? project.rootCompositionID
        guard let index = project.compositions.firstIndex(where: { $0.id == targetID }) else { return }
        let hasParentedLayers = project.compositions[index].layers.contains {
            layerIDs.contains($0.id) && $0.parentLayerID != nil
        }
        guard hasParentedLayers,
              TimelineFrameScheduler.canEditLayers(layerIDs, in: project.compositions[index]) else { return }
        for layerIndex in project.compositions[index].layers.indices where layerIDs.contains(project.compositions[index].layers[layerIndex].id) {
            project.compositions[index].layers[layerIndex].parentLayerID = nil
        }
        invalidateCompositionAndAncestors(project: &project, compositionID: targetID)
    }

    static func addVectorPath(
        to project: inout EditorProject,
        points: [[Double]],
        name: String = "Vector Path",
        compositionID: UUID? = nil,
        atFrame: Int = 0
    ) -> UUID? {
        let targetID = compositionID ?? project.rootCompositionID
        guard let index = project.compositions.firstIndex(where: { $0.id == targetID }), points.count >= 2 else { return nil }
        var composition = project.compositions[index]
        let shape = TimelineShape(kind: .path, width: Double(composition.width), height: Double(composition.height), fillHex: "#57E99A", strokeHex: "#FFFFFF", strokeWidth: 5, points: points)
        let layer = TimelineLayer(name: name, trackIndex: TimelineEngine.nextAvailableTrackIndex(occupied: Set(composition.layers.map(\.trackIndex))), source: .shape, shape: shape, startFrame: max(atFrame, 0), durationFrames: max(composition.durationFrames - max(atFrame, 0), 1))
        composition.layers.append(layer)
        composition.layers = TimelineComposition.stableTrackOrder(composition.layers)
        project.compositions[index] = composition
        invalidateCompositionAndAncestors(project: &project, compositionID: targetID)
        return layer.id
    }

    static func addTextLayer(to project: inout EditorProject, text: String, compositionID: UUID? = nil, atFrame: Int = 0) -> UUID? {
        let targetID = compositionID ?? project.rootCompositionID
        guard let rootIndex = project.compositions.firstIndex(where: { $0.id == targetID }) else { return nil }
        var root = project.compositions[rootIndex]
        let nextTrack = TimelineEngine.nextAvailableTrackIndex(occupied: Set(root.layers.map(\.trackIndex)))
        let layer = TimelineLayer(
            name: text.isEmpty ? "Text" : text,
            trackIndex: nextTrack,
            source: .text,
            text: text,
            startFrame: max(atFrame, 0),
            durationFrames: max(root.durationFrames - max(atFrame, 0), 1)
        )
        root.layers.append(layer)
        root.layers = TimelineComposition.stableTrackOrder(root.layers)
        project.compositions[rootIndex] = root
        invalidateCompositionAndAncestors(project: &project, compositionID: targetID)
        return layer.id
    }

    static func removeMediaAsset(_ mediaID: UUID, from project: inout EditorProject) {
        let affectedLayers = project.compositions.flatMap(\.layers).filter { $0.sourceMediaID == mediaID }
        guard !project.compositions.contains(where: { composition in
            let affectedIDs = Set(affectedLayers.filter { layer in composition.layers.contains(where: { $0.id == layer.id }) }.map(\.id))
            return !affectedIDs.isEmpty && !TimelineFrameScheduler.canEditLayers(affectedIDs, in: composition)
        }) else { return }
        let layerIDs = Set(affectedLayers.map(\.id))
        removeTimelineLayers(
            layerIDs,
            from: &project,
            compositionID: project.rootCompositionID,
            mediaIDsToRemove: [mediaID]
        )
    }

    static func removeTimelineLayers(
        _ layerIDs: Set<UUID>,
        from project: inout EditorProject,
        compositionID: UUID,
        mediaIDsToRemove: Set<UUID> = []
    ) {
        guard let target = project.compositions.first(where: { $0.id == compositionID }) else { return }
        let selectedLayers = target.layers.filter {
            (layerIDs.contains($0.id) || $0.sourceMediaID.map(layerIDs.contains) == true) &&
            TimelineFrameScheduler.canEditLayer($0.id, in: target)
        }
        let resolvedLayerIDs = Set(selectedLayers.map(\.id))
        let mediaIDs = mediaIDsToRemove.union(selectedLayers.compactMap { layer in
            layer.source == .media ? layer.sourceMediaID : nil
        })
        let removedPrecompositionIDs = Set(selectedLayers.compactMap(\.precompositionID))
        project.media.removeAll { mediaIDs.contains($0.id) }
        project.clips.removeAll { mediaIDs.contains($0.mediaID) }

        var affectedCompositionIDs = Set<UUID>()
        for compositionIndex in project.compositions.indices {
            let originalLayers = project.compositions[compositionIndex].layers
            let removedIDs = Set(originalLayers.compactMap { layer -> UUID? in
                if project.compositions[compositionIndex].id == compositionID && resolvedLayerIDs.contains(layer.id) {
                    return layer.id
                }
                if let mediaID = layer.sourceMediaID, mediaIDs.contains(mediaID) {
                    return layer.id
                }
                return nil
            })
            var updatedLayers: [TimelineLayer] = []
            for original in originalLayers where !removedIDs.contains(original.id) {
                var layer = original
                if let parentID = layer.parentLayerID, removedIDs.contains(parentID) {
                    layer.parentLayerID = nil
                }
                let retainedClips = layer.clips.filter { !mediaIDs.contains($0.mediaID) }
                if retainedClips != layer.clips {
                    layer.clips = retainedClips
                    if retainedClips.isEmpty {
                        layer.durationFrames = 1
                    } else {
                        let first = retainedClips.map(\.startFrame).min() ?? 0
                        let last = retainedClips.map(\.endFrame).max() ?? first + 1
                        layer.startFrame = first
                        layer.durationFrames = max(last - first, 1)
                    }
                }
                updatedLayers.append(layer)
            }
            if updatedLayers != originalLayers {
                project.compositions[compositionIndex].layers = updatedLayers
                affectedCompositionIDs.insert(project.compositions[compositionIndex].id)
            }
        }

        let allCompositionIDs = Set(project.compositions.map(\.id))
        var candidateCompositionIDs = removedPrecompositionIDs.intersection(allCompositionIDs)
        while !candidateCompositionIDs.isEmpty {
            let survivingIDs = allCompositionIDs.subtracting(candidateCompositionIDs)
            let referencedBySurvivors = Set(project.compositions
                .filter { survivingIDs.contains($0.id) }
                .flatMap { $0.layers.compactMap(\.precompositionID) })
            let newlyRemovable = candidateCompositionIDs.subtracting(referencedBySurvivors)
            guard !newlyRemovable.isEmpty else { break }
            let childIDs = Set(project.compositions
                .filter { newlyRemovable.contains($0.id) }
                .flatMap { $0.layers.compactMap(\.precompositionID) })
                .intersection(allCompositionIDs)
            let nextCandidates = childIDs.subtracting(candidateCompositionIDs)
            if nextCandidates.isEmpty {
                candidateCompositionIDs = newlyRemovable
                break
            }
            candidateCompositionIDs.formUnion(nextCandidates)
        }
        let survivingCompositionIDs = allCompositionIDs.subtracting(candidateCompositionIDs)
        let referencedBySurvivors = Set(project.compositions
            .filter { survivingCompositionIDs.contains($0.id) }
            .flatMap { $0.layers.compactMap(\.precompositionID) })
        let removableCompositionIDs = candidateCompositionIDs.subtracting(referencedBySurvivors)
        project.compositions.removeAll { removableCompositionIDs.contains($0.id) }

        let rootBeforeSynchronization = project.compositions.first(where: { $0.id == project.rootCompositionID })
        synchronizeRoot(project: &project, incrementRevision: false)
        let rootAfterSynchronization = project.compositions.first(where: { $0.id == project.rootCompositionID })
        if rootBeforeSynchronization != rootAfterSynchronization {
            affectedCompositionIDs.insert(project.rootCompositionID)
        }
        invalidateCompositionsAndAncestors(project: &project, compositionIDs: affectedCompositionIDs)
    }

    static func setRootCompositionDuration(project: inout EditorProject, seconds: Double) {
        guard seconds.isFinite else { return }
        let configuredSeconds = min(max(seconds, 5), 600)
        let rootID = project.rootCompositionID
        guard let index = project.compositions.firstIndex(where: { $0.id == rootID }) else { return }
        let durationFrames = TimelineTimebase.frame(
            for: configuredSeconds,
            frameRate: project.compositions[index].frameRate
        )
        guard project.duration != configuredSeconds ||
            project.compositions[index].userDurationFrames != durationFrames else { return }
        project.duration = configuredSeconds
        project.compositions[index].userDurationFrames = durationFrames
        invalidateCompositionAndAncestors(project: &project, compositionID: rootID)
    }

    static func recalculateCompositionDuration(project: inout EditorProject, compositionID: UUID) {
        guard let index = project.compositions.firstIndex(where: { $0.id == compositionID }) else { return }
        project.compositions[index].recalculateDuration()
    }

    static func invalidate(_ composition: inout TimelineComposition) {
        composition.revision += 1
    }

    static func invalidateCompositionAndAncestors(project: inout EditorProject, compositionID: UUID) {
        invalidateCompositionsAndAncestors(project: &project, compositionIDs: [compositionID])
    }

    static func invalidateCompositionsAndAncestors(project: inout EditorProject, compositionIDs: Set<UUID>) {
        let validIDs = Set(project.compositions.map(\.id))
        var pending = compositionIDs.intersection(validIDs)
        guard !pending.isEmpty else { return }
        var changed = true
        while changed {
            changed = false
            for composition in project.compositions where !pending.contains(composition.id) {
                if composition.layers.contains(where: { $0.precompositionID.map(pending.contains) ?? false }) {
                    pending.insert(composition.id)
                    changed = true
                }
            }
        }

        let originalDurations = Dictionary(
            uniqueKeysWithValues: project.compositions.map { ($0.id, $0.durationFrames) }
        )
        var remaining = pending
        while !remaining.isEmpty {
            let leaves = Set(remaining.filter { compositionID in
                guard let composition = project.compositions.first(where: { $0.id == compositionID }) else {
                    return true
                }
                return !composition.layers.contains { layer in
                    layer.precompositionID.map(remaining.contains) ?? false
                }
            })
            let batch = leaves.isEmpty ? remaining : leaves

            for compositionID in batch {
                guard let index = project.compositions.firstIndex(where: { $0.id == compositionID }) else { continue }
                project.compositions[index].recalculateDuration()
                project.compositions[index].revision += 1
            }

            for childID in batch {
                guard let child = project.compositions.first(where: { $0.id == childID }),
                      let previousDuration = originalDurations[childID],
                      child.durationFrames != previousDuration else { continue }
                for parentIndex in project.compositions.indices where remaining.contains(project.compositions[parentIndex].id) && !batch.contains(project.compositions[parentIndex].id) {
                    for layerIndex in project.compositions[parentIndex].layers.indices
                    where project.compositions[parentIndex].layers[layerIndex].precompositionID == childID {
                        let parentLayer = project.compositions[parentIndex].layers[layerIndex]
                        let followsDuration = parentLayer.followsPrecompositionDuration ?? (parentLayer.durationFrames == previousDuration)
                        if followsDuration {
                            project.compositions[parentIndex].layers[layerIndex].durationFrames = child.durationFrames
                        }
                    }
                }
            }
            remaining.subtract(batch)
        }
    }
}
