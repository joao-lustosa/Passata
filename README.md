<p align="center">
  <img src="docs/passata-icon.png" alt="Passata app icon" width="112">
</p>

<h1 align="center">Passata</h1>

<p align="center">A calm Pomodoro timer for iPhone and Mac, with a live view of every session.</p>

<p align="center">
  <a href="https://github.com/joao-lustosa/Passata/actions/workflows/ci.yml"><img src="https://github.com/joao-lustosa/Passata/actions/workflows/ci.yml/badge.svg" alt="CI status"></a>
  <img src="https://img.shields.io/badge/Swift-6.0-F05138.svg" alt="Swift 6.0">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue.svg" alt="MIT License"></a>
</p>

Passata pairs a clear timer with a phase-coloured progress ring. Set the length of your focus and break sessions, follow the cycle from the Lock Screen or Dynamic Island, and keep timing on Mac from the menu bar.

## Screenshots

Captured from Passata running on the iPhone Simulator.

| Running focus | Running short break |
| --- | --- |
| <img src="docs/screenshots/timer-iphone.png" alt="Running Focus session with the tomato-red progress ring" width="260"> | <img src="docs/screenshots/short-break-iphone.png" alt="Running Short Break session with the green progress ring" width="260"> |
| Session settings | Settings overview |
| <img src="docs/screenshots/session-settings-iphone.png" alt="Default session settings: 25-minute focus, 5-minute short break, four sessions and 15-minute long break" width="260"> | <img src="docs/screenshots/settings-iphone.png" alt="Passata settings overview showing a four-session cycle" width="260"> |

## Features

- **Flexible Pomodoro cycles:** edit focus, short-break and long-break lengths, and choose how many focus sessions make a cycle.
- **Useful controls:** start, pause, resume, skip, reset the current phase or restart the cycle.
- **Live Activities:** see the current phase and countdown on the Lock Screen and Dynamic Island. Pause or Resume and Skip controls appear on the Lock Screen and in the expanded Dynamic Island.
- **Catch-up after time away:** the timer stays anchored to real dates and reconciles missed phase boundaries when Passata returns.
- **Completion choices:** choose notifications for focus endings, break endings and cycle completion. The completion chime respects Silent Mode by default; this behavior is configurable in Settings.
- **A quiet Mac companion:** keep the timer available from the menu bar after closing the main window; Mac completion notifications are silent.
- **Eight languages:** English, Brazilian Portuguese, Spanish, French, German, Italian, Japanese and Simplified Chinese.
- **Adaptive presentation:** phase colours, motion settings, Dynamic Type and accessibility support across iPhone and Mac.

## Requirements

- Xcode 27 or newer for the iPhone app; the Mac app also builds with Xcode 26.6
- Swift 6 language mode
- iOS 26.5 or newer for iPhone
- macOS 26.5 or newer for Mac

Passata has no external package dependencies. Its WidgetKit extension is included in the `Passata` Xcode scheme.

GitHub Actions runs `PassataTests` on macOS and iOS for pushes to `develop` and `main`, and for pull requests targeting either branch.

## Live Activity limits

Passata books upcoming phase cards when iOS accepts them. iOS can refuse or delay a booking, controls when scheduled cards appear, and may not keep them through a device restart or force quit. Opening Passata reconciles the timer and cards with the saved end-date schedule.

## Build and test

Open `Passata.xcodeproj` in Xcode and select the `Passata` scheme. To build for Mac and run the unit tests:

```sh
xcodebuild -scheme Passata \
  -destination 'platform=macOS' \
  -only-testing:PassataTests build test
```

To build and run the unit tests on an iPhone Simulator, first choose an available device:

```sh
xcrun simctl list devices available
xcodebuild -scheme Passata \
  -destination 'platform=iOS Simulator,name=<available iPhone>' \
  -only-testing:PassataTests build test
```

## TestFlight releases

Set up the local App Store Connect environment and API key, then run a dry run to archive and export locally without uploading. iOS is the default platform; pass `--platform macos` for the Mac app:

```sh
Scripts/upload-testflight.sh --dry-run
Scripts/upload-testflight.sh --dry-run --platform macos
```

After explicit approval to release, upload the selected platform with:

```sh
Scripts/upload-testflight.sh --upload
Scripts/upload-testflight.sh --upload --platform macos
```

The upload uses the next project build number by default; the script also accepts `--build-number` and `--marketing-version` overrides.

## Support

Passata is free and will stay free. If you would like to support development, you can [sponsor Passata on GitHub](https://github.com/sponsors/joao-lustosa).

## Project layout

| Path | Contents |
| --- | --- |
| `Passata/Timer/` | Timer state machine, cycle rules, scheduling and domain helpers |
| `Passata/Settings/` | Settings model, persistence and settings screens |
| `Passata/Views/` and `Passata/Theme/` | Timer UI, shared palette and motion rules |
| `Passata/LiveActivity/` | Live Activity state, planning and publishing |
| `PassataWidgetExtension/` | Lock Screen and Dynamic Island presentations and controls |
| `PassataTests/` | Unit tests for timer, settings, rendering and activity rules |
| `PassataUITests/` | UI and localization checks |
| `Scripts/` | Release and localization helper scripts |
| `.github/workflows/` | macOS and iOS unit-test CI |

## Licence

Passata is available under the MIT License. See [LICENSE](LICENSE).
