import Foundation

enum IconScope { case thisIcon, allIcons }

enum EffectParameter: CaseIterable {
    case speed, intensity, fadeOut

    var limits: ClosedRange<Double> {
        switch self {
        case .speed: return 0.5...3
        case .intensity: return 0.1...1.5
        case .fadeOut: return 0...1.5
        }
    }

    func clamp(_ value: Double) -> Double { min(limits.upperBound, max(limits.lowerBound, value)) }
}

/// Missing values inherit the defaults, including the old rotation-only speed.
struct EffectSettings: Codable, Equatable {
    var speed: Double?
    var intensity: Double?
    var fadeOut: Double?

    mutating func set(_ parameter: EffectParameter, to value: Double) {
        let clamped = parameter.clamp(value)
        switch parameter {
        case .speed: speed = clamped
        case .intensity: intensity = clamped
        case .fadeOut: fadeOut = clamped
        }
    }

    func resolved(for style: LauncherEffectStyle, legacySpeed: Double = 1) -> HoverSettings {
        HoverSettings(speed: EffectParameter.speed.clamp(speed ?? (style == .rotation ? legacySpeed : 1)),
                      intensity: EffectParameter.intensity.clamp(intensity ?? 1),
                      fadeOut: EffectParameter.fadeOut.clamp(fadeOut ?? (style == .magnification ? 0.30 : 0.42)))
    }
}

struct HoverSettings: Equatable {
    var speed = 1.0
    var intensity = 1.0
    var fadeOut = 0.42
}

struct SavedPosition: Codable, Equatable {
    var x: Double
    var y: Double
}

enum LauncherEffectStyle: String, Codable, CaseIterable, Equatable {
    case off
    case rotation
    case magnification
    case magnetic
    case bounce
    case random
    case splash
    case fire
    case electric
    case freeze
    case smoke
    case liquid
    case stardust
    case galaxy
    case vortex
    case glass
    case glitch
    case butterfly

    var title: String { rawValue.capitalized }

    var hoverScale: CGFloat { self == .magnification ? 1.70 : 1 }
    static let playable = allCases.filter { $0 != .off && $0 != .random }

    func resolve(excluding last: Self?) -> Self {
        guard self == .random else { return self }
        return Self.playable.filter { $0 != last }.randomElement() ?? .magnification
    }

    // Explicit indices match the shader, independent of the menu's visual order.
    var shaderIndex: Int? {
        switch self {
        case .splash: return 0
        case .fire: return 1
        case .electric: return 2
        case .freeze: return 3
        case .smoke: return 4
        case .vortex: return 5
        case .liquid: return 6
        case .stardust: return 7
        case .magnetic: return 8
        case .bounce: return 9
        case .galaxy: return 10
        case .glass: return 11
        case .glitch: return 12
        case .butterfly: return 13
        case .off, .random, .rotation, .magnification: return nil
        }
    }

    var symbol: String {
        switch self {
        case .off: return "circle.slash"
        case .rotation: return "arrow.clockwise"
        case .magnification: return "plus.magnifyingglass"
        case .splash: return "drop.fill"
        case .fire: return "flame.fill"
        case .electric: return "bolt.fill"
        case .freeze: return "snowflake"
        case .smoke: return "smoke.fill"
        case .vortex: return "tornado"
        case .liquid: return "water.waves"
        case .stardust: return "sparkles"
        case .magnetic: return "cursorarrow.motionlines"
        case .bounce: return "arrow.up.and.down"
        case .galaxy: return "moon.stars.fill"
        case .glass: return "cube.transparent"
        case .glitch: return "waveform.path.ecg"
        case .butterfly: return "leaf.fill"
        case .random: return "shuffle"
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

enum BarFeature: String, CaseIterable, Codable {
    case glass, runningIndicators, badges, autoDim, lockPosition

    var hint: String? {
        switch self {
        case .runningIndicators: return "Green lines under open apps"
        case .badges: return "Mirror available Dock badges"
        case .autoDim: return "Fade to 40% after 3 seconds"
        case .glass, .lockPosition: return nil
        }
    }

    var title: String {
        switch self {
        case .glass: return "Glass Mode"
        case .runningIndicators: return "Show Running Indicators"
        case .badges: return "Notification Badges"
        case .autoDim: return "Auto Dim"
        case .lockPosition: return "Lock Position"
        }
    }

    var symbol: String {
        switch self {
        case .glass: return "rectangle.on.rectangle"
        case .runningIndicators: return "minus"
        case .badges: return "app.badge"
        case .autoDim: return "sun.min"
        case .lockPosition: return "lock"
        }
    }
}

struct ProfileRecord: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var isDefault: Bool
    var barFeatures: Set<BarFeature>?
    // Keep this default-on preference separate from the opt-in features in older profiles.
    var showsRunningIndicators: Bool?

    func enabled(_ feature: BarFeature) -> Bool {
        if feature == .runningIndicators { return showsRunningIndicators ?? true }
        return barFeatures?.contains(feature) == true
    }

    init(id: UUID = UUID(), name: String, isDefault: Bool = false) {
        self.id = id
        self.name = name
        self.isDefault = isDefault
    }
}

struct LauncherRecord: Codable, Identifiable, Equatable {
    static let minimumOpacity = 0.25
    // Store a portable marker, never the path of a particular user's Trash.
    static let trashPath = "trash://"
    static let trashURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".Trash", isDirectory: true)
    var isTrash: Bool { applicationPath == Self.trashPath }
    static let desktopPath = "lazylauncher://desktop"
    static let desktopURL = URL(string: desktopPath)!
    var isDesktop: Bool { applicationPath == Self.desktopPath }
    static let arcadePath = "lazylauncher://arcade"
    static let arcadeURL = URL(string: arcadePath)!
    var isArcade: Bool { applicationPath == Self.arcadePath }
    var isShortcut: Bool { isTrash || isDesktop || isArcade }
    var isFolder: Bool {
        guard !isShortcut else { return false }
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: applicationPath, isDirectory: &isDir)
        return exists && isDir.boolValue && !applicationPath.lowercased().hasSuffix(".app")
    }
    var isScript: Bool {
        guard !isShortcut, !isFolder else { return false }
        let ext = URL(fileURLWithPath: applicationPath).pathExtension.lowercased()
        return ["sh", "zsh", "bash", "command", "py", "scpt"].contains(ext)
    }
    var isCustomTarget: Bool { isFolder || isScript }
    var separatorBefore: Bool?
    var hasSeparator: Bool { separatorBefore == true }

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
    var displayEffects: [String: LauncherEffectStyle]?
    var displayOpacities: [String: Double]?
    var displaySizes: [String: LauncherSize]?
    var effectSettings: EffectSettings?

    func effectStyle(for screenID: String) -> LauncherEffectStyle {
        displayEffects?[screenID] ?? effectStyle
    }

    func opacity(for screenID: String) -> Double {
        displayOpacities?[screenID] ?? opacity
    }

    func size(for screenID: String) -> LauncherSize {
        displaySizes?[screenID] ?? size
    }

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
        case effectSettings
        case separatorBefore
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
        effectSettings = try container.decodeIfPresent(EffectSettings.self, forKey: .effectSettings)
        separatorBefore = try container.decodeIfPresent(Bool.self, forKey: .separatorBefore)
    }

    static func clampedOpacity(_ value: Double) -> Double {
        min(max(value, minimumOpacity), 1)
    }

    var applicationURL: URL {
        if isDesktop { return Self.desktopURL }
        if isArcade { return Self.arcadeURL }
        return isTrash ? Self.trashURL : URL(fileURLWithPath: applicationPath)
    }

    var applicationName: String {
        if isDesktop { return "Show Desktop" }
        if isArcade { return "Arcade Games" }
        return isTrash ? "Trash" : applicationURL.deletingPathExtension().lastPathComponent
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
    var preferredEffectSettings: EffectSettings?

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

    var trashLauncher: LauncherRecord? {
        launchers.first { $0.profileID == activeProfileID && $0.isTrash }
    }

    var desktopLauncher: LauncherRecord? {
        launchers.first { $0.profileID == activeProfileID && $0.isDesktop }
    }

    var arcadeLauncher: LauncherRecord? {
        launchers.first { $0.profileID == activeProfileID && $0.isArcade }
    }

    mutating func setFeature(_ feature: BarFeature, enabled: Bool) {
        guard let index = profiles.firstIndex(where: { $0.id == activeProfileID }) else { return }
        if feature == .runningIndicators {
            profiles[index].showsRunningIndicators = enabled ? nil : false
            return
        }
        var features = profiles[index].barFeatures ?? []
        if enabled { features.insert(feature) } else { features.remove(feature) }
        profiles[index].barFeatures = features.isEmpty ? nil : features
    }

    mutating func addTrash() -> LauncherRecord? {
        guard trashLauncher == nil else { return nil }
        return addShortcut(path: LauncherRecord.trashPath)
    }

    mutating func addDesktop() -> LauncherRecord? {
        guard desktopLauncher == nil else { return nil }
        return addShortcut(path: LauncherRecord.desktopPath)
    }

    mutating func addArcade() -> LauncherRecord? {
        guard arcadeLauncher == nil else { return nil }
        return addShortcut(path: LauncherRecord.arcadePath)
    }

    private mutating func addShortcut(path: String) -> LauncherRecord {
        let members = launchers.filter { $0.profileID == activeProfileID }
        let first = members.first
        let group = members.allSatisfy { $0.groupID == first?.groupID } ? first?.groupID : nil
        let record = LauncherRecord(profileID: activeProfileID, applicationPath: path,
                                    size: preferredSize ?? first?.size ?? .small,
                                    groupID: group, groupOrder: group == nil ? nil : members.count,
                                    opacity: first?.opacity ?? 1, effectStyle: defaultEffect)
        launchers.append(record)
        return record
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
    mutating func setOpacity(_ opacity: Double, for id: UUID, scope: IconScope, on screenID: String? = nil) -> [UUID] {
        let value = LauncherRecord.clampedOpacity(opacity)
        var changed: [UUID] = []
        for i in launchers.indices where scope == .allIcons || launchers[i].id == id {
            if let screenID {
                guard launchers[i].opacity(for: screenID) != value else { continue }
                var perDisplay = launchers[i].displayOpacities ?? [:]
                perDisplay[screenID] = value
                launchers[i].displayOpacities = perDisplay
            } else {
                guard launchers[i].opacity != value else { continue }
                launchers[i].opacity = value
            }
            changed.append(launchers[i].id)
        }
        return changed
    }

    mutating func setEffect(_ style: LauncherEffectStyle, for id: UUID, scope: IconScope, on screenID: String? = nil) {
        if let screenID {
            for i in launchers.indices where scope == .allIcons || launchers[i].id == id {
                var perDisplay = launchers[i].displayEffects ?? [:]
                perDisplay[screenID] = style
                launchers[i].displayEffects = perDisplay
            }
            return
        }
        // A custom effect on the first icon must not change the default for new icons.
        preferredEffect = scope == .allIcons ? style : defaultEffect
        for i in launchers.indices where scope == .allIcons || launchers[i].id == id {
            launchers[i].effectStyle = style
        }
    }

    func settings(for id: UUID, style: LauncherEffectStyle) -> HoverSettings {
        let custom = launchers.first { $0.id == id }?.effectSettings
        return (custom ?? preferredEffectSettings ?? EffectSettings()).resolved(for: style, legacySpeed: rotationMultiplier)
    }

    mutating func adjust(_ parameter: EffectParameter, to value: Double, for id: UUID, scope: IconScope) {
        let inherited = preferredEffectSettings ?? EffectSettings()
        if scope == .allIcons {
            var defaults = inherited
            defaults.set(parameter, to: value)
            preferredEffectSettings = defaults
        }
        for i in launchers.indices where scope == .allIcons || launchers[i].id == id {
            var settings = launchers[i].effectSettings ?? inherited
            settings.set(parameter, to: value)
            launchers[i].effectSettings = settings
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
