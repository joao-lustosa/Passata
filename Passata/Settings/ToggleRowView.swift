import SwiftUI

struct ToggleRowView: View {
    let label: LocalizedStringKey
    @Binding var isOn: Bool

    @ScaledMetric(relativeTo: .body) private var labelFontSize = 16.0

    var body: some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: labelFontSize, weight: .medium))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            Spacer(minLength: 12)
            Toggle(isOn: $isOn) {
                EmptyView()
            }
            .labelsHidden()
            .accessibilityLabel(Text(label))
        }
        .toggleStyle(.switch)
        .tint(PassataPalette.accent(for: .focus))
        .passataMacHoverFeedback()
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 52)
    }
}
