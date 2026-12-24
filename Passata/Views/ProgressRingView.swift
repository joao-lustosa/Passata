import SwiftUI

struct ProgressRingView: View {
    let engine: TimerEngine

    let showsCaption: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var accent: Color { PassataPalette.accent(for: engine.phase) }

    private var progress: Double {
        let duration = engine.currentPhaseDuration
        guard duration > 0 else { return 0 }
        return min(1, max(0, 1 - Double(engine.remainingSeconds) / Double(duration)))
    }

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(PassataPalette.track, lineWidth: 10)
            ZStack {
                Circle()
                    .inset(by: 5)
                    .trim(from: 0, to: progress)
                    .stroke(accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(
                        engine.status == .idle
                            ? PassataMotion.ringReset(reduceMotion: reduceMotion)
                            : PassataMotion.ringProgress(reduceMotion: reduceMotion),
                        value: progress
                    )
                    .id(engine.phase)
                    .transition(.opacity)
            }
            .animation(PassataMotion.phaseChange(reduceMotion: reduceMotion), value: engine.phase)

            VStack(spacing: 4) {
                Text(engine.phase.displayName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.35)
                Text(engine.remainingSeconds.asClockString)
                    .font(.system(size: 80, weight: .light))
                    .monospacedDigit()
                    .tracking(-2)
                    .foregroundStyle(PassataPalette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.2)
                if showsCaption {
                    PhaseCaptionView(engine: engine)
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

struct PhaseCaptionView: View {
    let engine: TimerEngine

    var body: some View {
        if engine.status == .paused {
            Text("Paused")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PassataPalette.ink)
        } else {
            Text(engine.phase.nextPhaseCaption(
                sessionIndex: engine.sessionIndex, sessionsPerCycle: engine.sessionsPerCycle
            ))
            .font(.subheadline)
            .foregroundStyle(PassataPalette.ink2)
        }
    }
}

#Preview("Paused focus ring") {
    let engine = TimerEngine(durationProvider: PreviewDurationProvider(), persister: NoOpTimerStateStore())
    engine.start()
    engine.pause()

    return ProgressRingView(engine: engine, showsCaption: true)
        .padding(28)
        .background(Color("PassataBackground"))
}

private struct PreviewDurationProvider: DurationProviding {
    func duration(for phase: Phase) -> Int {
        PhaseDurations.classic.seconds(for: phase)
    }
}
