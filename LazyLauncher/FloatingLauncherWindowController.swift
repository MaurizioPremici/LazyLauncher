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
        screenFrame: NSRect,
        origin: NSPoint,
        onActivate: @escaping @MainActor () -> Void,
        onReassign: @escaping @MainActor () -> Void,
        onSizeChange: @escaping @MainActor (LauncherSize) -> Void,
        onOpacityChange: @escaping @MainActor (Double) -> Void,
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
            screenFrame: screenFrame,
            onActivate: onActivate,
            onReassign: onReassign,
            onSizeChange: onSizeChange,
            onOpacityChange: onOpacityChange,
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
    private var screenFrame: NSRect
    private let imageView: NSImageView

    private let onActivate: @MainActor () -> Void
    private let onReassign: @MainActor () -> Void
    private let onSizeChange: @MainActor (LauncherSize) -> Void
    private let onOpacityChange: @MainActor (Double) -> Void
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
    private var tracking: NSTrackingArea?

    init(
        frame: NSRect,
        applicationURL: URL?,
        displayName: String,
        launcherSize: LauncherSize,
        launcherOpacity: Double,
        screenFrame: NSRect,
        onActivate: @escaping @MainActor () -> Void,
        onReassign: @escaping @MainActor () -> Void,
        onSizeChange: @escaping @MainActor (LauncherSize) -> Void,
        onOpacityChange: @escaping @MainActor (Double) -> Void,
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
        self.screenFrame = screenFrame
        self.onActivate = onActivate
        self.onReassign = onReassign
        self.onSizeChange = onSizeChange
        self.onOpacityChange = onOpacityChange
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
        super.init(frame: frame)

        wantsLayer = true
        layer?.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.autoresizingMask = [.width, .height]
        imageView.toolTip = displayName
        addSubview(imageView)
        updateIcon()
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
        setHovered(false)
        onDragBy(delta)
    }

    override func mouseUp(with event: NSEvent) {
        if didDrag {
            onDragEnded()
        } else {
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
        updateTrackingAreas()
    }

    func updateScreenFrame(_ frame: NSRect) { screenFrame = frame }

    func updateOpacity(_ opacity: Double) {
        launcherOpacity = LauncherRecord.clampedOpacity(opacity)
    }

    private func createContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(item("New Launcher…", #selector(createNewLauncher)))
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
    @objc private func openApplication() { onActivate() }
    @objc private func reassignApplication() { onReassign() }
    @objc private func selectSmallSize() { onSizeChange(.small) }
    @objc private func selectMediumSize() { onSizeChange(.medium) }
    @objc private func opacityChanged(_ sender: NSSlider) {
        launcherOpacity = LauncherRecord.clampedOpacity(sender.doubleValue)
        onOpacityChange(launcherOpacity)
    }
    @objc private func group() { onGroup() }
    @objc private func ungroup() { onUngroup() }
    @objc private func quitApplication() { onQuit() }
    @objc private func removeWidget() { onRemove() }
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
        guard let layer else { return }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            imageView.animator().alphaValue = hovered ? 0.82 : 1
            return
        }

        let animation = CABasicAnimation(keyPath: "transform")
        animation.duration = 0.14
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        animation.fromValue = layer.presentation()?.transform ?? layer.transform
        let scale: CGFloat = hovered ? 1.07 : 1
        let lift: CGFloat = hovered ? 3 : 0
        var transform = CATransform3DMakeScale(scale, scale, 1)
        transform = CATransform3DTranslate(transform, 0, lift, 0)
        layer.transform = transform
        animation.toValue = transform
        layer.add(animation, forKey: "hover")
    }
}
