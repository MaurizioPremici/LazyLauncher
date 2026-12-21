import AppKit
import Combine
import Foundation
import SwiftUI

enum MCPMode: String, Codable, CaseIterable {
    case off
    case editing
    case play

    var label: String {
        switch self {
        case .off:     return "OFF"
        case .editing: return "MCP EDITING"
        case .play:    return "MCP PLAY"
        }
    }
}

enum AIStrategy: String, Codable, CaseIterable, Identifiable {
    case balanced
    case aggressive
    case defensive
    case chaotic

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .balanced:   return "BAL"
        case .aggressive: return "AGG"
        case .defensive:  return "DEF"
        case .chaotic:    return "CHS"
        }
    }
}

struct LiveLayer: Codable, Equatable, Identifiable {
    var id: String
    var kind: String                 // "noise" | "glitch" | "scanlines" | "tint" | "vignette" | "grid" | "flash"
    var placement: String = "below"  // "below" | "above"
    var color: String = "cyan"       // default/red/green/cyan/magenta/amber/gold/white/rainbow
    var opacity: Double = 0.35       // 0.0 ... 1.0
    var intensity: Double = 0.6      // 0.0 ... 1.0
    var speed: Double = 1.0          // 0.0 ... 4.0
    var blendMode: String = "normal" // "normal" | "screen" | "multiply" | "plusLighter"
    var enabled: Bool = true

    mutating func clamped() {
        kind = kind.lowercased()
        placement = (placement.lowercased() == "above") ? "above" : "below"
        color = color.lowercased()
        blendMode = blendMode.lowercased()
        opacity = min(1.0, max(0.0, opacity))
        intensity = min(1.0, max(0.0, intensity))
        speed = min(4.0, max(0.0, speed))
    }
}

struct LiveTuning: Codable, Equatable {
    var enemySpeedScale: Double = 1.0
    var spawnRateScale: Double = 1.0
    var fireCooldownScale: Double = 1.0
    var maxEnemiesBonus: Int = 0
    var enemyHpScale: Double = 1.0
    var playerDamageBonus: Int = 0
    var glitchIntensity: Double = 0.0
    var tintName: String = "none"
    // Extended live visual, FX & weapon controls (0 rebuild!)
    var laserColor: String = "default"
    var playerColor: String = "default"
    var enemyTint: String = "default"
    var scanlinesOpacity: Double = 0.18
    var glitchOnKill: Bool = false
    var screenShakeScale: Double = 1.0
    var boltSizeScale: Double = 1.0
    var boltSpeedScale: Double = 1.0
    var multishotCount: Int = 1
    // Dynamic live layer stack (replaces rigid single overlay!)
    var layers: [LiveLayer] = []
    // v7.3.0: Dynamic Retro Text, Particles, Sprite & HUD controls (0 rebuild!)
    var killMessages: [String] = []
    var textStyle: String = "glow"        // "glow" | "shadow" | "rainbow" | "glitch" | "bounce" | "pixel"
    var textColor: String = "gold"
    var textScale: Double = 1.0           // 0.7 ... 2.2
    var particleColor: String = "default" // default/rainbow/cyan/magenta/gold/red/green/white
    var particleScale: Double = 1.0       // 0.5 ... 3.0
    var spriteScale: Double = 1.0         // 0.6 ... 2.0
    var sfxPitch: Double = 1.0            // 0.5 ... 2.0
    var hudAccent: String = "default"     // default/rainbow/cyan/magenta/gold/red/green/white

    static let `default` = LiveTuning()

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enemySpeedScale   = try c.decodeIfPresent(Double.self, forKey: .enemySpeedScale)   ?? 1.0
        spawnRateScale    = try c.decodeIfPresent(Double.self, forKey: .spawnRateScale)    ?? 1.0
        fireCooldownScale = try c.decodeIfPresent(Double.self, forKey: .fireCooldownScale) ?? 1.0
        maxEnemiesBonus   = try c.decodeIfPresent(Int.self,    forKey: .maxEnemiesBonus)   ?? 0
        enemyHpScale      = try c.decodeIfPresent(Double.self, forKey: .enemyHpScale)      ?? 1.0
        playerDamageBonus = try c.decodeIfPresent(Int.self,    forKey: .playerDamageBonus) ?? 0
        glitchIntensity   = try c.decodeIfPresent(Double.self, forKey: .glitchIntensity)   ?? 0.0
        tintName          = try c.decodeIfPresent(String.self, forKey: .tintName)          ?? "none"
        laserColor        = try c.decodeIfPresent(String.self, forKey: .laserColor)        ?? "default"
        playerColor       = try c.decodeIfPresent(String.self, forKey: .playerColor)       ?? "default"
        enemyTint         = try c.decodeIfPresent(String.self, forKey: .enemyTint)         ?? "default"
        scanlinesOpacity  = try c.decodeIfPresent(Double.self, forKey: .scanlinesOpacity)  ?? 0.18
        glitchOnKill      = try c.decodeIfPresent(Bool.self,   forKey: .glitchOnKill)      ?? false
        screenShakeScale  = try c.decodeIfPresent(Double.self, forKey: .screenShakeScale)  ?? 1.0
        boltSizeScale     = try c.decodeIfPresent(Double.self, forKey: .boltSizeScale)     ?? 1.0
        boltSpeedScale    = try c.decodeIfPresent(Double.self, forKey: .boltSpeedScale)    ?? 1.0
        multishotCount    = try c.decodeIfPresent(Int.self,    forKey: .multishotCount)    ?? 1
        layers            = try c.decodeIfPresent([LiveLayer].self, forKey: .layers)       ?? []
        killMessages      = try c.decodeIfPresent([String].self, forKey: .killMessages)    ?? []
        textStyle         = try c.decodeIfPresent(String.self, forKey: .textStyle)         ?? "glow"
        textColor         = try c.decodeIfPresent(String.self, forKey: .textColor)         ?? "gold"
        textScale         = try c.decodeIfPresent(Double.self, forKey: .textScale)         ?? 1.0
        particleColor     = try c.decodeIfPresent(String.self, forKey: .particleColor)     ?? "default"
        particleScale     = try c.decodeIfPresent(Double.self, forKey: .particleScale)     ?? 1.0
        spriteScale       = try c.decodeIfPresent(Double.self, forKey: .spriteScale)       ?? 1.0
        sfxPitch          = try c.decodeIfPresent(Double.self, forKey: .sfxPitch)          ?? 1.0
        hudAccent         = try c.decodeIfPresent(String.self, forKey: .hudAccent)         ?? "default"
    }

    mutating func clamped() {
        enemySpeedScale   = min(3.0, max(0.3, enemySpeedScale))
        spawnRateScale    = min(3.0, max(0.3, spawnRateScale))
        fireCooldownScale = min(2.5, max(0.25, fireCooldownScale))
        maxEnemiesBonus   = min(15, max(-5, maxEnemiesBonus))
        enemyHpScale      = min(4.0, max(0.5, enemyHpScale))
        playerDamageBonus = min(4, max(0, playerDamageBonus))
        glitchIntensity   = min(1.0, max(0.0, glitchIntensity))
        tintName          = tintName.lowercased()
        laserColor        = laserColor.lowercased()
        playerColor       = playerColor.lowercased()
        enemyTint         = enemyTint.lowercased()
        scanlinesOpacity  = min(0.8, max(0.0, scanlinesOpacity))
        screenShakeScale  = min(3.0, max(0.0, screenShakeScale))
        boltSizeScale     = min(3.0, max(0.5, boltSizeScale))
        boltSpeedScale    = min(2.5, max(0.5, boltSpeedScale))
        multishotCount    = min(5, max(1, multishotCount))
        layers            = layers.map { var l = $0; l.clamped(); return l }
        killMessages      = killMessages.map { String($0.prefix(32)) }.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        textStyle         = textStyle.lowercased()
        textColor         = textColor.lowercased()
        textScale         = min(2.2, max(0.7, textScale))
        particleColor     = particleColor.lowercased()
        particleScale     = min(3.0, max(0.5, particleScale))
        spriteScale       = min(2.0, max(0.6, spriteScale))
        sfxPitch          = min(2.0, max(0.5, sfxPitch))
        hudAccent         = hudAccent.lowercased()
    }

    func merged(with patch: LiveTuningPatch) -> LiveTuning {
        var copy = self
        if let v = patch.enemySpeedScale   { copy.enemySpeedScale = v }
        if let v = patch.spawnRateScale    { copy.spawnRateScale = v }
        if let v = patch.fireCooldownScale { copy.fireCooldownScale = v }
        if let v = patch.maxEnemiesBonus   { copy.maxEnemiesBonus = v }
        if let v = patch.enemyHpScale      { copy.enemyHpScale = v }
        if let v = patch.playerDamageBonus { copy.playerDamageBonus = v }
        if let v = patch.glitchIntensity   { copy.glitchIntensity = v }
        if let v = patch.tintName          { copy.tintName = v }
        if let v = patch.laserColor        { copy.laserColor = v }
        if let v = patch.playerColor       { copy.playerColor = v }
        if let v = patch.enemyTint         { copy.enemyTint = v }
        if let v = patch.scanlinesOpacity  { copy.scanlinesOpacity = v }
        if let v = patch.glitchOnKill      { copy.glitchOnKill = v }
        if let v = patch.screenShakeScale  { copy.screenShakeScale = v }
        if let v = patch.boltSizeScale     { copy.boltSizeScale = v }
        if let v = patch.boltSpeedScale    { copy.boltSpeedScale = v }
        if let v = patch.multishotCount    { copy.multishotCount = v }
        if let v = patch.layers            { copy.layers = v }
        if let v = patch.killMessages      { copy.killMessages = v }
        if let v = patch.textStyle         { copy.textStyle = v }
        if let v = patch.textColor         { copy.textColor = v }
        if let v = patch.textScale         { copy.textScale = v }
        if let v = patch.particleColor     { copy.particleColor = v }
        if let v = patch.particleScale     { copy.particleScale = v }
        if let v = patch.spriteScale       { copy.spriteScale = v }
        if let v = patch.sfxPitch          { copy.sfxPitch = v }
        if let v = patch.hudAccent         { copy.hudAccent = v }
        copy.clamped()
        return copy
    }
}

struct LiveTuningPatch: Codable {
    var enemySpeedScale: Double?
    var spawnRateScale: Double?
    var fireCooldownScale: Double?
    var maxEnemiesBonus: Int?
    var enemyHpScale: Double?
    var playerDamageBonus: Int?
    var glitchIntensity: Double?
    var tintName: String?
    var laserColor: String?
    var playerColor: String?
    var enemyTint: String?
    var scanlinesOpacity: Double?
    var glitchOnKill: Bool?
    var screenShakeScale: Double?
    var boltSizeScale: Double?
    var boltSpeedScale: Double?
    var multishotCount: Int?
    var layers: [LiveLayer]?
    var killMessages: [String]?
    var textStyle: String?
    var textColor: String?
    var textScale: Double?
    var particleColor: String?
    var particleScale: Double?
    var spriteScale: Double?
    var sfxPitch: Double?
    var hudAccent: String?
}

struct AIOpponentState: Codable, Equatable {
    var active: Bool = false
    var strategy: AIStrategy = .balanced
    var difficulty: Double = 0.65
    var aiScore: Int = 0
    var aiLives: Int = 3
    var aiX: Double = 0.5
    var aiY: Double = 0.18
    var taunt: String = ""
    var lastAction: String = ""
    var lastActionAt: TimeInterval = 0
}

struct AIBridgeCommand: Codable {
    var cmd: String
    var mode: String?
    var game: String?
    var era: Int?
    var intensity: Double?
    var tint: String?
    var text: String?
    var kind: String?
    var paused: Bool?
    var typing: Bool?
    var tuning: LiveTuningPatch?
    var strategy: String?
    var difficulty: Double?
    var aiAction: String?
    var layer: LiveLayer?
    var layerId: String?
    var layers: [LiveLayer]?
}

struct AIBridgeState: Codable {
    var updatedAt: TimeInterval
    var isOpen: Bool
    var game: String
    var era: String
    var eraIndex: Int
    var score: Int
    var lives: Int
    var wave: Int
    var enemies: Int
    var bossActive: Bool
    var statusLine: String
    var liveGlitch: Double
    var liveTint: String
    var mode: String = MCPMode.off.rawValue
    var mcpGodMode: Bool = false
    var isPaused: Bool = false
    var stagedSprites: Int = 0
    var stagedTuning: Bool = false
    var confirmedTuning: Bool = false
    var compileRequested: Bool = false
    var tuning: LiveTuning = .default
    var aiOpponent: AIOpponentState = AIOpponentState()
}

struct CompileRequestManifest: Codable {
    var requestedAt: TimeInterval
    var game: String
    var tuning: LiveTuning
    var confirmedSprites: [String]
    var note: String
}

/// Lightweight local file IPC bridge (`~/Library/Application Support/LazyLauncher/ai_bridge/`)
/// supporting two distinct modes:
/// - `MCP EDITING`: Live preview at 0 rebuild (sprites + `tuning.json` + FX), God Mode, Pause/Play, Save & Compile.
/// - `MCP PLAY`: Hybrid 60 FPS local AI rival controlled strategically via MCP (real damage, real score duel, chat).
@MainActor
final class AIBridgeController: ObservableObject {
    static let shared = AIBridgeController()
    private static let modeKey = "LazyLauncher.Arcade.MCPMode"
    private static let legacyEnabledKey = "LazyLauncher.Arcade.MCPEnabled"

    @Published var mode: MCPMode = {
        if let raw = UserDefaults.standard.string(forKey: modeKey),
           let parsed = MCPMode(rawValue: raw) {
            return parsed
        }
        return UserDefaults.standard.bool(forKey: legacyEnabledKey) ? .editing : .off
    }() {
        didSet {
            guard mode != oldValue else { return }
            UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey)
            UserDefaults.standard.set(mode != .off, forKey: Self.legacyEnabledKey)
            handleModeChange(from: oldValue, to: mode)
        }
    }

    /// Backward-compatible convenience property: `true` whenever `.editing` or `.play` is active.
    var isEnabled: Bool {
        get { mode != .off }
        set { mode = newValue ? (mode == .off ? .editing : mode) : .off }
    }

    var isEditingMode: Bool { mode == .editing }
    var isPlayMode: Bool { mode == .play }
    /// God Mode applies strictly inside `MCP EDITING` — in `MCP PLAY` you fight for real!
    var isGodMode: Bool { mode == .editing }
    /// True while typing inside MCP Chat or any text field — games must never swallow key events.
    var isTypingInChat: Bool { showingChat || (NSApp.keyWindow?.firstResponder is NSTextView) }

    @Published var tuning: LiveTuning = .default
    @Published var hasStagedTuning: Bool = false
    @Published var hasConfirmedTuning: Bool = false
    @Published var hasConfirmedAssets: Bool = false
    @Published var compileRequested: Bool = false

    @Published var aiOpponent: AIOpponentState = AIOpponentState()
    @Published var aiActionCounter: Int = 0

    @Published var liveGlitchIntensity: Double = 0
    @Published var liveTintName: String = "none"
    @Published var liveTintColor: Color = .clear
    @Published var lastAIText: String = ""
    @Published var isPaused: Bool = false
    @Published var pendingReviewMessage: String? = nil
    @Published var stagingRevision: Int = 0
    @Published var stagedSpriteCount: Int = 0
    @Published var statusToast: String? = nil
    @Published var chatMessages: [MCPChatMessage] = []
    @Published var showingChat: Bool = false
    @Published var isChatDetached: Bool = false
    @Published var unreadChatCount: Int = 0
    @Published var aiTyping: Bool = false

    var onSpawnEnemy: ((String) -> Void)?
    var onDropItem: ((String) -> Void)?
    var onSetEra: ((Int) -> Void)?
    var onSayOperator: ((String) -> Void)?
    var onAIAction: ((String) -> Void)?
    var onSpawnText: ((String, String?, String?, Double?) -> Void)?
    var stateProvider: (() -> AIBridgeState)?

    private var timer: AnyCancellable?
    private var tickCount = 0
    private var spriteCache: [String: NSImage] = [:]
    private var lastStagingStamp: Date = .distantPast

    let bridgeDir: URL = {
        let appSup = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSup.appendingPathComponent("LazyLauncher/ai_bridge", isDirectory: true)
    }()

    var stagingDir: URL { bridgeDir.appendingPathComponent("staging", isDirectory: true) }
    var confirmedDir: URL { bridgeDir.appendingPathComponent("confirmed", isDirectory: true) }
    var stagingSpritesDir: URL { stagingDir.appendingPathComponent("sprites", isDirectory: true) }
    var confirmedSpritesDir: URL { confirmedDir.appendingPathComponent("sprites", isDirectory: true) }
    var stagingTuningURL: URL { stagingDir.appendingPathComponent("tuning.json") }
    var confirmedTuningURL: URL { confirmedDir.appendingPathComponent("tuning.json") }
    var compileRequestURL: URL { bridgeDir.appendingPathComponent("compile_request.json") }
    private var stateURL: URL { bridgeDir.appendingPathComponent("state.json") }
    private var commandsURL: URL { bridgeDir.appendingPathComponent("commands.jsonl") }
    private var chatURL: URL { bridgeDir.appendingPathComponent("chat.jsonl") }

    private init() {
        let fm = FileManager.default
        try? fm.createDirectory(at: stagingSpritesDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: confirmedSpritesDir, withIntermediateDirectories: true)
        loadChat()
        reloadStaging()
        compileRequested = fm.fileExists(atPath: compileRequestURL.path)
        aiOpponent.active = (mode == .play)
    }

    private func handleModeChange(from oldMode: MCPMode, to newMode: MCPMode) {
        switch newMode {
        case .off:
            liveGlitchIntensity = 0
            liveTintName = "none"
            liveTintColor = .clear
            isPaused = false
            aiTyping = false
            showingChat = false
            pendingReviewMessage = nil
            aiOpponent.active = false
            aiOpponent.taunt = ""
            stagingRevision &+= 1
            stop()
            flashToast("MCP OFF")
        case .editing:
            aiOpponent.active = false
            isPaused = false
            reloadStaging()
            if ArcadeHubState.shared.isActive { start() }
            flashToast("MCP EDITING • Live 0-rebuild")
        case .play:
            isPaused = false
            aiOpponent.active = true
            aiOpponent.aiScore = 0
            aiOpponent.aiLives = 3
            aiOpponent.taunt = "PRONTO A SFIDARTI"
            aiOpponent.lastAction = ""
            reloadStaging()
            if ArcadeHubState.shared.isActive { start() }
            flashToast("MCP PLAY • VS AI (\(aiOpponent.strategy.shortLabel))")
        }
        writeState()
    }

    func toggleMode(_ target: MCPMode) {
        mode = (mode == target) ? .off : target
    }

    func setAIStrategy(_ strategy: AIStrategy, difficulty: Double? = nil) {
        aiOpponent.strategy = strategy
        if let difficulty {
            aiOpponent.difficulty = min(1.0, max(0.1, difficulty))
        }
        flashToast("AI: \(strategy.rawValue.uppercased()) • \(Int(aiOpponent.difficulty * 100))%")
        writeState()
    }

    func recordAIScore(_ points: Int) {
        guard isPlayMode else { return }
        aiOpponent.aiScore += max(0, points)
    }

    func resetAIScore() {
        aiOpponent.aiScore = 0
        aiOpponent.aiLives = 3
    }

    func triggerAIAction(_ action: String) {
        let clean = action.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        aiOpponent.lastAction = clean
        aiOpponent.lastActionAt = Date().timeIntervalSince1970
        aiActionCounter &+= 1
        onAIAction?(clean)
        flashToast("AI ACTION: \(clean.uppercased())")
        writeState()
    }

    func loadChat() {
        guard let raw = try? String(contentsOf: chatURL, encoding: .utf8) else { return }
        let dec = JSONDecoder()
        let parsed = raw.split(separator: "\n").compactMap { line -> MCPChatMessage? in
            guard let data = line.data(using: .utf8) else { return nil }
            return try? dec.decode(MCPChatMessage.self, from: data)
        }
        chatMessages = Array(parsed.suffix(80))
    }

    private func saveChat() {
        let enc = JSONEncoder()
        let lines = chatMessages.suffix(80).compactMap { msg -> String? in
            guard let d = try? enc.encode(msg) else { return nil }
            return String(data: d, encoding: .utf8)
        }
        try? (lines.joined(separator: "\n") + (lines.isEmpty ? "" : "\n")).write(to: chatURL, atomically: true, encoding: .utf8)
    }

    func appendChatMessage(role: String, text: String, imageFilename: String? = nil, openDrawer: Bool = false) {
        let msg = MCPChatMessage(role: role, text: text, imageFilename: imageFilename)
        chatMessages.append(msg)
        saveChat()
        if openDrawer {
            showingChat = true
            unreadChatCount = 0
        } else if role != "user" && !showingChat {
            unreadChatCount += 1
        }
    }

    func markApproval(id: String, state: String) {
        if let idx = chatMessages.firstIndex(where: { $0.id == id }) {
            chatMessages[idx].resolved = state
            saveChat()
        }
    }

    func reloadStaging() {
        spriteCache.removeAll()
        let fm = FileManager.default
        let stagedFiles = (try? fm.contentsOfDirectory(atPath: stagingSpritesDir.path)) ?? []
        stagedSpriteCount = stagedFiles.filter { !$0.hasPrefix(".") && ($0.hasSuffix(".png") || $0.hasSuffix(".jpg")) }.count

        let confirmedFiles = (try? fm.contentsOfDirectory(atPath: confirmedSpritesDir.path)) ?? []
        hasConfirmedAssets = confirmedFiles.contains { !$0.hasPrefix(".") && ($0.hasSuffix(".png") || $0.hasSuffix(".jpg")) }

        hasStagedTuning = fm.fileExists(atPath: stagingTuningURL.path)
        hasConfirmedTuning = fm.fileExists(atPath: confirmedTuningURL.path)

        let activeTuningURL: URL? = isEditingMode && hasStagedTuning
            ? stagingTuningURL
            : (hasConfirmedTuning ? confirmedTuningURL : (isEnabled && hasStagedTuning ? stagingTuningURL : nil))

        if let url = activeTuningURL,
           let data = try? Data(contentsOf: url),
           var loaded = try? JSONDecoder().decode(LiveTuning.self, from: data) {
            loaded.clamped()
            tuning = loaded
            applyFX(intensity: loaded.glitchIntensity, tint: loaded.tintName)
        } else {
            tuning = .default
        }

        stagingRevision &+= 1
        lastStagingStamp = Date()
    }

    func resolvedColor(named raw: String, time: Double, phase: Double = 0, fallback: Color) -> Color {
        switch raw.lowercased() {
        case "rainbow":
            let hue = (time * 1.45 + phase).truncatingRemainder(dividingBy: 1.0)
            return Color(hue: hue < 0 ? hue + 1 : hue, saturation: 0.96, brightness: 1.0)
        case "cyan":    return Color(red: 0.14, green: 0.96, blue: 1.0)
        case "magenta": return Color(red: 1.0, green: 0.22, blue: 0.84)
        case "gold":    return Color(red: 1.0, green: 0.86, blue: 0.18)
        case "red":     return Color(red: 1.0, green: 0.16, blue: 0.24)
        case "green":   return Color(red: 0.18, green: 1.0, blue: 0.34)
        case "white":   return .white
        case "amber":   return Color(red: 1.0, green: 0.68, blue: 0.12)
        default:        return fallback
        }
    }

    func triggerGlitchOnKill() {
        guard tuning.glitchOnKill else { return }
        let palette = ["red", "cyan", "green", "magenta", "amber"]
        let candidates = palette.filter { $0 != liveTintName }
        let nextTint = candidates.randomElement() ?? "cyan"
        let nextIntensity = Double.random(in: 0.52...0.98)
        applyFX(intensity: nextIntensity, tint: nextTint)
    }

    func applyTuningPatch(_ patch: LiveTuningPatch, stageOnly: Bool = true) {
        var next = tuning.merged(with: patch)
        next.clamped()
        tuning = next
        applyFX(intensity: next.glitchIntensity, tint: next.tintName)

        let targetURL = stageOnly ? stagingTuningURL : confirmedTuningURL
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(next) {
            try? FileManager.default.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: targetURL, options: .atomic)
        }
        hasStagedTuning = FileManager.default.fileExists(atPath: stagingTuningURL.path)
        hasConfirmedTuning = FileManager.default.fileExists(atPath: confirmedTuningURL.path)
        stagingRevision &+= 1
        flashToast("Tuning live aggiornato (0 rebuild)")
        writeState()
    }

    private func applyFX(intensity: Double?, tint: String?) {
        if let v = intensity {
            liveGlitchIntensity = min(1.0, max(0.0, v))
        }
        if let t = tint?.lowercased() {
            liveTintName = t
            switch t {
            case "green", "lcd", "gameboy": liveTintColor = Color(red: 0.56, green: 0.78, blue: 0.10)
            case "red", "crimson", "vboy":  liveTintColor = Color(red: 1.0, green: 0.08, blue: 0.18)
            case "cyan", "vhs":             liveTintColor = Color(red: 0.12, green: 0.94, blue: 1.0)
            case "amber", "term":           liveTintColor = Color(red: 1.0, green: 0.68, blue: 0.12)
            case "magenta", "vapor":        liveTintColor = Color(red: 1.0, green: 0.22, blue: 0.78)
            default:                        liveTintColor = .clear; liveTintName = "none"
            }
        }
    }

    /// Loads staged draft sprite first (while MCP EDITING/ON), then confirmed sprite, returning nil to fall back to Assets.xcassets.
    func liveSpriteImage(named raw: String) -> NSImage? {
        let safe = URL(fileURLWithPath: raw).lastPathComponent
        guard !safe.isEmpty else { return nil }
        let cacheKey = "\(safe)|\(mode.rawValue)|\(stagingRevision)"
        if let cached = spriteCache[cacheKey] { return cached }

        let fm = FileManager.default
        let candidates: [URL] = isEnabled
            ? [
                stagingSpritesDir.appendingPathComponent("\(safe).png"),
                stagingSpritesDir.appendingPathComponent("\(safe).jpg"),
                confirmedSpritesDir.appendingPathComponent("\(safe).png"),
                confirmedSpritesDir.appendingPathComponent("\(safe).jpg")
            ]
            : [
                confirmedSpritesDir.appendingPathComponent("\(safe).png"),
                confirmedSpritesDir.appendingPathComponent("\(safe).jpg")
            ]

        for url in candidates where fm.fileExists(atPath: url.path) {
            if let img = NSImage(contentsOf: url) {
                if spriteCache.count >= 48 { spriteCache.removeAll() }
                spriteCache[cacheKey] = img
                return img
            }
        }
        return nil
    }

    var hasPendingStage: Bool {
        stagedSpriteCount > 0 || hasStagedTuning
    }

    var hasSavedForCompile: Bool {
        hasConfirmedAssets || hasConfirmedTuning || hasPendingStage
    }

    func confirmStaging() {
        let fm = FileManager.default
        try? fm.createDirectory(at: confirmedSpritesDir, withIntermediateDirectories: true)
        let files = (try? fm.contentsOfDirectory(at: stagingSpritesDir, includingPropertiesForKeys: nil)) ?? []
        var promoted = 0
        for file in files where !file.lastPathComponent.hasPrefix(".") {
            let dst = confirmedSpritesDir.appendingPathComponent(file.lastPathComponent)
            try? fm.removeItem(at: dst)
            if (try? fm.moveItem(at: file, to: dst)) != nil {
                promoted += 1
            }
        }
        if fm.fileExists(atPath: stagingTuningURL.path) {
            try? fm.removeItem(at: confirmedTuningURL)
            if (try? fm.moveItem(at: stagingTuningURL, to: confirmedTuningURL)) != nil {
                promoted += 1
            }
        }
        pendingReviewMessage = nil
        isPaused = false
        reloadStaging()
        flashToast(promoted > 0 ? "Confermate \(promoted) modifiche live" : "Impostazioni confermate")
        writeState()
    }

    func cancelStaging() {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: stagingSpritesDir, includingPropertiesForKeys: nil)) ?? []
        for file in files {
            try? fm.removeItem(at: file)
        }
        try? fm.removeItem(at: stagingTuningURL)
        pendingReviewMessage = nil
        isPaused = false
        liveGlitchIntensity = 0
        liveTintName = "none"
        liveTintColor = .clear
        reloadStaging()
        flashToast("Rollback modifiche staging")
        writeState()
    }

    func requestSaveAndCompile(note: String = "Salva modifiche confermate e compila betterDock") {
        if hasPendingStage {
            confirmStaging()
        }
        let fm = FileManager.default
        let confirmedFiles = ((try? fm.contentsOfDirectory(atPath: confirmedSpritesDir.path)) ?? [])
            .filter { !$0.hasPrefix(".") && ($0.hasSuffix(".png") || $0.hasSuffix(".jpg")) }
            .sorted()

        let manifest = CompileRequestManifest(
            requestedAt: Date().timeIntervalSince1970,
            game: ArcadeHubState.shared.selectedGame.rawValue,
            tuning: tuning,
            confirmedSprites: confirmedFiles,
            note: note
        )
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(manifest) {
            try? data.write(to: compileRequestURL, options: .atomic)
        }
        compileRequested = true
        appendChatMessage(
            role: "user",
            text: "SALVA E COMPILA: \(confirmedFiles.count) sprite + tuning (\(ArcadeHubState.shared.selectedGame.rawValue)). Pronto per integrare nel sorgente!"
        )
        flashToast("Richiesta Salva & Compila inviata")
        writeState()
    }

    private func flashToast(_ msg: String) {
        statusToast = msg
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            if self?.statusToast == msg { self?.statusToast = nil }
        }
    }

    func start() {
        guard isEnabled else {
            stop()
            return
        }
        timer?.cancel()
        writeState()
        timer = Timer.publish(every: 0.16, on: .main, in: .common).autoconnect().sink { [weak self] _ in
            guard let self else { return }
            self.drainCommands()
            self.tickCount &+= 1
            if self.tickCount % 6 == 0 {
                self.checkExternalStagingUpdate()
            }
            if self.tickCount % 3 == 0 {
                self.writeState()
            }
        }
    }

    func stop() {
        timer?.cancel()
        timer = nil
        writeState(forceClosed: true)
    }

    private func checkExternalStagingUpdate() {
        guard isEditingMode else { return }
        let fm = FileManager.default
        if let attrs = try? fm.attributesOfItem(atPath: stagingTuningURL.path),
           let mod = attrs[.modificationDate] as? Date,
           mod > lastStagingStamp {
            reloadStaging()
            flashToast("tuning.json aggiornato live")
        }
    }

    private func writeState(forceClosed: Bool = false) {
        let hub = ArcadeHubState.shared
        var st = stateProvider?() ?? AIBridgeState(
            updatedAt: Date().timeIntervalSince1970,
            isOpen: hub.isActive && !forceClosed,
            game: hub.selectedGame.rawValue,
            era: "",
            eraIndex: 0,
            score: 0,
            lives: 0,
            wave: 1,
            enemies: 0,
            bossActive: false,
            statusLine: lastAIText,
            liveGlitch: liveGlitchIntensity,
            liveTint: liveTintName
        )
        st.updatedAt = Date().timeIntervalSince1970
        st.isOpen = hub.isActive && !forceClosed
        st.game = hub.selectedGame.rawValue
        st.liveGlitch = liveGlitchIntensity
        st.liveTint = liveTintName
        st.mode = mode.rawValue
        st.mcpGodMode = isGodMode
        st.isPaused = isPaused
        st.stagedSprites = stagedSpriteCount
        st.stagedTuning = hasStagedTuning
        st.confirmedTuning = hasConfirmedTuning
        st.compileRequested = compileRequested
        st.tuning = tuning
        st.aiOpponent = aiOpponent
        if let data = try? JSONEncoder().encode(st) {
            try? data.write(to: stateURL, options: .atomic)
        }
    }

    private func drainCommands() {
        guard FileManager.default.fileExists(atPath: commandsURL.path),
              let raw = try? String(contentsOf: commandsURL, encoding: .utf8),
              !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        try? "".write(to: commandsURL, atomically: true, encoding: .utf8)

        let decoder = JSONDecoder()
        for line in raw.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let cmd = try? decoder.decode(AIBridgeCommand.self, from: data) else { continue }
            execute(cmd)
        }
    }

    func execute(_ c: AIBridgeCommand) {
        switch c.cmd {
        case "set_mode":
            if let raw = c.mode?.lowercased(), let target = MCPMode(rawValue: raw) {
                mode = target
            }
        case "set_game":
            guard let g = c.game?.lowercased() else { return }
            if let match = ArcadeGameKind.allCases.first(where: {
                $0.rawValue.lowercased().contains(g) || $0.shortLabel.lowercased() == g
            }) {
                ArcadeHubState.shared.selectedGame = match
                ArcadeHubState.shared.showingMenu = false
                if !ArcadeHubState.shared.isActive {
                    ArcadeWindowController.shared.show(game: match)
                }
            }
        case "set_glitch":
            applyFX(intensity: c.intensity, tint: c.tint)
            if (c.intensity ?? 0) >= 0.95 {
                ArcadeHubState.shared.glitchID &+= 1
            }
        case "set_tuning":
            if let patch = c.tuning {
                applyTuningPatch(patch, stageOnly: true)
            }
        case "set_layers":
            if let ls = c.layers {
                var patch = LiveTuningPatch()
                patch.layers = ls
                applyTuningPatch(patch, stageOnly: true)
            }
        case "upsert_layer":
            if var l = c.layer {
                l.clamped()
                var next = tuning.layers
                if let idx = next.firstIndex(where: { $0.id == l.id }) {
                    next[idx] = l
                } else {
                    next.append(l)
                }
                var patch = LiveTuningPatch()
                patch.layers = next
                applyTuningPatch(patch, stageOnly: true)
            }
        case "remove_layer":
            if let lid = c.layerId {
                var patch = LiveTuningPatch()
                patch.layers = tuning.layers.filter { $0.id != lid }
                applyTuningPatch(patch, stageOnly: true)
            }
        case "clear_layers":
            var patch = LiveTuningPatch()
            patch.layers = []
            applyTuningPatch(patch, stageOnly: true)
        case "spawn_text":
            if let txt = c.text?.trimmingCharacters(in: .whitespacesAndNewlines), !txt.isEmpty {
                onSpawnText?(String(txt.prefix(36)), c.kind, c.tint, c.intensity)
            }
        case "capture_snapshot":
            ArcadeWindowController.shared.captureSnapshot()
        case "set_ai_opponent":
            if !isPlayMode { mode = .play }
            if let s = c.strategy?.lowercased(), let strat = AIStrategy(rawValue: s) {
                aiOpponent.strategy = strat
            }
            if let d = c.difficulty {
                aiOpponent.difficulty = min(1.0, max(0.1, d))
            }
            if let taunt = c.text?.trimmingCharacters(in: .whitespacesAndNewlines), !taunt.isEmpty {
                aiOpponent.taunt = String(taunt.prefix(48)).uppercased()
            }
            if let act = c.aiAction, !act.isEmpty {
                triggerAIAction(act)
            }
        case "set_era":
            if let e = c.era { onSetEra?(e) }
        case "say":
            if let txt = c.text, !txt.isEmpty {
                lastAIText = String(txt.prefix(28)).uppercased()
                onSayOperator?(lastAIText)
            }
        case "spawn":
            if let k = c.kind { onSpawnEnemy?(k.lowercased()) }
        case "drop":
            if let k = c.kind { onDropItem?(k.lowercased()) }
        case "reload_staging":
            reloadStaging()
            flashToast("Live update (\(stagedSpriteCount) sprite\(hasStagedTuning ? " + tuning" : ""))")
        case "changes_ready":
            aiTyping = false
            reloadStaging()
            let msg = c.text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                ? c.text!
                : "Modifiche pronte — prova il gioco"
            pendingReviewMessage = msg
            appendChatMessage(role: "approval", text: msg, openDrawer: true)
        case "chat_ai":
            aiTyping = false
            if let txt = c.text?.trimmingCharacters(in: .whitespacesAndNewlines), !txt.isEmpty {
                appendChatMessage(role: "ai", text: txt, openDrawer: true)
                flashToast("Nuovo messaggio AI")
            }
        case "set_typing":
            aiTyping = c.typing ?? true
            if aiTyping && !showingChat {
                flashToast("AI sta scrivendo…")
            }
        case "set_pause":
            isPaused = c.paused ?? !isPaused
        case "confirm_staging":
            confirmStaging()
        case "cancel_staging":
            cancelStaging()
        case "save_compile":
            requestSaveAndCompile(note: c.text ?? "Richiesta via MCP")
        default:
            break
        }
        writeState()
    }
}

/// Drop-in hot-reload image view: checks `staging/sprites/` (when MCP ON) -> `confirmed/sprites/` -> compiled `Assets.xcassets`.
struct LiveSpriteImage: View {
    @ObservedObject private var bridge = AIBridgeController.shared
    let name: String
    var interpolation: Image.Interpolation = .high

    var body: some View {
        let _ = bridge.stagingRevision
        if let nsImg = bridge.liveSpriteImage(named: name) {
            Image(nsImage: nsImg)
                .interpolation(interpolation)
                .resizable()
        } else {
            Image(name)
                .interpolation(interpolation)
                .resizable()
        }
    }
}
