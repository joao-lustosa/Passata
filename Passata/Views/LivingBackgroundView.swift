import Combine
import SwiftUI

struct LivingBackgroundView: View {
    let phase: Phase
    let motion: BackgroundMotion
    let timerIsRunning: Bool
    let transitionOrigin: CGPoint?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var previousPhase: Phase?
    @State private var isPhaseTransitioning = false
    @State private var phaseTransitionProgress = 0.0
    @State private var drift = 0.0
    @State private var energy = 0.25
    @State private var lowPowerModeEnabled: Bool

    init(phase: Phase, motion: BackgroundMotion, timerIsRunning: Bool, transitionOrigin: CGPoint? = nil) {
        self.phase = phase
        self.motion = motion
        self.timerIsRunning = timerIsRunning
        self.transitionOrigin = transitionOrigin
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
        GeometryReader { _ in
            let colours = PassataPalette.colours(for: phase)
            let oldPhase = previousPhase ?? phase
            let previousColours = PassataPalette.colours(for: oldPhase)
            ZStack {
                TimelineView(.animation(
                    minimumInterval: resolvedMotion.minimumFrameInterval,
                    paused: resolvedMotion == .paused || resolvedMotion == .staticGlows
                )) { timeline in
                    AnimatableCanvas(progress: isPhaseTransitioning ? phaseTransitionProgress : 1) { progress in
                        Canvas { context, canvasSize in
                            context.fill(
                                Path(CGRect(origin: .zero, size: canvasSize)),
                                with: .color(isPhaseTransitioning ? previousColours.background : colours.background)
                            )
                            if isPhaseTransitioning {
                                if reduceMotion {
                                    let fullScreen = Path(CGRect(origin: .zero, size: canvasSize))
                                    context.fill(fullScreen, with: .color(colours.background.opacity(progress)))
                                } else {
                                    let radius = max(canvasSize.width, canvasSize.height) * progress
                                    let origin = transitionOrigin ?? CGPoint(x: canvasSize.width / 2, y: canvasSize.height * 0.88)
                                    let floodRect = CGRect(
                                        x: origin.x - radius,
                                        y: origin.y - radius,
                                        width: radius * 2,
                                        height: radius * 2
                                    )
                                    context.fill(Path(ellipseIn: floodRect), with: .color(colours.background))
                                }
                            }
                            drawGlows(
                                in: &context,
                                size: canvasSize,
                                previousGlow: previousColours.glow,
                                nextGlow: colours.glow,
                                glowBlend: isPhaseTransitioning ? progress : 1,
                                isTransitioning: isPhaseTransitioning,
                                drift: drift,
                                motionScale: resolvedMotion.travelScale
                            )
                        }
                    }
                    .onChange(of: timeline.date) { oldDate, newDate in
                        guard resolvedMotion == .full || resolvedMotion == .gentle else { return }
                        let delta = min(resolvedMotion.minimumFrameInterval, max(0, newDate.timeIntervalSince(oldDate)))
                        let targetEnergy = timerIsRunning ? 1.0 : 0.25
                        energy += (targetEnergy - energy) * min(1, delta * 1.8)
                        drift += delta * energy * resolvedMotion.driftSpeedScale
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
            NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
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
        previousGlow: Color,
        nextGlow: Color,
        glowBlend: Double,
        isTransitioning: Bool,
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

        drawPhaseGlow(
            in: &context,
            center: first,
            radius: 230 * scale,
            previous: previousGlow,
            next: nextGlow,
            blend: glowBlend,
            transitioning: isTransitioning,
            opacity: 0.85
        )
        fillRadialGlow(in: &context, center: shade, radius: 280 * scale, colour: .black, opacity: 0.3)
        drawPhaseGlow(
            in: &context,
            center: third,
            radius: 170 * scale,
            previous: previousGlow,
            next: nextGlow,
            blend: glowBlend,
            transitioning: isTransitioning,
            opacity: 0.9
        )
    }

    private func drawPhaseGlow(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        previous: Color,
        next: Color,
        blend: Double,
        transitioning: Bool,
        opacity: Double
    ) {
        if transitioning {
            fillRadialGlow(in: &context, center: center, radius: radius, colour: previous, opacity: opacity * (1 - blend))
            fillRadialGlow(in: &context, center: center, radius: radius, colour: next, opacity: opacity * blend)
        } else {
            fillRadialGlow(in: &context, center: center, radius: radius, colour: next, opacity: opacity)
        }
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

private struct AnimatableCanvas<Content: View>: View, Animatable {
    var progress: Double
    let content: (Double) -> Content

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    init(progress: Double, @ViewBuilder content: @escaping (Double) -> Content) {
        self.progress = progress
        self.content = content
    }

    var body: some View {
        content(progress)
    }
}
