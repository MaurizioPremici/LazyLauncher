import AppKit

/// One scope per menu opening. Changing the scope alone never writes a setting.
@MainActor
final class AppearanceControl: NSView {
    static let width: CGFloat = 410
    private let selector = NSSegmentedControl(labels: ["All icons", "This icon"],
                                              trackingMode: .selectOne, target: nil, action: nil)
    private let sizeValue = NSTextField(labelWithString: "")
    private let opacityValue = NSTextField(labelWithString: "")
    private let onSize: @MainActor (LauncherSize, IconScope) -> Void
    private let onOpacity: @MainActor (Double, IconScope) -> Void
    private let onEffect: @MainActor (LauncherEffectStyle, IconScope) -> Void
    private let onAdjustment: @MainActor (EffectParameter, Double, IconScope) -> Void
    private var values: [EffectParameter: NSTextField] = [:]
    private let sample: EffectSample
    private var sampleSettings: HoverSettings
    private let activeStyle: LauncherEffectStyle
    private var previewTimer: Timer?
    private var previewButton: HoverEffectButton?
    private let caption = NSTextField(labelWithString: "")
    var scope: IconScope { selector.selectedSegment == 1 ? .thisIcon : .allIcons }

    init(size: LauncherSize, opacity: Double, effect: LauncherEffectStyle,
         settings: HoverSettings = HoverSettings(), image: NSImage? = nil,
         onAdjustment: @escaping @MainActor (EffectParameter, Double, IconScope) -> Void = { _, _, _ in },
         onSize: @escaping @MainActor (LauncherSize, IconScope) -> Void,
         onOpacity: @escaping @MainActor (Double, IconScope) -> Void,
         onEffect: @escaping @MainActor (LauncherEffectStyle, IconScope) -> Void) {
        sample = EffectSample(image: image)
        sampleSettings = settings
        activeStyle = effect
        self.onSize = onSize
        self.onAdjustment = onAdjustment
        self.onOpacity = onOpacity
        self.onEffect = onEffect
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 378))
        sample.frame = NSRect(x: 287, y: 282, width: 108, height: 89)
        sample.tint = effect.tint
        addSubview(sample)
        let label = NSTextField(labelWithString: "Apply to")
        label.frame = NSRect(x: 14, y: 350, width: 64, height: 18)
        addSubview(label)
        selector.frame = NSRect(x: 80, y: 346, width: 191, height: 25)
        selector.segmentDistribution = .fillEqually
        selector.selectedSegment = 0
        selector.setAccessibilityLabel("Apply size, opacity and effects to")
        selector.setToolTip("Every icon in every profile", forSegment: 0)
        selector.setToolTip("Only this icon on all displays", forSegment: 1)
        addSubview(selector)

        sizeValue.stringValue = size.title
        row("Size", y: 315, value: size.points, min: Double(LauncherSize.minimum),
            max: Double(LauncherSize.maximum), amount: sizeValue, action: #selector(sizeChanged(_:)))
        let percent = (LauncherRecord.clampedOpacity(opacity) * 100).rounded()
        opacityValue.stringValue = "\(Int(percent))%"
        row("Opacity", y: 285, value: percent, min: LauncherRecord.minimumOpacity * 100,
            max: 100, amount: opacityValue, action: #selector(opacityChanged(_:)))

        let heading = NSTextField(labelWithString: "Hover effect")
        heading.frame = NSRect(x: 14, y: 259, width: 220, height: 18)
        heading.font = .systemFont(ofSize: 12, weight: .semibold)
        heading.textColor = .secondaryLabelColor
        addSubview(heading)
        caption.frame = NSRect(x: 179, y: 259, width: 217, height: 18)
        caption.alignment = .right
        caption.font = .systemFont(ofSize: 12, weight: .medium)
        caption.stringValue = effect.title
        caption.textColor = .secondaryLabelColor
        addSubview(caption)
        for (index, style) in LauncherEffectStyle.allCases.enumerated() {
            let button = HoverEffectButton(style: style, selected: style == effect)
            button.frame = NSRect(x: 12 + 65 * (index % 6), y: 101 + 52 * (2 - index / 6), width: 61, height: 48)
            button.target = self
            button.action = #selector(effectChanged(_:))
            addSubview(button)
        }
        let parameters: [(EffectParameter, String, Double)] = [
            (.speed, "Speed", settings.speed), (.intensity, "Intensity", settings.intensity),
            (.fadeOut, "Fade Out", settings.fadeOut)
        ]
        for (index, rowInfo) in parameters.enumerated() {
            let (parameter, label, value) = rowInfo
            let amount = NSTextField(labelWithString: Self.text(parameter, value))
            values[parameter] = amount
            let slider = row(label, y: CGFloat(68 - index * 30), value: value,
                             min: parameter.limits.lowerBound, max: parameter.limits.upperBound,
                             amount: amount, action: #selector(adjustmentChanged(_:)))
            slider.tag = EffectParameter.allCases.firstIndex(of: parameter)!
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @discardableResult
    private func row(_ title: String, y: CGFloat, value: Double, min: Double, max: Double,
                     amount: NSTextField, action: Selector) -> NSSlider {
        let label = NSTextField(labelWithString: title)
        label.frame = NSRect(x: 14, y: y + 3, width: 73, height: 18)
        addSubview(label)
        let slider = NSSlider(value: value, minValue: min, maxValue: max, target: self, action: action)
        slider.setAccessibilityLabel(title)
        slider.isContinuous = true
        let compact = y > 200
        slider.frame = NSRect(x: compact ? 81 : 87, y: y, width: compact ? 132 : 243, height: 24)
        addSubview(slider)
        amount.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        amount.alignment = .right
        amount.frame = NSRect(x: compact ? 214 : 334, y: y + 3, width: compact ? 56 : 62, height: 18)
        addSubview(amount)
        return slider
    }

    private static func text(_ parameter: EffectParameter, _ value: Double) -> String {
        switch parameter {
        case .speed: return String(format: "%.1f×", value)
        case .intensity: return "\(Int((value * 100).rounded()))%"
        case .fadeOut: return String(format: "%.2f s", value)
        }
    }

    @objc private func adjustmentChanged(_ slider: NSSlider) {
        let parameter = EffectParameter.allCases[slider.tag]
        let step = parameter == .speed ? 10.0 : 100.0
        let value = (slider.doubleValue * step).rounded() / step
        values[parameter]?.stringValue = Self.text(parameter, value)
        switch parameter {
        case .speed: sampleSettings.speed = value
        case .intensity: sampleSettings.intensity = value
        case .fadeOut: sampleSettings.fadeOut = value
        }
        onAdjustment(parameter, value, scope)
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

    // Native menus use a tracking run loop which can swallow view enter/exit
    // events. Sample just this menu's pointer while the menu is on screen.
    func beginTracking() {
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let window = self.window else { return }
                self.preview(at: self.convert(window.mouseLocationOutsideOfEventStream, from: nil))
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        previewTimer = timer
    }

    func preview(at point: CGPoint) {
        let button = subviews.compactMap { $0 as? HoverEffectButton }.first { $0.frame.contains(point) }
        guard button !== previewButton else { return }
        previewButton?.hovered = false
        previewButton = button
        button?.hovered = true
        if let button {
            let style = button.style.resolve(excluding: nil)
            caption.stringValue = "Preview · \(style.title)"
            sample.play(style, settings: sampleSettings)
        } else {
            caption.stringValue = activeStyle.title
            sample.finish(duration: sampleSettings.fadeOut, tint: activeStyle.tint)
        }
    }

    func endTracking() {
        previewTimer?.invalidate()
        previewTimer = nil
        sample.stop()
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
    var hovered = false { didSet { needsDisplay = true } }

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

    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        let tint = style.tint
        let box = bounds.insetBy(dx: 0.8, dy: 0.8)
        let shape = NSBezierPath(roundedRect: box, xRadius: 9, yRadius: 9)
        let weight: CGFloat = selected || hovered || isHighlighted ? 0.32 : 0.105
        NSGradient(starting: tint.withAlphaComponent(weight), ending: tint.withAlphaComponent(weight * 0.3))?
            .draw(in: shape, angle: 90)
        tint.withAlphaComponent(selected ? 1 : hovered ? 0.73 : 0.16).setStroke()
        shape.lineWidth = selected ? 1.6 : 0.8
        shape.stroke()
        if selected {
            tint.setFill()
            NSBezierPath(ovalIn: NSRect(x: bounds.maxX - 11, y: 6, width: 5, height: 5)).fill()
        }
        let glyph = image?.withSymbolConfiguration(.init(paletteColors: [tint]))
        if let glyph {
            let size = glyph.size
            glyph.draw(in: CGRect(x: (bounds.midX-size.width/2).rounded(), y: (15.5-size.height/2).rounded(),
                                  width: size.width, height: size.height),
                       from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        let label = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: selected ? .semibold : .medium),
            .foregroundColor: NSColor.labelColor
        ])
        label.draw(at: NSPoint(x: (bounds.midX-label.size().width/2).rounded(), y: 28))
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
