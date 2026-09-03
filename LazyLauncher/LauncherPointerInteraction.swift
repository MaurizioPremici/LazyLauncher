import AppKit

enum LauncherPointerOutcome: Equatable {
    case activate
    case finishDrag
}

struct LauncherPointerInteraction {
    private static let dragThreshold: CGFloat = 3

    private var initialLocation = NSPoint.zero
    private var lastLocation = NSPoint.zero
    private var isDragging = false

    mutating func begin(at location: NSPoint) {
        initialLocation = location
        lastLocation = location
        isDragging = false
    }

    mutating func move(to location: NSPoint) -> NSPoint? {
        if !isDragging {
            let distance = hypot(
                location.x - initialLocation.x,
                location.y - initialLocation.y
            )
            guard distance >= Self.dragThreshold else { return nil }
            isDragging = true
        }

        let delta = NSPoint(
            x: location.x - lastLocation.x,
            y: location.y - lastLocation.y
        )
        lastLocation = location
        return delta
    }

    mutating func end() -> LauncherPointerOutcome {
        defer { isDragging = false }
        return isDragging ? .finishDrag : .activate
    }
}
