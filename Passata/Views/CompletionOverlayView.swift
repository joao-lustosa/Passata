import SwiftUI

struct CompletionOverlayView: View {
    // Capture the completed phase so the outgoing overlay survives a change of phase.
    let phase: Phase
    let sessionIndex: Int
    let sessionsPerCycle: Int
    let isAutoAdvancePending: Bool
    let onStartNext: () -> Void
    let onSkipBreak: () -> Void
    let onDoneForNow: () -> Void

    private var title: String {
        CompletionCopy.title(for: phase)
    }

    private var subtitle: String {
        CompletionCopy.subtitle(
            for: phase,
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle,
            isAutoAdvancePending: isAutoAdvancePending
        )
    }

    private var ctaLabel: String {
        CompletionCopy.actionTitle(for: phase, sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle)
    }

    private var checkmarkColour: Color {
        PassataPalette.accentDeep(for: phase)
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 24) {
                    if isAutoAdvancePending {
                        CompletionCheckmark(isAnimating: true, colour: checkmarkColour)
                            .frame(width: 208, height: 208)
                    } else {
                        Text("Session \(sessionIndex) of \(Phase.displayedSessionCount(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle))")
                            .font(.subheadline.weight(.semibold))
                        Spacer(minLength: 0)
                        VStack(spacing: 16) {
                            CompletionCheckmark(isAnimating: false, colour: checkmarkColour)
                                .frame(width: 176, height: 176)
                                .accessibilityHidden(true)
                            Text(title)
                                .font(.largeTitle.bold())
                                .accessibilityAddTraits(.isHeader)
                            Text(subtitle)
                                .font(.body)
                        }
                        Spacer(minLength: 0)
                        VStack(spacing: 12) {
                            Button(action: onStartNext) {
                                Text(ctaLabel)
                                    .font(.title3.bold())
                                    .foregroundStyle(.black)
                                    .padding(12)
                                    .frame(maxWidth: .infinity, minHeight: 64)
                                    .background(.white, in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .passataMacHoverFeedback()

                            if CompletionCopy.showsDoneForNow(for: phase) {
                                Button("Done for now", action: onDoneForNow)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 12)
                                    .frame(minHeight: 44)
                                    .background(.white.opacity(0.16), in: Capsule())
                                    .glassEffect(.regular.interactive(), in: Capsule())
                                    .passataMacHoverFeedback()
                            } else if CompletionCopy.offersSkipBreak(for: phase, isAutoAdvancePending: false) {
                                Button("Skip break", action: onSkipBreak)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 12)
                                    .frame(minHeight: 44)
                                    .background(.white.opacity(0.16), in: Capsule())
                                    .glassEffect(.regular.interactive(), in: Capsule())
                                    .passataMacHoverFeedback()
                            }
                        }
                    }
                }
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .frame(maxWidth: 420)
                .padding(.horizontal, 24)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                .environment(\.colorScheme, .dark)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

private struct CompletionCheckmark: View {
    let isAnimating: Bool
    let colour: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulseStarted = false

    var body: some View {
        ZStack {
            if isAnimating && !reduceMotion {
                Circle()
                    .stroke(.white.opacity(pulseStarted ? 0 : 0.7), lineWidth: 3)
                    .scaleEffect(pulseStarted ? 1.65 : 0.78)
                    .animation(.easeOut(duration: 0.9).repeatCount(2, autoreverses: false), value: pulseStarted)
            }
            Circle()
                .fill(.white)
                .overlay {
                    Circle().stroke(colour, lineWidth: isAnimating ? 10 : 2)
                }
            Image(systemName: "checkmark")
                .font(.system(size: 48, weight: .bold))
                .foregroundStyle(colour)
                .symbolEffect(.drawOn, options: .nonRepeating, isActive: isAnimating && !pulseStarted && !reduceMotion)
        }
        .onAppear { pulseStarted = isAnimating && !reduceMotion }
        .onChange(of: isAnimating) { _, newValue in
            pulseStarted = newValue && !reduceMotion
        }
    }
}

enum CompletionCopy {
    static func title(for phase: Phase) -> String {
        switch phase {
        case .focus: "Focus complete"
        case .shortBreak: "Break complete"
        case .longBreak: "Cycle complete"
        }
    }

    static func subtitle(for phase: Phase, sessionIndex: Int, sessionsPerCycle: Int, isAutoAdvancePending: Bool) -> String {
        if phase == .longBreak { return "\(sessionsPerCycle) sessions done. Well earned." }
        let next = phase.next(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle).phase
        if isAutoAdvancePending {
            return switch next {
            case .focus: "Starting the next session…"
            case .shortBreak: "Starting your short break…"
            case .longBreak: "Starting your long break…"
            }
        } else {
            return switch next {
            case .focus: "Ready for the next focus session."
            case .shortBreak: "Time for a short break."
            case .longBreak: "Time for a long break."
            }
        }
    }

    static func actionTitle(for phase: Phase, sessionIndex: Int, sessionsPerCycle: Int) -> String {
        if phase == .longBreak { return "Start a new cycle" }
        return switch phase.next(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle).phase {
        case .focus: "Start Focus"
        case .shortBreak: "Start Short Break"
        case .longBreak: "Start Long Break"
        }
    }

    static func offersSkipBreak(for phase: Phase, isAutoAdvancePending: Bool) -> Bool {
        phase == .focus && !isAutoAdvancePending
    }

    static func showsDoneForNow(for phase: Phase) -> Bool {
        phase == .longBreak
    }
}

#Preview("Focus complete") {
    CompletionOverlayView(
        phase: .focus,
        sessionIndex: 2,
        sessionsPerCycle: 4,
        isAutoAdvancePending: false,
        onStartNext: {},
        onSkipBreak: {},
        onDoneForNow: {}
    )
}
