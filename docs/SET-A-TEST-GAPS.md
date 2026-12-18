# Set A Timeline Test Coverage and Gaps

## Current automated coverage inventory

The following test files were inspected on `feature/alight-motion-parity`. These are unit/model/engine tests; the repository's current XcodeGen test target does not define a separate UI-test target.

| Test file | Existing coverage |
|---|---|
| `TimelineViewportModelTests.swift` | Viewport pan, paused seek/follow alignment, zoom anchoring/overflow, follow modes, fit ranges, timecode/frame stepping, edge auto-scroll validation, geometry center preservation, duration/frame-rate updates, coordinate mapping and gesture transaction cancellation. |
| `TimelinePanelInteractionTests.swift` | Ruler coordinate mapping, horizontal pan direction, primary/range selection, track grouping and hierarchy collapse. |
| `TimelineClipEditingTests.swift` | Source-frame mapping, forward/reverse trims, hold frames, source bounds, split/move, fractional source phase, root mirrors, adjacency and large timelines. |
| `TimelineKeyframeEditingTests.swift` | Local/composition frame conversion, deterministic canonicalization, temporal/spatial metadata preservation, occupied-frame resolution, animation storage routing, trim/split/duplicate rebasing and roving frames. |
| `TimelineGraphEngineTests.swift` | Value/speed graph sampling, evaluator endpoints, Bezier/easing, derivatives, spatial tangents, roving keys, compiled evaluator caching and composition scheduling. |
| `TimelineTimeRemapRegressionTests.swift` | Snapping, reverse/forward source boundaries, viewport independence, root synchronization, ordering, audio scheduling and non-monotonic remap. |
| `TimelineWorkspaceCommandServiceTests.swift` | Move/trim/reorder/duplicate/update/batch command semantics and lock/media-type rejection. |
| `TimelineAudioAutomationTests.swift` | Fractional-frame automation, adaptive sampling, source-rate mapping, unsupported modes, mute/solo/visibility, split fades and PCM rendering. |
| `TimelineTransformOverlayGeometryTests.swift` | Transform anchor overlay geometry and invalid composition dimensions. |
| `TimelineProjectHistoryTests.swift` | Complete snapshot undo/redo, no-op transaction suppression and redo invalidation after a new edit. |
| `CompositionPlaybackClockTests.swift` | Long-run absolute host-time stability, pause/resume, seek re-anchoring, invalid host-time rejection, loop wrap, end clamping, invalid duration normalization and frame-rate time conversion. |

## Required but currently unverified

1. **SwiftUI gesture integration:** actual touch arbitration for viewport pan versus clip move, trim, track reorder, ruler scrub, keyframe drag, vertical scroll and pinch zoom.
2. **Gesture lifecycle:** system gesture cancellation, interrupted touches, app backgrounding during a drag, selected-layer changes mid-gesture, panel dismissal during a drag, and ensuring exactly one commit or rollback. Clip move, trim and track reorder now close pending history transactions on cancellation, but this lifecycle still lacks UI/device tests.
3. **Clip interaction UI:** tap selection/deselection, drag threshold, leading/trailing handle hit regions, snapping feedback, auto-scroll during trim/move, and multi-clip selection behavior.
4. **Keyframe interaction UI:** single/multi-selection, drag preview/commit/cancel, paste/delete, duplicate-frame conflict feedback, and undo/redo for accessibility and context-menu actions.
5. **Accessibility and track-control integration:** VoiceOver adjustable actions for clip move, trim and layer reorder; undo/redo for accessibility actions and visibility/solo/mute/lock toggles; keyboard alternatives; accessible focus after selection and deletion.
6. **Marker workflow:** marker create, select, move, rename, delete, snapping, and undo/redo.
7. **Viewport adaptation:** preserving the correct time anchor through rotation, split view, timeline height changes, panel presentation and dismissal. Existing geometry tests assert time-origin preservation, not the required device-reference center-anchor behavior.
8. **Playback integration:** display-link lifecycle across background/foreground, long-running drift, dropped frames, frame-rate changes while playing, and playback-follow visual cadence.
9. **Persistence integration:** edit, save, close, reopen, undo/redo and project migration with clips, keyframes, markers, audio automation and nested compositions.
10. **End-to-end rendering:** verify that clip/keyframe/retime/audio edits update the actual Metal preview and exported frames, not only the model.
11. **Device performance:** sustained timeline interaction and playback under memory pressure on the minimum supported iPhone/iOS target.

## Evidence and acceptance

- Model tests do not prove SwiftUI gesture behavior. UI/device evidence is required for items 1–8 and 11.
- Save/reopen and preview/export integration tests are required for items 9–10.
- Add tests in the existing unit-test target for deterministic model/engine behavior; add a dedicated UI-test target only after confirming the project's XcodeGen and simulator setup.
- Do not mark a gap complete from source inspection alone. Attach the test name, simulator recording, device recording or measured result to the matching Set A task.

## Latest implementation additions

- Paused-seek/follow synchronization, center-preserving geometry updates, frame-rate/duration resynchronization, numeric overflow guards and playback-clock frame-rate reconfiguration have new regression coverage.
- Timeline track visibility/solo/audio-mute/lock controls, accessibility clip/trim/reorder actions and keyframe paste/delete now use explicit edit transactions. Their actual SwiftUI action-to-undo integration still needs UI tests.
- The isolated pure-Swift playback-clock harness was compiled and executed successfully. This does not replace the Xcode project build or the full XCTest target.
