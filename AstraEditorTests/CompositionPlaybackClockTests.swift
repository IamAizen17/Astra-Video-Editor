import XCTest
@testable import AstraEditor

final class CompositionPlaybackClockTests: XCTestCase {
    func testFrameIsDerivedFromAbsoluteHostTimeWithoutAccumulatedTickDrift() {
        var clock = CompositionPlaybackClock(frameRate: 60, durationFrames: 60 * 7_200)
        clock.play(at: 1_000)

        XCTAssertEqual(clock.frame(at: 1_001), 60)
        XCTAssertEqual(clock.frame(at: 1_900), 54_000)
        XCTAssertEqual(clock.frame(at: 4_600), 216_000)
        XCTAssertEqual(clock.frame(at: 4_600), 216_000)
    }

    func testPauseAndResumePreserveTheCurrentFrame() {
        var clock = CompositionPlaybackClock(frameRate: 30, durationFrames: 10_000)
        clock.play(at: 100)

        XCTAssertEqual(clock.pause(at: 101.5), 45)
        XCTAssertFalse(clock.isPlaying)

        clock.play(at: 200)

        XCTAssertEqual(clock.frame(at: 200), 45)
        XCTAssertEqual(clock.frame(at: 201), 75)
    }

    func testSeekWhilePlayingReanchorsHostTime() {
        var clock = CompositionPlaybackClock(frameRate: 30, durationFrames: 10_000)
        clock.play(at: 10)
        clock.seek(to: 300, at: 20)

        XCTAssertEqual(clock.frame(at: 20), 300)
        XCTAssertEqual(clock.frame(at: 21), 330)
    }

    func testInvalidSeekHostTimeDoesNotCorruptActivePlaybackAnchor() {
        var clock = CompositionPlaybackClock(frameRate: 30, durationFrames: 10_000)
        clock.play(at: 10)
        let frameBeforeInvalidSeek = clock.frame(at: 11)

        clock.seek(to: 900, at: .nan)

        XCTAssertEqual(clock.frame(at: 11), frameBeforeInvalidSeek)
        XCTAssertEqual(clock.frame(at: 12), 60)
    }

    func testLoopingWrapsAtCompositionEndWithoutLosingElapsedFrames() {
        var clock = CompositionPlaybackClock(
            frameRate: 30,
            durationFrames: 120,
            initialFrame: 90,
            loopEnabled: true
        )
        clock.play(at: 50)

        XCTAssertEqual(clock.frame(at: 50.5), 105)
        XCTAssertEqual(clock.frame(at: 51), 0)
        XCTAssertEqual(clock.frame(at: 51.5), 15)
    }

    func testNonLoopingPlaybackStopsAtLastFrame() {
        var clock = CompositionPlaybackClock(frameRate: 30, durationFrames: 120)
        clock.play(at: 0)

        XCTAssertEqual(clock.frame(at: 10), 119)
        XCTAssertEqual(clock.frame(at: 100), 119)
    }
    func testInitializationClampsNonPositiveDurationWithoutIntegerOverflow() {
        let clock = CompositionPlaybackClock(
            frameRate: 30,
            durationFrames: Int.min,
            initialFrame: Int.max
        )

        XCTAssertEqual(clock.durationFrames, 1)
        XCTAssertEqual(clock.anchorFrame, 0)
    }

    func testFrameRateConversionPreservesCompositionTime() {
        let oldFrame = 300
        let oldFrameRate = 30
        let newFrameRate = 60
        let preservedTime = TimelineTimebase.seconds(for: oldFrame, frameRate: oldFrameRate)
        let rebasedFrame = TimelineTimebase.frame(for: preservedTime, frameRate: newFrameRate)

        XCTAssertEqual(rebasedFrame, 600)
        XCTAssertEqual(
            TimelineTimebase.seconds(for: rebasedFrame, frameRate: newFrameRate),
            preservedTime,
            accuracy: 1.0 / Double(newFrameRate)
        )
    }

}
