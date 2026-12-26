import SwiftUI

struct SpikeLiveActivityControlsView: View {
    let render: RenderState

    var body: some View {
        HStack(spacing: 12) {
            switch render {
            case .running:
                Button(intent: SpikePauseIntent()) {
                    Label("Pause", systemImage: "pause.fill")
                }
                Button(intent: SpikeSkipIntent()) {
                    Label("Skip", systemImage: "forward.fill")
                }
            case .paused:
                Button(intent: SpikeResumeIntent()) {
                    Label("Resume", systemImage: "play.fill")
                }
                Button(intent: SpikeSkipIntent()) {
                    Label("Skip", systemImage: "forward.fill")
                }
            case .idle, .complete:
                EmptyView()
            }
        }
        .font(.system(size: 12, weight: .semibold))
        .buttonStyle(.bordered)
        .tint(.white)
    }
}
