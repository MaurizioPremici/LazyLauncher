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
    func activatesOnlyAnExistingProfile() throws {
        var configuration = LauncherConfiguration.empty
        let originalID = configuration.activeProfileID
        let createdWork = configuration.createProfile(named: "Work")
        let work = try #require(createdWork)

        let activatedOriginal = configuration.activateProfile(id: originalID)
        #expect(activatedOriginal)
        #expect(configuration.activeProfileID == originalID)
        let activatedMissing = configuration.activateProfile(id: UUID())
        #expect(!activatedMissing)
        #expect(configuration.activeProfileID == originalID)
        let activatedWork = configuration.activateProfile(id: work.id)
        #expect(activatedWork)
        #expect(configuration.activeProfileID == work.id)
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
    func visualEffectsDefaultToRotationWhenMissingFromSavedData() throws {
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

        #expect(launcher.effectStyle == .rotation)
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
    func oldEffectMigratesToRotation() throws {
        let old = try JSONDecoder().decode(LauncherEffectStyle.self, from: Data(#""subtle""#.utf8))
        #expect(old == .rotation)
        #expect(LauncherEffectStyle.allCases.map(\.title) == ["Off", "Rotation", "Magnification", "Splash", "Fire"])
        #expect(LauncherEffectStyle.magnification.hoverScale == 1.70)
        #expect(LauncherEffectStyle.rotation.hoverScale == 1)
    }

    @Test
    func effectSelectionAppliesToEveryLauncherAcrossProfiles() throws {
        var configuration = LauncherConfiguration.empty
        let defaultProfileID = configuration.activeProfileID
        let createdWorkProfile = configuration.createProfile(named: "Work")
        let workProfile = try #require(createdWorkProfile)
        configuration.launchers = [
            LauncherRecord(
                profileID: defaultProfileID,
                applicationPath: "/Applications/A.app",
                effectStyle: .off
            ),
            LauncherRecord(
                profileID: workProfile.id,
                applicationPath: "/Applications/B.app",
                effectStyle: .rotation
            )
        ]

        let id = configuration.launchers[0].id
        configuration.setEffect(.magnification, for: id, scope: .thisIcon)
        #expect(configuration.launchers.map(\.effectStyle) == [.magnification, .rotation])
        #expect(configuration.defaultEffect == .off)
        configuration.setEffect(.magnification, for: id, scope: .allIcons)
        #expect(configuration.defaultEffect == .magnification)

        #expect(configuration.launchers.allSatisfy {
            $0.effectStyle == .magnification
        })
    }

    @Test
    func legacyPlayfulStyleMigratesToMagnification() throws {
        let legacy = Data("\"playful\"".utf8)
        let decoded = try JSONDecoder().decode(
            LauncherEffectStyle.self,
            from: legacy
        )
        let encoded = try JSONEncoder().encode(decoded)

        #expect(decoded == .magnification)
        #expect(String(decoding: encoded, as: UTF8.self) == "\"magnification\"")
    }
}
