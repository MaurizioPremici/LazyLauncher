import AppKit
import ApplicationServices

struct DisplayTarget: Equatable {
    let id: CGDirectDisplayID
    let name: String
    let area: CGRect

    // Accessibility uses a top-left origin on the primary display.
    @MainActor static var connected: [DisplayTarget] {
        let screens = NSScreen.screens
        guard let top = screens.first?.frame.maxY else { return [] }
        return screens.enumerated().compactMap { index, screen in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            let name = screen.localizedName
            let duplicate = screens.filter { $0.localizedName == name }.count > 1
            let frame = screen.visibleFrame
            return DisplayTarget(id: id.uint32Value, name: duplicate ? "\(name) (\(index + 1))" : name,
                                 area: CGRect(x: frame.minX, y: top - frame.maxY, width: frame.width, height: frame.height))
        }
    }

    func destination(for window: CGRect, from screens: [DisplayTarget]) -> CGRect {
        func overlap(_ display: DisplayTarget) -> CGFloat {
            let rect = window.intersection(display.area)
            return rect.isNull ? 0 : rect.width * rect.height
        }
        let source = screens.max { overlap($0) < overlap($1) }?.area ?? area
        let width = min(window.width, area.width), height = min(window.height, area.height)
        func offset(_ location: CGFloat, _ free: CGFloat, _ remaining: CGFloat) -> CGFloat {
            let fraction = free > 0 ? min(1, max(0, location / free)) : 0.5
            return (fraction * remaining).rounded()
        }
        return CGRect(x: area.minX + offset(window.minX - source.minX, source.width - window.width, area.width - width),
                      y: area.minY + offset(window.minY - source.minY, source.height - window.height, area.height - height),
                      width: width, height: height)
    }
}

enum WindowMoveResult: String {
    case moved, fullScreen, unavailable, disconnected

    @MainActor func presentFailure() {
        guard self != .moved else { return }
        let alert = NSAlert()
        alert.messageText = "Couldn’t move the window"
        switch self {
        case .fullScreen: alert.informativeText = "Exit full screen first, then choose a display."
        case .disconnected: alert.informativeText = "That display is no longer connected."
        default: alert.informativeText = "Check that the window is still open and can be moved."
        }
        alert.runModal()
    }
}

enum DesktopActions {
    @MainActor static func showDesktop() {
        // Use the system's Show Desktop mode. Leave window visibility, the
        // user's keyboard shortcuts and all application processes alone.
        let system = URL(fileURLWithPath: "/System/Applications/Mission Control.app")
        let options = NSWorkspace.OpenConfiguration()
        options.arguments = ["1"]
        options.addsToRecentItems = false
        options.activates = false
        options.promptsUserIfNeeded = false
        NSWorkspace.shared.openApplication(at: system, configuration: options) { _, error in
            if let error { Task { @MainActor in NSAlert(error: error).runModal() } }
        }
    }

    private static func attribute(_ window: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, name as CFString, &result) == .success else { return nil }
        return result
    }

    static func frame(of window: AXUIElement) -> CGRect? {
        guard let position = attribute(window, kAXPositionAttribute),
              let size = attribute(window, kAXSizeAttribute),
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &rect.origin),
              AXValueGetValue(size as! AXValue, .cgSize, &rect.size), !rect.isEmpty else { return nil }
        return rect
    }

    static func move(window: AXUIElement, to destination: DisplayTarget, screens: [DisplayTarget]) -> WindowMoveResult {
        AXUIElementSetMessagingTimeout(window, 0.5)
        guard attribute(window, "AXFullScreen") as? Bool != true else { return .fullScreen }
        var settable: DarwinBoolean = false
        guard AXUIElementIsAttributeSettable(window, kAXPositionAttribute as CFString, &settable) == .success,
              settable.boolValue else { return .unavailable }
        if attribute(window, kAXMinimizedAttribute) as? Bool == true {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        guard let initial = frame(of: window) else { return .unavailable }
        var target = destination.destination(for: initial, from: screens)
        if target.size != initial.size, let size = AXValueCreate(.cgSize, &target.size) {
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, size)
        }
        guard let position = AXValueCreate(.cgPoint, &target.origin),
              AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position) == .success else { return .unavailable }
        for _ in 0..<8 {
            if let actual = frame(of: window), destination.area.contains(CGPoint(x: actual.midX, y: actual.midY)) {
                return .moved
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return .unavailable
    }
}
