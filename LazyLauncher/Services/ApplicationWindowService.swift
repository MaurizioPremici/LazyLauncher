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
    private var lastBlender: NSRunningApplication?
    private var opening = Set<URL>()
    private var quitting: [URL: NSRunningApplication] = [:]
    private var reopen = Set<URL>()
    var onStateChange: (() -> Void)?
    var onError: ((String) -> Void)?
    var onBlenderAccessNeeded: (() -> Void)?

    func didActivate(_ application: NSRunningApplication) {
        guard application.bundleIdentifier == LauncherApplications.blender else { return }
        lastBlender = application
    }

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
        if blender {
            let registered = LauncherApplications.registered(at: applicationURL, identifier: LauncherApplications.blender)
            if !registered.isEmpty {
                guard let windows = LauncherApplications.windowSnapshot() else {
                    opening.remove(key)
                    report("Could not check the open Blender windows. Try again.")
                    return
                }
                let recent = lastBlender.flatMap { $0.isTerminated ? nil : $0.processIdentifier }
                if let pid = windows.target(registered: registered.map(\.processIdentifier),
                                            active: registered.first(where: \.isActive)?.processIdentifier,
                                            recent: recent),
                   let app = registered.first(where: { $0.processIdentifier == pid }) {
                    bringBlenderForward(app, url: key, visible: windows.visible.contains(pid))
                    return
                }
            }
        } else if let bundleID = Bundle(url: applicationURL)?.bundleIdentifier {
            // When multiple instances share the same bundle (e.g. Chrome + headless/automation
            // Chrome processes with zero windows), activate an instance that actually owns a window.
            let registered = LauncherApplications.registered(at: applicationURL, identifier: bundleID)
            if registered.count > 1,
               let windows = LauncherApplications.windowSnapshot(),
               let pid = windows.target(registered: registered.map(\.processIdentifier),
                                        active: registered.first(where: \.isActive)?.processIdentifier,
                                        recent: nil),
               let app = registered.first(where: { $0.processIdentifier == pid }) {
                show(app, url: applicationURL)
                return
            }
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

    private func bringBlenderForward(_ app: NSRunningApplication, url: URL, visible: Bool) {
        guard !app.isTerminated else { opening.remove(url); return }
        let wasHidden = app.isHidden
        if wasHidden { app.unhide() }
        if !visible { restoreFirstWindow(of: app) }
        let sent = activate(app)
        // Activation can succeed with every window still minimized. Allow an
        // unhide, a restore animation or a Space change to finish first.
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                self.opening.remove(url)
                self.onStateChange?()
            }
            guard !visible || !sent else { return }
            let delay = wasHidden || self.permissionState() == .granted ? 500 : 160
            try? await Task.sleep(for: .milliseconds(delay))
            let pid = app.processIdentifier
            guard !app.isTerminated, self.quitting[url] == nil,
                  let windows = LauncherApplications.windowSnapshot(), windows.owners.contains(pid),
                  !windows.visible.contains(pid) || !sent else { return }

            // A bundle-wide reopen can go to the wrong Blender instance.
            // Only use it for the first registered process and check the reply.
            let registered = LauncherApplications.registered(at: url, identifier: LauncherApplications.blender)
            guard registered.first == app else {
                self.blenderRestoreFailed()
                return
            }
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            config.createsNewApplicationInstance = false
            config.allowsRunningApplicationSubstitution = false
            config.promptsUserIfNeeded = false
            let reopened: Bool = await withCheckedContinuation { continuation in
                self.openApplicationHandler(url, config) { result, error in
                    continuation.resume(returning: result?.processIdentifier == pid && error == nil)
                }
            }
            guard !app.isTerminated, self.quitting[url] == nil else { return }
            guard reopened else { self.blenderRestoreFailed(); return }
            try? await Task.sleep(for: .milliseconds(650))
            if !app.isTerminated, self.quitting[url] == nil,
               let state = LauncherApplications.windowSnapshot(),
               state.owners.contains(pid), !state.visible.contains(pid) {
                self.blenderRestoreFailed()
            }
        }
    }

    private func blenderRestoreFailed() {
        if permissionState() == .denied {
            onError?("Enable Accessibility to restore this Blender window directly. Then click its icon again.")
            onBlenderAccessNeeded?()
        } else {
            report("Blender didn’t restore its window. Use Show Windows to select it.")
        }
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
            let windows = value as? [AXUIElement]
        else {
            return
        }

        let focused = focusedWindow(of: applicationElement)
        let target: AXUIElement?
        if let focused, !isMinimized(focused) {
            target = focused
        } else {
            target = windows.first(where: { !isMinimized($0) })
                ?? windows.first(where: isMinimized)
                ?? windows.first
        }
        guard let target else {
            return
        }

        if isMinimized(target) {
            AXUIElementSetAttributeValue(
                target,
                kAXMinimizedAttribute as CFString,
                kCFBooleanFalse
            )
        }
        AXUIElementPerformAction(target, kAXRaiseAction as CFString)
    }

    @discardableResult
    private func activate(_ application: NSRunningApplication) -> Bool {
        if application.isHidden {
            application.unhide()
        }
        NSApp.yieldActivation(to: application)
        return application.activate(options: [.activateAllWindows]) || application.isActive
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
