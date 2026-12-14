# Astra rebranding and interface redesign

This branch is the long-lived development line for the Astra product redesign. Keep all follow-up work on `rebranding` and update the existing redesign PR until the maintainer explicitly requests a branch change.

## Current scope

- Projects import menu for Astra `.astrapjf` packages and After Effects `.aep` files.
- Files app document importing with security-scoped access, coordinated reads and app-owned copies.
- Redesigned project cards, thumbnails, responsive project grid and Patch Notes release cards.
- Performance telemetry that distinguishes OS-reported process headroom from tracked engine cache usage.
- Bounded CPU, Metal GPU and memory-pressure diagnostics.
- Removal of outbound repository links and source-repository UI references while retaining internal project persistence.
- Responsive landscape layouts for iPhone and iPad.
- Native Swift/SwiftUI implementation with an iOS/iPadOS 16.0 deployment target.

## Project-format policy

- Astra project packages use the `ASTRAPJF` signature and version 1.
- The unshipped Aether `.aetherpjf` compatibility path and legacy AES-GCM/PBKDF2 password-import UI were intentionally removed. Do not reintroduce them without an explicit compatibility requirement and migration plan.
- Unsupported or unwrapped manifests are quarantined rather than silently migrated.
- Retain only compatibility adapters required by the active preview, rendering, effects, timeline evaluation and export pipelines, plus the explicitly retained preview-preference migration.
- The After Effects `.aep` picker is wired, but conversion is not implemented. The UI must report this limitation clearly until a validated RIFX parser and tested mapping into Astra compositions, layers, keyframes, effects and footage are complete.

## Compatibility and safety

- Do not add or replace the app icon unless explicitly requested; the existing AppIcon asset catalog remains unchanged.
- Keep memory stress tests bounded, cancellable where practical and opt-in. Never allocate until the operating system terminates the app.
- Do not claim physical-device performance, full `.aep` conversion or TestFlight readiness without the corresponding implementation and verification.
