import SwiftUI

struct ToggleRowView: View {
    let label: LocalizedStringKey
    @Binding var isOn: Bool
    var theme: ColourTheme = .tomato

    @ScaledMetric(relativeTo: .body) private var labelFontSize = 16.0

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(label)
                .font(.system(size: labelFontSize, weight: .medium))
                .foregroundStyle(.white)
        }
        .toggleStyle(.switch)
        .tint(PassataPalette.accent(for: .focus, theme: theme))
        .passataMacHoverFeedback()
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
    }
}
