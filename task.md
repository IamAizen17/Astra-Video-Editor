# Astra Alight Motion Parity Execution Plan

> Active branch: `feature/alight-motion-parity`  
> Product target: Alight Motion iOS 1:1 observable behaviour and interaction priority, plus selected useful Blurrr workflows.  
> Execution rule: complete priorities in ascending order. Every checkbox is an independently verifiable task. Do not skip, combine, or mark a task complete without evidence.  
> UI rule: the second task set begins only after the behaviour set reaches its acceptance gate. During behaviour work, update only the minimum UI required to expose and validate the behaviour; do not start the full visual rebuild early.  
> References: [Timeline parity research](docs/ALIGHT-MOTION-PARITY-RESEARCH.md), [Alight Motion UI research](docs/ALIGHT-MOTION-UI-RESEARCH.md), [approved Astra reference images](docs/References/README.md), [legacy task archive](docs/TASK-LEGACY-REFERENCE.md).

## Global acceptance rules

- [ ] Capture the exact Alight Motion iOS app version, device model, iOS version, display scale, orientation and app settings before recording any parity reference.
- [ ] Record each reference workflow as a screen recording with visible touch indicators where available.
- [ ] Capture a still image for every distinct screen, panel, menu, selection state, empty state, expanded state and error state.
- [ ] Record every gesture's start target, touch count, hold duration, movement direction, cancellation condition, completion condition and competing gesture priority.
- [ ] Label each behaviour as **officially documented**, **observed on current iOS app**, **inferred**, or **unknown** in the research evidence register.
- [ ] Do not implement inferred or unknown gesture thresholds until they are confirmed against the current iOS app.
- [ ] Reproduce observable behaviour and visual structure without copying Alight Motion source code, proprietary assets or trademark artwork.
- [ ] Keep all work on `feature/alight-motion-parity` and do not modify `rebranding` or `main`.
- [ ] Preserve the existing Astra project format and add migrations for any required schema changes.
- [ ] Preserve the existing timeline, graph, compositor, Metal preview, effects, audio, media import, project history and export engines unless an audit proves a subsystem must change.
- [ ] Route every visible editing action to a real model or engine operation.
- [ ] Make every timeline mutation frame-accurate, undoable, redoable, saveable and reproducible after reopening.
- [ ] Keep timeline time, frame, clip, keyframe, audio, cache and playhead geometry on one shared coordinate transform.
- [ ] Keep viewport navigation independent from playhead seeking, playback time and project duration.
- [ ] Keep gesture ownership deterministic and mutually exclusive when two gestures compete for the same touch sequence.
- [ ] Keep high-frequency gesture state local to the timeline interaction owner rather than publishing every pointer update through the whole editor project.
- [ ] Validate iOS 16 compatibility for every new SwiftUI and UIKit interaction implementation.
- [ ] Record a test, screenshot, video or measured result for every completed task that requires one.
- [ ] Keep unsupported capabilities visibly documented in `docs/UI-ENGINE-COVERAGE.md` instead of exposing fake controls.

# Set A — Behaviour and interaction parity

## P0 — Reference capture, evidence and current architecture audit

- [ ] Install or open the current Alight Motion iOS release on a reference iPhone and record its exact version/build.
- [ ] Record the reference iPhone model, logical resolution, pixel resolution, display scale and iOS build.
- [ ] Capture Alight Motion's Projects screen in its default state.
- [ ] Capture Alight Motion's Projects screen with project selection active.
- [ ] Capture the Elements library screen and its empty state.
- [ ] Capture the new-project creation flow from entry point through project creation.
- [ ] Capture every project-creation setting including aspect ratio, resolution, frame rate, duration and background.
- [ ] Capture the editor immediately after opening an empty composition.
- [ ] Capture the editor after adding one image layer.
- [ ] Capture the editor after adding one video layer.
- [ ] Capture the editor after adding one audio layer.
- [ ] Capture the editor with multiple mixed media layers.
- [ ] Capture the editor with a selected layer and its contextual action controls.
- [ ] Capture the editor with no selected layer and its default controls.
- [ ] Capture the editor with the Add Layer menu open.
- [ ] Capture every Add Layer category and its first-level contents.
- [ ] Capture the complete layer-property navigation flow for Move & Transform.
- [ ] Capture the complete layer-property navigation flow for Color & Fill.
- [ ] Capture the complete layer-property navigation flow for Border & Shadow.
- [ ] Capture the complete layer-property navigation flow for Blending & Opacity.
- [ ] Capture the complete layer-property navigation flow for Effects.
- [ ] Capture the complete layer-property navigation flow for Edit Text.
- [ ] Capture the complete layer-property navigation flow for vector editing.
- [ ] Capture the complete layer-property navigation flow for audio controls.
- [ ] Capture the Curve Editor with no eligible keyframe interval.
- [ ] Capture the Curve Editor with one eligible keyframe interval selected.
- [ ] Capture the Value Graph with multiple keyframes.
- [ ] Capture the Speed Graph with multiple keyframes.
- [ ] Capture the layer context menu and every available action.
- [ ] Capture the project settings screen and every settings subpanel.
- [ ] Capture every export format selection screen.
- [ ] Capture video export settings, progress, completion, cancellation and failure states.
- [ ] Capture project-package export and import flows.
- [ ] Record a gesture trace for timeline horizontal navigation.
- [ ] Record a gesture trace for ruler tap-to-seek.
- [ ] Record a gesture trace for ruler drag-to-seek.
- [ ] Record a gesture trace for pinch zoom on the timeline.
- [ ] Record a gesture trace for preview pan and zoom mode.
- [ ] Record a gesture trace for clip selection and deselection.
- [ ] Record a gesture trace for clip body movement.
- [ ] Record a gesture trace for leading-edge trim.
- [ ] Record a gesture trace for trailing-edge trim.
- [ ] Record a gesture trace for clip split.
- [ ] Record a gesture trace for clip duplication.
- [ ] Record a gesture trace for layer reorder.
- [ ] Record a gesture trace for keyframe selection and drag.
- [ ] Record a gesture trace for keyframe multi-selection.
- [ ] Record a gesture trace for Graph Editor handle movement.
- [ ] Record a gesture trace for timeline height adjustment.
- [ ] Record a gesture trace for marker creation and marker editing.
- [ ] Record a gesture trace for long-press context-menu activation.
- [ ] Record a gesture trace for simultaneous touch gestures and rejected gesture combinations.
- [x] Audit `TimelineViewportModel` follow modes, initialization, persisted state and manual-navigation transitions.
- [x] Audit `TimelineViewportTransform` for every conversion between time, frame and horizontal points.
- [x] Audit `TimelineInteractionController` for gesture ownership, cancellation and interaction priority.
- [x] Audit `TimelinePanel` for playback-frame propagation and playhead rendering cadence.
- [x] Audit ruler, clip, keyframe, waveform, cache-coverage and playhead views for shared coordinate-space usage.
- [x] Audit `TimelineGraphEngine` and Graph Editor for shared frame/time conversion.
- [x] Audit playback clock updates and determine whether UI updates are frame-driven, display-link-driven or timer-driven.
- [x] Audit timeline mutations for transaction boundaries, undo registration and save scheduling.
- [x] Audit existing timeline tests and list every required but currently untested interaction.
- [ ] Create a traceability matrix linking each captured reference to the Astra view, model, engine API, test and evidence file.
- [x] Add a confirmed/inferred/unknown evidence label to every behaviour in `docs/ALIGHT-MOTION-PARITY-RESEARCH.md`.
- [ ] Record the current Astra baseline with simulator screenshots and interaction recordings before changing behaviour.

## P1 — Timeline viewport, centered playhead and time navigation

- [ ] Define one authoritative timeline viewport state containing visible time range, center time, horizontal offset, zoom scale, lane width, frame rate and follow mode.
- [ ] Define the exact Alight Motion default playhead-follow mode from current iOS reference recordings.
- [x] Keep the playhead visually fixed at the reference center position while the timeline content moves beneath it in centered-follow mode.
- [ ] Update the current composition frame from the time under the fixed playhead whenever the viewport scrolls in centered mode.
- [ ] Make the ruler, clips, keyframes, waveforms, markers, cache coverage and playhead share the same viewport transform.
- [ ] Make timeline horizontal drag move the viewport without directly mutating clip positions.
- [ ] Make timeline horizontal drag update the current frame from the centered playhead when centered-follow mode is active.
- [ ] Keep ruler scrubbing independent from viewport pan.
- [ ] Make ruler tap seek the playhead to the tapped frame using the observed Alight Motion behaviour.
- [ ] Make ruler drag continuously seek with frame-accurate updates.
- [x] Preserve the viewport offset when a programmatic seek occurs unless the selected follow policy requires a viewport adjustment.
- [x] Keep playback time authoritative in the playback clock while playback-follow updates the viewport.
- [x] Make centered-follow keep the playhead at the exact measured center anchor during playback.
- [ ] Implement edge-follow only if the current Alight Motion reference exposes an equivalent mode.
- [ ] Prevent manual viewport movement from silently disabling follow without matching the reference resume behaviour.
- [ ] Implement the observed policy for resuming automatic follow after manual pan.
- [ ] Keep manual pan and playback-follow transitions free from visible jumps.
- [ ] Preserve viewport center time when the timeline panel height changes.
- [x] Preserve viewport center time when device orientation changes.
- [ ] Preserve viewport center time when the editor enters or exits a contextual property panel.
- [ ] Preserve viewport center time when a layer is selected or deselected.
- [ ] Implement fit-composition-to-view using the exact observed time-range padding.
- [ ] Implement fit-selection-to-view using the exact observed selection bounds and padding.
- [x] Implement jump-to-composition-start.
- [x] Implement jump-to-composition-end.
- [ ] Implement jump-to-previous-edit or previous marker only when confirmed in the reference UI.
- [ ] Implement jump-to-next-edit or next marker only when confirmed in the reference UI.
- [ ] Display the current time readout using the reference timecode format and precision.
- [x] Keep frame stepping aligned to the composition frame rate.
- [x] Prevent accumulated floating-point drift during long playback sessions.
- [ ] Add tests proving viewport pan does not mutate clip timing.
- [ ] Add tests proving viewport pan updates centered playhead time correctly.
- [x] Add tests proving ruler seek does not mutate viewport offset unexpectedly.
- [x] Add tests proving playback-follow maintains the reference center anchor.
- [ ] Add tests proving orientation and panel resizing preserve the viewport's anchored time.

## P2 — Timeline gestures, gesture arbitration and touch priority

- [ ] Define a gesture-priority table from recorded Alight Motion touch traces.
- [ ] Implement tap-to-select priority over empty-space navigation only when the touched target is a selectable layer or clip.
- [ ] Implement long-press activation on the exact observed layer and clip hit regions.
- [ ] Implement long-press cancellation when the finger moves beyond the measured movement threshold.
- [ ] Implement long-press cancellation when the touch ends before the measured hold duration.
- [ ] Implement long-press cancellation when a higher-priority system gesture takes ownership.
- [ ] Implement clip drag activation only after the observed movement threshold is crossed.
- [ ] Implement horizontal clip drag without activating vertical layer reorder.
- [x] Implement vertical layer reorder without changing clip start time.
- [ ] Implement two-finger timeline pinch zoom using the reference gesture priority.
- [x] Anchor pinch zoom to the timeline time under the gesture centroid.
- [x] Preserve the anchored time under the fingers throughout pinch scale changes.
- [x] Prevent a two-finger pinch from triggering ruler scrub.
- [x] Prevent a two-finger pinch from triggering clip move.
- [x] Prevent clip drag from activating timeline pan after the clip drag has been accepted.
- [x] Prevent timeline pan from activating clip drag after viewport navigation has been accepted.
- [x] Prevent keyframe drag from activating clip drag.
- [x] Prevent keyframe drag from activating layer reorder.
- [x] Prevent layer reorder from activating clip trim.
- [x] Implement gesture cancellation when the selected layer changes mid-gesture.
- [x] Implement gesture cancellation when the editor panel disappears mid-gesture.
- [x] Implement gesture cancellation when the app enters background.
- [x] Implement gesture cancellation when a system interruption occurs.
- [x] Keep gesture preview state separate from committed project state.
- [x] Commit each completed gesture as one undoable transaction.
- [x] Restore the pre-gesture state when a gesture is cancelled.
- [x] Add deterministic tests for every gesture-priority collision.
- [ ] Add UI tests for gesture ownership on real iOS touch input.
- [ ] Measure gesture response latency on the reference iPhone.

## P3 — Clip selection, movement, trimming and editing operations

- [ ] Match the reference clip selection highlight, border, handles and contextual controls.
- [ ] Match the reference selected-layer state separately from selected-clip state.
- [ ] Implement tap-to-select clip behaviour.
- [ ] Implement tap-on-empty-space deselection behaviour.
- [ ] Implement the observed multi-selection modifier gesture.
- [ ] Implement multi-selection selection-state feedback.
- [ ] Implement moving one clip horizontally with frame snapping.
- [ ] Implement moving one clip vertically between compatible tracks.
- [ ] Implement moving multiple selected clips while preserving relative offsets.
- [ ] Implement leading-edge trim for forward clips.
- [ ] Implement trailing-edge trim for forward clips.
- [ ] Implement leading-edge trim for reverse clips.
- [ ] Implement trailing-edge trim for reverse clips.
- [ ] Implement source-bounded trim for retimed clips.
- [ ] Implement hold-frame clip trim without creating invalid source ranges.
- [ ] Display trim previews using the reference time readout and visual feedback.
- [ ] Implement split at the current playhead frame.
- [ ] Implement split for every selected clip at the same composition frame.
- [ ] Preserve source in/out mapping when splitting clips.
- [ ] Preserve playback-rate and remap curves when splitting clips.
- [ ] Implement clip duplication with the reference insertion offset.
- [ ] Implement clip deletion with the reference selection semantics.
- [ ] Implement clip copy and paste.
- [ ] Implement clip cut and paste.
- [ ] Implement clip replacement while preserving the reference's timing policy.
- [ ] Implement clip edge snapping to adjacent clips.
- [ ] Implement clip edge snapping to composition start and end.
- [ ] Implement clip edge snapping to markers and playhead when confirmed.
- [ ] Implement ripple behaviour only if it is exposed by the reference workflow.
- [ ] Implement slip editing only if it is exposed by the reference workflow.
- [x] Keep clip movement, trim, split, duplicate and delete undoable.
- [ ] Verify clip operations persist after closing and reopening the project.
- [ ] Add regression tests for source-bounded trims across forward, reverse, hold and retimed media.
- [ ] Add regression tests for multi-clip movement and split offset preservation.

## P4 — Layer tracks, hierarchy, context actions and Blurrr additions

- [ ] Match the reference ordering of visual, group, object and audio tracks.
- [ ] Match the reference layer row height and track density.
- [ ] Match the reference layer thumbnail and media-type icon treatment.
- [ ] Match the reference layer name truncation and selected-state styling.
- [ ] Match the reference layer lock control and locked-state feedback.
- [ ] Match the reference layer visibility control and hidden-state feedback.
- [ ] Match the reference solo control if exposed by the current app version.
- [ ] Implement layer selection independently from clip selection.
- [ ] Implement vertical layer reorder from the exact reference drag affordance.
- [ ] Preserve layer-relative clip offsets during vertical layer reorder.
- [ ] Implement horizontal layer timing movement if confirmed by reference.
- [ ] Preserve all clip timing relationships during whole-layer timing movement.
- [ ] Implement layer duplicate.
- [ ] Implement layer delete.
- [ ] Implement layer rename.
- [ ] Implement layer copy and paste.
- [ ] Implement layer style copy and paste.
- [ ] Implement layer multi-selection.
- [ ] Implement layer grouping.
- [ ] Implement layer ungrouping.
- [ ] Implement precomposition creation from selected layers.
- [ ] Implement precomposition entry and return navigation.
- [ ] Implement layer parenting selection and unparenting.
- [ ] Preserve child transform continuity when a parent is assigned.
- [ ] Preserve parent-child relationships when a parent is split according to reference semantics.
- [ ] Implement null object insertion and editing.
- [ ] Implement mask creation and mask-mode selection.
- [ ] Implement mask ordering and mask-parent interaction.
- [ ] Implement context actions in the exact observed menu order.
- [ ] Implement context menu dismissal by outside tap.
- [ ] Implement context menu dismissal by system back navigation.
- [ ] Add Blurrr-style direct vertical track reorder with a generous drag target.
- [ ] Add Blurrr-style whole-layer horizontal timing movement while preserving internal clip offsets.
- [ ] Add Blurrr-style independent keyframe dragging without requiring clip movement.
- [ ] Add Blurrr-style layer actions in a contextual bottom action area only if this does not conflict with Alight Motion interaction priority.
- [ ] Add regression tests for layer reorder, hierarchy, parenting and precomposition persistence.

## P5 — Keyframes, property lanes and Graph Editor

- [ ] Match the reference keyframe diamond appearance and active-property highlight.
- [ ] Match inactive-property keyframe appearance.
- [ ] Match the reference keyframe lane expansion and collapse behaviour.
- [ ] Match the reference keyframe creation control.
- [ ] Implement keyframe creation at the current frame.
- [ ] Implement keyframe deletion at the current frame.
- [ ] Implement keyframe value editing at the current frame.
- [ ] Implement keyframe movement along the same property lane.
- [ ] Implement keyframe multi-selection.
- [ ] Implement keyframe copy and paste.
- [ ] Implement keyframe duplication.
- [ ] Implement keyframe snapping to frame boundaries.
- [ ] Implement keyframe snapping to other keyframes.
- [ ] Implement keyframe snapping to markers where confirmed.
- [ ] Implement interpolation selection for supported property types.
- [ ] Preserve spatial and temporal interpolation as separate data.
- [ ] Match Curve Editor entry and exit semantics.
- [ ] Match the rule that the active curve is the interval between the surrounding keyframes.
- [ ] Match the rule that the playhead must be positioned between keyframes to display the interval curve.
- [ ] Match the Bezier handle placement and drag behaviour.
- [ ] Implement easing presets exposed by the reference app.
- [ ] Implement custom cubic Bezier editing.
- [ ] Implement advanced bounce easing.
- [ ] Implement advanced elastic easing.
- [ ] Implement cyclic easing.
- [ ] Implement random easing.
- [ ] Implement stepped easing.
- [ ] Implement elastic-steps easing.
- [ ] Implement overshoot enable and disable.
- [ ] Implement curve copy.
- [ ] Implement curve paste to one keyframe interval.
- [ ] Implement paste curve to all intervals of the selected property.
- [ ] Keep Value Graph and Speed Graph as distinct modes.
- [ ] Match Value Graph axes, labels, curve bounds and keyframe handles.
- [ ] Match Speed Graph axes, labels, velocity handles and influence controls.
- [ ] Synchronize graph horizontal navigation with the timeline viewport.
- [ ] Synchronize graph playhead position with the composition playhead.
- [ ] Synchronize graph selection with the active property and selected layer.
- [ ] Keep graph edits synchronized with preview rendering.
- [ ] Preserve curve edits through save, reopen, undo and redo.
- [ ] Add deterministic interpolation tests for every supported easing family.
- [ ] Add tests for multi-keyframe interval selection and curve copy/paste scope.

## P6 — Audio timeline, markers, snapping and time remapping

- [ ] Match audio track row styling and placement.
- [ ] Match audio clip color and waveform presentation.
- [ ] Match waveform zoom density and waveform update cadence.
- [ ] Match audio clip selection and trim handles.
- [ ] Implement audio clip move and source-bounded trim.
- [ ] Implement audio clip split and duplicate.
- [ ] Implement audio clip volume editing.
- [ ] Implement audio fade-in and fade-out where supported by the reference.
- [ ] Implement audio extraction from a video layer.
- [ ] Implement audio replacement and relinking.
- [ ] Implement audio track mute and solo semantics.
- [ ] Implement audio track reorder while preserving visual/audio track grouping rules.
- [ ] Keep audio playback synchronized with the composition frame clock.
- [ ] Keep audio scrubbing responsive without blocking the main thread.
- [ ] Match marker/bookmark appearance and time placement.
- [ ] Implement marker creation at the playhead.
- [ ] Implement marker deletion.
- [ ] Implement marker rename or label editing if exposed.
- [ ] Implement marker movement.
- [ ] Implement marker snapping for clips and keyframes if observed.
- [ ] Match marker navigation and marker context actions.
- [ ] Implement snapping guides for clip edges, playhead, markers and composition boundaries.
- [ ] Match snap indicator appearance and dismissal.
- [ ] Implement source speed adjustment.
- [ ] Implement reverse playback.
- [ ] Implement freeze-frame or hold-frame retiming.
- [ ] Implement variable-speed retiming curves.
- [ ] Implement retiming display and interaction in the timeline.
- [ ] Implement Element intro, middle and outro retiming marks.
- [ ] Implement Element Freeze retiming mode.
- [ ] Implement Element Stretch retiming mode.
- [ ] Implement Element Loop retiming mode.
- [ ] Implement Element Loop & Stretch retiming mode.
- [ ] Implement Element Blank retiming mode.
- [ ] Implement Element Off mode when converted to a normal group.
- [ ] Preserve intro and outro timing when the Element duration changes.
- [ ] Verify audio, markers and retiming edits through save/reopen and export.

## P7 — Performance, transactions, accessibility and parity validation

- [ ] Keep timeline scrolling responsive with the maximum supported layer count.
- [ ] Keep pinch zoom responsive with dense keyframe lanes.
- [ ] Keep clip drag responsive with visible waveforms and thumbnails.
- [ ] Keep waveform generation off the main thread.
- [ ] Keep thumbnail generation off the main thread.
- [ ] Keep project-wide sorting and decoding out of per-frame SwiftUI body evaluation.
- [ ] Coalesce high-frequency viewport updates without losing frame accuracy.
- [ ] Avoid restarting the entire preview render pipeline for every gesture update.
- [ ] Prioritize the newest requested preview frame and discard stale results.
- [ ] Keep cache coverage aligned with the same timeline coordinate transform.
- [ ] Keep preview and timeline playback frame pacing synchronized.
- [ ] Keep memory usage bounded for large projects.
- [ ] Add performance fixtures for 10, 25, 50, 100 and 200 layer timelines.
- [ ] Measure pan, pinch, scrub and playback frame pacing on iPhone 11.
- [ ] Measure pan, pinch, scrub and playback frame pacing on a current supported iPhone.
- [ ] Verify timeline gestures remain usable under memory pressure.
- [ ] Verify accessibility labels and VoiceOver actions for all timeline controls.
- [ ] Verify minimum touch target sizes without changing the reference visual density.
- [ ] Verify Dynamic Type does not make critical controls inaccessible.
- [ ] Verify portrait and landscape behaviour.
- [ ] Verify iPad split-view and multitasking behaviour.
- [ ] Run all timeline model unit tests.
- [ ] Run all timeline interaction tests.
- [ ] Run all graph interpolation tests.
- [ ] Run all project persistence and migration tests.
- [ ] Run the complete simulator test suite.
- [ ] Build the unsigned IPA through the branch workflow.
- [ ] Compare gesture recordings side by side with Alight Motion.
- [ ] Compare timeline screenshots at identical device dimensions and UI state.
- [ ] Close every known P0-P7 behaviour mismatch or document a concrete engine limitation.
- [ ] Approve the behaviour parity gate only after every P0-P7 task has evidence and no critical interaction mismatch remains.

# Set B — Alight Motion UI and design replication

> **Start condition:** Set B begins after Set A P7 acceptance. During Set A, only implement the minimum control presentation needed to test the behaviour. The complete screen-by-screen visual rebuild is intentionally sequenced after behaviour parity.

## P0 — Visual reference system and design measurements

- [ ] Capture the current Alight Motion iOS Projects screen at the reference device resolution.
- [ ] Capture the current Alight Motion iOS New Project screen at the reference device resolution.
- [ ] Capture the current Alight Motion iOS empty editor screen at the reference device resolution.
- [ ] Capture the current Alight Motion iOS populated editor screen at the reference device resolution.
- [ ] Capture the current Alight Motion iOS selected-layer screen at the reference device resolution.
- [ ] Capture the current Alight Motion iOS Add Layer menu at the reference device resolution.
- [ ] Capture the current Alight Motion iOS layer properties screen at the reference device resolution.
- [ ] Capture the current Alight Motion iOS Move & Transform screen at the reference device resolution.
- [ ] Capture the current Alight Motion iOS Color & Fill screen at the reference device resolution.
- [ ] Capture the current Alight Motion iOS Border & Shadow screen at the reference device resolution.
- [ ] Capture the current Alight Motion iOS Blending & Opacity screen at the reference device resolution.
- [ ] Capture the current Alight Motion iOS Effects browser at the reference device resolution.
- [ ] Capture the current Alight Motion iOS Effect Stack at the reference device resolution.
- [ ] Capture the current Alight Motion iOS Effect Parameter screen at the reference device resolution.
- [ ] Capture the current Alight Motion iOS Edit Text screen at the reference device resolution.
- [ ] Capture the current Alight Motion iOS Shape and Vector screens at the reference device resolution.
- [ ] Capture the current Alight Motion iOS Graph Editor at the reference device resolution.
- [ ] Capture the current Alight Motion iOS project settings screen at the reference device resolution.
- [ ] Capture the current Alight Motion iOS export format screen at the reference device resolution.
- [ ] Capture the current Alight Motion iOS export settings screen at the reference device resolution.
- [ ] Measure safe-area insets, status-bar treatment and home-indicator spacing.
- [ ] Measure top-bar height and horizontal control alignment.
- [ ] Measure preview bounds, aspect ratio and surrounding spacing.
- [ ] Measure timeline panel bounds, row heights and visible track count.
- [ ] Measure bottom action dock height, item width and icon-to-label spacing.
- [ ] Measure typography families, font sizes, weights, line heights and truncation.
- [ ] Measure primary, secondary, disabled, selected and destructive control states.
- [ ] Measure sheet heights, modal corner radii, separators and background layers.
- [ ] Measure icon silhouettes, stroke widths and optical alignment.
- [ ] Measure slider tracks, thumbs, numeric fields and increment controls.
- [ ] Record every screen's scroll boundaries and sticky controls.
- [ ] Create a design token sheet from measured references without copying proprietary assets.
- [ ] Create a component inventory linking every reference control to an Astra SwiftUI component.
- [ ] Create a screen-state matrix for default, selected, pressed, disabled, loading, empty and error states.
- [ ] Create pixel-diff fixtures for all approved reference captures.

## P1 — App navigation, Projects library and project creation UI

- [ ] Rebuild the Projects landing screen to match Alight Motion's current iOS hierarchy.
- [ ] Rebuild the Projects navigation and top-level actions to match the current iOS reference.
- [ ] Rebuild project cards/list rows to match the current iOS reference dimensions and metadata hierarchy.
- [ ] Rebuild project selection mode and its selection feedback.
- [ ] Rebuild project overflow actions and action ordering.
- [ ] Rebuild project rename interaction.
- [ ] Rebuild project duplicate interaction.
- [ ] Rebuild project delete confirmation.
- [ ] Rebuild project sorting and filtering controls.
- [ ] Rebuild the Elements library entry and navigation.
- [ ] Rebuild Elements library empty, populated and selected states.
- [ ] Rebuild the New Project creation sheet.
- [ ] Rebuild project name input styling and validation feedback.
- [ ] Rebuild aspect-ratio selection controls.
- [ ] Rebuild resolution selection controls.
- [ ] Rebuild frame-rate selection controls.
- [ ] Rebuild duration controls.
- [ ] Rebuild background color and transparency controls.
- [ ] Rebuild the Create Project primary action and disabled state.
- [ ] Verify every Projects and New Project control invokes the correct project service.

## P2 — Editor shell, preview and transport UI

- [ ] Rebuild the editor top bar to match Alight Motion's control order and alignment.
- [ ] Rebuild the project title control and rename affordance.
- [ ] Rebuild the project settings entry point.
- [ ] Rebuild the export entry point.
- [ ] Rebuild the editor overflow menu.
- [ ] Rebuild the preview canvas bounds and composition alignment.
- [ ] Rebuild preview background and transparency presentation.
- [ ] Rebuild preview selection outlines and transform handles.
- [ ] Rebuild preview pan/zoom mode entry and state feedback.
- [ ] Rebuild preview zoom controls and View Options panel.
- [ ] Rebuild Active Camera View control and state feedback.
- [ ] Rebuild preview overlays and guide visibility controls.
- [ ] Rebuild transport control order and iconography.
- [ ] Rebuild play/pause selected state.
- [ ] Rebuild previous-frame and next-frame controls.
- [ ] Rebuild undo and redo controls and disabled states.
- [ ] Rebuild marker/bookmark control.
- [ ] Rebuild current-time readout and timecode formatting.
- [ ] Rebuild playback range or loop controls only where confirmed in the current app.
- [ ] Rebuild preview quality controls without changing project render quality.
- [ ] Verify editor shell controls remain aligned when contextual panels open.

## P3 — Timeline visual system and layer interaction UI

- [ ] Rebuild timeline ruler typography, tick density and major/minor tick hierarchy.
- [ ] Rebuild centered playhead line and time indicator.
- [ ] Rebuild timeline background, track separators and selection surfaces.
- [ ] Rebuild visual layer rows to match measured row height.
- [ ] Rebuild audio layer rows to match measured row height.
- [ ] Rebuild group and precomposition row hierarchy.
- [ ] Rebuild layer thumbnails and media-type icons.
- [ ] Rebuild layer names, truncation and selected states.
- [ ] Rebuild layer lock, visibility and solo controls.
- [ ] Rebuild clip body appearance and selected outline.
- [ ] Rebuild clip trim handles and edge affordances.
- [ ] Rebuild video thumbnail strip density and cropping.
- [ ] Rebuild audio waveform style and amplitude scale.
- [ ] Rebuild keyframe glyphs and active-property contrast.
- [ ] Rebuild marker/bookmark indicators.
- [ ] Rebuild snapping guide and snap indicator.
- [ ] Rebuild layer reorder drag feedback.
- [ ] Rebuild clip drag preview and insertion feedback.
- [ ] Rebuild timeline pinch zoom feedback.
- [ ] Rebuild timeline height adjustment affordance.
- [ ] Rebuild empty timeline and no-layer states.
- [ ] Rebuild timeline context menus and action sheets.
- [ ] Verify the timeline visual system against the same states used in Set A behaviour tests.

## P4 — Add Layer, contextual action dock and layer property panels

- [ ] Rebuild the Add Layer entry control and open transition.
- [ ] Rebuild the Media category and its import controls.
- [ ] Rebuild the Audio category and its import controls.
- [ ] Rebuild the Shape category and shape picker.
- [ ] Rebuild the Text category and text insertion flow.
- [ ] Rebuild the Object category and object picker.
- [ ] Rebuild the Element category and Element picker.
- [ ] Rebuild the Drawing and Vector category where available.
- [ ] Rebuild the Add Layer category navigation and back behaviour.
- [ ] Rebuild the selected-layer contextual action dock.
- [ ] Rebuild Move & Transform panel layout and control ordering.
- [ ] Rebuild Move & Transform position controls.
- [ ] Rebuild Move & Transform anchor controls.
- [ ] Rebuild Move & Transform scale controls.
- [ ] Rebuild Move & Transform rotation controls.
- [ ] Rebuild Move & Transform skew controls.
- [ ] Rebuild Move & Transform numeric entry and scrubbing controls.
- [ ] Rebuild Move & Transform keyframe controls.
- [ ] Rebuild Color & Fill panel layout.
- [ ] Rebuild solid fill controls.
- [ ] Rebuild gradient fill controls.
- [ ] Rebuild media fill controls.
- [ ] Rebuild Border & Shadow panel layout.
- [ ] Rebuild stroke controls.
- [ ] Rebuild shadow controls.
- [ ] Rebuild multi-border controls.
- [ ] Rebuild Blending & Opacity panel layout.
- [ ] Rebuild blend mode picker.
- [ ] Rebuild opacity control.
- [ ] Rebuild panel navigation, close action and scroll restoration.
- [ ] Verify each panel control is connected to the matching Astra model property.

## P5 — Effects, text, vector and composition object UI

- [ ] Rebuild Effects browser category navigation.
- [ ] Rebuild Effects browser search and filtering.
- [ ] Rebuild effect category tiles and list rows.
- [ ] Rebuild effect insertion confirmation and transition.
- [ ] Rebuild Effect Stack row layout.
- [ ] Rebuild effect enable/disable state.
- [ ] Rebuild effect reorder interaction.
- [ ] Rebuild effect duplicate and delete actions where exposed.
- [ ] Rebuild effect parameter controls by parameter type.
- [ ] Rebuild effect reset and default-value actions.
- [ ] Rebuild effect guide/help entry where available.
- [ ] Rebuild Edit Text screen and text input focus behaviour.
- [ ] Rebuild font picker and custom font import.
- [ ] Rebuild text alignment and formatting controls.
- [ ] Rebuild text spacing and line-height controls.
- [ ] Rebuild text fill and stroke entry points.
- [ ] Rebuild shape picker categories and previews.
- [ ] Rebuild vector drawing tool picker.
- [ ] Rebuild vector path editing controls.
- [ ] Rebuild vector fill and stroke controls.
- [ ] Rebuild group and precomposition controls.
- [ ] Rebuild mask controls and mask mode selection.
- [ ] Rebuild parenting selector and hierarchy feedback.
- [ ] Rebuild null object and camera object controls.
- [ ] Rebuild Active Camera View and camera wireframe states.
- [ ] Rebuild Element Properties panel and linked/unlinked state.
- [ ] Verify every advanced object control has an engine implementation or a documented unsupported state.

## P6 — Graph Editor, project settings, export and library UI

- [ ] Rebuild Curve Editor panel proportions and control placement.
- [ ] Rebuild easing preset rail and selected preset state.
- [ ] Rebuild Bezier graph canvas and handle hit targets.
- [ ] Rebuild overshoot overflow menu.
- [ ] Rebuild curve copy and paste menu actions.
- [ ] Rebuild Value Graph axes, grid and labels.
- [ ] Rebuild Value Graph keyframe selection and handle controls.
- [ ] Rebuild Speed Graph axes, grid and labels.
- [ ] Rebuild Speed Graph velocity and influence controls.
- [ ] Rebuild project settings entry and screen hierarchy.
- [ ] Rebuild aspect-ratio and resolution settings.
- [ ] Rebuild frame-rate settings.
- [ ] Rebuild background settings.
- [ ] Rebuild motion blur settings.
- [ ] Rebuild export destination and format selection.
- [ ] Rebuild video encoding settings.
- [ ] Rebuild codec selection and quality controls.
- [ ] Rebuild frame-rate and resolution export controls.
- [ ] Rebuild GIF export settings.
- [ ] Rebuild PNG sequence export settings.
- [ ] Rebuild still-image export settings.
- [ ] Rebuild project-package export settings.
- [ ] Rebuild export progress and cancellation states.
- [ ] Rebuild export success, error and retry states.
- [ ] Rebuild share sheet handoff.
- [ ] Rebuild Elements library item cards and selection mode.
- [ ] Rebuild Element import, duplicate, rename and delete actions.
- [ ] Rebuild Element sharing and project-package handoff.

## P7 — Visual parity, responsive behaviour and release verification

- [ ] Compare Projects screen screenshots at identical device dimensions.
- [ ] Compare New Project screen screenshots at identical device dimensions.
- [ ] Compare empty editor screenshots at identical device dimensions.
- [ ] Compare populated editor screenshots at identical device dimensions.
- [ ] Compare selected-layer screenshots at identical device dimensions.
- [ ] Compare Add Layer menu screenshots at identical device dimensions.
- [ ] Compare every property panel screenshot at identical device dimensions.
- [ ] Compare Effects browser and Effect Stack screenshots at identical device dimensions.
- [ ] Compare Graph Editor screenshots at identical device dimensions.
- [ ] Compare project settings screenshots at identical device dimensions.
- [ ] Compare export settings screenshots at identical device dimensions.
- [ ] Run automated pixel-diff comparison for every fixed reference state.
- [ ] Review typography baseline, weight and truncation mismatches.
- [ ] Review icon geometry and optical alignment mismatches.
- [ ] Review spacing, padding and control density mismatches.
- [ ] Review safe-area and home-indicator mismatches.
- [ ] Review sheet transitions and panel animation mismatches.
- [ ] Review scroll position restoration and focus behaviour.
- [ ] Validate compact iPhone layout.
- [ ] Validate larger iPhone layout.
- [ ] Validate iPad layout and orientation.
- [ ] Validate accessibility without materially changing reference geometry.
- [ ] Verify every visible control has a working engine action.
- [ ] Verify unsupported controls are absent or explicitly disabled with an explanation.
- [ ] Run the full simulator build and test suite.
- [ ] Run the branch IPA workflow and inspect the generated artifact.
- [ ] Validate the final UI on a physical iPhone 11.
- [ ] Validate the final UI on a newer supported iPhone.
- [ ] Validate the final UI on an iPad.
- [ ] Approve visual parity only after every required screen has a reference capture, a matching Astra capture and a reviewed diff.

## Definition of done

- [ ] Set A P0-P7 is complete with reference evidence, passing tests and no unresolved critical gesture-priority mismatch.
- [ ] Set B P0-P7 is complete with side-by-side captures and reviewed visual diffs.
- [ ] All supported controls invoke real Astra engine operations.
- [ ] All project edits survive save, close, reopen, undo and redo.
- [ ] Existing project compatibility is preserved.
- [ ] Simulator build, full test suite and IPA workflow pass on the target branch.
- [ ] Physical-device validation is recorded without substituting simulator results for hardware measurements.


## Execution log

### 2026-12-18 — Set A implementation start

- Confirmed active branch head: `325fb8d9e0cd2cf7a8ca2b0680d3a567b14d7055`.
- Audited the existing timeline viewport model, shared coordinate transform, interaction controller, timeline panel gesture lifecycle, playback clock/display-link driver, and viewport/panel regression tests.
- Found a paused-seek synchronization defect: `TimelinePanel` updated the viewport playhead frame when `currentTime` changed but did not apply the active centered/edge follow policy. The playhead overlay could therefore remain visually centered while timeline content stayed at the previous time origin.
- Implemented a frame-rate-aware seek path that reconciles follow mode and retained the existing follow-off behavior. Routed paused external seeks and Go-to-Timecode through it.
- Added regression tests for centered paused seeking, follow-off seeking, and same-frame follow reconciliation.
- Reference capture tasks remain blocked pending access to the current Alight Motion iOS app/device session; do not infer gesture thresholds or mark reference-capture tasks complete.
- CI baseline at the starting commit: Test Run `50377295087` failed; both jobs reported failure with no step records exposed by the available GitHub response. IPA workflow was skipped by its existing commit-message/manual-dispatch condition. Root cause is not yet established; do not attribute it to source code without job logs.
- Local Xcode/iOS Simulator execution is not available in this repository session. The new regression tests require the branch's macOS Xcode workflow for execution.

- Follow-up architecture finding: `TimelineViewportModel` is transient editor UI state held by `EditorWorkspaceView` as `@State`; it is not serialized into `EditorProject`. Whether viewport state should persist across project reopen remains a reference-verification question, not an assumed behaviour.
- Shared mapping audit: timeline clips, ruler ticks, keyframe lane positions, audio waveform clip bounds, cache coverage and Graph Editor visible ranges derive from `TimelineViewportTransform` / `TimelineCoordinateSpace`. The playhead uses a center anchor in centered-follow mode; this exposed the paused-seek defect fixed in this branch.
- Playback cadence audit: `CompositionPlaybackDriver` uses `CADisplayLink` and samples `CompositionPlaybackClock` at `targetTimestamp`; playback frame state is published only when the frame changes.
- Graph audit: the Graph Editor derives visible composition-frame ranges from the shared viewport transform, converts to layer-local frame ranges for keyframe evaluation, and applies frame-rate scaling for speed graph units.
- Undo/save audit remains in progress; the history snapshot model, workspace transaction hooks and debounced ProjectStore persistence have been located but their complete mutation coverage has not yet been verified.

- Undo audit finding: several one-shot mutations bypassed the timeline transaction hooks: VoiceOver/accessibility clip move, layer reorder and trim, plus keyframe paste/delete context-menu actions. These now use a shared `performEditTransaction` wrapper so the existing workspace history service can register them as one undoable edit.
- Broader transaction coverage remains open. This fix covers the concrete bypasses found in `TimelinePanel`; the remaining editor mutation entry points still require an end-to-end audit.

- Mutation audit result: the workspace's `EditorProjectChangeObserver` captures project changes for debounced undo history, and `ProjectStore.save` coalesces writes with an explicit flush path. Timeline drag/trim/reorder/keyframe-drag operations use explicit transaction hooks. Accessibility clip move, trim and layer reorder, and keyframe paste/delete had bypassed those hooks; they now use `performEditTransaction`.
- Test-gap audit is recorded in `docs/SET-A-TEST-GAPS.md`. Existing tests provide broad model/engine coverage, but real SwiftUI gesture arbitration, UI accessibility mutation undo, orientation/resize behavior, marker interactions and save/reopen integration remain unverified.
- CI follow-up: reran failed jobs for run `50378635561`; the simulator job failed before steps were reported and the validation job remained queued. GitHub returned `steps: null` and `logs_url: null`; the log download endpoint reported no log blob. This is not evidence of a Swift compile or test assertion failure.

- Viewport geometry fix in progress: preserve `centerTime` when lane width changes, including first geometry configuration, while centered-follow remains playhead-anchored and edge-follow re-evaluates its threshold after resizing. Regression tests replace the previous time-origin-preservation assumption with center-anchor assertions.

- Centered playback-follow now has an explicit regression assertion that the playhead maps to the lane midpoint before and after a lane-width change. Frame stepping, follow-aware seek behavior, and ruler-seek offset preservation are covered by the existing viewport tests.

- Viewport center-anchor regression coverage: centered playback keeps the playhead at the lane midpoint at 60 fps, including after lane-width changes. Geometry reconfiguration now preserves the requested center time when follow is off, and centered/edge follow policies are reapplied after geometry updates.

- Additional numeric/geometry audit fixes: viewport zoom now saturates to the maximum scale when multiplication overflows to positive infinity instead of resetting to 1; edge auto-scroll rejects non-positive step values; the viewport-backed coordinate-space initializer normalizes non-finite lane widths before storing them. Added regression tests for all three cases.

- Playback-clock audit: frame position is derived from the absolute monotonic host-time anchor, avoiding accumulated per-tick drift. Added dedicated tests for long-duration timing, pause/resume, seek re-anchoring, looping and end clamping. Also fixed invalid-host-time seeks while playing so they cannot change the frame while leaving the old host-time anchor in place.

- Editor/viewport synchronization audit: added explicit synchronization when composition frame rate or duration changes. A frame-rate change rebases the playhead frame from the unchanged time value and reapplies follow; a duration change immediately clamps the viewport to the new composition bounds. Added regression tests for frame-rate rebasing and duration shrink.

- Playback clock initialization audit found an integer-underflow edge case: the initial frame clamp subtracted one from the unvalidated input duration before applying the minimum duration. It now clamps against the normalized stored duration, with an `Int.min` regression test.

- Playback frame-rate transition audit: the workspace previously reconfigured the clock from the old frame index when composition FPS changed during playback, changing the represented time. The driver now exposes its active FPS; the workspace preserves the same composition-time position and resumes only when the same composition's frame rate changes. Timeline viewport synchronization now uses the driver's rebased frame while playing and the seconds-based playhead while paused.

- Added a frame-rate conversion regression proving that changing from 30 fps to 60 fps preserves the same composition time while the playback clock remains authoritative.

- Transform-boundary audit: clamped extreme finite time values before converting them to horizontal points, and saturated the diagnostic width conversion before converting Double to Int. Added regression tests for both overflow boundaries.

- Extended explicit one-shot history transactions to timeline track visibility, solo, audio mute and lock toggles. These were project mutations routed through the workspace but previously relied only on the delayed project-change observer.

- Gesture cancellation audit found clip-move, trim and track-reorder cancellation paths that restored interaction state but left the pending project-history transaction open. Those paths now close the transaction on cancellation (without creating an undo entry when no project mutation occurred), and the track-reorder early-exit path also closes its transaction.

- Created `docs/ALIGHT-MOTION-TRACEABILITY.md` as the behavior-to-view/model/engine/test/evidence matrix. It records the current evidence classification and explicitly leaves current-iOS reference artifacts pending; P0 reference-capture and matrix-completion checkboxes remain open until those captures exist.

- Evidence labels are now attached to every behavior subsection in the parity research document. Officially documented capabilities are separated from current-iOS UI/gesture details that remain unknown; supplied Astra reference images are explicitly not treated as Alight Motion captures.

- Timeline re-entry fix: the timeline now rebases its playhead frame and reapplies duration/geometry constraints whenever it appears, even when the viewport was already configured. This covers frame-rate or duration changes made while the timeline panel was hidden; the existing follow mode is preserved, and the default centered mode is applied only on first configuration.

- Gesture lifecycle hardening: timeline interactions now cancel and restore preview state when the selected layer changes, the app leaves the active scene phase, or the timeline panel disappears. This includes viewport pan, ruler scrub, clip move, trim, layer reorder, range selection, keyframe move and pinch zoom; cancelled edit transactions are closed without creating a project history entry when no mutation was committed.

- Gesture-cancellation follow-up: a cancelled touch sequence is now blocked from reacquiring its gesture owner before the corresponding SwiftUI GestureState returns to inactive. Pinch zoom has the same cancelled-until-end guard, preventing a selected-layer change or lifecycle cancellation from resuming a partially applied pinch.

- Timecode parser validation is already implemented for minute/second fields in the 0–59 range and frame fields within the normalized composition frame rate. Added explicit regression coverage for invalid minute, second and frame values.

- Added frame-accurate composition start/end navigation to the existing ruler action menu. The engine seeks to frame 0 and the last valid composition frame (duration-frame count minus one), respecting the active follow mode. Added tests for boundaries, centered follow and invalid/zero durations.

- Gesture-priority regression coverage now exercises pinch vs ruler/clip, clip move vs viewport pan in both directions, keyframe move vs clip/reorder, and track reorder vs trim. The shared controller enforces single-owner interaction; the timeline panel restores previews and blocks cancelled gesture reacquisition across selection/lifecycle interruptions.

- Track reorder engine audit found that the root composition's legacy `project.clips` mirror retained stale track indices after composition-layer reorder. Reorder now synchronizes root clip records by clip ID while preserving every clip's start frame; a regression test asserts both layer order and root mirror consistency.

- Delete operations audit: single-layer and multi-layer deletion previously relied only on the delayed project-change observer. Both now close an explicit history transaction around the storage mutation, so delete is a distinct undo step and failed/no-op deletions do not create history entries.
