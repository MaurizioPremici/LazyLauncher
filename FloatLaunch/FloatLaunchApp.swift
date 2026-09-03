import AppKit
import Combine
import Darwin
import ServiceManagement
import SwiftUI

@main
struct FloatLaunchApp: App {

    @NSApplicationDelegateAdaptor(AppDelegate.self)
    private var appDelegate

    @StateObject private var manager =
        LauncherManager.shared

    @StateObject private var loginItem =
        LoginItemController.shared

    var body: some Scene {
        WindowGroup(
            "FloatLaunch",
            id: "manager"
        ) {
            ContentView(
                manager: manager,
                loginItem: loginItem
            )
        }
        .defaultSize(width: 620, height: 460)

        MenuBarExtra(
            "FloatLaunch",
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
        guard isPrimaryInstance else {
            return
        }

        NSApp.setActivationPolicy(.accessory)
        LauncherManager.shared.start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(
        _ sender: NSApplication
    ) -> Bool {
        false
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
        }

        Button("Show Manager") {
            openWindow(id: "manager")
            NSApp.activate(ignoringOtherApps: true)
        }

        Divider()

        Toggle(
            "Open at Login",
            isOn: Binding(
                get: {
                    loginItem.isEnabled
                },
                set: {
                    loginItem.setEnabled($0)
                }
            )
        )

        Divider()

        Button("Quit FloatLaunch") {
            NSApp.terminate(nil)
        }
    }
}

@MainActor
final class LoginItemController: ObservableObject {

    static let shared = LoginItemController()

    @Published private(set) var isEnabled = false
    @Published private(set) var errorMessage: String?

    private init() {
        refresh()
    }

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }

            errorMessage = nil
        } catch {
            errorMessage =
                "Unable to change login setting: \(error.localizedDescription)"
        }

        refresh()
    }

    private func refresh() {
        isEnabled =
            SMAppService.mainApp.status == .enabled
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
                "FloatLaunch",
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
                "Unable to create the FloatLaunch instance lock: %@",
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
