# AGENTS.md

Repository instructions for AI coding agents working in `Steady`.

## Repository Conventions

- **Project Source of Truth:** `project.yml` is the source of truth for targets, bundle IDs (`com.bigdaddycool74.Steady`, `com.bigdaddycool74.Steady.widgets`), deployment target (`iOS 17.0`), entitlements, and version defaults. Do not hand-edit generated `.xcodeproj` files.
- **Regenerating the Xcode Project:** Run `xcodegen generate` after any structural change (adding, moving, or removing source files, assets, targets, or `project.yml` settings).
- **Shared Code:** Anything in `Steady/Shared/` is compiled into both `Steady` and `SteadyWidgets`. Keep files in `Steady/Shared/` free of HealthKit or app-only dependencies.
- **Graceful Degradation:** Maintain read-only HealthKit guards and multi-layer widget snapshot sync (`SharedSnapshotStore`: App Group container/defaults, Keychain fallback, `UserDefaults` fallback) so sideloaded builds continue to function.
- **No Automatic Git Pushes or Releases:**
  - Do **not** run `git push` automatically—pushes to `main` trigger the GitHub Actions iOS IPA build and FlareStore deploy workflow (`.github/workflows/build-ipa.yml`).
  - Do **not** manually bump `MARKETING_VERSION` or `CURRENT_PROJECT_VERSION` unless explicitly requested (CI auto-increments them from `github.run_number`).
  - Do **not** modify `.github/workflows/build-ipa.yml` or trigger release workflows unless explicitly requested.

## Feature Tracking & Handoff Rules

- Before implementing a new feature, check `BLUEPRINT.md` and the codebase to avoid duplicates.
- At the end of any task that adds or modifies features/behavior, append a concise entry to `## Feature & Change Log` in `BLUEPRINT.md` (date, AG1/AG2 or user, summary, files touched).
- If you edited code without updating `BLUEPRINT.md`, explicitly flag that in your final response.
