import Foundation

struct LegacyLauncherRecord: Codable, Equatable {
    let id: UUID
    var applicationPath: String
    var size: LauncherSize
    var positions: [String: SavedPosition]
}

struct ConfigurationStore {
    let configurationURL: URL
    let legacyURLs: [URL]

    init(
        configurationURL: URL = Self.defaultConfigurationURL,
        legacyURLs: [URL] = Self.defaultLegacyURLs
    ) {
        self.configurationURL = configurationURL
        self.legacyURLs = legacyURLs
    }

    func load() throws -> LauncherConfiguration {
        if FileManager.default.fileExists(atPath: configurationURL.path) {
            let data = try Data(contentsOf: configurationURL)
            var configuration = try JSONDecoder().decode(
                LauncherConfiguration.self,
                from: data
            )
            configuration.normalize()
            return configuration
        }

        for legacyURL in legacyURLs where FileManager.default.fileExists(
            atPath: legacyURL.path
        ) {
            let configuration = try Self.decodeLegacy(
                Data(contentsOf: legacyURL)
            )
            try save(configuration)
            return configuration
        }

        return .empty
    }

    func save(_ configuration: LauncherConfiguration) throws {
        try FileManager.default.createDirectory(
            at: configurationURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(configuration).write(
            to: configurationURL,
            options: .atomic
        )
    }

    static func decodeLegacy(_ data: Data) throws -> LauncherConfiguration {
        let legacy = try JSONDecoder().decode(
            [LegacyLauncherRecord].self,
            from: data
        )
        var configuration = LauncherConfiguration.empty
        let profileID = configuration.activeProfileID
        configuration.launchers = legacy.map {
            LauncherRecord(
                id: $0.id,
                profileID: profileID,
                applicationPath: $0.applicationPath,
                bundleIdentifier: Bundle(
                    url: URL(fileURLWithPath: $0.applicationPath)
                )?.bundleIdentifier,
                size: $0.size,
                positions: $0.positions
            )
        }
        return configuration
    }

    static var defaultConfigurationURL: URL {
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            return FileManager.default.temporaryDirectory
                .appendingPathComponent("LazyLauncher-UITests", isDirectory: true)
                .appendingPathComponent("configuration.json")
        }
        return applicationSupportDirectory
            .appendingPathComponent("LazyLauncher", isDirectory: true)
            .appendingPathComponent("configuration.json")
    }

    static var defaultLegacyURLs: [URL] {
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            return []
        }
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            applicationSupportDirectory
                .appendingPathComponent("FloatLaunch", isDirectory: true)
                .appendingPathComponent("launchers.json"),
            home
                .appendingPathComponent("Library/Containers/com.mauriziopremici.FloatLaunch/Data/Library/Application Support/FloatLaunch", isDirectory: true)
                .appendingPathComponent("launchers.json")
        ]
    }

    private static var applicationSupportDirectory: URL {
        (try? FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support", isDirectory: true)
    }
}
