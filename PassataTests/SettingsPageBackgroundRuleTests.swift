import Testing
@testable import Passata

@Test(arguments: [
    (Phase.focus, "TomatoPureeBase"),
    (.shortBreak, "LushMeadowBase"),
    (.longBreak, "ClassicBlueBase")
])
@MainActor
func settingsPageBackgroundTracksTheCurrentPhase(phase: Phase, assetName: String) {
    #expect(SettingsPageBackgroundRule.assetName(for: phase) == assetName)
}

@Test
@MainActor
func settingsPageBackgroundUsesTheFocusSurfaceWhenTheEngineHasNoPhase() {
    #expect(SettingsPageBackgroundRule.assetName(for: nil) == "TomatoPureeBase")
}

@MainActor
private enum SettingsPageBackgroundRule {
    static func assetName(for phase: Phase?) -> String {
        PassataPalette.backgroundAssetName(for: phase ?? .focus)
    }
}
