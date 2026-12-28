import SwiftUI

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

struct SessionSettingsView: View {
    let store: TimerSettingsStore

    var body: some View {
        SettingsDetailPage(title: "Session", store: store) {
            CyclePreviewCard(settings: store.settings)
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
                    isOn: longBreakBinding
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
                    isOn: autoStartBreaksBinding
                )
                SettingsRowDivider()
                ToggleRowView(
                    label: "Start focus automatically",
                    isOn: autoStartFocusBinding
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
            valueLabel: value.asDurationStepperLabel,
            entryValue: value.asDurationInputString,
            entryPrompt: phase == .focus
                ? "Enter minutes or m:ss, from 0:30 to 180:00."
                : "Enter minutes or m:ss, from 0:30 to 60:00.",
            canDecrease: value > range.lowerBound,
            canIncrease: value < range.upperBound,
            onMinus: { store.adjustDuration(keyPath, delta: -DurationBounds.stepSeconds, in: range, affecting: phase) },
            onPlus: { store.adjustDuration(keyPath, delta: DurationBounds.stepSeconds, in: range, affecting: phase) },
            onValueSubmit: { store.typeDuration($0, affecting: phase) }
        )
    }

    private var longBreakBinding: Binding<Bool> {
        Binding(get: { store.settings.longBreakEnabled }, set: { store.setLongBreakEnabled($0) })
    }

    private var autoStartBreaksBinding: Binding<Bool> {
        Binding(get: { store.settings.autoStartBreaks }, set: { store.setAutoStartBreaks($0) })
    }

    private var autoStartFocusBinding: Binding<Bool> {
        Binding(get: { store.settings.autoStartFocus }, set: { store.setAutoStartFocus($0) })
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

    private func localizedMotionName(_ motion: BackgroundMotion) -> Text {
        switch motion {
        case .full: Text("Full")
        case .gentle: Text("Gentle")
        case .off: Text("Off")
        }
    }

    private var backgroundMotionBinding: Binding<BackgroundMotion> {
        Binding(get: { store.settings.backgroundMotion }, set: { store.setBackgroundMotion($0) })
    }
}

struct SoundSettingsView: View {
    let store: TimerSettingsStore

    var body: some View {
        SettingsDetailPage(title: "Sound", store: store) {
            SettingsCard {
                ToggleRowView(label: "Sound", isOn: soundBinding)
                SettingsRowDivider()
                ToggleRowView(label: "Haptics", isOn: hapticsBinding)
                #if os(iOS)
                SettingsRowDivider()
                ToggleRowView(label: "Respect Silent Mode", isOn: respectSilentModeBinding)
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
        Binding(get: { store.settings.soundOn }, set: { store.setSoundOn($0) })
    }

    private var hapticsBinding: Binding<Bool> {
        Binding(get: { store.settings.hapticsOn }, set: { store.setHapticsOn($0) })
    }

    #if os(iOS)
    private var respectSilentModeBinding: Binding<Bool> {
        Binding(get: { store.settings.respectSilentMode }, set: { store.setRespectSilentMode($0) })
    }
    #endif
}

struct NotificationSettingsView: View {
    let store: TimerSettingsStore

    var body: some View {
        SettingsDetailPage(title: "Notifications", store: store) {
            SettingsCard {
                ToggleRowView(label: "End of focus", isOn: focusBinding)
                SettingsRowDivider()
                ToggleRowView(label: "End of break", isOn: breakBinding)
                SettingsRowDivider()
                ToggleRowView(label: "End of cycle", isOn: cycleBinding)
            }
            Text("Choose which phase completions can notify you")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
            #if os(iOS)
            Text("The Live Activity still updates silently when a phase changes.")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
            #endif
        }
    }

    private var focusBinding: Binding<Bool> {
        Binding(
            get: { store.settings.notificationChoices.focus },
            set: { store.setNotificationsEnabled($0, for: .focus) }
        )
    }

    private var breakBinding: Binding<Bool> {
        Binding(
            get: { store.settings.notificationChoices.breakCompletion },
            set: { store.setNotificationsEnabled($0, for: .breakCompletion) }
        )
    }

    private var cycleBinding: Binding<Bool> {
        Binding(
            get: { store.settings.notificationChoices.cycle },
            set: { store.setNotificationsEnabled($0, for: .cycle) }
        )
    }
}

struct FocusSettingsView: View {
    let store: TimerSettingsStore

    var body: some View {
        SettingsDetailPage(title: "While you focus", store: store) {
            SettingsCard {
                ToggleRowView(label: "Keep screen awake", isOn: keepAwakeBinding)
            }
        }
    }

    private var keepAwakeBinding: Binding<Bool> {
        Binding(get: { store.settings.keepScreenAwake }, set: { store.setKeepScreenAwake($0) })
    }
}

private struct SettingsDetailPage<Content: View>: View {
    let title: LocalizedStringKey
    let store: TimerSettingsStore
    @ViewBuilder let content: Content

    private var backgroundAssetName: String {
        SettingsPageBackgroundRule.assetName(for: store.engine?.phase)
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

enum SettingsPageBackgroundRule {
    static func assetName(for phase: Phase?) -> String {
        PassataPalette.backgroundAssetName(for: phase ?? .focus)
    }
}
