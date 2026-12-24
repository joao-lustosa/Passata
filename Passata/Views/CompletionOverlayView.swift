import SwiftUI

struct CompletionOverlayView: View {
    // Capture the completed phase so the outgoing overlay survives a change of phase.
    let phase: Phase
    let sessionIndex: Int
    let sessionsPerCycle: Int
    let autoStartNext: Bool
    let onStartNext: () -> Void

    private var background: Color { PassataPalette.accentDeep(for: phase) }

    private var title: String {
        CompletionCopy.title(for: phase)
    }

    private var subtitle: String {
        CompletionCopy.subtitle(for: phase, sessionIndex: sessionIndex,
                                sessionsPerCycle: sessionsPerCycle, autoStartNext: autoStartNext)
    }

    private var ctaLabel: String {
        CompletionCopy.actionTitle(for: phase, sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle)
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 24) {
                    Text("Session \(sessionIndex) of \(Phase.displayedSessionCount(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle))")
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                    VStack(spacing: 16) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 48, weight: .bold))
                            .foregroundStyle(background)
                            .frame(width: 104, height: 104)
                            .background(.white, in: Circle())
                            .accessibilityHidden(true)
                        Text(title)
                            .font(.largeTitle.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text(subtitle)
                            .font(.body)
                    }
                    Spacer(minLength: 0)
                    Button(action: onStartNext) {
                        Text(ctaLabel)
                            .font(.title3.bold())
                            .foregroundStyle(background)
                            .padding(12)
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .background(.white, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .passataMacHoverFeedback()
                }
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .frame(maxWidth: 420)
                .padding(.horizontal, 24)
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(background.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

nonisolated enum CompletionCopy {
    static func title(for phase: Phase) -> String {
        switch phase {
        case .focus: "Focus complete"
        case .shortBreak: "Break complete"
        case .longBreak: "Cycle complete"
        }
    }

    static func subtitle(for phase: Phase, sessionIndex: Int, sessionsPerCycle: Int, autoStartNext: Bool) -> String {
        if phase == .longBreak { return "Start when you're ready." }
        let next = phase.next(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle).phase
        if autoStartNext {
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
        switch phase.next(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle).phase {
        case .focus: "Start Focus"
        case .shortBreak: "Start Short Break"
        case .longBreak: "Start Long Break"
        }
    }
}

#Preview("Focus complete") {
    CompletionOverlayView(phase: .focus, sessionIndex: 2, sessionsPerCycle: 4, autoStartNext: false, onStartNext: {})
}
