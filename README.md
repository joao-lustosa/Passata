# Passata

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![CI](https://github.com/joao-lustosa/Passata/actions/workflows/ci.yml/badge.svg)](https://github.com/joao-lustosa/Passata/actions/workflows/ci.yml)
![Swift 6.0](https://img.shields.io/badge/swift-6.0-F05138.svg)
![Platforms](https://img.shields.io/badge/platform-iOS%20%7C%20macOS-lightgrey.svg)
[![Sponsor](https://img.shields.io/badge/sponsor-%E2%9D%A4-ea4aaa.svg)](https://github.com/sponsors/joao-lustosa)

A native Pomodoro timer for iOS and macOS, built entirely with SwiftUI — no external dependencies.

## Status

Actively developed. The core timer, settings, and completion feedback are implemented and tested on both platforms, along with:

- iOS Live Activities for the Lock Screen and Dynamic Island (compact and expanded), with Pause or Resume and Skip controls on the Lock Screen and expanded Island
- Localized in English, Brazilian Portuguese, Spanish, French, German, Italian, Japanese and Simplified Chinese
- An adaptive app icon
- Native macOS support, including background operation through a menu bar item so the timer keeps running after the main window is closed
- Editable focus and break durations and sessions per cycle, with direct entry and a reset to defaults
- Per-phase completion notification choices for focus, breaks and cycle completion, all on by default
- A completion chime that respects iPhone Silent Mode; notification sounds always follow the system setting
- Restart Cycle from the Reset control
- Catch-up for phases missed while the app is backgrounded, with chained completion notifications and best-effort background refresh

## Live Activity synchronization

The visible Live Activity card shows the current phase. Passata also books a card for each upcoming phase, including the first break. When the next phase has its own card, the current card changes to its completed appearance instead of showing that phase twice. A scheduled card starts at its phase boundary, so short transitions do not depend on the app sending a push update.

When the app is active, Passata reconciles the timer with existing cards and can book up to seven future cards. If iOS refuses bookings because of its card limit, Passata combines the farther phases into two-phase cards, keeping nearer changes on separate scheduled cards. Other booking refusals leave existing cards in place and let the preceding card carry the next phase. Existing bookings with valid phase times are kept and updated in place when their follow-up changes. Starting, resuming, skipping or changing a running timer updates that plan; pausing cancels booked cards. On launch and background refresh, Passata corrects or closes existing cards but does not add new bookings. Booked cards use a bundled silent alert, while completion notifications remain the only sound.

iOS controls when a scheduled card starts and when a stale card redraws. It may refuse bookings, and scheduled cards may not survive a device restart or force quit. Passata therefore cannot guarantee exact display timing or phases beyond the cards iOS accepts; opening the app catches the timer and cards up to their end-date schedule.

On macOS, Passata requests notification permission when it first schedules a completion notification. macOS completion notifications are silent.

## Requirements

- Xcode 27
- Swift 6.0 (Swift 6 language mode)
- iOS 26.5+ / macOS 26.5+

## Continuous Integration

Pushes to `develop` and `main`, and pull requests targeting either branch, run the unit test suite on macOS and iOS via GitHub Actions — see [`.github/workflows/ci.yml`](.github/workflows/ci.yml).

## TestFlight builds

From a non-interactive shell, source the local App Store Connect environment file and run the dry run first:

```sh
source ~/.appstoreconnect/passata.env
Scripts/upload-testflight.sh --dry-run
```

The dry run archives and exports locally, validates the app's export-compliance key and the embedded widget display name, and never uploads. The build number defaults to the next value after the project's `CURRENT_PROJECT_VERSION`; pass `--build-number N` to choose one explicitly. `--marketing-version VERSION` overrides the project marketing version for that build only.

Only after explicit user approval, run `Scripts/upload-testflight.sh --upload` to send the exported archive to App Store Connect. The script reads the API key from `~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8`; it does not display or store credentials. If non-interactive signing cannot access the Apple Distribution identity, unlock/authorize that identity once in Keychain Access for command-line use, then rerun the dry run. Do not change keychain access settings automatically.

## Support

Passata is free and will stay free. If you'd like to support development, you can sponsor it on [GitHub Sponsors](https://github.com/sponsors/joao-lustosa).

## License

MIT — see [LICENSE](LICENSE).
