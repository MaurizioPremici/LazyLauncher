import AppKit
import ServiceManagement
import Testing
@testable import LazyLauncher

struct CompactBarTests {
    private let displays = ["a": CGRect(x: 0, y: 0, width: 1868, height: 1055),
                            "b": CGRect(x: -1920, y: -105, width: 1920, height: 1055)]

    private func sample(grouped: Bool) -> LauncherConfiguration {
        var config = LauncherConfiguration.empty
        let group = grouped ? UUID() : nil
        for i in 0..<6 {
            config.launchers.append(LauncherRecord(
                profileID: config.activeProfileID, applicationPath: "/Test\(i).app",
                size: LauncherSize(points: 59),
                positions: ["a": SavedPosition(x: 1576, y: 177 + Double(i) * 63),
                            "b": SavedPosition(x: -374 + Double(i) * 63, y: 62)],
                groupID: group
            ))
        }
        return config
    }

    @Test
    func regroupingSnapsOutliersToTheExistingRow() {
        let row = (0..<8).map { CGRect(x: 974 + 38 * $0, y: 49, width: 37, height: 37) }
        var staggered = row
        staggered[6] = row[6].offsetBy(dx: 3, dy: -6)
        staggered[7] = row[7].offsetBy(dx: 5, dy: -6)
        let area = displays["a"]!
        let fixed = LauncherLayout.upgradedFrames(staggered, in: area, grouped: true, separators: [])
        #expect(fixed == row)
        #expect(LauncherLayout.upgradedFrames(fixed, in: area, grouped: true, separators: []) == row)
        #expect(LauncherLayout.upgradedFrames(staggered, in: area, grouped: false, separators: []) == staggered)
        staggered[6] = row[6].offsetBy(dx: 6, dy: 39)
        #expect(LauncherLayout.alignedGroup(staggered, in: area, separators: []) == row)
    }

    @Test
    func regroupingPreservesDisplayOrderMixedSizesAndDividers() {
        let column = [CGRect(x: -72, y: 310, width: 42, height: 42),
                      CGRect(x: -88, y: 420, width: 60, height: 60),
                      CGRect(x: -69, y: 240, width: 24, height: 24)]
        let area = displays["b"]!
        let aligned = LauncherLayout.alignedGroup(column, in: area, separators: [0])
        #expect(LauncherLayout.visualOrder(aligned) == [1, 0, 2])
        #expect(Set(aligned.map(\.midX)).count == 1)
        #expect(aligned.map(\.size) == column.map(\.size))
        #expect(aligned[1].minY - aligned[0].maxY == 16)
        #expect(aligned[0].minY - aligned[2].maxY == 4)
        #expect(aligned.allSatisfy(area.contains))
        #expect(LauncherLayout.alignedGroup(aligned, in: area, separators: [0]) == aligned)
    }

    @Test
    func upgradeOnlyAddsClearanceToTightColumns() throws {
        var config = LauncherConfiguration.empty
        let size = LauncherSize(points: 42)
        // Saved 0.6.0 layout. The visual order can differ between displays.
        for i in [2, 0, 1] {
            config.launchers.append(LauncherRecord(
                profileID: config.activeProfileID, applicationPath: "/Test\(i).app", size: size,
                positions: ["a": SavedPosition(x: 546, y: Double(44 + 38 * i)),
                            "b": SavedPosition(x: Double(-900 + 38 * i), y: 120)]
            ))
        }
        config.launchers.append(LauncherRecord(
            profileID: config.activeProfileID, applicationPath: "/Detached.app", size: size,
            positions: ["a": SavedPosition(x: 1200, y: 410)]
        ))
        let before = config.launchers
        let changed = config.compactLegacyBars(screens: displays)
        #expect(changed)
        #expect(config.launchers.map { $0.positions["a"]?.y } == [126, 44, 85, 410])
        #expect(config.launchers.map { $0.positions["b"] } == before.map { $0.positions["b"] })
        #expect(config.launchers.last == before.last)
        let again = config.compactLegacyBars(screens: displays)
        #expect(!again)
    }

    @Test
    func existingThreePointColumnsGainOnePointOnlyOnce() {
        let screen = displays["a"]!
        let frames = [626, 569, 500, 443].map { CGRect(x: 1760, y: $0, width: 54, height: 54) }
        let upgraded = LauncherLayout.upgradedFrames(frames, in: screen, grouped: true, separators: [2])
        #expect(upgraded.map(\.minY) == [626, 568, 498, 440])
        #expect(upgraded.map(\.minX) == frames.map(\.minX))
        #expect(LauncherLayout.upgradedFrames(upgraded, in: screen, grouped: true, separators: [2]) == upgraded)
        let custom = [400, 340, 280].map { CGRect(x: 120, y: $0, width: 54, height: 54) }
        #expect(LauncherLayout.upgradedFrames(custom, in: screen, grouped: true, separators: []) == custom)
    }

    @Test
    func indicatorHasClearanceAtEveryIconSize() {
        for n in LauncherSize.minimum...LauncherSize.maximum {
            let size = LauncherSize(points: n)
            let frame = CGRect(x: 100, y: 240, width: size.panelSide, height: size.panelSide)
            let pair = [frame, frame.offsetBy(dx: 0, dy: -frame.height)]
            let area = CGRect(x: 0, y: 0, width: 1400, height: 900)
            let column = LauncherLayout.vertical.arrange(pair, in: area)
            let nextTop = column[1].minY + size.artworkFrame.maxY
            #expect(column[0].minY - nextTop == 4)
            let row = LauncherLayout.horizontal.arrange(pair, in: area)
            #expect(row[1].minX - row[0].maxX == 1)
        }
    }

    @Test
    func includeTrashIsOptionalUniqueAndScopedToActiveProfile() throws {
        var configuration = sample(grouped: true)
        let before = configuration.launchers
        let original = configuration.activeProfileID
        #expect(configuration.trashLauncher == nil)
        let added = configuration.addTrash()
        let trash = try #require(added)
        #expect(trash.applicationName == "Trash")
        #expect(trash.applicationURL.lastPathComponent == ".Trash")
        #expect(trash.groupID == before.first?.groupID)
        #expect(trash.size == before.first?.size)
        #expect(trash.bundleIdentifier == nil)
        let duplicate = configuration.addTrash()
        #expect(duplicate == nil)
        #expect(configuration.launchers.filter { !$0.isTrash } == before)
        _ = configuration.createProfile(named: "Personal")
        #expect(configuration.trashLauncher == nil)
        let second = configuration.addTrash()
        let other = try #require(second)
        #expect(other.id != trash.id && other.groupID == nil)
        let data = try JSONEncoder().encode(configuration)
        var restored = try JSONDecoder().decode(LauncherConfiguration.self, from: data)
        restored.normalize()
        #expect(restored.trashLauncher == other)
        _ = restored.activateProfile(id: original)
        #expect(restored.trashLauncher == trash)
    }

    @Test
    func trashArtworkTracksItemsWithoutCountingFinderMetadata() throws {
        let files = FileManager.default
        let directory = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: directory) }
        #expect(!LauncherArtwork.containsItems(at: directory))
        try Data().write(to: directory.appendingPathComponent(".DS_Store"))
        #expect(!LauncherArtwork.containsItems(at: directory))
        let sample = directory.appendingPathComponent("Sample")
        try Data().write(to: sample)
        #expect(LauncherArtwork.containsItems(at: directory))
        try files.removeItem(at: sample)
        #expect(!LauncherArtwork.containsItems(at: directory))
    }

    @Test
    func addingTrashUsesTheFreeEndOfTheBarOnEitherAxis() throws {
        let area = CGRect(x: -320, y: 0, width: 320, height: 320)
        let left = CGRect(x: -250, y: 90, width: 60, height: 60)
        let right = left.offsetBy(dx: 61, dy: 0)
        let above = left.offsetBy(dx: 0, dy: 61)
        #expect(LauncherLayout.extraOrigin(beside: [right, left], side: 60, in: area) == CGPoint(x: -128, y: 90))
        #expect(LauncherLayout.extraOrigin(beside: [left, above], side: 60, in: area) == CGPoint(x: -250, y: 26))
        let edge = [left, above].map { $0.offsetBy(dx: 0, dy: -90) }
        #expect(LauncherLayout.extraOrigin(beside: edge, side: 60, in: area) == CGPoint(x: -250, y: 125))
    }

    @Test(arguments: [true, false])
    func repeatedGrowthAndShrinkKeepsAxisSpacing(grouped: Bool) throws {
        var config = sample(grouped: grouped)
        let changed = config.compactLegacyBars(screens: displays)
        #expect(changed)
        let positions = config.launchers.map(\.positions)
        let again = config.compactLegacyBars(screens: displays)
        #expect(!again)
        for n in [59, 120, 24, 48, 65, 90, 50, 59] {
            let size = LauncherSize(points: n)
            config.resize(to: size, for: config.launchers[0].id, scope: .allIcons, screens: displays)
            for i in 1..<config.launchers.count {
                let previous = config.launchers[i-1].positions
                let current = config.launchers[i].positions
                let above = try #require(current["a"])
                let below = try #require(previous["a"])
                let left = try #require(previous["b"])
                let right = try #require(current["b"])
                #expect(above.x == below.x && right.y == left.y)
                #expect(above.y - below.y - size.artworkSide == 7)
                #expect(right.x - left.x - size.artworkSide == 4)
                #expect(above.y - below.y >= size.panelSide)
            }
        }
        #expect(positions == config.launchers.map(\.positions))
    }

    @Test
    func detachedIconsKeepTheirPlacement() {
        var config = sample(grouped: false)
        config.launchers[2].positions["a"] = SavedPosition(x: 700, y: 700)
        let before = config.launchers.map { $0.positions["a"] }
        config.compactLegacyBars(screens: displays)
        #expect(before == config.launchers.map { $0.positions["a"] })
    }

    @Test
    func resizingInAFreeBarLeavesAnUnrelatedShortcutInPlace() throws {
        var config = sample(grouped: false)
        config.compactLegacyBars(screens: displays)
        let detached = SavedPosition(x: 530, y: 440)
        config.launchers[5].positions["a"] = detached
        let id = config.launchers[2].id
        config.resize(to: LauncherSize(points: 110), for: id, scope: .thisIcon, screens: displays)
        let selected = try #require(config.launchers[2].positions["a"])
        let next = try #require(config.launchers[3].positions["a"])
        #expect(next.y - selected.y == Double(config.launchers[2].size.panelSide + LauncherLayout.vertical.gap))
        #expect(config.launchers[5].positions["a"] == detached)
    }

    @Test(arguments: [true, false])
    func mixedSizesKeepBothBarsTightAndReturnToTheirOrigins(grouped: Bool) throws {
        var config = sample(grouped: grouped)
        config.compactLegacyBars(screens: displays)
        let before = config.launchers
        let id = before[2].id
        for points in [120, 24, 48, 77, 95, 59] {
            config.resize(to: LauncherSize(points: points), for: id, scope: .thisIcon, screens: displays)
            #expect(config.preferredSize == nil)
            #expect(config.launchers[2].size.points == CGFloat(points))
            for (i, record) in config.launchers.enumerated() {
                if record.id != id { #expect(record.size == before[i].size) }
                guard i > 0 else { continue }
                let prev = config.launchers[i - 1]
                let a = try #require(record.positions["a"])
                let b = try #require(record.positions["b"])
                let previousA = try #require(prev.positions["a"])
                let previousB = try #require(prev.positions["b"])
                #expect(a.y - previousA.y == Double(prev.size.panelSide + LauncherLayout.vertical.gap))
                #expect(b.x - previousB.x == Double(prev.size.panelSide + LauncherLayout.horizontal.gap))
            }
        }
        #expect(before == config.launchers)
    }

    @Test @MainActor
    func sizeAndEffectFollowTheSameSelectionAsOpacity() throws {
        var sizes: [Int] = []
        var scopes: [IconScope] = []
        var styles: [LauncherEffectStyle] = []
        let view = AppearanceControl(size: .medium, opacity: 0.6, effect: .rotation, onSize: { size, scope in
            sizes.append(Int(size.points))
            scopes.append(scope)
        }, onOpacity: { _, _ in }, onEffect: { effect, scope in
            styles.append(effect)
            scopes.append(scope)
        })
        let slider = try #require(view.subviews.compactMap { $0 as? NSSlider }.first { $0.maxValue == 120 })
        #expect(slider.minValue == 24)
        let selector = try #require(view.subviews.compactMap { $0 as? NSSegmentedControl }.first)
        let buttons = view.subviews.compactMap { $0 as? NSButton }
        #expect(buttons.count == 18)
        for (index, name) in ["Magnify", "Splash"].enumerated() {
            if index == 1 { selector.selectedSegment = 1 }
            slider.doubleValue = Double(60 + index)
            _ = slider.sendAction(slider.action, to: slider.target)
            let button = try #require(buttons.first { $0.title == name })
            _ = button.sendAction(button.action, to: button.target)
        }
        #expect(sizes == [60, 61])
        #expect(styles == [.magnification, .splash])
        #expect(scopes == [.allIcons, .allIcons, .thisIcon, .thisIcon])
    }

    @Test @MainActor
    func opacityControlDefaultsToAllIconsAndUsesIntegerPercentages() throws {
        var config = sample(grouped: true)
        let first = config.launchers[0].id
        let created = config.createProfile(named: "Second")
        let profile = try #require(created)
        config.launchers.append(LauncherRecord(profileID: profile.id, applicationPath: "/Other.app"))
        let view = AppearanceControl(size: .small, opacity: 0.73, effect: .rotation, onSize: { _, _ in }, onOpacity: { value, scope in
            config.setOpacity(value, for: first, scope: scope)
        }, onEffect: { _, _ in })
        let slider = try #require(view.subviews.compactMap { $0 as? NSSlider }.first { $0.maxValue == 100 })
        let scope = try #require(view.subviews.compactMap { $0 as? NSSegmentedControl }.first)
        let amount = try #require(view.subviews.compactMap { $0 as? NSTextField }.first { $0.stringValue == "73%" })
        #expect(scope.selectedSegment == 0)
        #expect(scope.label(forSegment: 0) == "All icons")
        #expect(scope.label(forSegment: 1) == "This icon")
        #expect(view.scope == .allIcons)
        scope.selectedSegment = 1
        #expect(view.scope == .thisIcon)
        #expect(config.launchers.allSatisfy { $0.opacity == 1 })
        slider.doubleValue = 41.8
        _ = slider.sendAction(slider.action, to: slider.target)
        #expect(amount.stringValue == "42%")
        #expect(config.launchers[0].opacity == 0.42)
        #expect(config.launchers.dropFirst().allSatisfy { $0.opacity == 1 })
        scope.selectedSegment = 0
        slider.doubleValue = 66
        _ = slider.sendAction(slider.action, to: slider.target)
        #expect(amount.stringValue == "66%")
        #expect(config.launchers.allSatisfy { $0.opacity == 0.66 })
        scope.selectedSegment = 1
        slider.doubleValue = 1
        _ = slider.sendAction(slider.action, to: slider.target)
        #expect(config.launchers[0].opacity == LauncherRecord.minimumOpacity)
        #expect(config.launchers.dropFirst().allSatisfy { $0.opacity == 0.66 })
    }

    @Test @MainActor
    func loginUsesSystemStateAndHandlesApprovalWithoutRegisteringAgain() {
        var state = SMAppService.Status.notRegistered
        var opened = 0
        var writes = 0
        let login = LoginItemController(status: { state }, update: { enabled in
            state = enabled ? .enabled : .notRegistered
            writes += 1
        }, openSettings: { opened += 1 })
        login.setEnabled(true)
        #expect(login.isEnabled)
        login.setEnabled(false)
        #expect(!login.isEnabled)
        state = .requiresApproval
        login.setEnabled(true)
        #expect(login.needsApproval && !login.isEnabled)
        #expect(opened == 1 && writes == 2)
    }
}
