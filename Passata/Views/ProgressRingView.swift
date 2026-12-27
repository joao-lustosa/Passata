import SwiftUI

struct ProgressRingView: View {
    let engine: TimerEngine
    let theme: ColourTheme
    let showsHintInsideRing: Bool
    var sessionCaption: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    private var colours: PhaseColours {
        PassataPalette.colours(for: engine.phase, theme: theme)
    }

    private var remainingFraction: Double {
        RemainingRingProgress.fraction(
            remainingSeconds: engine.remainingSeconds,
            phaseDurationSeconds: engine.currentPhaseDuration
        )
    }

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(
                    RingTrackColor.resolve(background: colours.background, scheme: colorScheme, reduceTransparency: reduceTransparency),
                    lineWidth: 12
                )
            Circle()
                .inset(by: 6)
                .trim(from: 0, to: remainingFraction)
                .stroke(.white, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(
                    engine.status == .idle
                        ? PassataMotion.ringReset(reduceMotion: reduceMotion)
                        : PassataMotion.ringProgress(reduceMotion: reduceMotion),
                    value: remainingFraction
                )
                .animation(PassataMotion.phaseChange(reduceMotion: reduceMotion), value: engine.phase)

            VStack(spacing: 8) {
                Text(engine.remainingSeconds.asClockString)
                    .font(.system(size: 82, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .tracking(-2)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.2)
                    .contentTransition(reduceMotion ? .identity : .numericText(countsDown: true))
                    .animation(
                        reduceMotion ? nil : .linear(duration: 0.45),
                        value: engine.remainingSeconds
                    )
                if showsHintInsideRing {
                    TimerHintView(phase: engine.phase, status: engine.status)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                if let sessionCaption {
                    Text(sessionCaption)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .combine)
    }
}

struct TimerHintView: View {
    let phase: Phase
    let status: RunStatus

    @ViewBuilder
    var body: some View {
        switch status {
        case .idle:
            Text("Ready when you are")
        case .running where phase == .focus:
            Text("Stay with it")
        case .running:
            Text("Breathe")
        case .paused:
            Text("Paused")
        case .complete:
            EmptyView()
        }
    }
}

struct TimerPhaseHeaderView: View {
    let phase: Phase
    let sessionIndex: Int
    let sessionsPerCycle: Int
    var theme: ColourTheme = .tomato

    var body: some View {
        VStack(spacing: 4) {
            phaseTitle
                .font(.title2.weight(.bold))
                .foregroundStyle(PassataPalette.accent(for: phase, theme: theme))
                .accessibilityAddTraits(.isHeader)
            Text("Session \(sessionIndex) of \(Phase.displayedSessionCount(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle))")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
        }
        .multilineTextAlignment(.center)
    }

    @ViewBuilder
    private var phaseTitle: some View {
        switch phase {
        case .focus: Text("Focus")
        case .shortBreak: Text("Short break")
        case .longBreak: Text("Long break")
        }
    }
}

#Preview("Paused focus ring") {
    let engine = TimerEngine(durationProvider: PreviewDurationProvider(), persister: NoOpTimerStateStore())
    engine.start()
    engine.pause()

    return ProgressRingView(engine: engine, theme: .tomato, showsHintInsideRing: true)
        .padding(28)
        .background(PassataPalette.colours(for: .focus, theme: .tomato).background)
}

private struct PreviewDurationProvider: DurationProviding {
    func duration(for phase: Phase) -> Int {
        PhaseDurations.classic.seconds(for: phase)
    }
}
