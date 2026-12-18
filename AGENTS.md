# Astra Editor Agent Contract

Read this file before every implementation task.

## Repository workflow
- For the Alight Motion parity execution, the owner-authorized active branch is `feature/alight-motion-parity`. Keep all Set A implementation and validation changes on this branch; do not redirect work to `rebranding` or `main`.
- The root `task.md` is the active P0–P7 execution ledger. `docs/TASK-LEGACY-REFERENCE.md` is reference-only.
- Never reset, force-push, or rewrite `main`.
- Do not merge the PR without explicit owner approval.
- Update TASK.md after meaningful work and keep documentation aligned with implementation.

## Project generation and builds
- Do not commit an `.xcodeproj` or `.xcworkspace`.
- `project.yml` is the source of truth. GitHub Actions installs XcodeGen and generates the Xcode project during CI.
- Build IPA artifacts through `.github/workflows/manual-ipa.yml`.
- Unsigned IPA artifacts are not installable until signed with an appropriate certificate and provisioning profile.
- Keep generated build products out of Git.

## Architecture
- Keep the app modular by responsibility: App, Core/Models, Core/Storage, Core/Media, Core/Rendering, Features, and Tests.
- Keep domain models and media/project services independent from SwiftUI views.
- Features own their presentation and coordinate through explicit services or state stores.
- Avoid giant view files and global mutable state.
- Keep media operations bounded, cancellable where practical, and safe for large files.
- Persist project data atomically and keep imported assets inside app-owned project storage.
- Preserve source files; do not mutate originals.

## Product constraints
- Native Swift and SwiftUI.
- iOS/iPadOS 16.0 minimum; support iPhone and iPad with adaptive layouts.
- Newer iOS visual APIs must be guarded with availability checks and have iOS 16-compatible fallbacks.
- Vanta Studio is a technical reference for media importing, file handling, storage and CI only. Do not copy Vanta source code.
- Do not port Vanta's compressor, compression UI, or encoding engine.
- Astra must have its own editor, timeline, composition, rendering and effects architecture.
- Use the approved Astra technical-mobile design language: near-black and charcoal surfaces, restrained electric-blue accent, compact contextual controls, and adaptive iPhone/iPad layouts. Treat docs/References as normative visual and interaction specifications. Keep every visible action connected to a real engine; unavailable features must be documented in docs/UI-ENGINE-COVERAGE.md and must not be presented as functional.

## Engineering standards
- Inspect relevant code and docs before editing.
- Preserve existing user work and unrelated behavior.
- Validate Swift syntax/builds/tests through GitHub Actions when local Apple tooling is unavailable.
- Do not claim a build or IPA succeeded until the corresponding workflow artifact exists.
- Report exact checks and remaining limitations.
