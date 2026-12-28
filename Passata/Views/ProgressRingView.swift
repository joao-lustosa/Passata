import SwiftUI

struct ProgressRingView: View {
    let engine: TimerEngine
    let showsHintInsideRing: Bool
    var sessionCaption: String? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    private var colours: PhaseColours {
        PassataPalette.colours(for: engine.phase)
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
                    if let hint = TimerHintCopy.text(phase: engine.phase, status: engine.status) {
                        Text(hint)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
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

enum TimerHintCopy {
    static func text(phase: Phase, status: RunStatus) -> String? {
        switch status {
        case .idle:
            String(localized: "Ready when you are")
        case .running where phase == .focus:
            String(localized: "Stay with it")
        case .running:
            String(localized: "Breathe")
        case .paused:
            String(localized: "Paused")
        case .complete:
            nil
        }
    }
}

#Preview("Paused focus ring") {
    let previewDefaults = UserDefaults(suiteName: "Passata.Previews")!
    let engine = TimerEngine(
        durationProvider: PreviewDurationProvider(),
        persister: UserDefaultsJSONStore<TimerSnapshot>(defaults: previewDefaults, key: "timer-state")
    )
    engine.start()
    engine.pause()

    return ProgressRingView(engine: engine, showsHintInsideRing: true)
        .padding(28)
        .background(PassataPalette.colours(for: .focus).background)
}

private struct PreviewDurationProvider: DurationProviding {
    func duration(for phase: Phase) -> Int {
        PhaseDurations.classic.seconds(for: phase)
    }
}
