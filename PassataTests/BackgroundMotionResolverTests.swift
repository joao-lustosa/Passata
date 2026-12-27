import Testing
@testable import Passata

@Test
func backgroundMotionResolutionHonoursPriority() {
    #expect(BackgroundMotionResolver.resolve(setting: .full, reduceMotion: true, lowPowerMode: false, screenActive: true) == .staticGlows)
    #expect(BackgroundMotionResolver.resolve(setting: .gentle, reduceMotion: false, lowPowerMode: true, screenActive: true) == .staticGlows)
    #expect(BackgroundMotionResolver.resolve(setting: .off, reduceMotion: false, lowPowerMode: false, screenActive: true) == .staticGlows)
    #expect(BackgroundMotionResolver.resolve(setting: .full, reduceMotion: false, lowPowerMode: false, screenActive: false) == .paused)
    #expect(BackgroundMotionResolver.resolve(setting: .gentle, reduceMotion: false, lowPowerMode: false, screenActive: true) == .gentle)
    #expect(BackgroundMotionResolver.resolve(setting: .full, reduceMotion: false, lowPowerMode: false, screenActive: true) == .full)
}

@Test
func gentleMotionHalvesDriftAndTravelAtFifteenFramesPerSecond() {
    let gentle = ResolvedBackgroundMotion.gentle
    #expect(gentle.driftSpeedScale == 0.5)
    #expect(gentle.travelScale == 0.5)
    #expect(gentle.minimumFrameInterval == 1.0 / 15.0)

    let full = ResolvedBackgroundMotion.full
    #expect(full.driftSpeedScale == 1)
    #expect(full.travelScale == 1)
    #expect(full.minimumFrameInterval == 1.0 / 30.0)
}
