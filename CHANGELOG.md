# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Layered light, dark and tinted kitchen timer app icons for iOS and macOS.
- Editable focus and break durations, sessions per cycle, and reset-to-default settings.
- A completion chime with a setting to respect iPhone Silent Mode.
- Restart Cycle from the Reset control, catch-up for phases missed while backgrounded, and chained completion notifications.
- Localized the app, notifications and Live Activity in English, Brazilian Portuguese, Spanish, French, German, Italian, Japanese and Simplified Chinese.
- Added completion notification choices for focus, breaks and cycle completion; all are on by default. macOS asks for notification permission and delivers these notifications silently.
- Added Pause or Resume and Skip controls to the Lock Screen and expanded Dynamic Island Live Activity.
- Book upcoming phase cards in Live Activities so scheduled transitions can appear without an app update at each boundary.
- Adaptive layouts for accessibility text sizes and compact Live Activity presentations.
- A living phase-colour background, a redesigned completion screen, timer-control haptics, and a refreshed Mac menu bar panel.

### Changed

- Refresh timer, completion, settings, menu bar and Live Activity presentation with adaptive layouts and reduced-motion transitions.
- Preserve saved settings when newer settings fields are absent, and keep the timer ring and countdown aligned when durations change.
### Fixed

- Keep the duration settings readable at large text sizes and show an explicit Cancel action in duration prompts.
- Keep Live Activity countdowns bounded in narrow presentations and render the minimal presentation as a ring only.
