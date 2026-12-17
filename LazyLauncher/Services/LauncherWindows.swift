import AppKit
import ApplicationServices

/// Titles stay in memory only for the lifetime of the menu. Always address the
/// selected window by its accessibility element or its process and window IDs.
struct LauncherWindowChoice {
    let title: String
    let minimized: Bool
    let focus: @MainActor () -> Void
    var close: (@MainActor () -> Void)?

    init(title: String, minimized: Bool, focus: @escaping @MainActor () -> Void) {
        self.title = title
        self.minimized = minimized
        self.focus = focus
    }

    static func labels(for titles: [String]) -> [String] {
        let cleaned = titles.map { raw in
            String(raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").prefix(80))
        }
        let counts = Dictionary(grouping: cleaned, by: { $0 }).mapValues(\.count)
        var seen = [String: Int]()
        return cleaned.enumerated().map { index, text in
            guard !text.isEmpty else { return "Window \(index + 1)" }
            guard counts[text, default: 0] > 1 else { return text }
            seen[text, default: 0] += 1
            return "\(text) (\(seen[text]!))"
        }
    }
}

enum LauncherWindows {
    private static let roles = ["AXStandardWindow", "AXDialog", "AXSystemDialog"]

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

    @MainActor private static var helper: URL? {
        guard let url = NSRunningApplication.runningApplications(withBundleIdentifier: "org.hammerspoon.Hammerspoon")
            .first?.bundleURL?.appendingPathComponent("Contents/Frameworks/hs/hs"),
              FileManager.default.isExecutableFile(atPath: url.path) else { return nil }
        return url
    }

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
        let trusted = AXIsProcessTrusted()
        let helperURL = helper
        guard trusted || helperURL != nil else { return .needsPermission }
        let opened = await Task.detached(priority: .userInitiated) {
            if trusted { return pressNewWindow(pid: pid) }
            guard let helperURL else { return false }
            let command = """
            local app=hs.application.applicationForPID(\(pid))
            if not app or app:bundleID()~="\(identifier)" then return false end
            local bar=hs.axuielement.applicationElement(app):attributeValue("AXMenuBar")
            if not bar then return false end
            for _,item in ipairs(bar:attributeValue("AXChildren") or {}) do
              local menu=(item:attributeValue("AXChildren") or {})[1]
              if menu then
                for _,entry in ipairs(menu:attributeValue("AXChildren") or {}) do
                  if entry:attributeValue("AXMenuItemCmdChar")=="N" and
                     entry:attributeValue("AXMenuItemCmdModifiers")==0 and entry:attributeValue("AXEnabled") then
                    return not not entry:performAction("AXPress")
                  end
                end
              end
            end
            return false
            """
            guard let data = run(helperURL, command) else { return false }
            return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == "true"
        }.value
        guard opened, !app.isTerminated else { return .unavailable }
        if app.isHidden { app.unhide() }
        NSApp.yieldActivation(to: app)
        app.activate(options: [])
        return .opened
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
    static func choices(for url: URL) async -> [LauncherWindowChoice]? {
        guard let identifier = Bundle(url: url)?.bundleIdentifier else { return [] }
        let apps = LauncherApplications.running(at: url, identifier: identifier)
        guard !apps.isEmpty else { return [] }
        let pids = apps.map(\.processIdentifier)
        if AXIsProcessTrusted() {
            return await Task.detached(priority: .userInitiated) {
                pids.flatMap { nativeChoices(pid: $0, bundle: identifier) }
            }.value
        }
        // An optional, already-running local Hammerspoon instance can perform
        // this user-initiated operation when the launcher has no AX permission.
        guard let url = helper else { return nil }
        return await Task.detached(priority: .userInitiated) {
            helperChoices(pids: pids, bundle: identifier, url: url)
        }.value
    }

    private static func attribute(_ name: String, on element: AXUIElement) -> AnyObject? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func nativeChoices(pid: pid_t, bundle: String) -> [LauncherWindowChoice] {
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
                app.activate(options: [])
                AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
                AXUIElementPerformAction(window, kAXRaiseAction as CFString)
            }
            if let button = closeButton(for: window), attribute(kAXEnabledAttribute, on: button) as? Bool == true {
                choice.close = {
                    guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated,
                          app.bundleIdentifier == bundle, let button = closeButton(for: window),
                          attribute(kAXEnabledAttribute, on: button) as? Bool == true else { NSSound.beep(); return }
                    if app.isHidden { app.unhide() }
                    NSApp.yieldActivation(to: app)
                    app.activate(options: [])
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

    private struct Entry: Decodable {
        let pid: Int32
        let id: UInt32
        let title: String
        let minimized: Bool
        let closable: Bool
    }

    private static func helperChoices(pids: [pid_t], bundle: String, url: URL) -> [LauncherWindowChoice]? {
        let ids = pids.map(String.init).joined(separator: ",")
        let command = """
        local result = {}
        for _,pid in ipairs({\(ids)}) do
          local app=hs.application.applicationForPID(pid)
          if app then
            local ax=hs.axuielement.applicationElement(app)
            for _,el in ipairs(ax:attributeValue("AXWindows") or {}) do
              local kind=el:attributeValue("AXSubrole")
              if kind=="AXStandardWindow" or kind=="AXDialog" or kind=="AXSystemDialog" then
                local w=el:asHSWindow()
                if w and w:id() then
                  local button=el:attributeValue("AXCloseButton")
                  local closable=button and button:attributeValue("AXEnabled") or false
                  table.insert(result,{pid=pid,id=w:id(),title=w:title() or "",minimized=w:isMinimized(),closable=closable})
                end
              end
            end
          end
        end
        return #result==0 and "[]" or hs.json.encode(result)
        """
        guard let data = run(url, command), let entries = try? JSONDecoder().decode([Entry].self, from: data)
        else { return nil }
        return entries.filter { pids.contains($0.pid) }.map { entry in
            @MainActor func perform(close: Bool) {
                guard NSRunningApplication(processIdentifier: entry.pid)?.bundleIdentifier == bundle else { return }
                let operation = """
                local app=hs.application.applicationForPID(\(entry.pid))
                if not app then return end
                for _,el in ipairs(hs.axuielement.applicationElement(app):attributeValue("AXWindows") or {}) do
                  local w=el:asHSWindow()
                  if w and w:id()==\(entry.id) then
                    if app:isHidden() then app:unhide() end
                    if w:isMinimized() then w:unminimize() end
                    w:focus()
                    if \(close ? "true" : "false") then
                      local button=el:attributeValue("AXCloseButton")
                      if button and button:attributeValue("AXEnabled") then button:performAction("AXPress") end
                    end
                    return
                  end
                end
                """
                DispatchQueue.global(qos: .userInitiated).async { _ = run(url, operation) }
            }
            var choice = LauncherWindowChoice(title: entry.title, minimized: entry.minimized) { perform(close: false) }
            if entry.closable { choice.close = { perform(close: true) } }
            return choice
        }
    }

    private static func run(_ url: URL, _ command: String) -> Data? {
        let task = Process(), output = Pipe()
        task.executableURL = url
        task.arguments = ["-q", "-t", "2", "-c", command]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = output
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            return task.terminationStatus == 0 ? data : nil
        } catch { return nil }
    }
}
