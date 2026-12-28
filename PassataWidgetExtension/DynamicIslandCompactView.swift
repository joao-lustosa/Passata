import SwiftUI

struct DynamicIslandCompactLeadingView: View {
    let state: PassataActivityDisplayState

    var body: some View {
        LiveActivitySmallProgressRing(state: state)
            .padding(.leading, 4)
            .padding(.trailing, 2)
    }
}

struct ActivityProgressView: View {
    let render: RenderState
    let accent: Color

    @ViewBuilder
    var body: some View {
        switch render {
        case let .running(phaseStart, phaseEnd):
            ProgressView(timerInterval: phaseStart...phaseEnd, countsDown: true) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
                .tint(accent)
                .progressViewStyle(.circular)
        default:
            DeterminateCircularProgressView(progress: render.staticProgress, accent: accent)
        }
    }
}

struct DeterminateCircularProgressView: View {
    let progress: Double
    let accent: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(accent.opacity(0.3), lineWidth: 3.6)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(accent, style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

#Preview("Compact progress states") {
    return VStack(spacing: 12) {
        ForEach(Array(LiveActivityPreviewStates.all.enumerated()), id: \.offset) { _, state in
            DynamicIslandCompactLeadingView(state: state)
                .background(.black)
        }
    }
}

struct DynamicIslandCompactTrailingView: View {
    let state: PassataActivityDisplayState
    let isDynamicIslandLimitedInWidth: Bool

    var body: some View {
        timeText
            .font(.system(size: 15, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(PassataPalette.colours(for: state.phase).onBlack)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: 52, alignment: .trailing)
    }

    @ViewBuilder
    private var timeText: some View {
        if case let .running(phaseStart, phaseEnd) = state.render {
            // The host updates this discrete format; it also stops at zero after expiry.
            Text(.currentDate, format: CompactCountdownFormat.timerStyle(countingDownIn: phaseStart..<phaseEnd))
        } else if isDynamicIslandLimitedInWidth,
                  let label = CompactCountdownFormat.limitedWidthStaticLabel(for: state.render) {
            Text(label)
        } else {
            LiveActivityTimeText(render: state.render)
        }
    }
}

@available(iOS 27.0, *)
struct DynamicIslandLimitedWidthCompactTrailingView: View {
    let state: PassataActivityDisplayState

    @Environment(\.isDynamicIslandLimitedInWidth) private var isDynamicIslandLimitedInWidth

    var body: some View {
        DynamicIslandCompactTrailingView(
            state: state,
            isDynamicIslandLimitedInWidth: isDynamicIslandLimitedInWidth
        )
    }
}
