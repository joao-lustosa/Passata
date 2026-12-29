import SwiftUI

struct SettingsCardBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(.black.opacity(0.2))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(.white.opacity(0.3), lineWidth: 1)
            }
    }
}

struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(SettingsCardBackground())
    }
}

struct SettingsRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(.white.opacity(0.1))
            .frame(height: 0.5)
            .padding(.leading, 16)
    }
}

extension Text {
    func settingsFootnote(font: Font = .footnote) -> some View {
        self
            .font(font)
            .foregroundStyle(.white.opacity(0.7))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }
}

struct SettingsGroupLink<Destination: View>: View {
    let title: LocalizedStringKey
    let summary: Text
    let symbol: String
    let destination: Destination

    var body: some View {
        NavigationLink {
            destination
        } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 13))
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                    summary
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.72))
            }
            .padding(14)
            .background(SettingsCardBackground())
            .contentShape(RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

struct SettingsDetailPage<Content: View>: View {
    let title: LocalizedStringKey
    let store: TimerSettingsStore
    @ViewBuilder let content: Content

    private var backgroundAssetName: String {
        PassataPalette.backgroundAssetName(for: store.engine?.phase ?? .focus)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .padding(20)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(Color(backgroundAssetName))
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color(backgroundAssetName), for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        #elseif os(macOS)
        .toolbarBackground(Color(backgroundAssetName), for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
        #endif
        .tint(.white)
    }
}
