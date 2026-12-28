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
                                CompletionSecondaryButton(title: "Done for now", action: onDoneForNow)
                            } else if CompletionCopy.offersSkipBreak(
                                for: phase,
                                isAutoAdvancePending: false
                            ) {
                                CompletionSecondaryButton(title: "Skip break", action: onSkipBreak)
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

struct CompletionSecondaryButton: View {
    let title: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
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
