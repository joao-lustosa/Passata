import Combine
import SwiftUI

struct LivingBackgroundView: View {
    let phase: Phase
    let theme: ColourTheme
    let motion: BackgroundMotion
    let timerIsRunning: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var previousPhase: Phase?
    @State private var isPhaseTransitioning = false
    @State private var phaseTransitionProgress = 0.0
    @State private var drift = 0.0
    @State private var energy = 0.25
    @State private var lowPowerModeEnabled: Bool

    init(phase: Phase, theme: ColourTheme, motion: BackgroundMotion, timerIsRunning: Bool) {
        self.phase = phase
        self.theme = theme
        self.motion = motion
        self.timerIsRunning = timerIsRunning
        _lowPowerModeEnabled = State(initialValue: ProcessInfo.processInfo.isLowPowerModeEnabled)
    }

    private var resolvedMotion: ResolvedBackgroundMotion {
        BackgroundMotionResolver.resolve(
            setting: motion,
            reduceMotion: reduceMotion,
            lowPowerMode: lowPowerModeEnabled,
            screenActive: scenePhase == .active
        )
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let colours = PassataPalette.colours(for: phase, theme: theme)
            let oldPhase = previousPhase ?? phase
            let previousColours = PassataPalette.colours(for: oldPhase, theme: theme)
            ZStack {
                TimelineView(.animation(
                    minimumInterval: resolvedMotion == .gentle ? 1.0 / 15.0 : 1.0 / 30.0,
                    paused: resolvedMotion == .paused || resolvedMotion == .staticGlows
                )) { timeline in
                    Canvas { context, canvasSize in
                        context.fill(
                            Path(CGRect(origin: .zero, size: canvasSize)),
                            with: .color(previousColours.background)
                        )
                        drawGlows(
                            in: &context,
                            size: canvasSize,
                            glow: colours.glow,
                            drift: drift,
                            motionScale: resolvedMotion == .gentle ? 0.5 : 1
                        )
                    }
                    .onChange(of: timeline.date) { oldDate, newDate in
                        guard resolvedMotion == .full || resolvedMotion == .gentle else { return }
                        let delta = min(0.05, max(0, newDate.timeIntervalSince(oldDate)))
                        let targetEnergy = timerIsRunning ? 1.0 : 0.25
                        energy += (targetEnergy - energy) * min(1, delta * 1.8)
                        drift += delta * energy
                    }
                }

                if isPhaseTransitioning {
                    if reduceMotion {
                        colours.background
                            .opacity(phaseTransitionProgress)
                    } else {
                        Circle()
                            .fill(colours.background)
                            .frame(width: max(size.width, size.height) * 2)
                            .scaleEffect(phaseTransitionProgress)
                            .position(x: size.width / 2, y: size.height * 0.88)
                    }
                }
            }
            .onChange(of: phase) { oldPhase, newPhase in
                previousPhase = oldPhase
                isPhaseTransitioning = true
                phaseTransitionProgress = 0.001
                let animation: Animation = reduceMotion ? .easeInOut(duration: 0.2) : .easeOut(duration: 0.45)
                withAnimation(animation, completionCriteria: .logicallyComplete) {
                    phaseTransitionProgress = 1
                } completion: {
                    previousPhase = newPhase
                    isPhaseTransitioning = false
                }
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(for: Notification.Name("NSProcessInfoPowerStateDidChangeNotification"))
                .receive(on: RunLoop.main)
        ) { _ in
            lowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func drawGlows(
        in context: inout GraphicsContext,
        size: CGSize,
        glow: Color,
        drift: Double,
        motionScale: Double
    ) {
        let widthScale = size.width / 390
        let heightScale = size.height / 844
        let scale = min(widthScale, heightScale)
        let amplitude = motionScale
        let first = CGPoint(
            x: size.width * 0.25 + sin(drift * 0.8) * 110 * scale * amplitude,
            y: size.height * 0.27 + cos(drift * 0.6) * 100 * scale * amplitude
        )
        let shade = CGPoint(
            x: size.width * 0.77 + cos(drift * 0.5) * 90 * scale * amplitude,
            y: size.height * 0.72 + sin(drift * 0.7) * 110 * scale * amplitude
        )
        let third = CGPoint(
            x: size.width * 0.5 + sin(drift * 1.1) * 130 * scale * amplitude,
            y: size.height * 0.91 + cos(drift * 0.9) * 40 * scale * amplitude
        )

        fillRadialGlow(in: &context, center: first, radius: 230 * scale, colour: glow, opacity: 0.85)
        fillRadialGlow(in: &context, center: shade, radius: 280 * scale, colour: .black, opacity: 0.3)
        fillRadialGlow(in: &context, center: third, radius: 170 * scale, colour: glow, opacity: 0.9)
    }

    private func fillRadialGlow(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        colour: Color,
        opacity: Double
    ) {
        let gradient = Gradient(stops: [
            .init(color: colour.opacity(opacity), location: 0),
            .init(color: colour.opacity(opacity * 0.7), location: 0.45),
            .init(color: colour.opacity(0), location: 1)
        ])
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
            with: .radialGradient(gradient, center: center, startRadius: 0, endRadius: radius)
        )
    }
}
