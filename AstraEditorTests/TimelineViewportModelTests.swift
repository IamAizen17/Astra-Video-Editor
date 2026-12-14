import XCTest
@testable import AstraEditor

final class TimelineViewportModelTests: XCTestCase {
    func testPanChangesViewportWithoutMovingPlayhead() {
        var viewport = TimelineViewportModel(centerTime: 10, playheadFrame: 90)
        viewport.updateGeometry(laneWidth: 340, frameRate: 30, duration: 120)
        let frame = viewport.playheadFrame
        let originalCenter = viewport.centerTime
        viewport.pan(horizontalPoints: 68)
        XCTAssertEqual(viewport.playheadFrame, frame)
        XCTAssertLessThan(viewport.centerTime, originalCenter)
        XCTAssertEqual(viewport.followMode, .off)
    }

    func testPanCannotMoveTimelineBeforeFrameZero() {
        var viewport = TimelineViewportModel(centerTime: 0)
        viewport.updateGeometry(laneWidth: 400, frameRate: 30, duration: 60)
        viewport.pan(horizontalPoints: 10_000)
        XCTAssertEqual(viewport.centerTime, 0, accuracy: 0.000001)
        XCTAssertEqual(viewport.frame(atX: 200, frameRate: 30), 0)
    }

    func testRulerSeekDoesNotChangeViewportOffset() {
        var viewport = TimelineViewportModel(centerTime: 20, playheadFrame: 0)
        viewport.updateGeometry(laneWidth: 400, frameRate: 30, duration: 120)
        let offset = viewport.offset
        viewport.seek(to: 900)
        XCTAssertEqual(viewport.offset, offset, accuracy: 0.000001)
        XCTAssertEqual(viewport.playheadFrame, 900)
    }

    func testZoomKeepsGestureAnchorTimeStable() {
        var viewport = TimelineViewportModel(centerTime: 30)
        viewport.updateGeometry(laneWidth: 400, frameRate: 30, duration: 120)
        let anchorX = 85.0
        let anchorTime = viewport.offset + anchorX / viewport.pointsPerSecond
        viewport.zoom(by: 2.5, anchorX: anchorX)
        let updatedAnchorTime = viewport.offset + anchorX / viewport.pointsPerSecond
        XCTAssertEqual(updatedAnchorTime, anchorTime, accuracy: 0.000001)
    }

    func testPlaybackFollowModesAndManualNavigation() {
        var viewport = TimelineViewportModel(centerTime: 0, followMode: .centered)
        viewport.updateGeometry(laneWidth: 300, frameRate: 30, duration: 120)
        viewport.updatePlayback(frame: 900, frameRate: 30)
        XCTAssertEqual(viewport.centerTime, 30, accuracy: 0.000001)

        viewport.setFollowMode(.off, frameRate: 30)
        let manuallyChosenOffset = viewport.offset
        viewport.seek(to: 1_800)
        XCTAssertEqual(viewport.offset, manuallyChosenOffset, accuracy: 0.000001)

        viewport.setFollowMode(.edge, frameRate: 30)
        viewport.updatePlayback(frame: 3_600, frameRate: 30)
        XCTAssertTrue(viewport.visibleTimeRange.contains(120) || viewport.offset > manuallyChosenOffset)
    }

    func testFitCompositionAndSelectionRange() {
        var viewport = TimelineViewportModel()
        viewport.fitComposition(duration: 60, laneWidth: 360)
        XCTAssertEqual(viewport.visibleTimeRange.lowerBound, 0, accuracy: 0.000001)
        XCTAssertGreaterThanOrEqual(viewport.visibleTimeRange.upperBound, 60)

        viewport.fit(range: 12...18, duration: 60, laneWidth: 360)
        XCTAssertEqual(viewport.visibleTimeRange.lowerBound, 12, accuracy: 0.000001)
        XCTAssertEqual(viewport.visibleTimeRange.upperBound, 18, accuracy: 0.000001)
    }

    func testFrameAndSecondSteppingClampAndTimecodeRounding() {
        var viewport = TimelineViewportModel(playheadFrame: 0)
        viewport.stepFrames(-1)
        XCTAssertEqual(viewport.playheadFrame, 0)
        viewport.stepSeconds(2, frameRate: 30)
        XCTAssertEqual(viewport.playheadFrame, 60)
        viewport.stepFrames(1)
        XCTAssertEqual(viewport.playheadFrame, 61)
        XCTAssertEqual(TimelineViewportModel.frame(fromTimecode: "00:00:02:01", frameRate: 30), 61)
        XCTAssertNil(TimelineViewportModel.frame(fromTimecode: "00:60:00:00", frameRate: 30))
        XCTAssertNil(TimelineViewportModel.frame(fromTimecode: "00:00:00:30", frameRate: 30))
    }

    func testEdgeAutoScrollAndResponsiveGeometry() {
        var viewport = TimelineViewportModel(centerTime: 20)
        viewport.updateGeometry(laneWidth: 400, frameRate: 30, duration: 120)
        let initialOffset = viewport.offset
        viewport.autoScroll(pointerX: 395)
        XCTAssertGreaterThan(viewport.offset, initialOffset)

        let offset = viewport.offset
        viewport.updateGeometry(laneWidth: 220, frameRate: 30, duration: 120)
        XCTAssertEqual(viewport.offset, offset, accuracy: 0.000001)
        XCTAssertGreaterThan(viewport.visibleTimeRange.upperBound, viewport.visibleTimeRange.lowerBound)
    }

    func testSharedVisibleRangeMapsIntoLayerLocalGraphTime() {
        var viewport = TimelineViewportModel(centerTime: 10)
        viewport.fit(range: 8...12, duration: 30, laneWidth: 340)
        let localRange = viewport.localFrameRange(relativeTo: 120, frameRate: 30)
        XCTAssertEqual(localRange.lowerBound, 120)
        XCTAssertEqual(localRange.upperBound, 240)
    }

    func testVeryLongTimelineAndIntegerOverflowRemainBounded() {
        var viewport = TimelineViewportModel(centerTime: Double(Int.max), playheadFrame: Int.max)
        viewport.updateGeometry(laneWidth: 500, frameRate: 240, duration: Double(Int.max))
        viewport.zoom(by: 1_000_000, anchorX: 250)
        viewport.stepFrames(Int.max)
        XCTAssertLessThanOrEqual(viewport.centerTime, TimelineViewportModel.maximumTimeSeconds)
        XCTAssertEqual(viewport.playheadFrame, Int.max)
        XCTAssertTrue(viewport.visibleTimeRange.lowerBound.isFinite)
        XCTAssertTrue(viewport.visibleTimeRange.upperBound.isFinite)
    }
}
