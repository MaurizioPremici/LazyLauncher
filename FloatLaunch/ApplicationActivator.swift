import AppKit
import ApplicationServices

@MainActor
enum ApplicationActivator {

    private static var didRequestAccessibilityPermission = false

    static func activate(_ applicationURL: URL) {
        if
            let bundleIdentifier = Bundle(url: applicationURL)?.bundleIdentifier,
            let runningApplication = NSRunningApplication.runningApplications(
                withBundleIdentifier: bundleIdentifier
            ).first
        {
            restoreAndActivate(runningApplication)
            return
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true

        NSWorkspace.shared.openApplication(
            at: applicationURL,
            configuration: configuration
        ) { runningApplication, error in
            Task { @MainActor in
                if let error {
                    NSSound.beep()
                    NSLog(
                        "Unable to open application: %@",
                        error.localizedDescription
                    )
                    return
                }

                if let runningApplication {
                    restoreAndActivate(runningApplication)
                }
            }
        }
    }

    private static func restoreAndActivate(
        _ runningApplication: NSRunningApplication
    ) {
        if runningApplication.isHidden {
            runningApplication.unhide()
        }

        if hasAccessibilityPermission() {
            restoreMinimizedWindow(
                processIdentifier: runningApplication.processIdentifier
            )
        }

        NSApp.yieldActivation(to: runningApplication)
        runningApplication.activate(options: [.activateAllWindows])
    }

    private static func restoreMinimizedWindow(
        processIdentifier: pid_t
    ) {
        let applicationElement = AXUIElementCreateApplication(
            processIdentifier
        )

        var windowsValue: CFTypeRef?

        guard
            AXUIElementCopyAttributeValue(
                applicationElement,
                kAXWindowsAttribute as CFString,
                &windowsValue
            ) == .success,
            let windows = windowsValue as? [AXUIElement],
            !windows.isEmpty
        else {
            return
        }

        let minimizedWindow = windows.first {
            isMinimized($0)
        }

        let targetWindow = minimizedWindow
            ?? focusedWindow(of: applicationElement)
            ?? windows.first

        guard let targetWindow else {
            return
        }

        if isMinimized(targetWindow) {
            AXUIElementSetAttributeValue(
                targetWindow,
                kAXMinimizedAttribute as CFString,
                kCFBooleanFalse
            )
        }

        AXUIElementPerformAction(
            targetWindow,
            kAXRaiseAction as CFString
        )
    }

    private static func focusedWindow(
        of applicationElement: AXUIElement
    ) -> AXUIElement? {
        var focusedWindowValue: CFTypeRef?

        guard AXUIElementCopyAttributeValue(
            applicationElement,
            kAXFocusedWindowAttribute as CFString,
            &focusedWindowValue
        ) == .success else {
            return nil
        }

        return focusedWindowValue as! AXUIElement?
    }

    private static func isMinimized(
        _ window: AXUIElement
    ) -> Bool {
        var minimizedValue: CFTypeRef?

        guard
            AXUIElementCopyAttributeValue(
                window,
                kAXMinimizedAttribute as CFString,
                &minimizedValue
            ) == .success,
            let minimized = minimizedValue as? Bool
        else {
            return false
        }

        return minimized
    }

    private static func hasAccessibilityPermission() -> Bool {
        if AXIsProcessTrusted() {
            return true
        }

        guard !didRequestAccessibilityPermission else {
            return false
        }

        didRequestAccessibilityPermission = true

        let promptKey = kAXTrustedCheckOptionPrompt
            .takeUnretainedValue() as String

        let options = [promptKey: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)

        return false
    }
}
