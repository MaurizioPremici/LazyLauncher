import Foundation

enum LauncherLayout: String, CaseIterable {
    case horizontal = "Horizontal"
    case vertical = "Vertical"

    static let gap: CGFloat = 1

    /// A free row/column must stay together when shrinking, even when its
    /// individual hit targets would no longer overlap. Leave scattered icons alone.
    static func isBar(_ frames: [CGRect]) -> Bool {
        guard frames.count >= 2 else { return false }
        let horizontal = direction(of: frames) == .horizontal
        let ordered = frames.sorted { horizontal ? $0.midX < $1.midX : $0.midY < $1.midY }
        let origin = horizontal ? ordered[0].midY : ordered[0].midX
        guard frames.allSatisfy({ abs((horizontal ? $0.midY : $0.midX) - origin) <= 6 }) else { return false }
        return zip(ordered, ordered.dropFirst()).allSatisfy { first, second in
            let distance = horizontal ? second.minX - first.maxX : second.minY - first.maxY
            return distance <= max(16, first.width * 0.3)
        }
    }

    static func direction(of frames: [CGRect]) -> Self {
        let span = frames.reduce(CGRect.null) { $0.union($1) }
        return span.width >= span.height ? .horizontal : .vertical
    }

    /// Keep the visual order on this display, which can differ between displays.
    /// Additional rows or columns are used when the bar reaches the screen limit.
    func arrange(_ frames: [CGRect], in area: CGRect, uniformSide: CGFloat? = nil) -> [CGRect] {
        guard !frames.isEmpty else { return [] }
        let oldBounds = frames.reduce(CGRect.null) { $0.union($1) }
        let horizontal = self == .horizontal
        let oldDirection = Self.direction(of: frames)
        let order = frames.indices.sorted { i, j in
            let a = frames[i], b = frames[j]
            if oldDirection == .horizontal {
                if a.midX == b.midX { return a.midY > b.midY }
                return a.midX < b.midX
            }
            if a.midY == b.midY { return a.midX < b.midX }
            return a.midY > b.midY
        }
        let side = uniformSide ?? frames.map(\.width).max() ?? 48
        let pitch = side + Self.gap
        let capacity = max(1, Int(((horizontal ? area.width : area.height) + Self.gap) / pitch))
        let count = min(capacity, frames.count)
        let lines = (frames.count + capacity - 1) / capacity
        let width = CGFloat(horizontal ? count : lines) * pitch - Self.gap
        let height = CGFloat(horizontal ? lines : count) * pitch - Self.gap
        // Anchor to the nearer edge so adjusting a slider doesn't push the bar away from it.
        let left = oldBounds.midX < area.midX ? oldBounds.minX : oldBounds.maxX - width
        let top = oldBounds.midY < area.midY ? oldBounds.minY + height : oldBounds.maxY
        let x = max(area.minX, min(left, area.maxX - width))
        let y = min(area.maxY, max(top, area.minY + height))
        var result = frames
        for (offset, i) in order.enumerated() {
            let column = horizontal ? offset % capacity : offset / capacity
            let row = horizontal ? offset / capacity : offset % capacity
            let size = uniformSide ?? frames[i].width
            let inset = (side - size) / 2
            result[i] = CGRect(x: (x + CGFloat(column) * pitch + inset).rounded(),
                               y: (y - CGFloat(row) * pitch - size - inset).rounded(),
                               width: size, height: size)
        }
        return result
    }
}

extension LauncherConfiguration {
    /// Reflow saved 0.3.0 rows when their display becomes available. Their
    /// previous spacing was the nominal icon size plus four points. Matching
    /// just that spacing leaves custom placements alone on subsequent launches.
    @discardableResult
    mutating func compactLegacyBars(screens: [String: CGRect]) -> Bool {
        reflow(screens: screens, newSize: nil)
    }

    /// One slider controls all profiles. Layout and visual order stay local to
    /// each display and each group. Free icons can still be dragged separately.
    mutating func resizeAll(to size: LauncherSize, screens: [String: CGRect]) {
        preferredSize = size
        _ = reflow(screens: screens, newSize: size)
        for index in launchers.indices { launchers[index].size = size }
    }

    private mutating func reflow(screens: [String: CGRect], newSize: LauncherSize?) -> Bool {
        var changed = false
        for profile in profiles {
            let ids = launchers.indices.filter { launchers[$0].profileID == profile.id }
            let groups = Dictionary(grouping: ids, by: { launchers[$0].groupID })
            for (key, area) in screens {
                for (group, indices) in groups {
                    let placed = indices.filter { launchers[$0].positions[key] != nil }
                    guard let first = placed.first else { continue }
                    let size = newSize ?? launchers[first].size
                    let frames = placed.map { index -> CGRect in
                        let record = launchers[index]
                        let p = record.positions[key]!
                        let side = newSize == nil ? record.size.points : record.size.panelSide
                        return CGRect(x: p.x, y: p.y, width: side, height: side)
                    }
                    let layout = LauncherLayout.direction(of: frames)
                    let isBar = LauncherLayout.isBar(frames)
                    if newSize == nil {
                        guard isBar, placed.allSatisfy({ launchers[$0].size == size }) else { continue }
                        let offsets = frames.map { layout == .horizontal ? $0.minX : $0.minY }.sorted()
                        guard zip(offsets, offsets.dropFirst()).allSatisfy({
                            abs($1 - $0 - (size.points + 4)) <= 1
                        }) else { continue }
                    }
                    let result: [CGRect]
                    if isBar || group != nil {
                        result = layout.arrange(frames, in: area, uniformSide: size.panelSide)
                    } else {
                        let individual = frames.map { frame in
                            layout.arrange([frame], in: area, uniformSide: size.panelSide)[0]
                        }
                        let overlaps = individual.indices.contains { i in
                            individual.prefix(i).contains(where: { $0.intersects(individual[i]) })
                        }
                        result = overlaps
                            ? layout.arrange(frames, in: area, uniformSide: size.panelSide)
                            : individual
                    }
                    for (index, rect) in zip(placed, result) {
                        let position = SavedPosition(x: rect.minX, y: rect.minY)
                        if launchers[index].positions[key] != position {
                            launchers[index].positions[key] = position
                            changed = true
                        }
                    }
                }
            }
        }
        return changed
    }
}
