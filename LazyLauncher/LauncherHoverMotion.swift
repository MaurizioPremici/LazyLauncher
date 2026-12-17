import Foundation

/// Motion and drawing use a 100-point icon, scaled to the current launcher size.
struct LauncherHoverMotion {
    let settings: HoverSettings
    let style: LauncherEffectStyle
    private let start: TimeInterval
    private var transition: TimeInterval
    private var initial: CGFloat = 0.12
    private(set) var exiting = false

    struct Frame {
        let time: CGFloat
        let intensity: CGFloat
        let offset: CGPoint
        let angle: CGFloat
        let scale: CGFloat
        let strength: CGFloat
        let exitProgress: CGFloat
        let pointer: CGPoint
    }

    init(style: LauncherEffectStyle, at now: TimeInterval, settings: HoverSettings = HoverSettings()) {
        self.settings = settings
        self.style = style
        start = now
        transition = now
    }

    mutating func setHovered(_ hovered: Bool, at now: TimeInterval) {
        guard hovered == exiting else { return }
        // Reverse a partial fade from the exact current intensity. Keep the
        // clock running so particles never jump back to their starting points.
        initial = intensity(at: now)
        transition = now
        exiting = !hovered
    }

    private func intensity(at now: TimeInterval) -> CGFloat {
        let duration = exiting ? settings.fadeOut : 0.09 / settings.speed
        guard duration > 0 else { return 0 }
        let t = min(1, max(0, (now - transition) / duration))
        let eased = t * t * (3 - 2 * t)
        return initial + ((exiting ? 0 : 1) - initial) * eased
    }

    func frame(at now: TimeInterval, pointer: CGPoint = .zero) -> Frame {
        let t = CGFloat(now - start) * settings.speed
        let amount = intensity(at: now)
        let strength = amount * settings.intensity
        let exit = exiting ? min(1, max(0, (now - transition) / max(settings.fadeOut, 0.001))) : 0
        func pose(_ x: CGFloat, _ y: CGFloat, _ roll: CGFloat, _ zoom: CGFloat) -> Frame {
            Frame(time: t, intensity: amount, offset: CGPoint(x: x * strength, y: y * strength),
                  angle: roll * strength, scale: max(0.25, 1 + zoom * strength),
                  strength: strength, exitProgress: exit, pointer: pointer)
        }
        switch style {
        case .splash:
            let phase = t * 2 * .pi / 1.12
            let swell = -cos(phase)
            return pose(-6 * sin(phase), 6 + 7 * swell, 0.16 * sin(phase + 0.3), 0.045 + 0.025 * swell)
        case .fire:
            let lift = sin(11 * t + 0.6 * sin(7 * t))
            let flicker = sin(18 * t) + 0.45 * sin(29 * t)
            return pose(flicker * 2.4, 10 + 5.5 * lift, -0.055 * flicker, 0.055 + 0.025 * lift)
        case .electric:
            let pulse = pow(0.5 + 0.5 * cos(13 * t), 3)
            return pose(3 * pulse * sin(53 * t), 3 + pulse * sin(38 * t) * 2, 0.05 * pulse * sin(43 * t), 0.04)
        case .freeze:
            let chill = sin(32 * t) * exp(-2 * t)
            return pose(chill * 3, 3 + 2 * sin(3 * t), chill * 0.04, 0.05 + 0.016 * cos(t * 3))
        case .smoke:
            return pose(5 * sin(t * 2.6), 8 - 7 * cos(t * 3.2), 0.09 * sin(t * 2.8), 0.025)
        case .vortex:
            let pull = pow(0.5 - 0.5 * cos(t * 4.3), 2)
            return pose(6 * sin(4 * t), 6 * cos(4 * t), -1.02 * pull, 0.065 - 0.54 * pull)
        case .liquid:
            return pose(3 * sin(6 * t), 4 + 3 * cos(7 * t), 0.08 * sin(5 * t), 0.05)
        case .stardust:
            return pose(6 * sin(t * 3), 8 + 5 * sin(t * 6), 0.11 * sin(t * 3.5), 0.065)
        case .magnetic:
            return pose(10 * pointer.x, 4 + 10 * pointer.y, -0.045 * pointer.x, 0.12)
        case .bounce:
            let phase = (t / 0.88).truncatingRemainder(dividingBy: 1)
            let air = min(1, phase / 0.8)
            let leap = 4 * air * (1 - air)
            let squash = sin(.pi * max(0, (phase - 0.8) * 5))
            return pose(0, 27 * leap - 7 * squash, 0.06 * sin(air * 2 * .pi), 0.035 * leap)
        case .galaxy:
            return pose(3 * cos(t * 2), 4 + 4 * sin(t * 2), 0.08 * sin(t * 2.4), 0.035)
        case .glass:
            return pose(4 * pointer.x, 5 + 4 * pointer.y, 0.055 * sin(t * 2.3), 0.085)
        case .glitch:
            let kick = pow(max(0, cos(t * 8)), 5)
            return pose(5 * sin(51 * t) * kick, 2 * kick, 0.02 * kick, 0.02)
        case .butterfly:
            return pose(4 * sin(4.5 * t), 7 + 4 * sin(6 * t), 0.1 * sin(4 * t), 0.025)
        case .off, .random, .magnification, .rotation:
            return pose(0, 0, 0, 0)
        }
    }
}
