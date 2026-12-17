import AppKit
import QuartzCore
import MetalKit

/// The original panel remains the only click target. A transparent, mouse-ignoring
/// panel lets the icon extend over its neighbours without moving their hit areas.
@MainActor
final class LauncherHoverPreview {
    private let panel: NSPanel
    private let icon = CALayer()
    private var animatedArtwork: LauncherAnimatedArtwork?
    private var fadeEnd: Task<Void, Never>?
    private var magnificationOrigin: CGPoint?
    var hasExitAnimation: Bool { animatedArtwork?.motion != nil || magnificationOrigin != nil }

    init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        let view = NSView()
        view.wantsLayer = true
        panel.contentView = view
        icon.contentsGravity = .resizeAspect
        icon.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        view.layer?.addSublayer(icon)
    }

    func show(image: NSImage, frame: CGRect, visible: CGRect, style requested: LauncherEffectStyle,
              opacity: CGFloat, parent: NSWindow, rotationDuration: TimeInterval) {
        let side = frame.width
        var rect = CGRect(origin: .zero, size: CGSize(width: side * 2, height: side * 2))
        let artwork = image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        let renderer = requested.usesParticles ? LauncherHoverRenderer.shared : nil
        let texture = artwork.flatMap { renderer?.texture(for: $0) }
        let style: LauncherEffectStyle = requested.usesParticles && texture == nil ? .magnification : requested
        let current = style == .magnification && magnificationOrigin != nil ? icon.presentation() : nil
        let currentScale = current?.transform.m11 ?? 1
        let currentCenter = current?.position
        fadeEnd?.cancel()
        fadeEnd = nil
        let margin = ceil(side * (style.usesParticles ? 1 : style == .rotation ? sqrt(2) - 1 : 0.73)) + 3
        let canvas = frame.insetBy(dx: -margin, dy: -margin)
        let radius = ceil(side * (style == .rotation ? sqrt(2) : style.hoverScale) / 2)
        let lateral = style.usesParticles ? side * 0.76 : radius
        let below = style.usesParticles ? side * 0.63 : radius
        let above = style.usesParticles ? side * 0.97 : radius
        let center = CGPoint(x: max(visible.minX + lateral, min(visible.maxX - lateral, frame.midX)),
                             y: max(visible.minY + below, min(visible.maxY - above, frame.midY + (style == .magnification ? 5 : 0))))
        let start = CGPoint(x: frame.midX - canvas.minX, y: frame.midY - canvas.minY)
        let end = CGPoint(x: center.x - canvas.minX, y: center.y - canvas.minY)
        magnificationOrigin = style == .magnification ? start : nil
        panel.setFrame(canvas, display: false)
        panel.alphaValue = opacity
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        icon.removeAllAnimations()
        icon.contents = style.usesParticles ? nil : artwork
        icon.contentsScale = parent.backingScaleFactor
        icon.bounds = CGRect(origin: .zero, size: frame.size)
        icon.position = end
        icon.transform = CATransform3DMakeScale(style.hoverScale, style.hoverScale, 1)
        CATransaction.commit()
        if let renderer, let texture {
            if animatedArtwork == nil {
                let view = LauncherAnimatedArtwork(renderer: renderer)
                panel.contentView?.addSubview(view)
                animatedArtwork = view
            }
            animatedArtwork?.frame = CGRect(origin: .zero, size: canvas.size)
            animatedArtwork?.start(texture, side: side, center: end, style: style)
        } else {
            animatedArtwork?.stop()
        }
        if panel.parent !== parent { parent.addChildWindow(panel, ordered: .above) }
        panel.orderFrontRegardless()
        if style.usesParticles { return }
        let spin = style == .rotation
        animate(spin ? "transform.rotation.z" : "transform.scale", from: spin ? 0 : currentScale,
                to: spin ? -2 * CGFloat.pi : style.hoverScale,
                duration: spin ? rotationDuration : 0.32, linear: spin)
        animate("position", from: NSValue(point: currentCenter ?? start), to: NSValue(point: end),
                duration: spin ? 0.09 : 0.32)
    }

    private func animate(_ key: String, from: Any, to: Any, duration: TimeInterval, linear: Bool = false) {
        let animation = CABasicAnimation(keyPath: key)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = duration
        animation.timingFunction = linear ? CAMediaTimingFunction(name: .linear)
            : CAMediaTimingFunction(controlPoints: 0.25, 0.12, 0.23, 1)
        icon.add(animation, forKey: key)
    }

    func fadeOut(completion: @escaping @MainActor () -> Void) {
        let duration: TimeInterval
        if let origin = magnificationOrigin {
            duration = 0.30
            let current = icon.presentation()
            let scale = current?.transform.m11 ?? 1
            let position = current?.position ?? origin
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            icon.transform = CATransform3DIdentity
            icon.position = origin
            animate("transform.scale", from: scale, to: 1, duration: duration)
            animate("position", from: NSValue(point: position), to: NSValue(point: origin), duration: duration)
            CATransaction.commit()
        } else {
            duration = LauncherHoverMotion.fadeDuration
            animatedArtwork?.motion?.setHovered(false, at: CACurrentMediaTime())
        }
        fadeEnd?.cancel()
        fadeEnd = Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration))
            guard !Task.isCancelled else { return }
            completion()
        }
    }

    func hide() {
        fadeEnd?.cancel()
        fadeEnd = nil
        magnificationOrigin = nil
        animatedArtwork?.stop()
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        icon.removeAllAnimations()
        icon.contents = nil
    }
}

@MainActor
private final class LauncherAnimatedArtwork: MTKView {
    var motion: LauncherHoverMotion?
    private let renderer: LauncherHoverRenderer
    private var artwork: MTLTexture?
    private var side: CGFloat = 0
    private var center = CGPoint.zero
    override var isOpaque: Bool { false }

    init(renderer: LauncherHoverRenderer) {
        self.renderer = renderer
        super.init(frame: .zero, device: renderer.device)
        colorPixelFormat = .bgra8Unorm
        colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        clearColor = MTLClearColorMake(0, 0, 0, 0)
        layer?.isOpaque = false
        preferredFramesPerSecond = 60
        isPaused = true
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func start(_ texture: MTLTexture, side: CGFloat, center: CGPoint, style: LauncherEffectStyle) {
        artwork = texture
        self.side = side
        self.center = center
        let now = CACurrentMediaTime()
        if motion?.style == style {
            motion?.setHovered(true, at: now)
        } else {
            motion = LauncherHoverMotion(style: style, at: now)
        }
        isHidden = false
        isPaused = false
        draw()
    }

    func stop() {
        isPaused = true
        isHidden = true
        motion = nil
        artwork = nil
        releaseDrawables()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let motion, let artwork, bounds.width > 0, let drawable = currentDrawable else { return }
        let frame = motion.frame(at: CACurrentMediaTime())
        let pixels = CGFloat(drawable.texture.width) / bounds.width
        let origin = CGPoint(x: bounds.midX + (center.x - bounds.midX) * frame.intensity,
                             y: bounds.midY - (center.y - bounds.midY) * frame.intensity)
        let pixelCenter = CGPoint(x: origin.x * pixels, y: origin.y * pixels)
        guard let commands = renderer.draw(artwork, into: drawable.texture, center: pixelCenter,
                                           side: side * pixels, style: motion.style, frame: frame) else { return }
        commands.present(drawable)
        commands.commit()
    }
}
