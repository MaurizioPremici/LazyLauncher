import AppKit
import ApplicationServices

/// Titles stay in memory only for the lifetime of the menu. Always address the
/// selected window by its accessibility element or its process and window IDs.
struct LauncherWindowChoice {
    let title: String
    let minimized: Bool
    let focus: @MainActor () -> Void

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

    @MainActor
    static func choices(for url: URL) async -> [LauncherWindowChoice]? {
        guard let identifier = Bundle(url: url)?.bundleIdentifier else { return [] }
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .filter { !$0.isTerminated }
        guard !apps.isEmpty else { return [] }
        let pids = apps.map(\.processIdentifier)
        if AXIsProcessTrusted() {
            return await Task.detached(priority: .userInitiated) {
                pids.flatMap { nativeChoices(pid: $0, bundle: identifier) }
            }.value
        }
        // An optional, already-running local Hammerspoon instance can perform
        // this user-initiated operation when the launcher has no AX permission.
        guard let url = NSRunningApplication.runningApplications(withBundleIdentifier: "org.hammerspoon.Hammerspoon")
            .first?.bundleURL?.appendingPathComponent("Contents/Frameworks/hs/hs"),
              FileManager.default.isExecutableFile(atPath: url.path) else { return nil }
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
            return LauncherWindowChoice(title: title, minimized: minimized) {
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
        }
    }

    private struct Entry: Decodable {
        let pid: Int32
        let id: UInt32
        let title: String
        let minimized: Bool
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
                  table.insert(result,{pid=pid,id=w:id(),title=w:title() or "",minimized=w:isMinimized()})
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
            LauncherWindowChoice(title: entry.title, minimized: entry.minimized) {
                guard NSRunningApplication(processIdentifier: entry.pid)?.bundleIdentifier == bundle else { return }
                let focus = """
                local app=hs.application.applicationForPID(\(entry.pid))
                if not app then return end
                for _,el in ipairs(hs.axuielement.applicationElement(app):attributeValue("AXWindows") or {}) do
                  local w=el:asHSWindow()
                  if w and w:id()==\(entry.id) then
                    if app:isHidden() then app:unhide() end
                    if w:isMinimized() then w:unminimize() end
                    w:focus()
                    return
                  end
                end
                """
                DispatchQueue.global(qos: .userInitiated).async { _ = run(url, focus) }
            }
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
