import SwiftUI

struct DurationStepperRowView: View {
    let label: LocalizedStringKey
    let valueLabel: String
    let entryValue: String
    let entryPrompt: LocalizedStringKey
    var theme: ColourTheme = .tomato
    let canDecrease: Bool
    let canIncrease: Bool
    let onMinus: () -> Void
    let onPlus: () -> Void
    let onValueSubmit: (String) -> Bool

    @State private var isShowingValueEntry = false
    @State private var typedValue = ""
    @State private var validationError: String?

    @ScaledMetric(relativeTo: .body) private var labelFontSize = 16.0
    @ScaledMetric(relativeTo: .body) private var valueFontSize = 15.0
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            rowContent

            if let validationError {
                Text(validationError)
                    .font(.footnote)
                    .foregroundStyle(PassataPalette.accent(for: .focus, theme: theme))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .accessibilityLabel(Text("Invalid \(Text(label)) value. \(validationError)"))
            }
        }
        .alert(Text("Set \(Text(label))"), isPresented: $isShowingValueEntry) {
            TextField("Value", text: $typedValue)
                #if os(iOS)
                .keyboardType(.numbersAndPunctuation)
                #endif
            Button("Apply") {
                if !onValueSubmit(typedValue) {
                    validationError = "Enter a valid value within the allowed range."
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(entryPrompt)
        }
    }

    @ViewBuilder
    private var rowContent: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                rowLabel
                HStack(spacing: 8) {
                    stepperButton(symbol: "minus", enabled: canDecrease, action: onMinus)
                    valueButton
                    stepperButton(symbol: "plus", enabled: canIncrease, action: onPlus)
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
        } else {
            HStack(spacing: 12) {
                rowLabel
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    stepperButton(symbol: "minus", enabled: canDecrease, action: onMinus)
                    valueButton
                    stepperButton(symbol: "plus", enabled: canIncrease, action: onPlus)
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
        }
    }

    private var rowLabel: some View {
        Text(label)
            .font(.system(size: labelFontSize, weight: .medium))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var valueButton: some View {
        Button {
            typedValue = entryValue
            validationError = nil
            isShowingValueEntry = true
        } label: {
            Text(valueLabel)
                .font(.system(size: valueFontSize, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(minWidth: 56)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Tap to enter a custom value")
    }

    private func stepperButton(symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background {
                    Circle()
                        .fill(.white.opacity(0.12))
                }
        }
        .buttonStyle(.plain)
        .passataMacHoverFeedback()
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(
            symbol == "minus"
                ? Text("Decrease \(Text(label))")
                : Text("Increase \(Text(label))")
        )
    }
}
