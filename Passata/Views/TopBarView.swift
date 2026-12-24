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
                    .roundControlBackground()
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
    func roundControlBackground() -> some View {
        let shadow = Color(red: 60 / 255, green: 30 / 255, blue: 10 / 255).opacity(0.08)
        return background {
            Circle()
                .fill(PassataPalette.surface)
                .shadow(color: shadow, radius: 10, y: 2)
        }
        .contentShape(Circle())
    }


    func passataMacHoverFeedback() -> some View {
        modifier(PassataMacHoverFeedback())
    }
}
