import Foundation

enum LauncherLayout: String, CaseIterable {
    case horizontal = "Horizontal"
    case vertical = "Vertical"

    // The running indicator sits on the bottom edge of its own panel.
    var gap: CGFloat { self == .vertical ? 4 : 1 }
    private var crossGap: CGFloat { self == .vertical ? Self.horizontal.gap : Self.vertical.gap }
    static let dividerSpace: CGFloat = 12

    /// Add a shortcut without moving existing icons. Try the end of the bar
    /// first, then its start, then the nearest free row or column.
    static func extraOrigin(beside frames: [CGRect], side: CGFloat, in area: CGRect) -> CGPoint? {
        guard !frames.isEmpty else { return nil }
        let layout = frames.count > 1 ? direction(of: frames) : .vertical
        let horizontal = layout == .horizontal
        let gap = layout.gap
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
            let clearance = frame.insetBy(dx: -Self.horizontal.gap, dy: -Self.vertical.gap)
            return area.contains(frame) && !frames.contains(where: { $0.intersects(clearance) }) ? origin : nil
        }
        if let result = available(after) ?? available(before) { return result }
        let step = side + layout.crossGap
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
    static func runs(_ frames: [CGRect]) -> [[Int]] {
        var result: [[Int]] = []
        var remaining = Set(frames.indices)
        while let seed = remaining.min() {
            remaining.remove(seed)
            // A second row can touch the first without being part of it.
            func run(on axis: LauncherLayout) -> [Int] {
                var candidates = remaining.filter { i in
                    axis == .horizontal ? abs(frames[i].midY - frames[seed].midY) <= 6
                                        : abs(frames[i].midX - frames[seed].midX) <= 6
                }
                var members = [seed]
                var cursor = 0
                while cursor < members.count {
                    let current = frames[members[cursor]]
                    let adjacent = candidates.filter { isBar([current, frames[$0]]) }
                    candidates.subtract(adjacent)
                    members.append(contentsOf: adjacent)
                    cursor += 1
                }
                return members
            }
            let row = run(on: .horizontal), column = run(on: .vertical)
            let members = row.count >= column.count ? row : column
            remaining.subtract(members)
            result.append(members.sorted())
        }
        return result
    }

    static func resizeLoose(_ frames: [CGRect], sides: [CGFloat], in area: CGRect,
                            separators: Set<Int> = []) -> [CGRect] {
        var result = frames
        for members in runs(frames) {
            guard members.contains(where: { frames[$0].width != sides[$0] }) else { continue }
            let original = members.map { frames[$0] }
            let layout = direction(of: original)
            let resized = members.map { layout.arrange([frames[$0]], in: area, uniformSide: sides[$0])[0] }
            let overlaps = resized.indices.contains { i in
                resized.prefix(i).contains(where: { $0.intersects(resized[i]) })
            }
            let arranged = isBar(original) || overlaps
                ? layout.arrange(original, in: area, sides: members.map { sides[$0] },
                                 separators: Set(members.indices.filter { separators.contains(members[$0]) }))
                : resized
            for (index, rect) in zip(members, arranged) { result[index] = rect }
        }
        return result
    }

    static func visualOrder(_ frames: [CGRect]) -> [Int] {
        let oldDirection = direction(of: frames)
        return frames.indices.sorted { i, j in
            let a = frames[i], b = frames[j]
            if oldDirection == .horizontal {
                if a.midX == b.midX { return a.midY > b.midY }
                return a.midX < b.midX
            }
            if a.midY == b.midY { return a.midX < b.midX }
            return a.midY > b.midY
        }
    }

    /// A displaced shortcut should snap to its neighbours without pulling
    /// the already aligned majority away from their positions.
    static func alignedGroup(_ frames: [CGRect], in area: CGRect, separators: Set<Int>) -> [CGRect] {
        guard frames.count > 1 else { return frames }
        let packed = direction(of: frames).arrange(frames, in: area, separators: separators)
        let bounds = packed.reduce(CGRect.null) { $0.union($1) }
        func shift(_ axis: KeyPath<CGRect, CGFloat>, minDelta: CGFloat, maxDelta: CGFloat) -> CGFloat {
            let deltas = zip(frames, packed).map { $0[keyPath: axis] - $1[keyPath: axis] }.sorted()
            let median = (deltas[(deltas.count - 1) / 2] + deltas[deltas.count / 2]) / 2
            return min(maxDelta, max(minDelta, median.rounded()))
        }
        let dx = shift(\.midX, minDelta: area.minX - bounds.minX, maxDelta: area.maxX - bounds.maxX)
        let dy = shift(\.midY, minDelta: area.minY - bounds.minY, maxDelta: area.maxY - bounds.maxY)
        return packed.map { $0.offsetBy(dx: dx, dy: dy) }
    }

    /// Upgrade one- and three-point columns and repair slightly staggered groups.
    /// Free icons and deliberately separate arrangements keep their locations.
    static func upgradedFrames(_ frames: [CGRect], in area: CGRect, grouped: Bool,
                               separators: Set<Int>) -> [CGRect] {
        if grouped && isBar(frames) {
            let axis = direction(of: frames)
            let centers = frames.map { axis == .horizontal ? $0.midY : $0.midX }
            if let low = centers.min(), let high = centers.max(), high - low > 1 {
                return alignedGroup(frames, in: area, separators: separators)
            }
        }
        var result = frames
        for indices in runs(frames) where indices.count > 1 {
            let column = indices.map { frames[$0] }
            guard direction(of: column) == .vertical, isBar(column) else { continue }
            let order = visualOrder(column)
            let breaks = Set(indices.indices.filter { separators.contains(indices[$0]) })
            guard zip(order, order.dropFirst()).allSatisfy({ upper, lower in
                let gap = column[upper].minY - column[lower].maxY - (breaks.contains(lower) ? dividerSpace : 0)
                return abs(gap - 1) < 0.5 || abs(gap - 3) < 0.5
            }) else { continue }
            let upgraded = vertical.arrange(column, in: area, separators: breaks)
            for (i, rect) in zip(indices, upgraded) { result[i] = rect }
        }
        return result
    }

    /// Keep the visual order on this display, which can differ between displays.
    /// Additional rows or columns are used when the bar reaches the screen limit.
    func arrange(_ frames: [CGRect], in area: CGRect, uniformSide: CGFloat? = nil,
                 sides: [CGFloat]? = nil, separators: Set<Int> = []) -> [CGRect] {
        guard !frames.isEmpty else { return [] }
        let oldBounds = frames.reduce(CGRect.null) { $0.union($1) }
        let horizontal = self == .horizontal
        let order = Self.visualOrder(frames)
        // Pack by actual size along the bar. Only the perpendicular axis needs
        // to accommodate the widest icon of a line.
        let sizes = sides ?? frames.map { uniformSide ?? $0.width }
        let limit = horizontal ? area.width : area.height
        var lines: [(members: [Int], length: CGFloat, thickness: CGFloat)] = []
        for i in order {
            let size = sizes[i]
            let spacing = gap + (separators.contains(i) ? Self.dividerSpace : 0)
            if let last = lines.indices.last, lines[last].length + spacing + size <= limit {
                lines[last].members.append(i)
                lines[last].length += spacing + size
                lines[last].thickness = max(lines[last].thickness, size)
            } else {
                lines.append(([i], size, size))
            }
        }
        let length = lines.map { $0.length }.max() ?? 0
        let thickness = lines.reduce(0) { $0 + $1.thickness + crossGap } - crossGap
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
                if along > 0 && separators.contains(i) { along += Self.dividerSpace }
                let size = sizes[i]
                let inset = across + (line.thickness - size) / 2
                result[i] = CGRect(x: (x + (horizontal ? along : inset)).rounded(),
                                   y: (y - (horizontal ? inset : along) - size).rounded(),
                                   width: size, height: size)
                along += size + gap
            }
            across += line.thickness + crossGap
        }
        return result
    }
}

extension LauncherConfiguration {
    /// Upgrade older layouts when their display becomes available.
    @discardableResult
    mutating func compactLegacyBars(screens: [String: CGRect]) -> Bool {
        reflow(screens: screens, newSize: nil)
    }

    mutating func resize(to size: LauncherSize, for id: UUID, scope: IconScope, screens: [String: CGRect], on screenID: String? = nil) {
        let targetScreens: [String: CGRect]
        if let screenID, let area = screens[screenID] {
            targetScreens = [screenID: area]
        } else {
            if scope == .allIcons { preferredSize = size }
            targetScreens = screens
        }
        _ = reflow(screens: targetScreens, newSize: size, selected: scope == .thisIcon ? id : nil)
        for i in launchers.indices where scope == .allIcons || launchers[i].id == id {
            if let screenID {
                var perDisplay = launchers[i].displaySizes ?? [:]
                perDisplay[screenID] = size
                launchers[i].displaySizes = perDisplay
            } else {
                launchers[i].size = size
            }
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
                    let size = newSize ?? launchers[first].size(for: key)
                    var frames = placed.map { index -> CGRect in
                        let record = launchers[index]
                        let p = record.positions[key]!
                        let recordSize = record.size(for: key)
                        let side = newSize == nil ? recordSize.points : recordSize.panelSide
                        return CGRect(x: p.x, y: p.y, width: side, height: side)
                    }
                    let layout = LauncherLayout.direction(of: frames)
                    let sides = placed.map { index in
                        newSize != nil && (selected == nil || launchers[index].id == selected)
                            ? size.panelSide : launchers[index].size.panelSide
                    }
                    let result: [CGRect]
                    let separators = Set(placed.indices.filter { launchers[placed[$0]].hasSeparator })
                    if newSize == nil {
                        // 0.3.0 used nominal icon sizes with a four-point gap.
                        let offsets = frames.map { layout == .horizontal ? $0.minX : $0.minY }.sorted()
                        if separators.isEmpty && LauncherLayout.isBar(frames)
                            && placed.allSatisfy({ launchers[$0].size == size })
                            && zip(offsets, offsets.dropFirst()).allSatisfy({ abs($1 - $0 - (size.points + 4)) <= 1 }) {
                            result = layout.arrange(frames, in: area, sides: sides)
                        } else {
                            for i in frames.indices { frames[i].size = CGSize(width: sides[i], height: sides[i]) }
                            result = LauncherLayout.upgradedFrames(frames, in: area, grouped: group != nil,
                                                                   separators: separators)
                        }
                    } else if LauncherLayout.isBar(frames) || group != nil {
                        result = layout.arrange(frames, in: area, sides: sides, separators: separators)
                    } else {
                        result = LauncherLayout.resizeLoose(frames, sides: sides, in: area, separators: separators)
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
