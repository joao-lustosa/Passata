import SwiftUI

struct DynamicIslandMinimalView: View {
    let state: PassataActivityDisplayState

    private var accent: Color { PassataPalette.colours(for: state.phase).onBlack }

    var body: some View {
        ActivityProgressView(render: state.render, accent: accent)
            .frame(width: 19, height: 19)
    }
}
