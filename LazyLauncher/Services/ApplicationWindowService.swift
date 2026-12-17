import AppKit
import ApplicationServices

enum AccessibilityPermissionState {
    case granted
    case denied
}

@MainActor
final class ApplicationWindowService {
    typealias OpenApplication = (
        URL,
        NSWorkspace.OpenConfiguration,
        @escaping (NSRunningApplication?, Error?) -> Void
    ) -> Void

    static let shared = ApplicationWindowService()

    private var didRequestPermissionThisLaunch = false
    private let openApplicationHandler: OpenApplication
    private var opening = Set<URL>()
    private var quitting: [URL: NSRunningApplication] = [:]
    private var reopen = Set<URL>()
    var onStateChange: (() -> Void)?
    var onError: ((String) -> Void)?

    init(
        openApplication: @escaping OpenApplication = { url, configuration, completion in
            NSWorkspace.shared.openApplication(
                at: url,
                configuration: configuration,
                completionHandler: completion
            )
        }
    ) {
        openApplicationHandler = openApplication
    }

    func permissionState(prompt: Bool = false) -> AccessibilityPermissionState {
        if AXIsProcessTrusted() {
            return .granted
        }

        guard prompt, !didRequestPermissionThisLaunch else {
            return .denied
        }

        didRequestPermissionThisLaunch = true
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options) ? .granted : .denied
    }

    func activate(_ applicationURL: URL) {
        let url = applicationURL.standardizedFileURL
        if quitting[url] != nil {
            reopen.insert(url)
            return
        }
        guard opening.insert(url).inserted else { return }
        open(applicationURL, retry: true)
    }

    func isQuitting(_ url: URL) -> Bool { quitting[url.standardizedFileURL] != nil }

    func quit(_ applicationURL: URL) {
        let url = applicationURL.standardizedFileURL
        reopen.remove(url)
        guard quitting[url] == nil, let app = LauncherApplications.target(at: url),
              LauncherApplications.canQuit(app) else { return }
        guard app.terminate() else {
            report("Could not request a normal quit for \(url.lastPathComponent).")
            return
        }
        quitting[url] = app
        // A quit is asynchronous. Let the app handle unsaved documents and
        // never force termination or send a reopen to the exiting process.
        Task { @MainActor [weak self] in
            for _ in 0..<60 {
                if app.isTerminated { break }
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard let self else { return }
            self.quitting[url] = nil
            self.onStateChange?()
            guard self.reopen.remove(url) != nil else { return }
            if app.isTerminated {
                self.activate(url)
            } else {
                self.activate(app)
            }
        }
    }

    func openAccessibilitySettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    private func open(_ applicationURL: URL, retry: Bool) {
        let key = applicationURL.standardizedFileURL
        let blender = Bundle(url: applicationURL)?.bundleIdentifier == LauncherApplications.blender
        if blender, let app = LauncherApplications.target(at: applicationURL) {
            show(app, url: applicationURL)
            return
        }
        // Other apps need the normal reopen event when all windows are closed.
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.allowsRunningApplicationSubstitution = false
        configuration.promptsUserIfNeeded = false
        // Bypass a registered background render only when there is no UI.
        configuration.createsNewApplicationInstance = blender
        openApplicationHandler(applicationURL, configuration) {
            [weak self] runningApplication, error in
            Task { @MainActor in
                guard let self else { return }
                if let app = runningApplication, !app.isTerminated, error == nil {
                    if blender {
                        // Keep the request coalesced until Blender owns a window.
                        for _ in 0..<150 {
                            if app.isTerminated || LauncherApplications.windowOwners().contains(app.processIdentifier) { break }
                            try? await Task.sleep(for: .milliseconds(100))
                        }
                    }
                    self.show(app, url: applicationURL)
                    return
                }
                let failure = error as NSError?
                let stale = failure?.domain == NSOSStatusErrorDomain && [-600, -609, -10810].contains(failure?.code ?? 0)
                if retry && (stale || runningApplication?.isTerminated == true) {
                    try? await Task.sleep(for: .milliseconds(300))
                    if self.quitting[key] == nil {
                        self.open(applicationURL, retry: false)
                        return
                    }
                }
                self.opening.remove(key)
                self.onStateChange?()
                if self.quitting[key] == nil {
                    self.report(error?.localizedDescription ?? "Could not open \(applicationURL.lastPathComponent).")
                }
            }
        }
    }

    private func report(_ message: String) {
        onError?(message)
        NSSound.beep()
    }

    private func show(_ app: NSRunningApplication, url applicationURL: URL) {
        let url = applicationURL.standardizedFileURL
        opening.remove(url)
        onStateChange?()
        guard !app.isTerminated, quitting[url] == nil else { return }
        if app.bundleIdentifier == LauncherApplications.blender {
            guard LauncherApplications.windowOwners().contains(app.processIdentifier) else {
                report("Blender has not opened a window yet.")
                return
            }
            if !AXIsProcessTrusted(), !LauncherApplications.windowOwners(onScreenOnly: true).contains(app.processIdentifier) {
                Task { @MainActor [weak self] in
                    let windows = await LauncherWindows.choices(for: url)
                    guard !app.isTerminated, self?.quitting[url] == nil else { return }
                    windows?.first(where: \.minimized)?.focus()
                }
            }
        }
        restoreFirstWindow(of: app)
        activate(app)
    }

    private func restoreFirstWindow(of application: NSRunningApplication) {
        // Normal launcher clicks never prompt. Permission is requested only
        // from the explicit Accessibility controls in the manager or menu.
        guard permissionState() == .granted else {
            return
        }

        let applicationElement = AXUIElementCreateApplication(
            application.processIdentifier
        )
        AXUIElementSetMessagingTimeout(applicationElement, 0.4)
        var value: CFTypeRef?
        guard
            AXUIElementCopyAttributeValue(
                applicationElement,
                kAXWindowsAttribute as CFString,
                &value
            ) == .success,
            let windows = value as? [AXUIElement],
            let target = windows.first(where: isMinimized)
                ?? focusedWindow(of: applicationElement)
                ?? windows.first
        else {
            return
        }

        AXUIElementSetAttributeValue(
            target,
            kAXMinimizedAttribute as CFString,
            kCFBooleanFalse
        )
        AXUIElementPerformAction(target, kAXRaiseAction as CFString)
    }

    private func activate(_ application: NSRunningApplication) {
        if application.isHidden {
            application.unhide()
        }
        NSApp.yieldActivation(to: application)
        application.activate(options: [.activateAllWindows])
    }

    private func focusedWindow(of applicationElement: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            applicationElement,
            kAXFocusedWindowAttribute as CFString,
            &value
        ) == .success, let value else {
            return nil
        }
        return (value as! AXUIElement)
    }

    private func isMinimized(_ window: AXUIElement) -> Bool {
        var value: CFTypeRef?
        guard
            AXUIElementCopyAttributeValue(
                window,
                kAXMinimizedAttribute as CFString,
                &value
            ) == .success,
            let minimized = value as? Bool
        else {
            return false
        }
        return minimized
    }

}
