import AppKit
import QuartzCore

enum LauncherLabelPlacement {
    /// Approximate the visible reach in points for a 100-point icon, like LauncherHoverMotion.
    /// Use a stable envelope so the name doesn't chase individual animation frames.
    static func shaderBounds(artwork: CGRect, center: CGPoint, style: LauncherEffectStyle, intensity: CGFloat) -> CGRect {
        let reach: (left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat)
        let motion = intensity
        let spread = min(1, intensity)
        // Sparks and flames can reach full size before the icon reaches full motion.
        let particles = min(1, 2 * intensity)
        switch style {
        case .glitch:   reach = (9 * motion, 24 * motion, 5 * motion, 2 * motion)
        case .bounce:   reach = (8 * motion, 8 * motion, 32 * motion, 4 * motion)
        case .magnetic: reach = (19 * motion, 19 * motion, 21 * motion, 12 * motion)
        case .glass:    reach = (16 * motion, 16 * motion, 20 * motion, 10 * motion)
        case .liquid:   reach = (20 * motion, 18 * motion, 21 * motion, 15 * motion)
        case .smoke:    reach = (23 * spread, 27 * spread, 23 * motion, 5 * motion)
        case .vortex:
            let radius = min(22, 24 * motion)
            reach = (radius, radius, radius, radius)
        case .fire:
            reach = (18 * particles, 19 * particles, max(32 * particles, 23 * motion), 4 * motion)
        case .splash:   reach = (28 * particles, 37 * particles, 22 * motion, 7 * motion)
        case .electric: reach = (31 * particles, 32 * particles, 35 * particles, 27 * particles)
        case .freeze:   reach = (27 * particles, 25 * particles, 28 * particles, 23 * particles)
        case .stardust:
            let radius = min(38, 52 * motion)
            reach = (radius, radius, radius, radius)
        case .galaxy:   reach = (29 * particles, 31 * particles, 14 * motion, 5 * motion)
        case .butterfly:
            reach = (46 * spread + 11 * motion, 37 * spread + 10 * motion,
                     40 * spread + 18 * motion, 4 * motion)
        case .off, .random, .rotation, .magnification: return artwork
        }
        let unit = artwork.width / 100
        return CGRect(x: center.x - unit * (50 + reach.left), y: center.y - unit * (50 + reach.bottom),
                      width: unit * (100 + reach.left + reach.right), height: unit * (100 + reach.top + reach.bottom))
            .union(artwork)
    }

    /// Place the name perpendicular to the bar, beyond both the icons and
    /// their animated footprint. Prefer the side facing into the display.
    static func frame(size: CGSize, icon: CGRect, bar: CGRect, effects: CGRect, screen: CGRect) -> CGRect {
        let area = screen.insetBy(dx: 5, dy: 5)
        let width = min(size.width, area.width), height = min(size.height, area.height)
        // Allow for the glass rim only at the bar, not around an enlarged icon.
        let safe = bar.union(icon).insetBy(dx: -8, dy: -8).union(effects.insetBy(dx: -4, dy: -4))
        let x = min(area.maxX - width, max(area.minX, (icon.midX - width / 2).rounded()))
        let y = min(area.maxY - height, max(area.minY, (icon.midY - height / 2).rounded()))
        let above = CGRect(x: x, y: ceil(safe.maxY), width: width, height: height)
        let below = CGRect(x: x, y: floor(safe.minY - height), width: width, height: height)
        let left = CGRect(x: floor(safe.minX - width), y: y, width: width, height: height)
        let right = CGRect(x: ceil(safe.maxX), y: y, width: width, height: height)
        let sides = icon.midX > area.midX ? [left, right] : [right, left]
        let ends = icon.midY > area.midY ? [below, above] : [above, below]
        let choices = bar.height > bar.width ? sides + ends : ends + sides
        return choices.first(where: area.contains) ?? .zero
    }
}

/// One shared, non-interactive panel. No animation layer or hit target is
/// resized, even when moving rapidly between icons with different effects.
@MainActor
final class LauncherNameLabel {
    static let shared = LauncherNameLabel()
    private let panel: NSPanel
    private let label = NSTextField(labelWithString: "")
    private weak var owner: NSView?

    private init() {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.hasShadow = true
        panel.animationBehavior = .none
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]

        let body = NSView()
        body.wantsLayer = true
        body.layer?.backgroundColor = NSColor(srgbRed: 0.095, green: 0.10, blue: 0.13, alpha: 0.82).cgColor
        body.layer?.cornerRadius = 11
        body.layer?.cornerCurve = .continuous
        body.layer?.borderWidth = 1
        body.layer?.borderColor = NSColor.white.withAlphaComponent(0.20).cgColor
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = NSColor.white.withAlphaComponent(0.75)
        label.alignment = .center
        label.lineBreakMode = .byTruncatingMiddle
        label.maximumNumberOfLines = 1
        body.addSubview(label)
        panel.contentView = body
    }

    func show(_ title: String, for view: NSView, bar: CGRect, effects: CGRect, screen: CGRect) {
        guard let icon = view.window?.frame else { return }
        owner = view
        label.stringValue = title
        let textSize = label.intrinsicContentSize
        let size = CGSize(width: min(320, ceil(textSize.width) + 22), height: ceil(textSize.height) + 12)
        let frame = LauncherLabelPlacement.frame(size: size, icon: icon, bar: bar, effects: effects, screen: screen)
        guard !frame.isEmpty else { hide(for: view); return }
        panel.setFrame(frame, display: false)
        label.frame = CGRect(x: 8, y: 6, width: frame.width - 16, height: frame.height - 12)
        panel.invalidateShadow()
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.toValue = 1
            fade.duration = 0.09
            panel.contentView?.layer?.add(fade, forKey: "appear")
        }
        panel.orderFrontRegardless()
    }

    func hide(for view: NSView) {
        guard owner === view else { return }
        owner = nil
        panel.orderOut(nil)
    }
}
