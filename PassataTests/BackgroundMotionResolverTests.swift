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
