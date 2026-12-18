# Alight Motion parity traceability matrix

This is the Set A traceability scaffold. No current-app Alight Motion iOS recordings have been supplied or captured in this repository session, so every reference-evidence cell remains pending. Do not treat Astra's existing `docs/References` images as Alight Motion captures.

Evidence labels:
- **Officially documented**: the capability/workflow is described by official Alight Motion material.
- **Observed on current iOS app**: verified against the installed reference app with a recording or screenshot. None are currently recorded in this matrix.
- **Inferred**: a technical consequence derived from documented behavior or observed evidence; must not be used to invent UI.
- **Unknown**: current app behavior, exact gesture, threshold, layout or state transition has not been verified.

| Reference workflow | Evidence classification and known facts | Astra view / interaction surface | Astra model / engine | Existing tests | Reference evidence |
|---|---|---|---|---|---|
| Projects navigation and project creation | **Officially documented** project-oriented workflow and configurable project settings; **Unknown** exact current iOS navigation, cards, sheet layout and defaults. | Projects views; `NewProjectPanel`; `EditorWorkspaceView` | `EditorProject`; `ProjectStore`; project creation services | Project/store tests; current UI flow needs UI tests | Pending current iOS screenshots and screen recording |
| Editor shell and transport | **Officially documented** layer-based editing workflow; **Unknown** exact toolbar order, geometry, labels and transport interaction. | `EditorWorkspaceView`; transport; `PlaybackReadouts` | `CompositionPlaybackDriver`; `CompositionPlaybackClock` | `CompositionPlaybackClockTests`; playback integration gaps in `SET-A-TEST-GAPS.md` | Pending empty-project and populated-project recordings |
| Preview canvas and view options | **Officially documented** distinct preview pan/zoom mode and two-finger behavior; **Unknown** exact current gesture thresholds and control placement. | `EditorPreviewCanvas`; preview controls | `TimelineFrameCompositor`; preview frame store/cache | Preview/render tests; touch/UI tests missing | Pending preview gesture and selected-layer recordings |
| Add-layer flow | **Officially documented** Add workflow and supported layer families; **Unknown** exact current category ordering, labels and transitions. | Add-layer UI in `EditorWorkspaceView` | `TimelineGraphEngine`; composition/layer models | Graph engine tests; Add UI tests missing | Pending Add menu screenshots and recordings |
| Timeline viewport, ruler and follow | **Officially documented** timeline/keyframe workflow; centered/edge follow modes and precise gesture rules are **Unknown** until current iOS capture. | `TimelinePanel`; ruler and viewport gestures | `TimelineViewportModel`; `TimelineViewportTransform`; `TimelineCoordinateSpace` | `TimelineViewportModelTests`; `TimelinePanelInteractionTests` | Pending pan, scrub, pinch, playback-follow recordings |
| Clip selection, movement, trim and split | Source-bounded clip editing and frame mapping are Astra engine behavior; exact Alight Motion tap/drag/trim thresholds and snapping are **Unknown**. | `TimelinePanel`; clip lane and trim handles | `TimelineEditingOperations`; `TimelineWorkspaceCommandService`; source-frame scheduler | `TimelineClipEditingTests`; `TimelineWorkspaceCommandServiceTests` | Pending clip selection/move/trim/split recordings |
| Track hierarchy and layer actions | **Officially documented** parenting, grouping and layer relationships; exact current layer row actions and reorder gestures are **Unknown**. | `TimelineTrackListViews`; `TimelinePanel`; layer context actions | `TimelineLayerHierarchy`; `TimelineWorkspaceCommandService` | `TimelineWorkspaceCommandServiceTests`; hierarchy tests in `TimelinePanelInteractionTests` | Pending track controls, hierarchy and reorder recordings |
| Move & Transform | **Officially documented** keyframe-capable transform properties; exact panel arrangement, numeric controls and gesture response are **Unknown**. | `LayerTransformPanel`; transform overlay | `TimelineGraphEngine`; `TimelineKeyframeEditing`; compositor transform resolution | `TimelineKeyframeEditingTests`; `TimelineTransformOverlayGeometryTests` | Pending complete Move & Transform workflow recording |
| Keyframes and Graph Editor | **Officially documented** keyframe easing, Bezier editing, curve presets and graph workflows; exact current panel states and touch thresholds are **Unknown**. | `TimelineKeyframeLaneView`; `TimelineGraphEditorPanel` | `TimelineGraphEvaluation`; `TimelineKeyframeEditing`; compiled graph evaluator | `TimelineKeyframeEditingTests`; `TimelineGraphEngineTests` | Pending keyframe and Graph Editor recordings |
| Effects browser and stack | **Officially documented** effect workflows and supported effect capabilities; exact current effect browser, stack ordering and parameter UI are **Unknown**. | Effects browser/panel in Editor features | `TimelineEffectCategory`; effect graph and compositor processing | `TimelineGraphEngineTests`; effect renderer tests | Pending effect browser and parameter editing recordings |
| Text, shapes and vector editing | **Officially documented** text, vector and shape capabilities; exact current controls and creation flow are **Unknown**. | `TextLayerSettingsPanel`; `ShapeSettingsPanel`; vector drawing panel | Text/shape models; `TimelineGraphEngine`; compositor source rendering | Graph/keyframe tests; UI creation tests missing | Pending text, shape and vector workflow recordings |
| Groups, masks, parenting, nulls and cameras | **Officially documented** parent/child relationships, nulls, groups, masks and cameras; exact UI actions and restrictions are **Unknown**. | Layer action/property panels | `TimelineLayerHierarchy`; `TimelineWorkspaceCommandService`; composition scheduler | Workspace command and graph engine tests | Pending object creation and hierarchy recordings |
| Audio editing | **Officially documented** audio import, extraction and audio-layer editing capabilities; exact current audio timeline UI and gestures are **Unknown**. | Audio layer controls; audio settings panels | `TimelineAudioScheduler`; `TimelineAudioMixer`; audio effect graph | `TimelineAudioAutomationTests`; audio renderer tests | Pending audio import, trim, mute, solo and automation recordings |
| Export and project sharing | **Officially documented** export formats and project-package workflow; exact current settings, progress and failure states are **Unknown**. | Export and share panels | `CompositionExportService`; project package/storage services | Export integration tests; current UI state coverage pending | Pending export/share screenshots and recordings |

## Capture record format

For every capture, add a row-level evidence ID and record:
1. Alight Motion version/build, device model, iOS build, orientation, display scale/zoom and accessibility settings.
2. Source recording path and still-image paths under a versioned reference folder.
3. Initial state, action sequence, touch count, start target, hold duration, movement path, release/cancel action and resulting state.
4. Whether the behavior is official, directly observed, inferred or still unknown.
5. Matching Astra source files, engine API, automated test names and device acceptance result.

## Acceptance rule

A traceability row is not complete until it has a real Alight Motion reference artifact, an Astra implementation mapping, an automated test where deterministic, and a device/UI verification result. A pending row must remain pending; do not replace missing reference evidence with assumptions.
