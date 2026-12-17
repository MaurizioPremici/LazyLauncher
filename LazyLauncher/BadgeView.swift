import AppKit

@MainActor
final class BadgeView: NSView {
    private var value: String?
    private var text = NSAttributedString()

    func setValue(_ newValue: String?, side: CGFloat) {
        value = newValue
        isHidden = newValue == nil
        guard let newValue else { return }
        let dot = newValue == "•"
        let minimumHeight = min(15, max(11, (side * 0.42).rounded()))
        let height = max(minimumHeight, min(25, (side * 0.32).rounded())) * (dot ? 0.62 : 1)
        let font = NSFont.monospacedDigitSystemFont(ofSize: max(8, (height * 0.59).rounded()), weight: .bold)
        text = NSAttributedString(string: dot ? "" : newValue, attributes: [.font: font, .foregroundColor: NSColor.white])
        let width = min(side, max(height, ceil(text.size().width + height * 0.48)))
        frame = NSRect(x: side - width, y: side - height, width: width, height: height)
        setAccessibilityLabel(dot ? "New notification" : "\(newValue) notifications")
        needsDisplay = true
    }

    func resize(side: CGFloat) { setValue(value, side: side) }

    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75),
                                xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        NSGradient(starting: NSColor(srgbRed: 1, green: 0.30, blue: 0.33, alpha: 1),
                   ending: NSColor(srgbRed: 0.86, green: 0.04, blue: 0.17, alpha: 1))?.draw(in: path, angle: -90)
        NSColor.white.withAlphaComponent(0.90).setStroke()
        path.lineWidth = 1.15
        path.stroke()
        text.draw(at: CGPoint(x: (bounds.midX - text.size().width / 2).rounded(),
                              y: (bounds.midY - text.size().height / 2).rounded()))
    }
}
