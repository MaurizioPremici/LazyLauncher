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

    @Test(arguments: [true, false])
    func repeatedGrowthAndShrinkKeepsFourPointSpacing(grouped: Bool) throws {
        var config = sample(grouped: grouped)
        let changed = config.compactLegacyBars(screens: displays)
        #expect(changed)
        let positions = config.launchers.map(\.positions)
        let again = config.compactLegacyBars(screens: displays)
        #expect(!again)
        for n in [59, 120, 48, 65, 90, 50, 59] {
            let size = LauncherSize(points: n)
            config.resizeAll(to: size, screens: displays)
            for i in 1..<config.launchers.count {
                let previous = config.launchers[i-1].positions
                let current = config.launchers[i].positions
                let above = try #require(current["a"])
                let below = try #require(previous["a"])
                let left = try #require(previous["b"])
                let right = try #require(current["b"])
                #expect(above.x == below.x && right.y == left.y)
                #expect(above.y - below.y - size.artworkSide == 4)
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

    @Test @MainActor
    func opacityControlDefaultsToSelectedIconAndUsesIntegerPercentages() throws {
        var config = sample(grouped: true)
        let first = config.launchers[0].id
        let created = config.createProfile(named: "Second")
        let profile = try #require(created)
        config.launchers.append(LauncherRecord(profileID: profile.id, applicationPath: "/Other.app"))
        let view = OpacityControl(opacity: 0.73) { value, scope in
            config.setOpacity(value, for: first, scope: scope)
        }
        let slider = try #require(view.subviews.compactMap { $0 as? NSSlider }.first)
        let scope = try #require(view.subviews.compactMap { $0 as? NSSegmentedControl }.first)
        let amount = try #require(view.subviews.compactMap { $0 as? NSTextField }.first { $0.stringValue == "73%" })
        #expect(scope.selectedSegment == 0)
        slider.doubleValue = 41.8
        _ = slider.sendAction(slider.action, to: slider.target)
        #expect(amount.stringValue == "42%")
        #expect(config.launchers[0].opacity == 0.42)
        #expect(config.launchers.dropFirst().allSatisfy { $0.opacity == 1 })
        scope.selectedSegment = 1
        slider.doubleValue = 66
        _ = slider.sendAction(slider.action, to: slider.target)
        #expect(amount.stringValue == "66%")
        #expect(config.launchers.allSatisfy { $0.opacity == 0.66 })
        scope.selectedSegment = 0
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
