import SwiftUI

struct CompletionOverlayView: View {
    // Capture the completed phase so the outgoing overlay survives a change of phase.
    let phase: Phase
    let sessionIndex: Int
    let cycleRules: CycleRules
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
            let metrics = CompletionOverlayLayout.metrics(forAvailableHeight: geometry.size.height)
            ScrollView {
                VStack(spacing: metrics.stackSpacing) {
                    if isAutoAdvancePending {
                        CompletionCheckmark(isAnimating: true, metrics: metrics)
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
                        Text(phase.sessionCaption(
                                sessionIndex: sessionIndex,
                                sessionsPerCycle: sessionsPerCycle
                            ))
                            .font(.subheadline.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        VStack(spacing: metrics.titleGapAfterRings) {
                            CompletionCheckmark(isAnimating: false, metrics: metrics)
                                .accessibilityHidden(true)
                            VStack(spacing: metrics.contentSpacing) {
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
                        }
                        Spacer(minLength: 0)
                        VStack(spacing: 12) {
                            Button(action: onStartNext) {
                                Text(ctaLabel)
                                    .font(.title3.bold())
                                    .fixedSize(horizontal: false, vertical: true)
                                    .foregroundStyle(PassataPalette.colours(for: phase).background)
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
                .padding(.vertical, metrics.verticalPadding)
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

enum CompletionOverlayLayout {
    struct Metrics: Equatable {
        let checkmarkDiameter: CGFloat
        let middleHaloDiameter: CGFloat
        let outerHaloDiameter: CGFloat
        let scale: CGFloat
        let contentSpacing: CGFloat
        let stackSpacing: CGFloat
        let verticalPadding: CGFloat
        let titleGapAfterRings: CGFloat
    }

    static let checkmarkDiameter: CGFloat = 208
    static let middleHaloDiameter: CGFloat = 264
    static let outerHaloDiameter: CGFloat = 332
    static let contentSpacing: CGFloat = 16
    static let titleGapBelowCheckmark: CGFloat = 88
    static let compactHeight: CGFloat = 620
    static let fullSizeHeight: CGFloat = 740
    static let minimumScale: CGFloat = 0.54

    static func metrics(forAvailableHeight height: CGFloat) -> Metrics {
        let progress = min(1, max(0, (height - compactHeight) / (fullSizeHeight - compactHeight)))
        let scale = minimumScale + ((1 - minimumScale) * progress)
        let checkmarkDiameter = self.checkmarkDiameter * scale
        let outerHaloDiameter = self.outerHaloDiameter * scale

        return Metrics(
            checkmarkDiameter: checkmarkDiameter,
            middleHaloDiameter: middleHaloDiameter * scale,
            outerHaloDiameter: outerHaloDiameter,
            scale: scale,
            contentSpacing: contentSpacing * scale,
            stackSpacing: 12 + (12 * progress),
            verticalPadding: 12 + (12 * progress),
            titleGapAfterRings: titleGapBelowCheckmark - ((outerHaloDiameter - checkmarkDiameter) / 2)
        )
    }
}

private struct CompletionCheckmark: View {
    let isAnimating: Bool
    let metrics: CompletionOverlayLayout.Metrics

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var checkmarkProgress: CGFloat = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(.white.opacity(0.2), lineWidth: 2 * metrics.scale)
                .frame(
                    width: metrics.outerHaloDiameter,
                    height: metrics.outerHaloDiameter
                )
            Circle()
                .stroke(.white.opacity(0.45), lineWidth: 3 * metrics.scale)
                .frame(
                    width: metrics.middleHaloDiameter,
                    height: metrics.middleHaloDiameter
                )
            Circle()
                .stroke(.white, lineWidth: 12 * metrics.scale)
                .frame(
                    width: metrics.checkmarkDiameter,
                    height: metrics.checkmarkDiameter
                )
            CompletionCheckmarkShape()
                .trim(from: 0, to: checkmarkProgress)
                .stroke(.white, style: StrokeStyle(lineWidth: 14 * metrics.scale, lineCap: .round, lineJoin: .round))
                .frame(width: 88 * metrics.scale, height: 66 * metrics.scale)
        }
        .frame(
            width: metrics.outerHaloDiameter,
            height: metrics.outerHaloDiameter
        )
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
        if cycleRules.endsCycle(after: phase, sessionIndex: sessionIndex) { return String(localized: "Cycle complete") }
        return switch phase {
        case .focus: String(localized: "Focus complete")
        case .shortBreak: String(localized: "Break complete")
        case .longBreak: String(localized: "Cycle complete")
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
            let template = cycleRules.sessionsPerCycle == 1
                ? String(localized: "{count} session done. Well earned.")
                : String(localized: "{count} sessions done. Well earned.")
            return template
                .replacingOccurrences(of: "{count}", with: String(cycleRules.sessionsPerCycle))
        }
        let next = phase.next(sessionIndex: sessionIndex, rules: cycleRules).phase
        if isAutoAdvancePending {
            return switch next {
            case .focus: String(localized: "Starting the next session…")
            case .shortBreak: String(localized: "Starting your short break…")
            case .longBreak: String(localized: "Starting your long break…")
            }
        } else {
            return switch next {
            case .focus: String(localized: "Ready for the next focus session.")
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
        return String(localized: "{title}. {message}")
            .replacingOccurrences(of: "{title}", with: title(for: phase, sessionIndex: sessionIndex, cycleRules: cycleRules))
            .replacingOccurrences(of: "{message}", with: upcomingPhaseMessage)
    }

    static func sessionDotsAccessibilityLabel(sessionIndex: Int, sessionsPerCycle: Int) -> String {
        let displayedCount = Phase.displayedSessionCount(
            sessionIndex: sessionIndex,
            sessionsPerCycle: sessionsPerCycle
        )
        return String(localized: "{current} of {total} sessions done")
            .replacingOccurrences(of: "{current}", with: String(min(sessionIndex, displayedCount)))
            .replacingOccurrences(of: "{total}", with: String(displayedCount))
    }

    private static func earnedBreakMessage(seconds: Int) -> String {
        if seconds.isMultiple(of: 60) {
            let minutes = seconds / 60
            return minutes == 1
                ? String(localized: "You earned a 1-minute break.")
                : String(localized: "You earned a {count}-minute break.")
                    .replacingOccurrences(of: "{count}", with: String(minutes))
        }
        return String(localized: "You earned a {duration} break.")
            .replacingOccurrences(of: "{duration}", with: seconds.asClockString)
    }

    static func actionTitle(for phase: Phase, sessionIndex: Int, cycleRules: CycleRules) -> String {
        if cycleRules.endsCycle(after: phase, sessionIndex: sessionIndex) { return String(localized: "Start a new cycle") }
        return switch phase.next(sessionIndex: sessionIndex, rules: cycleRules).phase {
        case .focus: String(localized: "Start Focus")
        case .shortBreak: String(localized: "Start Short Break")
        case .longBreak: String(localized: "Start Long Break")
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
