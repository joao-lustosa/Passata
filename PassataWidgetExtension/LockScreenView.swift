import SwiftUI

struct LockScreenView: View {
    let state: PassataActivityDisplayState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(state.phase.displayName)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                Spacer(minLength: 6)
                LiveActivityContextLabel(state: state)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white.opacity(0.8))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)

            HStack(alignment: .center) {
                LiveActivityTimeText(render: state.render)
                    .font(.system(size: 46, weight: .bold))
                    .monospacedDigit()
                    .tracking(-1.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                LiveActivityControlsView(state: state, surface: .lockScreen)
                    .frame(width: 104, height: 48)
            }
            .frame(height: 48)
            .foregroundStyle(.white)

            LiveActivityLinearProgressBar(render: state.render, accent: .white, track: .white.opacity(0.24))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

}

#Preview("Lock Screen progress states") {
    return VStack(spacing: 12) {
        ForEach(Array(LiveActivityPreviewStates.all.enumerated()), id: \.offset) { _, state in
            LockScreenView(state: state)
                .background(PassataPalette.colours(for: state.phase).background)
                .environment(\.colorScheme, .dark)
        }
    }
}
