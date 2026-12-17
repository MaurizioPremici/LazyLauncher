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
        onLayout: @escaping @MainActor (LauncherLayout) -> Void,
        onOpacityChange: @escaping @MainActor (Double, OpacityScope) -> Void,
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
        let side = size.panelSide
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
            onLayout: onLayout,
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

    func updateSize(_ size: LauncherSize, frame: NSRect) {
        launcherView.cancelInteraction()
        window?.setFrame(frame, display: true)
        launcherView.updateSize(size)
    }

    override func close() {
        launcherView.cancelInteraction()
        super.close()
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
private final class LauncherIconView: NSView, NSMenuItemValidation {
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
    private let onLayout: @MainActor (LauncherLayout) -> Void
    private let onOpacityChange: @MainActor (Double, OpacityScope) -> Void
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

    private var pointerInteraction = LauncherPointerInteraction()
    private var holdTask: Task<Void, Never>?
    private var hoverPreview: LauncherHoverPreview?
    private var rotationEnd: Task<Void, Never>?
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
        onLayout: @escaping @MainActor (LauncherLayout) -> Void,
        onOpacityChange: @escaping @MainActor (Double, OpacityScope) -> Void,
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
        self.onLayout = onLayout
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
        imageView = NSImageView(frame: launcherSize.artworkFrame)
        runningIndicator = NSView(frame: .zero)
        super.init(frame: frame)

        wantsLayer = true
        // A completely clear panel stops receiving mouse events on macOS while
        // the image is in its non-interactive animation panel.
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.01).cgColor
        setAccessibilityLabel(displayName)
        imageView.wantsLayer = true
        imageView.imageScaling = .scaleProportionallyUpOrDown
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
        holdTask?.cancel()
        pointerInteraction.begin(at: NSEvent.mouseLocation)
        setPressed(true)
        guard isRunning, let url = applicationURL else { return }
        holdTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(LauncherPointerInteraction.holdDuration))
            guard !Task.isCancelled, self?.pointerInteraction.canShowWindows == true else { return }
            let choices = await LauncherWindows.choices(for: url)
            guard !Task.isCancelled, let self, self.applicationURL == url,
                  self.window?.isVisible == true, NSEvent.pressedMouseButtons & 1 == 1,
                  choices == nil || (choices?.count ?? 0) > 1,
                  self.pointerInteraction.showMenu() else { return }
            self.showWindows(choices)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let current = NSEvent.mouseLocation
        guard let delta = pointerInteraction.move(to: current) else { return }
        holdTask?.cancel()
        setHovered(false)
        setPressed(false)
        onDragBy(delta)
    }

    override func mouseUp(with event: NSEvent) {
        holdTask?.cancel()
        holdTask = nil
        setPressed(false)
        switch pointerInteraction.end() {
        case .finishDrag:
            onDragEnded()
        case .activate:
            onActivate()
        case .consumed:
            break
        }
    }

    private func showWindows(_ choices: [LauncherWindowChoice]?) {
        setHovered(false)
        setPressed(false)
        let menu = NSMenu(title: displayName)
        menu.addItem(.sectionHeader(title: displayName))
        if let choices {
            let titles = LauncherWindowChoice.labels(for: choices.map(\.title))
            for (choice, title) in zip(choices, titles) {
                let row = item(title, #selector(focusWindow(_:)))
                row.representedObject = choice
                row.image = NSImage(systemSymbolName: choice.minimized ? "minus.rectangle" : "macwindow",
                                    accessibilityDescription: choice.minimized ? "Minimized" : "Window")
                row.toolTip = choice.title
                menu.addItem(row)
            }
        } else {
            menu.addItem(item("Enable Accessibility…", #selector(enableAccessibility)))
        }
        let opensLeft = (window?.frame.midX ?? 0) > screenFrame.midX
        let x = opensLeft ? -menu.size.width - 6 : bounds.maxX + 6
        menu.popUp(positioning: nil, at: NSPoint(x: x, y: bounds.maxY), in: self)
        _ = pointerInteraction.end()
        setHovered(window?.frame.contains(NSEvent.mouseLocation) == true)
    }

    @objc private func focusWindow(_ sender: NSMenuItem) {
        (sender.representedObject as? LauncherWindowChoice)?.focus()
    }

    @objc private func enableAccessibility() {
        LauncherManager.shared.requestAccessibilityPermission()
        LauncherManager.shared.openAccessibilitySettings()
    }

    func cancelInteraction() {
        holdTask?.cancel()
        holdTask = nil
        _ = pointerInteraction.end()
        isHovered = false
        isPressed = false
        hidePreview()
    }

    override func rightMouseDown(with event: NSEvent) {
        cancelInteraction()
        let menu = createContextMenu()
        menu.popUp(
            positioning: nil,
            at: convert(event.locationInWindow, from: nil),
            in: self
        )
    }

    func updateApplication(_ url: URL?, displayName: String) {
        cancelInteraction()
        applicationURL = url
        self.displayName = displayName
        imageView.toolTip = displayName
        updateIcon()
    }

    func updateSize(_ size: LauncherSize) {
        launcherSize = size
        frame = NSRect(origin: .zero, size: NSSize(width: size.panelSide, height: size.panelSide))
        imageView.frame = size.artworkFrame
        updateIndicatorLayout()
        updateTrackingAreas()
    }

    func updateScreenFrame(_ frame: NSRect) { screenFrame = frame }

    func updateOpacity(_ opacity: Double) {
        launcherOpacity = LauncherRecord.clampedOpacity(opacity)
    }

    func updateEffectStyle(_ style: LauncherEffectStyle) {
        effectStyle = style
        applyInteractionAppearance()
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

        let login = LoginItemController.shared
        login.refresh()
        let start = item("Start at Login", #selector(toggleLogin))
        start.state = login.needsApproval ? .mixed : (login.isEnabled ? .on : .off)
        start.toolTip = "Start LazyLauncher when you sign in to this Mac"
        menu.addItem(start)

        menu.addItem(.separator())
        menu.addItem(item("Open Application", #selector(openApplication)))
        let reveal = item("Find in Finder", #selector(findInFinder))
        reveal.toolTip = "Show \(displayName) in Finder"
        menu.addItem(reveal)
        menu.addItem(.separator())
        menu.addItem(item("Reassign Application…", #selector(reassignApplication)))

        let sizeItem = NSMenuItem()
        sizeItem.view = makeSizeControl()
        menu.addItem(sizeItem)

        if isGrouped() || canGroup() {
            let layout = NSMenuItem(title: "Layout", action: nil, keyEquivalent: "")
            let options = NSMenu()
            options.addItem(item("Horizontal", #selector(arrangeHorizontal)))
            options.addItem(item("Vertical", #selector(arrangeVertical)))
            menu.setSubmenu(options, for: layout)
            menu.addItem(layout)
        }

        let effectsItem = NSMenuItem(title: "Effects", action: nil, keyEquivalent: "")
        let effectsMenu = NSMenu()
        for style in LauncherEffectStyle.allCases {
            let selector: Selector
            switch style {
            case .off: selector = #selector(selectEffectsOff)
            case .rotation: selector = #selector(selectEffectsRotation)
            case .magnification: selector = #selector(selectEffectsMagnification)
            }
            let styleItem = item(style.title, selector)
            styleItem.state = effectStyle == style ? .on : .off
            effectsMenu.addItem(styleItem)
        }
        effectsMenu.addItem(.separator())
        let speed = NSMenuItem()
        speed.view = makeSpeedControl()
        effectsMenu.addItem(speed)
        menu.setSubmenu(effectsMenu, for: effectsItem)
        menu.addItem(effectsItem)

        let opacityItem = NSMenuItem()
        opacityItem.view = OpacityControl(opacity: launcherOpacity, onChange: onOpacityChange)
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

    private weak var speedValueLabel: NSTextField?

    private func makeSpeedControl() -> NSView {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 232, height: 56))
        let label = NSTextField(labelWithString: "Rotation speed")
        label.frame = NSRect(x: 14, y: 30, width: 156, height: 18)
        let limits = LauncherConfiguration.speedLimits
        let speed = LauncherManager.shared.configuration.rotationMultiplier
        let slider = NSSlider(value: speed, minValue: limits.lowerBound, maxValue: limits.upperBound,
                              target: self, action: #selector(speedChanged(_:)))
        slider.setAccessibilityLabel("Rotation speed")
        slider.frame = NSRect(x: 14, y: 4, width: 204, height: 24)
        slider.isContinuous = true
        let amount = NSTextField(labelWithString: String(format: "%.1f×", speed))
        amount.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        amount.textColor = .secondaryLabelColor
        amount.alignment = .right
        amount.frame = NSRect(x: 164, y: 30, width: 54, height: 18)
        speedValueLabel = amount
        view.addSubview(label)
        view.addSubview(slider)
        view.addSubview(amount)
        return view
    }

    @objc private func speedChanged(_ sender: NSSlider) {
        let speed = (sender.doubleValue * 10).rounded() / 10
        speedValueLabel?.stringValue = String(format: "%.1f×", speed)
        LauncherManager.shared.setRotationSpeed(speed)
    }

    private func makeSizeControl() -> NSView {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 258, height: 34))
        let label = NSTextField(labelWithString: "Size")
        label.frame = NSRect(x: 14, y: 8, width: 52, height: 18)
        let slider = NSSlider(value: launcherSize.points, minValue: Double(LauncherSize.minimum),
                              maxValue: Double(LauncherSize.maximum), target: self, action: #selector(sizeChanged(_:)))
        slider.setAccessibilityLabel("Size of all icons")
        slider.toolTip = "Resize all icons in every profile"
        slider.frame = NSRect(x: 76, y: 5, width: 120, height: 24)
        slider.isContinuous = true
        let amount = NSTextField(labelWithString: launcherSize.title)
        amount.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        amount.textColor = .secondaryLabelColor
        amount.alignment = .right
        amount.frame = NSRect(x: 198, y: 8, width: 48, height: 18)
        sliderValueLabel = amount
        view.addSubview(label)
        view.addSubview(slider)
        view.addSubview(amount)
        return view
    }

    private weak var sliderValueLabel: NSTextField?

    @objc private func sizeChanged(_ sender: NSSlider) {
        let size = LauncherSize(points: Int(sender.doubleValue.rounded()))
        sliderValueLabel?.stringValue = size.title
        onSizeChange(size)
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
    @objc private func toggleLogin() {
        let login = LoginItemController.shared
        login.refresh()
        login.setEnabled(!login.isEnabled)
        if login.errorMessage != nil { ManagerWindowPresenter.shared.show() }
    }

    @objc private func findInFinder() {
        guard let applicationURL, FileManager.default.fileExists(atPath: applicationURL.path) else {
            NSSound.beep()
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([applicationURL])
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(findInFinder) {
            return applicationURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        }
        if menuItem.action == #selector(group) { return canGroup() }
        if menuItem.action == #selector(quitApplication) { return canQuit() }
        return true
    }

    @objc private func openApplication() { onActivate() }
    @objc private func reassignApplication() { onReassign() }
    @objc private func arrangeHorizontal() { onLayout(.horizontal) }
    @objc private func arrangeVertical() { onLayout(.vertical) }
    @objc private func selectEffectsOff() { selectEffectStyle(.off) }
    @objc private func selectEffectsRotation() { selectEffectStyle(.rotation) }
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
            imageView.image = LauncherArtwork.image(for: applicationURL)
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
        guard hovered != isHovered else { return }
        isHovered = hovered
        // Even a quick sweep across the icon should complete one turn.
        if !hovered && rotationEnd != nil { return }
        applyInteractionAppearance()
    }

    private func setPressed(_ pressed: Bool) {
        guard pressed != isPressed else { return }
        isPressed = pressed
        if !pressed && effectStyle == .rotation { hidePreview(); return }
        applyInteractionAppearance()
    }

    private func hidePreview() {
        rotationEnd?.cancel()
        rotationEnd = nil
        hoverPreview?.hide()
        imageView.isHidden = false
        imageView.alphaValue = applicationURL == nil ? 0.75 : 1
    }

    private func applyInteractionAppearance() {
        guard let window, isHovered, !isPressed, effectStyle != .off,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let image = imageView.image else {
            hidePreview()
            if isPressed { imageView.alphaValue *= 0.7 }
            return
        }
        let preview = hoverPreview ?? LauncherHoverPreview()
        hoverPreview = preview
        let duration = LauncherManager.shared.configuration.rotationDuration
        rotationEnd?.cancel()
        rotationEnd = nil
        let artwork = window.convertToScreen(imageView.convert(imageView.bounds, to: nil))
        preview.show(image: image, frame: artwork, visible: screenFrame, style: effectStyle,
                     opacity: window.alphaValue * (applicationURL == nil ? 0.75 : 1), parent: window,
                     rotationDuration: duration)
        imageView.isHidden = true
        if effectStyle == .rotation {
            rotationEnd = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(duration))
                guard !Task.isCancelled else { return }
                self?.hidePreview()
            }
        }
    }

    @discardableResult
    func animateRemoval() -> TimeInterval {
        cancelInteraction()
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
            y: 0,
            width: indicatorSize.width,
            height: min(indicatorSize.height, LauncherSize.markerStrip)
        )
        runningIndicator.layer?.cornerRadius = runningIndicator.frame.height / 2
    }
}
