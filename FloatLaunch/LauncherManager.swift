import AppKit
import Combine
import Foundation

@MainActor
final class LauncherManager: ObservableObject {

    static let shared = LauncherManager()

    @Published private(set) var launchers: [LauncherRecord] = []
    @Published private(set) var persistenceError: String?

    private var controllers:
        [UUID: [String: FloatingLauncherWindowController]] = [:]

    private var screenObserver: NSObjectProtocol?
    private var hasStarted = false

    private init() {
        load()
    }

    func start() {
        guard !hasStarted else {
            return
        }

        hasStarted = true
        synchronizeWindows()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.synchronizeWindows()
            }
        }
    }

    func createLauncherFromPicker() {
        guard
            let applicationURL = ApplicationPicker.chooseApplication(),
            ApplicationSelectionValidator.accepts(applicationURL)
        else {
            return
        }

        let record = LauncherRecord(
            applicationPath: applicationURL.path
        )

        launchers.append(record)
        createWindows(for: record)
        save()
    }

    func reassignLauncher(id: UUID) {
        guard
            let applicationURL = ApplicationPicker.chooseApplication(),
            ApplicationSelectionValidator.accepts(applicationURL),
            let index = launchers.firstIndex(
                where: { $0.id == id }
            )
        else {
            return
        }

        launchers[index].applicationPath = applicationURL.path

        controllers[id]?.values.forEach {
            $0.updateApplication(applicationURL)
        }

        save()
    }

    func setSize(
        _ newSize: LauncherSize,
        for launcherID: UUID
    ) {
        guard let index = launchers.firstIndex(
            where: { $0.id == launcherID }
        ) else {
            return
        }

        launchers[index].size = newSize

        if let launcherControllers = controllers[launcherID] {
            for (screenID, controller) in launcherControllers {
                let newOrigin = controller.updateSize(newSize)

                launchers[index].positions[screenID] = SavedPosition(
                    x: newOrigin.x,
                    y: newOrigin.y
                )
            }
        }

        save()
    }

    func removeLauncher(id: UUID) {
        controllers[id]?.values.forEach {
            $0.close()
        }

        controllers[id] = nil

        launchers.removeAll {
            $0.id == id
        }

        save()
    }

    private func synchronizeWindows() {
        let currentScreenIDs = Set(
            NSScreen.screens.map(screenIdentifier)
        )

        for launcher in launchers {
            var launcherControllers =
                controllers[launcher.id] ?? [:]

            for screenID in Array(launcherControllers.keys) {
                guard !currentScreenIDs.contains(screenID) else {
                    continue
                }

                launcherControllers[screenID]?.close()
                launcherControllers[screenID] = nil
            }

            for screen in NSScreen.screens {
                let screenID = screenIdentifier(screen)

                if let existingController =
                    launcherControllers[screenID] {
                    existingController.updateScreenFrame(
                        screen.visibleFrame
                    )
                } else {
                    launcherControllers[screenID] =
                        createController(
                            for: launcher,
                            on: screen
                        )
                }
            }

            controllers[launcher.id] = launcherControllers
        }
    }

    private func createWindows(for launcher: LauncherRecord) {
        var launcherControllers:
            [String: FloatingLauncherWindowController] = [:]

        for screen in NSScreen.screens {
            let screenID = screenIdentifier(screen)

            launcherControllers[screenID] =
                createController(
                    for: launcher,
                    on: screen
                )
        }

        controllers[launcher.id] = launcherControllers
    }

    private func createController(
        for launcher: LauncherRecord,
        on screen: NSScreen
    ) -> FloatingLauncherWindowController {
        let screenID = screenIdentifier(screen)

        let position = initialPosition(
            for: launcher,
            screenID: screenID,
            screen: screen
        )

        let controller = FloatingLauncherWindowController(
            applicationURL: launcher.applicationURL,
            size: launcher.size,
            screenFrame: screen.visibleFrame,
            origin: position,
            onActivate: {
                Self.activateApplication(
                    launcher.applicationURL
                )
            },
            onReassign: { [weak self] in
                self?.reassignLauncher(id: launcher.id)
            },
            onSizeChange: { [weak self] newSize in
                self?.setSize(
                    newSize,
                    for: launcher.id
                )
            },
            onClose: { [weak self] in
                self?.removeLauncher(id: launcher.id)
            },
            onMove: { [weak self] newOrigin in
                self?.savePosition(
                    newOrigin,
                    launcherID: launcher.id,
                    screenID: screenID
                )
            }
        )

        controller.showLauncher()
        return controller
    }

    private func initialPosition(
        for launcher: LauncherRecord,
        screenID: String,
        screen: NSScreen
    ) -> NSPoint {
        let side = launcher.size.points
        let visibleFrame = screen.visibleFrame

        if let savedPosition = launcher.positions[screenID] {
            return clamp(
                NSPoint(
                    x: savedPosition.x,
                    y: savedPosition.y
                ),
                side: side,
                inside: visibleFrame
            )
        }

        let launcherIndex =
            launchers.firstIndex(
                where: { $0.id == launcher.id }
            ) ?? 0

        let offset = CGFloat(launcherIndex % 8) * 12

        return NSPoint(
            x: visibleFrame.maxX - side - 24 - offset,
            y: visibleFrame.maxY - side - 24 - offset
        )
    }

    private func savePosition(
        _ position: NSPoint,
        launcherID: UUID,
        screenID: String
    ) {
        guard let index = launchers.firstIndex(
            where: { $0.id == launcherID }
        ) else {
            return
        }

        launchers[index].positions[screenID] = SavedPosition(
            x: position.x,
            y: position.y
        )

        save()
    }

    private func clamp(
        _ position: NSPoint,
        side: CGFloat,
        inside frame: NSRect
    ) -> NSPoint {
        NSPoint(
            x: min(
                max(position.x, frame.minX),
                max(frame.minX, frame.maxX - side)
            ),
            y: min(
                max(position.y, frame.minY),
                max(frame.minY, frame.maxY - side)
            )
        )
    }

    private func screenIdentifier(_ screen: NSScreen) -> String {
        let key = NSDeviceDescriptionKey("NSScreenNumber")

        if let number =
            screen.deviceDescription[key] as? NSNumber {
            return number.stringValue
        }

        let frame = screen.frame

        return "\(frame.origin.x)-\(frame.origin.y)-\(frame.width)-\(frame.height)"
    }

    private static func activateApplication(_ url: URL) {
        ApplicationActivator.activate(url)
    }

    private func storageURL() throws -> URL {
        let applicationSupport =
            try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )

        let directory = applicationSupport
            .appendingPathComponent(
                "FloatLaunch",
                isDirectory: true
            )

        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )

        return directory.appendingPathComponent(
            "launchers.json"
        )
    }

    private func load() {
        do {
            let url = try storageURL()

            guard FileManager.default.fileExists(
                atPath: url.path
            ) else {
                return
            }

            let data = try Data(contentsOf: url)

            launchers = try JSONDecoder().decode(
                [LauncherRecord].self,
                from: data
            )

            persistenceError = nil
        } catch {
            persistenceError =
                "Unable to load saved launchers: \(error.localizedDescription)"
        }
    }

    private func save() {
        do {
            let data = try JSONEncoder().encode(launchers)

            try data.write(
                to: storageURL(),
                options: .atomic
            )

            persistenceError = nil
        } catch {
            persistenceError =
                "Unable to save launchers: \(error.localizedDescription)"
        }
    }
}
