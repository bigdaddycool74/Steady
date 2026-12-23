# Steady — Architecture Blueprint

## Overview

Steady is an on-device iOS wellness tracker that turns Apple Health metrics (Sleep, Resting Heart Rate, HRV SDNN, Steps, and Active Energy) into a calm daily **Body Battery** baseline, three supporting ring scores (**Sleep**, **Balance**, **Activity**), plain-English insights, trend charts, CSV exports, and Home Screen widgets.

## Project Configuration & Targets (`project.yml`)

`project.yml` is the source of truth for generating `Steady.xcodeproj` via `xcodegen generate`.

- **Base Settings:** Swift `5.9`, iOS `17.0` deployment target, Xcode `15.0`, `TARGETED_DEVICE_FAMILY: "1"` (iPhone only), `SUPPORTS_MACCATALYST: "NO"`, `ENABLE_USER_SCRIPT_SANDBOXING: "YES"`.
- **Current Baseline Version (in repo):** `MARKETING_VERSION: "0.0.2"`, `CURRENT_PROJECT_VERSION: "1"` (overridden dynamically in CI by `github.run_number`).

| Target | Type | Bundle ID | Sources | Entitlements & Frameworks |
| --- | --- | --- | --- | --- |
| `Steady` | `application` | `com.bigdaddycool74.Steady` | `Steady/` (excluding `*.entitlements`, `Info.plist`, `.git`, `.github`, `previews`) | HealthKit, App Group (`group.com.bigdaddycool74.Steady`), Keychain Access Group (`$(AppIdentifierPrefix)com.bigdaddycool74.Steady`); embeds `SteadyWidgets` |
| `SteadyWidgets` | `app-extension` (WidgetKit) | `com.bigdaddycool74.Steady.widgets` | `SteadyWidgets/` + `Steady/Shared/` | App Group (`group.com.bigdaddycool74.Steady`), Keychain Access Group (`$(AppIdentifierPrefix)com.bigdaddycool74.Steady`); `WidgetKit`, `SwiftUI`, `Security` |

- **Scheme:** `Steady` builds both `Steady` and `SteadyWidgets` (`Debug` for run, `Release` for archive).
- **Test Targets:** None configured yet.

## Architecture & Core Modules

```text
HealthKitManager (read-only Apple Health / sample data)
        │
        ▼
  SteadyStore (@MainActor ObservableObject)
   ├── persists prefs & daily check-ins (UserDefaults)
   ├── delegates scoring to SteadyEngine (pure enum)
   ├── publishes todaySnapshot & trendSummary to SwiftUI views
   └── writes WidgetSnapshot via SharedSnapshotStore ──► WidgetCenter.reloadAllTimelines()
                                                               │
                                                               ▼
                                                   SteadyWidgets Extension
                                                 (.systemSmall & .systemMedium)
```

### App Entry & Navigation

- **`Steady/SteadyApp.swift`:** `@main` entry point instantiating `SteadyStore`, applying appearance mode and accent tint, running `initialLoad()`, and syncing widget snapshots / refreshing health data on `scenePhase` transitions.
- **`Steady/Views/MainTabView.swift`:** Root 3-tab interface (`Today`, `Trends`, `Settings`) plus shared `SteadyCard` and `SteadyCardHeader` styling helpers.
- **`Steady/Views/TodayView.swift`:** Daily Body Battery summary, supporting rings, 1-tap feeling check-in, and breakdowns.
- **`Steady/Views/TrendsView.swift`:** Multi-range trend charts and activity zone breakdowns.
- **`Steady/Views/SettingsView.swift`:** Appearance mode, accent theme, sleep target, activity style, Sample Mode toggle, Health status, and CSV export.

### Services (`Steady/Services/`)

- **`HealthKitManager.swift`:** Read-only `HKHealthStore` reader for `.sleepAnalysis`, `.restingHeartRate`, `.heartRateVariabilitySDNN`, `.stepCount`, and `.activeEnergyBurned`. Guards against unavailable HealthKit or missing entitlements (common in sideloaded builds) and provides `makeSampleData()` for Sample Mode.
- **`SteadyEngine.swift`:** Pure, deterministic scoring engine computing Sleep score, Balance score (HRV + RHR vs. baseline), Pace Index & zone (`resting`, `sweetSpot`, `overdoing`), Activity ring score, Body Battery with feeling check-in nudges (`Rested +4%`, `Steady 0%`, `Tired -6%`), plain-English copy, trend summaries, and CSV exports.
- **`SteadyStore.swift`:** Central `@MainActor` `ObservableObject` managing persisted preferences (`appearanceMode`, `accentTheme`, `sleepTargetMinutes` clamped to 390–570, `activityStyle`, `useSampleMode`), daily `FeelingCheckin` entries, computed snapshots, and widget timeline reloads.

### Shared Layer (`Steady/Shared/` — compiled into both targets)

- **`SteadyModels.swift`:** Core enums (`FeelingCheckin`, `ActivityStyle`, `HealthConnectionState`, etc.), snapshot models, `WidgetSnapshot`, and `SharedSnapshotStore`.
  - **Multi-layer Widget Sync:** `SharedSnapshotStore` saves/loads JSON snapshots across (1) App Group container file + App Group `UserDefaults`, (2) shared Keychain generic password (`kSecAttrAccessibleAfterFirstUnlock`) to survive stripped/re-signed App Groups, and (3) standard `UserDefaults` fallback. Picks the newest valid snapshot by `updatedAt` and falls back to `.awaitingSync` rather than fake numbers.
- **`SegmentedRingView.swift`:** Reusable segmented circular progress ring and bolt icon component.
- **`SteadyTheme.swift`:** Light/dark `SteadyPalette` and selectable accent themes.

### Widget Extension (`SteadyWidgets/`)

- **`SteadyWidgets.swift`:** `TimelineProvider` refreshing every 30 minutes (plus explicit reloads from `SteadyStore`). Supports `.systemSmall` (hero Body Battery segmented ring, date, status) and `.systemMedium`. Respects the app's appearance mode and accent theme from `WidgetSnapshot`.

### Prototypes & Assets

- **`previews/steady_simulator.html`:** Standalone interactive HTML simulator/prototype for design reference.
- **`AppIcon v1.jpeg`:** Source icon artwork (packaged asset lives at `Steady/Assets.xcassets/AppIcon.appiconset/AppIcon.png`).

## CI / FlareStore Deploy Setup (`.github/workflows/build-ipa.yml`)

- **Triggers:** `push` to `main`, or manual `workflow_dispatch`.
- **Runner:** `macos-latest`.
- **Pipeline Steps:**
  1. Checks out repository and installs `xcodegen` via Homebrew if missing.
  2. Updates `MARKETING_VERSION` to `0.0.${{ github.run_number }}` and `CURRENT_PROJECT_VERSION` to `${{ github.run_number }}` in `project.yml`.
  3. Runs `xcodegen generate` to create `Steady.xcodeproj`.
  4. Runs `xcodebuild` for `Steady` scheme (`Release`, `iphoneos`, unsigned).
  5. Verifies `Steady.app` and embedded `PlugIns/SteadyWidgets.appex`, then packages `Steady-b<run_number>.ipa`.
  6. Uploads the `.ipa` as a GitHub Actions artifact.
  7. Generates FlareStore `repo.json` (identifier `com.bigdaddycool74.steady.repo`) with `version`, `versionDate`, `buildVersion`, `size`, `downloadURL`, and `iconURL`.
  8. If VPS secrets (`VPS_HOST`, `VPS_USER`, `VPS_SSH_KEY`, `REPO_SECRET_PATH`, optional `VPS_SSH_PASSPHRASE`) are configured, uploads the IPA (`ipas/Steady-b<run_number>.ipa`), `icon.png`, and `repo.json` over SSH/SCP.

> **Important:** Pushing to `main` automatically triggers an iOS IPA build on GitHub Actions. Do not push automatically.

## Feature & Change Log

| Date | Actor | Summary | Files Touched |
| --- | --- | --- | --- |
| 2026-12-14 | bigdaddycool74 | Initial native Steady iOS app, widgets, HTML simulator preview, and CI workflow | `.github/workflows/build-ipa.yml`, `AppIcon v1.jpeg`, `project.yml`, `Steady/*`, `SteadyWidgets/*`, `previews/steady_simulator.html` |
| 2026-12-14 | bigdaddycool74 | Match `steady/ipas/` VPS repo layout in CI deploy workflow | `.github/workflows/build-ipa.yml` |
| 2026-12-14 | bigdaddycool74 | Fix widget sync, UI layout polish, and bump version to 0.0.2 | `.github/workflows/build-ipa.yml`, `project.yml`, `Steady/SteadyApp.swift`, `Steady/Services/SteadyStore.swift`, `Steady/Shared/SteadyModels.swift`, `Steady/Views/SettingsView.swift`, `Steady/Views/TodayView.swift`, `Steady/Views/TrendsView.swift`, `SteadyWidgets/SteadyWidgets.swift` |
| 2026-12-15 | bigdaddycool74 | Update Steady widgets (Keychain fallback entitlements), copy logic, and UI polish | `project.yml`, `Steady/Steady.entitlements`, `Steady/SteadyApp.swift`, `Steady/Services/SteadyEngine.swift`, `Steady/Services/SteadyStore.swift`, `Steady/Shared/SteadyModels.swift`, `Steady/Views/TodayView.swift`, `SteadyWidgets/SteadyWidgets.entitlements` |
| 2026-12-15 | bigdaddycool74 | Auto-increment marketing version and add `versionDate` for FlareStore `repo.json` | `.github/workflows/build-ipa.yml` |
| 2026-12-16 | bigdaddycool74 | Fix Overdoing breakdown copy and Trends chart day label alignment | `Steady/Services/SteadyEngine.swift`, `Steady/Views/TrendsView.swift` |
| 2026-12-16 | bigdaddycool74 | Ensure dynamic coverage for all activity states and chart days | `Steady/Services/SteadyEngine.swift`, `Steady/Views/TrendsView.swift` |
| 2026-12-23 | AI | Fix stale widget percentage: add `fetchedAt`, `isStale`, and `source` (`live`/`appGroup`/`local-cache/stale`) metadata to `WidgetSnapshot`, App Group-first loading with stale/empty overwrite guards, adaptive 15m/30m widget retry cadence, day-change observer, and freshness diagnostics in `SettingsView` | `Steady/Shared/SteadyModels.swift`, `Steady/Services/SteadyStore.swift`, `Steady/SteadyApp.swift`, `Steady/Views/SettingsView.swift`, `SteadyWidgets/SteadyWidgets.swift`, `BLUEPRINT.md` |
