import XCTest
@testable import AstraEditor

final class TimelineAudioAutomationTests: XCTestCase {
    func testFractionalFrameEvaluationProducesContinuousBezierGain() throws {
        let keyframes = [
            TimelineKeyframe(frame: 0, property: "audioVolume", values: [0],
                easeOutSpeed: [0], easeOutInfluence: [0.45]),
            TimelineKeyframe(frame: 60, property: "audioVolume", values: [1],
                easeInSpeed: [0], easeInInfluence: [0.45])
        ]
        let atThirty = try XCTUnwrap(TimelineGraphEngine.evaluate(
            keyframes: keyframes, property: "audioVolume", at: 30, fallback: [0]
        ).first)
        let atHalfFrame = try XCTUnwrap(TimelineGraphEngine.evaluate(
            keyframes: keyframes, property: "audioVolume", at: 30.5, fallback: [0]
        ).first)
        let atThirtyOne = try XCTUnwrap(TimelineGraphEngine.evaluate(
            keyframes: keyframes, property: "audioVolume", at: 31, fallback: [0]
        ).first)
        XCTAssertGreaterThan(atHalfFrame, atThirty)
        XCTAssertLessThan(atHalfFrame, atThirtyOne)
        XCTAssertTrue(atHalfFrame.isFinite)
    }

    func testAdaptiveSamplerBoundsEveryIntegerFrameInterpolationError() {
        let keyframes = [
            TimelineKeyframe(frame: 0, property: "audioVolume", values: [0],
                easeOutSpeed: [0], easeOutInfluence: [0.45]),
            TimelineKeyframe(frame: 120, property: "audioVolume", values: [1],
                easeInSpeed: [0], easeInInfluence: [0.45])
        ]
        func valueAt(_ frame: Int) -> Double {
            TimelineGraphEngine.evaluate(
                keyframes: keyframes, property: "audioVolume", at: frame, fallback: [0]
            ).first ?? 0
        }
        let tolerance = 0.001
        let frames = TimelineGraphEngine.adaptiveSampleFrames(
            between: [0, 120], maximumInterval: 6, tolerance: tolerance, valueAt: valueAt
        )
        var maximumError = 0.0
        for pair in zip(frames, frames.dropFirst()) {
            let span = pair.1 - pair.0
            let start = valueAt(pair.0)
            let end = valueAt(pair.1)
            for frame in (pair.0 + 1)..<pair.1 {
                let progress = Double(frame - pair.0) / Double(span)
                let linear = start + (end - start) * progress
                maximumError = max(maximumError, abs(valueAt(frame) - linear))
            }
        }
        XCTAssertLessThanOrEqual(maximumError, tolerance + 0.000_001)
        XCTAssertLessThanOrEqual(zip(frames, frames.dropFirst()).map { $1 - $0 }.max() ?? 0, 6)
    }

    func testAudioSegmentsRetainFractionalSourceFramePhase() throws {
        var project = EditorProject.make(name: "Fractional audio source phase")
        let media = MediaAsset(
            originalName: "Audio",
            relativePath: "Media/audio.m4a",
            kind: .audio
        )
        let sourceClip = TimelineClip(
            mediaID: media.id,
            trackIndex: 0,
            startFrame: 0,
            sourceStartFrame: 10,
            durationFrames: 8,
            playbackRate: 0.5,
            sourceDurationFrames: 100
        )
        let (_, rightClip) = try XCTUnwrap(TimelineEngine.split(sourceClip, at: 1))
        let layer = TimelineLayer(
            id: media.id,
            name: media.originalName,
            trackIndex: 0,
            source: .media,
            sourceMediaID: media.id,
            clips: [rightClip],
            startFrame: rightClip.startFrame,
            durationFrames: rightClip.durationFrames
        )
        project.media = [media]
        project.compositions[0].layers = [layer]
        let root = try XCTUnwrap(project.compositions.first(where: { $0.id == project.rootCompositionID }))
        let segments = TimelineAudioScheduler.segments(in: root, project: project)
        let segment = try XCTUnwrap(segments.first)
        XCTAssertEqual(segment.sourceStartFrame, rightClip.sourceStartFrame)
        XCTAssertEqual(segment.sourceStartPhase, rightClip.sourceFramePhase, accuracy: 0.000001)
    }

    func testAdaptiveSamplerEnforcesIntervalAndRefinesNonFiniteCurveProbes() {
        let frames = TimelineGraphEngine.adaptiveSampleFrames(
            between: [0, 240],
            maximumInterval: 6,
            tolerance: 0.001,
            valueAt: { frame in
                if frame == 120 { return .nan }
                let progress = Double(frame) / 240
                return progress * progress
            }
        )
        XCTAssertTrue(frames.contains(120))
        XCTAssertEqual(frames.first, 0)
        XCTAssertEqual(frames.last, 240)
        XCTAssertLessThanOrEqual(zip(frames, frames.dropFirst()).map { $1 - $0 }.max() ?? 0, 6)
    }

    func testAudioAutomationKeyframesMapFromLayerLocalToCompositionFrames() throws {
        var project = EditorProject.make(name: "Audio automation local time")
        let media = MediaAsset(
            originalName: "Audio",
            relativePath: "Media/audio.m4a",
            kind: .audio
        )
        let clip = TimelineClip(
            mediaID: media.id,
            trackIndex: 0,
            startFrame: 120,
            sourceStartFrame: 0,
            durationFrames: 60,
            sourceDurationFrames: 120
        )
        let layer = TimelineLayer(
            id: media.id,
            name: media.originalName,
            trackIndex: 0,
            source: .media,
            sourceMediaID: media.id,
            clips: [clip],
            startFrame: 120,
            durationFrames: 60,
            audioSettings: TimelineAudioSettings(volumeKeyframes: [
                TimelineKeyframe(frame: 0, property: "audioVolume", values: [0.25]),
                TimelineKeyframe(frame: 30, property: "audioVolume", values: [1])
            ])
        )
        project.media = [media]
        project.compositions[0].durationFrames = 240
        project.compositions[0].layers = [layer]
        let composition = try XCTUnwrap(project.compositions.first(where: { $0.id == project.rootCompositionID }))

        let segment = try XCTUnwrap(TimelineAudioScheduler.segments(in: composition, project: project).first)

        XCTAssertEqual(segment.volumeKeyframes.map(\.frame), [120, 150])
        XCTAssertEqual(segment.volumeKeyframes.map(\.values), [[0.25], [1]])
    }
    func testReverseAndHoldFrameAudioAreReportedInsteadOfSilentlyOmitted() throws {
        var project = EditorProject.make(name: "Unsupported audio clip modes")
        let media = MediaAsset(
            originalName: "Audio",
            relativePath: "Media/audio.m4a",
            kind: .audio
        )
        let reverseClip = TimelineClip(
            mediaID: media.id,
            trackIndex: 0,
            startFrame: 0,
            sourceStartFrame: 20,
            durationFrames: 10,
            isReversed: true,
            sourceDurationFrames: 30
        )
        let holdClip = TimelineClip(
            mediaID: media.id,
            trackIndex: 0,
            startFrame: 10,
            sourceStartFrame: 5,
            durationFrames: 10,
            isHoldFrame: true,
            sourceDurationFrames: 30
        )
        let layer = TimelineLayer(
            name: media.originalName,
            trackIndex: 0,
            source: .media,
            sourceMediaID: media.id,
            clips: [reverseClip, holdClip],
            startFrame: 0,
            durationFrames: 20
        )
        project.media = [media]
        project.compositions[0].durationFrames = 30
        project.compositions[0].layers = [layer]
        let composition = try XCTUnwrap(project.compositions.first)

        let descriptions = TimelineAudioScheduler.unsupportedAudioClipDescriptions(
            in: composition,
            project: project
        )

        XCTAssertEqual(descriptions.count, 2)
        XCTAssertTrue(descriptions.contains(where: { $0.contains("Reverse audio is unsupported") }))
        XCTAssertTrue(descriptions.contains(where: { $0.contains("intentionally silent") }))
        XCTAssertTrue(TimelineAudioScheduler.segments(in: composition, project: project).isEmpty)
    }

    func testHiddenAudioLayerDoesNotReportUnsupportedClipModes() throws {
        var project = EditorProject.make(name: "Hidden audio layer")
        let media = MediaAsset(
            originalName: "Audio",
            relativePath: "Media/audio.m4a",
            kind: .audio
        )
        let clip = TimelineClip(
            mediaID: media.id,
            trackIndex: 0,
            sourceStartFrame: 20,
            durationFrames: 10,
            isReversed: true,
            sourceDurationFrames: 30
        )
        let layer = TimelineLayer(
            name: media.originalName,
            trackIndex: 0,
            source: .media,
            sourceMediaID: media.id,
            clips: [clip],
            isVisible: false
        )
        project.media = [media]
        project.compositions[0].layers = [layer]
        let composition = try XCTUnwrap(project.compositions.first)

        XCTAssertTrue(TimelineAudioScheduler.unsupportedAudioClipDescriptions(
            in: composition,
            project: project
        ).isEmpty)
    }

    func testTimeRemappedAudioLayerIsReportedAndNotScheduledAtIncorrectSpeed() throws {
        var project = EditorProject.make(name: "Time remapped audio")
        let media = MediaAsset(
            originalName: "Audio",
            relativePath: "Media/audio.m4a",
            kind: .audio
        )
        let clip = TimelineClip(
            mediaID: media.id,
            trackIndex: 0,
            startFrame: 0,
            sourceStartFrame: 0,
            durationFrames: 30,
            sourceDurationFrames: 120
        )
        let layer = TimelineLayer(
            name: media.originalName,
            trackIndex: 0,
            source: .media,
            sourceMediaID: media.id,
            clips: [clip],
            startFrame: 0,
            durationFrames: 30,
            timeRemapKeyframes: [
                TimelineKeyframe(frame: 0, property: "timeRemap", values: [0]),
                TimelineKeyframe(frame: 30, property: "timeRemap", values: [60])
            ]
        )
        project.media = [media]
        project.compositions[0].durationFrames = 60
        project.compositions[0].layers = [layer]
        let composition = try XCTUnwrap(project.compositions.first)

        let descriptions = TimelineAudioScheduler.unsupportedAudioClipDescriptions(
            in: composition,
            project: project
        )

        XCTAssertTrue(descriptions.contains(where: { $0.contains("Audio time remapping is unsupported") }))
        XCTAssertTrue(TimelineAudioScheduler.segments(in: composition, project: project).isEmpty)
    }

    func testAudioSoloMuteAndVisibilityMatchVisualTrackSemantics() throws {
        var project = EditorProject.make(name: "Audio track state semantics")
        let soloMedia = MediaAsset(originalName: "Solo", relativePath: "Media/solo.m4a", kind: .audio)
        let ordinaryMedia = MediaAsset(originalName: "Ordinary", relativePath: "Media/ordinary.m4a", kind: .audio)
        let hiddenMedia = MediaAsset(originalName: "Hidden", relativePath: "Media/hidden.m4a", kind: .audio)

        func makeLayer(_ media: MediaAsset, track: Int, solo: Bool = false, visible: Bool = true, muted: Bool = false) -> TimelineLayer {
            let clip = TimelineClip(
                mediaID: media.id,
                trackIndex: track,
                startFrame: 0,
                sourceStartFrame: 0,
                durationFrames: 30,
                sourceDurationFrames: 60
            )
            return TimelineLayer(
                name: media.originalName,
                trackIndex: track,
                source: .media,
                sourceMediaID: media.id,
                clips: [clip],
                startFrame: 0,
                durationFrames: 30,
                isVisible: visible,
                isSolo: solo,
                audioSettings: TimelineAudioSettings(isMuted: muted)
            )
        }

        let soloLayer = makeLayer(soloMedia, track: 0, solo: true, muted: true)
        let ordinaryLayer = makeLayer(ordinaryMedia, track: 1)
        let hiddenLayer = makeLayer(hiddenMedia, track: 2, visible: false)
        project.media = [soloMedia, ordinaryMedia, hiddenMedia]
        project.compositions[0].durationFrames = 30
        project.compositions[0].layers = [soloLayer, ordinaryLayer, hiddenLayer]
        let composition = try XCTUnwrap(project.compositions.first)

        let segments = TimelineAudioScheduler.segments(in: composition, project: project)
        XCTAssertEqual(segments.map(\.layerID), [soloLayer.id])
        XCTAssertTrue(try XCTUnwrap(segments.first).isMuted)

        let visibleSoloLayers = TimelineFrameScheduler.activeLayers(in: composition, at: 0)
        XCTAssertEqual(visibleSoloLayers.map(\.id), [soloLayer.id])
    }

}

