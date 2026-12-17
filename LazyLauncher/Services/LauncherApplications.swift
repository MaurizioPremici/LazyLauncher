import AppKit

/// Launch Services can register a command-line Blender render with the same
/// bundle ID, URL and activation policy as the desktop app. Only the latter
/// owns a normal window. Include minimized and off-Space windows.
@MainActor
enum LauncherApplications {
    static let blender = "org.blenderfoundation.blender"

    static func running(at url: URL, identifier: String? = nil) -> [NSRunningApplication] {
        guard let id = identifier ?? Bundle(url: url)?.bundleIdentifier else { return [] }
        let matches = NSRunningApplication.runningApplications(withBundleIdentifier: id).filter {
            guard !$0.isTerminated, let bundle = $0.bundleURL else { return false }
            return bundle.path == url.path || bundle.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path
        }
        guard id == blender, !matches.isEmpty else { return matches }
        let owners = windowOwners()
        return matches.filter { owners.contains($0.processIdentifier) }
    }

    static func target(at url: URL) -> NSRunningApplication? {
        let apps = running(at: url)
        return apps.first(where: \.isActive) ?? apps.first
    }

    static func canQuit(_ app: NSRunningApplication) -> Bool {
        !app.isTerminated && app.processIdentifier != ProcessInfo.processInfo.processIdentifier
            && app.bundleIdentifier != "com.apple.finder"
    }

    static func windowOwners(onScreenOnly: Bool = false) -> Set<pid_t> {
        var options: CGWindowListOption = [.excludeDesktopElements]
        if onScreenOnly { options.insert(.optionOnScreenOnly) }
        guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]]
        else { return [] }
        return owners(in: windows)
    }

    static func owners(in windows: [[String: Any]]) -> Set<pid_t> {
        Set(windows.compactMap { window in
            guard window[kCGWindowLayer as String] as? Int == 0 else { return nil }
            return (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value
        })
    }
}
