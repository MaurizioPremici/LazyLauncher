import Foundation

struct SavedPosition: Codable {
    var x: Double
    var y: Double
}

struct LauncherRecord: Codable, Identifiable {
    let id: UUID
    var applicationPath: String
    var size: LauncherSize
    var positions: [String: SavedPosition]

    init(
        id: UUID = UUID(),
        applicationPath: String,
        size: LauncherSize = .medium,
        positions: [String: SavedPosition] = [:]
    ) {
        self.id = id
        self.applicationPath = applicationPath
        self.size = size
        self.positions = positions
    }

    var applicationURL: URL {
        URL(fileURLWithPath: applicationPath)
    }

    var applicationName: String {
        applicationURL
            .deletingPathExtension()
            .lastPathComponent
    }
}
