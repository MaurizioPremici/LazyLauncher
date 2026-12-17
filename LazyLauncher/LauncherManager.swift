import AppKit
import Combine
import Foundation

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
        windowService.onStateChange = { [weak self] in self?.refreshRunningStates() }
        windowService.onError = { [weak self] in self?.actionError = $0 }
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
            ) { [weak self] _ in
                Task { @MainActor [weak self] in self?.refreshRunningStates() }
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

    private func monitorTrash() {
        trashTimer?.invalidate()
        trashTimer = nil
        guard let id = configuration.trashLauncher?.id else { return }
        trashWasFull = LauncherArtwork.trashIsFull
        let timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.configuration.trashLauncher?.id == id else { return }
                let full = LauncherArtwork.trashIsFull
                guard self.trashWasFull != full else { return }
                self.trashWasFull = full
                self.controllers[id]?.values.forEach { $0.updateApplication(LauncherRecord.trashURL, displayName: "Trash") }
                self.objectWillChange.send()
            }
        }
        timer.tolerance = 1
        trashTimer = timer
    }

    func reassignLauncher(id: UUID) {
        guard configuration.trashLauncher?.id != id else { return }
        guard
            let url = ApplicationPicker.chooseApplication(),
            ApplicationSelectionValidator.accepts(url),
            let index = launcherIndex(id)
        else { return }

        configuration.launchers[index].applicationPath = url.path
        configuration.launchers[index].bundleIdentifier = Bundle(url: url)?.bundleIdentifier
        controllers[id]?.values.forEach {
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
        guard configuration.deleteProfile(id: id) else { return false }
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
        if configuration.trashLauncher?.id == id {
            if !NSWorkspace.shared.open(url) {
                actionError = "Finder could not open the Trash."
                NSSound.beep()
            }
            return
        }
        windowService.activate(url)
    }

    func quitApplication(for launcherID: UUID) {
        guard configuration.trashLauncher?.id != launcherID, let url = resolvedURL(for: launcherID) else { return }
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

    func setSize(_ size: LauncherSize, for id: UUID, scope: IconScope) {
        guard configuration.launchers.contains(where: {
            (scope == .allIcons || $0.id == id) && $0.size != size
        }) else { return }
        persistControllerPositions(for: launchers.map(\.id))
        configuration.resize(to: size, for: id, scope: scope, screens: visibleAreas)
        for record in launchers {
            for (display, controller) in controllers[record.id] ?? [:] {
                guard let p = record.positions[display] else { continue }
                let side = record.size.panelSide
                let rect = NSRect(x: p.x, y: p.y, width: side, height: side)
                if scope == .allIcons || record.id == id {
                    controller.updateSize(record.size, frame: rect)
                } else if controller.frame?.origin != rect.origin {
                    controller.setOrigin(rect.origin)
                }
            }
        }
        save()
    }

    private func arrange(_ layout: LauncherLayout, for id: UUID, on screenID: String) {
        guard let index = launcherIndex(id),
              let screen = NSScreen.screens.first(where: { screenIdentifier($0) == screenID }) else { return }
        let group = configuration.launchers[index].groupID
        let ids = launchers.filter { $0.groupID == group }.map(\.id)
        guard ids.count > 1 else { return }
        let members = ids.compactMap { controllers[$0]?[screenID] }
        let frames = layout.arrange(members.compactMap(\.frame), in: screen.visibleFrame)
        for (controller, frame) in zip(members, frames) { controller.setOrigin(frame.origin) }
        persistControllerPositions(for: ids, only: screenID)
        save()
    }

    func setOpacity(_ opacity: Double, for launcherID: UUID, scope: IconScope) {
        guard launcherIndex(launcherID) != nil else { return }
        let changed = configuration.setOpacity(opacity, for: launcherID, scope: scope)
        guard !changed.isEmpty else { return }
        for id in changed {
            controllers[id]?.values.forEach { $0.updateOpacity(opacity) }
        }
        save()
    }

    func adjust(_ parameter: EffectParameter, to value: Double, for id: UUID, scope: IconScope) {
        configuration.adjust(parameter, to: value, for: id, scope: scope)
        save()
    }

    func setEffect(_ style: LauncherEffectStyle, for id: UUID, scope: IconScope) {
        configuration.setEffect(style, for: id, scope: scope)
        for (key, windows) in controllers where scope == .allIcons || key == id {
            windows.values.forEach { $0.updateEffectStyle(style) }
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
        let candidates = launchers.filter { $0.groupID == nil }
        persistControllerPositions(for: candidates.map(\.id))
        let orderedIDs = candidates.sorted {
            let leftX = controllers[$0.id]?[screenID]?.frame?.minX ?? 0
            let rightX = controllers[$1.id]?[screenID]?.frame?.minX ?? 0
            return leftX < rightX
        }.map(\.id)

        guard configuration.groupLaunchers(
            orderedIDs: orderedIDs,
            profileID: configuration.activeProfileID
        ) != nil else { return }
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
    }

    private func createWindows(for launcher: LauncherRecord) {
        var result: [String: FloatingLauncherWindowController] = [:]
        for screen in NSScreen.screens {
            result[screenIdentifier(screen)] = createController(for: launcher, on: screen)
        }
        controllers[launcher.id] = result
    }

    private func createController(
        for launcher: LauncherRecord,
        on screen: NSScreen
    ) -> FloatingLauncherWindowController {
        let screenID = screenIdentifier(screen)
        let controller = FloatingLauncherWindowController(
            applicationURL: resolvedURL(for: launcher.id),
            displayName: launcher.applicationName,
            size: launcher.size,
            opacity: launcher.opacity,
            effectStyle: launcher.effectStyle,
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
            onSizeChange: { [weak self] in self?.setSize($0, for: launcher.id, scope: $1) },
            onLayout: { [weak self] in self?.arrange($0, for: launcher.id, on: screenID) },
            onOpacityChange: { [weak self] in self?.setOpacity($0, for: launcher.id, scope: $1) },
            onEffectStyleChange: { [weak self] in
                self?.setEffect($0, for: launcher.id, scope: $1)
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
                guard !record.isTrash, let app = LauncherApplications.target(at: record.applicationURL) else { return false }
                return LauncherApplications.canQuit(app)
            },
            onQuit: { [weak self] in self?.quitApplication(for: launcher.id) },
            onRemove: { [weak self] in self?.removeLauncher(id: launcher.id) },
            onDragBy: { [weak self] in self?.moveLauncher(id: launcher.id, screenID: screenID, by: $0) },
            onDragEnded: { [weak self] in self?.finishMoving(id: launcher.id) }
        )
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
        guard let index = launcherIndex(id) else { return }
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
    }

    private func finishMoving(id: UUID) {
        guard let index = launcherIndex(id) else { return }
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
        if launcher.isTrash {
            let frames = launchers.filter { !$0.isTrash }.compactMap { controllers[$0.id]?[screenID]?.frame }
            if let origin = LauncherLayout.extraOrigin(beside: frames, side: side, in: frame) { return origin }
        }
        let index = launchers.firstIndex(where: { $0.id == launcher.id }) ?? 0
        let pitch = (launchers.map { $0.size.panelSide }.max() ?? side) + LauncherLayout.gap
        let rows = max(1, Int((frame.height - 24) / pitch))
        return clamp(NSPoint(
            x: frame.maxX - side - 24 - CGFloat(index / rows) * pitch,
            y: frame.maxY - side - 24 - CGFloat(index % rows) * pitch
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
        if launcher.isTrash { return launcher.applicationURL }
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
