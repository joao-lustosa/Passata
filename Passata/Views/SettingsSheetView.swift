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
            .background(PassataPalette.colours(
                for: store.engine?.phase ?? .focus,
                theme: store.settings.colourTheme
            ).background)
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
        .tint(PassataPalette.accent(for: .focus, theme: store.settings.colourTheme))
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
        Text("\(store.settings.durations.focusSeconds.asDurationSettingLabel) focus, \(store.settings.durations.shortBreakSeconds.asDurationSettingLabel) break, \(store.sessionsPerCycle) sessions")
    }

    private var lookSummary: Text {
        Text("\(localizedThemeName(store.settings.colourTheme)) colours, \(localizedMotionName(store.settings.backgroundMotion)) motion")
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
            Text("Version 1.0")
        }
        .font(.system(size: footerFontSize))
        .foregroundStyle(.white.opacity(0.7))
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    private var durationConfirmationBinding: Binding<Bool> {
        Binding(
            get: { store.pendingDurationChange != nil },
            set: { isPresented in
                if isPresented { return }
            }
        )
    }

    private func closeSettings() {
        store.cancelPendingDurationChange()
        onClose()
    }

    private func localizedThemeName(_ theme: ColourTheme) -> Text {
        switch theme {
        case .tomato: Text("Tomato")
        case .dusk: Text("Dusk")
        case .ocean: Text("Ocean")
        }
    }

    private func localizedMotionName(_ motion: BackgroundMotion) -> Text {
        switch motion {
        case .full: Text("Full")
        case .gentle: Text("Gentle")
        case .off: Text("Off")
        }
    }
}

private struct SettingsGroupLink<Destination: View>: View {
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

private struct SettingsCardBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(.black.opacity(0.2))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(.white.opacity(0.3), lineWidth: 1)
            }
    }
}

private struct CyclePreviewCard: View {
    let settings: TimerSettings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var preview: CyclePreview { CyclePreview(settings: settings) }

    private var totalDurationLabel: Text {
        let totalMinutes = preview.totalSeconds / 60
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours == 0 { return Text("\(totalMinutes) min") }
        if minutes == 0 { return Text("\(hours) h") }
        return Text("\(hours) h \(minutes) min")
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
                            .fill(PassataPalette.colours(for: phase, theme: settings.colourTheme).background)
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
                Text("\(settings.sessionsPerCycle) sessions")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
        } else {
            HStack {
                Text("Your cycle")
                    .font(.headline.weight(.semibold))
                Spacer()
                Text("\(settings.sessionsPerCycle) sessions")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
    }
}

private struct SessionSettingsView: View {
    let store: TimerSettingsStore

    var body: some View {
        SettingsDetailPage(title: "Session", theme: store.settings.colourTheme, settings: store.settings) {
            SettingsCard {
                durationRow(
                    label: "Focus",
                    value: store.settings.durations.focusSeconds,
                    range: DurationBounds.focus,
                    phase: .focus,
                    keyPath: \.focusSeconds
                )
                SettingsRowDivider()
                durationRow(
                    label: "Short Break",
                    value: store.settings.durations.shortBreakSeconds,
                    range: DurationBounds.shortBreak,
                    phase: .shortBreak,
                    keyPath: \.shortBreakSeconds
                )
                SettingsRowDivider()
                SessionsPerCycleRow(store: store)
                SettingsRowDivider()
                ToggleRowView(
                    label: "Long break enabled",
                    isOn: longBreakBinding,
                    theme: store.settings.colourTheme
                )
                if store.settings.longBreakEnabled {
                    SettingsRowDivider()
                    durationRow(
                        label: "Long Break Duration",
                        value: store.settings.durations.longBreakSeconds,
                        range: DurationBounds.longBreak,
                        phase: .longBreak,
                        keyPath: \.longBreakSeconds
                    )
                }
                SettingsRowDivider()
                ToggleRowView(
                    label: "Start breaks automatically",
                    isOn: autoStartBreaksBinding,
                    theme: store.settings.colourTheme
                )
                SettingsRowDivider()
                ToggleRowView(
                    label: "Start focus automatically",
                    isOn: autoStartFocusBinding,
                    theme: store.settings.colourTheme
                )
            }
            Text("Changes to a running phase ask whether to restart it or apply next session.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    private func durationRow(
        label: LocalizedStringKey,
        value: Int,
        range: ClosedRange<Int>,
        phase: Phase,
        keyPath: WritableKeyPath<PhaseDurations, Int>
    ) -> some View {
        DurationStepperRowView(
            label: label,
            valueLabel: value.asDurationSettingLabel,
            entryValue: value.asDurationInputString,
            entryPrompt: phase == .focus
                ? "Enter minutes or m:ss, from 0:30 to 180:00."
                : "Enter minutes or m:ss, from 0:30 to 60:00.",
            theme: store.settings.colourTheme,
            canDecrease: value > range.lowerBound,
            canIncrease: value < range.upperBound,
            onMinus: { store.adjustDuration(keyPath, delta: -DurationBounds.stepSeconds, in: range, affecting: phase) },
            onPlus: { store.adjustDuration(keyPath, delta: DurationBounds.stepSeconds, in: range, affecting: phase) },
            onValueSubmit: { store.typeDuration($0, affecting: phase) }
        )
    }

    private var longBreakBinding: Binding<Bool> {
        Binding(get: { store.settings.longBreakEnabled }, set: { _ in store.toggleLongBreakEnabled() })
    }

    private var autoStartBreaksBinding: Binding<Bool> {
        Binding(get: { store.settings.autoStartBreaks }, set: { _ in store.toggleAutoStartBreaks() })
    }

    private var autoStartFocusBinding: Binding<Bool> {
        Binding(get: { store.settings.autoStartFocus }, set: { _ in store.toggleAutoStartFocus() })
    }
}

private struct SessionsPerCycleRow: View {
    let store: TimerSettingsStore

    var body: some View {
        DurationStepperRowView(
            label: "Sessions per cycle",
            valueLabel: String(store.sessionsPerCycle),
            entryValue: String(store.sessionsPerCycle),
            entryPrompt: "Enter a whole number from 1 to 12.",
            theme: store.settings.colourTheme,
            canDecrease: store.sessionsPerCycle > DurationBounds.sessionsPerCycle.lowerBound,
            canIncrease: store.sessionsPerCycle < DurationBounds.sessionsPerCycle.upperBound,
            onMinus: { store.adjustSessionsPerCycle(by: -1) },
            onPlus: { store.adjustSessionsPerCycle(by: 1) },
            onValueSubmit: { store.typeSessionsPerCycle($0) }
        )
    }
}

private struct LookSettingsView: View {
    let store: TimerSettingsStore

    var body: some View {
        SettingsDetailPage(title: "Look", theme: store.settings.colourTheme, settings: store.settings) {
            SettingsCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Colour theme")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                    Picker("Colour theme", selection: colourThemeBinding) {
                        ForEach(ColourTheme.allCases, id: \.self) { theme in
                            localizedThemeName(theme).tag(theme)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
                SettingsRowDivider()
                VStack(alignment: .leading, spacing: 8) {
                    Text("Background motion")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                    Picker("Background motion", selection: backgroundMotionBinding) {
                        ForEach(BackgroundMotion.allCases, id: \.self) { motion in
                            localizedMotionName(motion).tag(motion)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
            }
            Text("Reduce Motion and Reduce Transparency always take priority.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    private func localizedThemeName(_ theme: ColourTheme) -> Text {
        switch theme {
        case .tomato: Text("Tomato")
        case .dusk: Text("Dusk")
        case .ocean: Text("Ocean")
        }
    }

    private func localizedMotionName(_ motion: BackgroundMotion) -> Text {
        switch motion {
        case .full: Text("Full")
        case .gentle: Text("Gentle")
        case .off: Text("Off")
        }
    }

    private var colourThemeBinding: Binding<ColourTheme> {
        Binding(get: { store.settings.colourTheme }, set: store.setColourTheme)
    }

    private var backgroundMotionBinding: Binding<BackgroundMotion> {
        Binding(get: { store.settings.backgroundMotion }, set: store.setBackgroundMotion)
    }
}

private struct SoundSettingsView: View {
    let store: TimerSettingsStore

    var body: some View {
        SettingsDetailPage(title: "Sound", theme: store.settings.colourTheme, settings: store.settings) {
            SettingsCard {
                ToggleRowView(label: "Sound", isOn: soundBinding, theme: store.settings.colourTheme)
                SettingsRowDivider()
                ToggleRowView(label: "Haptics", isOn: hapticsBinding, theme: store.settings.colourTheme)
                #if os(iOS)
                SettingsRowDivider()
                ToggleRowView(label: "Respect Silent Mode", isOn: respectSilentModeBinding, theme: store.settings.colourTheme)
                #endif
            }
            #if os(iOS)
            Text("Notifications always follow your iPhone's silent setting")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
            #endif
        }
    }

    private var soundBinding: Binding<Bool> {
        Binding(get: { store.settings.soundOn }, set: { _ in store.toggleSound() })
    }

    private var hapticsBinding: Binding<Bool> {
        Binding(get: { store.settings.hapticsOn }, set: { _ in store.toggleHaptics() })
    }

    #if os(iOS)
    private var respectSilentModeBinding: Binding<Bool> {
        Binding(get: { store.settings.respectSilentMode }, set: { _ in store.toggleRespectSilentMode() })
    }
    #endif
}

private struct FocusSettingsView: View {
    let store: TimerSettingsStore

    var body: some View {
        SettingsDetailPage(title: "While you focus", theme: store.settings.colourTheme, settings: store.settings) {
            SettingsCard {
                ToggleRowView(label: "Keep screen awake", isOn: keepAwakeBinding, theme: store.settings.colourTheme)
            }
        }
    }

    private var keepAwakeBinding: Binding<Bool> {
        Binding(get: { store.settings.keepScreenAwake }, set: store.setKeepScreenAwake)
    }
}

private struct SettingsDetailPage<Content: View>: View {
    let title: LocalizedStringKey
    let theme: ColourTheme
    let settings: TimerSettings
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                CyclePreviewCard(settings: settings)
                content
            }
            .padding(20)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(PassataPalette.colours(for: .focus, theme: theme).background)
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(PassataPalette.colours(for: .focus, theme: theme).background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        #elseif os(macOS)
        .toolbarBackground(PassataPalette.colours(for: .focus, theme: theme).background, for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
        #endif
        .tint(.white)
    }
}

private struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(SettingsCardBackground())
    }
}

private struct SettingsRowDivider: View {
    var body: some View {
        Rectangle()
            .fill(.white.opacity(0.1))
            .frame(height: 0.5)
            .padding(.leading, 16)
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
