import AppKit
import Combine
import SwiftUI

// MARK: - 13 Historical Retro Hardware Eras

enum RetroEra: Int, CaseIterable, Codable {
    case pong1972 = 0
    case atari1977
    case arcade1978
    case amber1981
    case vectrex1983
    case nes1985
    case gameboy1989
    case virtualBoy1991
    case pc981993
    case vapor1995
    case ps11998
    case y2k2000
    case kernelNull

    var code: String {
        switch self {
        case .pong1972:       return "1972 PONG"
        case .atari1977:      return "1977 2600"
        case .arcade1978:     return "1978 COIN"
        case .amber1981:      return "1981 TERM"
        case .vectrex1983:    return "1983 VEC"
        case .nes1985:        return "1985 8BIT"
        case .gameboy1989:    return "1989 DMG"
        case .virtualBoy1991: return "1991 VBOY"
        case .pc981993:       return "1993 PC98"
        case .vapor1995:      return "1995 VAPR"
        case .ps11998:        return "1998 PS1"
        case .y2k2000:        return "2000 Y2K"
        case .kernelNull:     return "NULL://EXE"
        }
    }

    var quote: String {
        switch self {
        case .pong1972:       return "BALL SPEED++"
        case .atari1977:      return "INSERT CART"
        case .arcade1978:     return "INSERT COIN"
        case .amber1981:      return "READY> RUN"
        case .vectrex1983:    return "VECTOR LOCK"
        case .nes1985:        return "STAGE 1-1"
        case .gameboy1989:    return "IT'S JUST A..."
        case .virtualBoy1991: return "RED ALERT"
        case .pc981993:       return "FIRMWARE 1.0"
        case .vapor1995:      return "AESTHETIC 95"
        case .ps11998:        return "NO DISC ERR"
        case .y2k2000:        return "Y2K OVERFLOW"
        case .kernelNull:     return "END OF TAPE"
        }
    }

    var monsterPool: [GlitchEnemyKind] {
        switch self {
        case .pong1972:       return [.cat, .spider]
        case .atari1977:      return [.zombie, .spider]
        case .arcade1978:     return [.zombie, .cat, .errorHead]
        case .amber1981:      return [.errorHead, .mimic]
        case .vectrex1983:    return [.spider, .angel]
        case .nes1985:        return [.zombie, .cat, .spider]
        case .gameboy1989:    return [.zombie, .errorHead, .cat]
        case .virtualBoy1991: return [.mimic, .angel, .errorHead]
        case .pc981993:       return [.zombie, .cat, .errorHead]
        case .vapor1995:      return [.angel, .mimic, .cat]
        case .ps11998:        return [.mimic, .zombie, .spider]
        case .y2k2000:        return [.errorHead, .spider, .angel]
        case .kernelNull:     return [.mimic, .angel, .errorHead, .spider]
        }
    }

    var accentColor: Color {
        switch self {
        case .pong1972:       return .white
        case .atari1977:      return Color(red: 1.0, green: 0.62, blue: 0.14)
        case .arcade1978:     return Color(red: 0.16, green: 0.94, blue: 1.0)
        case .amber1981:      return Color(red: 1.0, green: 0.72, blue: 0.12)
        case .vectrex1983:    return Color(red: 0.80, green: 0.94, blue: 1.0)
        case .nes1985:        return Color(red: 1.0, green: 0.88, blue: 0.24)
        case .gameboy1989:    return Color(red: 0.62, green: 0.78, blue: 0.10)
        case .virtualBoy1991: return Color(red: 1.0, green: 0.08, blue: 0.14)
        case .pc981993:       return Color(red: 0.98, green: 0.18, blue: 0.30)
        case .vapor1995:      return Color(red: 1.0, green: 0.24, blue: 0.78)
        case .ps11998:        return Color(red: 0.74, green: 0.82, blue: 0.92)
        case .y2k2000:        return Color(red: 0.18, green: 1.0, blue: 0.38)
        case .kernelNull:     return Color(red: 1.0, green: 0.14, blue: 0.22)
        }
    }

    var isMonochromeGreen: Bool { self == .gameboy1989 }
    var isVirtualRed: Bool { self == .virtualBoy1991 }
    var isAmber: Bool { self == .amber1981 }
}

// MARK: - Entities

enum GlitchEnemyKind: Int, Codable {
    case zombie = 0
    case cat = 1
    case errorHead = 2
    case spider = 3   // Fast zig-zagging skull spider
    case mimic = 4    // CRT TV-head zombie firing shootable red orbs
    case angel = 5    // Floating 6-winged seraph causing RGB screen corruption

    var assetName: String {
        switch self {
        case .zombie:    return "gz_zombie"
        case .cat:       return "gz_cat"
        case .errorHead: return "gz_error"
        case .spider:    return "gz_spider"
        case .mimic:     return "gz_mimic"
        case .angel:     return "gz_angel"
        }
    }

    var baseSize: CGFloat {
        switch self {
        case .zombie:    return 116
        case .cat:       return 96
        case .errorHead: return 106
        case .spider:    return 104
        case .mimic:     return 126
        case .angel:     return 122
        }
    }

    var maxHP: Int {
        switch self {
        case .cat:       return 1
        case .spider:    return 2
        case .zombie:    return 2
        case .errorHead: return 3
        case .mimic:     return 3
        case .angel:     return 4
        }
    }

    var speed: Double {
        switch self {
        case .zombie:    return 0.14
        case .cat:       return 0.22
        case .spider:    return 0.25
        case .errorHead: return 0.12
        case .mimic:     return 0.11
        case .angel:     return 0.065
        }
    }

    var points: Int {
        switch self {
        case .zombie:    return 40
        case .cat:       return 50
        case .spider:    return 65
        case .errorHead: return 90
        case .mimic:     return 110
        case .angel:     return 150
        }
    }
}

enum GlitchPickupKind: Int, Codable {
    case patchHeal = 0
    case empWipe = 1
    case overclock = 2
}

struct GlitchEnemy: Identifiable, Codable {
    var id = UUID()
    var angle: Double
    var depth: Double
    var kind: GlitchEnemyKind
    var hp: Int
    var hitFlash: TimeInterval = 0
    var fireCD: TimeInterval = 1.9
    var swayPhase: Double = Double.random(in: 0...(2 * .pi))
    var screenX: CGFloat = 228
    var screenY: CGFloat = 170
}

struct GlitchOrb: Identifiable {
    let id = UUID()
    var x: CGFloat; var y: CGFloat; var targetX: CGFloat; var targetY: CGFloat
    var speed: CGFloat; var age: TimeInterval = 0; var life: TimeInterval = 2.6
}

struct GlitchPickup: Identifiable {
    let id = UUID()
    var x: CGFloat; var y: CGFloat; var kind: GlitchPickupKind; var age: TimeInterval = 0
}

struct GlitchShard: Identifiable {
    let id = UUID()
    var x: CGFloat; var y: CGFloat; var vx: CGFloat; var vy: CGFloat
    var w: CGFloat; var h: CGFloat; var color: Color; var age: TimeInterval = 0; var life: TimeInterval = 0.48
}

struct GlitchBeam: Identifiable {
    let id = UUID()
    var from: CGPoint; var to: CGPoint; var overclock: Bool; var age: TimeInterval = 0
}

struct GlitchPop: Identifiable {
    let id = UUID()
    var x: CGFloat; var y: CGFloat; var text: String; var color: Color; var age: TimeInterval = 0
}

struct KernelBoss: Codable {
    var active = false
    var hp = 42
    var maxHP = 42
    var x: Double = 212
    var y: Double = 138
    var phase: Int = 1
    var hitFlash: TimeInterval = 0
    var fireCD: TimeInterval = 1.1
    var summonCD: TimeInterval = 3.2
    var eraFlipCD: TimeInterval = 2.0
}

struct GlitchSaveState: Codable {
    var enemies: [GlitchEnemy]
    var boss: KernelBoss
    var score: Int
    var eraRaw: Int
    var killsInEra: Int
    var lives: Int
    var victory: Bool
}

// MARK: - Engine

@MainActor
final class GlitchZombieEngine: ObservableObject {
    static let width: CGFloat = 456
    static let height: CGFloat = 382
    private static let hiKey = "LazyLauncher.Arcade.GlitchZHI"
    private static let saveKey = "LazyLauncher.Arcade.GlitchZSaveV2"

    @Published var enemies: [GlitchEnemy] = []
    @Published var orbs: [GlitchOrb] = []
    @Published var pickups: [GlitchPickup] = []
    @Published var shards: [GlitchShard] = []
    @Published var beams: [GlitchBeam] = []
    @Published var pops: [GlitchPop] = []
    @Published var boss = KernelBoss()

    @Published var crosshair = CGPoint(x: 228, y: 170)
    @Published var era: RetroEra = .gameboy1989
    @Published var displayEraOverride: RetroEra?
    @Published var killsInEra = 0
    @Published var score = 0
    @Published var highScore = UserDefaults.standard.integer(forKey: hiKey)
    @Published var lives = 4
    @Published var syncStreak = 0
    @Published var overclockTimer: TimeInterval = 0
    @Published var invulnTimer: TimeInterval = 0
    @Published var isGameOver = false
    @Published var isVictory = false

    @Published var animTime: TimeInterval = 0
    @Published var spiralAngle: Double = 0
    @Published var glitchBurst: Double = 0
    @Published var shake: CGFloat = 0
    @Published var flashAlpha: Double = 0
    @Published var flashColor: Color = .red
    @Published var heroGlitch: Double = 0
    @Published var statusLine = "IT'S JUST A..."

    var soundEnabled = false
    var isHoldingFire = false
    @Published var aiCursor = CGPoint(x: 228, y: 120)
    @Published var aiBeamTarget: CGPoint? = nil
    @Published var aiBeamTimer: Double = 0
    private var aiFireCD: Double = 0.75
    var activeEra: RetroEra { displayEraOverride ?? era }

    private var fireCD: TimeInterval = 0
    private var spawnCD: TimeInterval = 0.7
    private var pickupCD: TimeInterval = 8.0
    private var eraTimer: TimeInterval = 0
    private var hitstopTimer: TimeInterval = 0
    private var timer: AnyCancellable?
    private var last = Date()
    private var kd: Any?

    func start() {
        last = Date()
        if enemies.isEmpty && !boss.active && !isGameOver && !isVictory {
            if !restoreState() { reset() }
        }
        registerAIHooks()
        timer?.cancel()
        timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect().sink { [weak self] _ in
            self?.tick()
        }
        if kd == nil {
            kd = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                guard let self, !AIBridgeController.shared.isTypingInChat else { return e }
                switch e.keyCode {
                case 15: if self.isGameOver || self.isVictory { self.reset() }; return nil
                case 53: ArcadeWindowController.shared.hide(); return nil
                default: return e
                }
            }
        }
    }

    func stop() {
        saveState()
        timer?.cancel(); timer = nil; isHoldingFire = false
        if let kd { NSEvent.removeMonitor(kd); self.kd = nil }
    }

    private func registerAIHooks() {
        let b = AIBridgeController.shared
        b.stateProvider = { [weak self] in
            guard let self else {
                return AIBridgeState(updatedAt: Date().timeIntervalSince1970, isOpen: false, game: "HUMAN.EXE", era: "", eraIndex: 0, score: 0, lives: 0, wave: 1, enemies: 0, bossActive: false, statusLine: "", liveGlitch: 0, liveTint: "none")
            }
            return AIBridgeState(updatedAt: Date().timeIntervalSince1970, isOpen: true, game: "HUMAN.EXE",
                                 era: self.activeEra.code, eraIndex: self.activeEra.rawValue,
                                 score: self.score, lives: self.lives, wave: self.era.rawValue + 1,
                                 enemies: self.enemies.count, bossActive: self.boss.active,
                                 statusLine: self.statusLine, liveGlitch: b.liveGlitchIntensity, liveTint: b.liveTintName)
        }
        b.onSetEra = { [weak self] idx in
            guard let self, let target = RetroEra(rawValue: max(0, min(RetroEra.allCases.count - 1, idx))) else { return }
            self.transitionToEra(target)
        }
        b.onSayOperator = { [weak self] text in
            guard let self else { return }
            self.statusLine = text
            self.heroGlitch = 0.72
            self.glitchBurst = max(self.glitchBurst, 0.35)
        }
        b.onAIAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case "burst":
                self.aiFireCD = 0
                self.statusLine = "AI BURST!"
            case "rush":
                self.spawnEnemy(); self.spawnEnemy()
                self.statusLine = "AI RUSH!"
            case "glitch":
                self.glitchBurst = 1.0
                self.statusLine = "AI GLITCH!"
            default:
                break
            }
        }
        b.onSpawnEnemy = { [weak self] kindStr in
            guard let self else { return }
            if kindStr == "boss" {
                self.boss = KernelBoss(active: true, hp: 40, maxHP: 40, x: 212, y: 138, phase: 1)
                self.statusLine = "AI BOSS!"
                self.glitchBurst = 1.0
                return
            }
            let k: GlitchEnemyKind
            switch kindStr {
            case "cat":    k = .cat
            case "spider": k = .spider
            case "error":  k = .errorHead
            case "mimic":  k = .mimic
            case "angel":  k = .angel
            default:       k = .zombie
            }
            self.enemies.append(GlitchEnemy(angle: Double.random(in: -0.85...0.85), depth: 0.10, kind: k, hp: k.maxHP))
            self.glitchBurst = max(self.glitchBurst, 0.45)
        }
        b.onDropItem = { [weak self] kindStr in
            guard let self else { return }
            let k: GlitchPickupKind = kindStr == "heal" ? .patchHeal : (kindStr == "overclock" ? .overclock : .empWipe)
            self.applyPickup(k, at: CGPoint(x: Self.width / 2, y: 180))
        }
    }

    func saveState() {
        guard !isGameOver else {
            UserDefaults.standard.removeObject(forKey: Self.saveKey)
            return
        }
        let s = GlitchSaveState(enemies: enemies, boss: boss, score: score,
                                eraRaw: era.rawValue, killsInEra: killsInEra, lives: lives, victory: isVictory)
        if let data = try? JSONEncoder().encode(s) {
            UserDefaults.standard.set(data, forKey: Self.saveKey)
        }
    }

    func restoreState() -> Bool {
        guard let data = UserDefaults.standard.data(forKey: Self.saveKey),
              let s = try? JSONDecoder().decode(GlitchSaveState.self, from: data),
              s.lives > 0 else { return false }
        enemies = s.enemies
        boss = s.boss
        score = s.score
        era = RetroEra(rawValue: s.eraRaw) ?? .pong1972
        killsInEra = s.killsInEra
        lives = min(4, max(1, s.lives))
        isVictory = s.victory
        statusLine = era.quote
        return true
    }

    func reset() {
        UserDefaults.standard.removeObject(forKey: Self.saveKey)
        enemies.removeAll(); orbs.removeAll(); pickups.removeAll()
        shards.removeAll(); beams.removeAll(); pops.removeAll()
        boss = KernelBoss(); displayEraOverride = nil
        score = 0; era = .pong1972; killsInEra = 0; eraTimer = 0
        lives = 4; syncStreak = 0; overclockTimer = 0; invulnTimer = 0
        isGameOver = false; isVictory = false
        glitchBurst = 0.8; heroGlitch = 0.5; shake = 0; flashAlpha = 0
        statusLine = era.quote
        spawnCD = 0.35; pickupCD = 7.0
        for _ in 0..<3 { spawnEnemy() }
    }

    func shiftDisplayMode() {
        let all = RetroEra.allCases
        let next = all[(era.rawValue + 1) % all.count]
        transitionToEra(next)
    }

    private func transitionToEra(_ next: RetroEra) {
        era = next
        killsInEra = 0
        eraTimer = 0
        glitchBurst = 1.0
        heroGlitch = 0.92
        flashColor = next.accentColor
        flashAlpha = 0.34
        shake = 4.5
        statusLine = next.quote
        pops.append(GlitchPop(x: Self.width / 2 - 10, y: 68, text: next.code, color: next.accentColor))

        // Morph every active monster on screen into a different monster from the new era's pool!
        let eraPool = next.monsterPool
        for i in enemies.indices {
            let candidates = eraPool.filter { $0 != enemies[i].kind }
            let pool = candidates.isEmpty ? eraPool : candidates
            let newKind = pool[Int.random(in: 0..<pool.count)]
            enemies[i].kind = newKind
            enemies[i].hp = newKind.maxHP
            enemies[i].hitFlash = 0.28
            spawnShards(at: CGPoint(x: enemies[i].screenX, y: enemies[i].screenY), count: 10)
        }
        if !enemies.isEmpty {
            pops.append(GlitchPop(x: Self.width / 2 - 18, y: 92, text: "MORPH!", color: next.accentColor))
        }

        if next == .kernelNull && !boss.active && !isVictory {
            boss = KernelBoss(active: true, hp: 46, maxHP: 46, x: 212, y: 138, phase: 1)
            statusLine = "KERNEL.EXE!"
            pops.append(GlitchPop(x: Self.width / 2 - 10, y: 92, text: "FINAL BOSS!", color: .red))
        }
    }

    func aim(at pt: CGPoint) {
        crosshair = CGPoint(x: min(max(pt.x, 8), Self.width - 8),
                            y: min(max(pt.y, 8), Self.height - 8))
    }

    func shoot(at pt: CGPoint) {
        guard !isGameOver, !isVictory else { return }
        aim(at: pt)
        let origin = CGPoint(x: Self.width - 58, y: Self.height - 54)
        beams.append(GlitchBeam(from: origin, to: pt, overclock: overclockTimer > 0))
        shake = min(7, shake + 1.5)
        ArcadeHubState.shared.bumpTVShake(2.0)

        // 1. Shoot incoming red glitch orbs mid-air!
        for i in (0..<orbs.count).reversed() {
            if hypot(pt.x - orbs[i].x, pt.y - orbs[i].y) < 18 {
                let o = orbs.remove(at: i)
                score += 25; saveHI()
                spawnShards(at: CGPoint(x: o.x, y: o.y), count: 8)
                pops.append(GlitchPop(x: o.x, y: o.y - 8, text: "+25", color: .cyan))
                return
            }
        }

        // 2. Shoot floating pickups!
        for i in (0..<pickups.count).reversed() {
            if hypot(pt.x - pickups[i].x, pt.y - pickups[i].y) < 22 {
                let p = pickups.remove(at: i)
                applyPickup(p.kind, at: CGPoint(x: p.x, y: p.y))
                return
            }
        }

        // 3. Hit front-most enemy (with CRIT weakpoint headshot bonus!)
        let sorted = enemies.indices.sorted { enemies[$0].depth > enemies[$1].depth }
        for i in sorted {
            let e = enemies[i]
            let sz = e.kind.baseSize * CGFloat(0.28 + e.depth * 0.86)
            let headY = e.screenY - sz * 0.24
            let isCrit = hypot(pt.x - e.screenX, pt.y - headY) < sz * 0.28
            let isBody = hypot(pt.x - e.screenX, pt.y - e.screenY) < sz * 0.46
            if isCrit || isBody {
                let dmg = (isCrit ? 2 : 1) + (overclockTimer > 0 ? 1 : 0)
                enemies[i].hp -= dmg
                enemies[i].hitFlash = 0.14
                spawnShards(at: CGPoint(x: enemies[i].screenX, y: enemies[i].screenY), count: isCrit ? 12 : 7)
                if enemies[i].hp <= 0 {
                    let dead = enemies.remove(at: i)
                    onEnemyKilled(dead, isCrit: isCrit)
                } else if isCrit {
                    pops.append(GlitchPop(x: enemies[i].screenX, y: enemies[i].screenY - sz * 0.35, text: "CRIT!", color: .yellow))
                }
                return
            }
        }

        // 4. Hit Final Boss KERNEL.EXE
        if boss.active {
            if hypot(pt.x - CGFloat(boss.x), pt.y - CGFloat(boss.y)) < 54 {
                let dmg = overclockTimer > 0 ? 2 : 1
                boss.hp -= dmg
                boss.hitFlash = 0.10
                score += 15; saveHI()
                spawnShards(at: pt, count: 6)
                if boss.hp <= boss.maxHP / 2 && boss.phase == 1 {
                    boss.phase = 2
                    glitchBurst = 1.0; flashColor = .red; flashAlpha = 0.42; shake = 8
                    statusLine = "PHASE 2 ERR!"
                    pops.append(GlitchPop(x: Self.width / 2 - 10, y: 80, text: "KERNEL OVERDRIVE!", color: .red))
                }
                if boss.hp <= 0 {
                    boss.active = false
                    displayEraOverride = nil
                    isVictory = true
                    score += 2000; saveHI()
                    hitstopTimer = 0.08
                    flashColor = .white; flashAlpha = 0.65; shake = 10
                    spawnShards(at: CGPoint(x: boss.x, y: boss.y), count: 44)
                    statusLine = "SYSTEM CLEAN"
                }
                return
            }
        }

        syncStreak = 0
        spawnShards(at: pt, count: 4)
    }

    private func onEnemyKilled(_ dead: GlitchEnemy, isCrit: Bool) {
        syncStreak += 1
        let mult = min(4, 1 + syncStreak / 5)
        score += dead.kind.points * mult + (isCrit ? 30 : 0)
        saveHI()
        killsInEra += 1
        spawnShards(at: CGPoint(x: dead.screenX, y: dead.screenY), count: 16)
        glitchBurst = max(glitchBurst, dead.kind == .errorHead || dead.kind == .angel ? 0.85 : 0.34)
        flashColor = dead.kind == .errorHead ? .cyan : activeEra.accentColor
        flashAlpha = max(flashAlpha, dead.kind == .angel ? 0.32 : 0.14)
        shake = min(8, shake + 2.8)
        if isCrit {
            hitstopTimer = 0.025
            pops.append(GlitchPop(x: dead.screenX, y: dead.screenY - 20, text: "CRIT!", color: .yellow))
        }
        if dead.kind == .errorHead {
            for k in enemies.indices { enemies[k].depth = max(0.08, enemies[k].depth - 0.18) }
            pops.append(GlitchPop(x: dead.screenX, y: dead.screenY - 16, text: "PUSH!", color: .cyan))
        }
        if soundEnabled { NSSound(named: .init("Pop"))?.play() }

        // Frequent dynamic era jumps every 5 kills!
        if !boss.active && era != .kernelNull && killsInEra >= 5 {
            let nextIdx = era.rawValue + 1
            if let nextEra = RetroEra(rawValue: nextIdx) {
                transitionToEra(nextEra)
            }
        }
    }

    private func applyPickup(_ kind: GlitchPickupKind, at pt: CGPoint) {
        switch kind {
        case .patchHeal:
            lives = min(4, lives + 1)
            pops.append(GlitchPop(x: pt.x, y: pt.y, text: "+1♥ PATCH", color: .green))
        case .empWipe:
            orbs.removeAll()
            for k in enemies.indices { enemies[k].depth = max(0.08, enemies[k].depth - 0.30) }
            glitchBurst = 1.0; flashColor = .cyan; flashAlpha = 0.45
            pops.append(GlitchPop(x: pt.x, y: pt.y, text: "EMP RESET!", color: .cyan))
        case .overclock:
            overclockTimer = 6.5
            flashColor = .yellow; flashAlpha = 0.32
            pops.append(GlitchPop(x: pt.x, y: pt.y, text: "OVERCLOCK!", color: .yellow))
        }
        if soundEnabled { NSSound(named: .init("Glass"))?.play() }
    }

    private func spawnShards(at pt: CGPoint, count: Int) {
        let palette: [Color] = activeEra.isMonochromeGreen
            ? [Color(red: 0.08, green: 0.22, blue: 0.04), Color(red: 0.62, green: 0.76, blue: 0.12), .black]
            : [activeEra.accentColor, .cyan, .white, .red]
        for _ in 0..<count {
            let ang = CGFloat.random(in: 0...(2 * .pi))
            let spd = CGFloat.random(in: 50...235)
            shards.append(GlitchShard(x: pt.x + .random(in: -10...10), y: pt.y + .random(in: -10...10),
                                      vx: cos(ang) * spd, vy: sin(ang) * spd,
                                      w: .random(in: 4...18), h: .random(in: 2...5),
                                      color: palette.randomElement() ?? .white))
        }
    }

    private func spawnEnemy() {
        let pool = activeEra.monsterPool
        let kind = pool.randomElement() ?? .zombie
        let lane = Double.random(in: -0.92...0.92)
        enemies.append(GlitchEnemy(angle: lane, depth: 0.08, kind: kind, hp: kind.maxHP, fireCD: Double.random(in: 1.5...2.8)))
    }

    private func damagePlayer() {
        guard invulnTimer <= 0, !isGameOver else { return }
        invulnTimer = 1.25
        glitchBurst = 1.0; heroGlitch = 1.0; flashColor = .red; flashAlpha = 0.42; shake = 6.5
        if soundEnabled { NSSound(named: .init("Basso"))?.play() }
        if !AIBridgeController.shared.isGodMode {
            lives -= 1; syncStreak = 0
            statusLine = "RETRY..."
            if lives <= 0 { isGameOver = true }
        } else {
            statusLine = "MCP GOD MODE"
        }
    }

    private func tick() {
        let now = Date(); let dt = min(now.timeIntervalSince(last), 0.04); last = now
        if AIBridgeController.shared.isPaused { return }
        if AIBridgeController.shared.isGodMode && isGameOver { isGameOver = false; lives = max(lives, 3); statusLine = "MCP GOD MODE" }
        animTime += dt
        spiralAngle += dt * (0.95 + Double(era.rawValue) * 0.09)
        let dtF = CGFloat(dt)

        if hitstopTimer > 0 { hitstopTimer = max(0, hitstopTimer - dt); return }
        if overclockTimer > 0 { overclockTimer = max(0, overclockTimer - dt) }
        if invulnTimer > 0 { invulnTimer = max(0, invulnTimer - dt) }
        if glitchBurst > 0 { glitchBurst = max(0, glitchBurst - dt * 2.1) }
        if heroGlitch > 0 { heroGlitch = max(0, heroGlitch - dt * 1.8) }
        if flashAlpha > 0 { flashAlpha = max(0, flashAlpha - dt * 3.5) }
        shake = max(0, shake - dtF * 28)

        shards = shards.compactMap {
            var s = $0; s.age += dt; s.x += s.vx * dtF; s.y += s.vy * dtF; s.vx *= 0.92; s.vy *= 0.92
            return s.age < s.life ? s : nil
        }
        beams = beams.compactMap { var b = $0; b.age += dt; return b.age < 0.11 ? b : nil }
        pops = pops.compactMap { var p = $0; p.age += dt; p.y -= 26 * dtF; return p.age < 0.92 ? p : nil }

        guard !isGameOver, !isVictory else { return }

        // Frequent automatic era timer jump every ~8.5s too!
        if !boss.active && era != .kernelNull {
            eraTimer += dt
            if eraTimer >= 8.5, let nextEra = RetroEra(rawValue: era.rawValue + 1) {
                transitionToEra(nextEra)
            }
        }

        let bridge = AIBridgeController.shared
        // Rapid mouse fire scaled by overclock + SYNC streak + live tuning
        fireCD = max(0, fireCD - dt)
        if isHoldingFire && fireCD <= 0 {
            shoot(at: crosshair)
            let baseFire = overclockTimer > 0 ? 0.065 : max(0.085, 0.125 - Double(min(syncStreak, 12)) * 0.003)
            fireCD = max(0.03, baseFire * bridge.tuning.fireCooldownScale)
        }

        // Hybrid 60 FPS AI Rival Operator in MCP PLAY mode
        if aiBeamTimer > 0 { aiBeamTimer = max(0, aiBeamTimer - dt) }
        if bridge.isPlayMode {
            let spd = bridge.aiOpponent.strategy == .aggressive ? 2.4 : (bridge.aiOpponent.strategy == .chaotic ? 3.3 : 1.55)
            aiCursor = CGPoint(
                x: Self.width * 0.5 + CGFloat(sin(animTime * spd)) * 138,
                y: 128 + CGFloat(cos(animTime * spd * 1.3)) * 56
            )
            aiFireCD -= dt
            if aiFireCD <= 0 && !enemies.isEmpty {
                let idx = Int.random(in: 0..<enemies.count)
                let e = enemies[idx]
                let ex = Self.width * 0.5 + CGFloat(e.angle) * (150 * CGFloat(e.depth))
                let ey = 92 + CGFloat(e.depth) * 145
                aiBeamTarget = CGPoint(x: ex, y: ey)
                aiBeamTimer = 0.14
                enemies[idx].hp -= 1
                if enemies[idx].hp <= 0 {
                    enemies.remove(at: idx)
                    bridge.recordAIScore(45)
                    pops.append(GlitchPop(x: ex, y: ey - 8, text: "AI +45", color: .cyan))
                }
                let cdBase = bridge.aiOpponent.strategy == .aggressive ? 0.55 : (bridge.aiOpponent.strategy == .chaotic ? 0.42 : 0.85)
                aiFireCD = max(0.24, cdBase / max(0.35, bridge.aiOpponent.difficulty))
            }
        }

        // Rare shootable pickups
        pickupCD -= dt
        if pickupCD <= 0 && pickups.count < 1 {
            let k = GlitchPickupKind(rawValue: Int.random(in: 0..<3)) ?? .empWipe
            pickups.append(GlitchPickup(x: .random(in: 64...(Self.width - 120)), y: .random(in: 75...210), kind: k))
            pickupCD = Double.random(in: 9...14)
        }
        pickups = pickups.compactMap { var p = $0; p.age += dt; return p.age < 6.0 ? p : nil }

        // Enemies spawn
        spawnCD -= dt
        let maxCount = boss.active ? 3 : min(8, 3 + era.rawValue / 2)
        if spawnCD <= 0 && enemies.count < maxCount {
            spawnEnemy()
            spawnCD = boss.active ? 2.4 : max(0.55, 1.38 - Double(era.rawValue) * 0.07)
        }

        // Boss tick
        if boss.active {
            if boss.hitFlash > 0 { boss.hitFlash = max(0, boss.hitFlash - dt) }
            boss.x = 205 + sin(animTime * (boss.phase == 2 ? 2.4 : 1.3)) * 105
            boss.y = 132 + cos(animTime * 1.9) * 26
            boss.eraFlipCD -= dt
            if boss.eraFlipCD <= 0 {
                displayEraOverride = RetroEra.allCases.randomElement()
                glitchBurst = 0.72; heroGlitch = 0.75
                boss.eraFlipCD = boss.phase == 2 ? 1.4 : 2.6
            }
            boss.fireCD -= dt
            if boss.fireCD <= 0 {
                orbs.append(GlitchOrb(x: CGFloat(boss.x), y: CGFloat(boss.y + 18),
                                      targetX: Self.width / 2, targetY: Self.height, speed: boss.phase == 2 ? 145 : 112))
                boss.fireCD = boss.phase == 2 ? 0.95 : 1.5
            }
        }

        // Enemies rush toward screen glass
        let center = CGPoint(x: Self.width / 2 - 18, y: Self.height * 0.43)
        var angelAlive = false
        var keep: [GlitchEnemy] = []
        for var e in enemies {
            if e.hitFlash > 0 { e.hitFlash = max(0, e.hitFlash - dt) }
            if e.kind == .angel { angelAlive = true }
            let speedScale = 1.0 + Double(era.rawValue) * 0.045
            e.depth += e.kind.speed * speedScale * dt
            let spread = CGFloat(e.depth * 185.0)
            let swayAmp: CGFloat = e.kind == .spider ? 38 : (e.kind == .angel ? 52 : 16)
            let sway = CGFloat(sin(animTime * (e.kind == .spider ? 6.5 : 2.8) + e.swayPhase)) * swayAmp * CGFloat(0.4 + e.depth * 0.6)
            e.screenX = max(36, min(Self.width - 68, center.x + CGFloat(e.angle) * spread + sway))
            e.screenY = center.y + CGFloat(e.depth * 76.0 - 20.0)

            // Mimic fires shootable red glitch orbs!
            if e.kind == .mimic {
                e.fireCD -= dt
                if e.fireCD <= 0 && e.depth > 0.22 && e.depth < 0.85 {
                    orbs.append(GlitchOrb(x: e.screenX, y: e.screenY - 12, targetX: Self.width / 2, targetY: Self.height, speed: 120))
                    e.fireCD = 2.6
                }
            }

            if e.depth > 0.72 { heroGlitch = max(heroGlitch, 0.55) }
            if e.depth >= 1.0 {
                damagePlayer()
            } else {
                keep.append(e)
            }
        }
        enemies = keep.sorted { $0.depth < $1.depth }
        if angelAlive { heroGlitch = max(heroGlitch, 0.42); glitchBurst = max(glitchBurst, 0.14) }

        // Move shootable enemy orbs
        var nextOrbs: [GlitchOrb] = []
        for var o in orbs {
            o.age += dt
            let dx = o.targetX - o.x, dy = o.targetY - o.y
            let d = max(1, hypot(dx, dy))
            o.x += (dx / d) * o.speed * dtF
            o.y += (dy / d) * o.speed * dtF
            if o.y >= Self.height - 14 {
                damagePlayer()
            } else if o.age < o.life {
                nextOrbs.append(o)
            }
        }
        orbs = nextOrbs
    }

    private func saveHI() {
        if score > highScore {
            highScore = score
            UserDefaults.standard.set(highScore, forKey: Self.hiKey)
        }
    }
}

// MARK: - View

struct GlitchZombieHostView: View {
    @StateObject private var game = GlitchZombieEngine()
    @Binding var active: Bool
    @Binding var soundEnabled: Bool

    var body: some View {
        VStack(spacing: 4) {
            terminalHeader
            viewportView
            footerBar
        }
        .onAppear { game.soundEnabled = soundEnabled; if active { game.start() } }
        .onDisappear { game.stop() }
        .onChange(of: active) { _, on in if on { game.start() } else { game.stop() } }
        .onChange(of: soundEnabled) { _, s in game.soundEnabled = s }
    }

    private var terminalHeader: some View {
        HStack(spacing: 6) {
            Text(game.activeEra.code)
                .foregroundColor(game.activeEra.accentColor)
                .lineLimit(1)
            // Era jump progress (5 kills = next era!)
            HStack(spacing: 2) {
                ForEach(0..<5, id: \.self) { i in
                    Rectangle()
                        .fill(i < game.killsInEra ? game.activeEra.accentColor : Color.white.opacity(0.16))
                        .frame(width: 9, height: 7)
                }
            }
            Text("\(min(13, game.era.rawValue + 1))/13")
                .foregroundColor(.white.opacity(0.62))
            Spacer()
            Text(game.overclockTimer > 0 ? "OC!" : "\(game.score)")
                .foregroundColor(game.overclockTimer > 0 ? .yellow : .white)
            HStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    Rectangle()
                        .fill(i < game.lives ? Color(red: 1.0, green: 0.22, blue: 0.30) : Color.white.opacity(0.18))
                        .frame(width: 6, height: 6)
                }
            }
        }
        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
        .padding(.horizontal, 6)
    }

    private var viewportView: some View {
        let sx = game.shake > 0 ? CGFloat.random(in: -game.shake...game.shake) : 0
        let sy = game.shake > 0 ? CGFloat.random(in: -game.shake...game.shake) : 0

        return ZStack {
            Canvas { ctx, size in
                var c = ctx; c.translateBy(x: sx, y: sy)
                drawEraBackground(ctx: c, size: size, era: game.activeEra)
            }
            .frame(width: GlitchZombieEngine.width, height: GlitchZombieEngine.height)
            .allowsHitTesting(false)

            // Final Boss KERNEL.EXE
            if game.boss.active {
                ZStack {
                    LiveSpriteImage(name: "gz_error", interpolation: .none)
                        .scaledToFit()
                        .frame(width: 148, height: 148)
                        .brightness(game.boss.hitFlash > 0 ? 0.72 : 0)
                        .shadow(color: .red, radius: 14)
                    // Boss HP bar
                    let bw: CGFloat = 112
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Color.black.opacity(0.8)).frame(width: bw, height: 7)
                        Rectangle().fill(Color.red).frame(width: bw * CGFloat(max(0, game.boss.hp)) / CGFloat(game.boss.maxHP), height: 7)
                    }
                    .offset(y: -80)
                }
                .position(x: CGFloat(game.boss.x) + sx, y: CGFloat(game.boss.y) + sy)
                .allowsHitTesting(false)
            }

            // 6 PC-98 horror enemies rushing forward
            ForEach(game.enemies) { e in
                let sc = CGFloat(0.28 + e.depth * 0.86)
                let sz = e.kind.baseSize * sc
                let jx: CGFloat = e.hitFlash > 0 ? .random(in: -6...6) : 0
                LiveSpriteImage(name: e.kind.assetName, interpolation: .none)
                    .scaledToFit()
                    .frame(width: sz, height: sz)
                    .brightness(e.hitFlash > 0 ? 0.68 : 0)
                    .shadow(color: game.activeEra.isMonochromeGreen ? .black : game.activeEra.accentColor.opacity(0.45), radius: 5)
                    .position(x: e.screenX + jx + sx, y: e.screenY + sy)
                    .allowsHitTesting(false)
            }

            // Beams, pickups, shootable orbs, glitch shards, crosshair & CRT scanlines
            Canvas { ctx, size in
                drawFX(ctx: ctx, size: size)
            }
            .frame(width: GlitchZombieEngine.width, height: GlitchZombieEngine.height)
            .allowsHitTesting(false)

            // Reactive operator portrait & EXACT GameBoy-style dialog box!
            operatorPortrait
                .position(x: GlitchZombieEngine.width - 52, y: GlitchZombieEngine.height - 68)
                .allowsHitTesting(false)

            dialogBox
                .position(x: (GlitchZombieEngine.width - 108) / 2, y: GlitchZombieEngine.height - 26)
                .allowsHitTesting(false)

            // Authentic Era Color Tint Overlays (GameBoy chartreuse LCD / VirtualBoy laser-red / Amber terminal!)
            if game.activeEra.isMonochromeGreen {
                Color(red: 0.56, green: 0.72, blue: 0.08).opacity(0.34).blendMode(.multiply).allowsHitTesting(false)
            } else if game.activeEra.isVirtualRed {
                Color(red: 1.0, green: 0.02, blue: 0.08).opacity(0.28).blendMode(.multiply).allowsHitTesting(false)
            } else if game.activeEra.isAmber {
                Color(red: 1.0, green: 0.62, blue: 0.08).opacity(0.24).blendMode(.multiply).allowsHitTesting(false)
            }

            if game.flashAlpha > 0.01 {
                game.flashColor.opacity(game.flashAlpha).allowsHitTesting(false)
            }

            // Popups
            ForEach(game.pops) { p in
                Text(p.text)
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundColor(p.color)
                    .shadow(color: .black, radius: 2)
                    .opacity(max(0, 1.0 - p.age / 0.92))
                    .position(x: p.x, y: p.y)
                    .allowsHitTesting(false)
            }

            // Mouse area
            Color.clear
                .frame(width: GlitchZombieEngine.width, height: GlitchZombieEngine.height)
                .contentShape(Rectangle())
                .onContinuousHover { if case .active(let pt) = $0 { game.aim(at: pt) } }
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in game.aim(at: v.location); game.isHoldingFire = true }
                    .onEnded { v in game.isHoldingFire = false; game.shoot(at: v.location) })

            if game.isGameOver || game.isVictory {
                VStack(spacing: 8) {
                    Text(game.isVictory ? "TIMELINE CLEARED!" : "HUMAN.EXE CRASHED")
                        .font(.system(size: 16, weight: .black, design: .monospaced))
                        .foregroundColor(game.isVictory ? .green : .red)
                    Text("SCORE \(game.score) • HI \(game.highScore)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                    Button { game.reset() } label: {
                        Text("REBOOT")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(.black)
                            .padding(.horizontal, 14).padding(.vertical, 6)
                            .background(game.isVictory ? Color.green : Color(red: 1.0, green: 0.22, blue: 0.32))
                            .cornerRadius(4)
                    }.buttonStyle(.plain)
                }
                .padding(16)
                .background(Color.black.opacity(0.90))
                .overlay(Rectangle().stroke(game.isVictory ? Color.green : Color.red, lineWidth: 1.5))
            }
        }
        .frame(width: GlitchZombieEngine.width, height: GlitchZombieEngine.height)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.18), lineWidth: 1))
    }

    private var dialogBox: some View {
        let isGB = game.activeEra.isMonochromeGreen
        let border = isGB ? Color(red: 0.10, green: 0.24, blue: 0.04) : game.activeEra.accentColor
        let bg = isGB ? Color(red: 0.64, green: 0.78, blue: 0.10).opacity(0.92) : Color.black.opacity(0.78)
        let txtCol = isGB ? Color(red: 0.08, green: 0.20, blue: 0.03) : game.activeEra.accentColor

        return VStack(spacing: 2) {
            Text(game.statusLine)
                .font(.system(size: 13, weight: .black, design: .monospaced))
                .foregroundColor(txtCol)
                .tracking(2.0)
            // Squiggly retro waveform underline (exact GameBoy screenshot detail!)
            Canvas { ctx, size in
                var p = Path()
                let mid = size.height / 2
                for x in stride(from: 0, through: size.width, by: 4) {
                    let y = mid + CGFloat(sin(Double(x) * 0.28 + game.animTime * 14.0)) * 2.2
                    if x == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                }
                ctx.stroke(p, with: .color(border.opacity(0.85)), lineWidth: 1.3)
            }
            .frame(width: 248, height: 7)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(width: 290)
        .background(bg)
        .overlay(Rectangle().stroke(border, lineWidth: 2))
        .overlay(Rectangle().stroke(border.opacity(0.55), lineWidth: 1).padding(3))
    }

    private var operatorPortrait: some View {
        let g = CGFloat(game.heroGlitch)
        return ZStack {
            if g > 0.15 {
                LiveSpriteImage(name: "gz_hero", interpolation: .none).scaledToFit()
                    .frame(width: 74, height: 82).colorMultiply(.cyan).opacity(0.55 * g).offset(x: -5 * g)
                LiveSpriteImage(name: "gz_hero", interpolation: .none).scaledToFit()
                    .frame(width: 74, height: 82).colorMultiply(.red).opacity(0.55 * g).offset(x: 5 * g)
            }
            LiveSpriteImage(name: "gz_hero", interpolation: .none).scaledToFit()
                .frame(width: 74, height: 82)
                .offset(x: g > 0.2 ? .random(in: -3...3) : 0)
        }
        .padding(4)
        .background(Color.black.opacity(0.55))
        .overlay(Rectangle().stroke(game.activeEra.accentColor.opacity(0.8), lineWidth: 1.4))
    }

    private func drawEraBackground(ctx: GraphicsContext, size: CGSize, era: RetroEra) {
        let c = CGPoint(x: size.width / 2 - 18, y: size.height * 0.43)
        switch era {
        case .pong1972:
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            for y in stride(from: 10, to: size.height, by: 20) {
                ctx.fill(Path(CGRect(x: size.width / 2 - 2, y: y, width: 4, height: 10)), with: .color(.white.opacity(0.28)))
            }
            let py1 = size.height * 0.45 + CGFloat(sin(game.animTime * 2.4)) * 90
            let py2 = size.height * 0.45 + CGFloat(cos(game.animTime * 2.1)) * 90
            ctx.fill(Path(CGRect(x: 16, y: py1 - 28, width: 7, height: 56)), with: .color(.white.opacity(0.42)))
            ctx.fill(Path(CGRect(x: size.width - 23, y: py2 - 28, width: 7, height: 56)), with: .color(.white.opacity(0.42)))
            let bx = size.width / 2 + CGFloat(sin(game.animTime * 3.8)) * (size.width * 0.42)
            let by = size.height * 0.42 + CGFloat(sin(game.animTime * 5.2)) * 120
            ctx.fill(Path(CGRect(x: bx - 5, y: by - 5, width: 10, height: 10)), with: .color(.white.opacity(0.7)))

        case .atari1977:
            let stripes: [Color] = [Color(red: 0.42, green: 0.10, blue: 0.34), Color(red: 0.72, green: 0.22, blue: 0.14),
                                    Color(red: 0.92, green: 0.52, blue: 0.12), Color(red: 0.18, green: 0.08, blue: 0.14)]
            let sh = size.height / 14
            for i in 0..<14 {
                ctx.fill(Path(CGRect(x: 0, y: CGFloat(i) * sh, width: size.width, height: sh + 1)),
                         with: .color(stripes[i % stripes.count].opacity(0.55)))
            }

        case .arcade1978:
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            for i in 0..<24 {
                let x = CGFloat((i * 73) % Int(size.width))
                let y = CGFloat((i * 41 + Int(game.animTime * 30)) % Int(size.height))
                ctx.fill(Path(CGRect(x: x, y: y, width: 3, height: 3)), with: .color(i % 2 == 0 ? .cyan.opacity(0.4) : .pink.opacity(0.4)))
            }
            ctx.draw(Text("INSERT COIN • 1UP").font(.system(size: 16, weight: .black, design: .monospaced)).foregroundColor(.white.opacity(0.10)),
                     at: CGPoint(x: size.width / 2, y: 40))

        case .amber1981:
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.09, green: 0.05, blue: 0.01)))
            for i in 0..<8 {
                let y = CGFloat(24 + i * 36)
                ctx.draw(Text("> CHKDSK /SECTOR_\(i)  OK").font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(red: 1.0, green: 0.72, blue: 0.14).opacity(0.16)), at: CGPoint(x: 110, y: y))
            }

        case .vectrex1983:
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.02, green: 0.04, blue: 0.07)))
            for k in 1...6 {
                let r = CGFloat(k * 34 + Int(game.animTime * 50) % 34)
                let rect = CGRect(x: c.x - r, y: c.y - r * 0.75, width: r * 2, height: r * 1.5)
                ctx.stroke(Path(rect), with: .color(Color(red: 0.76, green: 0.94, blue: 1.0).opacity(0.28)), lineWidth: 1.2)
            }

        case .nes1985:
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.16, green: 0.34, blue: 0.78)))
            // Boxy pixel clouds
            for cx in [70, 220, 360] as [CGFloat] {
                let ox = (cx - CGFloat(game.animTime * 18)).truncatingRemainder(dividingBy: size.width + 60)
                let rx = ox < -40 ? ox + size.width + 80 : ox
                ctx.fill(Path(CGRect(x: rx, y: 54, width: 48, height: 18)), with: .color(.white.opacity(0.45)))
            }
            // Brick ground + floating ? blocks
            ctx.fill(Path(CGRect(x: 0, y: size.height - 62, width: size.width, height: 62)),
                     with: .color(Color(red: 0.64, green: 0.24, blue: 0.12).opacity(0.65)))
            for qx in [105, 138, 171] as [CGFloat] {
                ctx.fill(Path(CGRect(x: qx, y: 120, width: 22, height: 22)), with: .color(Color(red: 0.98, green: 0.74, blue: 0.12).opacity(0.55)))
                ctx.draw(Text("?").font(.system(size: 14, weight: .black, design: .monospaced)).foregroundColor(.black.opacity(0.55)),
                         at: CGPoint(x: qx + 11, y: 131))
            }

        case .gameboy1989:
            // EXACT chartreuse LCD green + dot-matrix pixel grid!
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.60, green: 0.72, blue: 0.08)))
            for x in stride(from: 0, to: size.width, by: 6) {
                ctx.fill(Path(CGRect(x: x, y: 0, width: 1, height: size.height)), with: .color(Color(red: 0.12, green: 0.24, blue: 0.04).opacity(0.16)))
            }
            for y in stride(from: 0, to: size.height, by: 6) {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(Color(red: 0.12, green: 0.24, blue: 0.04).opacity(0.16)))
            }

        case .virtualBoy1991:
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            for k in 1...7 {
                let r = CGFloat(k * 28)
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                           with: .color(Color(red: 1.0, green: 0.06, blue: 0.12).opacity(0.45)), lineWidth: 1.6)
            }

        case .pc981993:
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.06, green: 0.01, blue: 0.02)))
            let arms = 8
            for i in 0..<arms {
                var arm = Path(); arm.move(to: c)
                let base = game.spiralAngle + Double(i) * (2 * .pi / Double(arms))
                for s in 0...18 {
                    let t = Double(s) / 18.0; let r = CGFloat(t * 310.0); let a = base + t * 2.1
                    arm.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r))
                }
                for s in (0...18).reversed() {
                    let t = Double(s) / 18.0; let r = CGFloat(t * 310.0); let a = base + 0.36 + t * 2.1
                    arm.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r))
                }
                arm.closeSubpath()
                ctx.fill(arm, with: .color(Color(red: 0.88, green: 0.06, blue: 0.18).opacity(0.55)))
            }
            for r in [46, 92, 138, 184, 230] as [CGFloat] {
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                           with: .color(Color.white.opacity(0.22)), lineWidth: 1.2)
            }

        case .vapor1995:
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Color(red: 0.16, green: 0.04, blue: 0.28), Color(red: 0.56, green: 0.08, blue: 0.44), Color(red: 0.06, green: 0.02, blue: 0.14)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            // Outrun striped sun
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 62, y: 44, width: 124, height: 124)),
                     with: .linearGradient(Gradient(colors: [.yellow, Color(red: 1.0, green: 0.22, blue: 0.58)]),
                                           startPoint: CGPoint(x: c.x, y: 44), endPoint: CGPoint(x: c.x, y: 168)))
            // Perspective cyan floor grid
            for i in 0...7 {
                let y = size.height * 0.56 + CGFloat(i) * 24
                ctx.stroke(Path { p in p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y)) },
                           with: .color(.cyan.opacity(0.42)), lineWidth: 1.2)
            }

        case .ps11998:
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.14, green: 0.17, blue: 0.22)))
            for i in 0..<18 {
                let y = CGFloat((i * 23 + Int(game.animTime * 90)) % Int(size.height))
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 2)), with: .color(.white.opacity(0.08)))
            }
            ctx.draw(Text("MEMORY CARD ERR").font(.system(size: 14, weight: .black, design: .monospaced)).foregroundColor(.white.opacity(0.14)),
                     at: CGPoint(x: c.x, y: 50))

        case .y2k2000:
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.01, green: 0.07, blue: 0.02)))
            for col in 0..<14 {
                let x = CGFloat(18 + col * 32)
                let y = CGFloat((col * 67 + Int(game.animTime * 110)) % Int(size.height))
                ctx.draw(Text(col % 2 == 0 ? "01" : "10").font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundColor(Color(red: 0.22, green: 1.0, blue: 0.42).opacity(0.35)), at: CGPoint(x: x, y: y))
            }

        case .kernelNull:
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            for r in [50, 100, 150, 200] as [CGFloat] {
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                           with: .color(Color.red.opacity(0.38)), lineWidth: 2)
            }
        }
    }

    private func drawFX(ctx: GraphicsContext, size: CGSize) {
        // Shootable red glitch orbs
        for o in game.orbs {
            ctx.fill(Path(ellipseIn: CGRect(x: o.x - 13, y: o.y - 13, width: 26, height: 26)), with: .color(.red.opacity(0.35)))
            ctx.fill(Path(ellipseIn: CGRect(x: o.x - 7, y: o.y - 7, width: 14, height: 14)), with: .color(.yellow))
            ctx.stroke(Path(ellipseIn: CGRect(x: o.x - 10, y: o.y - 10, width: 20, height: 20)), with: .color(.white), lineWidth: 1.4)
        }

        // Shootable pickups
        for p in game.pickups {
            let (lbl, col): (String, Color) = {
                switch p.kind {
                case .patchHeal: return ("♥", .green)
                case .empWipe:   return ("E", .cyan)
                case .overclock: return ("O", .yellow)
                }
            }()
            let r = CGRect(x: p.x - 13, y: p.y - 13, width: 26, height: 26)
            ctx.fill(Path(r), with: .color(col.opacity(0.88)))
            ctx.stroke(Path(r), with: .color(.white), lineWidth: 1.5)
            ctx.draw(Text(lbl).font(.system(size: 13, weight: .black, design: .monospaced)).foregroundColor(.black),
                     at: CGPoint(x: p.x, y: p.y))
        }

        // RGB-split laser beams
        for b in game.beams {
            let a = max(0, 1.0 - b.age / 0.11)
            let w: CGFloat = b.overclock ? 3.8 : 2.3
            ctx.stroke(Path { p in p.move(to: CGPoint(x: b.from.x - 3, y: b.from.y)); p.addLine(to: CGPoint(x: b.to.x - 3, y: b.to.y)) },
                       with: .color(.cyan.opacity(a * 0.85)), lineWidth: w)
            ctx.stroke(Path { p in p.move(to: CGPoint(x: b.from.x + 3, y: b.from.y)); p.addLine(to: CGPoint(x: b.to.x + 3, y: b.to.y)) },
                       with: .color(.red.opacity(a * 0.85)), lineWidth: w)
            ctx.stroke(Path { p in p.move(to: b.from); p.addLine(to: b.to) },
                       with: .color((b.overclock ? Color.yellow : .white).opacity(a)), lineWidth: w * 0.7)
        }

        // Glitch shards
        for s in game.shards {
            let a = max(0, 1.0 - s.age / s.life)
            ctx.fill(Path(CGRect(x: s.x, y: s.y, width: s.w, height: s.h)), with: .color(s.color.opacity(a)))
        }

        // Tear bars
        if game.glitchBurst > 0.08 {
            for i in 0..<8 {
                let y = CGFloat((i * 47 + Int(game.animTime * 920)) % Int(size.height))
                let h = CGFloat(2 + (i % 4) * 3)
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: h)),
                         with: .color((i % 2 == 0 ? game.activeEra.accentColor : .cyan).opacity(game.glitchBurst * 0.34)))
            }
        }

        // AI Rival Reticle & Beam in MCP PLAY mode
        if AIBridgeController.shared.isPlayMode {
            let cyan = Color(red: 0.18, green: 0.90, blue: 1.0)
            let ap = game.aiCursor
            if game.aiBeamTimer > 0, let tgt = game.aiBeamTarget {
                ctx.stroke(Path { p in p.move(to: ap); p.addLine(to: tgt) },
                           with: .color(cyan.opacity(0.65)), lineWidth: 2.2)
            }
            ctx.stroke(Path(CGRect(x: ap.x - 11, y: ap.y - 11, width: 22, height: 22)),
                       with: .color(cyan.opacity(0.95)), lineWidth: 1.6)
            ctx.draw(Text("AI").font(.system(size: 7.5, weight: .black, design: .monospaced)).foregroundColor(cyan),
                     at: CGPoint(x: ap.x, y: ap.y - 16))
        }

        // Crosshair
        let pt = game.crosshair
        let col = game.activeEra.isMonochromeGreen ? Color(red: 0.08, green: 0.18, blue: 0.03) : .white
        ctx.stroke(Path(CGRect(x: pt.x - 10, y: pt.y - 10, width: 20, height: 20)), with: .color(col.opacity(0.92)), lineWidth: 1.5)
        ctx.fill(Path(ellipseIn: CGRect(x: pt.x - 2, y: pt.y - 2, width: 4, height: 4)), with: .color(.red))

        // Scanlines (live tunable!)
        let scanAlpha = AIBridgeController.shared.tuning.scanlinesOpacity
        if scanAlpha > 0.01 {
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(Color.black.opacity(scanAlpha)))
                y += 3
            }
        }
    }

    private var footerBar: some View {
        HStack(spacing: 6) {
            Text("13 ERAS • 6 MONSTERS + KERNEL BOSS")
                .font(.system(size: 8.0, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.58))
            Spacer()
            Button { game.shiftDisplayMode() } label: {
                Text("WARP")
                    .font(.system(size: 8.2, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.88))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Color.white.opacity(0.12)).cornerRadius(4)
            }.buttonStyle(.plain)
            Button { game.reset() } label: {
                Text("RESET")
                    .font(.system(size: 8.2, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.88))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Color.white.opacity(0.12)).cornerRadius(4)
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
    }
}
