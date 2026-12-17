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
    private var fadeDuration: TimeInterval = 0
    private(set) var effectBounds: CGRect?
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
              opacity: CGFloat, parent: NSWindow, settings: HoverSettings) {
        fadeDuration = settings.fadeOut
        let side = frame.width
        var rect = CGRect(origin: .zero, size: CGSize(width: side * 2, height: side * 2))
        let artwork = image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        let renderer = requested.shaderIndex != nil ? LauncherHoverRenderer.shared : nil
        let texture = artwork.flatMap { renderer?.texture(for: $0) }
        let style: LauncherEffectStyle = requested.shaderIndex != nil && texture == nil ? .magnification : requested
        let current = style == .magnification && magnificationOrigin != nil ? icon.presentation() : nil
        let currentScale = current?.transform.m11 ?? 1
        let currentCenter = current?.position
        fadeEnd?.cancel()
        fadeEnd = nil
        let usesShader = style.shaderIndex != nil
        let spin = style == .rotation
        let zoom = 1 + (style.hoverScale - 1) * settings.intensity
        let rotationDuration = 0.65 / settings.speed
        let zoomDuration = 0.32 / settings.speed
        let margin = ceil(side * (usesShader ? 1.28 : spin ? 0.62 : zoom - 1)) + 9
        let canvas = frame.insetBy(dx: -margin, dy: -margin)
        let radius = ceil(side * (spin ? sqrt(2) * (1 + 0.08 * settings.intensity) : zoom) / 2)
        let lateral = usesShader ? side * 0.91 : radius
        let below = usesShader ? side * 0.79 : radius
        let above = usesShader ? side * 1.07 : radius
        let center = CGPoint(x: max(visible.minX + lateral, min(visible.maxX - lateral, frame.midX)),
                             y: max(visible.minY + below, min(visible.maxY - above, frame.midY + (style == .magnification ? 5 : 0))))
        // Screen-edge padding includes transparent pixels. Anchor the label to the artwork instead.
        if usesShader {
            effectBounds = LauncherLabelPlacement.shaderBounds(artwork: frame, center: center,
                                                               style: style, intensity: settings.intensity)
        } else {
            effectBounds = CGRect(x: center.x - radius, y: center.y - radius,
                                  width: radius * 2, height: radius * 2).union(frame)
        }
        let start = CGPoint(x: frame.midX - canvas.minX, y: frame.midY - canvas.minY)
        let end = CGPoint(x: center.x - canvas.minX, y: center.y - canvas.minY)
        magnificationOrigin = style == .magnification ? start : nil
        panel.setFrame(canvas, display: false)
        panel.alphaValue = opacity
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        icon.removeAllAnimations()
        icon.contents = usesShader ? nil : artwork
        icon.contentsScale = parent.backingScaleFactor
        icon.bounds = CGRect(origin: .zero, size: frame.size)
        icon.position = spin ? start : end
        icon.transform = CATransform3DMakeScale(zoom, zoom, 1)
        CATransaction.commit()
        if let renderer, let texture {
            if animatedArtwork == nil {
                let view = LauncherAnimatedArtwork(renderer: renderer)
                panel.contentView?.addSubview(view)
                animatedArtwork = view
            }
            animatedArtwork?.frame = CGRect(origin: .zero, size: canvas.size)
            animatedArtwork?.start(texture, frame: frame, center: end, style: style, settings: settings)
        } else {
            animatedArtwork?.stop()
        }
        if panel.parent !== parent { parent.addChildWindow(panel, ordered: .above) }
        panel.orderFrontRegardless()
        if usesShader { return }
        if spin {
            let duration = rotationDuration + fadeDuration
            let turnEnd = rotationDuration / duration
            let turns = CAKeyframeAnimation(keyPath: "transform")
            let steps = 48
            var times = [NSNumber]()
            var transforms = [NSValue]()
            for i in 0...steps {
                let fraction = Double(i) / Double(steps)
                let scale = 1 + 0.08 * min(1, fraction * 4) * settings.intensity
                let turn = CATransform3DMakeRotation(-2 * .pi * fraction, 0, 0, 1)
                transforms.append(NSValue(caTransform3D: CATransform3DScale(turn, scale, scale, 1)))
                times.append(NSNumber(value: turnEnd * fraction))
            }
            if fadeDuration > 0 {
                times.append(1)
                transforms.append(NSValue(caTransform3D: CATransform3DIdentity))
            }
            turns.duration = duration
            turns.values = transforms
            turns.keyTimes = times
            icon.add(turns, forKey: "spin")
            if start != end {
                let slide = CAKeyframeAnimation(keyPath: "position")
                slide.values = [start, end, end, start].map { NSValue(point: $0) }
                slide.keyTimes = [0, NSNumber(value: turnEnd * 0.12), NSNumber(value: turnEnd * 0.88), 1]
                slide.duration = duration
                icon.add(slide, forKey: "position")
            }
        } else {
            animate("transform.scale", from: currentScale, to: zoom, duration: zoomDuration)
            animate("position", from: NSValue(point: currentCenter ?? start), to: NSValue(point: end),
                    duration: zoomDuration)
        }
    }

    private func animate(_ key: String, from: Any, to: Any, duration: TimeInterval) {
        let animation = CABasicAnimation(keyPath: key)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.12, 0.23, 1)
        icon.add(animation, forKey: key)
    }

    func fadeOut(completion: @escaping @MainActor () -> Void) {
        let duration = fadeDuration
        guard duration > 0 else { completion(); return }
        if let origin = magnificationOrigin {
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
        effectBounds = nil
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
final class LauncherAnimatedArtwork: MTKView {
    var motion: LauncherHoverMotion?
    private let renderer: LauncherHoverRenderer
    private var artwork: MTLTexture?
    private var sourceFrame = CGRect.zero
    private var pointer = CGPoint.zero
    private var lastDraw: TimeInterval = 0
    var demoPointer = false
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

    func start(_ texture: MTLTexture, frame: CGRect, center: CGPoint, style: LauncherEffectStyle, settings: HoverSettings) {
        artwork = texture
        sourceFrame = frame
        self.center = center
        let now = CACurrentMediaTime()
        if motion?.style == style && motion?.settings == settings {
            motion?.setHovered(true, at: now)
        } else {
            motion = LauncherHoverMotion(style: style, at: now, settings: settings)
            pointer = .zero
            lastDraw = now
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
        let now = CACurrentMediaTime()
        let side = sourceFrame.width
        if !motion.exiting && (motion.style == .magnetic || motion.style == .glass) {
            let mouse = demoPointer
                ? CGPoint(x: sourceFrame.midX + cos(now * 3) * side * 0.42,
                          y: sourceFrame.midY + sin(now * 3) * side * 0.37)
                : NSEvent.mouseLocation
            let follow = 1 - exp(-18 * motion.settings.speed * (now - lastDraw))
            let x = min(1, max(-1, (mouse.x - sourceFrame.midX) * 2 / side))
            let y = min(1, max(-1, (mouse.y - sourceFrame.midY) * 2 / side))
            pointer.x += (x - pointer.x) * follow
            pointer.y += (y - pointer.y) * follow
        }
        lastDraw = now
        let frame = motion.frame(at: now, pointer: pointer)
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
