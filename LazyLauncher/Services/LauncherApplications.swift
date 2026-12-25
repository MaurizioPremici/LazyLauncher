import AppKit

/// Launch Services orders processes by registration. Core Graphics orders
/// visible windows front to back. Preserve that order without reading titles.
struct BlenderWindows {
    let owners: Set<pid_t>
    let visible: [pid_t]

    init(_ windows: [[String: Any]]) {
        var all = Set<pid_t>()
        var seen = Set<pid_t>()
        var frontToBack: [pid_t] = []
        for window in windows {
            guard window[kCGWindowLayer as String] as? Int == 0,
                  let pid = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value else { continue }
            // Blender also creates thin auxiliary panels at layer zero.
            if let bounds = window[kCGWindowBounds as String] as? [String: NSNumber],
               let height = bounds["Height"], height.doubleValue < 32 { continue }
            all.insert(pid)
            if window[kCGWindowIsOnscreen as String] as? Bool == true,
               (window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue != 0,
               seen.insert(pid).inserted {
                frontToBack.append(pid)
            }
        }
        self.owners = all
        self.visible = frontToBack
    }

    func target(registered: [pid_t], active: pid_t?, recent: pid_t?) -> pid_t? {
        let sessions = registered.filter(owners.contains)
        let shown = visible.filter(sessions.contains)
        // A second click while Blender is frontmost brings the next session forward.
        if let active, shown.contains(active), let next = shown.last(where: { $0 != active }) {
            return next
        }
        if let active, sessions.contains(active) { return active }
        if let recent, sessions.contains(recent) { return recent }
        return shown.first ?? sessions.first
    }
}

/// Launch Services can register a command-line Blender render with the same
/// bundle ID, URL and activation policy as the desktop app. Only the latter
/// owns a normal window. Include minimized and off-Space windows.
@MainActor
enum LauncherApplications {
    static let blender = "org.blenderfoundation.blender"

    static func running(at url: URL, identifier: String? = nil) -> [NSRunningApplication] {
        guard let id = identifier ?? Bundle(url: url)?.bundleIdentifier else { return [] }
        let matches = registered(at: url, identifier: id)
        if !matches.isEmpty {
            if id == blender {
                let owners = windowOwners()
                return matches.filter { owners.contains($0.processIdentifier) }
            }
            if matches.count > 1 {
                let owners = windowOwners()
                let withWindows = matches.filter { owners.contains($0.processIdentifier) }
                if !withWindows.isEmpty { return withWindows }
            }
            return matches
        }
        // Fallback for wrapper/setup bundles (e.g. com.nousresearch.hermes.setup -> com.nousresearch.hermes)
        for suffix in [".setup", ".launcher", ".updater"] where id.hasSuffix(suffix) {
            let baseID = String(id.dropLast(suffix.count))
            let baseMatches = NSRunningApplication.runningApplications(withBundleIdentifier: baseID).filter { !$0.isTerminated }
            if !baseMatches.isEmpty { return baseMatches }
        }
        // Fallback for apps relocated/spawned from an inner release bundle with the same .app name
        let appFileName = url.lastPathComponent
        guard !appFileName.isEmpty, id != blender else { return [] }
        return NSWorkspace.shared.runningApplications.filter {
            guard !$0.isTerminated,
                  $0.activationPolicy == .regular,
                  let bURL = $0.bundleURL else { return false }
            return bURL.lastPathComponent.caseInsensitiveCompare(appFileName) == .orderedSame
        }
    }

    static func registered(at url: URL, identifier: String) -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: identifier).filter {
            guard !$0.isTerminated, let bundle = $0.bundleURL else { return false }
            return bundle.path == url.path || bundle.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path
        }
    }

    static func target(at url: URL) -> NSRunningApplication? {
        let apps = running(at: url)
        return apps.first(where: \.isActive) ?? apps.first
    }

    static func canQuit(_ app: NSRunningApplication) -> Bool {
        !app.isTerminated && app.processIdentifier != ProcessInfo.processInfo.processIdentifier
            && app.bundleIdentifier != "com.apple.finder"
    }

    static func windowSnapshot() -> BlenderWindows? {
        guard let windows = CGWindowListCopyWindowInfo([.excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        return BlenderWindows(windows)
    }

    static func windowOwners() -> Set<pid_t> {
        windowSnapshot()?.owners ?? []
    }

    static func owners(in windows: [[String: Any]]) -> Set<pid_t> {
        BlenderWindows(windows).owners
    }
}
