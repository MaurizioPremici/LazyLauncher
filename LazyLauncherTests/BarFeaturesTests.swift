import AppKit
import Testing
@testable import LazyLauncher

struct BarFeaturesTests {
    @Test
    func optionalFeaturesAreScopedToActiveProfile() throws {
        var config = LauncherConfiguration.empty
        let first = config.activeProfileID
        #expect(config.desktopLauncher == nil)
        for option in BarFeature.allCases where option != .runningIndicators {
            #expect(!config.activeProfile.enabled(option))
            config.setFeature(option, enabled: true)
        }
        let shortcut = config.addDesktop()
        #expect(shortcut?.applicationName == "Show Desktop")
        #expect(shortcut?.applicationURL == LauncherRecord.desktopURL)
        #expect(shortcut?.isShortcut == true && shortcut?.isTrash == false)
        let duplicate = config.addDesktop()
        #expect(duplicate == nil)
        _ = config.addTrash()
        config.launchers[1].separatorBefore = true
        _ = config.createProfile(named: "Personal")
        #expect(config.desktopLauncher == nil && config.trashLauncher == nil)
        #expect(!config.activeProfile.enabled(.lockPosition))
        let encoded = try JSONEncoder().encode(config)
        var decoded = try JSONDecoder().decode(LauncherConfiguration.self, from: encoded)
        decoded.normalize()
        _ = decoded.activateProfile(id: first)
        #expect(decoded.desktopLauncher == shortcut)
        #expect(decoded.trashLauncher?.hasSeparator == true)
        for feature in BarFeature.allCases where feature != .runningIndicators {
            #expect(decoded.activeProfile.enabled(feature))
            decoded.setFeature(feature, enabled: false)
        }
        #expect(decoded.activeProfile.barFeatures == nil)
    }

    @Test
    func runningIndicatorsDefaultOnAndRememberEachProfile() throws {
        var config = LauncherConfiguration.empty
        let first = config.activeProfileID
        config.setFeature(.glass, enabled: true)
        let before = config
        #expect(config.activeProfile.enabled(.runningIndicators))
        config.setFeature(.runningIndicators, enabled: false)
        #expect(!config.activeProfile.enabled(.runningIndicators))
        #expect(config.activeProfile.enabled(.glass))
        _ = config.createProfile(named: "Personal")
        #expect(config.activeProfile.enabled(.runningIndicators))
        let data = try JSONEncoder().encode(config)
        var restored = try JSONDecoder().decode(LauncherConfiguration.self, from: data)
        restored.normalize()
        #expect(restored.activeProfile.enabled(.runningIndicators))
        _ = restored.activateProfile(id: first)
        #expect(!restored.activeProfile.enabled(.runningIndicators))
        restored.setFeature(.runningIndicators, enabled: true)
        #expect(restored.activeProfile == before.activeProfile)
    }

    @Test
    func oldConfigurationRemainsOptIn() throws {
        var config = LauncherConfiguration.empty
        let original = LauncherRecord(profileID: config.activeProfileID, applicationPath: "/Test.app")
        config.launchers.append(original)
        let data = try JSONEncoder().encode(config)
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("barFeatures") && !text.contains("separatorBefore"))
        let decoded = try JSONDecoder().decode(LauncherConfiguration.self, from: data)
        #expect(decoded == config && !decoded.launchers[0].hasSeparator)
        #expect(decoded.activeProfile.enabled(.runningIndicators))
    }

    @Test(arguments: [LauncherLayout.horizontal, .vertical])
    func separatorKeepsGapAndDoesNotOverlapIcons(_ layout: LauncherLayout) {
        let area = CGRect(x: -1600, y: -120, width: 1600, height: 980)
        let initial = (0..<4).map { CGRect(x: -960 + $0 * 58, y: 170, width: 57, height: 57) }
        let frames = layout.arrange(initial, in: area, sides: [48, 65, 81, 46], separators: [2])
        let plates = BarDecoration.make(frames: frames, separators: [2], glass: true, screen: area)
        #expect(plates.count == 1)
        guard let plate = plates.first, let divider = plate.dividers.first else {
            Issue.record("Missing glass plate or separator")
            return
        }
        let line = divider.offsetBy(dx: plate.frame.minX, dy: plate.frame.minY)
        #expect(!frames.contains { $0.intersects(line) })
        #expect(frames.allSatisfy { plate.frame.contains($0) })
        let gap = layout == .horizontal ? frames[2].minX - frames[1].maxX : frames[1].minY - frames[2].maxY
        #expect(gap == layout.gap + LauncherLayout.dividerSpace)
        let reset = layout.arrange(frames, in: area)
        let restored = layout == .horizontal ? reset[2].minX - reset[1].maxX : reset[1].minY - reset[2].maxY
        #expect(restored == layout.gap)
    }

    @Test
    func glassLeavesEmptySpaceBetweenSeparateBars() {
        let area = CGRect(x: 0, y: 0, width: 1600, height: 900)
        let frames = [100, 169, 470, 539].map { CGRect(x: $0, y: 200, width: 68, height: 68) }
        let glass = BarDecoration.make(frames: frames, separators: [], glass: true, screen: area)
        #expect(glass.count == 2)
        #expect(!glass.contains { $0.frame.contains(CGPoint(x: 350, y: 226)) })
        let onlyLine = BarDecoration.make(frames: frames, separators: [1], glass: false, screen: area)
        #expect(onlyLine.count == 1 && onlyLine.first?.glass == false)
        #expect(BarDecoration.make(frames: frames, separators: [], glass: false, screen: area).isEmpty)
    }

    @Test
    func adjacentRowsAndDividersStayIndependentOnRelaunch() {
        let screen = CGRect(x: 0, y: 0, width: 1400, height: 900)
        let row = [800, 863, 926].map { CGRect(x: $0, y: 604, width: 51, height: 51) }
        let next = row.prefix(2).map { $0.offsetBy(dx: 0, dy: -52) }
        #expect(LauncherLayout.runs(row + next) == [[0, 1, 2], [3, 4]])
        var config = LauncherConfiguration.empty
        for (index, rect) in row.enumerated() {
            var record = LauncherRecord(profileID: config.activeProfileID, applicationPath: "/Test.app",
                                        size: LauncherSize(points: 59),
                                        positions: ["main": SavedPosition(x: rect.minX, y: rect.minY)])
            record.separatorBefore = index > 0
            config.launchers.append(record)
        }
        let before = config.launchers
        config.compactLegacyBars(screens: ["main": screen])
        #expect(config.launchers == before)
    }

    @Test @MainActor
    func minimumSizeKeepsTheBadgeInsideACompactFrame() throws {
        let small = LauncherSize(points: 24)
        let side = small.panelSide
        let frame = CGRect(x: 0, y: 0, width: side, height: side)
        #expect(frame.contains(small.artworkFrame))
        let badge = BadgeView()
        for value in ["1", "99+", "•"] {
            badge.setValue(value, side: LauncherSize.medium.panelSide)
            badge.resize(side: side)
            #expect(!badge.isHidden && frame.contains(badge.frame))
            #expect(badge.frame.height <= side / 2)
        }
        badge.setValue(nil, side: side)
        #expect(badge.isHidden)
        let screen = CGRect(x: -100, y: -100, width: 800, height: 600)
        let glass = try #require(BarDecoration.make(frames: [frame], separators: [], glass: true, screen: screen).first)
        #expect(glass.frame == frame.insetBy(dx: -4, dy: -4))
    }

    @Test
    func preservesRelativeWindowPositionAndFitsSmallerScreens() {
        let main = DisplayTarget(id: 1, name: "Primary", area: CGRect(x: 36, y: 25, width: 1800, height: 1020))
        let other = DisplayTarget(id: 2, name: "Left", area: CGRect(x: -1400, y: -120, width: 1400, height: 840))
        let window = CGRect(x: 736, y: 385, width: 400, height: 300)
        let moved = other.destination(for: window, from: [main, other])
        #expect(moved.size == window.size)
        #expect(moved.midX == other.area.midX && moved.midY == other.area.midY)
        #expect(main.destination(for: moved, from: [main, other]) == window)
        #expect(other.destination(for: main.area, from: [main, other]) == other.area)
    }

    @Test
    func dockBadgesUseCountsAndNeverShowArbitraryStatusText() {
        #expect(DockBadges.label(nil) == nil)
        #expect(DockBadges.label("0") == nil)
        #expect(DockBadges.label(" 7 ") == "7")
        #expect(DockBadges.label("124") == "99+")
        #expect(DockBadges.label("99+") == "99+")
        #expect(DockBadges.label("Status") == "•")
    }

    @Test @MainActor
    func svgArtworkRendersWithTransparencyAndSurvivesAFileMove() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: root) }
        let store = CustomIconStore(directory: root.appendingPathComponent("Icons"))
        let id = UUID()
        let source = root.appendingPathComponent("Star.SVG")
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 12">
          <ellipse cx="12" cy="6" rx="12" ry="6" fill="#ff5500"/>
        </svg>
        """
        try Data(svg.utf8).write(to: source)
        _ = try store.save(source, for: id)
        #expect(try String(contentsOf: source, encoding: .utf8) == svg)
        try files.removeItem(at: source)
        let icon = try #require(CustomIconStore(directory: store.directory).image(for: id))
        let rep = try #require(icon.representations.first as? NSBitmapImageRep)
        #expect(rep.pixelsWide == 512 && rep.pixelsHigh == 256)
        #expect(rep.colorAt(x: 0, y: 0)?.alphaComponent == 0)
        #expect(rep.colorAt(x: 256, y: 128)?.alphaComponent == 1)
        try Data("invalid".utf8).write(to: source)
        #expect(throws: Error.self) { _ = try store.save(source, for: id) }
        #expect(store.image(for: id) != nil)
        try store.remove(id)
        #expect(store.image(for: id) == nil)
    }

    @Test @MainActor
    func customIconSurvivesSourceRemovalAndCanBeReset() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: root) }
        let store = CustomIconStore(directory: root.appendingPathComponent("Icons"))
        let id = UUID()
        let input = root.appendingPathComponent("Sample.tiff")
        let data = try #require(LauncherArtwork.desktopImage.tiffRepresentation)
        try data.write(to: input)
        _ = try store.save(input, for: id)
        #expect(try Data(contentsOf: input) == data)
        try files.removeItem(at: input)
        #expect(store.image(for: id) != nil)
        #expect(store.image(for: UUID()) == nil)
        try store.remove(id)
        #expect(store.image(for: id) == nil)
    }
}
