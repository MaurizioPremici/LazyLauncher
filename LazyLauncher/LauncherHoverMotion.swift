import Foundation

/// Motion and drawing use a 100-point icon, scaled to the current launcher size.
struct LauncherHoverMotion {
    static let fadeDuration: TimeInterval = 0.42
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
    }

    init(style: LauncherEffectStyle, at now: TimeInterval) {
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
        let duration = exiting ? Self.fadeDuration : 0.09
        let t = min(1, max(0, (now - transition) / duration))
        let eased = t * t * (3 - 2 * t)
        return initial + ((exiting ? 0 : 1) - initial) * eased
    }

    func frame(at now: TimeInterval) -> Frame {
        let t = CGFloat(now - start)
        let amount = intensity(at: now)
        if style == .splash {
            let phase = t * 2 * .pi / 1.12
            let swell = -cos(phase)
            return Frame(time: t, intensity: amount,
                         offset: CGPoint(x: -6 * sin(phase) * amount, y: (6 + 7 * swell) * amount),
                         angle: 0.16 * sin(phase + 0.3) * amount,
                         scale: 1 + (0.045 + 0.025 * swell) * amount)
        }
        let lift = sin(11 * t + 0.6 * sin(7 * t))
        let flicker = sin(18 * t) + 0.45 * sin(29 * t)
        return Frame(time: t, intensity: amount,
                     offset: CGPoint(x: flicker * 2.4 * amount, y: (10 + 5.5 * lift) * amount),
                     angle: -0.055 * flicker * amount,
                     scale: 1 + (0.055 + 0.025 * lift) * amount)
    }
}
