# Steady

Steady is a native iOS daily wellness and pacing app that reads Apple Health data on-device to calculate a daily **Body Battery** score, **Sleep**, **Balance** (HRV / resting heart rate), and **Activity** comfort pace—along with trends and Home Screen widgets.

## Tech Stack

- **Language & UI:** Swift 5.9, SwiftUI
- **Target Platform:** iOS 17.0+ (iPhone only, portrait)
- **Frameworks:** HealthKit, WidgetKit, Security (Keychain fallback)
- **Project Generation:** [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`project.yml`)
- **CI / Distribution:** GitHub Actions (`macos-latest`) building an unsigned `.ipa` and deploying to FlareStore over SSH

## Folder Layout

```text
Steady/
├── .github/workflows/
│   └── build-ipa.yml              # Build, IPA packaging, FlareStore repo.json, SSH deploy
├── Steady/                        # Main iOS application target
│   ├── Assets.xcassets/           # AppIcon, AccentColor, LaunchBackground
│   ├── Services/
│   │   ├── HealthKitManager.swift # Read-only Apple Health queries & sample data generator
│   │   ├── SteadyEngine.swift     # Deterministic scoring, insights, and CSV export
│   │   └── SteadyStore.swift      # ObservableObject state, persistence, and widget sync
│   ├── Shared/                    # Code shared with SteadyWidgets
│   │   ├── SegmentedRingView.swift
│   │   ├── SteadyModels.swift     # Core enums, snapshots, and SharedSnapshotStore
│   │   └── SteadyTheme.swift      # Light/Dark palettes and accent themes
│   ├── Views/
│   │   ├── MainTabView.swift      # Tab bar (Today, Trends, Settings) & shared card styles
│   │   ├── TodayView.swift
│   │   ├── TrendsView.swift
│   │   └── SettingsView.swift
│   ├── Info.plist
│   ├── Steady.entitlements
│   └── SteadyApp.swift            # App entry point and scenePhase sync
├── SteadyWidgets/                 # WidgetKit extension target (small & medium)
│   ├── Info.plist
│   ├── SteadyWidgets.entitlements
│   └── SteadyWidgets.swift
├── previews/
│   └── steady_simulator.html      # Interactive HTML prototype
├── AppIcon v1.jpeg                # Source artwork
└── project.yml                    # XcodeGen source of truth
```

## Setup, Build & Run

Requires macOS with Xcode 15+ and XcodeGen (`brew install xcodegen`).

```bash
# 1. Generate Steady.xcodeproj from project.yml
xcodegen generate

# 2. Open in Xcode and run on an iOS 17+ simulator or device
open Steady.xcodeproj
```

For an unsigned command-line Release build matching CI:

```bash
xcodebuild \
  -project Steady.xcodeproj \
  -scheme Steady \
  -configuration Release \
  -sdk iphoneos \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build
```

> **Note:** Sideloaded unsigned builds may not carry HealthKit or App Group entitlements. `HealthKitManager` handles missing entitlements gracefully, and `SharedSnapshotStore` includes Keychain and `UserDefaults` fallbacks plus a built-in **Sample Mode** in Settings.

## Testing

No dedicated unit or UI test target is currently configured in `project.yml`. Verify changes by building both `Steady` and `SteadyWidgets` in Xcode (or via `xcodebuild`) and checking the Today, Trends, Settings, and Widget views.

For architecture details, targets, CI/FlareStore deployment, and the change log, see [BLUEPRINT.md](BLUEPRINT.md).
