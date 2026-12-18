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

        let center = viewport.centerTime
        viewport.updateGeometry(laneWidth: 220, frameRate: 30, duration: 120)
        XCTAssertEqual(viewport.centerTime, center, accuracy: 0.000001)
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

    func testAnchoredZoomRemainsStableAtBothLaneEdgesAcrossIncrementalUpdates() {
        for anchorX in [0.0, 200.0, 400.0] {
            var viewport = TimelineViewportModel(centerTime: 24)
            viewport.updateGeometry(laneWidth: 400, frameRate: 30, duration: 180)
            let anchoredTime = viewport.offset + anchorX / viewport.pointsPerSecond
            viewport.zoom(by: 1.4, anchorX: anchorX)
            viewport.zoom(by: 1.3, anchorX: anchorX)
            viewport.zoom(by: 1 / 1.2, anchorX: anchorX)
            let updatedTime = viewport.offset + anchorX / viewport.pointsPerSecond
            XCTAssertEqual(updatedTime, anchoredTime, accuracy: 0.000001)
        }
    }

    func testGeometryChangesPreserveViewportCenterTime() {
        var viewport = TimelineViewportModel(centerTime: 32, zoomScale: 1.5)
        viewport.updateGeometry(laneWidth: 420, frameRate: 30, duration: 240)
        let initialCenter = viewport.centerTime
        let initialOffset = viewport.offset

        XCTAssertEqual(initialCenter, 32, accuracy: 0.000001)

        viewport.updateGeometry(laneWidth: 220, frameRate: 30, duration: 240)
        XCTAssertEqual(viewport.centerTime, initialCenter, accuracy: 0.000001)
        XCTAssertNotEqual(viewport.offset, initialOffset)

        viewport.updateGeometry(laneWidth: 720, frameRate: 30, duration: 240)
        XCTAssertEqual(viewport.centerTime, initialCenter, accuracy: 0.000001)
        XCTAssertGreaterThan(viewport.visibleTimeRange.upperBound, viewport.visibleTimeRange.lowerBound)
    }

    func testInitialGeometryTreatsInitializerTimeAsViewportCenter() {
        var viewport = TimelineViewportModel(centerTime: 18, zoomScale: 2)
        viewport.updateGeometry(laneWidth: 360, frameRate: 30, duration: 120)

        XCTAssertEqual(viewport.centerTime, 18, accuracy: 0.000001)
        XCTAssertEqual(viewport.visibleTimeRange.lowerBound, 18 - 360 / (2 * viewport.pointsPerSecond), accuracy: 0.000001)
        XCTAssertEqual(viewport.visibleTimeRange.upperBound, 18 + 360 / (2 * viewport.pointsPerSecond), accuracy: 0.000001)
    }

    func testGestureArbiterRejectsConcurrentMutationsAndTracksCancellation() {
        var arbiter = TimelineInteractionController()
        XCTAssertTrue(arbiter.begin(.clipMove))
        XCTAssertEqual(arbiter.owner, .clipMove)
        XCTAssertEqual(arbiter.phase, .active)
        XCTAssertFalse(arbiter.begin(.viewportPan))
        XCTAssertFalse(arbiter.commit(.viewportPan))
        XCTAssertTrue(arbiter.cancel(.clipMove))
        XCTAssertNil(arbiter.owner)
        XCTAssertEqual(arbiter.phase, .cancelled)

        XCTAssertTrue(arbiter.begin(.rulerScrub))
        XCTAssertTrue(arbiter.commit(.rulerScrub))
        XCTAssertNil(arbiter.owner)
        XCTAssertEqual(arbiter.phase, .committed)
    }

    func testGestureTransactionRestoresSnapshotOnCancelAndKeepsPreviewOnCommit() {
        var transaction = TimelineGestureTransaction<TimelineViewportModel>()
        let original = TimelineViewportModel(centerTime: 12, playheadFrame: 90)
        var preview = original
        preview.pan(horizontalPoints: 68)

        XCTAssertTrue(transaction.begin(with: original))
        transaction.updatePreview(preview)
        XCTAssertEqual(transaction.cancel(), original)
        XCTAssertFalse(transaction.isActive)

        XCTAssertTrue(transaction.begin(with: original))
        transaction.updatePreview(preview)
        XCTAssertEqual(transaction.commit(), preview)
        XCTAssertFalse(transaction.isActive)
    }

    func testSharedTransformFrameDeltaSaturatesAtIntegerLimits() {
        var viewport = TimelineViewportModel(centerTime: 10)
        viewport.updateGeometry(laneWidth: 400, frameRate: 30, duration: 180)
        let transform = viewport.makeTransform(frameRate: 30)
        XCTAssertEqual(transform.frameDelta(forTranslation: Double.greatestFiniteMagnitude), Int.max)
        XCTAssertEqual(transform.frameDelta(forTranslation: -Double.greatestFiniteMagnitude), Int.min)
    }

    func testSharedViewportTransformAlignsTimelineAndGraphCoordinates() {
        var viewport = TimelineViewportModel(centerTime: 18, zoomScale: 1.7)
        viewport.updateGeometry(laneWidth: 420, frameRate: 30, duration: 180)

        let transform = viewport.makeTransform(frameRate: 30)
        let timelineLayout = TimelineCoordinateSpace(
            viewport: viewport,
            laneWidth: 420,
            frameRate: 30
        )

        for frame in [0, 30, 240, 540, 1_200] {
            let sharedX = transform.x(forFrame: frame)
            let timelineX = Double(timelineLayout.x(forFrame: frame, frameRate: 30))
            XCTAssertEqual(timelineX, sharedX, accuracy: 0.0001)
            XCTAssertEqual(transform.frame(atX: sharedX), frame)
        }

        XCTAssertEqual(
            transform.localFrameRange(relativeTo: 120),
            viewport.localFrameRange(relativeTo: 120, frameRate: 30)
        )
    }

    func testPinchZoomGestureHasExclusiveOwnershipAndCancellation() {
        var arbiter = TimelineInteractionController()
        XCTAssertTrue(arbiter.begin(.pinchZoom))
        XCTAssertFalse(arbiter.begin(.viewportPan))
        XCTAssertFalse(arbiter.begin(.clipMove))
        XCTAssertTrue(arbiter.cancel(.pinchZoom))
        XCTAssertNil(arbiter.owner)
        XCTAssertEqual(arbiter.phase, .cancelled)
    }
    func testPausedSeekKeepsCenteredFollowPlayheadAndViewportAligned() {
        var viewport = TimelineViewportModel(centerTime: 4, followMode: .centered)
        viewport.updateGeometry(laneWidth: 300, frameRate: 30, duration: 120)

        viewport.seek(to: 1_800, frameRate: 30)

        XCTAssertEqual(viewport.playheadFrame, 1_800)
        XCTAssertEqual(viewport.centerTime, 60, accuracy: 0.000001)
        XCTAssertEqual(viewport.x(forFrame: 1_800, frameRate: 30), 150, accuracy: 0.0001)
    }

    func testSeekDoesNotMoveViewportWhenFollowIsDisabled() {
        var viewport = TimelineViewportModel(centerTime: 12)
        viewport.updateGeometry(laneWidth: 300, frameRate: 30, duration: 120)
        let originalOffset = viewport.offset

        viewport.seek(to: 1_800, frameRate: 30)

        XCTAssertEqual(viewport.playheadFrame, 1_800)
        XCTAssertEqual(viewport.offset, originalOffset, accuracy: 0.000001)
    }

    func testSameFrameSeekStillReconcilesCenteredViewport() {
        var viewport = TimelineViewportModel(centerTime: 4, playheadFrame: 1_800, followMode: .centered)
        viewport.updateGeometry(laneWidth: 300, frameRate: 30, duration: 120)
        viewport.pan(horizontalPoints: 34)
        viewport.setFollowMode(.centered, frameRate: 30)

        viewport.seek(to: 1_800, frameRate: 30)

        XCTAssertEqual(viewport.centerTime, 60, accuracy: 0.000001)
        XCTAssertEqual(viewport.x(forFrame: 1_800, frameRate: 30), 150, accuracy: 0.0001)
    }

    func testCenteredPlaybackFollowKeepsPlayheadAtExactLaneCenter() {
        var viewport = TimelineViewportModel(centerTime: 8, followMode: .centered)
        viewport.updateGeometry(laneWidth: 360, frameRate: 60, duration: 120)
        viewport.updatePlayback(frame: 1_200, frameRate: 60)

        XCTAssertEqual(viewport.centerTime, 20, accuracy: 0.000001)
        XCTAssertEqual(viewport.x(forFrame: viewport.playheadFrame, frameRate: 60), 180, accuracy: 0.0001)

        viewport.updateGeometry(laneWidth: 220, frameRate: 60, duration: 120)
        XCTAssertEqual(viewport.centerTime, 20, accuracy: 0.000001)
        XCTAssertEqual(viewport.x(forFrame: viewport.playheadFrame, frameRate: 60), 110, accuracy: 0.0001)
    }

    func testZoomOverflowSaturatesAtMaximumScale() {
        var viewport = TimelineViewportModel(centerTime: 10, zoomScale: 2)
        viewport.updateGeometry(laneWidth: 400, frameRate: 30, duration: 120)

        viewport.zoom(by: Double.greatestFiniteMagnitude, anchorX: 200)

        XCTAssertEqual(viewport.zoomScale, TimelineViewportModel.maximumZoomScale)
    }

    func testAutoScrollRejectsNegativeMaximumStep() {
        var viewport = TimelineViewportModel(centerTime: 20)
        viewport.updateGeometry(laneWidth: 400, frameRate: 30, duration: 120)
        let originalOffset = viewport.offset

        viewport.autoScroll(pointerX: 395, maximumStep: -18)

        XCTAssertEqual(viewport.offset, originalOffset, accuracy: 0.000001)
    }

    func testFrameRateRebaseKeepsSeekTimeAccurateWithoutMovingFollowOffViewport() {
        var viewport = TimelineViewportModel(centerTime: 12, playheadFrame: 360)
        viewport.updateGeometry(laneWidth: 300, frameRate: 30, duration: 120)
        let originalOffset = viewport.offset
        let currentTime = TimelineTimebase.seconds(for: 360, frameRate: 30)
        let rebasedFrame = TimelineTimebase.frame(for: currentTime, frameRate: 60)

        viewport.seek(to: rebasedFrame, frameRate: 60)

        XCTAssertEqual(viewport.playheadFrame, 720)
        XCTAssertEqual(viewport.offset, originalOffset, accuracy: 0.000001)
    }

    func testDurationUpdateClampsViewportToNewCompositionEnd() {
        var viewport = TimelineViewportModel(centerTime: 80)
        viewport.updateGeometry(laneWidth: 300, frameRate: 30, duration: 120)

        viewport.updateGeometry(laneWidth: 300, frameRate: 30, duration: 20)

        XCTAssertEqual(viewport.offset, 20, accuracy: 0.000001)
        XCTAssertEqual(viewport.visibleTimeRange.lowerBound, 20, accuracy: 0.000001)
    }

    func testTransformClampsExtremeTimeBeforeConvertingToHorizontalPoints() {
        var viewport = TimelineViewportModel(centerTime: 10)
        viewport.updateGeometry(laneWidth: 400, frameRate: 30, duration: 120)
        let transform = viewport.makeTransform(frameRate: 30)

        XCTAssertTrue(transform.x(forTime: Double.greatestFiniteMagnitude).isFinite)
        XCTAssertTrue(transform.x(forTime: -Double.greatestFiniteMagnitude).isFinite)
    }

    func testGeometryDiagnosticsDoNotOverflowForVeryLargeFiniteWidth() {
        var viewport = TimelineViewportModel(centerTime: 10)

        viewport.updateGeometry(
            laneWidth: Double.greatestFiniteMagnitude,
            frameRate: 30,
            duration: 120
        )

        XCTAssertTrue(viewport.visibleTimeRange.lowerBound.isFinite)
        XCTAssertTrue(viewport.visibleTimeRange.upperBound.isFinite)
    }

    func testTimecodeRejectsOutOfRangeMinuteAndSecondFields() {
        XCTAssertNil(TimelineViewportModel.frame(fromTimecode: "00:60:00:00", frameRate: 30))
        XCTAssertNil(TimelineViewportModel.frame(fromTimecode: "00:00:60:00", frameRate: 30))
        XCTAssertNil(TimelineViewportModel.frame(fromTimecode: "00:-1:00:00", frameRate: 30))
        XCTAssertNil(TimelineViewportModel.frame(fromTimecode: "00:00:00:30", frameRate: 30))
    }

    func testCompositionBoundaryNavigationUsesFirstAndLastValidFrames() {
        var viewport = TimelineViewportModel(centerTime: 12)
        viewport.updateGeometry(laneWidth: 300, frameRate: 30, duration: 10)

        viewport.seekToCompositionStart(frameRate: 30)
        XCTAssertEqual(viewport.playheadFrame, 0)

        viewport.seekToCompositionEnd(duration: 10, frameRate: 30)
        XCTAssertEqual(viewport.playheadFrame, 299)
    }

    func testCompositionBoundaryNavigationRespectsCenteredFollow() {
        var viewport = TimelineViewportModel(centerTime: 12, followMode: .centered)
        viewport.updateGeometry(laneWidth: 300, frameRate: 30, duration: 10)

        viewport.seekToCompositionEnd(duration: 10, frameRate: 30)

        XCTAssertEqual(viewport.centerTime, 299.0 / 30.0, accuracy: 0.000001)
        XCTAssertEqual(viewport.x(forFrame: 299, frameRate: 30), 150, accuracy: 0.0001)
    }

    func testCompositionEndNavigationHandlesZeroAndInvalidDuration() {
        var viewport = TimelineViewportModel()
        viewport.seekToCompositionEnd(duration: 0, frameRate: 30)
        XCTAssertEqual(viewport.playheadFrame, 0)

        viewport.seekToCompositionEnd(duration: .nan, frameRate: 30)
        XCTAssertEqual(viewport.playheadFrame, 0)
    }

    func testGesturePriorityRejectsEveryConflictingTimelineOwnerPair() {
        let conflicts: [(TimelineGestureOwner, TimelineGestureOwner)] = [
            (.pinchZoom, .rulerScrub),
            (.pinchZoom, .clipMove),
            (.clipMove, .viewportPan),
            (.viewportPan, .clipMove),
            (.keyframeMove, .clipMove),
            (.keyframeMove, .trackReorder),
            (.trackReorder, .trim),
            (.trim, .trackReorder)
        ]

        for (activeOwner, competingOwner) in conflicts {
            var controller = TimelineInteractionController()
            XCTAssertTrue(controller.begin(activeOwner))
            XCTAssertFalse(controller.begin(competingOwner))
            XCTAssertEqual(controller.owner, activeOwner)
        }
    }

}
