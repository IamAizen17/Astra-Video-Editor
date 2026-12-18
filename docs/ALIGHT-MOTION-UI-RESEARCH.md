# Alight Motion iOS UI and Design Research

> Research date: 2026-12-18  
> Target: current Alight Motion iOS experience, with iPhone as the primary parity reference and iPad as an adaptive layout reference.  
> Purpose: define the complete screen, component, state and visual-system inventory for Astra's second-stage UI replication.  
> Evidence policy: official product/help documentation establishes feature and workflow facts; screenshots supplied in `docs/References` establish Astra's approved visual requirements; current-app captures are required for exact geometry, iconography, animation and undocumented interaction details.

## 1. Research conclusion

Alight Motion is not a conventional single-track video editor. It is a mobile motion-design workspace built around a composition preview, a multi-layer timeline, contextual layer/property tools, keyframe animation, graph/easing editing, compositing, effects, vector/text creation, reusable Elements, project settings and export. Its UI changes according to the current editing context: no layer selected, a layer selected, a property panel open, a graph editor active, a layer/object tool active, or a modal workflow active.

The official feature inventory confirms multiple graphics/video/audio layers; vector and bitmap content; keyframe animation across settings; easing presets and custom curves; grouping and masking; color adjustment; velocity-based motion blur; camera controls; hierarchical parenting; effects; project packages; reusable Elements; and video, GIF, PNG-sequence and still-image export. The iOS App Store listing also describes copy/paste of full layers or styles, bookmarks and custom fonts. These are product capabilities, not proof that every capability has the same UI on every platform or app version. Sources: [official Alight Motion product page](https://alightmotion.com/), [iOS App Store listing](https://apps.apple.com/us/app/alight-motion/id1459833443).

The exact screen geometry, icon shapes, panel transitions, hit areas, touch thresholds and control ordering must be measured from the current iOS app. Official help pages often contain screenshots and procedural descriptions but explicitly warn that menus may vary by app version and device. Therefore, the research below distinguishes feature/workflow facts from exact visual details that still require capture.

## 2. App navigation and Projects library

### 2.1 Projects landing area

The Projects area is the user's project entry point and contains the project library. The official Elements guide places Elements in a separate sub-tab under Projects. The UI inventory for parity must include:
- Projects navigation/header and its primary actions.
- Project list/grid presentation and project preview thumbnails.
- Project title and available metadata.
- Project opening action.
- Project selection mode and multi-selection.
- Project rename, duplicate, delete and share/export actions where present in the current iOS build.
- Project sorting/filtering controls where present.
- Empty library state.
- Project import/template entry points and any subscription/account prompts shown by the current build.
- Elements sub-tab, Element cards, selection mode and Element actions.

Exact card shape, project metadata, sorting menu, navigation tabs and icon positions require current-app capture. Do not infer them from Android screenshots or old tutorials.

### 2.2 Elements library

Elements are reusable components similar to groups, stored separately from regular projects and accessible from the Elements sub-tab. An Element may be inserted into a project while retaining a link to its original source. Text and other exposed properties can be customized through Element Properties. Users can edit the original Element, convert it to a normal group, rename, duplicate, delete, export or share it. Missing linked Elements can be represented by embedded project copies, with recovery/recreation actions. Source: [Elements: The Complete Guide](https://support.alightmotion.com/hc/en-us/articles/10536791122449-Elements-The-Complete-Guide).

UI surfaces to capture:
- Elements library tab.
- Download Elements flow.
- Element import state.
- Element selection and multi-select.
- Element Properties panel.
- Linked Element edit action.
- Convert to Group action.
- Recreate Linked Project action for missing sources.
- Element settings.
- Element package export/share flow.
- Element rename and deletion confirmation.

### 2.3 New Project and Element creation

The official getting-started material describes choosing resolution, frame rate and duration when creating a project. Element creation also exposes resolution, frame rate and background settings. Existing projects expose settings through the editor's top-right Settings action. Sources: [Getting Started with Motion Design](https://alightmotion.com/blog/getting-started-with-motion-design/), [Project Settings](https://support.alightmotion.com/hc/en-us/articles/10537431788049-How-do-I-change-the-settings-of-an-existing-project), [Elements guide](https://support.alightmotion.com/hc/en-us/articles/10536791122449-Elements-The-Complete-Guide).

UI inventory:
- Project creation entry point.
- Project name.
- Aspect ratio or canvas format.
- Resolution.
- Frame rate.
- Duration.
- Background color/transparency.
- Create/cancel actions.
- Element creation mode and Element-specific settings.
- Validation and unavailable-format states.

Exact presets, menu layout, default values and control styling must be captured from the installed iOS build.

## 3. Main editor workspace

The editor is a context-sensitive mobile workspace. Its core regions are:

1. **Top editor bar:** project navigation/back, project title, settings, export and any current-version overflow actions.
2. **Composition preview:** canvas, layer selection bounds, transform handles, guides and preview navigation controls.
3. **Transport/time controls:** playback, frame stepping, undo/redo, current time and bookmark/marker actions as exposed by the current build.
4. **Timeline:** time ruler, playhead, layer rows, clip regions, keyframe indicators, audio waveforms and markers.
5. **Contextual action area:** actions for the currently selected layer or object.
6. **Add Layer control:** opens media, audio, shape, text, object, Element and drawing/vector insertion flows.
7. **Property panels:** edit the selected layer's transform, fill, border/shadow, blending, effects, text and audio properties.

The official Quick Start Guide describes the basic workflow as adding layers, adjusting them and animating them. It notes that menus may vary across versions and devices. Source: [Alight Motion Quick Start Guide](https://support.alightmotion.com/hc/en-us/articles/10536777320337-Alight-Motion-Quick-Start-Guide).

Required editor states:
- Empty composition.
- One selected layer.
- Multiple selected layers.
- No selected layer.
- Timeline with multiple mixed media types.
- Timeline with property keyframes visible.
- Contextual action panel open.
- Add Layer menu open.
- Property panel open.
- Curve Editor active.
- Graph Editor active.
- Preview pan/zoom mode active.
- Active Camera View active.
- Modal sheet or export flow active.

The exact top-bar order, dock arrangement, panel widths, preview-to-timeline split, time readout, iconography and animation must be captured from the current iOS app. The approved Astra reference set under `docs/References` remains binding where it provides explicit screenshots and annotations.

## 4. Composition preview and view controls

The preview represents the composition canvas, not the timeline. It can show layer bounds, selection handles, camera wireframes, guides and the rendered composition. Alight Motion's Preview Pan and Zoom help article documents a dedicated Pan and Zoom Mode. With no layer selected, two-finger pinch zooms and navigates the project; a two-finger double tap re-centers to 100%, and repeating the gesture restores the previous zoom and position. When a layer is selected, two-finger gestures edit that layer instead. The View Options panel also exposes preview zoom. Active Camera View recenters to 100% on activation and restores the previous preview zoom state when disabled. Source: [Preview Pan and Zoom](https://support.alightmotion.com/hc/en-us/articles/10536990235409-Preview-Pan-and-Zoom).

UI elements:
- Composition canvas and background.
- Layer selection outline and transform handles.
- Preview zoom control.
- Pan and Zoom Mode toggle.
- View Options panel.
- Guide/overlay controls.
- Active Camera View toggle.
- Camera wireframe and active-camera preview states.
- Preview quality or playback view options where shown in the current build.

Capture the exact mode indicator, double-tap timing, pinch anchor, zoom step behaviour, reset affordance and state restoration. Do not conflate preview navigation with timeline navigation.

## 5. Timeline and layer workspace

The timeline is a multi-layer arrangement surface. It must visually distinguish the ruler, current-time indicator, layer rows, clip regions, keyframes, markers and audio waveforms. The official help material confirms the role of the timeline in navigating between keyframes and the performance guide discusses scrolling through projects. The exact current iOS scroll model, fixed-playhead anchor and pinch behaviour must be confirmed with current-app recordings.

UI elements to inventory:
- Time ruler, labels, major/minor ticks and timecode.
- Playhead/current-time indicator.
- Layer rows and row dividers.
- Layer names, thumbnails and media/object type indicators.
- Layer selection and multi-selection states.
- Clip bodies and selected clip borders.
- Leading/trailing trim affordances.
- Keyframe diamonds and active-property distinction.
- Expanded property/keyframe lanes.
- Audio clips and waveform visualization.
- Markers/bookmarks.
- Snapping guides and drag feedback.
- Lock, visibility and solo controls where present.
- Group and precomposition hierarchy.
- Context menu and long-press actions.
- Timeline height or workspace resize affordance if present.

The current app must be tested to determine whether timeline content scrolls beneath a fixed playhead, whether the playhead moves within the viewport in some modes, how manual scrolling interacts with playback, and how the UI resumes follow. These details are not fully specified by public support articles.

## 6. Add Layer and insertion flows

The Quick Start workflow is add, adjust, animate. Official camera documentation explicitly locates Camera in the Add Layer > Object category on iPhone/Android. The Elements guide places Element insertion in the Add menu. This establishes a contextual insertion system, but exact category order and labels must be captured from current iOS. Sources: [Quick Start](https://support.alightmotion.com/hc/en-us/articles/10536777320337-Alight-Motion-Quick-Start-Guide), [Camera Objects](https://support.alightmotion.com/hc/en-us/articles/10536993608977-Camera-Objects-Guide), [Elements](https://support.alightmotion.com/hc/en-us/articles/10536791122449-Elements-The-Complete-Guide).

Categories and surfaces to inspect:
- Media import.
- Audio import.
- Shape library.
- Text insertion.
- Object insertion, including Camera and Null.
- Element library.
- Vector drawing and freehand drawing.
- Any current-version recording, stock, template or other insertion destinations.
- Each category's back navigation, empty state, permissions and import progress.

For each inserted layer type, capture the exact resulting timeline row, preview state, selected state, default duration and contextual actions.

## 7. Layer property panels and contextual editing

The selected layer exposes property-specific editing surfaces. Official documentation confirms keyframe animation for settings such as location, scale, rotation, color and opacity. The iOS listing also identifies custom fonts, solid/gradient fills, stroke, shadow, blending and compositing. Sources: [official product page](https://alightmotion.com/), [Animation Easing Curves](https://support.alightmotion.com/hc/en-us/articles/10536934703889-Animation-Easing-Curves), [App Store listing](https://apps.apple.com/us/app/alight-motion/id1459833443).

### 7.1 Move & Transform
- Position X/Y and any exposed Z/depth control.
- Anchor/pivot.
- Scale and linked/unlinked axes.
- Rotation.
- Skew.
- Numeric entry and direct manipulation.
- Keyframe controls.
- Graph/curve entry.
- Reset and overflow actions.

The supplied Astra Move & Transform references include an annotated layout requirement. Those images are binding for the Astra recreation; capture current Alight Motion screens separately to resolve any mismatch.

### 7.2 Color & Fill
- No fill.
- Solid color.
- Gradient.
- Media or source fill where supported.
- Color picker.
- Alpha/opacity.
- Color-related keyframe state.
- Reset and recent-color states where present.

### 7.3 Border & Shadow
- Stroke enable/disable.
- Stroke color, width and style.
- Shadow enable/disable.
- Shadow color, blur, offset and other current controls.
- Multiple borders.
- Per-property keyframe affordances where supported.

### 7.4 Blending & Opacity
- Opacity.
- Blend mode selector.
- Group/compositing interaction.
- Selection and reset states.

### 7.5 Text editing
- Text entry and keyboard presentation.
- Font family and custom font selection.
- Font size and weight/style.
- Alignment.
- Character and line spacing.
- Text color/fill.
- Text stroke and shadow.
- Text box geometry and overflow.
- Text animation/keyframe properties.

### 7.6 Audio editing
- Volume.
- Audio fade/automation controls where present.
- Extract Audio action from a video layer.
- Audio replacement and source selection.
- Track-level mute/solo where present.

The official audio extraction workflow is a layer context action: select the video layer, open the three-dot menu, choose Extract Audio. Source: [Extract Audio from a Video Layer](https://support.alightmotion.com/hc/en-us/articles/13398462602257-How-do-I-extract-audio-from-a-video-layer).

## 8. Keyframes, Curve Editor and Graph Editor

Alight Motion's official easing guide documents keyframes on properties, a Curve Editor opened from a property, scrolling the playhead between keyframes to expose the interval curve, preset selection and direct Bezier handle editing. The X axis represents original project time and the Y axis represents remapped time. Each adjacent pair of keyframes has its own easing curve. The guide also documents advanced Bounce, Elastic, Cyclic, Random, Steps and Elastic Steps easing, overshoot, curve copy/paste and paste-to-all for the selected property. Source: [Animation Easing Curves](https://support.alightmotion.com/hc/en-us/articles/10536934703889-Animation-Easing-Curves).

UI elements:
- Keyframe creation/deletion controls.
- Active/inactive keyframe glyphs.
- Keyframe selection and drag affordances.
- Curve Editor entry point.
- Current interval curve.
- Preset rail.
- Bezier handles and curve canvas.
- Overshoot toggle in overflow menu.
- Copy Curve and Paste Curve actions.
- Paste Curve to All Keyframes action.
- Value Graph.
- Speed Graph.
- Axis labels, grid and value readouts.
- Keyframe handles and velocity/influence controls where available.

The Curve Editor, Value Graph and Speed Graph are related but distinct editing contexts. The UI must not represent them as one interchangeable graph. The current Alight Motion iOS build must be inspected to confirm how these graph modes are reached and how they are arranged.

## 9. Effects browser and effect stack

The official product page describes a large building-block effect library and the Effects Guide documents access to effect-specific guides from within the app. The public effect catalog lists a broad set of effects. Sources: [Effects Guide](https://support.alightmotion.com/hc/en-us/articles/10536991943569-Effects-Guide), [Effects catalog](https://guide.alightmotion.com/effects/).

UI elements:
- Effects entry from selected layer.
- Effect browser category navigation.
- Search/filter.
- Effect cards/list rows and effect descriptions.
- Effect guide/help entry.
- Add effect action.
- Effect stack order.
- Enable/disable effect.
- Reorder effect.
- Duplicate/remove effect if supported.
- Effect parameter panel.
- Parameter-specific controls such as slider, numeric field, color, toggle, picker and curve control.
- Reset parameter and reset effect.
- Effect comparison/preview affordances where available.

Do not expose the complete public catalog as supported Astra functionality unless the effect runtime actually implements each effect. Keep UI-engine coverage truthful.

## 10. Composition objects, groups, masks, parenting and cameras

Official Alight Motion documentation describes one-way hierarchical parenting: a child inherits parent position, rotation and scale; a parent can have multiple children; a layer may have at most one parent; hierarchy can be chained; and timeline order does not determine parenting. The guide also describes Null Objects and parent-selection behaviour. Source: [Layer Parenting and Null Objects](https://support.alightmotion.com/hc/en-us/articles/10536997444369-Layer-Parenting-and-Null-Objects).

Camera Objects are layers that determine the rendered composition view and can animate position, size and rotation. They support multiple cameras, camera cuts, parent/child relationships, focus blur and fog. Active Camera View changes only the editor preview view, not the exported project. Source: [Camera Objects Guide](https://support.alightmotion.com/hc/en-us/articles/10536993608977-Camera-Objects-Guide).

UI surfaces:
- Group and precomposition actions.
- Group hierarchy and collapsed/expanded states.
- Mask creation and mask-mode controls.
- Parent selection menu.
- Parent-child relationship indicator.
- Null Object insertion and wireframe.
- Camera insertion and camera wireframe.
- Active Camera View toggle.
- Camera selection and camera switching.
- Focus blur and fog controls.
- Layer context menu for grouping, parenting and object actions.

The exact menu layout and camera tool presentation require current iOS capture.

## 11. Vector and drawing UI

The official product page identifies vector illustration, bitmap support and custom vector/freehand illustration. The exact drawing workspace and toolbar inventory is version-specific and must be captured.

Required UI inventory:
- Shape picker and shape catalog.
- Vector drawing entry point.
- Pen/path creation.
- Point/handle editing.
- Path closure and selection.
- Fill and stroke.
- Freehand drawing.
- Vector import where available.
- Shape editing and transform.
- Drawing Progress and other vector-related effect controls.
- Tool selection, active tool feedback and cancellation.

Do not infer a full desktop vector toolset from the broad product claim. Record only controls present in the current iOS build.

## 12. Project settings

Existing project settings are opened from the Settings icon in the editor's top-right corner. The official help article confirms that changing settings may slightly change layer alignment and require manual adjustment. Source: [Changing Existing Project Settings](https://support.alightmotion.com/hc/en-us/articles/10537431788049-How-do-I-change-the-settings-of-an-existing-project).

Capture and document:
- Aspect ratio and canvas format.
- Resolution.
- Frame rate.
- Background.
- Motion blur.
- Any current-version advanced project settings.
- Save/apply/cancel behaviour.
- Confirmation or warning states when settings affect composition geometry.
- Preview updates after settings changes.

## 13. Export and sharing

The official product page and App Store listing describe video, GIF, image-sequence and still-image export, plus editable project-package sharing. Project package backup is documented as an export action that produces a share link and QR code. Sources: [official product page](https://alightmotion.com/), [App Store listing](https://apps.apple.com/us/app/alight-motion/id1459833443), [Project Package backup](https://support.alightmotion.com/hc/en-us/articles/13724965664785-How-do-I-back-up-my-projects).

UI inventory:
- Export entry point.
- Export destination/format selection.
- Video format and encoding settings.
- Resolution and frame rate.
- Codec and quality controls.
- GIF settings.
- PNG sequence settings.
- Still-image export.
- Project package export.
- Progress and cancellation.
- Completion and share handoff.
- Error and retry.
- Permission and storage failure states.

Exact supported codecs, setting names, control ordering and export sheet geometry must be captured from the current iOS build.

## 14. Visual language and component system

The current research establishes functional UI regions but does not establish a reliable full color/typography specification from text-only documentation. Exact values must be measured from screenshots, not guessed.

Record these tokens from the current app:
- App background and secondary surface colors.
- Preview background and composition transparency presentation.
- Timeline background and track separator colors.
- Selected, active, pressed, disabled and destructive colors.
- Text primary, secondary and disabled colors.
- Accent color usage.
- Sheet and modal surface colors.
- Border and divider colors.
- Typography family, size, weight, line height and tracking.
- Icon family, stroke width, fill strategy and optical alignment.
- Corner radii and control heights.
- Spacing scale and safe-area rules.
- Animation duration, easing and transition style.
- Touch target dimensions and hit slop.
- Scroll indicators and overscroll behaviour.

Measure all values at the same display scale and account for safe areas. Do not take a pixel value from a screenshot and reuse it as a fixed point value without converting for the reference device scale.

## 15. Responsive and platform behaviour

The official product materials identify iPhone, iPad and Android support. The official help pages explicitly note that menu layouts can differ by version and device. Therefore:
- Treat iPhone as the primary exact reference for the mobile editor.
- Capture iPad separately; do not assume the iPhone layout simply scales up.
- Record whether panels become wider, side-by-side or remain modal on iPad.
- Record safe-area and orientation behaviour.
- Record keyboard presentation and focus behaviour.
- Record split-view/multitasking behaviour where supported.
- Keep platform differences documented instead of forcing a false pixel-identical layout across different form factors.

## 16. Blurrr additions that complement Alight Motion

Blurrr is a secondary behaviour source, not the visual design authority. Its useful additions for Astra are limited to workflows that complement Alight Motion without changing Alight Motion's interaction priority:
- Direct vertical layer reorder with a large, discoverable drag affordance.
- Horizontal whole-layer timing movement that preserves internal clip offsets.
- Independent keyframe dragging.
- Variable-speed keyframes and time-remapping workflow.
- Contextual layer actions that reduce navigation overhead.

Blurrr's exact current iOS gestures and visual details must also be captured before implementation. Do not borrow Blurrr visual styling into the Alight Motion UI replication.

## 17. Evidence and implementation protocol

Every UI element must have:
1. A current Alight Motion iOS screenshot or recording.
2. A screen/state identifier.
3. Measured geometry and visual tokens.
4. A gesture/interaction description where interactive.
5. An Astra destination view/component.
6. A backing model or engine API.
7. A UI or unit test.
8. A screenshot-diff result.

Evidence labels:
- **Documented:** described by official Alight Motion product/help documentation.
- **Observed:** captured directly from the current iOS app.
- **Inferred:** likely behaviour based on related documented workflows but not yet captured.
- **Unknown:** insufficient evidence; must not be implemented as a claimed 1:1 behaviour.

## 18. Official sources

- [Alight Motion official product and feature overview](https://alightmotion.com/)
- [Alight Motion iOS App Store listing](https://apps.apple.com/us/app/alight-motion/id1459833443)
- [Quick Start Guide](https://support.alightmotion.com/hc/en-us/articles/10536777320337-Alight-Motion-Quick-Start-Guide)
- [Getting Started with Motion Design](https://alightmotion.com/blog/getting-started-with-motion-design/)
- [Preview Pan and Zoom](https://support.alightmotion.com/hc/en-us/articles/10536990235409-Preview-Pan-and-Zoom)
- [Animation Easing Curves](https://support.alightmotion.com/hc/en-us/articles/10536934703889-Animation-Easing-Curves)
- [Effects Guide](https://support.alightmotion.com/hc/en-us/articles/10536991943569-Effects-Guide)
- [Effects catalog](https://guide.alightmotion.com/effects/)
- [Camera Objects Guide](https://support.alightmotion.com/hc/en-us/articles/10536993608977-Camera-Objects-Guide)
- [Layer Parenting and Null Objects](https://support.alightmotion.com/hc/en-us/articles/10536997444369-Layer-Parenting-and-Null-Objects)
- [Project Settings](https://support.alightmotion.com/hc/en-us/articles/10537431788049-How-do-I-change-the-settings-of-an-existing-project)
- [Elements: The Complete Guide](https://support.alightmotion.com/hc/en-us/articles/10536791122449-Elements-The-Complete-Guide)
- [Elements: Retiming Marks](https://support.alightmotion.com/hc/en-us/articles/10536930693265-Elements-Retiming-Marks)
- [Extract Audio from a Video Layer](https://support.alightmotion.com/hc/en-us/articles/13398462602257-How-do-I-extract-audio-from-a-video-layer)
- [Project Package backup](https://support.alightmotion.com/hc/en-us/articles/13724965664785-How-do-I-back-up-my-projects)
- [Motion Blur](https://support.alightmotion.com/hc/en-us/articles/10537118778129-Motion-Blur)
- [Performance Guide](https://support.alightmotion.com/hc/en-us/articles/10537513451793-Performance-Guide)

## 19. Research limitations

- Official public documentation does not publish exact iOS control coordinates, color tokens, typography metrics, gesture thresholds or recognizer priority.
- Some help pages were last updated years ago and may not reflect the current app release.
- Official guides warn that menus vary by app version and device.
- App Store feature descriptions establish advertised capabilities, not exact implementation or screen layout.
- Blurrr public descriptions and tutorials are secondary evidence and do not define Alight Motion's UI.
- Exact 1:1 acceptance requires fresh captures from the current Alight Motion iOS app and side-by-side Astra validation.
