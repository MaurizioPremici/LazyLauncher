import Foundation
import Testing
@testable import LazyLauncher

struct LauncherConfigurationTests {
    @Test
    func defaultProfileCannotBeDeleted() {
        var configuration = LauncherConfiguration.empty
        let defaultID = configuration.activeProfileID
        let deleted = configuration.deleteProfile(id: defaultID)
        #expect(!deleted)
    }

    @Test
    func profileNamesAreUniqueIgnoringCase() {
        var configuration = LauncherConfiguration.empty
        #expect(configuration.createProfile(named: "Work") != nil)
        #expect(configuration.createProfile(named: " work ") == nil)
    }

    @Test
    func groupAndUngroupPreserveLaunchers() throws {
        var configuration = LauncherConfiguration.empty
        let profileID = configuration.activeProfileID
        configuration.launchers = [
            LauncherRecord(
                profileID: profileID,
                applicationPath: "/Applications/A.app",
                positions: ["display": SavedPosition(x: 10, y: 20)]
            ),
            LauncherRecord(
                profileID: profileID,
                applicationPath: "/Applications/B.app",
                positions: ["display": SavedPosition(x: 42, y: 20)]
            )
        ]

        let orderedIDs = configuration.launchers.reversed().map(\.id)
        let originalLaunchers = configuration.launchers
        let createdGroupID = configuration.groupLaunchers(
            orderedIDs: orderedIDs,
            profileID: profileID
        )
        let groupID = try #require(createdGroupID)
        #expect(configuration.launchers.allSatisfy { $0.groupID == groupID })
        #expect(configuration.launchers.map(\.groupOrder) == [1, 0])
        #expect(configuration.launchers.map(\.positions) == originalLaunchers.map(\.positions))

        configuration.ungroup(groupID: groupID)
        #expect(configuration.launchers.count == 2)
        #expect(configuration.launchers.allSatisfy { $0.groupID == nil })
    }

    @Test
    func missingOpacityDefaultsToFullyVisible() throws {
        let id = UUID()
        let profileID = UUID()
        let json = """
        {
          "id": "\(id.uuidString)",
          "profileID": "\(profileID.uuidString)",
          "applicationPath": "/Applications/Example.app",
          "size": "medium",
          "positions": {}
        }
        """

        let launcher = try JSONDecoder().decode(
            LauncherRecord.self,
            from: Data(json.utf8)
        )

        #expect(launcher.opacity == 1)
    }

    @Test
    func opacityCannotMakeWidgetDisappear() {
        let configuration = LauncherRecord(
            profileID: UUID(),
            applicationPath: "/Applications/Example.app",
            opacity: 0
        )

        #expect(configuration.opacity == LauncherRecord.minimumOpacity)
    }

    @Test
    func visualEffectsDefaultToSubtleWhenMissingFromSavedData() throws {
        let id = UUID()
        let profileID = UUID()
        let json = """
        {
          "id": "\(id.uuidString)",
          "profileID": "\(profileID.uuidString)",
          "applicationPath": "/Applications/Example.app",
          "size": "medium",
          "positions": {},
          "opacity": 1
        }
        """

        let launcher = try JSONDecoder().decode(
            LauncherRecord.self,
            from: Data(json.utf8)
        )

        #expect(launcher.effectStyle == .subtle)
    }

    @Test
    func visualEffectStylesRoundTrip() throws {
        for style in LauncherEffectStyle.allCases {
            let data = try JSONEncoder().encode(style)
            let decoded = try JSONDecoder().decode(
                LauncherEffectStyle.self,
                from: data
            )
            #expect(decoded == style)
        }
    }

    @Test
    func playfulUsesMotionWithoutColoredFeedback() {
        #expect(LauncherEffectStyle.playful.usesGlow == false)
        #expect(LauncherEffectStyle.playful.usesLaunchPulse == false)
        #expect(LauncherEffectStyle.subtle.usesGlow == true)
        #expect(LauncherEffectStyle.subtle.usesLaunchPulse == true)
    }
}
