import SwiftUI

struct SettingsSheetView: View {
    let store: TimerSettingsStore
    let onClose: () -> Void

    @ScaledMetric(relativeTo: .caption) private var footerFontSize = 12.5
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    CyclePreviewCard(settings: store.settings)
                    SettingsGroupLink(
                        title: "Session",
                        summary: sessionSummary,
                        symbol: "timer",
                        destination: SessionSettingsView(store: store)
                    )
                    SettingsGroupLink(
                        title: "Look",
                        summary: lookSummary,
                        symbol: "circle.lefthalf.filled",
                        destination: LookSettingsView(store: store)
                    )
                    SettingsGroupLink(
                        title: "Sound",
                        summary: soundSummary,
                        symbol: "speaker.wave.2",
                        destination: SoundSettingsView(store: store)
                    )
                    SettingsGroupLink(
                        title: "Notifications",
                        summary: Text("Choose which phase completions can notify you"),
                        symbol: "bell.badge",
                        destination: NotificationSettingsView(store: store)
                    )
                    SettingsGroupLink(
                        title: "While you focus",
                        summary: store.settings.keepScreenAwake
                            ? Text("Screen stays awake while running")
                            : Text("Screen sleeps normally"),
                        symbol: "sun.max",
                        destination: FocusSettingsView(store: store)
                    )
                    Button("Reset to Defaults", action: store.resetToDefaults)
                        .buttonStyle(.plain)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .glassEffect(.regular.interactive(), in: Capsule())
                        .accessibilityHint("Restore all timer and appearance settings.")
                    footer
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 28)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(Color(PassataPalette.backgroundAssetName(for: store.engine?.phase ?? .focus)))
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
        }
        .alert(
            "Duration change",
            isPresented: durationConfirmationBinding,
            presenting: store.pendingDurationChange
        ) { pending in
            Button("Restart Session") {
                store.resolvePendingDurationChange(restartCurrentPhase: true)
            }
            Button("Apply Next Session") {
                store.resolvePendingDurationChange(restartCurrentPhase: false)
            }
            Button("Cancel", role: .cancel) {
                store.cancelPendingDurationChange()
            }
        } message: { pending in
            if pending.isResetToDefaults {
                Text("Reset all timer settings to defaults? The current phase needs to restart or use its new duration next session.")
            } else {
                Text("Changing the current phase duration affects this session.")
            }
        }
        .preferredColorScheme(.dark)
        .tint(PassataPalette.accent(for: store.engine?.phase ?? .focus))
        .onDisappear(perform: store.cancelPendingDurationChange)
        #if os(macOS)
        .frame(width: 560, height: 677)
        #endif
    }

    private var header: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Spacer()
                        closeButton
                    }
                    Text("Settings")
                        .font(.largeTitle.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .accessibilityAddTraits(.isHeader)
                        .foregroundStyle(.white)
                }
            } else {
                HStack(alignment: .center) {
                    Text("Settings")
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                        .foregroundStyle(.white)
                    Spacer()
                    closeButton
                }
            }
        }
    }

    private var closeButton: some View {
        Button(action: closeSettings) {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .glassEffect(.regular.interactive(), in: Circle())
        }
        .buttonStyle(.plain)
        .passataMacHoverFeedback()
        .accessibilityLabel("Close settings")
    }

    private var sessionSummary: Text {
        let text = String(localized: "{focus} focus, {break} break, {sessions}")
            .replacingOccurrences(of: "{focus}", with: store.settings.durations.focusSeconds.asDurationSettingLabel)
            .replacingOccurrences(of: "{break}", with: store.settings.durations.shortBreakSeconds.asDurationSettingLabel)
            .replacingOccurrences(of: "{sessions}", with: store.sessionsPerCycle.asSessionCountLabel())
        return Text(text)
    }

    private var lookSummary: Text {
        switch store.settings.backgroundMotion {
        case .full: Text("Full motion")
        case .gentle: Text("Gentle motion")
        case .off: Text("Motion off")
        }
    }

    private var soundSummary: Text {
        switch (store.settings.soundOn, store.settings.hapticsOn) {
        case (true, true): Text("Sound on, haptics on")
        case (true, false): Text("Sound on, haptics off")
        case (false, true): Text("Sound off, haptics on")
        case (false, false): Text("Sound off, haptics off")
        }
    }

    private var footer: some View {
        VStack(spacing: 3) {
            Text("Passata")
            Text("Version \(appVersion)")
        }
        .font(.system(size: footerFontSize))
        .foregroundStyle(.white.opacity(0.7))
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    private var durationConfirmationBinding: Binding<Bool> {
        Binding(
            get: { store.pendingDurationChange != nil },
            set: { isPresented in
                if !isPresented { store.cancelPendingDurationChange() }
            }
        )
    }

    private func closeSettings() {
        store.cancelPendingDurationChange()
        onClose()
    }

}

#Preview("Settings content") {
    SettingsSheetView(
        store: TimerSettingsStore(
            persister: UserDefaultsJSONStore<TimerSettings>(
                defaults: UserDefaults(suiteName: "Passata.Previews")!,
                key: "timer-settings"
            )
        ),
        onClose: {}
    )
}
