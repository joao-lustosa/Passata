import SwiftUI

struct SettingsSheetView: View {
    let store: TimerSettingsStore
    let onClose: () -> Void

    @ScaledMetric(relativeTo: .caption) private var footerFontSize = 12.5

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack {
                    Text("Settings")
                        .font(.title.bold())
                        .accessibilityAddTraits(.isHeader)
                        .foregroundStyle(PassataPalette.ink)

                    Spacer()

                    Button(action: closeSettings) {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(PassataPalette.ink)
                            .frame(width: 44, height: 44)
                            .background {
                                Circle()
                                    .fill(PassataPalette.track)
                                }
                    }
                    .buttonStyle(.plain)
                    .passataMacHoverFeedback()
                    .accessibilityLabel("Close settings")
                }
                .padding(.bottom, 6)

                sectionHeader("Timer")
                groupContainer {
                    DurationStepperRowView(
                        label: "Focus",
                        valueLabel: store.settings.durations.focusSeconds.asDurationSettingLabel,
                        entryValue: store.settings.durations.focusSeconds.asDurationInputString,
                        entryPrompt: "Enter minutes or m:ss, from 0:30 to 180:00.",
                        canDecrease: store.settings.durations.focusSeconds > DurationBounds.focus.lowerBound,
                        canIncrease: store.settings.durations.focusSeconds < DurationBounds.focus.upperBound,
                        onMinus: { store.adjustDuration(\.focusSeconds, delta: -DurationBounds.stepSeconds, in: DurationBounds.focus, affecting: .focus) },
                        onPlus: { store.adjustDuration(\.focusSeconds, delta: DurationBounds.stepSeconds, in: DurationBounds.focus, affecting: .focus) },
                        onValueSubmit: { store.typeDuration($0, affecting: .focus) }
                    )
                    rowDivider
                    DurationStepperRowView(
                        label: "Short Break",
                        valueLabel: store.settings.durations.shortBreakSeconds.asDurationSettingLabel,
                        entryValue: store.settings.durations.shortBreakSeconds.asDurationInputString,
                        entryPrompt: "Enter minutes or m:ss, from 0:30 to 60:00.",
                        canDecrease: store.settings.durations.shortBreakSeconds > DurationBounds.shortBreak.lowerBound,
                        canIncrease: store.settings.durations.shortBreakSeconds < DurationBounds.shortBreak.upperBound,
                        onMinus: { store.adjustDuration(\.shortBreakSeconds, delta: -DurationBounds.stepSeconds, in: DurationBounds.shortBreak, affecting: .shortBreak) },
                        onPlus: { store.adjustDuration(\.shortBreakSeconds, delta: DurationBounds.stepSeconds, in: DurationBounds.shortBreak, affecting: .shortBreak) },
                        onValueSubmit: { store.typeDuration($0, affecting: .shortBreak) }
                    )
                    rowDivider
                    if store.settings.longBreakEnabled {
                        DurationStepperRowView(
                            label: "Long Break",
                            valueLabel: store.settings.durations.longBreakSeconds.asDurationSettingLabel,
                            entryValue: store.settings.durations.longBreakSeconds.asDurationInputString,
                            entryPrompt: "Enter minutes or m:ss, from 0:30 to 60:00.",
                            canDecrease: store.settings.durations.longBreakSeconds > DurationBounds.longBreak.lowerBound,
                            canIncrease: store.settings.durations.longBreakSeconds < DurationBounds.longBreak.upperBound,
                            onMinus: { store.adjustDuration(\.longBreakSeconds, delta: -DurationBounds.stepSeconds, in: DurationBounds.longBreak, affecting: .longBreak) },
                            onPlus: { store.adjustDuration(\.longBreakSeconds, delta: DurationBounds.stepSeconds, in: DurationBounds.longBreak, affecting: .longBreak) },
                            onValueSubmit: { store.typeDuration($0, affecting: .longBreak) }
                        )
                        rowDivider
                    }
                    DurationStepperRowView(
                        label: "Sessions per cycle",
                        valueLabel: String(store.sessionsPerCycle),
                        entryValue: String(store.sessionsPerCycle),
                        entryPrompt: "Enter a whole number from 1 to 12.",
                        canDecrease: store.sessionsPerCycle > DurationBounds.sessionsPerCycle.lowerBound,
                        canIncrease: store.sessionsPerCycle < DurationBounds.sessionsPerCycle.upperBound,
                        onMinus: { store.adjustSessionsPerCycle(by: -1) },
                        onPlus: { store.adjustSessionsPerCycle(by: 1) },
                        onValueSubmit: { store.typeSessionsPerCycle($0) }
                    )
                    rowDivider
                    ToggleRowView(label: "Long Break", isOn: longBreakEnabledBinding)
                    rowDivider
                    Button("Reset to Defaults", action: store.resetToDefaults)
                        .buttonStyle(.plain)
                        .font(.body.weight(.medium))
                        .foregroundStyle(PassataPalette.accent(for: .focus))
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        .padding(.horizontal, 16)
                }

                sectionHeader("Auto-Start")
                groupContainer {
                    ToggleRowView(label: "Auto-Start Breaks", isOn: autoStartBreaksBinding)
                    rowDivider
                    ToggleRowView(label: "Auto-Start Focus", isOn: autoStartFocusBinding)
                }

                sectionHeader("Look")
                groupContainer {
                    Picker("Colour theme", selection: colourThemeBinding) {
                        ForEach(ColourTheme.allCases, id: \.self) { theme in
                            Text(theme.displayName).tag(theme)
                        }
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 52)
                    rowDivider
                    Picker("Background motion", selection: backgroundMotionBinding) {
                        ForEach(BackgroundMotion.allCases, id: \.self) { motion in
                            Text(motion.displayName).tag(motion)
                        }
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 52)
                }

                sectionHeader("Notifications")
                groupContainer {
                    ToggleRowView(label: "Sound", isOn: soundBinding)
                    rowDivider
                    ToggleRowView(label: "Haptics", isOn: hapticsBinding)
                    #if os(iOS)
                    rowDivider
                    ToggleRowView(label: "Respect Silent Mode", isOn: respectSilentModeBinding)
                    #endif
                }
                #if os(iOS)
                Text("Notifications always follow your iPhone's silent setting")
                    .font(.system(size: footerFontSize, weight: .regular))
                    .foregroundStyle(PassataPalette.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.top, 7)
                #endif

                sectionHeader("While you focus")
                groupContainer {
                    ToggleRowView(label: "Keep screen awake", isOn: keepScreenAwakeBinding)
                }

                VStack(spacing: 2) {
                    Text("Passata")
                    Text("Version 1.0")
                }
                .font(.system(size: footerFontSize))
                .foregroundStyle(PassataPalette.ink2)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.top, 24)
                .padding(.bottom, 4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 24)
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
        .onDisappear(perform: store.cancelPendingDurationChange)
    }

    private var durationConfirmationBinding: Binding<Bool> {
        Binding(
            get: { store.pendingDurationChange != nil },
            set: { isPresented in
                // The action buttons resolve or cancel the pending change. Do not clear it
                // from this dismissal setter before the selected action has run.
                if isPresented { return }
            }
        )
    }

    private func closeSettings() {
        store.cancelPendingDurationChange()
        onClose()
    }

    private var soundBinding: Binding<Bool> {
        Binding(get: { store.settings.soundOn }, set: { _ in store.toggleSound() })
    }

    private var hapticsBinding: Binding<Bool> {
        Binding(get: { store.settings.hapticsOn }, set: { _ in store.toggleHaptics() })
    }

    private var autoStartBreaksBinding: Binding<Bool> {
        Binding(get: { store.settings.autoStartBreaks }, set: { _ in store.toggleAutoStartBreaks() })
    }

    private var autoStartFocusBinding: Binding<Bool> {
        Binding(get: { store.settings.autoStartFocus }, set: { _ in store.toggleAutoStartFocus() })
    }

    private var longBreakEnabledBinding: Binding<Bool> {
        Binding(get: { store.settings.longBreakEnabled }, set: { _ in store.toggleLongBreakEnabled() })
    }

    private var colourThemeBinding: Binding<ColourTheme> {
        Binding(get: { store.settings.colourTheme }, set: store.setColourTheme)
    }

    private var backgroundMotionBinding: Binding<BackgroundMotion> {
        Binding(get: { store.settings.backgroundMotion }, set: store.setBackgroundMotion)
    }

    private var keepScreenAwakeBinding: Binding<Bool> {
        Binding(get: { store.settings.keepScreenAwake }, set: store.setKeepScreenAwake)
    }

    #if os(iOS)
    private var respectSilentModeBinding: Binding<Bool> {
        Binding(get: { store.settings.respectSilentMode }, set: { _ in store.toggleRespectSilentMode() })
    }
    #endif

    private var rowDivider: some View {
        Rectangle()
            .fill(PassataPalette.track)
            .frame(height: 0.5)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
            .foregroundStyle(PassataPalette.ink2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            .padding(.top, 22)
            .padding(.bottom, 7)
    }

    private func groupContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .background(PassataPalette.surface, in: RoundedRectangle(cornerRadius: 18))
    }
}

#Preview("Settings content") {
    SettingsSheetView(
        store: TimerSettingsStore(persister: PreviewSettingsPersister()),
        onClose: {}
    )
    .background(PassataPalette.background)
}

private final class PreviewSettingsPersister: SettingsPersisting {
    func load() -> TimerSettings? { nil }
    func save(_ settings: TimerSettings) {}
}
