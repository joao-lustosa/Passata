import SwiftUI

struct CyclePreviewCard: View {
    let settings: TimerSettings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var preview: CyclePreview { CyclePreview(settings: settings) }

    private var totalDurationLabel: Text {
        Text(preview.totalSeconds.asDurationSettingLabel)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            cycleSummary
            GeometryReader { geometry in
                let widths = preview.segmentWidths(
                    availableWidth: Double(geometry.size.width),
                    spacing: 4,
                    minimumWidth: 8
                )
                HStack(spacing: 4) {
                    ForEach(Array(preview.segments.enumerated()), id: \.offset) { index, phase in
                        Capsule()
                            .fill(PassataPalette.colours(for: phase).background)
                            .frame(width: widths[index], height: 8)
                    }
                }
            }
            .frame(height: 8)
            totalDurationLabel
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(16)
        .background(SettingsCardBackground())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var cycleSummary: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                Text("Your cycle")
                    .font(.headline.weight(.semibold))
                Text(settings.sessionsPerCycle.asSessionCountLabel())
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
        } else {
            HStack {
                Text("Your cycle")
                    .font(.headline.weight(.semibold))
                Spacer()
                Text(settings.sessionsPerCycle.asSessionCountLabel())
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
    }
}

#Preview("Settings content") {
    SettingsSheetView(
        store: TimerSettingsStore(persister: PreviewSettingsPersister()),
        onClose: {}
    )
}

private final class PreviewSettingsPersister: SettingsPersisting {
    func load() -> TimerSettings? { nil }
    func save(_ settings: TimerSettings) {}
}
