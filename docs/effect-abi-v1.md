# Astra Effect Package ABI v1

This document defines the clean-break Astra effect format. It is the first Astra ABI, not a compatibility revision of the retired Aether ABI.

## Package container

The public package extension is `.astraeffect`. A package is a ZIP archive containing `manifest.json`, `shader.metal`, optional `preview.png`, and any declared resource files such as 3D LUTs. Archive paths must be relative, normalized, unique, and may not contain parent traversal. The archive reader must enforce compressed and expanded byte limits before extraction. Installation is staged and atomic.

The Swift manifest model is introduced in `AstraEffectPackageABI.swift`. Its schema and shader contract versions are both 1. The manifest's ordered `passes` list is the render graph. Each pass has a unique ID, entry point, and scale in [1/16, 1]. The first pass receives the package input; later passes receive the previous pass output. Every pass also receives the immutable original source texture. Every non-final pass must declare a unique intermediate `target`; the final pass must omit `target` and writes to the requested output. Pass order is manifest order, never inferred from IDs or filenames. The host owns intermediate texture allocation and releases intermediates after command-buffer completion.

A missing `passes` field in a package manifest is normalized to one pass named `main` using the package's declared legacy entry point. This is a manifest decoding rule for one-pass packages, not support for the old Aether package extension or old shader ABI.

## Temporal access

Temporal dependencies use one `texture2d_array<half>` binding. Layer order is ascending signed frame offset; negative offsets are past frames and positive offsets are future frames. The current source is not stored in the temporal array and remains available as the original-source binding. The manifest declares the maximum requested array depth, hard-capped at 64. The host resolves and deduplicates composition frames, applies the declared order, and passes the actual populated count and offset-to-layer table in the render context. Required missing frames fail the render. The host may reject an allocation that exceeds the per-render memory budget; it must not silently drop required layers.

## Parameters

Groups are recursive containers, with ordered children, independent collapse state, and an optional enable toggle. Typed values are defined by the Astra ABI itself rather than reusing the retired ABI's parameter value enum. Action buttons are metadata-only controls and never occupy a shader parameter slot. Group enable state gates descendants without changing their values. Gradient curves use ordered normalized control points and either linear or smooth interpolation; the host evaluates them into a 1D LUT. A 3D LUT is a validated package resource and is uploaded as a 3D texture. Qualifiers carry a target color and explicit tolerance/softness values. Channel selectors are restricted to RGBA, luminance, red, green, blue, and alpha.

## Look packages

A Look manifest omits `shaderFile` and declares an empty `passes` array. A Look is an ordered list of tool instances. Each tool owns a package reference, an independent parameter-value dictionary, and an enabled flag. The manifest preserves tool order and disabled tools; the renderer skips disabled tools while connecting the previous enabled output to the next enabled input. Disabled tools are omitted from the render graph, connecting the previous enabled output directly to the next enabled input. Reordering changes render order and cache identity. The first supported tool set is Optical Diffusion, Lens Vignette, and Colorista. No other tool is considered implemented until its control model is independently researched and recorded.

## Deferred work and non-goals

Time Displacement is not represented by this discrete temporal array. Posterize Time is clip scheduling, not a shader effect. Neither belongs in this ABI.

## Implementation status

The typed schema and pure manifest validation are implemented. The Astra effect archive service safely extracts .astraeffect ZIP packages, validates package resources, resolves Look dependencies, and compiles every declared Metal kernel. Validation enforces ordered intermediate targets, a target-free final pass, sorted signed temporal offsets, action-only buttons, nested groups, ABI-native typed values, scalar default ranges, and ordered Look tool chains. Ordered multi-pass command encoding, temporal and layer texture binding, and renderer-graph integration are implemented. All 24 bundled effect packages are stored directly as native `.astraeffect` directories with `manifest.json` and `shader.metal`, and are compiled from those assets without the runtime legacy migration adapter. Native external-package management UI, full Look rendering, LUT resource binding, archive adversarial tests, and pixel-parity tests remain separate implementation and verification gates. This document does not claim those systems are complete.


## Runtime integration update

The renderer now accepts Astra ABI v1 effect nodes and executes the manifest's ordered pass list through a dedicated Metal executor. Intermediate textures are allocated at each pass scale; temporal frames and layer references are bound through the established texture slots and execution-context layout. Bundled built-in effects are loaded from their native ABI v1 package assets and compiled directly with their declared Astra entry points. No in-memory conversion of bundled legacy packages is performed.

The migration adapter currently maps the existing v2 parameter value types to the v1 typed schema and preserves the established Metal record layout with the v1 header. Advanced v1 resource types such as LUT texture sampling still require a dedicated resource binding implementation. Bundled-effect migration tests must pass before this compatibility route is considered complete.


## ABI v1 execution context

The v1 render-context buffer preserves the established 208-byte region/dependency prefix and appends a 16-byte `float4 scaleInfo`, for a total of 224 bytes. Its components are input-pixels-per-output-pixel X/Y and output-to-source scale X/Y. Kernels that sample an input at a different pass scale use `scaleInfo.xy` when converting output thread positions into input texture coordinates. A v1 Metal context declares the original four 16-byte vectors, nine temporal-offset vectors, then `float4 scaleInfo`. Legacy v2 kernels adapted in memory continue to read the unchanged 208-byte prefix; the appended scale vector is ignored by those single-pass compatibility kernels.
