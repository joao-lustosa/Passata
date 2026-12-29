# Project guidance

## Project

Passata is a native SwiftUI Pomodoro timer for iOS and macOS. It uses Swift 6 language mode and has no external package dependencies. The app targets iOS and macOS 26.5; the Live Activity widget extension is iOS-only.

## Build and test

Build and run the unit test target on macOS:

```sh
xcodebuild -scheme Passata -destination 'platform=macOS' -only-testing:PassataTests build test
```

Build and run the same tests on an available iOS Simulator:

```sh
xcodebuild -scheme Passata -destination 'platform=iOS Simulator,name=<available iPhone>' -only-testing:PassataTests build test
```

The only shared scheme is `Passata`; it builds the app and embedded widget extension. `PassataTests` is the unit-test target, not a framework-free target: some tests import SwiftUI or ActivityKit, while `TimerEngine` itself has no UI framework dependency. The reliable CI signal is `PassataTests` on both platforms. The headless macOS job runs on Xcode 26.6; the iOS job uses Xcode 27. `PassataUITests` may not bootstrap in headless environments, so do not treat a UI-test host failure as a unit-test failure.

Use a task-owned `-derivedDataPath` for isolated verification and remove it after the run. Check the simulator list before selecting a destination. Prefer restarting a single simulator over the whole CoreSimulatorService.

## Architecture

**Composition root and application lifecycle.** `Passata/App/PassataApp.swift` creates `TimerRuntime` and the screen-awake controller. `TimerRuntime` creates the settings store, timer engine and controllers. `Passata/App/AppDelegate.swift` keeps the macOS app alive after its window closes. A one-second main-actor task in the app root keeps timer completion and observable state current when the macOS window and menu popover are closed. On macOS, keep the primary scene as a single `Window`, not a `WindowGroup`; `openWindow(id:)` should refocus the existing window. `MenuBarExtra` and the app delegate's keep-running behavior let the timer continue after that window closes.

**Timer domain.** `Passata/Timer/TimerEngine.swift` is the observable timer state machine. It has no SwiftUI or platform UI dependency; time, durations, persistence and auto-advance delay are injected through small protocols. Running phases are anchored to an end date, so remaining time is recomputed after sleep or backgrounding. `TimerRunState` makes legal run states explicit.

`CycleRules` and `PhaseSchedule` provide the cycle and boundary rules used by the engine, notifications and Live Activity planning. Keep one source of truth for phase order and cycle boundaries.

`RenderState` is the shared `Codable` and `Hashable` rendering value for the app and Live Activity: `running(phaseStart:phaseEnd:)`, `idle`, `paused` and `complete`. Running state carries its dates for system-updating countdown and progress views; the other states use static progress.

**Settings.** Settings models, persistence and SwiftUI pages live in `Passata/Settings/`. Keep tolerant decoding for saved settings so older installs retain values when a new setting is absent. Route mutations through named store setters; in SwiftUI bindings, use closures such as `set: { store.setValue($0) }` rather than passing a method reference directly.

**Notifications and Live Activities.** App notification scheduling and its system adapter live in `Passata/Notifications/`. ActivityKit code lives in `Passata/LiveActivity/` and the separate `PassataWidgetExtension/` target. Preserve the platform guards and Xcode project source exclusions required for ActivityKit files on macOS. Keep the app's notification settings separate from the Live Activity's phase updates.

**Shared widget types and resources.** The widget extension is a separate target in the same Xcode project. Shared rendering and activity types are included in each required target; this is target membership, not a framework boundary. App sound files live under `Passata/Resources/`. User-facing strings are maintained in the app and widget String Catalogs.

**Theme and UI.** `Passata/Theme/PassataPalette.swift` is the phase-to-colour mapping. Reuse the shared palette for app and widget rendering. Settings views are grouped in `Passata/Settings/`; general timer views remain in `Passata/Views/`.

**App icon.** `Passata/AppIcon.icon` is the layered Icon Composer app icon configured by the project. Validate icon work by inspecting compiled `Assets.car` output for the target, not only by checking that a build succeeds.

## Repository workflow

Keep changes focused and behavior-preserving unless the task explicitly approves a behavior change. Add or update behavior-level tests for changed behavior. Use a task branch based on the current `develop`, Conventional Commits with a descriptive body and the requested issue reference, and the repository's GitHub Actions checks. Do not commit local workspace files, derived data, generated logs, credentials or unrelated design files.

## Task tracker

Tasks are tracked as GitHub Issues in this repository and in the GitHub Project **Passata** (project number 3). Use one issue per task and a `risk:low`, `risk:medium`, `risk:high` or `risk:critical` label. The project Status field values are Backlog, Ready, Designing, Implementing, Testing, Reviewing, Blocked and Done. Agents post implementation and review results as issue comments. Maestro owns Status and labels and closes an issue when it is Done. Do not use Maestri notes as a second task board.
