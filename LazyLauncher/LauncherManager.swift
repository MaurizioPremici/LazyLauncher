import AppKit
import Combine
import Foundation
import UniformTypeIdentifiers

@MainActor
final class LauncherManager: ObservableObject {
    static let shared = LauncherManager()

    @Published private(set) var configuration: LauncherConfiguration
    @Published private(set) var persistenceError: String?
    @Published private(set) var actionError: String?

    var profiles: [ProfileRecord] { configuration.profiles }
    var activeProfile: ProfileRecord { configuration.activeProfile }
    var launchers: [LauncherRecord] {
        configuration.launchers.filter { $0.profileID == configuration.activeProfileID }
    }
    var accessibilityGranted: Bool {
        windowService.permissionState() == .granted
    }

    private let store: ConfigurationStore
    private let resolver: ApplicationResolver
    private let windowService: ApplicationWindowService
    private var controllers: [UUID: [String: FloatingLauncherWindowController]] = [:]
    private var observers: [NSObjectProtocol] = []
    private var hasStarted = false
    private var trashTimer: Timer?
    private var trashWasFull = false
    var includesTrash: Bool { configuration.trashLauncher != nil }
    var includesDesktop: Bool { configuration.desktopLauncher != nil }
    var includesArcade: Bool { configuration.arcadeLauncher != nil }

    func setIncludesArcade(_ include: Bool) {
        guard include != includesArcade else { return }
        if include, let record = configuration.addArcade() {
            createWindows(for: record)
            persistControllerPositions(for: [record.id])
            save()
        } else if let record = configuration.arcadeLauncher {
            removeLauncherImmediately(id: record.id)
        }
    }

    private func seedDefaultArcadeIconIfNeeded() {
        let key = "LazyLauncher.DidSeedArcadeIcon.v1"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        guard !includesArcade, var record = configuration.addArcade() else { return }
        // Place at the far right of every connected screen by default (still movable).
        let currentMembers = launchers
        for screen in NSScreen.screens {
            let vf = screen.visibleFrame
            let keyName = screenIdentifier(screen)
            if let rightmost = currentMembers.compactMap({ $0.positions[keyName] }).max(by: { $0.x < $1.x }) {
                record.positions[keyName] = SavedPosition(x: min(rightmost.x + Double(record.size.panelSide), Double(vf.maxX - record.size.panelSide - 8)), y: rightmost.y)
            } else {
                record.positions[keyName] = SavedPosition(x: Double(vf.maxX - record.size.panelSide - 16), y: Double(vf.minY + 16))
            }
        }
        if let idx = configuration.launchers.firstIndex(where: { $0.id == record.id }) {
            configuration.launchers[idx] = record
        }
        save()
    }
    private let surfaces = BarSurfaces()
    private var badgeTask: Task<Void, Never>?
    private var idleTask: Task<Void, Never>?
    private var dimmed = false
    private var menuDepth = 0
    private var customIcons: [UUID: NSImage] = [:]
    private var iconStore: CustomIconStore {
        CustomIconStore(directory: store.configurationURL.deletingLastPathComponent().appendingPathComponent("Icons"))
    }

    private init(
        store: ConfigurationStore = ConfigurationStore(),
        resolver: ApplicationResolver = ApplicationResolver(),
        windowService: ApplicationWindowService? = nil
    ) {
        self.store = store
        self.resolver = resolver
        self.windowService = windowService ?? .shared

        if ProcessInfo.processInfo.arguments.contains("--reset-configuration") {
            try? FileManager.default.removeItem(at: store.configurationURL)
        }

        do {
            configuration = try store.load()
        } catch {
            configuration = .empty
            persistenceError = "Unable to load configuration: \(error.localizedDescription)"
        }
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        for launcher in configuration.launchers {
            customIcons[launcher.id] = iconStore.image(for: launcher.id)
        }
        windowService.onStateChange = { [weak self] in self?.refreshRunningStates() }
        windowService.onError = { [weak self] in self?.actionError = $0 }
        windowService.onBlenderAccessNeeded = { ManagerWindowPresenter.shared.show() }
        if let app = NSWorkspace.shared.frontmostApplication { windowService.didActivate(app) }
        seedDefaultArcadeIconIfNeeded()
        synchronizeWindows()

        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.synchronizeWindows() }
        })

        for name in [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification
        ] {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(
                forName: name,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                let activated = notification.name == NSWorkspace.didActivateApplicationNotification
                    ? notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication : nil
                Task { @MainActor [weak self] in
                    if let activated { self?.windowService.didActivate(activated) }
                    self?.refreshRunningStates()
                }
            })
        }
    }

    func createLauncherFromPicker() {
        guard
            let url = ApplicationPicker.chooseApplication(),
            ApplicationSelectionValidator.accepts(url)
        else { return }

        let record = LauncherRecord(
            profileID: configuration.activeProfileID,
            applicationPath: url.path,
            bundleIdentifier: Bundle(url: url)?.bundleIdentifier,
            size: configuration.preferredSize ?? .small,
            effectStyle: configuration.defaultEffect
        )
        configuration.launchers.append(record)
        createWindows(for: record)
        save()
    }

    func setIncludesTrash(_ include: Bool) {
        guard include != includesTrash else { return }
        if include, let record = configuration.addTrash() {
            createWindows(for: record)
            persistControllerPositions(for: [record.id])
            save()
            monitorTrash()
        } else if let record = configuration.trashLauncher {
            removeLauncherImmediately(id: record.id)
        }
    }

    func setIncludesDesktop(_ include: Bool) {
        guard include != includesDesktop else { return }
        if include, let record = configuration.addDesktop() {
            createWindows(for: record)
            persistControllerPositions(for: [record.id])
            save()
        } else if let record = configuration.desktopLauncher {
            removeLauncherImmediately(id: record.id)
        }
    }

    private func monitorTrash() {
        trashTimer?.invalidate()
        trashTimer = nil
        guard includesTrash else { return }
        trashWasFull = LauncherArtwork.trashIsFull
        let timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshTrash() }
        }
        timer.tolerance = 1
        trashTimer = timer
    }

    func refreshTrash() {
        guard let id = configuration.trashLauncher?.id else { return }
        let full = LauncherArtwork.trashIsFull
        guard trashWasFull != full else { return }
        trashWasFull = full
        controllers[id]?.values.forEach { $0.updateApplication(LauncherRecord.trashURL, displayName: "Trash") }
        objectWillChange.send()
    }

    func reassignLauncher(id: UUID) {
        guard configuration.trashLauncher?.id != id,
              configuration.desktopLauncher?.id != id,
              configuration.arcadeLauncher?.id != id else { return }
        guard
            let url = ApplicationPicker.chooseApplication(),
            ApplicationSelectionValidator.accepts(url),
            let index = launcherIndex(id)
        else { return }

        configuration.launchers[index].applicationPath = url.path
        configuration.launchers[index].bundleIdentifier = Bundle(url: url)?.bundleIdentifier
        if customIcons[id] != nil { restoreIcon(id) }
        controllers[id]?.values.forEach {
            $0.updateBadge(nil)
            $0.updateApplication(url, displayName: configuration.launchers[index].applicationName)
            $0.updateRunningState(isApplicationRunning(configuration.launchers[index]))
        }
        save()
    }

    @discardableResult
    func createProfile(named name: String) -> Bool {
        guard configuration.createProfile(named: name) != nil else { return false }
        profileDidChange()
        return true
    }

    @discardableResult
    func renameProfile(id: UUID, to name: String) -> Bool {
        guard configuration.renameProfile(id: id, to: name) else { return false }
        save()
        return true
    }

    @discardableResult
    func deleteProfile(id: UUID) -> Bool {
        let removed = configuration.launchers.filter { $0.profileID == id }
        guard configuration.deleteProfile(id: id) else { return false }
        for record in removed { deleteCustomIcon(record.id) }
        profileDidChange()
        return true
    }

    func activateProfile(id: UUID) {
        guard configuration.activeProfileID != id else { return }
        guard configuration.activateProfile(id: id) else { return }
        profileDidChange()
    }

    func activateLauncher(id: UUID) {
        guard let url = resolvedURL(for: id) else {
            actionError = "The linked application could not be found. Reassign this launcher."
            NSSound.beep()
            return
        }
        actionError = nil
        if configuration.desktopLauncher?.id == id {
            DesktopActions.showDesktop()
            return
        }
        if configuration.arcadeLauncher?.id == id {
            ArcadeWindowController.shared.toggle()
            return
        }
        if configuration.trashLauncher?.id == id {
            if !NSWorkspace.shared.open(url) {
                actionError = "Finder could not open the Trash."
                NSSound.beep()
            }
            return
        }
        if let record = configuration.launchers.first(where: { $0.id == id }) {
            if record.isFolder {
                if !NSWorkspace.shared.open(url) {
                    actionError = "Finder could not open \(record.applicationName)."
                    NSSound.beep()
                }
                return
            }
            if record.isScript {
                runScript(at: url)
                return
            }
        }
        windowService.activate(url)
    }

    func createFolderOrScriptLauncher() {
        guard let url = ApplicationPicker.chooseFolderOrScript() else { return }
        let path = url.standardizedFileURL.path
        let first = launchers.first
        let group = launchers.allSatisfy { $0.groupID == first?.groupID } ? first?.groupID : nil
        let record = LauncherRecord(
            profileID: configuration.activeProfileID,
            applicationPath: path,
            bundleIdentifier: nil,
            size: configuration.preferredSize ?? first?.size ?? .small,
            groupID: group,
            groupOrder: group == nil ? nil : launchers.count,
            opacity: first?.opacity ?? 1,
            effectStyle: configuration.defaultEffect
        )
        configuration.launchers.append(record)
        createWindows(for: record)
        save()
    }

    private func runScript(at url: URL) {
        let ext = url.pathExtension.lowercased()
        if ext == "command" {
            NSWorkspace.shared.open(url)
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let process = Process()
            switch ext {
            case "py":
                process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
                process.arguments = [url.path]
            case "scpt":
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                process.arguments = [url.path]
            case "zsh":
                process.executableURL = URL(fileURLWithPath: "/bin/zsh")
                process.arguments = [url.path]
            default:
                process.executableURL = URL(fileURLWithPath: "/bin/bash")
                process.arguments = [url.path]
            }
            do {
                try process.run()
                process.waitUntilExit()
                if process.terminationStatus != 0 {
                    DispatchQueue.main.async {
                        self?.actionError = "Script exited with code \(process.terminationStatus)."
                        NSSound.beep()
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self?.actionError = "Unable to run script: \(error.localizedDescription)"
                    NSSound.beep()
                }
            }
        }
    }

    func quitApplication(for launcherID: UUID) {
        guard configuration.trashLauncher?.id != launcherID, configuration.desktopLauncher?.id != launcherID,
              let url = resolvedURL(for: launcherID) else { return }
        actionError = nil
        windowService.quit(url)
    }

    func requestAccessibilityPermission() {
        _ = windowService.permissionState(prompt: true)
        objectWillChange.send()
    }

    func openAccessibilitySettings() {
        windowService.openAccessibilitySettings()
    }

    func isApplicationRunning(_ launcher: LauncherRecord) -> Bool {
        guard let identifier = launcher.bundleIdentifier else { return false }
        return !LauncherApplications.running(at: launcher.applicationURL, identifier: identifier).isEmpty
    }

    func setSize(_ size: LauncherSize, for id: UUID, scope: IconScope, on screenID: String? = nil) {
        guard configuration.launchers.contains(where: {
            let current = screenID.map($0.size(for:)) ?? $0.size
            return (scope == .allIcons || $0.id == id) && current != size
        }) else { return }
        persistControllerPositions(for: launchers.map(\.id))
        configuration.resize(to: size, for: id, scope: scope, screens: visibleAreas, on: screenID)
        for record in launchers {
            for (display, controller) in controllers[record.id] ?? [:] {
                if let screenID, display != screenID { continue }
                guard let p = record.positions[display] else { continue }
                let resolvedSize = record.size(for: display)
                let side = resolvedSize.panelSide
                let rect = NSRect(x: p.x, y: p.y, width: side, height: side)
                if scope == .allIcons || record.id == id {
                    controller.updateSize(resolvedSize, frame: rect)
                } else if controller.frame?.origin != rect.origin {
                    controller.setOrigin(rect.origin)
                }
            }
        }
        redrawBar()
        save()
    }

    private func arrange(_ layout: LauncherLayout, for id: UUID, on screenID: String) {
        guard let index = launcherIndex(id),
              let screen = NSScreen.screens.first(where: { screenIdentifier($0) == screenID }) else { return }
        let group = configuration.launchers[index].groupID
        let ids = launchers.filter { $0.groupID == group }.map(\.id)
        guard ids.count > 1 else { return }
        let members = ids.compactMap { controllers[$0]?[screenID] }
        let separators = Set(ids.indices.filter { hasSeparator(ids[$0]) })
        let frames = layout.arrange(members.compactMap(\.frame), in: screen.visibleFrame, separators: separators)
        for (controller, frame) in zip(members, frames) { controller.setOrigin(frame.origin) }
        persistControllerPositions(for: ids, only: screenID)
        redrawBar()
        save()
    }

    func setOpacity(_ opacity: Double, for launcherID: UUID, scope: IconScope, on screenID: String? = nil) {
        guard launcherIndex(launcherID) != nil else { return }
        let changed = configuration.setOpacity(opacity, for: launcherID, scope: scope, on: screenID)
        guard !changed.isEmpty else { return }
        for id in changed {
            if let screenID {
                controllers[id]?[screenID]?.updateOpacity(opacity)
            } else {
                controllers[id]?.values.forEach { $0.updateOpacity(opacity) }
            }
        }
        save()
    }

    func adjust(_ parameter: EffectParameter, to value: Double, for id: UUID, scope: IconScope) {
        configuration.adjust(parameter, to: value, for: id, scope: scope)
        save()
    }

    func setEffect(_ style: LauncherEffectStyle, for id: UUID, scope: IconScope, on screenID: String? = nil) {
        configuration.setEffect(style, for: id, scope: scope, on: screenID)
        for (key, windows) in controllers where scope == .allIcons || key == id {
            if let screenID {
                windows[screenID]?.updateEffectStyle(style)
            } else {
                windows.values.forEach { $0.updateEffectStyle(style) }
            }
        }
        save()
    }

    func canGroup(_ launcherID: UUID) -> Bool {
        guard
            let index = launcherIndex(launcherID),
            configuration.launchers[index].groupID == nil
        else { return false }
        return launchers.filter { $0.groupID == nil }.count >= 2
    }

    func groupAllVisibleLaunchers(on screenID: String) {
        let ids = launchers.filter { $0.groupID == nil }.map(\.id)
        let current = ids.compactMap { controllers[$0]?[screenID]?.frame }
        guard current.count == ids.count else { return }
        let ordered = LauncherLayout.visualOrder(current).map { ids[$0] }
        guard configuration.groupLaunchers(orderedIDs: ordered, profileID: configuration.activeProfileID) != nil
        else { return }

        let separators = Set(ids.indices.filter { hasSeparator(ids[$0]) })
        for (display, area) in visibleAreas {
            let frames = ids.compactMap { controllers[$0]?[display]?.frame }
            guard frames.count == ids.count else { continue }
            let aligned = LauncherLayout.alignedGroup(frames, in: area, separators: separators)
            for (id, frame) in zip(ids, aligned) { controllers[id]?[display]?.setOrigin(frame.origin) }
        }
        persistControllerPositions(for: ids)
        redrawBar()
        save()
    }

    func ungroupLauncher(id: UUID) {
        guard
            let index = launcherIndex(id),
            let groupID = configuration.launchers[index].groupID
        else { return }

        let memberIDs = groupMemberIDs(groupID)
        configuration.ungroup(groupID: groupID)
        persistControllerPositions(for: memberIDs)
        save()
    }

    func removeLauncher(id: UUID) {
        let duration = controllers[id]?.values
            .map { $0.animateRemoval() }
            .max() ?? 0
        guard duration > 0 else {
            removeLauncherImmediately(id: id)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            self?.removeLauncherImmediately(id: id)
        }
    }

    private func removeLauncherImmediately(id: UUID) {
        let removedTrash = configuration.trashLauncher?.id == id
        let groupID = launcherIndex(id).flatMap { configuration.launchers[$0].groupID }
        controllers[id]?.values.forEach { $0.close() }
        controllers[id] = nil
        configuration.launchers.removeAll { $0.id == id }
        deleteCustomIcon(id)
        redrawBar()
        if removedTrash { monitorTrash() }

        if let groupID {
            let remaining = groupMemberIDs(groupID)
            if remaining.count == 1, let remainingIndex = launcherIndex(remaining[0]) {
                configuration.launchers[remainingIndex].groupID = nil
                configuration.launchers[remainingIndex].groupOrder = nil
            } else {
                normalizeGroupOrder(groupID)
            }
        }
        save()
    }

    private func profileDidChange() {
        controllers.values.flatMap(\.values).forEach { $0.close() }
        controllers.removeAll()
        synchronizeWindows()
        save()
    }

    private var visibleAreas: [String: CGRect] {
        Dictionary(uniqueKeysWithValues: NSScreen.screens.map {
            (screenIdentifier($0), $0.visibleFrame)
        })
    }

    private func synchronizeWindows() {
        if persistenceError == nil, configuration.compactLegacyBars(screens: visibleAreas) {
            save()
        }
        let visibleIDs = Set(launchers.map(\.id))
        for id in Array(controllers.keys) where !visibleIDs.contains(id) {
            controllers[id]?.values.forEach { $0.close() }
            controllers[id] = nil
        }

        let currentScreenIDs = Set(NSScreen.screens.map(screenIdentifier))
        for launcher in launchers {
            var launcherControllers = controllers[launcher.id] ?? [:]
            for screenID in Array(launcherControllers.keys)
            where !currentScreenIDs.contains(screenID) {
                launcherControllers[screenID]?.close()
                launcherControllers[screenID] = nil
            }

            for screen in NSScreen.screens {
                let screenID = screenIdentifier(screen)
                if let controller = launcherControllers[screenID] {
                    controller.updateScreenFrame(screen.visibleFrame)
                } else {
                    launcherControllers[screenID] = createController(for: launcher, on: screen)
                }
            }
            controllers[launcher.id] = launcherControllers
        }
        monitorTrash()
        updateBarFeatures()
    }

    private func createWindows(for launcher: LauncherRecord) {
        var result: [String: FloatingLauncherWindowController] = [:]
        for screen in NSScreen.screens {
            result[screenIdentifier(screen)] = createController(for: launcher, on: screen)
        }
        controllers[launcher.id] = result
        redrawBar()
        barActivity()
    }

    private func createController(
        for launcher: LauncherRecord,
        on screen: NSScreen
    ) -> FloatingLauncherWindowController {
        let screenID = screenIdentifier(screen)
        let controller = FloatingLauncherWindowController(
            applicationURL: resolvedURL(for: launcher.id),
            displayName: launcher.applicationName,
            size: launcher.size(for: screenID),
            opacity: launcher.opacity(for: screenID),
            effectStyle: launcher.effectStyle(for: screenID),
            settingsForEffect: { [weak self] style in
                self?.configuration.settings(for: launcher.id, style: style) ?? HoverSettings()
            },
            onAdjustment: { [weak self] parameter, value, scope in
                self?.adjust(parameter, to: value, for: launcher.id, scope: scope)
            },
            isRunning: isApplicationRunning(launcher),
            screenFrame: screen.visibleFrame,
            origin: initialPosition(for: launcher, screenID: screenID, screen: screen),
            profiles: { [weak self] in self?.profiles ?? [] },
            activeProfileID: { [weak self] in
                self?.configuration.activeProfileID ?? launcher.profileID
            },
            onShowManager: { ManagerWindowPresenter.shared.show() },
            onProfileSelect: { [weak self] in self?.activateProfile(id: $0) },
            onActivate: { [weak self] in self?.activateLauncher(id: launcher.id) },
            onReassign: { [weak self] in self?.reassignLauncher(id: launcher.id) },
            onSizeChange: { [weak self] in self?.setSize($0, for: launcher.id, scope: $1, on: screenID) },
            onLayout: { [weak self] in self?.arrange($0, for: launcher.id, on: screenID) },
            onOpacityChange: { [weak self] in self?.setOpacity($0, for: launcher.id, scope: $1, on: screenID) },
            onEffectStyleChange: { [weak self] in
                self?.setEffect($0, for: launcher.id, scope: $1, on: screenID)
            },
            canGroup: { [weak self] in self?.canGroup(launcher.id) ?? false },
            isGrouped: { [weak self] in
                guard let self, let index = self.launcherIndex(launcher.id) else { return false }
                return self.configuration.launchers[index].groupID != nil
            },
            onGroup: { [weak self] in self?.groupAllVisibleLaunchers(on: screenID) },
            onUngroup: { [weak self] in self?.ungroupLauncher(id: launcher.id) },
            canQuit: { [weak self] in
                guard let self, let index = self.launcherIndex(launcher.id) else { return false }
                let record = self.configuration.launchers[index]
                guard !record.isShortcut, let app = LauncherApplications.target(at: record.applicationURL) else { return false }
                return LauncherApplications.canQuit(app)
            },
            onQuit: { [weak self] in self?.quitApplication(for: launcher.id) },
            onRemove: { [weak self] in self?.removeLauncher(id: launcher.id) },
            onDragBy: { [weak self] in self?.moveLauncher(id: launcher.id, screenID: screenID, by: $0) },
            onDragEnded: { [weak self] in self?.finishMoving(id: launcher.id) }
        )
        controller.bind(manager: self, id: launcher.id, image: customIcons[launcher.id])
        controller.showLauncher()
        return controller
    }

    private func refreshRunningStates() {
        for launcher in launchers {
            let running = isApplicationRunning(launcher)
            controllers[launcher.id]?.values.forEach {
                $0.updateRunningState(running)
            }
        }
        objectWillChange.send()
    }

    private func moveLauncher(id: UUID, screenID: String, by requestedDelta: NSPoint) {
        guard !activeProfile.enabled(.lockPosition), let index = launcherIndex(id) else { return }
        let groupID = configuration.launchers[index].groupID
        let ids = groupID.map(groupMemberIDs) ?? [id]
        let activeControllers = ids.compactMap { controllers[$0]?[screenID] }
        guard
            !activeControllers.isEmpty,
            let screen = NSScreen.screens.first(where: { screenIdentifier($0) == screenID })
        else { return }

        let frames = activeControllers.compactMap(\.frame)
        guard
            let minX = frames.map(\.minX).min(), let maxX = frames.map(\.maxX).max(),
            let minY = frames.map(\.minY).min(), let maxY = frames.map(\.maxY).max()
        else { return }

        let visible = screen.visibleFrame
        let delta = NSPoint(
            x: min(max(requestedDelta.x, visible.minX - minX), visible.maxX - maxX),
            y: min(max(requestedDelta.y, visible.minY - minY), visible.maxY - maxY)
        )
        activeControllers.forEach { $0.move(by: delta) }
        redrawBar()
    }

    private func finishMoving(id: UUID) {
        guard !activeProfile.enabled(.lockPosition), let index = launcherIndex(id) else { return }
        let ids = configuration.launchers[index].groupID.map(groupMemberIDs) ?? [id]
        persistControllerPositions(for: ids)
        save()
    }

    private func groupMemberIDs(_ groupID: UUID) -> [UUID] {
        configuration.launchers
            .filter { $0.groupID == groupID }
            .sorted { ($0.groupOrder ?? 0) < ($1.groupOrder ?? 0) }
            .map(\.id)
    }

    private func normalizeGroupOrder(_ groupID: UUID) {
        for (order, id) in groupMemberIDs(groupID).enumerated() {
            if let index = launcherIndex(id) {
                configuration.launchers[index].groupOrder = order
            }
        }
    }

    private func initialPosition(
        for launcher: LauncherRecord,
        screenID: String,
        screen: NSScreen
    ) -> NSPoint {
        let side = launcher.size.panelSide
        let frame = screen.visibleFrame
        if let saved = launcher.positions[screenID] {
            return clamp(NSPoint(x: saved.x, y: saved.y), side: side, inside: frame)
        }
        if launcher.isShortcut {
            let frames = launchers.filter { $0.id != launcher.id }.compactMap { controllers[$0.id]?[screenID]?.frame }
            if let origin = LauncherLayout.extraOrigin(beside: frames, side: side, in: frame) { return origin }
        }
        let index = launchers.firstIndex(where: { $0.id == launcher.id }) ?? 0
        let largest = launchers.map { $0.size.panelSide }.max() ?? side
        let rowPitch = largest + LauncherLayout.vertical.gap
        let columnPitch = largest + LauncherLayout.horizontal.gap
        let rows = max(1, Int((frame.height - 24) / rowPitch))
        return clamp(NSPoint(
            x: frame.maxX - side - 24 - CGFloat(index / rows) * columnPitch,
            y: frame.maxY - side - 24 - CGFloat(index % rows) * rowPitch
        ), side: side, inside: frame)
    }

    private func persistControllerPositions(for ids: [UUID], only displayID: String? = nil) {
        for id in ids {
            guard let index = launcherIndex(id) else { continue }
            for (screenID, controller) in controllers[id] ?? [:] {
                if let displayID, displayID != screenID { continue }
                guard let origin = controller.frame?.origin else { continue }
                configuration.launchers[index].positions[screenID] = SavedPosition(
                    x: origin.x,
                    y: origin.y
                )
            }
        }
    }

    private func resolvedURL(for launcherID: UUID) -> URL? {
        guard let index = launcherIndex(launcherID) else { return nil }
        let launcher = configuration.launchers[index]
        if launcher.isShortcut { return launcher.applicationURL }
        guard let url = resolver.resolve(
            path: launcher.applicationPath,
            bundleIdentifier: launcher.bundleIdentifier
        ) else { return nil }
        if url.path != launcher.applicationPath {
            configuration.launchers[index].applicationPath = url.path
            save()
        }
        return url
    }

    private func launcherIndex(_ id: UUID) -> Int? {
        configuration.launchers.firstIndex(where: { $0.id == id })
    }

    private func save() {
        do {
            try store.save(configuration)
            persistenceError = nil
        } catch {
            persistenceError = "Unable to save configuration: \(error.localizedDescription)"
        }
    }

    private func screenIdentifier(_ screen: NSScreen) -> String {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        if let number = screen.deviceDescription[key] as? NSNumber {
            return number.stringValue
        }
        let frame = screen.frame
        return "\(frame.origin.x)-\(frame.origin.y)-\(frame.width)-\(frame.height)"
    }

    private func clamp(_ position: NSPoint, side: CGFloat, inside frame: NSRect) -> NSPoint {
        NSPoint(
            x: min(max(position.x, frame.minX), max(frame.minX, frame.maxX - side)),
            y: min(max(position.y, frame.minY), max(frame.minY, frame.maxY - side))
        )
    }
}

extension LauncherManager {
    func setFeature(_ feature: BarFeature, enabled: Bool) {
        guard activeProfile.enabled(feature) != enabled else { return }
        configuration.setFeature(feature, enabled: enabled)
        if feature == .runningIndicators {
            for windows in controllers.values { windows.values.forEach { $0.updateRunningIndicator() } }
        } else {
            updateBarFeatures()
        }
        save()
        if feature == .badges && enabled && !accessibilityGranted {
            requestAccessibilityPermission()
        }
    }

    private func updateBarFeatures() {
        redrawBar()
        barActivity()
        badgeTask?.cancel()
        for windows in controllers.values { windows.values.forEach { $0.updateBadge(nil) } }
        guard activeProfile.enabled(.badges) else { return }
        badgeTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let records = self?.launchers else { return }
                let ids = Set(records.compactMap(\.bundleIdentifier))
                let badges = await DockBadges.read(for: ids)
                guard !Task.isCancelled else { return }
                for record in records {
                    let label = record.bundleIdentifier.flatMap { badges[$0] }
                    self?.controllers[record.id]?.values.forEach { $0.updateBadge(label) }
                }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    func trackingMenu(_ tracking: Bool) {
        menuDepth = max(0, menuDepth + (tracking ? 1 : -1))
        barActivity()
    }

    func barActivity() {
        idleTask?.cancel()
        changeDimming(false)
        guard activeProfile.enabled(.autoDim), menuDepth == 0 else { return }
        idleTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled, let self else { return }
            let point = NSEvent.mouseLocation
            guard !self.controllers.values.contains(where: {
                $0.values.contains { $0.frame?.contains(point) == true }
            }) else { return }
            self.changeDimming(true)
        }
    }

    private func changeDimming(_ value: Bool) {
        guard value != dimmed else { return }
        dimmed = value
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : (value ? 0.42 : 0.12)
            for record in launchers {
                for controller in controllers[record.id]?.values ?? [:].values {
                    controller.window?.animator().alphaValue = record.opacity * (value ? 0.40 : 1)
                }
            }
            surfaces.setDimmed(value)
        }
    }

    func hasSeparator(_ id: UUID) -> Bool {
        guard let index = launcherIndex(id) else { return false }
        return configuration.launchers[index].hasSeparator
    }

    func toggleSeparator(_ id: UUID) {
        guard let index = launcherIndex(id) else { return }
        configuration.launchers[index].separatorBefore = !configuration.launchers[index].hasSeparator
        for (screenID, area) in visibleAreas {
            let ids = launchers.map(\.id).filter { controllers[$0]?[screenID]?.frame != nil }
            let frames = ids.compactMap { controllers[$0]?[screenID]?.frame }
            guard let selected = ids.firstIndex(of: id),
                  let members = LauncherLayout.runs(frames).first(where: { $0.contains(selected) }) else { continue }
            let run = members.map { frames[$0] }
            let separated = Set(members.indices.filter { hasSeparator(ids[members[$0]]) })
            let packed = LauncherLayout.direction(of: run).arrange(run, in: area, separators: separated)
            for (item, rect) in zip(members, packed) { controllers[ids[item]]?[screenID]?.setOrigin(rect.origin) }
            persistControllerPositions(for: members.map { ids[$0] }, only: screenID)
        }
        redrawBar()
        save()
    }

    func barFrame(containing window: NSWindow) -> CGRect {
        guard let screen = window.screen else { return window.frame }
        let key = screenIdentifier(screen)
        let windows = launchers.compactMap { controllers[$0.id]?[key]?.window }
        guard let index = windows.firstIndex(where: { $0 === window }),
              let run = LauncherLayout.runs(windows.map(\.frame)).first(where: { $0.contains(index) })
        else { return window.frame }
        return run.reduce(CGRect.null) { $0.union(windows[$1].frame) }
    }

    private func redrawBar() {
        let glass = activeProfile.enabled(.glass)
        let records = launchers
        var decorations: [BarDecoration] = []
        if glass || records.contains(where: \.hasSeparator) {
            for screen in NSScreen.screens {
                let key = screenIdentifier(screen)
                let placed = records.filter { controllers[$0.id]?[key]?.frame != nil }
                let frames = placed.compactMap { controllers[$0.id]?[key]?.frame }
                let separated = Set(placed.indices.filter { placed[$0].hasSeparator })
                decorations += BarDecoration.make(frames: frames, separators: separated,
                                                  glass: glass, screen: screen.frame)
            }
        }
        surfaces.update(decorations, dimmed: dimmed)
    }

    func customIcon(_ id: UUID) -> NSImage? { customIcons[id] }

    func chooseIcon(_ id: UUID) {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = CustomIconStore.supportedTypes
        picker.message = "Choose an SVG, PNG, JPEG or another supported image."
        picker.canChooseDirectories = false
        picker.allowsMultipleSelection = false
        picker.title = "Custom Icon"
        picker.prompt = "Use Icon"
        NSApp.activate(ignoringOtherApps: true)
        guard picker.runModal() == .OK, let url = picker.url, launcherIndex(id) != nil else { return }
        do {
            let image = try iconStore.save(url, for: id)
            customIcons[id] = image
            controllers[id]?.values.forEach { $0.updateCustomIcon(image) }
            objectWillChange.send()
        } catch { NSAlert(error: error).runModal() }
    }

    func restoreIcon(_ id: UUID) {
        do {
            try iconStore.remove(id)
            customIcons[id] = nil
            controllers[id]?.values.forEach { $0.updateCustomIcon(nil) }
            objectWillChange.send()
        } catch { NSAlert(error: error).runModal() }
    }

    private func deleteCustomIcon(_ id: UUID) {
        guard customIcons.removeValue(forKey: id) != nil else { return }
        do { try iconStore.remove(id) } catch { actionError = error.localizedDescription }
    }
}
