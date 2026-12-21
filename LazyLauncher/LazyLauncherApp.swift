import AppKit
import Combine
import Darwin
import ServiceManagement
import SwiftUI

@main
struct LazyLauncherApp: App {

    @NSApplicationDelegateAdaptor(AppDelegate.self)
    private var appDelegate

    @StateObject private var manager =
        LauncherManager.shared

    @StateObject private var loginItem =
        LoginItemController.shared

    var body: some Scene {
        WindowGroup(
            "betterDock",
            id: "manager"
        ) {
            ContentView(
                manager: manager,
                loginItem: loginItem
            )
        }
        .defaultSize(width: 620, height: 460)
        .defaultLaunchBehavior(.suppressed)

        MenuBarExtra(
            "betterDock",
            systemImage: "square.grid.2x2"
        ) {
            StatusMenuView(
                manager: manager,
                loginItem: loginItem
            )
        }
        .menuBarExtraStyle(.menu)
    }
}

@MainActor
final class AppDelegate:
    NSObject,
    NSApplicationDelegate {

    private var instanceLock: SingleInstanceLock?
    private var isPrimaryInstance = false

    func applicationWillFinishLaunching(
        _ notification: Notification
    ) {
        if ProcessInfo.processInfo.arguments.contains("--ui-testing")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || NSClassFromString("XCTestCase") != nil {
            isPrimaryInstance = true
            return
        }

        guard let lock = SingleInstanceLock.acquire() else {
            NSApp.terminate(nil)
            return
        }

        instanceLock = lock
        isPrimaryInstance = true
    }

    func applicationDidFinishLaunching(
        _ notification: Notification
    ) {
        guard isPrimaryInstance,
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
              NSClassFromString("XCTestCase") == nil else { return }

        if !ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            NSApp.setActivationPolicy(.accessory)
        }
        LauncherManager.shared.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(
        _ sender: NSApplication
    ) -> Bool {
        false
    }

}

@MainActor
final class ManagerWindowPresenter {
    static let shared = ManagerWindowPresenter()

    private var openWindowAction: (() -> Void)?

    private init() {}

    func register(_ action: @escaping () -> Void) {
        openWindowAction = action
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: {
            $0.title == "betterDock" && !($0 is NSPanel)
        }) {
            window.makeKeyAndOrderFront(nil)
            return
        }
        openWindowAction?()
        DispatchQueue.main.async {
            NSApp.windows.first(where: {
                $0.title == "betterDock" && !($0 is NSPanel)
            })?.makeKeyAndOrderFront(nil)
        }
    }
}

struct StatusMenuView: View {

    @Environment(\.openWindow)
    private var openWindow

    @ObservedObject var manager: LauncherManager
    @ObservedObject var loginItem: LoginItemController

    var body: some View {
        Button("New Launcher…") {
            manager.createLauncherFromPicker()
        }.onAppear { loginItem.refresh() }

        Button("Add Folder / Script…") {
            manager.createFolderOrScriptLauncher()
        }

        Button("Open Manager") {
            ManagerWindowPresenter.shared.register {
                openWindow(id: "manager")
            }
            ManagerWindowPresenter.shared.show()
        }

        Button("Show Desktop") {
            DesktopActions.showDesktop()
        }

        Button("Arcade Games") {
            ArcadeWindowController.shared.toggle()
        }

        Divider()

        Menu("Profiles") {
            ForEach(manager.profiles) { profile in
                Button {
                    manager.activateProfile(id: profile.id)
                } label: {
                    if profile.id == manager.configuration.activeProfileID {
                        Label(profile.name, systemImage: "checkmark")
                    } else {
                        Text(profile.name)
                    }
                }
            }
        }

        Menu("Shortcuts") {
            Toggle("Show Desktop Icon", isOn: Binding(
                get: { manager.includesDesktop },
                set: { manager.setIncludesDesktop($0) }
            ))

            Toggle("Trash Icon", isOn: Binding(
                get: { manager.includesTrash },
                set: { manager.setIncludesTrash($0) }
            ))

            Toggle("Arcade Games Icon", isOn: Binding(
                get: { manager.includesArcade },
                set: { manager.setIncludesArcade($0) }
            ))
        }

        Divider()

        if !manager.accessibilityGranted {
            Button("Enable Accessibility…") {
                manager.requestAccessibilityPermission()
                manager.openAccessibilitySettings()
            }
        }

        if loginItem.needsApproval {
            Button("Allow in Login Items…") { loginItem.openSettings() }
        }

        Toggle(
            "Start at Login",
            isOn: Binding(
                get: { loginItem.isEnabled },
                set: { loginItem.setEnabled($0) }
            )
        )

        Button("Show App in Finder") {
            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
        }

        Divider()

        Button("Quit betterDock") {
            NSApp.terminate(nil)
        }
    }
}

@MainActor
final class LoginItemController: ObservableObject {

    static let shared = LoginItemController()

    @Published private(set) var isEnabled = false
    @Published private(set) var needsApproval = false
    @Published private(set) var errorMessage: String?

    private let status: () -> SMAppService.Status
    private let update: (Bool) throws -> Void
    let openSettings: () -> Void

    init(
        status: @escaping () -> SMAppService.Status = { SMAppService.mainApp.status },
        update: @escaping (Bool) throws -> Void = { enabled in
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        },
        openSettings: @escaping () -> Void = { SMAppService.openSystemSettingsLoginItems() }
    ) {
        self.status = status
        self.update = update
        self.openSettings = openSettings
        refresh()
    }

    func setEnabled(_ enabled: Bool) {
        do {
            errorMessage = nil
            if enabled && status() == .requiresApproval {
                openSettings()
            } else {
                try update(enabled)
                if enabled && status() == .requiresApproval { openSettings() }
            }
        } catch {
            errorMessage = "Unable to change login setting. \(error.localizedDescription)"
        }
        refresh()
    }

    func refresh() {
        let current = status()
        if isEnabled != (current == .enabled) { isEnabled = current == .enabled }
        if needsApproval != (current == .requiresApproval) { needsApproval = current == .requiresApproval }
    }
}

private final class SingleInstanceLock {

    private let fileDescriptor: Int32

    private init(fileDescriptor: Int32) {
        self.fileDescriptor = fileDescriptor
    }

    static func acquire() -> SingleInstanceLock? {
        do {
            let applicationSupport = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )

            let directory = applicationSupport.appendingPathComponent(
                "betterDock",
                isDirectory: true
            )

            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )

            let lockURL = directory.appendingPathComponent(
                "instance.lock"
            )

            let descriptor = lockURL.path.withCString {
                Darwin.open(
                    $0,
                    O_CREAT | O_RDWR,
                    S_IRUSR | S_IWUSR
                )
            }

            guard descriptor >= 0 else {
                return nil
            }

            guard Darwin.lockf(
                descriptor,
                F_TLOCK,
                0
            ) == 0 else {
                Darwin.close(descriptor)
                return nil
            }

            return SingleInstanceLock(
                fileDescriptor: descriptor
            )
        } catch {
            NSLog(
                "Unable to create the betterDock instance lock: %@",
                error.localizedDescription
            )

            return nil
        }
    }

    deinit {
        Darwin.lockf(fileDescriptor, F_ULOCK, 0)
        Darwin.close(fileDescriptor)
    }
}
