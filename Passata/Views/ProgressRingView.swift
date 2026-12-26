import SwiftUI

struct ProgressRingView: View {
    let engine: TimerEngine
    let theme: ColourTheme
    let showsHintInsideRing: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                .strokeBorder(.white.opacity(0.22), lineWidth: 12)
            Circle()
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
                if showsHintInsideRing {
                    TimerHintView(phase: engine.phase, status: engine.status)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.8))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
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

    var body: some View {
        VStack(spacing: 4) {
            phaseTitle
                .font(.title2.weight(.bold))
                .foregroundStyle(.white)
            Text("Session \(sessionIndex) of \(Phase.displayedSessionCount(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle))")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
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
