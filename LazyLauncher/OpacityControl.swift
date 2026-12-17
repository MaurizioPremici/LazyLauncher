import AppKit

enum OpacityScope { case thisIcon, allIcons }

@MainActor
final class OpacityControl: NSView {
    private let slider = NSSlider()
    private let amount = NSTextField(labelWithString: "")
    private let scope = NSSegmentedControl(labels: ["This icon", "All icons"],
                                           trackingMode: .selectOne, target: nil, action: nil)
    private let onChange: @MainActor (Double, OpacityScope) -> Void

    init(opacity: Double, onChange: @escaping @MainActor (Double, OpacityScope) -> Void) {
        self.onChange = onChange
        super.init(frame: NSRect(x: 0, y: 0, width: 258, height: 66))
        let label = NSTextField(labelWithString: "Opacity")
        label.frame = NSRect(x: 14, y: 40, width: 58, height: 18)
        addSubview(label)

        slider.minValue = LauncherRecord.minimumOpacity * 100
        slider.maxValue = 100
        slider.doubleValue = (LauncherRecord.clampedOpacity(opacity) * 100).rounded()
        slider.target = self
        slider.action = #selector(changed)
        slider.frame = NSRect(x: 76, y: 37, width: 120, height: 24)
        slider.isContinuous = true
        slider.setAccessibilityLabel("Opacity in percent")
        addSubview(slider)
        amount.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        amount.alignment = .right
        amount.frame = NSRect(x: 198, y: 40, width: 48, height: 18)
        amount.stringValue = "\(Int(slider.doubleValue))%"
        addSubview(amount)

        scope.frame = NSRect(x: 13, y: 5, width: 233, height: 25)
        scope.segmentDistribution = .fillEqually
        scope.selectedSegment = 0
        scope.setAccessibilityLabel("Apply opacity to")
        scope.setToolTip("Only the selected launcher on all displays", forSegment: 0)
        scope.setToolTip("Every icon in every profile", forSegment: 1)
        addSubview(scope)
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func changed() {
        let percent = Int(slider.doubleValue.rounded())
        amount.stringValue = "\(percent)%"
        onChange(Double(percent) / 100, scope.selectedSegment == 1 ? .allIcons : .thisIcon)
    }
}
