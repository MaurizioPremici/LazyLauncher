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
        settingsForEffect: @escaping @MainActor (LauncherEffectStyle) -> HoverSettings,
        onAdjustment: @escaping @MainActor (EffectParameter, Double, IconScope) -> Void,
        isRunning: Bool,
        screenFrame: NSRect,
        origin: NSPoint,
        profiles: @escaping @MainActor () -> [ProfileRecord],
        activeProfileID: @escaping @MainActor () -> UUID,
        onShowManager: @escaping @MainActor () -> Void,
        onProfileSelect: @escaping @MainActor (UUID) -> Void,
        onActivate: @escaping @MainActor () -> Void,
        onReassign: @escaping @MainActor () -> Void,
        onSizeChange: @escaping @MainActor (LauncherSize, IconScope) -> Void,
        onLayout: @escaping @MainActor (LauncherLayout) -> Void,
        onOpacityChange: @escaping @MainActor (Double, IconScope) -> Void,
        onEffectStyleChange: @escaping @MainActor (LauncherEffectStyle, IconScope) -> Void,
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
            settingsForEffect: settingsForEffect,
            onAdjustment: onAdjustment,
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
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        super.init(window: panel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var frame: NSRect? { window?.frame }

    func showLauncher() { window?.orderFrontRegardless() }

    func bind(manager: LauncherManager, id: UUID, image: NSImage?) {
        launcherView.manager = manager
        launcherView.recordID = id
        updateRunningIndicator()
        if let image { updateCustomIcon(image) }
    }

    func updateCustomIcon(_ image: NSImage?) { launcherView.updateCustomIcon(image) }
    func updateBadge(_ value: String?) { launcherView.updateBadge(value) }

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

    func updateRunningIndicator() {
        launcherView.updateRunningIndicator()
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
    weak var manager: LauncherManager?
    var recordID: UUID?
    private let badge = BadgeView()
    private var customIcon: NSImage?
    private var applicationURL: URL?
    private var isTrash: Bool { applicationURL == LauncherRecord.trashURL }
    private var isDesktop: Bool { applicationURL == LauncherRecord.desktopURL }
    private var isArcade: Bool { applicationURL == LauncherRecord.arcadeURL }
    private var displayName: String
    private var launcherSize: LauncherSize
    private var launcherOpacity: Double
    private var effectStyle: LauncherEffectStyle
    private var currentEffect: LauncherEffectStyle = .off
    private var lastRandomEffect: LauncherEffectStyle?
    private let settingsForEffect: @MainActor (LauncherEffectStyle) -> HoverSettings
    private let onAdjustment: @MainActor (EffectParameter, Double, IconScope) -> Void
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
    private let onSizeChange: @MainActor (LauncherSize, IconScope) -> Void
    private let onLayout: @MainActor (LauncherLayout) -> Void
    private let onOpacityChange: @MainActor (Double, IconScope) -> Void
    private let onEffectStyleChange: @MainActor (LauncherEffectStyle, IconScope) -> Void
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
    private var rightInteraction = LauncherPointerInteraction()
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
        settingsForEffect: @escaping @MainActor (LauncherEffectStyle) -> HoverSettings,
        onAdjustment: @escaping @MainActor (EffectParameter, Double, IconScope) -> Void,
        isRunning: Bool,
        screenFrame: NSRect,
        profiles: @escaping @MainActor () -> [ProfileRecord],
        activeProfileID: @escaping @MainActor () -> UUID,
        onShowManager: @escaping @MainActor () -> Void,
        onProfileSelect: @escaping @MainActor (UUID) -> Void,
        onActivate: @escaping @MainActor () -> Void,
        onReassign: @escaping @MainActor () -> Void,
        onSizeChange: @escaping @MainActor (LauncherSize, IconScope) -> Void,
        onLayout: @escaping @MainActor (LauncherLayout) -> Void,
        onOpacityChange: @escaping @MainActor (Double, IconScope) -> Void,
        onEffectStyleChange: @escaping @MainActor (LauncherEffectStyle, IconScope) -> Void,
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
        self.settingsForEffect = settingsForEffect
        self.onAdjustment = onAdjustment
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
        addSubview(imageView)
        runningIndicator.wantsLayer = true
        runningIndicator.alphaValue = 0.8
        runningIndicator.layer?.backgroundColor = NSColor.systemGreen.cgColor
        runningIndicator.layer?.shadowColor = NSColor.black.cgColor
        runningIndicator.layer?.shadowOpacity = 0.35
        runningIndicator.layer?.shadowRadius = 1.5
        runningIndicator.layer?.shadowOffset = .zero
        addSubview(runningIndicator)
        badge.isHidden = true
        addSubview(badge)
        registerForDraggedTypes([.fileURL])
        updateIcon()
        updateIndicatorLayout()
        updateRunningState(isRunning)
    }

    // MARK: - Drag & Drop Files onto Icon

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !isDesktop, sender.draggingPasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) else {
            return []
        }
        layer?.borderWidth = 2
        layer?.borderColor = NSColor.white.withAlphaComponent(0.75).cgColor
        layer?.cornerRadius = 12
        return isTrash ? .move : .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        layer?.borderWidth = 0
        layer?.borderColor = nil
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        layer?.borderWidth = 0
        layer?.borderColor = nil
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              !urls.isEmpty else { return false }

        if isTrash {
            NSWorkspace.shared.recycle(urls) { _, error in
                if error != nil { NSSound.beep() }
            }
            return true
        }

        guard let target = applicationURL else { return false }
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: target.path, isDirectory: &isDir)
        let isFolderTarget = exists && isDir.boolValue && !target.path.lowercased().hasSuffix(".app")

        if isFolderTarget {
            for fileURL in urls {
                let dest = target.appendingPathComponent(fileURL.lastPathComponent)
                guard !FileManager.default.fileExists(atPath: dest.path) else {
                    NSSound.beep()
                    continue
                }
                do {
                    try FileManager.default.moveItem(at: fileURL, to: dest)
                } catch {
                    NSSound.beep()
                }
            }
            return true
        }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open(urls, withApplicationAt: target, configuration: config) { _, error in
            if error != nil { NSSound.beep() }
        }
        return true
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

    override func mouseEntered(with event: NSEvent) {
        manager?.barActivity()
        setHovered(true)
    }
    override func mouseExited(with event: NSEvent) {
        setHovered(false)
        manager?.barActivity()
    }

    override func mouseDown(with event: NSEvent) {
        LauncherNameLabel.shared.hide(for: self)
        manager?.barActivity()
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
                  self.canCreateWindow || choices == nil || (choices?.count ?? 0) > 1,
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
        manager?.barActivity()
        holdTask?.cancel()
        holdTask = nil
        setPressed(false)
        switch pointerInteraction.end() {
        case .finishDrag:
            onDragEnded()
        case .activate:
            activateOrChooseTab()
        case .consumed:
            break
        }
    }

    private func activateOrChooseTab() {
        if isArcade {
            ArcadeWindowController.shared.toggle(near: window?.frame)
            return
        }
        guard isRunning, let url = applicationURL, let identifier = Bundle(url: url)?.bundleIdentifier,
              LauncherWindows.supportsTabs(identifier) else {
            onActivate()
            return
        }
        holdTask = Task { @MainActor [weak self] in
            let choices = await LauncherWindows.choices(for: url)
            guard !Task.isCancelled, let self, self.applicationURL == url,
                  self.window?.isVisible == true else { return }
            if LauncherWindowChoice.needsPicker(choices) {
                self.showWindows(choices)
            } else {
                self.onActivate()
            }
        }
    }

    private func showWindows(_ choices: [LauncherWindowChoice]?, closing: Bool = false) {
        setHovered(false)
        setPressed(false)
        let menu = NSMenu(title: displayName)
        menu.addItem(.sectionHeader(title: closing ? "Close Window · \(displayName)" : displayName))
        if !closing && canCreateWindow {
            menu.addItem(newWindowItem())
            if isRunning || choices?.isEmpty != true { menu.addItem(.separator()) }
        }
        if let choices {
            if closing && choices.allSatisfy({ $0.close == nil }) {
                menu.addItem(.sectionHeader(title: "No windows available to close"))
            } else if choices.isEmpty && isRunning {
                menu.addItem(.sectionHeader(title: "No open windows"))
            }
            let titles = LauncherWindowChoice.labels(for: choices.map(\.title))
            let grouped = !closing && choices.contains { !$0.tabs.isEmpty }
            for (index, choice) in choices.enumerated() {
                if closing && choice.close == nil { continue }
                if grouped {
                    if index > 0 { menu.addItem(.separator()) }
                    var heading = "Window \(index + 1)"
                    if choice.minimized { heading += " · Minimized" }
                    if choice.tabs.count > 1 { heading += " · \(choice.tabs.count) tabs" }
                    menu.addItem(.sectionHeader(title: heading))
                    if !choice.tabs.isEmpty {
                        let labels = LauncherWindowChoice.labels(for: choice.tabs.map(\.title), fallback: "Tab")
                        for (tab, label) in zip(choice.tabs, labels) {
                            let row = item(label, #selector(focusTab(_:)))
                            row.representedObject = tab
                            row.state = tab.selected ? .on : .off
                            row.toolTip = tab.title
                            menu.addItem(row)
                        }
                        continue
                    }
                }
                let row = item(titles[index], closing ? #selector(closeWindow(_:)) : #selector(focusWindow(_:)))
                row.representedObject = choice
                row.image = NSImage(systemSymbolName: closing ? "xmark.circle" : (choice.minimized ? "minus.rectangle" : "macwindow"),
                                    accessibilityDescription: closing ? "Close window" : (choice.minimized ? "Minimized" : "Window"))
                row.toolTip = choice.title
                menu.addItem(row)
            }
        } else {
            menu.addItem(item("Enable Accessibility…", #selector(enableAccessibility)))
        }
        showBesideIcon(menu)
        _ = pointerInteraction.end()
        setHovered(window?.frame.contains(NSEvent.mouseLocation) == true)
    }

    @objc private func focusWindow(_ sender: NSMenuItem) {
        (sender.representedObject as? LauncherWindowChoice)?.focus()
    }

    @objc private func focusTab(_ sender: NSMenuItem) {
        (sender.representedObject as? LauncherTabChoice)?.focus()
    }

    @objc private func closeWindow(_ sender: NSMenuItem) {
        (sender.representedObject as? LauncherWindowChoice)?.close?()
    }

    @objc private func enableAccessibility() {
        LauncherManager.shared.requestAccessibilityPermission()
        LauncherManager.shared.openAccessibilitySettings()
    }

    func cancelInteraction() {
        LauncherNameLabel.shared.hide(for: self)
        holdTask?.cancel()
        holdTask = nil
        _ = pointerInteraction.end()
        _ = rightInteraction.end()
        isHovered = false
        isPressed = false
        hidePreview()
    }

    override func rightMouseDown(with event: NSEvent) {
        cancelInteraction()
        rightInteraction.begin(at: NSEvent.mouseLocation)
        // Only start a long-press window picker if the user holds the right mouse button.
        guard let url = applicationURL, isRunning || canCreateWindow else { return }
        holdTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(LauncherPointerInteraction.holdDuration))
            guard !Task.isCancelled, let self,
                  NSEvent.pressedMouseButtons & 2 == 2,
                  self.rightInteraction.showMenu() else { return }
            await self.presentWindowPicker(for: url, fallbackToSettings: true)
            _ = self.rightInteraction.end()
        }
    }

    override func rightMouseDragged(with event: NSEvent) {
        if rightInteraction.move(to: NSEvent.mouseLocation) != nil { holdTask?.cancel() }
    }

    override func rightMouseUp(with event: NSEvent) {
        guard rightInteraction.end() == .activate else { return }
        holdTask?.cancel()
        showBesideIcon(createContextMenu())
    }

    private var canCreateWindow: Bool {
        guard !isTrash, !isDesktop, let url = applicationURL, let id = Bundle(url: url)?.bundleIdentifier else { return false }
        return LauncherWindows.canCreateWindow(for: id)
    }

    private func newWindowItem() -> NSMenuItem {
        item("New Window", #selector(openNewWindow), "plus.rectangle.on.rectangle")
    }

    @objc private func showOpenWindows() { requestWindows(closing: false) }
    @objc private func chooseWindowToClose() { requestWindows(closing: true) }

    private func requestWindows(closing: Bool) {
        guard let url = applicationURL, isRunning else { return }
        holdTask?.cancel()
        // Let the context menu close before presenting the picker at the icon.
        holdTask = Task { @MainActor [weak self] in
            guard !Task.isCancelled else { return }
            await self?.presentWindowPicker(for: url, fallbackToSettings: false, closing: closing)
        }
    }

    private func presentWindowPicker(for url: URL, fallbackToSettings: Bool, closing: Bool = false) async {
        let choices = await LauncherWindows.choices(for: url, includeTabs: !closing)
        guard !Task.isCancelled, applicationURL == url, window?.isVisible == true else { return }
        if choices?.isEmpty == true && !canCreateWindow && fallbackToSettings {
            showBesideIcon(createContextMenu())
        } else {
            showWindows(choices, closing: closing)
        }
    }

    @objc private func openNewWindow() {
        guard let url = applicationURL else { return }
        Task { @MainActor in
            let result = await LauncherWindows.newWindow(for: url)
            switch result {
            case .opened: return
            case .needsPermission:
                LauncherManager.shared.requestAccessibilityPermission()
                LauncherManager.shared.openAccessibilitySettings()
            case .unavailable:
                let alert = NSAlert()
                alert.messageText = "New Window unavailable"
                alert.informativeText = "Check that New Window is available in the app’s File menu."
                alert.runModal()
            }
        }
    }

    private func showBesideIcon(_ menu: NSMenu) {
        guard let window else { return }
        LauncherNameLabel.shared.hide(for: self)
        manager?.trackingMenu(true)
        defer { manager?.trackingMenu(false) }
        let point = LauncherMenuPlacement.origin(for: menu.size, icon: window.frame, screen: screenFrame)
        let panel = menu.items.compactMap { $0.view as? AppearanceControl }.first
        panel?.beginTracking()
        defer { panel?.endTracking() }
        menu.popUp(positioning: nil, at: point, in: nil)
    }

    func updateApplication(_ url: URL?, displayName: String) {
        cancelInteraction()
        applicationURL = url
        self.displayName = displayName
        setAccessibilityLabel(displayName)
        updateIcon()
    }

    func updateSize(_ size: LauncherSize) {
        launcherSize = size
        frame = NSRect(origin: .zero, size: NSSize(width: size.panelSide, height: size.panelSide))
        imageView.frame = size.artworkFrame
        badge.resize(side: size.panelSide)
        updateIndicatorLayout()
        updateTrackingAreas()
    }

    func updateScreenFrame(_ frame: NSRect) { screenFrame = frame }

    func updateOpacity(_ opacity: Double) {
        launcherOpacity = LauncherRecord.clampedOpacity(opacity)
    }

    func updateEffectStyle(_ style: LauncherEffectStyle) {
        effectStyle = style
        if isHovered { selectCurrentEffect() }
        applyInteractionAppearance()
    }

    func updateRunningState(_ running: Bool) {
        isRunning = running
        updateRunningIndicator()
    }

    func updateRunningIndicator() {
        runningIndicator.isHidden = !isRunning || manager?.activeProfile.enabled(.runningIndicators) == false
    }

    private func createContextMenu() -> NSMenu {
        let menu = NSMenu()

        // 1. Primary app actions
        let open = item(isDesktop ? displayName : (isRunning ? "Show \(displayName)" : "Open \(displayName)"), #selector(openApplication))
        open.image = imageView.image?.copy() as? NSImage
        open.image?.size = NSSize(width: 24, height: 24)
        menu.addItem(open)

        if canCreateWindow {
            menu.addItem(newWindowItem())
        }

        if isRunning && applicationURL != nil {
            let quickWindows = applicationURL.map { LauncherWindows.quickContextWindows(for: $0) } ?? []
            let winTitle = quickWindows.isEmpty ? "Windows" : "Windows (\(quickWindows.count))"
            let windowsMenu = submenu(winTitle, symbol: "rectangle.stack", in: menu)
            if !quickWindows.isEmpty {
                let labels = LauncherWindowChoice.labels(for: quickWindows.map(\.title))
                for (choice, label) in zip(quickWindows, labels) {
                    let row = item(label, #selector(focusWindow(_:)), choice.minimized ? "minus.rectangle" : "macwindow")
                    row.representedObject = choice
                    row.toolTip = choice.title
                    windowsMenu.addItem(row)
                }
                windowsMenu.addItem(.separator())
            }
            let showItem = item("Show Windows & Tabs", #selector(showOpenWindows), "rectangle.stack")
            showItem.toolTip = "Hold right-click on the icon for quick access"
            windowsMenu.addItem(showItem)
            addDisplayMenu(to: windowsMenu)
            windowsMenu.addItem(.separator())
            windowsMenu.addItem(item("Close Window…", #selector(chooseWindowToClose), "xmark.rectangle"))
        }

        if isTrash {
            TrashCommand.shared.addItem(to: menu, for: applicationURL)
        }

        menu.addItem(.separator())

        // 2. Visual appearance tucked into a dedicated submenu (keeps live preview, slims main menu)
        let appearanceMenu = submenu("Appearance & Effects", symbol: "sparkles", in: menu)
        let appearance = NSMenuItem()
        appearance.view = AppearanceControl(size: launcherSize, opacity: launcherOpacity, effect: effectStyle,
                                            settings: settingsForEffect(effectStyle), image: imageView.image,
                                            onAdjustment: onAdjustment,
                                            onSize: onSizeChange, onOpacity: onOpacityChange,
                                            onEffect: onEffectStyleChange)
        appearanceMenu.addItem(appearance)

        // 3. Secondary icon, bar & app options collapsed into a single submenu
        let more = submenu("Options", symbol: "ellipsis.circle", in: menu)
        if !isTrash && !isDesktop {
            addAudioMenu(to: more)
            more.addItem(item("Find in Finder", #selector(findInFinder), "folder"))
            more.addItem(.separator())
        }
        addIconOptionsMenu(to: more)

        if isGrouped() || canGroup() {
            let layout = submenu("Layout", symbol: "rectangle.3.group", in: more)
            layout.addItem(item("Horizontal", #selector(arrangeHorizontal), "arrow.left.and.right"))
            layout.addItem(item("Vertical", #selector(arrangeVertical), "arrow.up.and.down"))
            layout.addItem(.separator())
            layout.addItem(isGrouped() ? item("Ungroup", #selector(ungroup), "square.on.square")
                           : item("Group Icons", #selector(group), "square.stack"))
        }

        more.addItem(.separator())

        let allProfiles = profiles()
        let selected = activeProfileID()
        let profileMenu = submenu("Profiles", symbol: "person.crop.circle", in: more,
                                  subtitle: allProfiles.first { $0.id == selected }?.name)
        for profile in allProfiles {
            let entry = item(profile.name, #selector(selectProfile(_:)))
            entry.representedObject = profile.id.uuidString
            entry.state = profile.id == selected ? .on : .off
            profileMenu.addItem(entry)
        }

        addBarOptionsMenu(to: more)

        more.addItem(.separator())
        more.addItem(item("New Launcher…", #selector(createNewLauncher), "plus"))
        more.addItem(item("Add Folder / Script…", #selector(addFolderOrScript), "folder.badge.plus"))
        more.addItem(item("Open Manager", #selector(showManager), "rectangle.grid.2x2"))
        more.addItem(.separator())
        more.addItem(item("Arcade Games", #selector(playArcadeGames), "gamecontroller.fill"))
        more.addItem(item("Quit betterDock", #selector(quitLazyLauncher), "power"))

        if !isTrash && !isDesktop && canQuit() {
            menu.addItem(.separator())
            menu.addItem(item("Quit \(displayName)", #selector(quitApplication), "power"))
        }

        return menu
    }

    private func submenu(_ title: String, symbol: String, in menu: NSMenu,
                         subtitle: String? = nil) -> NSMenu {
        let entry = item(title, nil, symbol)
        entry.subtitle = subtitle
        let options = NSMenu(title: title)
        entry.submenu = options
        menu.addItem(entry)
        return options
    }

    private func item(_ title: String, _ action: Selector?, _ symbol: String? = nil) -> NSMenuItem {
        let menuItem = NSMenuItem(title: title, action: action, keyEquivalent: "")
        menuItem.target = self
        if let symbol {
            menuItem.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
        return menuItem
    }

    @objc private func createNewLauncher() {
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            LauncherManager.shared.createLauncherFromPicker()
        }
    }
    @objc private func showManager() { onShowManager() }
    @objc private func showDesktop() { DesktopActions.showDesktop() }
    @objc private func toggleDesktop() {
        guard let manager else { return }
        manager.setIncludesDesktop(!manager.includesDesktop)
    }
    @objc private func toggleTrash() {
        let manager = LauncherManager.shared
        manager.setIncludesTrash(!manager.includesTrash)
    }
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
    @objc private func group() { onGroup() }
    @objc private func ungroup() { onUngroup() }
    @objc private func quitApplication() { onQuit() }
    @objc private func quitLazyLauncher() { NSApp.terminate(nil) }
    @objc private func addFolderOrScript() {
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            LauncherManager.shared.createFolderOrScriptLauncher()
        }
    }
    @objc private func playArcadeGames() {
        ArcadeWindowController.shared.toggle(near: window?.frame)
    }
    @objc private func toggleArcade() {
        guard let manager else { return }
        manager.setIncludesArcade(!manager.includesArcade)
    }
    @objc private func toggleAppAudioMute() {
        let bundleID = applicationURL.flatMap { Bundle(url: $0)?.bundleIdentifier }
        AudioControlService.toggleAppMute(bundleID: bundleID)
    }
    @objc private func toggleSystemAudioMute() { AudioControlService.toggleSystemMute() }
    @objc private func setSystemVolumePreset(_ sender: NSMenuItem) {
        AudioControlService.setSystemVolume(sender.tag)
    }
    @objc private func removeWidget() { onRemove() }

    private func addAudioMenu(to menu: NSMenu) {
        let bundleID = applicationURL.flatMap { Bundle(url: $0)?.bundleIdentifier }
        let audio = submenu("Audio", symbol: "speaker.wave.2", in: menu)
        if AudioControlService.supportsDirectAppMute(bundleID: bundleID) {
            audio.addItem(item(AudioControlService.appMuteTitle(for: bundleID), #selector(toggleAppAudioMute), "speaker.slash"))
            audio.addItem(.separator())
        }
        audio.addItem(.sectionHeader(title: "System Volume"))
        audio.addItem(item("Mute / Unmute System", #selector(toggleSystemAudioMute), "speaker.slash.fill"))
        for level in [25, 50, 75, 100] {
            let preset = item("\(level)%", #selector(setSystemVolumePreset(_:)), level == 100 ? "speaker.wave.3" : "speaker.wave.2")
            preset.tag = level
            audio.addItem(preset)
        }
    }

    func updateBadge(_ value: String?) {
        badge.setValue(value, side: launcherSize.panelSide)
    }

    func updateCustomIcon(_ image: NSImage?) {
        customIcon = image
        cancelInteraction()
        updateIcon()
    }

    private func updateIcon() {
        if let customIcon {
            imageView.image = customIcon
            imageView.alphaValue = 1
        } else if let applicationURL {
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

    private func selectCurrentEffect() {
        currentEffect = effectStyle.resolve(excluding: lastRandomEffect)
        if effectStyle == .random { lastRandomEffect = currentEffect }
    }

    private func setHovered(_ hovered: Bool) {
        if !hovered { LauncherNameLabel.shared.hide(for: self) }
        guard hovered != isHovered else { return }
        isHovered = hovered
        if hovered { selectCurrentEffect() }
        // Even a quick sweep across the icon should complete one turn.
        if !hovered && rotationEnd != nil { return }
        if !hovered, let preview = hoverPreview, preview.hasExitAnimation {
            preview.fadeOut { [weak self] in self?.hidePreview() }
            return
        }
        applyInteractionAppearance()
        if hovered, !isPressed, let window, NSEvent.pressedMouseButtons == 0 {
            LauncherNameLabel.shared.show(displayName, for: self,
                                          bar: manager?.barFrame(containing: window) ?? window.frame,
                                          effects: hoverPreview?.effectBounds ?? window.frame,
                                          screen: screenFrame)
        }
    }

    private func setPressed(_ pressed: Bool) {
        guard pressed != isPressed else { return }
        isPressed = pressed
        if !pressed && currentEffect == .rotation { hidePreview(); return }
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
        let settings = settingsForEffect(effectStyle)
        rotationEnd?.cancel()
        rotationEnd = nil
        let artwork = window.convertToScreen(imageView.convert(imageView.bounds, to: nil))
        preview.show(image: image, frame: artwork, visible: screenFrame, style: currentEffect,
                     opacity: launcherOpacity * (applicationURL == nil ? 0.75 : 1), parent: window,
                     settings: settings)
        imageView.isHidden = true
        if currentEffect == .rotation {
            let duration = 0.65 / settings.speed + settings.fadeOut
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

private extension LauncherIconView {
    func addIconOptionsMenu(to menu: NSMenu) {
        let options = submenu("Icon Options", symbol: "app.badge", in: menu)
        if let manager, let recordID {
            options.addItem(item("Custom Icon…", #selector(changeIcon), "photo"))
            if customIcon != nil {
                options.addItem(item("Restore Original Icon", #selector(restoreIcon), "arrow.counterclockwise"))
            }
            let divider = item("Separator Before", #selector(toggleSeparator), "rectangle.split.2x1")
            divider.state = manager.hasSeparator(recordID) ? .on : .off
            options.addItem(divider)
            options.addItem(.separator())
        }
        if !isTrash && !isDesktop {
            options.addItem(item("Change App…", #selector(reassignApplication), "arrow.triangle.2.circlepath"))
        }
        options.addItem(item("Remove Icon", #selector(removeWidget), "trash"))
    }

    func addBarOptionsMenu(to menu: NSMenu) {
        let settings = submenu("Bar Options", symbol: "slider.horizontal.3", in: menu)
        if let manager {
            settings.addItem(.sectionHeader(title: "Active Profile"))
            for feature in BarFeature.allCases {
                let setting = item(feature.title, #selector(toggleFeature(_:)), feature.symbol)
                setting.representedObject = feature.rawValue
                setting.state = manager.activeProfile.enabled(feature) ? .on : .off
                setting.toolTip = feature.hint
                settings.addItem(setting)
            }
            settings.addItem(.separator())
        }
        settings.addItem(.sectionHeader(title: "Shortcuts"))
        let desktop = item("Show Desktop Icon", #selector(toggleDesktop), "desktopcomputer")
        desktop.state = manager?.includesDesktop == true ? .on : .off
        settings.addItem(desktop)
        let trash = item("Trash Icon", #selector(toggleTrash), "trash")
        trash.state = LauncherManager.shared.includesTrash ? .on : .off
        settings.addItem(trash)
        let arcade = item("Arcade Games Icon", #selector(toggleArcade), "gamecontroller")
        arcade.state = manager?.includesArcade == true ? .on : .off
        settings.addItem(arcade)
        settings.addItem(.separator())
        let login = LoginItemController.shared
        login.refresh()
        let start = item("Start at Login", #selector(toggleLogin), "power")
        start.state = login.needsApproval ? .mixed : (login.isEnabled ? .on : .off)
        settings.addItem(start)
    }

    @objc func toggleFeature(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let feature = BarFeature(rawValue: raw),
              let manager else { return }
        manager.setFeature(feature, enabled: !manager.activeProfile.enabled(feature))
    }

    @objc func toggleSeparator() {
        if let recordID { manager?.toggleSeparator(recordID) }
    }

    @objc func changeIcon() {
        guard let recordID, let manager else { return }
        Task { @MainActor in manager.chooseIcon(recordID) }
    }

    @objc func restoreIcon() {
        if let recordID { manager?.restoreIcon(recordID) }
    }

    func addDisplayMenu(to menu: NSMenu) {
        let targets = DisplayTarget.connected
        guard targets.count > 1 else { return }
        let displays = submenu("Move to Display", symbol: "display.2", in: menu)
        for screen in targets {
            let option = item(screen.name, #selector(selectDisplay(_:)), "display")
            option.representedObject = screen.id
            displays.addItem(option)
        }
    }

    @objc func selectDisplay(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? CGDirectDisplayID,
              let display = DisplayTarget.connected.first(where: { $0.id == id }),
              let url = applicationURL else { return }
        holdTask?.cancel()
        holdTask = Task { @MainActor [weak self] in
            let choices = await LauncherWindows.choices(for: url, includeTabs: false)
            guard !Task.isCancelled, let self, self.applicationURL == url, self.window?.isVisible == true else { return }
            guard let choices else { self.enableAccessibility(); return }
            if choices.count == 1, let move = choices.first?.move {
                let result = await move(display.id)
                result.presentFailure()
                return
            }
            let menu = NSMenu()
            menu.addItem(.sectionHeader(title: "Move to \(display.name)"))
            if choices.isEmpty { menu.addItem(.sectionHeader(title: "No open windows")) }
            let titles = LauncherWindowChoice.labels(for: choices.map(\.title))
            for (choice, title) in zip(choices, titles) {
                guard let move = choice.move else { continue }
                let row = item(title, #selector(moveWindow(_:)), choice.minimized ? "minus.rectangle" : "macwindow")
                row.representedObject = MoveRequest(displayID: display.id, action: move)
                row.toolTip = choice.title
                menu.addItem(row)
            }
            self.showBesideIcon(menu)
        }
    }

    struct MoveRequest {
        let displayID: CGDirectDisplayID
        let action: @MainActor (CGDirectDisplayID) async -> WindowMoveResult
    }

    @objc func moveWindow(_ sender: NSMenuItem) {
        guard let request = sender.representedObject as? MoveRequest else { return }
        Task { @MainActor in
            let result = await request.action(request.displayID)
            result.presentFailure()
        }
    }
}
