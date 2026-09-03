
import AppKit

@MainActor
final class FloatingLauncherWindowController:
    NSWindowController {

    private let launcherView: LauncherIconView

    init(
        applicationURL: URL,
        size: LauncherSize,
        screenFrame: NSRect,
        origin: NSPoint,
        onActivate: @escaping @MainActor () -> Void,
        onReassign: @escaping @MainActor () -> Void,
        onSizeChange:
            @escaping @MainActor (LauncherSize) -> Void,
        onClose: @escaping @MainActor () -> Void,
        onMove: @escaping @MainActor (NSPoint) -> Void
    ) {
        let side = size.points

        launcherView = LauncherIconView(
            frame: NSRect(
                origin: .zero,
                size: NSSize(width: side, height: side)
            ),
            applicationURL: applicationURL,
            launcherSize: size,
            screenFrame: screenFrame,
            onActivate: onActivate,
            onReassign: onReassign,
            onSizeChange: onSizeChange,
            onClose: onClose,
            onMove: onMove
        )

        let panel = NSPanel(
            contentRect: NSRect(
                origin: origin,
                size: NSSize(width: side, height: side)
            ),
            styleMask: [
                .borderless,
                .nonactivatingPanel
            ],
            backing: .buffered,
            defer: false
        )

        panel.contentView = launcherView
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true

        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary
        ]

        super.init(window: panel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func showLauncher() {
        window?.orderFrontRegardless()
    }

    func updateApplication(_ url: URL) {
        launcherView.updateApplication(url)
    }

    func updateSize(_ size: LauncherSize) -> NSPoint {
        guard let window else {
            return .zero
        }

        let oldFrame = window.frame
        let newSide = size.points

        let newOrigin = NSPoint(
            x: oldFrame.minX,
            y: oldFrame.maxY - newSide
        )

        window.setFrame(
            NSRect(
                origin: newOrigin,
                size: NSSize(
                    width: newSide,
                    height: newSide
                )
            ),
            display: true,
            animate: true
        )

        launcherView.updateSize(size)
        return newOrigin
    }

    func updateScreenFrame(_ frame: NSRect) {
        launcherView.updateScreenFrame(frame)
    }
}

@MainActor
private final class LauncherIconView: NSView {

    private var applicationURL: URL
    private var launcherSize: LauncherSize
    private var screenFrame: NSRect

    private let imageView: NSImageView

    private let onActivate: @MainActor () -> Void
    private let onReassign: @MainActor () -> Void
    private let onSizeChange:
        @MainActor (LauncherSize) -> Void
    private let onClose: @MainActor () -> Void
    private let onMove: @MainActor (NSPoint) -> Void

    private var mouseDownLocation = NSPoint.zero
    private var initialWindowOrigin = NSPoint.zero
    private var didDrag = false

    init(
        frame: NSRect,
        applicationURL: URL,
        launcherSize: LauncherSize,
        screenFrame: NSRect,
        onActivate: @escaping @MainActor () -> Void,
        onReassign: @escaping @MainActor () -> Void,
        onSizeChange:
            @escaping @MainActor (LauncherSize) -> Void,
        onClose: @escaping @MainActor () -> Void,
        onMove: @escaping @MainActor (NSPoint) -> Void
    ) {
        self.applicationURL = applicationURL
        self.launcherSize = launcherSize
        self.screenFrame = screenFrame
        self.onActivate = onActivate
        self.onReassign = onReassign
        self.onSizeChange = onSizeChange
        self.onClose = onClose
        self.onMove = onMove
        self.imageView = NSImageView(frame: frame)

        super.init(frame: frame)

        imageView.imageScaling =
            .scaleProportionallyUpOrDown

        imageView.autoresizingMask = [
            .width,
            .height
        ]

        addSubview(imageView)
        updateIcon()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        self
    }

    override func acceptsFirstMouse(
        for event: NSEvent?
    ) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownLocation = NSEvent.mouseLocation
        initialWindowOrigin =
            window?.frame.origin ?? .zero

        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window else {
            return
        }

        let currentLocation = NSEvent.mouseLocation

        let movementX =
            currentLocation.x - mouseDownLocation.x

        let movementY =
            currentLocation.y - mouseDownLocation.y

        if abs(movementX) > 3 || abs(movementY) > 3 {
            didDrag = true
        }

        guard didDrag else {
            return
        }

        let requestedOrigin = NSPoint(
            x: initialWindowOrigin.x + movementX,
            y: initialWindowOrigin.y + movementY
        )

        window.setFrameOrigin(
            clampedOrigin(requestedOrigin)
        )
    }

    override func mouseUp(with event: NSEvent) {
        if didDrag {
            if let origin = window?.frame.origin {
                onMove(origin)
            }

            return
        }

        onActivate()
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = createContextMenu()

        menu.popUp(
            positioning: nil,
            at: convert(
                event.locationInWindow,
                from: nil
            ),
            in: self
        )
    }

    func updateApplication(_ url: URL) {
        applicationURL = url
        updateIcon()
    }

    func updateSize(_ size: LauncherSize) {
        launcherSize = size
    }

    func updateScreenFrame(_ frame: NSRect) {
        screenFrame = frame

        guard let window else {
            return
        }

        window.setFrameOrigin(
            clampedOrigin(window.frame.origin)
        )
    }

    private func createContextMenu() -> NSMenu {
        let menu = NSMenu()

        let newLauncherItem = NSMenuItem(
            title: "New Launcher…",
            action: #selector(createNewLauncher),
            keyEquivalent: ""
        )

        newLauncherItem.target = self
        menu.addItem(newLauncherItem)
        menu.addItem(.separator())

        let reassignItem = NSMenuItem(
            title: "Reassign Application…",
            action: #selector(reassignApplication),
            keyEquivalent: ""
        )

        reassignItem.target = self
        menu.addItem(reassignItem)
        menu.addItem(.separator())

        let sizeItem = NSMenuItem(
            title: "Size",
            action: nil,
            keyEquivalent: ""
        )

        let sizeMenu = NSMenu()

        let smallItem = NSMenuItem(
            title: "Small",
            action: #selector(selectSmallSize),
            keyEquivalent: ""
        )

        smallItem.target = self

        let mediumItem = NSMenuItem(
            title: "Medium",
            action: #selector(selectMediumSize),
            keyEquivalent: ""
        )

        mediumItem.target = self

        switch launcherSize {
        case .small:
            smallItem.state = .on
        case .medium:
            mediumItem.state = .on
        }

        sizeMenu.addItem(smallItem)
        sizeMenu.addItem(mediumItem)

        menu.setSubmenu(
            sizeMenu,
            for: sizeItem
        )

        menu.addItem(sizeItem)
        menu.addItem(.separator())

        let closeItem = NSMenuItem(
            title: "Close Widget",
            action: #selector(closeWidget),
            keyEquivalent: ""
        )

        closeItem.target = self
        menu.addItem(closeItem)

        return menu
    }

    @objc
    private func createNewLauncher() {
        // Let the contextual menu finish closing before presenting NSOpenPanel.
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            LauncherManager.shared.createLauncherFromPicker()
        }
    }

    @objc
    private func reassignApplication() {
        onReassign()
    }

    @objc
    private func selectSmallSize() {
        onSizeChange(.small)
    }

    @objc
    private func selectMediumSize() {
        onSizeChange(.medium)
    }

    @objc
    private func closeWidget() {
        onClose()
    }

    private func updateIcon() {
        imageView.image = NSWorkspace.shared.icon(
            forFile: applicationURL.path
        )
    }

    private func clampedOrigin(
        _ requestedOrigin: NSPoint
    ) -> NSPoint {
        let side = launcherSize.points

        return NSPoint(
            x: min(
                max(requestedOrigin.x, screenFrame.minX),
                max(
                    screenFrame.minX,
                    screenFrame.maxX - side
                )
            ),
            y: min(
                max(requestedOrigin.y, screenFrame.minY),
                max(
                    screenFrame.minY,
                    screenFrame.maxY - side
                )
            )
        )
    }
}
