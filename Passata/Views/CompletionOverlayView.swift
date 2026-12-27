import SwiftUI

struct CompletionOverlayView: View {
    // Capture the completed phase so the outgoing overlay survives a change of phase.
    let phase: Phase
    let sessionIndex: Int
    let cycleRules: CycleRules
    var theme: ColourTheme = .tomato
    let nextPhaseDurationSeconds: Int
    let isAutoAdvancePending: Bool
    let onStartNext: () -> Void
    let onSkipBreak: () -> Void
    let onDoneForNow: () -> Void

    private var title: String {
        CompletionCopy.title(for: phase, sessionIndex: sessionIndex, cycleRules: cycleRules)
    }

    private var sessionsPerCycle: Int { cycleRules.sessionsPerCycle }

    private var subtitle: String {
        CompletionCopy.subtitle(
            for: phase,
            sessionIndex: sessionIndex,
            cycleRules: cycleRules,
            nextPhaseDurationSeconds: nextPhaseDurationSeconds,
            isAutoAdvancePending: isAutoAdvancePending
        )
    }

    private var ctaLabel: String {
        CompletionCopy.actionTitle(for: phase, sessionIndex: sessionIndex, cycleRules: cycleRules)
    }

    var body: some View {
        GeometryReader { geometry in
            let contentWidth = min(420, max(0, geometry.size.width - 48))
            ScrollView {
                VStack(spacing: 24) {
                    if isAutoAdvancePending {
                        CompletionCheckmark(isAnimating: true)
                            .frame(width: 208, height: 208)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(
                                CompletionCopy.automaticAdvanceAccessibilityLabel(
                                    for: phase,
                                    sessionIndex: sessionIndex,
                                    cycleRules: cycleRules,
                                    nextPhaseDurationSeconds: nextPhaseDurationSeconds
                                )
                            )
                    } else {
                        Text("Session \(sessionIndex) of \(Phase.displayedSessionCount(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle))")
                            .font(.subheadline.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        VStack(spacing: 16) {
                            CompletionCheckmark(isAnimating: false)
                                .frame(width: 208, height: 208)
                                .accessibilityHidden(true)
                            Text(title)
                                .font(.largeTitle.bold())
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)
                            Text(subtitle)
                                .font(.body)
                                .fixedSize(horizontal: false, vertical: true)
                            CompletionSessionDotsView(
                                sessionIndex: sessionIndex,
                                sessionsPerCycle: sessionsPerCycle
                            )
                        }
                        Spacer(minLength: 0)
                        VStack(spacing: 12) {
                            Button(action: onStartNext) {
                                Text(ctaLabel)
                                    .font(.title3.bold())
                                    .fixedSize(horizontal: false, vertical: true)
                                    .foregroundStyle(PassataPalette.colours(for: phase, theme: theme).background)
                                    .padding(12)
                                    .frame(maxWidth: .infinity, minHeight: 64)
                                    .background(.white, in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .passataMacHoverFeedback()

                            if CompletionCopy.showsDoneForNow(
                                for: phase,
                                sessionIndex: sessionIndex,
                                cycleRules: cycleRules
                            ) {
                                Button(action: onDoneForNow) {
                                    Text("Done for now")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(.horizontal, 18)
                                        .frame(maxWidth: .infinity, minHeight: 52)
                                        .contentShape(Capsule())
                                        .glassEffect(.regular.interactive(), in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .passataMacHoverFeedback()
                            } else if CompletionCopy.offersSkipBreak(
                                for: phase,
                                isAutoAdvancePending: false
                            ) {
                                Button(action: onSkipBreak) {
                                    Text("Skip break")
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(.horizontal, 18)
                                        .frame(maxWidth: .infinity, minHeight: 52)
                                        .contentShape(Capsule())
                                        .glassEffect(.regular.interactive(), in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .passataMacHoverFeedback()
                            }
                        }
                    }
                }
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .frame(maxWidth: contentWidth)
                .padding(.horizontal, 24)
                .padding(.vertical, 24)
                .frame(width: geometry.size.width)
                .frame(minHeight: geometry.size.height)
                .environment(\.colorScheme, .dark)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .scrollBounceBehavior(.basedOnSize)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

private struct CompletionCheckmark: View {
    let isAnimating: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var checkmarkProgress: CGFloat = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(.white, lineWidth: 12)
                .frame(width: 208, height: 208)
            CompletionCheckmarkShape()
                .trim(from: 0, to: checkmarkProgress)
                .stroke(.white, style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
                .frame(width: 88, height: 66)
        }
        .frame(width: 208, height: 208)
        .background {
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.45), lineWidth: 3)
                    .frame(width: 264, height: 264)
                Circle()
                    .stroke(.white.opacity(0.2), lineWidth: 2)
                    .frame(width: 332, height: 332)
            }
            .frame(width: 332, height: 332)
        }
        .onAppear(perform: updateCheckmarkProgress)
        .onChange(of: isAnimating) { _, _ in updateCheckmarkProgress() }
        .onChange(of: reduceMotion) { _, _ in updateCheckmarkProgress() }
    }

    private func updateCheckmarkProgress() {
        guard isAnimating && !reduceMotion else {
            checkmarkProgress = 1
            return
        }
        checkmarkProgress = 0
        withAnimation(.easeOut(duration: 0.55)) { checkmarkProgress = 1 }
    }
}

nonisolated private struct CompletionCheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 36 / 66))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 30 / 88, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}

private struct CompletionSessionDotsView: View {
    let sessionIndex: Int
    let sessionsPerCycle: Int

    private var displayedSessionCount: Int {
        Phase.displayedSessionCount(sessionIndex: sessionIndex, sessionsPerCycle: sessionsPerCycle)
    }

    var body: some View {
        HStack(spacing: 14) {
            ForEach(1...displayedSessionCount, id: \.self) { session in
                Circle()
                    .fill(session <= sessionIndex ? .white : .white.opacity(0.3))
                    .frame(width: 14, height: 14)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CompletionCopy.sessionDotsAccessibilityLabel(
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle
        ))
    }
}

enum CompletionCopy {
    static func title(for phase: Phase, sessionIndex: Int, cycleRules: CycleRules) -> String {
        if cycleRules.endsCycle(after: phase, sessionIndex: sessionIndex) { return "Cycle complete" }
        return switch phase {
        case .focus: "Focus complete"
        case .shortBreak: "Break complete"
        case .longBreak: "Cycle complete"
        }
    }

    static func subtitle(
        for phase: Phase,
        sessionIndex: Int,
        cycleRules: CycleRules,
        nextPhaseDurationSeconds: Int,
        isAutoAdvancePending: Bool
    ) -> String {
        if cycleRules.endsCycle(after: phase, sessionIndex: sessionIndex) {
            return "\(cycleRules.sessionsPerCycle) sessions done. Well earned."
        }
        let next = phase.next(sessionIndex: sessionIndex, rules: cycleRules).phase
        if isAutoAdvancePending {
            return switch next {
            case .focus: "Starting the next session…"
            case .shortBreak: "Starting your short break…"
            case .longBreak: "Starting your long break…"
            }
        } else {
            return switch next {
            case .focus: "Ready for the next focus session."
            case .shortBreak, .longBreak: Self.earnedBreakMessage(seconds: nextPhaseDurationSeconds)
            }
        }
    }

    static func automaticAdvanceAccessibilityLabel(
        for phase: Phase,
        sessionIndex: Int,
        cycleRules: CycleRules,
        nextPhaseDurationSeconds: Int
    ) -> String {
        let upcomingPhaseMessage = subtitle(
            for: phase,
            sessionIndex: sessionIndex,
            cycleRules: cycleRules,
            nextPhaseDurationSeconds: nextPhaseDurationSeconds,
            isAutoAdvancePending: true
        )
        return "\(title(for: phase, sessionIndex: sessionIndex, cycleRules: cycleRules)). \(upcomingPhaseMessage)"
    }

    static func sessionDotsAccessibilityLabel(sessionIndex: Int, sessionsPerCycle: Int) -> String {
        let displayedCount = Phase.displayedSessionCount(
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle
        )
        return "\(min(sessionIndex, displayedCount)) of \(displayedCount) sessions done"
    }

    private static func earnedBreakMessage(seconds: Int) -> String {
        if seconds.isMultiple(of: 60) {
            let minutes = seconds / 60
            return "You earned a \(minutes) minute break."
        }
        return "You earned a \(seconds.asClockString) break."
    }

    static func actionTitle(for phase: Phase, sessionIndex: Int, cycleRules: CycleRules) -> String {
        if cycleRules.endsCycle(after: phase, sessionIndex: sessionIndex) { return "Start a new cycle" }
        return switch phase.next(sessionIndex: sessionIndex, rules: cycleRules).phase {
        case .focus: "Start Focus"
        case .shortBreak: "Start Short Break"
        case .longBreak: "Start Long Break"
        }
    }

    static func offersSkipBreak(for phase: Phase, isAutoAdvancePending: Bool) -> Bool {
        phase == .focus && !isAutoAdvancePending
    }

    static func showsDoneForNow(for phase: Phase, sessionIndex: Int, cycleRules: CycleRules) -> Bool {
        cycleRules.endsCycle(after: phase, sessionIndex: sessionIndex)
    }
}

#Preview("Focus complete") {
    CompletionOverlayView(
        phase: .focus,
        sessionIndex: 2,
        cycleRules: CycleRules(sessionsPerCycle: 4),
        nextPhaseDurationSeconds: PhaseDurations.classic.shortBreakSeconds,
        isAutoAdvancePending: false,
        onStartNext: {},
        onSkipBreak: {},
        onDoneForNow: {}
    )
}
