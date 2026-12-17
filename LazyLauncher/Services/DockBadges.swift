import AppKit
import ApplicationServices

/// Read only the status that each application makes visible on its Dock tile.
enum DockBadges {
    static func label(_ status: String?) -> String? {
        guard let value = status?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else { return nil }
        let digits = value.compactMap(\.wholeNumberValue)
        guard !digits.isEmpty else { return "•" }
        let number = digits.reduce(0) { min(100, 10 * $0 + $1) }
        guard number > 0 else { return nil }
        return number > 99 || value.contains("+") ? "\(min(99, number))+" : String(number)
    }

    private static func attribute(_ name: String, on element: AXUIElement) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else { return nil }
        return result
    }

    @MainActor static func read(for ids: Set<String>) async -> [String: String] {
        guard !ids.isEmpty, AXIsProcessTrusted(),
              let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return [:] }
        let pid = dock.processIdentifier
        return await Task.detached(priority: .utility) {
            var badges: [String: String] = [:]
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.3)
            let lists = attribute(kAXChildrenAttribute, on: app) as? [AXUIElement] ?? []
            for list in lists where attribute(kAXRoleAttribute, on: list) as? String == kAXListRole {
                let items = attribute(kAXChildrenAttribute, on: list) as? [AXUIElement] ?? []
                for item in items {
                    guard attribute(kAXSubroleAttribute, on: item) as? String == "AXApplicationDockItem",
                          let url = attribute(kAXURLAttribute, on: item) as? URL,
                          let id = Bundle(url: url)?.bundleIdentifier, ids.contains(id),
                          let status = label(attribute("AXStatusLabel", on: item) as? String) else { continue }
                    badges[id] = status
                }
            }
            return badges
        }.value
    }
}
