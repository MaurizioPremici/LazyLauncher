import AppKit

enum LauncherPointerOutcome: Equatable {
    case activate, finishDrag, consumed
}

struct LauncherPointerInteraction {
    static let holdDuration: TimeInterval = 0.45
    private enum State { case idle, pressing, dragging, showingMenu }
    private var state: State = .idle
    private var lastLocation = NSPoint.zero
    var canShowWindows: Bool { state == .pressing }

    mutating func begin(at location: NSPoint) {
        lastLocation = location
        state = .pressing
    }

    mutating func move(to location: NSPoint) -> NSPoint? {
        guard state == .pressing || state == .dragging else { return nil }
        let delta = NSPoint(x: location.x - lastLocation.x, y: location.y - lastLocation.y)
        if state == .pressing {
            guard hypot(delta.x, delta.y) >= 3 else { return nil }
            state = .dragging
        }
        lastLocation = location
        return delta
    }

    mutating func showMenu() -> Bool {
        guard canShowWindows else { return false }
        state = .showingMenu
        return true
    }

    mutating func end() -> LauncherPointerOutcome {
        defer { state = .idle }
        switch state {
        case .pressing: return .activate
        case .dragging: return .finishDrag
        case .idle, .showingMenu: return .consumed
        }
    }
}
