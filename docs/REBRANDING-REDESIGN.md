# Astra rebranding and interface redesign

This branch is the long-lived development line for the Astra product redesign. Keep all follow-up work on `rebranding` until the maintainer explicitly requests a branch change.

## Current scope

- Projects import menu for Astra `.astrapjf` packages and After Effects `.aep` files.
- Repair Files app document importing with coordinated security-scoped reads and app-owned copies.
- Redesign project cards and thumbnail presentation.
- Audit performance telemetry against live engine APIs and distinguish tracked cache usage from total process memory.
- Expand device diagnostics with bounded CPU, Metal GPU, and memory-pressure workloads.
- Redesign patch notes.
- Remove outbound links and UI references to the source repository while preserving the internal project-storage service.
- Improve responsive landscape layouts for iPhone and iPad.

## Compatibility and safety

- Preserve legacy `.aetherpjf` import compatibility.
- Do not add or replace the app icon until explicitly requested.
- Keep memory stress tests bounded, cancellable where practical, and opt-in. Never allocate until the operating system terminates the app.
- Do not claim `.aep` conversion is supported until a tested parser and project-model mapping are implemented.
