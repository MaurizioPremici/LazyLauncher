import AppKit
import QuartzCore

extension LauncherEffectStyle {
    var tint: NSColor {
        switch self {
        case .off: return .secondaryLabelColor
        case .magnification, .splash: return .systemBlue
        case .rotation, .stardust: return .systemYellow
        case .magnetic, .glitch: return .systemPink
        case .random, .vortex: return .systemPurple
        case .bounce: return .systemGreen
        case .liquid: return .systemTeal
        case .fire: return .systemOrange
        case .electric, .freeze, .glass: return .systemCyan
        case .smoke: return .systemGray
        case .galaxy: return .systemIndigo
        case .butterfly: return .systemMint
        }
    }
}

/// A single preview shares the launcher renderer. It never writes preferences
/// or starts a second interactive launcher window.
@MainActor
final class EffectSample: NSView {
    private let icon = CALayer()
    private let artwork: CGImage?
    private var animated: LauncherAnimatedArtwork?
    private var finishTask: Task<Void, Never>?
    private let side: CGFloat = 40
    var tint: NSColor = .systemBlue { didSet { needsDisplay = true } }

    init(image: NSImage?) {
        var proposed = CGRect(x: 0, y: 0, width: 168, height: 168)
        artwork = image?.cgImage(forProposedRect: &proposed, context: nil, hints: nil)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 13
        layer?.masksToBounds = true
        icon.contents = artwork
        icon.contentsGravity = .resizeAspect
        icon.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer?.addSublayer(icon)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        icon.bounds = CGRect(origin: .zero, size: iconFrame.size)
        icon.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
        animated?.frame = bounds
    }

    private var iconFrame: CGRect {
        CGRect(x: bounds.midX-side/2, y: bounds.midY-side/2, width: side, height: side)
    }

    override func draw(_ dirtyRect: NSRect) {
        let deep = NSColor(srgbRed: 0.065, green: 0.085, blue: 0.14, alpha: 1)
        let glow = tint.blended(withFraction: 0.57, of: deep) ?? deep
        NSGradient(starting: glow, ending: deep)?.draw(in: bounds, relativeCenterPosition: .zero)
        NSColor.white.withAlphaComponent(0.13).setStroke()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 13, yRadius: 13).stroke()
    }

    func play(_ style: LauncherEffectStyle, settings: HoverSettings) {
        stop()
        tint = style.tint
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              style != .off, let artwork else { return }
        if style.shaderIndex != nil, let renderer = LauncherHoverRenderer.shared,
           let texture = renderer.texture(for: artwork) {
            if animated == nil {
                let view = LauncherAnimatedArtwork(renderer: renderer)
                view.demoPointer = true
                addSubview(view)
                animated = view
            }
            animated?.frame = bounds
            animated?.start(texture, frame: iconFrame, center: CGPoint(x: bounds.midX, y: bounds.midY),
                            style: style, settings: settings)
            setIconHidden(true)
            return
        }
        let spin = style == .rotation
        let animation = CABasicAnimation(keyPath: spin ? "transform.rotation.z" : "transform.scale")
        animation.fromValue = spin ? 0 : 1
        animation.toValue = spin ? -2.0 * Double.pi : 1 + (LauncherEffectStyle.magnification.hoverScale - 1) * settings.intensity
        animation.duration = (spin ? 0.65 : 0.32) / settings.speed
        animation.timingFunction = CAMediaTimingFunction(name: spin ? .linear : .easeInEaseOut)
        animation.isRemovedOnCompletion = false
        animation.fillMode = .forwards
        icon.add(animation, forKey: "sample")
    }

    func finish(duration: TimeInterval, tint: NSColor) {
        self.tint = tint
        guard duration > 0 else { stop(); return }
        if !icon.isHidden, let pose = icon.presentation()?.transform {
            icon.removeAllAnimations()
            let settle = CABasicAnimation(keyPath: "transform")
            settle.fromValue = NSValue(caTransform3D: pose)
            settle.toValue = NSValue(caTransform3D: CATransform3DIdentity)
            settle.duration = duration
            settle.timingFunction = CAMediaTimingFunction(name: .easeOut)
            icon.add(settle, forKey: "settle")
        }
        animated?.motion?.setHovered(false, at: CACurrentMediaTime())
        finishTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    func stop() {
        finishTask?.cancel()
        finishTask = nil
        animated?.stop()
        icon.removeAllAnimations()
        setIconHidden(false)
    }

    private func setIconHidden(_ hidden: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        icon.isHidden = hidden
        CATransaction.commit()
    }
}
