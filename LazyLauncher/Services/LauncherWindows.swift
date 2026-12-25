import AppKit
import ApplicationServices

struct LauncherTabChoice {
    let title: String
    let selected: Bool
    let focus: @MainActor () -> Void
}

/// Titles stay in memory only for the lifetime of the menu. Always address the
/// selected window by its accessibility element or its process and window IDs.
struct LauncherWindowChoice {
    let title: String
    let minimized: Bool
    let focus: @MainActor () -> Void
    var close: (@MainActor () -> Void)?
    var move: (@MainActor (CGDirectDisplayID) async -> WindowMoveResult)?
    var tabs: [LauncherTabChoice] = []

    static func needsPicker(_ choices: [LauncherWindowChoice]?) -> Bool {
        guard let choices else { return false }
        return choices.count > 1 || (choices.first?.tabs.count ?? 0) > 1
    }

    init(title: String, minimized: Bool, focus: @escaping @MainActor () -> Void) {
        self.title = title
        self.minimized = minimized
        self.focus = focus
    }

    static func labels(for titles: [String], fallback: String = "Window") -> [String] {
        let cleaned = titles.map { raw in
            String(raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").prefix(80))
        }
        let counts = Dictionary(grouping: cleaned, by: { $0 }).mapValues(\.count)
        var seen = [String: Int]()
        return cleaned.enumerated().map { index, text in
            guard !text.isEmpty else { return "\(fallback) \(index + 1)" }
            guard counts[text, default: 0] > 1 else { return text }
            seen[text, default: 0] += 1
            return "\(text) (\(seen[text]!))"
        }
    }
}

enum LauncherWindows {
    private static let roles = ["AXStandardWindow", "AXDialog", "AXSystemDialog"]
    static func supportsTabs(_ identifier: String) -> Bool {
        ["com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary"].contains(identifier)
    }

    // Restrict Command-N to apps where it creates a window, never a document,
    // message, transaction, etc. No keystroke is posted to the foreground app.
    private static let windowApps: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary",
        "org.chromium.Chromium", "com.brave.Browser", "com.microsoft.edgemac",
        "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition", "com.apple.Safari",
        "com.apple.SafariTechnologyPreview", "com.vivaldi.Vivaldi", "com.operasoftware.Opera",
        "com.duckduckgo.macos.browser", "com.apple.finder", "com.apple.Terminal", "com.googlecode.iterm2"
    ]

    static func canCreateWindow(for identifier: String) -> Bool { windowApps.contains(identifier) }

    enum CreationResult { case opened, needsPermission, unavailable }

    @MainActor static func newWindow(for url: URL) async -> CreationResult {
        guard let identifier = Bundle(url: url)?.bundleIdentifier, canCreateWindow(for: identifier) else {
            return .unavailable
        }
        guard !ApplicationWindowService.shared.isQuitting(url), let app = LauncherApplications.target(at: url) else {
            // A cold launch already opens a window. Never send a second request.
            ApplicationWindowService.shared.activate(url)
            return .opened
        }
        return await newWindow(in: app)
    }

    @MainActor static func newWindow(in app: NSRunningApplication) async -> CreationResult {
        guard !app.isTerminated, let identifier = app.bundleIdentifier,
              canCreateWindow(for: identifier) else { return .unavailable }
        let pid = app.processIdentifier
        var opened = false
        if AXIsProcessTrusted() {
            opened = await Task.detached(priority: .userInitiated) {
                pressNewWindow(pid: pid)
            }.value
        }
        if !opened && supportsTabs(identifier) {
            opened = await Task.detached(priority: .userInitiated) {
                chromeAppleScriptNewWindow(identifier: identifier)
            }.value
        }
        if !opened {
            return AXIsProcessTrusted() ? .unavailable : .needsPermission
        }
        guard !app.isTerminated else { return .unavailable }
        if app.isHidden { app.unhide() }
        NSApp.yieldActivation(to: app)
        app.activate(options: [.activateAllWindows])
        return .opened
    }

    private static func chromeAppleScriptNewWindow(identifier: String) -> Bool {
        let appName = chromeAppName(for: identifier)
        let script = """
            tell application "\(appName)"
                make new window
                activate
            end tell
            """
        return runOSAScript(script, timeout: 3.0) != nil
    }

    private static func pressNewWindow(pid: pid_t) -> Bool {
        let owner = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(owner, 0.6)
        guard let bar = attribute(kAXMenuBarAttribute, on: owner),
              CFGetTypeID(bar) == AXUIElementGetTypeID() else { return false }
        func children(_ item: AXUIElement) -> [AXUIElement] {
            attribute(kAXChildrenAttribute, on: item) as? [AXUIElement] ?? []
        }
        for item in children(bar as! AXUIElement) {
            guard let menu = children(item).first else { continue }
            for command in children(menu) {
                guard attribute(kAXMenuItemCmdCharAttribute, on: command) as? String == "N",
                      attribute(kAXMenuItemCmdModifiersAttribute, on: command) as? Int == 0,
                      attribute(kAXEnabledAttribute, on: command) as? Bool == true else { continue }
                return AXUIElementPerformAction(command, kAXPressAction as CFString) == .success
            }
        }
        return false
    }

    @MainActor
    static func choices(for url: URL, includeTabs: Bool = true) async -> [LauncherWindowChoice]? {
        guard let identifier = Bundle(url: url)?.bundleIdentifier else { return [] }
        let apps = LauncherApplications.running(at: url, identifier: identifier)
        guard !apps.isEmpty else { return [] }
        let pids = apps.map(\.processIdentifier)
        let showTabs = includeTabs && supportsTabs(identifier)
        if !AXIsProcessTrusted() {
            if supportsTabs(identifier) {
                return chromeAppleScriptChoices(identifier: identifier)
            }
            return nil
        }
        return await Task.detached(priority: .userInitiated) {
            let axChoices = pids.flatMap { nativeChoices(pid: $0, bundle: identifier, includeTabs: showTabs) }
            if axChoices.isEmpty && supportsTabs(identifier) {
                return chromeAppleScriptChoices(identifier: identifier) ?? []
            }
            return axChoices
        }.value
    }

    /// Synchronous quick lookup of open window titles for the right-click context menu.
    @MainActor
    static func quickContextWindows(for url: URL) -> [LauncherWindowChoice] {
        guard let identifier = Bundle(url: url)?.bundleIdentifier else { return [] }
        let apps = LauncherApplications.running(at: url, identifier: identifier)
        guard !apps.isEmpty else { return [] }
        if AXIsProcessTrusted() {
            let choices = apps.flatMap { nativeChoices(pid: $0.processIdentifier, bundle: identifier, includeTabs: false) }
            if !choices.isEmpty { return choices }
        }
        if supportsTabs(identifier) {
            return chromeAppleScriptChoices(identifier: identifier) ?? []
        }
        return []
    }

    private static func chromeAppName(for identifier: String) -> String {
        switch identifier {
        case "com.google.Chrome.beta": return "Google Chrome Beta"
        case "com.google.Chrome.canary": return "Google Chrome Canary"
        default: return "Google Chrome"
        }
    }

    private static func chromeAppleScriptChoices(identifier: String) -> [LauncherWindowChoice]? {
        let appName = chromeAppName(for: identifier)
        let script = """
            tell application "\(appName)"
                if not running then return ""
                set out to ""
                set idx to 1
                repeat with w in windows
                    set t to ""
                    try
                        set t to title of w
                    end try
                    set m to "0"
                    try
                        if minimized of w then set m to "1"
                    end try
                    set out to out & idx & "\t" & m & "\t" & t & linefeed
                    set idx to idx + 1
                end repeat
                return out
            end tell
            """
        guard let output = runOSAScript(script) else { return nil }
        var result: [LauncherWindowChoice] = []
        for line in output.split(separator: "\n") {
            let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count >= 3, let winIndex = Int(parts[0]) else { continue }
            let minimized = parts[1] == "1"
            let title = String(parts[2]).trimmingCharacters(in: .whitespacesAndNewlines)
            var choice = LauncherWindowChoice(title: title, minimized: minimized) {
                let focusScript = """
                    tell application "\(appName)"
                        try
                            set minimized of window \(winIndex) to false
                        end try
                        try
                            set index of window \(winIndex) to 1
                        end try
                        activate
                    end tell
                    """
                DispatchQueue.global(qos: .userInitiated).async { _ = runOSAScript(focusScript) }
            }
            choice.close = {
                let closeScript = "tell application \"\(appName)\" to try\nclose window \(winIndex)\nend try"
                DispatchQueue.global(qos: .userInitiated).async { _ = runOSAScript(closeScript) }
            }
            result.append(choice)
        }
        return result
    }

    private static func runOSAScript(_ source: String, timeout: TimeInterval = 1.0) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", source]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        let semaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in semaphore.signal() }
        do {
            try process.run()
            if semaphore.wait(timeout: .now() + timeout) == .timedOut {
                process.terminate()
                return nil
            }
            guard process.terminationStatus == 0 else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }

    private static func attribute(_ name: String, on element: AXUIElement) -> AnyObject? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    // Visit Chrome's tab strip only. Never descend into the page or text fields.
    private static func tabButtons(in node: AXUIElement, depth: Int = 0) -> [AXUIElement] {
        guard depth < 14, let children = attribute(kAXChildrenAttribute, on: node) as? [AXUIElement] else { return [] }
        var tabs: [AXUIElement] = []
        for child in children {
            guard let role = attribute(kAXRoleAttribute, on: child) as? String else { continue }
            if role == kAXRadioButtonRole, attribute(kAXSubroleAttribute, on: child) as? String == "AXTabButton" {
                tabs.append(child)
            } else if role == kAXTabGroupRole || role == kAXGroupRole || role == kAXScrollAreaRole || role == kAXSplitGroupRole {
                let nested = tabButtons(in: child, depth: depth + 1)
                if role == kAXTabGroupRole, !nested.isEmpty { return nested }
                tabs += nested
            }
        }
        return tabs
    }

    private static func nativeChoices(pid: pid_t, bundle: String, includeTabs: Bool) -> [LauncherWindowChoice] {
        let owner = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(owner, 0.35)
        let windows = attribute(kAXWindowsAttribute, on: owner) as? [AXUIElement] ?? []
        return windows.compactMap { window in
            guard let kind = attribute(kAXSubroleAttribute, on: window) as? String,
                  roles.contains(kind) else { return nil }
            let title = attribute(kAXTitleAttribute, on: window) as? String ?? ""
            let minimized = attribute(kAXMinimizedAttribute, on: window) as? Bool ?? false
            var choice = LauncherWindowChoice(title: title, minimized: minimized) {
                guard let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier == bundle,
                      attribute(kAXRoleAttribute, on: window) != nil else { return }
                if app.isHidden { app.unhide() }
                if attribute(kAXMinimizedAttribute, on: window) as? Bool == true {
                    AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
                }
                NSApp.yieldActivation(to: app)
                app.activate(options: [.activateAllWindows])
                AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
                AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            }
            choice.move = { displayID in
                let screens = DisplayTarget.connected
                guard let target = screens.first(where: { $0.id == displayID }) else { return .disconnected }
                guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated,
                      app.bundleIdentifier == bundle else { return .unavailable }
                if app.isHidden { app.unhide() }
                let result = await Task.detached(priority: .userInitiated) {
                    DesktopActions.move(window: window, to: target, screens: screens)
                }.value
                if result == .moved { AXUIElementPerformAction(window, kAXRaiseAction as CFString) }
                return result
            }
            if includeTabs {
                let raise = choice.focus
                choice.tabs = tabButtons(in: window).map { button in
                    let name = attribute(kAXTitleAttribute, on: button) as? String ?? ""
                    let selected = attribute(kAXValueAttribute, on: button) as? Bool ?? false
                    return LauncherTabChoice(title: name, selected: selected) {
                        guard NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == bundle,
                              attribute(kAXSubroleAttribute, on: button) as? String == "AXTabButton" else { return }
                        raise()
                        if AXUIElementPerformAction(button, kAXPressAction as CFString) != .success { NSSound.beep() }
                    }
                }
            }
            if let button = closeButton(for: window), attribute(kAXEnabledAttribute, on: button) as? Bool == true {
                choice.close = {
                    guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated,
                          app.bundleIdentifier == bundle, let button = closeButton(for: window),
                          attribute(kAXEnabledAttribute, on: button) as? Bool == true else { NSSound.beep(); return }
                    if app.isHidden { app.unhide() }
                    NSApp.yieldActivation(to: app)
                    app.activate(options: [.activateAllWindows])
                    if AXUIElementPerformAction(button, kAXPressAction as CFString) != .success { NSSound.beep() }
                }
            }
            return choice
        }
    }

    private static func closeButton(for window: AXUIElement) -> AXUIElement? {
        guard let value = attribute(kAXCloseButtonAttribute, on: window),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
}
