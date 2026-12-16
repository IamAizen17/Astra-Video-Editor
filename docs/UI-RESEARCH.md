# Astra UI research: After Effects and Alight Motion

**Purpose:** Verify the interaction semantics behind the supplied references. This is a workflow comparison, not a request to copy either product's branding.

## After Effects: Graph Editor semantics

Adobe distinguishes the Value Graph from the Speed Graph. The Value Graph plots the property's value over composition time. The Speed Graph plots the rate of change. Temporal interpolation affects values over time; spatial interpolation affects a motion path in space. Bezier handles provide control over curve shape. Speed Graph handles expose velocity and influence. Hold interpolation is temporal and produces a step change.

Design implications for Astra:
- Keep Value Graph and Speed Graph as distinct modes with distinct axes and labels.
- Keep the Easing Curve editor distinct from both timeline graphs; it is a normalized interpolation curve, not a property-value plot.
- Preserve incoming/outgoing temporal speed and influence, spatial tangents, roving state and interpolation type in the engine and project model.
- Use the same time viewport and composition-frame conversion in timeline and graph views.
- Never draw a graph mode that does not correspond to the actual selected property data.

## Alight Motion: mobile workflow semantics

Alight Motion's official product information describes a mobile-first editor with multiple graphics, video and audio layers; vector and bitmap content; keyframe animation across settings; easing presets and custom curves; grouping and masking; and effect building blocks. Its official help article for easing curves describes opening the curve editor from a property, positioning the playhead between keyframes, selecting a preset from the right-side controls or dragging curve handles. The X axis represents original project time and the Y axis represents remapped time.

Design implications for Astra:
- Keep the preview, timeline and layer list central to the mobile editing workspace.
- Use compact bottom tool docks, contextual sheets and direct layer manipulation instead of permanent desktop-style sidebars.
- Keep the curve preset rail close to the graph and support direct handle editing.
- Make grouping, parenting, keyframes and effect parameters discoverable from contextual layer actions.
- Treat export formats and advanced features as capabilities that must be backed by real engines, not visual menu items.

## Capability comparison relevant to Astra

Alight Motion publicly lists camera control, vector illustration, H.264 and HEVC video, GIF and PNG sequence export, and project-package sharing. The current Astra engine coverage is narrower. These differences are documented in docs/UI-ENGINE-COVERAGE.md and must remain visible until implemented:
- Camera and adjustment compositing.
- Transition, 3D particle and Aurora engines.
- Full vector illustration, SVG import and layered PSD import.
- Motion blur rendering.
- HEVC, still PNG, image sequence and GIF export.

## Sources

- Adobe, Keyframe interpolation: https://helpx.adobe.com/after-effects/desktop/animate-in-after-effects/animation-keyframes/keyframe-interpolation.html
- Adobe, Animation basics and Value/Speed Graph definitions: https://helpx.adobe.com/after-effects/desktop/animate-in-after-effects/animation-basics/animation-basics.html
- Adobe, Speed graph handles and influence: https://helpx.adobe.com/africa/after-effects/desktop/animate-in-after-effects/speed-between-keyframes/speed.html
- Alight Motion, official product features: https://alightmotion.com/
- Alight Motion Help Center, Animation Easing Curves: https://support.alightmotion.com/hc/en-us/articles/10536934703889-Animation-Easing-Curves
