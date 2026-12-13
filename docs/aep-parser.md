# Native Swift AEP Parser

## Scope

Astra now has a native, read-only Adobe After Effects `.aep` inspection parser. The parser is implemented in Swift and the inspection interface is SwiftUI. It does not use C++, C++ interop, Kotlin, Python at runtime, or third-party AEP libraries.

The current milestone is **binary inspection and semantic extraction**, not conversion into an editable Astra project. The AEP Parser Lab reports what it can decode and retains original source bytes for future decoder work. It does not silently map unknown values into Astra properties.

## Architecture

- `Core/Interchange/AEP/AEPParserModels.swift`: resource limits, chunk records, project-item models, composition timing, layers, property trees and keyframes.
- `Core/Interchange/AEP/AEPContainerReader.swift`: bounds-checked big-endian primitives and iterative RIFX/LIST traversal.
- `Core/Interchange/AEP/AEPProjectDecoder.swift`: semantic reconstruction of project items, compositions, layers, property groups, static value candidates, effect parameter tables and supported keyframe layouts.
- `Core/Interchange/AEP/AEPTextDocumentDecoder.swift`: bounded PostScript-like tokenizer/parser and text/font/paragraph/character-style summary decoder.
- `Features/Projects/AEPParserLabView.swift`: SwiftUI file selection, parser diagnostics, project summary, expandable chunk tree and JSON report export.
- `AstraEditorTests/AEPParserTests.swift`: synthetic binary fixtures and parser regression tests.

The parser is independent of SwiftUI. It runs in a detached user-initiated task so binary scanning and semantic decoding do not block the interface. File access uses the existing coordinated importer and checks the file size before reading.

## Container behavior

The reader currently recognizes the RIFX signature and reads the form identifier and chunk sizes as big-endian values. It traverses LIST and nested RIFX records iteratively, records each chunk's byte offsets, declared and actual lengths, parent, child order, depth, list type, status and diagnostics, and honors even-byte payload padding.

The following input conditions are handled explicitly:

- Invalid signatures and truncated file headers.
- Declared container sizes beyond the available file.
- Bytes after the declared RIFX body.
- Truncated chunk payloads and short chunk-header tails.
- Malformed LIST records.
- Maximum file size (256 MiB), chunk count (500,000) and nesting depth (64).
- Opaque `LIST btdk` payloads, which are not traversed as chunk streams.

The original input buffer remains attached to the parsed snapshot. Unknown records therefore remain recoverable by their chunk index and source offsets. JSON report export deliberately excludes the full original file buffer.

## Currently decoded structures

| Structure | Current behavior | Confidence / limitation |
|---|---|---|
| `Item` | Item ID, legacy ID, type and UTF-8 name | Item type codes 1/4/7; ID agreement checks use the observed little-endian `iide` exception |
| `cdta` | Composition width, height, ticks/frame, ticks/second, frame-rate candidates and duration | Offsets are based on the supplied three-project forensic corpus; not a universal version guarantee |
| `Layr` / `ldta` | Layer ID, name, type, source/parent IDs, quality code, label, rational timing, raw flags, confidence-labelled flag hypotheses, blend-like code and unresolved words | Layer records are decoded only from `Layr`; `SLay`, `CLay` and `DLay` are not treated as layer rows. Blend/flag meanings remain partly hypothetical |
| `tdgp` / `tdbs` | Recursive property-group/leaf tree, match names and tagged display names | Unknown property records remain identified by chunk index |
| `cdat` | Raw bytes plus raw u32 word candidates for short payloads and double candidates for 8, 24, 40 and 72-byte layouts | 8/40-byte layouts expose the first double; 24/72-byte layouts expose the first three doubles. Remaining fields stay raw; this is not a complete semantic type mapping |
| `list` / `lhd3` / `ldat` | Count/size-validated keyframe lists; signed ticks; interpolation codes; 48-byte scalar and 128-byte vector/spatial candidates; spatial slot 0, distance-to-next and tangent fields are retained with explicit confidence labels | 16-byte and other layouts remain unresolved but raw bytes are retained |
| `Pin ` / `sspc` | Source-spec payload is resolved through the footage item's `Pin ` container (with direct `sspc` retained as a compatibility fallback); width and height are 16-bit big-endian values at offsets +32/+36, and the complete raw source-spec bytes are retained | Footage path, proxy and dependency resolution are not decoded |
| `Nmrd` / marker `ldat` 16-byte records | Marker comment plus four UTF-8 text slots; signed marker ticks/interpolation fields and raw tail bytes | Marker tail semantics and full marker value conversion remain unresolved |
| `parT` | Declared parameter count, match name, parameter type code/name, parameter name, observed numeric fields and raw 148-byte `pard` records | Parameter fields are forensic hypotheses; unknown fields remain raw |
| `EfdG`, `EfDf` | Effect-instance group counts | Full layer effect-instance association and conversion are not yet implemented |
| Marker records | Marker-related record counts and `ADBE Marker` match-name detection | Marker timing/name/value conversion remains incomplete |
| `btdk` | Safely tokenized PostScript-like dictionaries, arrays, strings, names, numbers, booleans and escaped/UTF-16BE strings; text, fonts, paragraph runs and character-style summaries | Text layout is a hypothesis validated on 19 supplied documents; original bytes remain preserved and no embedded code is executed |

The 128-byte keyframe decoder distinguishes the observed vector and spatial layouts using the spatial flag byte. Unknown layouts are never coerced into scalar/vector values. Each decoded keyframe retains its raw record bytes.

## Safety and preservation

- AEP input is treated as untrusted data.
- No expression, script, embedded plugin, third-party effect or project code is executed or loaded.
- All binary reads are bounds checked.
- File size, chunk count and nesting depth are bounded.
- Negative keyframe ticks are retained as signed values.
- Unknown chunk data is preserved in the original byte buffer.
- Trailing bytes after the declared RIFX body are preserved.
- A malformed chunk produces diagnostics and does not cause out-of-bounds access.
- A parser report is an inspection artifact, not an importable Astra project.

## Validation

The native parser has sixteen synthetic regression tests covering:

1. RIFX header, nested chunk tree, unknown payload offsets and trailing bytes.
2. Composition/layer reconstruction, little-endian `iide`, frame rate and timing.
3. Property match names, tagged display names, negative ticks, vector keyframes and raw record retention.
4. Opaque `btdk` chunk handling without child traversal.
5. Invalid signatures, oversized input and truncated chunk payloads.
6. Spatial keyframe slots, tangent preservation and confidence annotations.
7. PostScript-like text parsing, font extraction and escaped-string decoding.
8. Effect parameter table decoding, type names and declared-count validation.
9. Conservative `cdat` handling: raw 32-bit words are not mislabeled as doubles.
10. Original unknown payload recovery from the retained source buffer.
11. JSON report encoding without embedding the complete source AEP file.
12. Iterative scanning of a synthetic 100,000-record flat chunk stream.
13. `Nmrd` marker comment/text-slot extraction.
14. 16-byte marker keyframe tick/interpolation extraction with raw-tail preservation.
15. `sspc` footage source dimensions and raw source-spec retention.
16. `ldta` quality code, observed flag-bit hypotheses, unknown bits and unresolved field retention.

The Foundation-only parser core was compiled and tested with Swift 6.2.1 on Linux using a temporary Swift Package test harness. This is not a substitute for the repository's XcodeGen/iOS Simulator build.

## Not yet supported

- AEPX/XML project parsing.
- Full footage path, proxy and external dependency resolution.
- Complete effect-instance association and conversion; parameter field semantics beyond observed offsets.
- Full text-engine parity, remaining character-style keys, advanced font metadata and text animator semantics.
- Marker value conversion.
- Masks, mattes, blend-mode names, time stretch, solo/lock/shy and all layer switches.
- Expressions and plugin execution (intentionally not executed).
- Full shape path geometry and shape operators.
- Complete spatial tangent interpretation and unknown keyframe layouts.
- Mapping parsed AEP data into `EditorProject`, `TimelineComposition`, `TimelineLayer` and renderer behavior.
- Real-project fixture validation against the three supplied forensic samples.

Do not label AEP import or After Effects parity complete until those items have fixture-backed coverage and a verified conversion path.

## Next implementation steps

1. Run the repository's macOS XcodeGen and iOS Simulator workflow on this branch.
2. Validate this Swift reader against the three original AEP fixtures and compare decoded invariants with the Python reference parser.
3. Expand semantic decoding for markers, effects, text documents, footage metadata and shape data.
4. Add a versioned AEP-to-Astra intermediate representation and explicit unsupported-feature reporting.
5. Implement a transactional converter from the intermediate representation into Astra project models, with golden tests before enabling editable import.
6. Add AEPX as a separate reader feeding the same intermediate representation; do not mix XML handling into the RIFX reader.
