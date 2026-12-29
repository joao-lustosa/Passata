import SwiftUI

struct DynamicIslandMinimalView: View {
    let state: PassataActivityDisplayState

    var body: some View {
        LiveActivitySmallProgressRing(state: state)
    }
}

struct LiveActivitySmallProgressRing: View {
    let state: PassataActivityDisplayState

    var body: some View {
        ActivityProgressView(
            render: state.render,
            accent: PassataPalette.colours(for: state.phase).onBlack
        )
        .frame(width: 19, height: 19)
    }
}
