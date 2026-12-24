import SwiftUI

struct CompletionOverlayView: View {
    // Capture the completed phase so the outgoing overlay survives a change of phase.
    let phase: Phase
    let sessionIndex: Int
    let sessionsPerCycle: Int
    let autoStartNext: Bool
    let onStartNext: () -> Void

    private var next: Phase {
        phase.next(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle).phase
    }

    private var background: Color { PassataPalette.accentDeep(for: phase) }

    private var title: String {
        switch phase {
        case .focus: "Focus complete"
        case .shortBreak: "Break complete"
        case .longBreak: "Cycle complete"
        }
    }

    private var subtitle: String {
        if phase == .longBreak {
            return "Start when you're ready."
        }

        if autoStartNext {
            switch next {
            case .focus: return "Starting the next session…"
            case .shortBreak: return "Starting your short break…"
            case .longBreak: return "Starting your long break…"
            }
        }

        switch next {
        case .focus: return "Ready for the next focus session."
        case .shortBreak: return "Time for a short break."
        case .longBreak: return "Time for a long break."
        }
    }

    private var ctaLabel: String {
        switch next {
        case .focus: "Start Focus"
        case .shortBreak: "Start Short Break"
        case .longBreak: "Start Long Break"
        }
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

#Preview("Focus complete") {
    CompletionOverlayView(phase: .focus, sessionIndex: 2, sessionsPerCycle: 4, autoStartNext: false, onStartNext: {})
}
