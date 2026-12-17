import Foundation

enum LauncherLayout: String, CaseIterable {
    case horizontal = "Horizontal"
    case vertical = "Vertical"

    static let gap: CGFloat = 1

    /// Add a shortcut without moving existing icons. Try the end of the bar
    /// first, then its start, then the nearest free row or column.
    static func extraOrigin(beside frames: [CGRect], side: CGFloat, in area: CGRect) -> CGPoint? {
        guard !frames.isEmpty else { return nil }
        let horizontal = frames.count > 1 && direction(of: frames) == .horizontal
        let ordered = frames.sorted { horizontal ? $0.midX < $1.midX : $0.midY > $1.midY }
        guard let first = ordered.first, let last = ordered.last else { return nil }
        let after = horizontal ? CGPoint(x: last.maxX + gap, y: last.midY - side / 2)
                               : CGPoint(x: last.midX - side / 2, y: last.minY - gap - side)
        let before = horizontal ? CGPoint(x: first.minX - gap - side, y: first.midY - side / 2)
                                : CGPoint(x: first.midX - side / 2, y: first.maxY + gap)
        func available(_ point: CGPoint) -> CGPoint? {
            let origin = CGPoint(x: max(area.minX, min(point.x.rounded(), area.maxX - side)),
                                 y: max(area.minY, min(point.y.rounded(), area.maxY - side)))
            let frame = CGRect(origin: origin, size: CGSize(width: side, height: side))
            return area.contains(frame) && !frames.contains(where: { $0.intersects(frame) }) ? origin : nil
        }
        if let result = available(after) ?? available(before) { return result }
        let step = side + gap
        for distance in 1...max(1, Int(max(area.width, area.height) / step)) {
            for offset in [step * CGFloat(distance), -step * CGFloat(distance)] {
                for point in [after, before] {
                    if let origin = available(CGPoint(x: point.x + (horizontal ? 0 : offset),
                                                      y: point.y + (horizontal ? offset : 0))) { return origin }
                }
            }
        }
        return nil
    }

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

    /// Loose icons may form several separate bars on the same display. Only
    /// repack a straight run containing a resized icon, leaving outliers alone.
    static func resizeLoose(_ frames: [CGRect], sides: [CGFloat], in area: CGRect) -> [CGRect] {
        var result = frames
        var remaining = Set(frames.indices)
        while let seed = remaining.popFirst() {
            var members = [seed]
            var cursor = 0
            while cursor < members.count {
                let current = frames[members[cursor]]
                let adjacent = remaining.filter { isBar([current, frames[$0]]) }
                remaining.subtract(adjacent)
                members.append(contentsOf: adjacent)
                cursor += 1
            }
            guard members.contains(where: { frames[$0].width != sides[$0] }) else { continue }
            members.sort()
            let original = members.map { frames[$0] }
            let layout = direction(of: original)
            let resized = members.map { layout.arrange([frames[$0]], in: area, uniformSide: sides[$0])[0] }
            let overlaps = resized.indices.contains { i in
                resized.prefix(i).contains(where: { $0.intersects(resized[i]) })
            }
            let arranged = isBar(original) || overlaps
                ? layout.arrange(original, in: area, sides: members.map { sides[$0] })
                : resized
            for (index, rect) in zip(members, arranged) { result[index] = rect }
        }
        return result
    }

    /// Keep the visual order on this display, which can differ between displays.
    /// Additional rows or columns are used when the bar reaches the screen limit.
    func arrange(_ frames: [CGRect], in area: CGRect, uniformSide: CGFloat? = nil,
                 sides: [CGFloat]? = nil) -> [CGRect] {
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
        // Pack by actual size along the bar. Only the perpendicular axis needs
        // to accommodate the widest icon of a line.
        let sizes = sides ?? frames.map { uniformSide ?? $0.width }
        let limit = horizontal ? area.width : area.height
        var lines: [(members: [Int], length: CGFloat, thickness: CGFloat)] = []
        for i in order {
            let size = sizes[i]
            if let last = lines.indices.last, lines[last].length + Self.gap + size <= limit {
                lines[last].members.append(i)
                lines[last].length += Self.gap + size
                lines[last].thickness = max(lines[last].thickness, size)
            } else {
                lines.append(([i], size, size))
            }
        }
        let length = lines.map { $0.length }.max() ?? 0
        let thickness = lines.reduce(0) { $0 + $1.thickness + Self.gap } - Self.gap
        let width = horizontal ? length : thickness
        let height = horizontal ? thickness : length
        // Anchor to the nearer edge so adjusting a slider doesn't push the bar away from it.
        let left = oldBounds.midX < area.midX ? oldBounds.minX : oldBounds.maxX - width
        let top = oldBounds.midY < area.midY ? oldBounds.minY + height : oldBounds.maxY
        let x = max(area.minX, min(left, area.maxX - width))
        let y = min(area.maxY, max(top, area.minY + height))
        var result = frames
        var across: CGFloat = 0
        for line in lines {
            var along: CGFloat = 0
            for i in line.members {
                let size = sizes[i]
                let inset = across + (line.thickness - size) / 2
                result[i] = CGRect(x: (x + (horizontal ? along : inset)).rounded(),
                                   y: (y - (horizontal ? inset : along) - size).rounded(),
                                   width: size, height: size)
                along += size + Self.gap
            }
            across += line.thickness + Self.gap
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

    mutating func resize(to size: LauncherSize, for id: UUID, scope: IconScope, screens: [String: CGRect]) {
        if scope == .allIcons { preferredSize = size }
        _ = reflow(screens: screens, newSize: size, selected: scope == .thisIcon ? id : nil)
        for i in launchers.indices where scope == .allIcons || launchers[i].id == id {
            launchers[i].size = size
        }
    }

    private mutating func reflow(screens: [String: CGRect], newSize: LauncherSize?, selected: UUID? = nil) -> Bool {
        var changed = false
        for profile in profiles {
            let ids = launchers.indices.filter { launchers[$0].profileID == profile.id }
            let groups = Dictionary(grouping: ids, by: { launchers[$0].groupID })
            for (key, area) in screens {
                for (group, indices) in groups {
                    let placed = indices.filter { launchers[$0].positions[key] != nil }
                    guard let first = placed.first else { continue }
                    if let selected, !placed.contains(where: { launchers[$0].id == selected }) { continue }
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
                    let sides = placed.map { index in
                        selected == nil || launchers[index].id == selected
                            ? size.panelSide : launchers[index].size.panelSide
                    }
                    let result: [CGRect]
                    if isBar || group != nil {
                        result = layout.arrange(frames, in: area, sides: sides)
                    } else {
                        result = LauncherLayout.resizeLoose(frames, sides: sides, in: area)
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
