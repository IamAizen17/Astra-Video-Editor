import Foundation

enum TimelineViewportFollowMode: String, Codable, CaseIterable {
    case off
    case centered
    case edge
}

/// Value-type viewport state. Timeline coordinates are derived from this single
/// state snapshot; playhead movement and viewport navigation remain independent.
struct TimelineViewportModel: Equatable {
    static let minimumZoomScale = 0.1
    static let maximumZoomScale = 64.0
    static let defaultPointsPerSecond = 34.0
    static let maximumTimeSeconds = Double(Int.max / 240)

    private(set) var centerTime: Double
    private(set) var offset: Double
    private(set) var zoomScale: Double
    private(set) var visibleTimeRange: ClosedRange<Double>
    private(set) var playheadFrame: Int
    private(set) var laneWidth: Double
    private(set) var isConfigured: Bool
    var followMode: TimelineViewportFollowMode

    init(
        centerTime: Double = 0,
        zoomScale: Double = 1,
        playheadFrame: Int = 0,
        followMode: TimelineViewportFollowMode = .off
    ) {
        let safeCenter = Self.clampedTime(centerTime)
        self.centerTime = safeCenter
        self.zoomScale = Self.clampedZoom(zoomScale)
        self.playheadFrame = max(playheadFrame, 0)
        self.followMode = followMode
        self.laneWidth = 1
        self.isConfigured = false
        self.offset = safeCenter
        self.visibleTimeRange = safeCenter...safeCenter
    }

    var pointsPerSecond: Double {
        Self.defaultPointsPerSecond * zoomScale
    }

    mutating func updateGeometry(laneWidth: Double, frameRate: Int, duration: Double) {
        let width = laneWidth.isFinite ? max(laneWidth, 1) : 1
        self.laneWidth = width
        self.isConfigured = true
        if followMode != .off {
            applyPlaybackFollow(frame: playheadFrame, frameRate: frameRate)
        } else {
            refreshVisibleRange()
        }
        clampToDuration(duration)
    }

    mutating func pan(horizontalPoints: Double) {
        guard horizontalPoints.isFinite else { return }
        followMode = .off
        setOffset(offset - horizontalPoints / max(pointsPerSecond, 0.001))
    }

    mutating func zoom(by factor: Double, anchorX: Double) {
        guard factor.isFinite, factor > 0, anchorX.isFinite else { return }
        let oldScale = zoomScale
        let newScale = Self.clampedZoom(oldScale * factor)
        guard newScale != oldScale else { return }
        let anchor = min(max(anchorX, 0), laneWidth)
        let anchoredTime = offset + anchor / max(Self.defaultPointsPerSecond * oldScale, 0.001)
        zoomScale = newScale
        setOffset(anchoredTime - anchor / max(pointsPerSecond, 0.001))
        followMode = .off
    }

    mutating func seek(to frame: Int) {
        playheadFrame = max(frame, 0)
    }

    mutating func updatePlayback(frame: Int, frameRate: Int) {
        playheadFrame = max(frame, 0)
        applyPlaybackFollow(frame: playheadFrame, frameRate: frameRate)
    }

    mutating func setFollowMode(_ mode: TimelineViewportFollowMode, frameRate: Int) {
        followMode = mode
        if mode != .off {
            applyPlaybackFollow(frame: playheadFrame, frameRate: frameRate)
        }
    }

    mutating func fit(range: ClosedRange<Double>, duration: Double, laneWidth: Double) {
        let lower = Self.clampedTime(range.lowerBound)
        let upper = max(Self.clampedTime(range.upperBound), lower + 1.0 / 240.0)
        self.laneWidth = laneWidth.isFinite ? max(laneWidth, 1) : 1
        let span = max(upper - lower, 1.0 / 240.0)
        zoomScale = Self.clampedZoom(self.laneWidth / (span * Self.defaultPointsPerSecond))
        centerTime = lower + span / 2
        setOffset(lower)
        followMode = .off
        clampToDuration(duration)
    }

    mutating func fitComposition(duration: Double, laneWidth: Double) {
        let end = max(Self.clampedTime(duration), 1.0 / 240.0)
        fit(range: 0...end, duration: end, laneWidth: laneWidth)
    }

    mutating func stepFrames(_ amount: Int) {
        let (next, overflow) = playheadFrame.addingReportingOverflow(amount)
        playheadFrame = overflow ? (amount >= 0 ? Int.max : 0) : max(next, 0)
    }

    mutating func stepSeconds(_ amount: Int, frameRate: Int) {
        let fps = max(frameRate, 1)
        let (delta, overflow) = amount.multipliedReportingOverflow(by: fps)
        stepFrames(overflow ? (amount >= 0 ? Int.max : Int.min) : delta)
    }

    mutating func autoScroll(pointerX: Double, edgeMargin: Double = 28, maximumStep: Double = 18) {
        guard pointerX.isFinite, edgeMargin.isFinite, maximumStep.isFinite,
              laneWidth > edgeMargin * 2, edgeMargin > 0 else { return }
        if pointerX < edgeMargin {
            let strength = min(max((edgeMargin - pointerX) / edgeMargin, 0), 1)
            pan(horizontalPoints: maximumStep * strength)
        } else if pointerX > laneWidth - edgeMargin {
            let strength = min(max((pointerX - (laneWidth - edgeMargin)) / edgeMargin, 0), 1)
            pan(horizontalPoints: -maximumStep * strength)
        }
    }

    func localFrameRange(relativeTo layerStartFrame: Int, frameRate: Int) -> ClosedRange<Double> {
        let lower = TimelineTimebase.frame(for: visibleTimeRange.lowerBound, frameRate: frameRate)
        let upper = TimelineTimebase.frame(for: visibleTimeRange.upperBound, frameRate: frameRate)
        let safeStart = max(layerStartFrame, 0)
        let localLower = max(lower - safeStart, 0)
        let localUpper = max(upper - safeStart, localLower + 1)
        return Double(localLower)...Double(localUpper)
    }

    func frame(atX x: Double, frameRate: Int) -> Int {
        let time = offset + x / max(pointsPerSecond, 0.001)
        return TimelineTimebase.frame(for: time, frameRate: frameRate)
    }

    func x(forFrame frame: Int, frameRate: Int) -> Double {
        (TimelineTimebase.seconds(for: frame, frameRate: frameRate) - offset) * pointsPerSecond
    }

    static func frame(fromTimecode value: String, frameRate: Int) -> Int? {
        let fps = TimelineTimebase.normalizedFrameRate(frameRate)
        let components = value.split(separator: ":", omittingEmptySubsequences: false)
        guard components.count == 4,
              let hours = Int(components[0]), let minutes = Int(components[1]),
              let seconds = Int(components[2]), let frames = Int(components[3]),
              hours >= 0, (0..<60).contains(minutes), (0..<60).contains(seconds),
              (0..<fps).contains(frames) else { return nil }
        let (hourFrames, hourOverflow) = hours.multipliedReportingOverflow(by: 3600 * fps)
        let (minuteFrames, minuteOverflow) = minutes.multipliedReportingOverflow(by: 60 * fps)
        let (secondFrames, secondOverflow) = seconds.multipliedReportingOverflow(by: fps)
        guard !hourOverflow, !minuteOverflow, !secondOverflow else { return nil }
        let (partial, partialOverflow) = hourFrames.addingReportingOverflow(minuteFrames)
        let (whole, wholeOverflow) = partial.addingReportingOverflow(secondFrames)
        let (result, resultOverflow) = whole.addingReportingOverflow(frames)
        return partialOverflow || wholeOverflow || resultOverflow ? nil : result
    }

    private mutating func applyPlaybackFollow(frame: Int, frameRate: Int) {
        guard followMode != .off else { return }
        let time = TimelineTimebase.seconds(for: frame, frameRate: frameRate)
        if followMode == .centered {
            centerTime = Self.clampedTime(time)
            setOffset(centerTime - laneWidth / (2 * max(pointsPerSecond, 0.001)))
        } else {
            let x = (time - offset) * pointsPerSecond
            let trailingThreshold = laneWidth * 0.85
            let leadingThreshold = laneWidth * 0.15
            if x > trailingThreshold {
                setOffset(time - laneWidth * 0.7 / pointsPerSecond)
            } else if x < leadingThreshold {
                setOffset(time - laneWidth * 0.3 / pointsPerSecond)
            }
        }
    }

    private mutating func clampToDuration(_ duration: Double) {
        let safeDuration = max(Self.clampedTime(duration), 0)
        let halfSpan = laneWidth / (2 * max(pointsPerSecond, 0.001))
        centerTime = min(max(centerTime, 0), safeDuration + halfSpan)
        setOffset(min(max(offset, -halfSpan), safeDuration))
    }

    private mutating func setOffset(_ value: Double) {
        let minimumOffset = -laneWidth / (2 * max(pointsPerSecond, 0.001))
        offset = Self.clampedTime(max(value, minimumOffset))
        centerTime = Self.clampedTime(offset + laneWidth / (2 * max(pointsPerSecond, 0.001)))
        refreshVisibleRange()
    }

    private mutating func refreshVisibleRange() {
        let safeScale = max(pointsPerSecond, 0.001)
        centerTime = Self.clampedTime(offset + laneWidth / (2 * safeScale))
        let left = Self.clampedTime(offset)
        let right = Self.clampedTime(offset + laneWidth / safeScale)
        visibleTimeRange = left...max(right, left)
    }

    private static func clampedTime(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, -maximumTimeSeconds), maximumTimeSeconds)
    }

    private static func clampedZoom(_ value: Double) -> Double {
        guard value.isFinite else { return 1 }
        return min(max(value, minimumZoomScale), maximumZoomScale)
    }
}

enum TimelineGestureOwner: String, CaseIterable, Equatable {
    case viewportPan
    case rulerScrub
    case clipMove
    case trim
    case trackReorder
    case rangeSelect
    case keyframeMove
    case verticalScroll
}

enum TimelineGesturePhase: Equatable {
    case idle
    case active
    case committed
    case cancelled
}

/// Enforces one mutating timeline gesture at a time and records its terminal phase.
struct TimelineGestureArbiter: Equatable {
    private(set) var owner: TimelineGestureOwner?
    private(set) var phase: TimelineGesturePhase = .idle

    @discardableResult
    mutating func begin(_ nextOwner: TimelineGestureOwner) -> Bool {
        guard owner == nil else { return owner == nextOwner }
        owner = nextOwner
        phase = .active
        return true
    }

    @discardableResult
    mutating func commit(_ completedOwner: TimelineGestureOwner) -> Bool {
        guard owner == completedOwner else { return false }
        owner = nil
        phase = .committed
        return true
    }

    @discardableResult
    mutating func cancel(_ cancelledOwner: TimelineGestureOwner) -> Bool {
        guard owner == cancelledOwner else { return false }
        owner = nil
        phase = .cancelled
        return true
    }
}

/// Stores the pre-gesture value so a cancelled interaction can restore it exactly.
struct TimelineGestureTransaction<Value: Equatable>: Equatable {
    private(set) var originalValue: Value?
    private(set) var previewValue: Value?

    var isActive: Bool { originalValue != nil }

    mutating func begin(with value: Value) -> Bool {
        guard originalValue == nil else { return false }
        originalValue = value
        previewValue = value
        return true
    }

    mutating func updatePreview(_ value: Value) {
        guard originalValue != nil else { return }
        previewValue = value
    }

    mutating func commit() -> Value? {
        let result = previewValue
        originalValue = nil
        previewValue = nil
        return result
    }

    mutating func cancel() -> Value? {
        let result = originalValue
        originalValue = nil
        previewValue = nil
        return result
    }
}
