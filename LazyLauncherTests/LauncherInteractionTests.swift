import AppKit
import Testing
@testable import LazyLauncher

struct LauncherInteractionTests {
    @Test
    func smallerSliderMinimumKeepsSmallAsDefaultAndMigratesSavedSizes() throws {
        let fresh = LauncherRecord(profileID: UUID(), applicationPath: "/Applications/Example.app")
        #expect(fresh.size.points == 48)
        #expect(LauncherSize(points: 8).points == 24)
        #expect(LauncherSize(points: 500).points == 120)
        for (stored, points) in [("\"small\"",48),("\"medium\"",72),("24",24),("36",36),("63",63)] {
            let size = try JSONDecoder().decode(LauncherSize.self, from: Data(stored.utf8))
            #expect(size == LauncherSize(points: points))
            let data = try JSONEncoder().encode(size)
            #expect(try JSONDecoder().decode(LauncherSize.self, from: data) == size)
        }
    }

    @Test
    func horizontalLayoutPreservesTopToBottomOrderOnNegativeScreen() {
        let area = CGRect(x: -1920, y: -105, width: 1920, height: 1055)
        let frames = [CGRect(x: -50,y: 250,width: 48,height: 48),
                      CGRect(x: -49,y: 300,width: 48,height: 48),
                      CGRect(x: -52,y: 200,width: 48,height: 48)]
        let result = LauncherLayout.horizontal.arrange(frames, in: area, uniformSide: 88)
        #expect(result.allSatisfy { area.contains($0) && $0.width == 88 })
        #expect(Set(result.map(\.midY)).count == 1)
        #expect(result[1].maxX < result[0].minX)
        #expect(result[0].maxX < result[2].minX)
        let vertical = LauncherLayout.vertical.arrange(result, in: area)
        #expect(Set(vertical.map(\.midX)).count == 1)
        #expect(vertical[1].minY > vertical[0].maxY)
        #expect(vertical[0].minY > vertical[2].maxY)
    }

    @Test
    func largeGroupsWrapInsideTheDisplay() {
        let area = CGRect(x: 0,y: 0,width: 550,height: 550)
        let frames = (0..<9).map { CGRect(x: $0 * 48,y: 0,width: 48,height: 48) }
        for layout in LauncherLayout.allCases {
            let result = layout.arrange(frames, in: area, uniformSide: 120)
            #expect(result.count == frames.count)
            for i in result.indices {
                #expect(area.contains(result[i]))
                #expect(!result.prefix(i).contains(where: { $0.intersects(result[i]) }))
            }
        }
    }

    @Test
    func menuConsumesMouseUpButDraggingCancelsHold() {
        var interaction = LauncherPointerInteraction()
        interaction.begin(at: .zero)
        let first = interaction.showMenu()
        let repeated = interaction.showMenu()
        #expect(first && !repeated)
        #expect(interaction.move(to: NSPoint(x: 50, y: 1)) == nil)
        #expect(interaction.end() == .consumed)
        #expect(interaction.end() == .consumed)
        interaction.begin(at: .zero)
        _ = interaction.move(to: NSPoint(x: 8, y: 5))
        let dragged = interaction.showMenu()
        #expect(!dragged)
        #expect(interaction.end() == .finishDrag)
    }

    @Test
    func readableWindowTitles() {
        let labels = LauncherWindowChoice.labels(for: ["", "Sample", "Sample", "  Long\nTitle "])
        #expect(labels == ["Window 1", "Sample (1)", "Sample (2)", "Long Title"])
    }
}

extension LauncherInteractionTests {
    @Test
    func rotationSpeedIsBoundedAndSaved() throws {
        var config = LauncherConfiguration.empty
        #expect(config.rotationMultiplier == 1)
        config.rotationMultiplier = -2
        #expect(config.rotationMultiplier == 0.5)
        config.rotationMultiplier = 8
        #expect(config.rotationMultiplier == 3)
        config.rotationMultiplier = 1.3
        let restored = try JSONDecoder().decode(LauncherConfiguration.self, from: JSONEncoder().encode(config))
        #expect(restored.rotationMultiplier == 1.3)
        #expect(restored.rotationDuration == 0.5)
    }
}

extension LauncherInteractionTests {
    @Test
    func sliderAffectsAllProfilesGroupedAndFreeIcons() throws {
        var config = LauncherConfiguration.empty
        let first = config.activeProfileID
        let second = try #require(config.createProfile(named: "Second")?.id)
        let group = UUID()
        for i in 0..<4 {
            config.launchers.append(LauncherRecord(
                profileID: i == 3 ? second : first, applicationPath: "/Example\(i).app",
                positions: ["p": SavedPosition(x: 4, y: Double(i * 52)),
                            "s": SavedPosition(x: Double(i * 52 - 800), y: 80)],
                groupID: i <= 1 ? group : nil
            ))
        }
        config.resize(to: LauncherSize(points: 93), for: config.launchers[0].id, scope: .allIcons,
                         screens: ["p": CGRect(x: 0, y: 0, width: 900, height: 700),
                                   "s": CGRect(x: -900, y: 0, width: 900, height: 700)])
        let decoded = try JSONDecoder().decode(LauncherConfiguration.self, from: JSONEncoder().encode(config))
        #expect(decoded.launchers.allSatisfy { $0.size.points == 93 })
        #expect(decoded.preferredSize?.points == 93)
        #expect(decoded.launchers[0].positions["p"]?.x == decoded.launchers[1].positions["p"]?.x)
        #expect(decoded.launchers[0].positions["s"]?.y == decoded.launchers[1].positions["s"]?.y)
        #expect(decoded.launchers[2].groupID == nil)
    }
}
