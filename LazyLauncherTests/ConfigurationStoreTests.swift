import Foundation
import Testing
@testable import LazyLauncher

struct ConfigurationStoreTests {
    @Test
    func legacyLaunchersMigrateIntoDefaultProfile() throws {
        let legacy = [LegacyLauncherRecord(
            id: UUID(),
            applicationPath: "/Applications/Example.app",
            size: .medium,
            positions: [:]
        )]
        let data = try JSONEncoder().encode(legacy)
        let configuration = try ConfigurationStore.decodeLegacy(data)

        #expect(configuration.profiles.map(\.name) == ["Default"])
        #expect(configuration.launchers.first?.profileID == configuration.activeProfileID)
    }

    @Test
    func storeRoundTripsConfiguration() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ConfigurationStore(
            configurationURL: directory.appendingPathComponent("configuration.json"),
            legacyURLs: []
        )
        var expected = LauncherConfiguration.empty
        _ = expected.createProfile(named: "Development")

        try store.save(expected)
        #expect(try store.load() == expected)
    }
}
