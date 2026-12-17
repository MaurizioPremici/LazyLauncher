import Foundation

enum IconScope { case thisIcon, allIcons }

struct SavedPosition: Codable, Equatable {
    var x: Double
    var y: Double
}

enum LauncherEffectStyle: String, Codable, CaseIterable, Equatable {
    case off
    case rotation
    case magnification
    case splash
    case fire

    var title: String {
        switch self {
        case .off: return "Off"
        case .rotation: return "Rotation"
        case .magnification: return "Magnification"
        case .splash: return "Splash"
        case .fire: return "Fire"
        }
    }

    var hoverScale: CGFloat { self == .magnification ? 1.70 : 1 }
    var usesParticles: Bool { self == .splash || self == .fire }

    var symbol: String {
        switch self {
        case .off: return "circle.slash"
        case .rotation: return "arrow.clockwise"
        case .magnification: return "plus.magnifyingglass"
        case .splash: return "drop.fill"
        case .fire: return "flame.fill"
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let value = try container.decode(String.self)
        switch value {
        case "subtle": self = .rotation
        case "playful": self = .magnification
        default:
            guard let style = Self(rawValue: value) else {
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Unknown launcher effect style: \(value)"
                )
            }
            self = style
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

struct ProfileRecord: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var isDefault: Bool

    init(id: UUID = UUID(), name: String, isDefault: Bool = false) {
        self.id = id
        self.name = name
        self.isDefault = isDefault
    }
}

struct LauncherRecord: Codable, Identifiable, Equatable {
    static let minimumOpacity = 0.25

    let id: UUID
    var profileID: UUID
    var applicationPath: String
    var bundleIdentifier: String?
    var size: LauncherSize
    var positions: [String: SavedPosition]
    var groupID: UUID?
    var groupOrder: Int?
    var opacity: Double
    var effectStyle: LauncherEffectStyle

    init(
        id: UUID = UUID(),
        profileID: UUID,
        applicationPath: String,
        bundleIdentifier: String? = nil,
        size: LauncherSize = .small,
        positions: [String: SavedPosition] = [:],
        groupID: UUID? = nil,
        groupOrder: Int? = nil,
        opacity: Double = 1,
        effectStyle: LauncherEffectStyle = .rotation
    ) {
        self.id = id
        self.profileID = profileID
        self.applicationPath = applicationPath
        self.bundleIdentifier = bundleIdentifier
        self.size = size
        self.positions = positions
        self.groupID = groupID
        self.groupOrder = groupOrder
        self.opacity = Self.clampedOpacity(opacity)
        self.effectStyle = effectStyle
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case profileID
        case applicationPath
        case bundleIdentifier
        case size
        case positions
        case groupID
        case groupOrder
        case opacity
        case effectStyle
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        profileID = try container.decode(UUID.self, forKey: .profileID)
        applicationPath = try container.decode(String.self, forKey: .applicationPath)
        bundleIdentifier = try container.decodeIfPresent(String.self, forKey: .bundleIdentifier)
        size = try container.decode(LauncherSize.self, forKey: .size)
        positions = try container.decode([String: SavedPosition].self, forKey: .positions)
        groupID = try container.decodeIfPresent(UUID.self, forKey: .groupID)
        groupOrder = try container.decodeIfPresent(Int.self, forKey: .groupOrder)
        opacity = Self.clampedOpacity(
            try container.decodeIfPresent(Double.self, forKey: .opacity) ?? 1
        )
        effectStyle = try container.decodeIfPresent(
            LauncherEffectStyle.self,
            forKey: .effectStyle
        ) ?? .rotation
    }

    static func clampedOpacity(_ value: Double) -> Double {
        min(max(value, minimumOpacity), 1)
    }

    var applicationURL: URL {
        URL(fileURLWithPath: applicationPath)
    }

    var applicationName: String {
        applicationURL.deletingPathExtension().lastPathComponent
    }
}

struct LauncherConfiguration: Codable, Equatable {
    static let currentSchemaVersion = 5

    var schemaVersion: Int
    var activeProfileID: UUID
    var profiles: [ProfileRecord]
    var launchers: [LauncherRecord]
    var preferredSize: LauncherSize?
    var rotationSpeed: Double?
    var preferredEffect: LauncherEffectStyle?

    var defaultEffect: LauncherEffectStyle { preferredEffect ?? launchers.first?.effectStyle ?? .rotation }

    static let speedLimits = 0.5...3.0
    var rotationMultiplier: Double {
        get { min(Self.speedLimits.upperBound, max(Self.speedLimits.lowerBound, rotationSpeed ?? 1)) }
        set { rotationSpeed = min(Self.speedLimits.upperBound, max(Self.speedLimits.lowerBound, newValue)) }
    }

    var rotationDuration: TimeInterval { 0.65 / rotationMultiplier }

    static var empty: LauncherConfiguration {
        let profile = ProfileRecord(name: "Default", isDefault: true)
        return LauncherConfiguration(
            schemaVersion: currentSchemaVersion,
            activeProfileID: profile.id,
            profiles: [profile],
            launchers: []
        )
    }

    var activeProfile: ProfileRecord {
        profiles.first(where: { $0.id == activeProfileID })
            ?? profiles.first
            ?? ProfileRecord(name: "Default", isDefault: true)
    }

    mutating func createProfile(named rawName: String) -> ProfileRecord? {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            !name.isEmpty,
            !profiles.contains(where: {
                $0.name.caseInsensitiveCompare(name) == .orderedSame
            })
        else {
            return nil
        }

        let profile = ProfileRecord(name: name)
        profiles.append(profile)
        activeProfileID = profile.id
        return profile
    }

    mutating func renameProfile(id: UUID, to rawName: String) -> Bool {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            !name.isEmpty,
            let index = profiles.firstIndex(where: { $0.id == id }),
            !profiles.contains(where: {
                $0.id != id &&
                    $0.name.caseInsensitiveCompare(name) == .orderedSame
            })
        else {
            return false
        }

        profiles[index].name = name
        return true
    }

    mutating func activateProfile(id: UUID) -> Bool {
        guard profiles.contains(where: { $0.id == id }) else { return false }
        activeProfileID = id
        return true
    }

    @discardableResult
    mutating func setOpacity(_ opacity: Double, for id: UUID, scope: IconScope) -> [UUID] {
        let value = LauncherRecord.clampedOpacity(opacity)
        var changed: [UUID] = []
        for i in launchers.indices where scope == .allIcons || launchers[i].id == id {
            guard launchers[i].opacity != value else { continue }
            launchers[i].opacity = value
            changed.append(launchers[i].id)
        }
        return changed
    }

    mutating func setEffect(_ style: LauncherEffectStyle, for id: UUID, scope: IconScope) {
        // A custom effect on the first icon must not change the default for new icons.
        preferredEffect = scope == .allIcons ? style : defaultEffect
        for i in launchers.indices where scope == .allIcons || launchers[i].id == id {
            launchers[i].effectStyle = style
        }
    }

    mutating func deleteProfile(id: UUID) -> Bool {
        guard
            let profile = profiles.first(where: { $0.id == id }),
            !profile.isDefault
        else {
            return false
        }

        profiles.removeAll(where: { $0.id == id })
        launchers.removeAll(where: { $0.profileID == id })

        if activeProfileID == id {
            activeProfileID = profiles.first(where: { $0.isDefault })?.id
                ?? profiles[0].id
        }

        return true
    }

    mutating func normalize() {
        schemaVersion = Self.currentSchemaVersion

        if profiles.isEmpty {
            self = .empty
            return
        }

        if !profiles.contains(where: { $0.id == activeProfileID }) {
            activeProfileID = profiles.first(where: { $0.isDefault })?.id
                ?? profiles[0].id
        }

        let profileIDs = Set(profiles.map(\.id))
        launchers.removeAll(where: { !profileIDs.contains($0.profileID) })
        for index in launchers.indices {
            launchers[index].opacity = LauncherRecord.clampedOpacity(
                launchers[index].opacity
            )
        }
    }

    mutating func groupLaunchers(
        orderedIDs: [UUID],
        profileID: UUID
    ) -> UUID? {
        let uniqueIDs = orderedIDs.reduce(into: [UUID]()) { result, id in
            if !result.contains(id) { result.append(id) }
        }
        guard uniqueIDs.count >= 2 else { return nil }
        let indices = uniqueIDs.compactMap { id in
            launchers.firstIndex {
                $0.id == id && $0.profileID == profileID && $0.groupID == nil
            }
        }
        guard indices.count == uniqueIDs.count else { return nil }

        let groupID = UUID()
        for (order, index) in indices.enumerated() {
            launchers[index].groupID = groupID
            launchers[index].groupOrder = order
        }
        return groupID
    }

    mutating func ungroup(groupID: UUID) {
        for index in launchers.indices where launchers[index].groupID == groupID {
            launchers[index].groupID = nil
            launchers[index].groupOrder = nil
        }
    }
}
