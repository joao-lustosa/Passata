import ActivityKit
import SwiftUI
import WidgetKit

@main
struct PassataWidgetExtension: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PassataActivityAttributes.self) { context in
            let state = context.state.displayed(at: .now, isStale: context.isStale)
            LockScreenView(state: state)
                .activityBackgroundTint(
                    PassataPalette.colours(for: state.phase).background
                )
                .environment(\.colorScheme, .dark)
        } dynamicIsland: { context in
            let state = context.state.displayed(at: .now, isStale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    DynamicIslandExpandedView(state: state)
                        .phaseLabel
                        .padding(.leading, 8)
                        .environment(\.colorScheme, .dark)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    DynamicIslandExpandedView(state: state)
                        .statusLabel
                        .padding(.trailing, 8)
                        .environment(\.colorScheme, .dark)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    DynamicIslandExpandedView(state: state)
                        .environment(\.colorScheme, .dark)
                        .padding(.horizontal, 8)
                        .padding(.bottom, 8)
                }
            } compactLeading: {
                DynamicIslandCompactLeadingView(state: state)
                    .environment(\.colorScheme, .dark)
            } compactTrailing: {
                if #available(iOS 27.0, *) {
                    DynamicIslandLimitedWidthCompactTrailingView(state: state)
                        .environment(\.colorScheme, .dark)
                } else {
                    DynamicIslandCompactTrailingView(state: state, isDynamicIslandLimitedInWidth: false)
                        .environment(\.colorScheme, .dark)
                }
            } minimal: {
                DynamicIslandMinimalView(state: state)
                    .environment(\.colorScheme, .dark)
            }
        }
    }
}

#Preview("Minimal progress states") {
    return HStack(spacing: 12) {
        ForEach(Array(LiveActivityPreviewStates.all.enumerated()), id: \.offset) { _, state in
            LiveActivitySmallProgressRing(state: state)
            .padding(8)
            .background(.black)
        }
    }
}
