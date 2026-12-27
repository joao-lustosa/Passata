import ActivityKit
import SwiftUI
import WidgetKit

@main
struct PassataWidgetExtension: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PassataActivityAttributes.self) { context in
            LockScreenView(state: context.state)
                .activityBackgroundTint(
                    PassataPalette.colours(for: context.state.phase, theme: context.state.theme ?? .tomato).background
                )
                .environment(\.colorScheme, .dark)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    DynamicIslandExpandedView(state: context.state)
                        .phaseLabel
                        .padding(.leading, 8)
                        .environment(\.colorScheme, .dark)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    DynamicIslandExpandedView(state: context.state)
                        .statusLabel
                        .padding(.trailing, 8)
                        .environment(\.colorScheme, .dark)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    DynamicIslandExpandedView(state: context.state)
                        .environment(\.colorScheme, .dark)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 8)
                }
            } compactLeading: {
                DynamicIslandCompactLeadingView(state: context.state)
                    .environment(\.colorScheme, .dark)
            } compactTrailing: {
                if #available(iOS 27.0, *) {
                    DynamicIslandLimitedWidthCompactTrailingView(state: context.state)
                        .environment(\.colorScheme, .dark)
                } else {
                    DynamicIslandCompactTrailingView(state: context.state, isDynamicIslandLimitedInWidth: false)
                        .environment(\.colorScheme, .dark)
                }
            } minimal: {
                DynamicIslandMinimalView(state: context.state)
                    .environment(\.colorScheme, .dark)
            }
        }
    }
}

#Preview("Minimal progress states") {
    let now = Date()
    let states = [
        PassataActivityAttributes.ContentState(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: .idle(phaseDurationSeconds: 1500)),
        PassataActivityAttributes.ContentState(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: .running(phaseStart: now.addingTimeInterval(-300), phaseEnd: now.addingTimeInterval(1200))),
        PassataActivityAttributes.ContentState(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: .paused(remainingSeconds: 600, phaseDurationSeconds: 1500)),
        PassataActivityAttributes.ContentState(phase: .focus, sessionIndex: 1, sessionsPerCycle: 4, render: .complete)
    ]

    return HStack(spacing: 12) {
        ForEach(Array(states.enumerated()), id: \.offset) { _, state in
            ActivityProgressView(
                render: state.render,
                accent: PassataPalette.accent(for: state.phase, theme: state.theme ?? .tomato)
            )
            .frame(width: 19, height: 19)
            .padding(8)
            .background(.black)
        }
    }
}
