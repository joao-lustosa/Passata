import SwiftUI

struct TopBarView: View {
    let onSettingsTapped: () -> Void

    var body: some View {
        HStack {
            Text("Passata")
                .font(.headline)
                .foregroundStyle(PassataPalette.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: onSettingsTapped) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(PassataPalette.ink)
                    .frame(width: 44, height: 44)
                    .background(PassataPalette.surface, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .passataMacHoverFeedback()
            .accessibilityLabel("Settings")
        }
    }
}

struct PassataMacHoverFeedback: ViewModifier {
    @State private var isHovered = false

    func body(content: Content) -> some View {
        #if os(macOS)
        content
            .onHover { isHovered = $0 }
            .brightness(isHovered ? 0.08 : 0)
        #else
        content
        #endif
    }
}

extension View {
    func passataMacHoverFeedback() -> some View {
        modifier(PassataMacHoverFeedback())
    }
}
