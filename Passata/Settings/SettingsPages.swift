import SwiftUI

struct SessionSettingsView: View {
    let store: TimerSettingsStore

    var body: some View {
        SettingsDetailPage(title: "Session", store: store) {
            CyclePreviewCard(settings: store.settings)
            SettingsCard {
                durationRow(
                    label: "Focus",
                    value: store.settings.durations.focusSeconds,
                    phase: .focus
                )
                SettingsRowDivider()
                durationRow(
                    label: "Short Break",
                    value: store.settings.durations.shortBreakSeconds,
                    phase: .shortBreak
                )
                SettingsRowDivider()
                SessionsPerCycleRow(store: store)
                SettingsRowDivider()
                ToggleRowView(
                    label: "Long break enabled",
                    isOn: store.binding(\.longBreakEnabled, set: { store.setLongBreakEnabled($0) })
                )
                if store.settings.longBreakEnabled {
                    SettingsRowDivider()
                    durationRow(
                        label: "Long Break Duration",
                        value: store.settings.durations.longBreakSeconds,
                        phase: .longBreak
                    )
                }
                SettingsRowDivider()
                ToggleRowView(
                    label: "Start breaks automatically",
                    isOn: store.binding(\.autoStartBreaks, set: { store.setAutoStartBreaks($0) })
                )
                SettingsRowDivider()
                ToggleRowView(
                    label: "Start focus automatically",
                    isOn: store.binding(\.autoStartFocus, set: { store.setAutoStartFocus($0) })
                )
            }
            Text("Changes to a running phase ask whether to restart it or apply next session.")
                .settingsFootnote()
        }
    }

    private func durationRow(
        label: LocalizedStringKey,
        value: Int,
        phase: Phase
    ) -> some View {
        let range = DurationBounds.range(for: phase)
        return DurationStepperRowView(
            label: label,
            valueLabel: value.asDurationStepperLabel,
            entryValue: value.asDurationInputString,
            entryPrompt: phase == .focus
                ? "Enter minutes or m:ss, from 0:30 to 180:00."
                : "Enter minutes or m:ss, from 0:30 to 60:00.",
            canDecrease: value > range.lowerBound,
            canIncrease: value < range.upperBound,
            onMinus: { store.adjustDuration(by: -DurationBounds.stepSeconds, affecting: phase) },
            onPlus: { store.adjustDuration(by: DurationBounds.stepSeconds, affecting: phase) },
            onValueSubmit: { store.typeDuration($0, affecting: phase) }
        )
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
            canDecrease: store.sessionsPerCycle > DurationBounds.sessionsPerCycle.lowerBound,
            canIncrease: store.sessionsPerCycle < DurationBounds.sessionsPerCycle.upperBound,
            onMinus: { store.adjustSessionsPerCycle(by: -1) },
            onPlus: { store.adjustSessionsPerCycle(by: 1) },
            onValueSubmit: { store.typeSessionsPerCycle($0) }
        )
    }
}

struct LookSettingsView: View {
    let store: TimerSettingsStore

    var body: some View {
        SettingsDetailPage(title: "Look", store: store) {
            SettingsCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Background motion")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                    Picker(
                        "Background motion",
                        selection: store.binding(\.backgroundMotion, set: { store.setBackgroundMotion($0) })
                    ) {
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
                .settingsFootnote()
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

struct SoundSettingsView: View {
    let store: TimerSettingsStore

    var body: some View {
        SettingsDetailPage(title: "Sound", store: store) {
            SettingsCard {
                ToggleRowView(label: "Sound", isOn: store.binding(\.soundOn, set: { store.setSoundOn($0) }))
                SettingsRowDivider()
                ToggleRowView(label: "Haptics", isOn: store.binding(\.hapticsOn, set: { store.setHapticsOn($0) }))
                #if os(iOS)
                SettingsRowDivider()
                ToggleRowView(
                    label: "Respect Silent Mode",
                    isOn: store.binding(\.respectSilentMode, set: { store.setRespectSilentMode($0) })
                )
                #endif
            }
            #if os(iOS)
            Text("Notifications always follow your iPhone's silent setting")
                .settingsFootnote(font: .caption)
            #endif
        }
    }
}

struct NotificationSettingsView: View {
    let store: TimerSettingsStore

    var body: some View {
        SettingsDetailPage(title: "Notifications", store: store) {
            SettingsCard {
                ToggleRowView(
                    label: "End of focus",
                    isOn: store.binding(\.notificationChoices.focus, set: { store.setNotificationsEnabled($0, for: .focus) })
                )
                SettingsRowDivider()
                ToggleRowView(
                    label: "End of break",
                    isOn: store.binding(
                        \.notificationChoices.breakCompletion,
                        set: { store.setNotificationsEnabled($0, for: .breakCompletion) }
                    )
                )
                SettingsRowDivider()
                ToggleRowView(
                    label: "End of cycle",
                    isOn: store.binding(\.notificationChoices.cycle, set: { store.setNotificationsEnabled($0, for: .cycle) })
                )
            }
            Text("Choose which phase completions can notify you")
                .settingsFootnote(font: .caption)
            #if os(iOS)
            Text("The Live Activity still updates silently when a phase changes.")
                .settingsFootnote(font: .caption)
            #endif
        }
    }
}

struct FocusSettingsView: View {
    let store: TimerSettingsStore

    var body: some View {
        SettingsDetailPage(title: "While you focus", store: store) {
            SettingsCard {
                ToggleRowView(
                    label: "Keep screen awake",
                    isOn: store.binding(\.keepScreenAwake, set: { store.setKeepScreenAwake($0) })
                )
            }
        }
    }
}
