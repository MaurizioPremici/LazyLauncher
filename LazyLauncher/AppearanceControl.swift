import AppKit

/// One scope per menu opening. Changing the scope alone never writes a setting.
@MainActor
final class AppearanceControl: NSView {
    static let width: CGFloat = 324
    private let selector = NSSegmentedControl(labels: ["This icon", "All icons"],
                                              trackingMode: .selectOne, target: nil, action: nil)
    private let sizeValue = NSTextField(labelWithString: "")
    private let opacityValue = NSTextField(labelWithString: "")
    private let onSize: @MainActor (LauncherSize, IconScope) -> Void
    private let onOpacity: @MainActor (Double, IconScope) -> Void
    private let onEffect: @MainActor (LauncherEffectStyle, IconScope) -> Void
    var scope: IconScope { selector.selectedSegment == 1 ? .allIcons : .thisIcon }

    init(size: LauncherSize, opacity: Double, effect: LauncherEffectStyle,
         onSize: @escaping @MainActor (LauncherSize, IconScope) -> Void,
         onOpacity: @escaping @MainActor (Double, IconScope) -> Void,
         onEffect: @escaping @MainActor (LauncherEffectStyle, IconScope) -> Void) {
        self.onSize = onSize
        self.onOpacity = onOpacity
        self.onEffect = onEffect
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 184))
        let label = NSTextField(labelWithString: "Apply to")
        label.frame = NSRect(x: 14, y: 156, width: 64, height: 18)
        addSubview(label)
        selector.frame = NSRect(x: 79, y: 152, width: 233, height: 25)
        selector.segmentDistribution = .fillEqually
        selector.selectedSegment = 0
        selector.setAccessibilityLabel("Apply size, opacity and effects to")
        selector.setToolTip("Only this icon on all displays", forSegment: 0)
        selector.setToolTip("Every icon in every profile", forSegment: 1)
        addSubview(selector)

        sizeValue.stringValue = size.title
        row("Size", y: 118, value: size.points, min: Double(LauncherSize.minimum),
            max: Double(LauncherSize.maximum), amount: sizeValue, action: #selector(sizeChanged(_:)))
        let percent = (LauncherRecord.clampedOpacity(opacity) * 100).rounded()
        opacityValue.stringValue = "\(Int(percent))%"
        row("Opacity", y: 88, value: percent, min: LauncherRecord.minimumOpacity * 100,
            max: 100, amount: opacityValue, action: #selector(opacityChanged(_:)))

        let heading = NSTextField(labelWithString: "Hover effect")
        heading.frame = NSRect(x: 14, y: 61, width: 220, height: 18)
        heading.font = .systemFont(ofSize: 12, weight: .semibold)
        heading.textColor = .secondaryLabelColor
        addSubview(heading)
        for (index, style) in LauncherEffectStyle.allCases.enumerated() {
            let button = HoverEffectButton(style: style, selected: style == effect)
            button.frame = NSRect(x: 13 + 60 * index, y: 5, width: 58, height: 51)
            button.target = self
            button.action = #selector(effectChanged(_:))
            addSubview(button)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func row(_ title: String, y: CGFloat, value: Double, min: Double, max: Double,
                     amount: NSTextField, action: Selector) {
        let label = NSTextField(labelWithString: title)
        label.frame = NSRect(x: 14, y: y + 3, width: 60, height: 18)
        addSubview(label)
        let slider = NSSlider(value: value, minValue: min, maxValue: max, target: self, action: action)
        slider.setAccessibilityLabel(title)
        slider.isContinuous = true
        slider.frame = NSRect(x: 80, y: y, width: 174, height: 24)
        addSubview(slider)
        amount.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        amount.alignment = .right
        amount.frame = NSRect(x: 256, y: y + 3, width: 54, height: 18)
        addSubview(amount)
    }

    @objc private func sizeChanged(_ slider: NSSlider) {
        let size = LauncherSize(points: Int(slider.doubleValue.rounded()))
        sizeValue.stringValue = size.title
        onSize(size, scope)
    }

    @objc private func opacityChanged(_ slider: NSSlider) {
        let percent = Int(slider.doubleValue.rounded())
        opacityValue.stringValue = "\(percent)%"
        onOpacity(Double(percent) / 100, scope)
    }

    @objc private func effectChanged(_ button: HoverEffectButton) {
        onEffect(button.style, scope)
        enclosingMenuItem?.menu?.cancelTracking()
    }
}

@MainActor
private final class HoverEffectButton: NSButton {
    let style: LauncherEffectStyle
    private let selected: Bool
    private var hovered = false

    init(style: LauncherEffectStyle, selected: Bool) {
        self.style = style
        self.selected = selected
        super.init(frame: .zero)
        title = style == .magnification ? "Magnify" : style == .rotation ? "Rotate" : style.title
        image = NSImage(systemSymbolName: style.symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 16, weight: .medium))
        imagePosition = .imageAbove
        font = .systemFont(ofSize: 11, weight: .medium)
        isBordered = false
        setAccessibilityLabel(style.title)
        setAccessibilityValue(selected ? "Selected" : "")
        toolTip = style.title
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeAlways, .mouseEnteredAndExited],
                                      owner: self))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        if selected {
            NSColor.controlAccentColor.withAlphaComponent(0.20).setFill()
            shape.fill()
            NSColor.controlAccentColor.setStroke()
            shape.stroke()
        } else {
            NSColor.labelColor.withAlphaComponent(hovered ? 0.14 : 0.055).setFill()
            shape.fill()
        }
        super.draw(dirtyRect)
    }
}

enum LauncherMenuPlacement {
    // NSMenu expects the top-left corner in screen coordinates. Centre the
    // controls next to the icon while leaving room for the menu's shadow.
    static func origin(for menu: CGSize, icon: CGRect, screen: CGRect) -> CGPoint {
        let inset = screen.insetBy(dx: 12, dy: 12)
        let x = icon.midX > screen.midX ? icon.minX - menu.width - 8 : icon.maxX + 8
        let top = icon.midY + menu.height / 2
        return CGPoint(x: max(inset.minX, min(inset.maxX - menu.width, x)).rounded(),
                       y: min(inset.maxY, max(inset.minY + menu.height, top)).rounded())
    }
}
