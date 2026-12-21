import AppKit
import Combine
import SwiftUI

// MARK: - Authentic 1978 Pixel-Matrix Sprites

private enum RetroSprites {
    static let squidA = ["....###....", "...#####...", "..#######..", ".##.###.##.", ".#########.", "...#.#.#...", "..#.#.#.#..", ".#.#...#.#."]
    static let squidB = ["....###....", "...#####...", "..#######..", ".##.###.##.", ".#########.", "..#.#.#.#..", ".#.#.#.#.#.", "...#...#..."]
    static let crabA  = ["..#.....#..", "...#...#...", "..#######..", ".##.###.##.", "###########", "#.#######.#", "#.#.....#.#", "...##.##..."]
    static let crabB  = ["..#.....#..", "#..#...#..#", "#.#######.#", "###.###.###", "###########", ".#########.", "..#.....#..", ".#.......#."]
    static let octoA  = ["....####....", ".##########.", "############", "###..##..###", "############", "..###..###..", ".##..##..##.", "##........##"]
    static let octoB  = ["....####....", ".##########.", "############", "###..##..###", "############", "...##..##...", "..##.##.##..", "#..#....#..#"]

    static let ufo = [
        ".....######.....",
        "...##########...",
        "..############..",
        ".##.##.##.##.##.",
        "################",
        "..###..##..###..",
        "...#........#..."
    ]

    static let dartA = [
        "..#...#..",
        "..#####..",
        ".##.#.##.",
        "###.#.###",
        ".#.###.#.",
        "...###...",
        "....#...."
    ]
    static let dartB = [
        ".#.....#.",
        ".#######.",
        "##.###.##",
        ".#######.",
        "..#####..",
        "...###...",
        "....#...."
    ]

    static let cruiser = [
        "..##.....##..",
        ".###.###.###.",
        "#############",
        "##.###.###.##",
        ".###########.",
        "..##..#..##..",
        "..#...#...#.."
    ]

    static let kamikazeA = [
        "...#...",
        "..###..",
        ".##.##.",
        "##.#.##",
        ".##.##.",
        "..###..",
        "...#..."
    ]
    static let kamikazeB = [
        "#..#..#",
        ".#####.",
        ".#...#.",
        "###.###",
        ".#...#.",
        ".#####.",
        "#..#..#"
    ]

    static let bossHull = [
        "......#########......",
        "....#############....",
        "..#################..",
        ".###.##.#####.##.###.",
        "#####################",
        "##.#####.###.#####.##",
        "##..###..###..###..##",
        ".#...#...###...#...#.",
        "..........#.........."
    ]

    static let cannon = [
        ".....#.....",
        "....###....",
        "....###....",
        ".#########.",
        "###########",
        "###########"
    ]

    static let explosion = [
        "..R..O..R..",
        ".RROOYOORR.",
        "RROYYYYYORR",
        "OOYYWWYYOOR",
        "ROYYYYYYOOR",
        ".RROOYOORR.",
        "..R..O..R..",
        ".Y..R.R..Y."
    ]

    static let bunkerMask = [
        "..######..",
        ".########.",
        "##########",
        "###....###",
        "##......##"
    ]

    static func drawMatrix(
        ctx: inout GraphicsContext,
        matrix: [String],
        centerX: CGFloat,
        centerY: CGFloat,
        pixelSize: CGFloat,
        color: Color,
        glow: Color? = nil,
        tilt: Double = 0
    ) {
        let rows = matrix.count
        let cols = matrix.first?.count ?? 0
        let ox = -CGFloat(cols) * pixelSize / 2
        let oy = -CGFloat(rows) * pixelSize / 2

        var drawCtx = ctx
        drawCtx.translateBy(x: centerX, y: centerY)
        if abs(tilt) > 0.002 {
            drawCtx.rotate(by: .radians(tilt))
        }

        if let glow {
            let gw = CGFloat(cols) * pixelSize * 1.18
            let gh = CGFloat(rows) * pixelSize * 1.25
            drawCtx.fill(Path(ellipseIn: CGRect(x: -gw / 2, y: -gh / 2, width: gw, height: gh)),
                         with: .color(glow.opacity(0.18)))
        }

        for (r, line) in matrix.enumerated() {
            for (c, ch) in line.enumerated() where ch != "." {
                let rect = CGRect(x: ox + CGFloat(c) * pixelSize, y: oy + CGFloat(r) * pixelSize,
                                  width: pixelSize + 0.35, height: pixelSize + 0.35)
                drawCtx.fill(Path(rect), with: .color(color))
            }
        }
    }

    static func drawExplosion(ctx: inout GraphicsContext, centerX: CGFloat, centerY: CGFloat, pixelSize: CGFloat, alpha: Double) {
        let rows = explosion.count
        let cols = explosion.first?.count ?? 0
        let ox = centerX - CGFloat(cols) * pixelSize / 2
        let oy = centerY - CGFloat(rows) * pixelSize / 2
        ctx.fill(Path(ellipseIn: CGRect(x: centerX - pixelSize * 6, y: centerY - pixelSize * 5,
                                        width: pixelSize * 12, height: pixelSize * 10)),
                 with: .color(Color.orange.opacity(alpha * 0.28)))
        for (r, line) in explosion.enumerated() {
            for (c, ch) in line.enumerated() where ch != "." {
                let col: Color
                switch ch {
                case "R": col = Color(red: 1.0, green: 0.14, blue: 0.12).opacity(alpha)
                case "O": col = Color(red: 1.0, green: 0.52, blue: 0.05).opacity(alpha)
                case "Y": col = Color(red: 1.0, green: 0.94, blue: 0.18).opacity(alpha)
                case "W": col = .white.opacity(alpha)
                default: continue
                }
                ctx.fill(Path(CGRect(x: ox + CGFloat(c) * pixelSize, y: oy + CGFloat(r) * pixelSize,
                                     width: pixelSize + 0.3, height: pixelSize + 0.3)), with: .color(col))
            }
        }
    }
}

// MARK: - Entities

enum RetroAlienKind: Int {
    case squid = 0, crab = 1, octopus = 2
    var color: Color {
        switch self {
        case .squid:   return Color(red: 0.98, green: 0.16, blue: 0.94)
        case .crab:    return Color(red: 0.12, green: 0.94, blue: 1.0)
        case .octopus: return Color(red: 1.0, green: 0.95, blue: 0.16)
        }
    }
    func sprite(frame: Int) -> [String] {
        switch self {
        case .squid:   return frame == 0 ? RetroSprites.squidA : RetroSprites.squidB
        case .crab:    return frame == 0 ? RetroSprites.crabA : RetroSprites.crabB
        case .octopus: return frame == 0 ? RetroSprites.octoA : RetroSprites.octoB
        }
    }
}

enum InvShipKind: Int {
    case dart = 0      // Original crimson chevron fighter
    case cruiser = 1   // Original purple/cyan rounded cruiser
    case kamikaze = 2  // Original spinning orange diamond
    case sniper = 3    // NEW: teal beam-charging sniper drone
    case shieldOrb = 4 // NEW: spinning green/silver orb
    case wasp = 5      // NEW: weaving lime micro-swarm fighter
}
enum InvPowerKind: Int { case spread = 0, pierce = 1, heal = 2, emp = 3 }

struct InvAlien: Identifiable { let id = UUID(); var x: CGFloat; var y: CGFloat; var kind: RetroAlienKind; var alive = true }
struct InvShip: Identifiable {
    let id = UUID()
    var x: CGFloat; var y: CGFloat; var vx: CGFloat; var vy: CGFloat
    var hp: Int; var kind: InvShipKind
    var hitFlash: TimeInterval = 0
    var telegraph: TimeInterval = 0
    var fireCD: TimeInterval = 0.9
    var spin: Double = 0
    var phase: Double = Double.random(in: 0...(2 * .pi))
    var baseX: CGFloat = 0
}
struct InvBolt: Identifiable {
    let id = UUID()
    var x: CGFloat; var y: CGFloat; var vx: CGFloat; var vy: CGFloat
    var isPlayer: Bool; var piercing = false; var golden = false; var aimed = false
    var hitsLeft = 1
}
struct InvPowerUp: Identifiable { let id = UUID(); var x: CGFloat; var y: CGFloat; var kind: InvPowerKind }
struct InvBunkerPixel: Identifiable { let id = UUID(); var x: CGFloat; var y: CGFloat; var alive = true }
struct InvBoom: Identifiable { let id = UUID(); var x: CGFloat; var y: CGFloat; var scale: CGFloat = 1.0; var age: TimeInterval = 0 }
struct InvSpark: Identifiable {
    let id = UUID()
    var x: CGFloat; var y: CGFloat; var vx: CGFloat; var vy: CGFloat
    var size: CGFloat; var color: Color; var age: TimeInterval = 0; var life: TimeInterval = 0.45
}
struct InvRing: Identifiable { let id = UUID(); var x: CGFloat; var y: CGFloat; var maxR: CGFloat; var color: Color; var age: TimeInterval = 0; var dur: TimeInterval = 0.36 }
struct InvBanner: Identifiable { let id = UUID(); var x: CGFloat; var y: CGFloat; var text: String; var color: Color; var age: TimeInterval = 0 }
struct InvStarPoint { var x: CGFloat; var y: CGFloat; var speed: CGFloat; var size: CGFloat; var alpha: Double; var tint: Color }

struct InvBossState {
    var active = false
    var x: CGFloat = 228
    var y: CGFloat = 68
    var dir: CGFloat = 1
    var hp = 30
    var maxHP = 30
    var leftTurretHP = 6
    var rightTurretHP = 6
    var hitFlash: TimeInterval = 0
    var telegraph: TimeInterval = 0
    var fireCD: TimeInterval = 1.0
    var waveBurst: Int = 0
}

// MARK: - Engine

@MainActor
final class SuperInvadersEngine: ObservableObject {
    static let width: CGFloat = 456
    static let height: CGFloat = 382
    private static let hiKey = "LazyLauncher.Arcade.InvadersHI"

    @Published var playerX: CGFloat = 228
    @Published var playerTilt: Double = 0
    @Published var invulnTimer: TimeInterval = 0
    @Published var aliens: [InvAlien] = []
    @Published var ships: [InvShip] = []
    @Published var boss = InvBossState()
    @Published var ufoActive = false
    @Published var ufoX: CGFloat = -30
    @Published var ufoDir: CGFloat = 1
    @Published var bolts: [InvBolt] = []
    @Published var powerUps: [InvPowerUp] = []
    @Published var bunkerPixels: [InvBunkerPixel] = []
    @Published var booms: [InvBoom] = []
    @Published var sparks: [InvSpark] = []
    @Published var rings: [InvRing] = []
    @Published var banners: [InvBanner] = []
    @Published var stars: [InvStarPoint] = []

    @Published var score = 0
    @Published var highScore = UserDefaults.standard.integer(forKey: hiKey)
    @Published var lives = 3
    @Published var wave = 1
    @Published var combo = 0
    @Published var overdrive: Double = 0
    @Published var overdriveTimer: TimeInterval = 0
    @Published var spreadTimer: TimeInterval = 0
    @Published var pierceTimer: TimeInterval = 0
    @Published var shake: CGFloat = 0
    @Published var flashAlpha: Double = 0
    @Published var flashColor: Color = .white
    @Published var animFrame = 0
    @Published var animTime: TimeInterval = 0
    @Published var isGameOver = false

    var soundEnabled = false
    var isFiring = false
    @Published var aiShipX: CGFloat = 228
    private var aiShipDir: CGFloat = 1
    private var aiFireCD: Double = 1.0
    private var prevPlayerX: CGFloat = 228
    private var keyLeft = false, keyRight = false, keyFire = false
    private var kd: Any?, ku: Any?
    private var dir: CGFloat = 1, speed: CGFloat = 52
    private var stepAccum: TimeInterval = 0
    private var fireCD: TimeInterval = 0
    private var alienFireCD: TimeInterval = 0.72
    private var shipCD: TimeInterval = 2.8
    private var ufoCD: TimeInterval = 9.0
    private var comboTimer: TimeInterval = 0
    private var hitstopTimer: TimeInterval = 0
    private var last = Date()
    private var timer: AnyCancellable?

    init() {
        stars = (0..<52).map { _ in
            let r = Int.random(in: 0..<5)
            let tint: Color = r == 0 ? .cyan : (r == 1 ? Color(red: 1, green: 0.55, blue: 0.95) : .white)
            return InvStarPoint(x: .random(in: 0...Self.width), y: .random(in: 0...Self.height),
                                speed: .random(in: 18...110), size: .random(in: 1.0...2.4),
                                alpha: .random(in: 0.20...0.78), tint: tint)
        }
        buildBunkers()
        spawnWave()
    }

    func start() {
        last = Date(); timer?.cancel()
        registerAIHooks()
        timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect().sink { [weak self] _ in self?.tick() }
        if kd == nil {
            kd = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                guard let self, !AIBridgeController.shared.isTypingInChat else { return e }
                switch e.keyCode {
                case 123, 0: self.keyLeft = true; return nil
                case 124, 2: self.keyRight = true; return nil
                case 49: self.keyFire = true; return nil
                case 15: if self.isGameOver { self.restart() }; return nil
                case 53: ArcadeWindowController.shared.hide(); return nil
                default: return e
                }
            }
        }
        if ku == nil {
            ku = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { [weak self] e in
                guard let self, !AIBridgeController.shared.isTypingInChat else { return e }
                switch e.keyCode {
                case 123, 0: self.keyLeft = false; return nil
                case 124, 2: self.keyRight = false; return nil
                case 49: self.keyFire = false; return nil
                default: return e
                }
            }
        }
    }

    func stop() {
        timer?.cancel(); timer = nil; isFiring = false; keyLeft = false; keyRight = false; keyFire = false
        if let kd { NSEvent.removeMonitor(kd); self.kd = nil }
        if let ku { NSEvent.removeMonitor(ku); self.ku = nil }
    }

    private func registerAIHooks() {
        let b = AIBridgeController.shared
        b.stateProvider = { [weak self] in
            guard let self else {
                return AIBridgeState(updatedAt: Date().timeIntervalSince1970, isOpen: false, game: "Invaders", era: "", eraIndex: 0, score: 0, lives: 0, wave: 1, enemies: 0, bossActive: false, statusLine: "", liveGlitch: 0, liveTint: "none")
            }
            return AIBridgeState(updatedAt: Date().timeIntervalSince1970, isOpen: true, game: "Invaders",
                                 era: "ARCADE 78", eraIndex: 2, score: self.score, lives: self.lives, wave: self.wave,
                                 enemies: self.aliens.filter { $0.alive }.count + self.ships.count, bossActive: self.boss.active,
                                 statusLine: self.overdriveTimer > 0 ? "HYPER!" : "WAVE \(self.wave)", liveGlitch: b.liveGlitchIntensity, liveTint: b.liveTintName)
        }
        b.onSpawnEnemy = { [weak self] kindStr in
            guard let self else { return }
            let sx = CGFloat.random(in: 50...(Self.width - 50))
            switch kindStr {
            case "ufo":
                self.ufoActive = true; self.ufoDir = 1; self.ufoX = -26
            case "cruiser":
                self.ships.append(InvShip(x: sx, y: -18, vx: 40, vy: 42, hp: 3, kind: .cruiser))
            case "sniper":
                self.ships.append(InvShip(x: sx, y: -18, vx: 26, vy: 30, hp: 2, kind: .sniper))
            case "boss":
                self.boss = InvBossState(active: true, x: Self.width / 2, y: 68, dir: 1, hp: 28, maxHP: 28)
            default:
                self.ships.append(InvShip(x: sx, y: -18, vx: 70, vy: 96, hp: 1, kind: .dart))
            }
        }
        b.onDropItem = { [weak self] kindStr in
            guard let self else { return }
            switch kindStr {
            case "emp":       self.applyPowerUp(.emp)
            case "heal":      self.applyPowerUp(.heal)
            case "overclock": self.overdriveTimer = 5.5; self.triggerFlash(.yellow, alpha: 0.4)
            default:          self.applyPowerUp(.spread)
            }
        }
        b.onAIAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case "burst":
                for off in [-22, 0, 22] as [CGFloat] {
                    self.bolts.append(InvBolt(x: self.aiShipX + off, y: 48, vx: off * 1.4, vy: 210, isPlayer: false, aimed: true))
                }
                self.banner(at: CGPoint(x: self.aiShipX, y: 58), text: "AI BURST!", color: .cyan)
            case "rush":
                let sx = CGFloat.random(in: 50...(Self.width - 50))
                self.ships.append(InvShip(x: sx, y: -16, vx: 65, vy: 95, hp: 1, kind: .dart))
            case "glitch":
                b.execute(AIBridgeCommand(cmd: "set_glitch", intensity: 0.55, tint: "cyan"))
            default:
                break
            }
        }
        b.onSpawnText = { [weak self] text, _, tint, _ in
            guard let self else { return }
            let col = b.resolvedColor(named: tint ?? b.tuning.textColor, time: self.animTime, fallback: .yellow)
            let x = CGFloat.random(in: 95...(Self.width - 95))
            let y = CGFloat.random(in: 85...(Self.height - 135))
            self.banner(at: CGPoint(x: x, y: y), text: text, color: col)
        }
    }

    func restart() {
        score = 0; lives = 3; wave = 1; combo = 0
        overdrive = 0; overdriveTimer = 0; spreadTimer = 0; pierceTimer = 0
        invulnTimer = 0; shake = 0; hitstopTimer = 0; isGameOver = false
        playerX = Self.width / 2; prevPlayerX = playerX
        bolts.removeAll(); powerUps.removeAll(); ships.removeAll(); booms.removeAll()
        sparks.removeAll(); rings.removeAll(); banners.removeAll()
        boss = InvBossState(); ufoActive = false; ufoCD = 9.0; shipCD = 2.6
        buildBunkers()
        spawnWave()
    }

    private func buildBunkers() {
        bunkerPixels.removeAll()
        let pSz: CGFloat = 4.0
        for i in 0..<4 {
            let cx = 66 + CGFloat(i) * 108
            let cy = Self.height - 82
            for (r, row) in RetroSprites.bunkerMask.enumerated() {
                for (c, ch) in row.enumerated() where ch != "." {
                    let px = cx - CGFloat(row.count) * pSz / 2 + CGFloat(c) * pSz
                    let py = cy - CGFloat(RetroSprites.bunkerMask.count) * pSz / 2 + CGFloat(r) * pSz
                    bunkerPixels.append(InvBunkerPixel(x: px, y: py))
                }
            }
        }
    }

    private func spawnWave() {
        aliens.removeAll(); ships.removeAll(); bolts.removeAll(); dir = 1
        let isBossWave = (wave % 3 == 0)
        if isBossWave {
            let hp = 26 + (wave / 3) * 10
            boss = InvBossState(active: true, x: Self.width / 2, y: 68, dir: 1, hp: hp, maxHP: hp,
                                leftTurretHP: 6, rightTurretHP: 6, hitFlash: 0, telegraph: 0, fireCD: 1.2)
            banner(at: CGPoint(x: Self.width / 2, y: 155), text: "BOSS WAVE \(wave)!", color: .red)
            return
        }

        boss = InvBossState()
        speed = 50 + CGFloat(wave - 1) * 14
        let pattern = (wave - 1) % 4
        switch pattern {
        case 1: // V-Wing formation
            for r in 0..<4 {
                let cols = 6 - r
                let startX = Self.width / 2 - CGFloat(cols - 1) * 32
                for c in 0..<cols {
                    let k = RetroAlienKind(rawValue: r % 3) ?? .crab
                    aliens.append(InvAlien(x: startX + CGFloat(c) * 64, y: 52 + CGFloat(r) * 34, kind: k))
                }
            }
        case 2: // Diamond
            let counts = [2, 4, 6, 4, 2]
            for (r, cnt) in counts.enumerated() {
                let startX = Self.width / 2 - CGFloat(cnt - 1) * 30
                for c in 0..<cnt {
                    let k = RetroAlienKind(rawValue: (r + c) % 3) ?? .squid
                    aliens.append(InvAlien(x: startX + CGFloat(c) * 60, y: 46 + CGFloat(r) * 30, kind: k))
                }
            }
        case 3: // Twin Wings corridor
            for r in 0..<4 {
                for c in [0, 1, 2, 5, 6, 7] {
                    let k = RetroAlienKind(rawValue: (r + c) % 3) ?? .octopus
                    aliens.append(InvAlien(x: 42 + CGFloat(c) * 52, y: 48 + CGFloat(r) * 34, kind: k))
                }
            }
        default: // Classic 4x6 arcade block
            let rows = min(5, 4 + wave / 4)
            for r in 0..<rows {
                for c in 0..<6 {
                    let k = RetroAlienKind(rawValue: (r == 0 ? 0 : (r < 3 ? 1 : 2))) ?? .crab
                    aliens.append(InvAlien(x: 68 + CGFloat(c) * 64, y: 52 + CGFloat(r) * 36, kind: k))
                }
            }
        }
        banner(at: CGPoint(x: Self.width / 2, y: 155), text: "WAVE \(wave)", color: .yellow)
    }

    private func burst(at pt: CGPoint, color: Color, count: Int, maxR: CGFloat = 38, shakeAmt: CGFloat = 3.0) {
        rings.append(InvRing(x: pt.x, y: pt.y, maxR: maxR, color: color))
        for _ in 0..<count {
            let a = CGFloat.random(in: 0...(2 * .pi))
            let s = CGFloat.random(in: 60...235)
            sparks.append(InvSpark(x: pt.x, y: pt.y, vx: cos(a) * s, vy: sin(a) * s,
                                   size: .random(in: 2.0...4.8),
                                   color: Bool.random() ? color : .white,
                                   life: .random(in: 0.28...0.52)))
        }
        shake = min(10, shake + shakeAmt)
        ArcadeHubState.shared.bumpTVShake(shakeAmt * 1.15)
        if shakeAmt >= 2.8 {
            triggerFlash(color, alpha: min(0.45, Double(shakeAmt) * 0.075))
        }
    }

    private func triggerFlash(_ color: Color, alpha: Double) {
        flashColor = color
        flashAlpha = max(flashAlpha, alpha)
    }

    private func banner(at pt: CGPoint, text: String, color: Color) {
        if banners.count > 4 { banners.removeFirst() }
        banners.append(InvBanner(x: pt.x, y: pt.y, text: text, color: color))
    }

    private func maybeDropPowerUp(at pt: CGPoint, guaranteed: Bool = false) {
        guard guaranteed || Double.random(in: 0...1) < 0.14 else { return }
        let roll = Double.random(in: 0...1)
        let kind: InvPowerKind
        if roll < 0.34 { kind = .spread }
        else if roll < 0.62 { kind = .pierce }
        else if roll < 0.84 { kind = .emp }
        else { kind = .heal }
        powerUps.append(InvPowerUp(x: pt.x, y: pt.y, kind: kind))
    }

    private func applyPowerUp(_ kind: InvPowerKind) {
        play(hit: true)
        switch kind {
        case .spread:
            spreadTimer = 8.5
            banner(at: CGPoint(x: playerX, y: Self.height - 68), text: "SPREAD!", color: .cyan)
        case .pierce:
            pierceTimer = 8.5
            banner(at: CGPoint(x: playerX, y: Self.height - 68), text: "PIERCE!", color: Color(red: 0.98, green: 0.24, blue: 0.98))
        case .heal:
            if lives < 4 { lives += 1 }
            buildBunkers()
            banner(at: CGPoint(x: playerX, y: Self.height - 68), text: "+1 / REPAIR", color: .green)
        case .emp:
            bolts.removeAll { !$0.isPlayer }
            rings.append(InvRing(x: playerX, y: Self.height - 30, maxR: 480, color: .cyan, dur: 0.52))
            shake = 8.5
            triggerFlash(.cyan, alpha: 0.52)
            banner(at: CGPoint(x: Self.width / 2, y: Self.height / 2), text: "EMP CLEAR!", color: .cyan)
        }
    }

    private func damagePlayer() {
        guard invulnTimer <= 0, !isGameOver else { return }
        invulnTimer = 1.45; hitstopTimer = 0.055
        triggerFlash(.red, alpha: 0.42)
        booms.append(InvBoom(x: playerX, y: Self.height - 30, scale: 1.1))
        burst(at: CGPoint(x: playerX, y: Self.height - 30), color: .red, count: 16, maxR: 44, shakeAmt: 5.0)
        play(hit: true)
        if !AIBridgeController.shared.isGodMode {
            lives -= 1; combo = 0
            if lives <= 0 { isGameOver = true }
        }
    }

    private func tick() {
        let now = Date(); let dt = min(now.timeIntervalSince(last), 0.04); last = now
        if AIBridgeController.shared.isPaused { return }
        if AIBridgeController.shared.isGodMode && isGameOver { isGameOver = false; lives = max(lives, 3) }
        animTime += dt
        let dtF = CGFloat(dt)

        if hitstopTimer > 0 { hitstopTimer = max(0, hitstopTimer - dt); return }

        // Starfield + subtle tilt from mouse movement
        let speedMult: CGFloat = overdriveTimer > 0 ? 2.6 : (boss.active ? 1.5 : 1.0)
        for i in stars.indices {
            stars[i].y += stars[i].speed * dtF * speedMult
            if stars[i].y > Self.height { stars[i].y = -4; stars[i].x = .random(in: 0...Self.width) }
        }
        let vxEst = (playerX - prevPlayerX) / max(0.008, dtF)
        prevPlayerX = playerX
        playerTilt += (max(-0.24, min(0.24, Double(vxEst) * 0.00055)) - playerTilt) * min(1, dt * 16)

        shake = max(0, shake - dtF * 30)
        if flashAlpha > 0 { flashAlpha = max(0, flashAlpha - dt * 3.4) }
        booms = booms.compactMap { var b = $0; b.age += dt; return b.age < 0.34 ? b : nil }
        sparks = sparks.compactMap {
            var s = $0; s.age += dt; s.x += s.vx * dtF; s.y += s.vy * dtF
            s.vx *= 0.94; s.vy = s.vy * 0.94 + 90 * dtF
            return s.age < s.life ? s : nil
        }
        rings = rings.compactMap { var r = $0; r.age += dt; return r.age < r.dur ? r : nil }
        banners = banners.compactMap { var b = $0; b.age += dt; b.y -= 26 * dtF; return b.age < 0.85 ? b : nil }

        guard !isGameOver else { return }

        if invulnTimer > 0 { invulnTimer = max(0, invulnTimer - dt) }
        if overdriveTimer > 0 { overdriveTimer = max(0, overdriveTimer - dt) }
        if spreadTimer > 0 { spreadTimer = max(0, spreadTimer - dt) }
        if pierceTimer > 0 { pierceTimer = max(0, pierceTimer - dt) }
        if comboTimer > 0 { comboTimer -= dt; if comboTimer <= 0 { combo = 0 } }

        if keyLeft { playerX = max(24, playerX - 310 * dtF) }
        if keyRight { playerX = min(Self.width - 24, playerX + 310 * dtF) }

        // Hybrid 60 FPS AI Rival Ship in MCP PLAY mode
        let bridge = AIBridgeController.shared
        if bridge.isPlayMode {
            let speed: CGFloat = (bridge.aiOpponent.strategy == .aggressive ? 155 : (bridge.aiOpponent.strategy == .chaotic ? 210 : 110)) * CGFloat(max(0.45, bridge.aiOpponent.difficulty))
            let targetX: CGFloat = {
                switch bridge.aiOpponent.strategy {
                case .aggressive: return playerX
                case .defensive:  return Self.width - playerX
                case .chaotic:    return Self.width * 0.5 + CGFloat(sin(animTime * 2.9)) * 175
                case .balanced:   return playerX * 0.65 + (Self.width * 0.5) * 0.35
                }
            }()
            if abs(targetX - aiShipX) > 4 {
                aiShipDir = targetX > aiShipX ? 1 : -1
                aiShipX = min(Self.width - 28, max(28, aiShipX + aiShipDir * speed * dtF))
            }
            aiFireCD -= dt
            if aiFireCD <= 0 {
                let dx = playerX - aiShipX
                let aimVX = max(-110, min(110, dx * 0.65))
                bolts.append(InvBolt(x: aiShipX, y: 46, vx: aimVX, vy: 195 + CGFloat(bridge.aiOpponent.difficulty * 90), isPlayer: false, aimed: true))
                bridge.recordAIScore(5)
                let baseCD = bridge.aiOpponent.strategy == .aggressive ? 0.68 : (bridge.aiOpponent.strategy == .chaotic ? 0.52 : 1.05)
                aiFireCD = max(0.32, baseCD / max(0.35, bridge.aiOpponent.difficulty))
            }
        }

        // Player Weapon Fire (balanced so power-ups feel AMAZING + live tuning!)
        fireCD = max(0, fireCD - dt)
        if (isFiring || keyFire) && fireCD <= 0 {
            let tune = bridge.tuning
            let isPierce = pierceTimer > 0
            let bSpeed = CGFloat(tune.boltSpeedScale)
            if overdriveTimer > 0 {
                for vx in [-145, -72, 0, 72, 145] as [CGFloat] {
                    bolts.append(InvBolt(x: playerX + vx * 0.06, y: Self.height - 50, vx: vx, vy: -540 * bSpeed,
                                         isPlayer: true, piercing: true, golden: true, hitsLeft: 3))
                }
                fireCD = max(0.03, 0.095 * tune.fireCooldownScale)
            } else if spreadTimer > 0 || tune.multishotCount >= 3 {
                let count = max(3, tune.multishotCount)
                let half = (count - 1) / 2
                for k in -half...half {
                    let vx = CGFloat(k) * 72
                    bolts.append(InvBolt(x: playerX + CGFloat(k) * 4, y: Self.height - 50, vx: vx, vy: -500 * bSpeed,
                                         isPlayer: true, piercing: isPierce, hitsLeft: isPierce ? 3 : 1))
                }
                fireCD = max(0.03, 0.13 * tune.fireCooldownScale)
            } else if tune.multishotCount == 2 {
                bolts.append(InvBolt(x: playerX - 8, y: Self.height - 50, vx: 0, vy: -510 * bSpeed,
                                     isPlayer: true, piercing: isPierce, hitsLeft: isPierce ? 3 : 1))
                bolts.append(InvBolt(x: playerX + 8, y: Self.height - 50, vx: 0, vy: -510 * bSpeed,
                                     isPlayer: true, piercing: isPierce, hitsLeft: isPierce ? 3 : 1))
                fireCD = max(0.03, (isPierce ? 0.14 : 0.125) * tune.fireCooldownScale)
            } else {
                // Crisp fast single/double arcade laser
                bolts.append(InvBolt(x: playerX, y: Self.height - 50, vx: 0, vy: -510 * bSpeed,
                                     isPlayer: true, piercing: isPierce, hitsLeft: isPierce ? 3 : 1))
                fireCD = max(0.03, (isPierce ? 0.14 : 0.125) * tune.fireCooldownScale)
            }
            play(hit: false)
        }

        // Power-up drops
        powerUps = powerUps.compactMap {
            var p = $0; p.y += 95 * dtF
            if abs(p.x - playerX) < 26 && abs(p.y - (Self.height - 30)) < 22 {
                applyPowerUp(p.kind); return nil
            }
            return p.y < Self.height + 24 ? p : nil
        }

        // Bonus UFO Mothership
        if ufoActive {
            ufoX += ufoDir * 120 * dtF
            if ufoX < -38 || ufoX > Self.width + 38 { ufoActive = false }
        } else if !boss.active {
            ufoCD -= dt
            if ufoCD <= 0 {
                ufoActive = true; ufoDir = Bool.random() ? 1 : -1
                ufoX = ufoDir > 0 ? -28 : Self.width + 28
                ufoCD = Double.random(in: 11...17)
            }
        }

        // BOSS Logic (every 3rd wave!)
        if boss.active {
            tickBoss(dt: dt, dtF: dtF)
        } else {
            tickFormation(dt: dt, dtF: dtF)
        }

        tickShips(dt: dt, dtF: dtF)
        tickBolts(dtF: dtF)
    }

    private func tickBoss(dt: TimeInterval, dtF: CGFloat) {
        if boss.hitFlash > 0 { boss.hitFlash = max(0, boss.hitFlash - dt) }
        boss.x += boss.dir * (68 + CGFloat(wave) * 6) * dtF
        if boss.x < 84 || boss.x > Self.width - 84 { boss.dir *= -1 }

        if boss.telegraph > 0 {
            boss.telegraph -= dt
            if boss.telegraph <= 0 {
                // Fire readable pattern (aimed center fan + turret bolts)
                let dx = playerX - boss.x, dy = (Self.height - 30) - (boss.y + 22)
                let ang0 = atan2(Double(dy), Double(dx))
                for k in -2...2 {
                    let a = ang0 + Double(k) * 0.16
                    bolts.append(InvBolt(x: boss.x, y: boss.y + 24, vx: CGFloat(cos(a)) * 245, vy: CGFloat(sin(a)) * 245,
                                         isPlayer: false, aimed: true))
                }
                if boss.leftTurretHP > 0 {
                    bolts.append(InvBolt(x: boss.x - 42, y: boss.y + 18, vx: -18, vy: 270, isPlayer: false))
                }
                if boss.rightTurretHP > 0 {
                    bolts.append(InvBolt(x: boss.x + 42, y: boss.y + 18, vx: 18, vy: 270, isPlayer: false))
                }
                boss.fireCD = max(0.85, 1.45 - Double(wave) * 0.06)
            }
        } else {
            boss.fireCD -= dt
            if boss.fireCD <= 0 { boss.telegraph = 0.30 }
        }
    }

    private func tickFormation(dt: TimeInterval, dtF: CGFloat) {
        let alive = aliens.indices.filter { aliens[$0].alive }
        guard !alive.isEmpty else {
            wave += 1; score += 250; saveHI()
            spawnWave(); return
        }

        stepAccum += dt
        if stepAccum > max(0.11, 0.28 - Double(wave) * 0.025) { stepAccum = 0; animFrame = (animFrame + 1) % 2 }

        let boost = 1 + CGFloat(aliens.count - alive.count) * 0.075
        let dx = dir * speed * boost * dtF
        var edge = false
        for i in alive {
            aliens[i].x += dx
            if aliens[i].x < 28 || aliens[i].x > Self.width - 28 { edge = true }
        }
        if edge {
            dir *= -1
            for i in alive {
                aliens[i].y += 16
                aliens[i].x = min(max(aliens[i].x, 28), Self.width - 28)
                if aliens[i].y > Self.height - 92 {
                    if !AIBridgeController.shared.isGodMode {
                        isGameOver = true
                    } else {
                        aliens[i].y = 70
                    }
                }
            }
        }

        // Cleaner, readable enemy fire (less random spam!)
        alienFireCD -= dt
        if alienFireCD <= 0 {
            if let idx = alive.randomElement() {
                bolts.append(InvBolt(x: aliens[idx].x, y: aliens[idx].y + 14, vx: 0, vy: 255 + CGFloat(wave) * 20, isPlayer: false))
            }
            alienFireCD = max(0.38, 0.82 - Double(wave) * 0.06)
        }
    }

    private func tickShips(dt: TimeInterval, dtF: CGFloat) {
        shipCD -= dt
        let maxShips = boss.active ? 2 : min(6, 2 + (wave + 1) / 2)
        if shipCD <= 0 && ships.count < maxShips {
            let roll = Int.random(in: 0..<6)
            let kind = InvShipKind(rawValue: roll) ?? .dart
            let sx: CGFloat = .random(in: 44...(Self.width - 44))
            switch kind {
            case .dart:
                ships.append(InvShip(x: sx, y: -16, vx: (playerX > sx ? 1 : -1) * 82, vy: 98 + CGFloat(wave) * 10, hp: 1, kind: .dart, fireCD: 0.7))
            case .cruiser:
                ships.append(InvShip(x: sx, y: -20, vx: .random(in: -44...44), vy: 38 + CGFloat(wave) * 5, hp: 3, kind: .cruiser, fireCD: 1.0))
            case .kamikaze:
                ships.append(InvShip(x: sx, y: -16, vx: 0, vy: 118 + CGFloat(wave) * 12, hp: 2, kind: .kamikaze, telegraph: 0.28, fireCD: 99))
            case .sniper:
                ships.append(InvShip(x: sx, y: -16, vx: .random(in: -28...28), vy: 30, hp: 2, kind: .sniper, fireCD: 1.15))
            case .shieldOrb:
                ships.append(InvShip(x: sx, y: -18, vx: .random(in: -55...55), vy: 46 + CGFloat(wave) * 5, hp: 2, kind: .shieldOrb, fireCD: 1.3))
            case .wasp:
                // Spawn a weaving trio!
                for k in -1...1 {
                    let wx = min(Self.width - 30, max(30, sx + CGFloat(k) * 28))
                    ships.append(InvShip(x: wx, y: -14 - CGFloat(abs(k)) * 18, vx: 0, vy: 108 + CGFloat(wave) * 8,
                                         hp: 1, kind: .wasp, fireCD: 99, phase: Double(k) * 0.9, baseX: wx))
                }
            }
            shipCD = max(1.5, 3.2 - Double(wave) * 0.20)
        }

        var keep: [InvShip] = []
        for var s in ships {
            if s.hitFlash > 0 { s.hitFlash = max(0, s.hitFlash - dt) }
            s.spin += dt * 7.2
            switch s.kind {
            case .dart:
                s.x += s.vx * dtF; s.y += s.vy * dtF
                if s.x < 24 || s.x > Self.width - 24 { s.vx *= -1 }
                s.fireCD -= dt
                if s.fireCD <= 0 && s.y > 18 && s.y < Self.height - 120 {
                    bolts.append(InvBolt(x: s.x, y: s.y + 12, vx: 0, vy: 290, isPlayer: false, aimed: true))
                    s.fireCD = 1.05
                }
            case .cruiser:
                s.x += s.vx * dtF; s.y += s.vy * dtF
                if s.x < 34 || s.x > Self.width - 34 { s.vx *= -1 }
                if s.telegraph > 0 {
                    s.telegraph -= dt
                    if s.telegraph <= 0 {
                        let baseAng = atan2(Double((Self.height - 30) - s.y), Double(playerX - s.x))
                        for sp in [-0.20, 0.0, 0.20] {
                            let a = baseAng + sp
                            bolts.append(InvBolt(x: s.x, y: s.y + 14, vx: CGFloat(cos(a)) * 255, vy: CGFloat(sin(a)) * 255, isPlayer: false, aimed: true))
                        }
                        s.fireCD = 1.45
                    }
                } else {
                    s.fireCD -= dt
                    if s.fireCD <= 0 && s.y > 22 && s.y < Self.height - 130 { s.telegraph = 0.28 }
                }
            case .kamikaze:
                if s.telegraph > 0 {
                    s.telegraph -= dt
                    s.y += 28 * dtF
                } else {
                    let dx = playerX - s.x
                    s.x += max(-105 * dtF, min(105 * dtF, dx * 2.1 * dtF))
                    s.y += s.vy * dtF
                }
            case .sniper:
                s.x += s.vx * dtF
                if s.y < 82 { s.y += s.vy * dtF } else { s.y += 12 * dtF }
                if s.x < 28 || s.x > Self.width - 28 { s.vx *= -1 }
                if s.telegraph > 0 {
                    s.telegraph -= dt
                    if s.telegraph <= 0 {
                        bolts.append(InvBolt(x: s.x, y: s.y + 16, vx: 0, vy: 470, isPlayer: false, aimed: true))
                        s.fireCD = 1.55
                    }
                } else {
                    s.fireCD -= dt
                    if s.fireCD <= 0 && s.y > 24 && s.y < Self.height - 140 { s.telegraph = 0.42 }
                }
            case .shieldOrb:
                s.x += s.vx * dtF; s.y += s.vy * dtF
                if s.x < 26 || s.x > Self.width - 26 { s.vx *= -1 }
                s.fireCD -= dt
                if s.fireCD <= 0 && s.y > 24 && s.y < Self.height - 130 {
                    for vx in [-85, 85] as [CGFloat] {
                        bolts.append(InvBolt(x: s.x, y: s.y + 10, vx: vx, vy: 215, isPlayer: false))
                    }
                    s.fireCD = 1.45
                }
            case .wasp:
                s.phase += dt * 5.2
                s.x = min(Self.width - 22, max(22, s.baseX + CGFloat(sin(s.phase)) * 34))
                s.y += s.vy * dtF
            }
            if abs(s.x - playerX) < 24 && abs(s.y - (Self.height - 30)) < 18 {
                damagePlayer(); continue
            }
            if s.y < Self.height + 34 { keep.append(s) }
        }
        ships = keep
    }

    private func tickBolts(dtF: CGFloat) {
        let aliveAliens = aliens.indices.filter { aliens[$0].alive }
        var next: [InvBolt] = []

        for var b in bolts {
            b.x += b.vx * dtF; b.y += b.vy * dtF
            if b.y < -12 || b.y > Self.height + 12 || b.x < -12 || b.x > Self.width + 12 { continue }

            // Pixel-by-pixel bunker erosion!
            var hitBunker = false
            for idx in bunkerPixels.indices where bunkerPixels[idx].alive {
                if abs(b.x - bunkerPixels[idx].x) < 4.5 && abs(b.y - bunkerPixels[idx].y) < 4.5 {
                    bunkerPixels[idx].alive = false
                    if !b.piercing { hitBunker = true }
                    sparks.append(InvSpark(x: b.x, y: b.y, vx: .random(in: -55...55), vy: .random(in: -70...20),
                                           size: 2.5, color: .cyan, life: 0.22))
                    break
                }
            }
            if hitBunker { continue }

            if b.isPlayer {
                var consumed = false

                // 1. Bonus UFO
                if ufoActive && abs(b.x - ufoX) < 26 && abs(b.y - 26) < 16 {
                    ufoActive = false; score += 300; overdriveTimer = 5.5; overdrive = 0; saveHI()
                    booms.append(InvBoom(x: ufoX, y: 26, scale: 1.25))
                    burst(at: CGPoint(x: ufoX, y: 26), color: .yellow, count: 24, maxR: 54, shakeAmt: 5.0)
                    maybeDropPowerUp(at: CGPoint(x: ufoX, y: 26), guaranteed: true)
                    banner(at: CGPoint(x: ufoX, y: 38), text: "UFO +300!", color: .yellow)
                    play(hit: true); consumed = true
                }

                // 2. Boss dreadnought + turrets
                if !consumed && boss.active {
                    if boss.leftTurretHP > 0 && abs(b.x - (boss.x - 42)) < 16 && abs(b.y - (boss.y + 12)) < 18 {
                        boss.leftTurretHP -= 1; boss.hitFlash = 0.08; consumed = true
                        if boss.leftTurretHP <= 0 {
                            burst(at: CGPoint(x: boss.x - 42, y: boss.y + 12), color: .orange, count: 20, maxR: 44, shakeAmt: 5.0)
                            banner(at: CGPoint(x: boss.x - 42, y: boss.y - 10), text: "TURRET!", color: .orange)
                            maybeDropPowerUp(at: CGPoint(x: boss.x - 42, y: boss.y + 16), guaranteed: true)
                        }
                    } else if boss.rightTurretHP > 0 && abs(b.x - (boss.x + 42)) < 16 && abs(b.y - (boss.y + 12)) < 18 {
                        boss.rightTurretHP -= 1; boss.hitFlash = 0.08; consumed = true
                        if boss.rightTurretHP <= 0 {
                            burst(at: CGPoint(x: boss.x + 42, y: boss.y + 12), color: .orange, count: 20, maxR: 44, shakeAmt: 5.0)
                            banner(at: CGPoint(x: boss.x + 42, y: boss.y - 10), text: "TURRET!", color: .orange)
                            maybeDropPowerUp(at: CGPoint(x: boss.x + 42, y: boss.y + 16), guaranteed: true)
                        }
                    } else if abs(b.x - boss.x) < 46 && abs(b.y - boss.y) < 24 {
                        boss.hp -= 1; boss.hitFlash = 0.07; consumed = true
                        sparks.append(InvSpark(x: b.x, y: b.y, vx: .random(in: -90...90), vy: .random(in: 20...120),
                                               size: 3.0, color: .yellow, life: 0.25))
                        if boss.hp <= 0 {
                            boss.active = false; score += 1000; saveHI(); hitstopTimer = 0.075
                            for ox in [-34, 0, 34] as [CGFloat] {
                                booms.append(InvBoom(x: boss.x + ox, y: boss.y + .random(in: -10...10), scale: 1.5))
                                burst(at: CGPoint(x: boss.x + ox, y: boss.y), color: .red, count: 22, maxR: 72, shakeAmt: 7.0)
                            }
                            maybeDropPowerUp(at: CGPoint(x: boss.x, y: boss.y), guaranteed: true)
                            banner(at: CGPoint(x: Self.width / 2, y: 120), text: "BOSS +1000!", color: .yellow)
                            wave += 1; spawnWave()
                        }
                    }
                }

                // 3. Varied enemy spaceships
                if !consumed {
                    for i in ships.indices {
                        let s = ships[i]
                        let hr: CGFloat = s.kind == .cruiser ? 22 : 17
                        if abs(b.x - s.x) < hr && abs(b.y - s.y) < hr {
                            ships[i].hp -= 1; ships[i].hitFlash = 0.08
                            b.hitsLeft -= 1
                            if b.hitsLeft <= 0 { consumed = true }
                            if ships[i].hp <= 0 {
                                let dead = ships.remove(at: i)
                                let pts: Int
                                let col: Color
                                switch dead.kind {
                                case .cruiser:   pts = 180; col = Color(red: 0.78, green: 0.32, blue: 1.0)
                                case .kamikaze:  pts = 120; col = .orange
                                case .sniper:    pts = 160; col = .teal
                                case .shieldOrb: pts = 200; col = .mint
                                case .wasp:      pts = 75;  col = Color(red: 0.56, green: 1.0, blue: 0.22)
                                case .dart:      pts = 90;  col = Color(red: 1, green: 0.16, blue: 0.24)
                                }
                                score += pts; saveHI()
                                AIBridgeController.shared.triggerGlitchOnKill()
                                if let msg = AIBridgeController.shared.tuning.killMessages.randomElement() {
                                    let tcol = AIBridgeController.shared.resolvedColor(named: AIBridgeController.shared.tuning.textColor, time: animTime, fallback: .yellow)
                                    banner(at: CGPoint(x: dead.x, y: dead.y - 10), text: msg, color: tcol)
                                }
                                booms.append(InvBoom(x: dead.x, y: dead.y, scale: dead.kind == .cruiser ? 1.2 : 1.0))
                                burst(at: CGPoint(x: dead.x, y: dead.y), color: col, count: dead.kind == .cruiser ? 22 : 14, maxR: 46, shakeAmt: 3.6)
                                maybeDropPowerUp(at: CGPoint(x: dead.x, y: dead.y), guaranteed: dead.kind == .cruiser || dead.kind == .shieldOrb)
                                chargeOverdrive(0.16); play(hit: true)
                            }
                            break
                        }
                    }
                }

                // 4. Classic 1978 alien grid
                if !consumed {
                    for i in aliveAliens where aliens[i].alive {
                        if abs(b.x - aliens[i].x) < 22 && abs(b.y - aliens[i].y) < 16 {
                            aliens[i].alive = false
                            combo += 1; comboTimer = 2.0
                            let mult = min(4, max(1, combo / 3))
                            let pts = (3 - aliens[i].kind.rawValue) * 25 * mult
                            score += pts; saveHI()
                            AIBridgeController.shared.triggerGlitchOnKill()
                            let col = aliens[i].kind.color
                            booms.append(InvBoom(x: aliens[i].x, y: aliens[i].y))
                            burst(at: CGPoint(x: aliens[i].x, y: aliens[i].y), color: col, count: 10, maxR: 30, shakeAmt: 1.8)
                            if combo == 6 || combo == 12 || combo == 20 {
                                banner(at: CGPoint(x: aliens[i].x, y: aliens[i].y - 12), text: "COMBO x\(mult)!", color: .yellow)
                            }
                            chargeOverdrive(0.085); play(hit: true)
                            b.hitsLeft -= 1
                            if b.hitsLeft <= 0 { consumed = true; break }
                        }
                    }
                }

                if !consumed { next.append(b) }
            } else {
                if abs(b.x - playerX) < 20 && abs(b.y - (Self.height - 30)) < 13 {
                    damagePlayer()
                } else {
                    next.append(b)
                }
            }
        }
        bolts = next
    }

    private func chargeOverdrive(_ amt: Double) {
        guard overdriveTimer <= 0 else { return }
        overdrive = min(1.0, overdrive + amt)
        if overdrive >= 1.0 {
            overdrive = 0; overdriveTimer = 5.5
            banner(at: CGPoint(x: Self.width / 2, y: Self.height - 102), text: "OVERDRIVE!", color: .yellow)
            triggerFlash(.yellow, alpha: 0.45)
            rings.append(InvRing(x: playerX, y: Self.height - 30, maxR: 160, color: .yellow, dur: 0.42))
        }
    }

    private func saveHI() { if score > highScore { highScore = score; UserDefaults.standard.set(highScore, forKey: Self.hiKey) } }
    private func play(hit: Bool) { if soundEnabled { NSSound(named: hit ? .init("Pop") : .init("Tink"))?.play() } }
}

// MARK: - View

struct InvadersHostView: View {
    @StateObject private var game = SuperInvadersEngine()
    @Binding var active: Bool
    @Binding var soundEnabled: Bool

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Text("SCORE \(game.score)")
                Spacer()
                // Progress badge (W1 -> W2 -> BOSS!)
                Text(game.wave % 3 == 0 ? "BOSS!" : "W\(game.wave)•B\(game.wave + (3 - game.wave % 3))")
                    .font(.system(size: 8.5, weight: .black, design: .monospaced))
                    .foregroundColor(game.wave % 3 == 0 ? .red : .white.opacity(0.72))
                Spacer()
                HStack(spacing: 3) {
                    Text(game.overdriveTimer > 0 ? "HYPER!" : "PWR")
                        .font(.system(size: 8.2, weight: .black, design: .monospaced))
                        .foregroundColor(game.overdriveTimer > 0 ? .yellow : .cyan)
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.14)).frame(width: 46, height: 6)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(game.overdriveTimer > 0 ? Color.yellow : Color.cyan)
                            .frame(width: max(2, 46 * CGFloat(game.overdriveTimer > 0 ? game.overdriveTimer / 5.5 : game.overdrive)), height: 6)
                    }
                }
                Text("HI \(game.highScore)")
                HStack(spacing: 2) {
                    ForEach(0..<max(3, game.lives), id: \.self) { i in
                        Rectangle().fill(i < game.lives ? Color(red: 0.18, green: 0.98, blue: 0.22) : Color.white.opacity(0.18))
                            .frame(width: 7, height: 6)
                    }
                }
            }
            .font(.system(size: 9.6, weight: .bold, design: .monospaced))
            .foregroundColor(Color(red: 0.22, green: 1.0, blue: 0.26))
            .padding(.horizontal, 6)

            ZStack {
                Canvas { ctx, size in
                    drawPlayfield(ctx: &ctx, size: size)
                }
                .frame(width: SuperInvadersEngine.width, height: SuperInvadersEngine.height)
                .contentShape(Rectangle())
                .onContinuousHover { if case .active(let pt) = $0 { game.playerX = min(max(pt.x, 24), SuperInvadersEngine.width - 24) } }
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in game.playerX = min(max(v.location.x, 24), SuperInvadersEngine.width - 24); game.isFiring = true }
                    .onEnded { _ in game.isFiring = false })

                // Reactive flash-light burst on explosions, hits, EMP, Overdrive & Boss
                if game.flashAlpha > 0.01 {
                    game.flashColor.opacity(game.flashAlpha)
                        .allowsHitTesting(false)
                }

                // Low HP crimson edge pulse
                if game.lives == 1 && !game.isGameOver {
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.red.opacity(0.28 + 0.30 * abs(sin(game.animTime * 6.0))), lineWidth: 5)
                        .allowsHitTesting(false)
                }

                if game.isGameOver {
                    VStack(spacing: 8) {
                        Text("GAME OVER").font(.system(size: 24, weight: .black, design: .monospaced)).foregroundColor(.red)
                        Text("SCORE \(game.score)  •  HI \(game.highScore)").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundColor(.white)
                        Button { game.restart() } label: {
                            Text("PLAY AGAIN")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(.black)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(Color(red: 0.22, green: 1.0, blue: 0.26))
                                .cornerRadius(6)
                        }.buttonStyle(.plain)
                    }
                    .padding(18)
                    .background(Color.black.opacity(0.86))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.red.opacity(0.55), lineWidth: 1))
                    .cornerRadius(12)
                }
            }

            HStack {
                Text("MOUSE OR ← → • S/P/B/+ POWERUPS")
                    .font(.system(size: 8.2, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.58))
                Spacer()
                Button { game.restart() } label: {
                    Text("RESET").font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.88))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.white.opacity(0.12)).cornerRadius(4)
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 8)
        }
        .onAppear { game.soundEnabled = soundEnabled; if active { game.start() } }
        .onDisappear { game.stop() }
        .onChange(of: active) { _, on in if on { game.start() } else { game.stop() } }
        .onChange(of: soundEnabled) { _, s in game.soundEnabled = s }
    }

    private func drawPlayfield(ctx: inout GraphicsContext, size: CGSize) {
        let sx = game.shake > 0 ? CGFloat.random(in: -game.shake...game.shake) : 0
        let sy = game.shake > 0 ? CGFloat.random(in: -game.shake...game.shake) : 0
        var c = ctx
        c.translateBy(x: sx, y: sy)

        // Deep space starfield
        for st in game.stars {
            let col = game.overdriveTimer > 0 ? Color.yellow : st.tint
            c.fill(Path(CGRect(x: st.x, y: st.y, width: st.size, height: st.size)), with: .color(col.opacity(st.alpha)))
        }

        // Shockwave rings
        for r in game.rings {
            let t = CGFloat(r.age / r.dur)
            let rad = 6 + t * r.maxR
            c.stroke(Path(ellipseIn: CGRect(x: r.x - rad, y: r.y - rad, width: rad * 2, height: rad * 2)),
                     with: .color(r.color.opacity(Double(1 - t) * 0.85)), lineWidth: 2.8 * (1 - t) + 0.5)
        }

        // Pixel-by-pixel destructible bunkers
        for bp in game.bunkerPixels where bp.alive {
            c.fill(Path(CGRect(x: bp.x, y: bp.y, width: 3.7, height: 3.7)),
                   with: .color(Color(red: 0.14, green: 0.96, blue: 0.72)))
        }

        // Exact original oval UFO flying saucer (or live hot-reloaded inv_ufo.png!)
        if game.ufoActive {
            let ux = game.ufoX, uy: CGFloat = 26
            if let nsImg = AIBridgeController.shared.liveSpriteImage(named: "inv_ufo") {
                c.draw(Image(nsImage: nsImg), in: CGRect(x: ux - 26, y: uy - 16, width: 52, height: 32))
            } else {
                c.fill(Path(ellipseIn: CGRect(x: ux - 28, y: uy - 12, width: 56, height: 24)),
                       with: .color(Color(red: 1, green: 0.2, blue: 0.62).opacity(0.22)))
                c.fill(Path(ellipseIn: CGRect(x: ux - 22, y: uy - 7, width: 44, height: 14)),
                       with: .color(Color(red: 1.0, green: 0.18, blue: 0.62)))
                c.fill(Path(ellipseIn: CGRect(x: ux - 10, y: uy - 13, width: 20, height: 12)), with: .color(.yellow))
                for ox in [-12, 0, 12] as [CGFloat] {
                    c.fill(Path(ellipseIn: CGRect(x: ux + ox - 2.5, y: uy - 2.5, width: 5, height: 5)), with: .color(.cyan))
                }
            }
        }

        // Boss Mothership (wave 3, 6, 9... or live hot-reloaded inv_boss.png!)
        if game.boss.active {
            if let nsImg = AIBridgeController.shared.liveSpriteImage(named: "inv_boss") {
                c.draw(Image(nsImage: nsImg), in: CGRect(x: game.boss.x - 46, y: game.boss.y - 28, width: 92, height: 56))
            } else {
                let bCol: Color = game.boss.hitFlash > 0 ? .white : Color(red: 0.98, green: 0.18, blue: 0.42)
                RetroSprites.drawMatrix(ctx: &c, matrix: RetroSprites.bossHull, centerX: game.boss.x, centerY: game.boss.y,
                                        pixelSize: 4.5, color: bCol, glow: .red)
            }
            if game.boss.leftTurretHP > 0 {
                RetroSprites.drawMatrix(ctx: &c, matrix: RetroSprites.dartA, centerX: game.boss.x - 42, centerY: game.boss.y + 12,
                                        pixelSize: 2.6, color: .yellow, glow: .orange)
            }
            if game.boss.rightTurretHP > 0 {
                RetroSprites.drawMatrix(ctx: &c, matrix: RetroSprites.dartA, centerX: game.boss.x + 42, centerY: game.boss.y + 12,
                                        pixelSize: 2.6, color: .yellow, glow: .orange)
            }
            // Telegraph lock-on charge glow
            if game.boss.telegraph > 0 {
                let pr = CGFloat(10 + sin(game.animTime * 40) * 5)
                c.fill(Path(ellipseIn: CGRect(x: game.boss.x - pr, y: game.boss.y + 20 - pr, width: pr * 2, height: pr * 2)),
                       with: .color(Color.yellow.opacity(0.65)))
            }
            // Crisp Boss HP bar
            let bw: CGFloat = 140
            let hpRatio = CGFloat(max(0, game.boss.hp)) / CGFloat(max(1, game.boss.maxHP))
            c.fill(Path(CGRect(x: size.width / 2 - bw / 2, y: 12, width: bw, height: 6)), with: .color(.white.opacity(0.18)))
            c.fill(Path(CGRect(x: size.width / 2 - bw / 2, y: 12, width: bw * hpRatio, height: 6)), with: .color(.red))
        }

        // Authentic 1978 alien formation (supports 2-frame live sprites inv_alien_1/inv_alien_2 or inv_alien!)
        let bShared = AIBridgeController.shared
        let framedAlienImg = bShared.liveSpriteImage(named: game.animFrame == 0 ? "inv_alien_1" : "inv_alien_2")
            ?? bShared.liveSpriteImage(named: "inv_alien")
        let sprScale = CGFloat(bShared.tuning.spriteScale)
        for a in game.aliens where a.alive {
            if let nsImg = framedAlienImg {
                let w = 36 * sprScale, h = 28 * sprScale
                c.draw(Image(nsImage: nsImg), in: CGRect(x: a.x - w / 2, y: a.y - h / 2, width: w, height: h))
            } else {
                RetroSprites.drawMatrix(ctx: &c, matrix: a.kind.sprite(frame: game.animFrame), centerX: a.x, centerY: a.y,
                                        pixelSize: 3.7 * sprScale, color: a.kind.color, glow: a.kind.color)
            }
        }

        // Exact original Dart / Cruiser / Kamikaze shapes + 3 NEW varied enemies!
        for s in game.ships {
            let flash = s.hitFlash > 0
            switch s.kind {
            case .dart:
                var hull = Path()
                hull.move(to: CGPoint(x: s.x, y: s.y + 13))
                hull.addLine(to: CGPoint(x: s.x - 14, y: s.y - 10))
                hull.addLine(to: CGPoint(x: s.x, y: s.y - 4))
                hull.addLine(to: CGPoint(x: s.x + 14, y: s.y - 10))
                hull.closeSubpath()
                c.fill(hull, with: .color(flash ? .white : Color(red: 1.0, green: 0.14, blue: 0.24)))
                c.stroke(hull, with: .color(.yellow.opacity(0.85)), lineWidth: 1.2)
            case .cruiser:
                let body = CGRect(x: s.x - 20, y: s.y - 10, width: 40, height: 20)
                c.fill(RoundedRectangle(cornerRadius: 4).path(in: body), with: .color(flash ? .white : Color(red: 0.62, green: 0.22, blue: 1.0)))
                c.stroke(RoundedRectangle(cornerRadius: 4).path(in: body), with: .color(.cyan), lineWidth: 1.6)
                c.fill(Path(CGRect(x: s.x - 26, y: s.y - 4, width: 8, height: 10)), with: .color(.cyan))
                c.fill(Path(CGRect(x: s.x + 18, y: s.y - 4, width: 8, height: 10)), with: .color(.cyan))
                for p in 0..<3 {
                    c.fill(Path(CGRect(x: s.x - 10 + CGFloat(p) * 8, y: s.y - 15, width: 5, height: 3)),
                           with: .color(p < s.hp ? .yellow : .white.opacity(0.2)))
                }
                if s.telegraph > 0 {
                    c.stroke(Path(ellipseIn: CGRect(x: s.x - 28, y: s.y - 15, width: 56, height: 30)),
                             with: .color(.yellow.opacity(0.85)), lineWidth: 1.6)
                }
            case .kamikaze:
                var dc = c
                dc.translateBy(x: s.x, y: s.y)
                dc.rotate(by: .radians(s.spin))
                let dRect = CGRect(x: -10, y: -10, width: 20, height: 20)
                dc.fill(Path(dRect), with: .color(flash ? .white : .orange))
                dc.stroke(Path(dRect), with: .color(.yellow), lineWidth: 1.5)
                dc.fill(Path(ellipseIn: CGRect(x: -4, y: -4, width: 8, height: 8)), with: .color(.red))
                if s.telegraph > 0 {
                    var guide = Path()
                    guide.move(to: CGPoint(x: s.x, y: s.y + 12))
                    guide.addLine(to: CGPoint(x: game.playerX, y: SuperInvadersEngine.height - 30))
                    c.stroke(guide, with: .color(.red.opacity(0.45)), style: StrokeStyle(lineWidth: 1.0, dash: [4, 4]))
                }
            case .sniper:
                var body = Path()
                body.move(to: CGPoint(x: s.x - 14, y: s.y - 8))
                body.addLine(to: CGPoint(x: s.x + 14, y: s.y - 8))
                body.addLine(to: CGPoint(x: s.x + 5, y: s.y + 12))
                body.addLine(to: CGPoint(x: s.x - 5, y: s.y + 12))
                body.closeSubpath()
                c.fill(body, with: .color(flash ? .white : Color(red: 0.08, green: 0.78, blue: 0.84)))
                c.stroke(body, with: .color(.white.opacity(0.85)), lineWidth: 1.2)
                c.fill(Path(ellipseIn: CGRect(x: s.x - 3, y: s.y - 2, width: 6, height: 6)), with: .color(.red))
                if s.telegraph > 0 {
                    var laser = Path()
                    laser.move(to: CGPoint(x: s.x, y: s.y + 12))
                    laser.addLine(to: CGPoint(x: s.x, y: SuperInvadersEngine.height))
                    c.stroke(laser, with: .color(.red.opacity(0.65)), style: StrokeStyle(lineWidth: 1.8, dash: [6, 4]))
                }
            case .shieldOrb:
                var oc = c
                oc.translateBy(x: s.x, y: s.y)
                oc.rotate(by: .radians(-s.spin * 0.65))
                oc.stroke(Path(ellipseIn: CGRect(x: -14, y: -14, width: 28, height: 28)),
                          with: .color(flash ? .white : .mint), lineWidth: 2.2)
                oc.fill(Path(CGRect(x: -6, y: -6, width: 12, height: 12)),
                        with: .color(flash ? .white : Color(red: 0.14, green: 0.96, blue: 0.56)))
                for p in 0..<2 {
                    c.fill(Path(CGRect(x: s.x - 6 + CGFloat(p) * 8, y: s.y - 20, width: 5, height: 3)),
                           with: .color(p < s.hp ? .mint : .white.opacity(0.18)))
                }
            case .wasp:
                var wHull = Path()
                wHull.move(to: CGPoint(x: s.x, y: s.y + 9))
                wHull.addLine(to: CGPoint(x: s.x - 9, y: s.y - 6))
                wHull.addLine(to: CGPoint(x: s.x + 9, y: s.y - 6))
                wHull.closeSubpath()
                c.fill(wHull, with: .color(flash ? .white : Color(red: 0.56, green: 1.0, blue: 0.22)))
                c.fill(Path(ellipseIn: CGRect(x: s.x - 2, y: s.y - 3, width: 4, height: 4)), with: .color(.black))
            }
        }

        // Falling power-up capsules
        for p in game.powerUps {
            let (lbl, col): (String, Color) = {
                switch p.kind {
                case .spread: return ("S", .cyan)
                case .pierce: return ("P", Color(red: 1, green: 0.25, blue: 0.96))
                case .heal:   return ("+", .green)
                case .emp:    return ("B", .yellow)
                }
            }()
            let r = CGRect(x: p.x - 10, y: p.y - 10, width: 20, height: 20)
            c.fill(Path(ellipseIn: r.insetBy(dx: -4, dy: -4)), with: .color(col.opacity(0.28)))
            c.fill(Path(r), with: .color(col.opacity(0.85)))
            c.stroke(Path(r), with: .color(.white), lineWidth: 1.2)
            c.draw(Text(lbl).font(.system(size: 11, weight: .black, design: .monospaced)).foregroundColor(.black),
                   at: CGPoint(x: p.x, y: p.y))
        }

        // Explosions & spark debris
        for bm in game.booms {
            RetroSprites.drawExplosion(ctx: &c, centerX: bm.x, centerY: bm.y,
                                       pixelSize: 4.2 * bm.scale, alpha: max(0, 1.0 - bm.age / 0.34))
        }
        for sp in game.sparks {
            let a = max(0, 1.0 - sp.age / sp.life)
            c.fill(Path(CGRect(x: sp.x - sp.size / 2, y: sp.y - sp.size / 2, width: sp.size, height: sp.size)),
                   with: .color(sp.color.opacity(a)))
        }

        // AI Rival Ship in MCP PLAY mode (top lane)
        if AIBridgeController.shared.isPlayMode {
            let cyan = Color(red: 0.18, green: 0.90, blue: 1.0)
            RetroSprites.drawMatrix(ctx: &c, matrix: RetroSprites.cannon, centerX: game.aiShipX,
                                    centerY: 32, pixelSize: 3.6,
                                    color: cyan, glow: cyan, tilt: 0)
            c.draw(Text("AI").font(.system(size: 7.5, weight: .black, design: .monospaced)).foregroundColor(cyan),
                   at: CGPoint(x: game.aiShipX, y: 14))
        }

        // Player classic cannon with modern engine thruster plume, tilt & invuln blink!
        let showPlayer = game.invulnTimer <= 0 || Int(game.animTime * 20) % 2 == 0
        if showPlayer {
            let plumeH = CGFloat(10 + sin(game.animTime * 48) * 4)
            c.fill(Path(ellipseIn: CGRect(x: game.playerX - 6, y: SuperInvadersEngine.height - 17, width: 12, height: plumeH)),
                   with: .color((game.overdriveTimer > 0 ? Color.yellow : Color.cyan).opacity(0.75)))
            let baseShipCol = game.overdriveTimer > 0 ? Color.yellow
                : (game.pierceTimer > 0 ? Color(red: 1, green: 0.35, blue: 1) : Color(red: 0.14, green: 0.98, blue: 0.18))
            let shipCol = AIBridgeController.shared.resolvedColor(named: AIBridgeController.shared.tuning.playerColor, time: game.animTime, fallback: baseShipCol)
            if let nsImg = AIBridgeController.shared.liveSpriteImage(named: "inv_player") {
                c.draw(Image(nsImage: nsImg), in: CGRect(x: game.playerX - 24, y: SuperInvadersEngine.height - 52, width: 48, height: 40))
            } else {
                RetroSprites.drawMatrix(ctx: &c, matrix: RetroSprites.cannon, centerX: game.playerX,
                                        centerY: SuperInvadersEngine.height - 30, pixelSize: 4.5,
                                        color: shipCol, glow: shipCol, tilt: game.playerTilt)
            }
        }

        // Volumetric neon lasers (live tunable color/rainbow & size!)
        let bScale = CGFloat(AIBridgeController.shared.tuning.boltSizeScale)
        let laserPref = AIBridgeController.shared.tuning.laserColor
        for (bi, b) in game.bolts.enumerated() {
            if b.isPlayer {
                let baseCol: Color = b.golden ? .yellow : (b.piercing ? Color(red: 1, green: 0.28, blue: 1) : Color(red: 0.18, green: 1.0, blue: 0.28))
                let col = AIBridgeController.shared.resolvedColor(named: laserPref, time: game.animTime, phase: Double(bi) * 0.11 + Double(b.y) * 0.004, fallback: baseCol)
                let w = 8 * bScale, h = 24 * bScale
                let iw = 3.2 * bScale, ih = 18 * bScale
                c.fill(Path(CGRect(x: b.x - w / 2, y: b.y - h / 2, width: w, height: h)), with: .color(col.opacity(0.42)))
                c.fill(Path(CGRect(x: b.x - iw / 2, y: b.y - ih / 2, width: iw, height: ih)), with: .color(laserPref == "rainbow" ? col : .white))
            } else if b.aimed {
                c.fill(Path(ellipseIn: CGRect(x: b.x - 6, y: b.y - 6, width: 12, height: 12)), with: .color(Color.orange.opacity(0.35)))
                c.fill(Path(ellipseIn: CGRect(x: b.x - 3.2, y: b.y - 3.2, width: 6.4, height: 6.4)), with: .color(.yellow))
            } else {
                c.fill(Path(CGRect(x: b.x - 3, y: b.y - 8, width: 6, height: 16)), with: .color(Color.red.opacity(0.35)))
                c.fill(Path(CGRect(x: b.x - 1.5, y: b.y - 6, width: 3, height: 12)), with: .color(Color(red: 1, green: 0.36, blue: 0.14)))
            }
        }

        // Retro dynamic floating text banners (pixel / rainbow / glitch / bounce / glow / shadow)
        let txtStyle = AIBridgeController.shared.tuning.textStyle
        let txtScale = CGFloat(AIBridgeController.shared.tuning.textScale)
        for (idx, bn) in game.banners.enumerated() {
            let progress = bn.age / 0.85
            let a = max(0, 1.0 - progress)
            let baseCol = txtStyle == "rainbow"
                ? AIBridgeController.shared.resolvedColor(named: "rainbow", time: game.animTime, phase: Double(idx) * 0.21, fallback: bn.color)
                : bn.color
            let bounceY: CGFloat = txtStyle == "bounce" ? CGFloat(abs(sin(bn.age * 16)) * -8.0) : 0
            let glitchX: CGFloat = txtStyle == "glitch" ? CGFloat(sin(bn.age * 95) * 4.5) : 0
            let fontSz = 11.5 * txtScale * (txtStyle == "bounce" ? (1.0 + 0.16 * CGFloat(sin(bn.age * 12))) : 1.0)
            let pt = CGPoint(x: bn.x + glitchX, y: bn.y + bounceY)

            if txtStyle == "shadow" || txtStyle == "pixel" || txtStyle == "glow" {
                c.draw(Text(bn.text).font(.system(size: fontSz, weight: .black, design: .monospaced)).foregroundColor(.black.opacity(a * 0.9)),
                       at: CGPoint(x: pt.x + 1.8, y: pt.y + 1.8))
            }
            if txtStyle == "glitch" {
                c.draw(Text(bn.text).font(.system(size: fontSz, weight: .black, design: .monospaced)).foregroundColor(.cyan.opacity(a * 0.75)),
                       at: CGPoint(x: pt.x - 2.2, y: pt.y))
                c.draw(Text(bn.text).font(.system(size: fontSz, weight: .black, design: .monospaced)).foregroundColor(.red.opacity(a * 0.75)),
                       at: CGPoint(x: pt.x + 2.2, y: pt.y))
            }
            c.draw(Text(bn.text).font(.system(size: fontSz, weight: .black, design: .monospaced)).foregroundColor(baseCol.opacity(a)),
                   at: pt)
        }

        // Subtle CRT phosphor scanlines (live tunable!)
        let scanAlpha = AIBridgeController.shared.tuning.scanlinesOpacity
        if scanAlpha > 0.01 {
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(Color.black.opacity(scanAlpha)))
                y += 4
            }
        }
    }
}
