import AppKit
import QuartzCore

/// The original panel remains the only click target. A transparent, mouse-ignoring
/// panel lets the icon extend over its neighbours without moving their hit areas.
@MainActor
final class LauncherHoverPreview {
    private let panel: NSPanel
    private let icon = CALayer()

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

    func show(image: NSImage, frame: CGRect, visible: CGRect, style: LauncherEffectStyle,
              opacity: CGFloat, parent: NSWindow, rotationDuration: TimeInterval) {
        let side = frame.width
        let margin = ceil(side * (sqrt(2) - 1)) + 3
        let canvas = frame.insetBy(dx: -margin, dy: -margin)
        let radius = ceil(side * (style == .rotation ? sqrt(2) : style.hoverScale) / 2)
        let center = CGPoint(x: max(visible.minX + radius, min(visible.maxX - radius, frame.midX)),
                             y: max(visible.minY + radius, min(visible.maxY - radius, frame.midY + (style == .magnification ? 5 : 0))))
        let start = CGPoint(x: frame.midX - canvas.minX, y: frame.midY - canvas.minY)
        let end = CGPoint(x: center.x - canvas.minX, y: center.y - canvas.minY)
        panel.setFrame(canvas, display: false)
        panel.alphaValue = opacity
        var rect = CGRect(origin: .zero, size: CGSize(width: side * 2, height: side * 2))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        icon.removeAllAnimations()
        icon.contents = image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        icon.contentsScale = parent.backingScaleFactor
        icon.bounds = CGRect(origin: .zero, size: frame.size)
        icon.position = end
        icon.transform = CATransform3DMakeScale(style.hoverScale, style.hoverScale, 1)
        CATransaction.commit()
        if panel.parent !== parent { parent.addChildWindow(panel, ordered: .above) }
        panel.orderFrontRegardless()
        let spin = style == .rotation
        let motion = CABasicAnimation(keyPath: spin ? "transform.rotation.z" : "transform.scale")
        motion.fromValue = spin ? 0.0 : 1.0
        motion.toValue = spin ? -2.0 * Double.pi : Double(style.hoverScale)
        motion.duration = spin ? rotationDuration : 0.18
        motion.timingFunction = CAMediaTimingFunction(name: spin ? .linear : .easeInEaseOut)
        icon.add(motion, forKey: "hover")
        if start != end {
            let slide = CABasicAnimation(keyPath: "position")
            slide.fromValue = NSValue(point: start)
            slide.toValue = NSValue(point: end)
            slide.duration = spin ? 0.09 : motion.duration
            slide.timingFunction = CAMediaTimingFunction(name: .easeOut)
            icon.add(slide, forKey: "slide")
        }
    }

    func hide() {
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        icon.removeAllAnimations()
        icon.contents = nil
    }
}
