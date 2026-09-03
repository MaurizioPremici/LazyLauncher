import AppKit
import ApplicationServices

enum AccessibilityPermissionState {
    case granted
    case denied
}

@MainActor
final class ApplicationWindowService {
    static let shared = ApplicationWindowService()

    private var didRequestPermissionThisLaunch = false

    private init() {}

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
        guard
            let bundleIdentifier = Bundle(url: applicationURL)?.bundleIdentifier,
            let runningApplication = NSRunningApplication.runningApplications(
                withBundleIdentifier: bundleIdentifier
            ).first
        else {
            open(applicationURL)
            return
        }

        restoreFirstWindow(of: runningApplication)
        activate(runningApplication)
    }

    func quit(bundleIdentifier: String?) {
        guard let bundleIdentifier else { return }
        for application in NSRunningApplication.runningApplications(
            withBundleIdentifier: bundleIdentifier
        ) {
            application.terminate()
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

    private func open(_ applicationURL: URL) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(
            at: applicationURL,
            configuration: configuration
        ) { [weak self] runningApplication, error in
            Task { @MainActor in
                if let error {
                    NSSound.beep()
                    NSLog("Unable to open application: %@", error.localizedDescription)
                    return
                }
                if let runningApplication {
                    self?.restoreFirstWindow(of: runningApplication)
                    self?.activate(runningApplication)
                }
            }
        }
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
