import AppKit
import QuartzCore

@MainActor
final class FloatingLauncherWindowController: NSWindowController {
    private let launcherView: LauncherIconView

    init(
        applicationURL: URL?,
        displayName: String,
        size: LauncherSize,
        opacity: Double,
        effectStyle: LauncherEffectStyle,
        isRunning: Bool,
        screenFrame: NSRect,
        origin: NSPoint,
        profiles: @escaping @MainActor () -> [ProfileRecord],
        activeProfileID: @escaping @MainActor () -> UUID,
        onShowManager: @escaping @MainActor () -> Void,
        onProfileSelect: @escaping @MainActor (UUID) -> Void,
        onActivate: @escaping @MainActor () -> Void,
        onReassign: @escaping @MainActor () -> Void,
        onSizeChange: @escaping @MainActor (LauncherSize) -> Void,
        onOpacityChange: @escaping @MainActor (Double) -> Void,
        onEffectStyleChange: @escaping @MainActor (LauncherEffectStyle) -> Void,
        canGroup: @escaping @MainActor () -> Bool,
        isGrouped: @escaping @MainActor () -> Bool,
        onGroup: @escaping @MainActor () -> Void,
        onUngroup: @escaping @MainActor () -> Void,
        canQuit: @escaping @MainActor () -> Bool,
        onQuit: @escaping @MainActor () -> Void,
        onRemove: @escaping @MainActor () -> Void,
        onDragBy: @escaping @MainActor (NSPoint) -> Void,
        onDragEnded: @escaping @MainActor () -> Void
    ) {
        let side = size.points
        launcherView = LauncherIconView(
            frame: NSRect(x: 0, y: 0, width: side, height: side),
            applicationURL: applicationURL,
            displayName: displayName,
            launcherSize: size,
            launcherOpacity: opacity,
            effectStyle: effectStyle,
            isRunning: isRunning,
            screenFrame: screenFrame,
            profiles: profiles,
            activeProfileID: activeProfileID,
            onShowManager: onShowManager,
            onProfileSelect: onProfileSelect,
            onActivate: onActivate,
            onReassign: onReassign,
            onSizeChange: onSizeChange,
            onOpacityChange: onOpacityChange,
            onEffectStyleChange: onEffectStyleChange,
            canGroup: canGroup,
            isGrouped: isGrouped,
            onGroup: onGroup,
            onUngroup: onUngroup,
            canQuit: canQuit,
            onQuit: onQuit,
            onRemove: onRemove,
            onDragBy: onDragBy,
            onDragEnded: onDragEnded
        )

        let panel = NSPanel(
            contentRect: NSRect(x: origin.x, y: origin.y, width: side, height: side),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.contentView = launcherView
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.alphaValue = opacity
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        super.init(window: panel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var frame: NSRect? { window?.frame }

    func showLauncher() { window?.orderFrontRegardless() }

    func updateApplication(_ url: URL?, displayName: String) {
        launcherView.updateApplication(url, displayName: displayName)
    }

    @discardableResult
    func updateSize(_ size: LauncherSize) -> NSPoint {
        guard let window else { return .zero }
        let oldFrame = window.frame
        let side = size.points
        let origin = NSPoint(x: oldFrame.minX, y: oldFrame.maxY - side)
        window.setFrame(
            NSRect(x: origin.x, y: origin.y, width: side, height: side),
            display: true,
            animate: true
        )
        launcherView.updateSize(size)
        return origin
    }

    func updateScreenFrame(_ frame: NSRect) {
        launcherView.updateScreenFrame(frame)
    }

    func updateOpacity(_ opacity: Double) {
        window?.alphaValue = CGFloat(LauncherRecord.clampedOpacity(opacity))
        launcherView.updateOpacity(opacity)
    }

    func updateEffectStyle(_ style: LauncherEffectStyle) {
        launcherView.updateEffectStyle(style)
    }

    func updateRunningState(_ isRunning: Bool) {
        launcherView.updateRunningState(isRunning)
    }

    @discardableResult
    func animateRemoval() -> TimeInterval {
        launcherView.animateRemoval()
    }

    func setOrigin(_ origin: NSPoint) {
        window?.setFrameOrigin(origin)
    }

    func move(by delta: NSPoint) {
        guard let window else { return }
        window.setFrameOrigin(NSPoint(
            x: window.frame.origin.x + delta.x,
            y: window.frame.origin.y + delta.y
        ))
    }
}

@MainActor
private final class LauncherIconView: NSView {
    private var applicationURL: URL?
    private var displayName: String
    private var launcherSize: LauncherSize
    private var launcherOpacity: Double
    private var effectStyle: LauncherEffectStyle
    private var isRunning: Bool
    private var screenFrame: NSRect
    private let imageView: NSImageView
    private let runningIndicator: NSView

    private let profiles: @MainActor () -> [ProfileRecord]
    private let activeProfileID: @MainActor () -> UUID
    private let onShowManager: @MainActor () -> Void
    private let onProfileSelect: @MainActor (UUID) -> Void
    private let onActivate: @MainActor () -> Void
    private let onReassign: @MainActor () -> Void
    private let onSizeChange: @MainActor (LauncherSize) -> Void
    private let onOpacityChange: @MainActor (Double) -> Void
    private let onEffectStyleChange: @MainActor (LauncherEffectStyle) -> Void
    private let canGroup: @MainActor () -> Bool
    private let isGrouped: @MainActor () -> Bool
    private let onGroup: @MainActor () -> Void
    private let onUngroup: @MainActor () -> Void
    private let canQuit: @MainActor () -> Bool
    private let onQuit: @MainActor () -> Void
    private let onRemove: @MainActor () -> Void
    private let onDragBy: @MainActor (NSPoint) -> Void
    private let onDragEnded: @MainActor () -> Void

    private var lastMouseLocation = NSPoint.zero
    private var didDrag = false
    private var isHovered = false
    private var isPressed = false
    private var tracking: NSTrackingArea?

    init(
        frame: NSRect,
        applicationURL: URL?,
        displayName: String,
        launcherSize: LauncherSize,
        launcherOpacity: Double,
        effectStyle: LauncherEffectStyle,
        isRunning: Bool,
        screenFrame: NSRect,
        profiles: @escaping @MainActor () -> [ProfileRecord],
        activeProfileID: @escaping @MainActor () -> UUID,
        onShowManager: @escaping @MainActor () -> Void,
        onProfileSelect: @escaping @MainActor (UUID) -> Void,
        onActivate: @escaping @MainActor () -> Void,
        onReassign: @escaping @MainActor () -> Void,
        onSizeChange: @escaping @MainActor (LauncherSize) -> Void,
        onOpacityChange: @escaping @MainActor (Double) -> Void,
        onEffectStyleChange: @escaping @MainActor (LauncherEffectStyle) -> Void,
        canGroup: @escaping @MainActor () -> Bool,
        isGrouped: @escaping @MainActor () -> Bool,
        onGroup: @escaping @MainActor () -> Void,
        onUngroup: @escaping @MainActor () -> Void,
        canQuit: @escaping @MainActor () -> Bool,
        onQuit: @escaping @MainActor () -> Void,
        onRemove: @escaping @MainActor () -> Void,
        onDragBy: @escaping @MainActor (NSPoint) -> Void,
        onDragEnded: @escaping @MainActor () -> Void
    ) {
        self.applicationURL = applicationURL
        self.displayName = displayName
        self.launcherSize = launcherSize
        self.launcherOpacity = launcherOpacity
        self.effectStyle = effectStyle
        self.isRunning = isRunning
        self.screenFrame = screenFrame
        self.profiles = profiles
        self.activeProfileID = activeProfileID
        self.onShowManager = onShowManager
        self.onProfileSelect = onProfileSelect
        self.onActivate = onActivate
        self.onReassign = onReassign
        self.onSizeChange = onSizeChange
        self.onOpacityChange = onOpacityChange
        self.onEffectStyleChange = onEffectStyleChange
        self.canGroup = canGroup
        self.isGrouped = isGrouped
        self.onGroup = onGroup
        self.onUngroup = onUngroup
        self.canQuit = canQuit
        self.onQuit = onQuit
        self.onRemove = onRemove
        self.onDragBy = onDragBy
        self.onDragEnded = onDragEnded
        imageView = NSImageView(frame: frame)
        runningIndicator = NSView(frame: .zero)
        super.init(frame: frame)

        wantsLayer = true
        imageView.wantsLayer = true
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.autoresizingMask = [.width, .height]
        imageView.toolTip = displayName
        addSubview(imageView)
        runningIndicator.wantsLayer = true
        runningIndicator.layer?.backgroundColor = NSColor.systemGreen.cgColor
        runningIndicator.layer?.shadowColor = NSColor.black.cgColor
        runningIndicator.layer?.shadowOpacity = 0.35
        runningIndicator.layer?.shadowRadius = 1.5
        runningIndicator.layer?.shadowOffset = .zero
        addSubview(runningIndicator)
        updateIcon()
        updateIndicatorLayout()
        updateRunningState(isRunning)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        tracking = area
    }

    override func hitTest(_ point: NSPoint) -> NSView? { self }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseEntered(with event: NSEvent) { setHovered(true) }
    override func mouseExited(with event: NSEvent) { setHovered(false) }

    override func mouseDown(with event: NSEvent) {
        lastMouseLocation = NSEvent.mouseLocation
        didDrag = false
        setPressed(true)
    }

    override func mouseDragged(with event: NSEvent) {
        let current = NSEvent.mouseLocation
        let delta = NSPoint(
            x: current.x - lastMouseLocation.x,
            y: current.y - lastMouseLocation.y
        )
        lastMouseLocation = current
        if abs(delta.x) > 0.2 || abs(delta.y) > 0.2 { didDrag = true }
        guard didDrag else { return }
        setPressed(false)
        setHovered(false)
        onDragBy(delta)
    }

    override func mouseUp(with event: NSEvent) {
        setPressed(false)
        if didDrag {
            onDragEnded()
        } else {
            animateLaunchFeedback()
            onActivate()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = createContextMenu()
        menu.popUp(
            positioning: nil,
            at: convert(event.locationInWindow, from: nil),
            in: self
        )
    }

    func updateApplication(_ url: URL?, displayName: String) {
        applicationURL = url
        self.displayName = displayName
        imageView.toolTip = displayName
        updateIcon()
    }

    func updateSize(_ size: LauncherSize) {
        launcherSize = size
        frame = NSRect(origin: .zero, size: NSSize(width: size.points, height: size.points))
        imageView.frame = bounds
        updateIndicatorLayout()
        updateTrackingAreas()
    }

    func updateScreenFrame(_ frame: NSRect) { screenFrame = frame }

    func updateOpacity(_ opacity: Double) {
        launcherOpacity = LauncherRecord.clampedOpacity(opacity)
    }

    func updateEffectStyle(_ style: LauncherEffectStyle) {
        effectStyle = style
        applyInteractionAppearance(animated: false)
    }

    func updateRunningState(_ running: Bool) {
        isRunning = running
        runningIndicator.isHidden = !running
    }

    private func createContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(item("Show Manager", #selector(showManager)))
        menu.addItem(item("New Launcher…", #selector(createNewLauncher)))

        let profilesItem = NSMenuItem(title: "Profiles", action: nil, keyEquivalent: "")
        let profilesMenu = NSMenu()
        let selectedProfileID = activeProfileID()
        for profile in profiles() {
            let profileItem = item(profile.name, #selector(selectProfile(_:)))
            profileItem.representedObject = profile.id.uuidString
            profileItem.state = profile.id == selectedProfileID ? .on : .off
            profilesMenu.addItem(profileItem)
        }
        menu.setSubmenu(profilesMenu, for: profilesItem)
        menu.addItem(profilesItem)

        menu.addItem(.separator())
        menu.addItem(item("Open Application", #selector(openApplication)))
        menu.addItem(.separator())
        menu.addItem(item("Reassign Application…", #selector(reassignApplication)))

        let sizeItem = NSMenuItem(title: "Size", action: nil, keyEquivalent: "")
        let sizeMenu = NSMenu()
        let small = item("Small", #selector(selectSmallSize))
        let medium = item("Medium", #selector(selectMediumSize))
        small.state = launcherSize == .small ? .on : .off
        medium.state = launcherSize == .medium ? .on : .off
        sizeMenu.addItem(small)
        sizeMenu.addItem(medium)
        menu.setSubmenu(sizeMenu, for: sizeItem)
        menu.addItem(sizeItem)

        let effectsItem = NSMenuItem(title: "Effects", action: nil, keyEquivalent: "")
        let effectsMenu = NSMenu()
        for style in LauncherEffectStyle.allCases {
            let selector: Selector
            switch style {
            case .off: selector = #selector(selectEffectsOff)
            case .subtle: selector = #selector(selectEffectsSubtle)
            case .magnification: selector = #selector(selectEffectsMagnification)
            }
            let styleItem = item(style.title, selector)
            styleItem.state = effectStyle == style ? .on : .off
            effectsMenu.addItem(styleItem)
        }
        menu.setSubmenu(effectsMenu, for: effectsItem)
        menu.addItem(effectsItem)

        let opacityItem = NSMenuItem()
        opacityItem.view = makeOpacityControl()
        menu.addItem(opacityItem)
        menu.addItem(.separator())

        if isGrouped() {
            menu.addItem(item("Ungroup", #selector(ungroup)))
        } else {
            let group = item("Group", #selector(group))
            group.isEnabled = canGroup()
            menu.addItem(group)
        }
        menu.addItem(.separator())
        let quit = item("Quit Application", #selector(quitApplication))
        quit.isEnabled = canQuit()
        menu.addItem(quit)
        menu.addItem(item("Remove Widget", #selector(removeWidget)))
        return menu
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: "")
        menuItem.target = self
        return menuItem
    }

    private func makeOpacityControl() -> NSView {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 210, height: 34))
        let label = NSTextField(labelWithString: "Opacity")
        label.frame = NSRect(x: 14, y: 8, width: 58, height: 18)

        let slider = NSSlider(
            value: launcherOpacity,
            minValue: LauncherRecord.minimumOpacity,
            maxValue: 1,
            target: self,
            action: #selector(opacityChanged(_:))
        )
        slider.frame = NSRect(x: 76, y: 5, width: 120, height: 24)
        slider.isContinuous = true
        slider.toolTip = "Drag to change opacity"

        container.addSubview(label)
        container.addSubview(slider)
        return container
    }

    @objc private func createNewLauncher() {
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            LauncherManager.shared.createLauncherFromPicker()
        }
    }
    @objc private func showManager() { onShowManager() }
    @objc private func selectProfile(_ sender: NSMenuItem) {
        guard
            let value = sender.representedObject as? String,
            let profileID = UUID(uuidString: value)
        else { return }
        onProfileSelect(profileID)
    }
    @objc private func openApplication() { onActivate() }
    @objc private func reassignApplication() { onReassign() }
    @objc private func selectSmallSize() { onSizeChange(.small) }
    @objc private func selectMediumSize() { onSizeChange(.medium) }
    @objc private func opacityChanged(_ sender: NSSlider) {
        launcherOpacity = LauncherRecord.clampedOpacity(sender.doubleValue)
        onOpacityChange(launcherOpacity)
    }
    @objc private func selectEffectsOff() { selectEffectStyle(.off) }
    @objc private func selectEffectsSubtle() { selectEffectStyle(.subtle) }
    @objc private func selectEffectsMagnification() { selectEffectStyle(.magnification) }
    @objc private func group() { onGroup() }
    @objc private func ungroup() { onUngroup() }
    @objc private func quitApplication() { onQuit() }
    @objc private func removeWidget() { onRemove() }

    private func selectEffectStyle(_ style: LauncherEffectStyle) {
        updateEffectStyle(style)
        onEffectStyleChange(style)
    }

    private func updateIcon() {
        if let applicationURL {
            imageView.image = NSWorkspace.shared.icon(forFile: applicationURL.path)
            imageView.alphaValue = 1
        } else {
            imageView.image = NSImage(
                systemSymbolName: "questionmark.app.dashed",
                accessibilityDescription: "Missing application"
            )
            imageView.alphaValue = 0.75
        }
    }

    private func setHovered(_ hovered: Bool) {
        isHovered = hovered
        applyInteractionAppearance(animated: true)
    }

    private func setPressed(_ pressed: Bool) {
        isPressed = pressed
        applyInteractionAppearance(animated: true)
    }

    private func applyInteractionAppearance(animated: Bool) {
        guard let layer else { return }
        let baseAlpha: CGFloat = applicationURL == nil ? 0.75 : 1

        if effectStyle == .off {
            layer.transform = CATransform3DIdentity
            imageView.alphaValue = baseAlpha
            imageView.layer?.shadowOpacity = 0
            return
        }

        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            layer.transform = CATransform3DIdentity
            imageView.alphaValue = isPressed ? baseAlpha * 0.7 : (isHovered ? baseAlpha * 0.84 : baseAlpha)
            imageView.layer?.shadowOpacity = 0
            return
        }

        let scale: CGFloat
        let lift: CGFloat
        if isPressed {
            scale = effectStyle == .magnification ? 0.96 : 0.94
            lift = 0
        } else if isHovered {
            scale = effectStyle.hoverScale
            lift = effectStyle == .magnification ? 5 : 3
        } else {
            scale = 1
            lift = 0
        }

        var transform = CATransform3DMakeScale(scale, scale, 1)
        transform = CATransform3DTranslate(transform, 0, lift, 0)
        if animated {
            let animation = CABasicAnimation(keyPath: "transform")
            animation.duration = effectStyle == .magnification ? 0.2 : 0.14
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            animation.fromValue = layer.presentation()?.transform ?? layer.transform
            animation.toValue = transform
            layer.add(animation, forKey: "interaction")
        }
        layer.transform = transform
        imageView.alphaValue = baseAlpha
        imageView.layer?.shadowColor = NSColor.controlAccentColor.cgColor
        imageView.layer?.shadowOpacity = isHovered && effectStyle.usesGlow ? 0.38 : 0
        imageView.layer?.shadowRadius = 8
        imageView.layer?.shadowOffset = .zero
    }

    private func animateLaunchFeedback() {
        guard effectStyle.usesLaunchPulse, let layer else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                imageView.animator().alphaValue = 0.68
            } completionHandler: { [weak self] in
                self?.applyInteractionAppearance(animated: true)
            }
            return
        }

        let ring = CAShapeLayer()
        ring.frame = bounds
        ring.path = CGPath(
            roundedRect: bounds.insetBy(dx: 2, dy: 2),
            cornerWidth: bounds.width * 0.22,
            cornerHeight: bounds.height * 0.22,
            transform: nil
        )
        ring.fillColor = NSColor.clear.cgColor
        ring.strokeColor = NSColor.controlAccentColor.cgColor
        ring.lineWidth = 2
        layer.insertSublayer(ring, below: imageView.layer)

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.82
        scale.toValue = 1.25
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.9
        fade.toValue = 0
        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = 0.3
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin()
        CATransaction.setCompletionBlock { ring.removeFromSuperlayer() }
        ring.add(group, forKey: "launch")
        CATransaction.commit()
    }

    @discardableResult
    func animateRemoval() -> TimeInterval {
        guard effectStyle != .off else { return 0 }
        let duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? 0.12
            : (effectStyle == .magnification ? 0.2 : 0.16)
        guard let layer else { return 0 }

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = layer.presentation()?.opacity ?? layer.opacity
        fade.toValue = 0
        fade.duration = duration
        layer.opacity = 0
        layer.add(fade, forKey: "remove-opacity")

        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            let shrink = CABasicAnimation(keyPath: "transform.scale")
            shrink.fromValue = 1
            shrink.toValue = effectStyle == .magnification ? 0.62 : 0.72
            shrink.duration = duration
            shrink.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(shrink, forKey: "remove-scale")
        }
        return duration
    }

    private func updateIndicatorLayout() {
        let indicatorSize = launcherSize.runningIndicatorSize
        runningIndicator.frame = NSRect(
            x: (bounds.width - indicatorSize.width) / 2,
            y: 2,
            width: indicatorSize.width,
            height: indicatorSize.height
        )
        runningIndicator.layer?.cornerRadius = indicatorSize.height / 2
    }
}
