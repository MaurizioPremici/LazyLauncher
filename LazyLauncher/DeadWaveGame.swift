import AppKit
import Combine
import SwiftUI

enum ZombieKind: Int, Codable {
    case walker = 0
    case runner = 1
    case brute  = 2
    case crawler = 3  // NEW: fast low weaving shadow quadruped
    case bomber  = 4  // NEW: explodes on death damaging nearby monsters!
    case wraith  = 5  // NEW: floating ghost, 2 HP, triggers brief SLOW-MO!
    case boss    = 6  // Every 5 waves: giant Giga-Brute with HP bar!

    var assetName: String {
        switch self {
        case .walker:  return "dw_walker"
        case .runner:  return "dw_runner"
        case .brute:   return "dw_brute"
        case .crawler: return "dw_crawler"
        case .bomber:  return "dw_bomber"
        case .wraith:  return "dw_wraith"
        case .boss:    return "dw_brute"
        }
    }

    var splatColor: Color {
        switch self {
        case .walker:  return Color(red: 0.96, green: 0.16, blue: 0.24)
        case .runner:  return Color(red: 0.88, green: 0.22, blue: 0.96)
        case .brute:   return Color(red: 1.0, green: 0.08, blue: 0.16)
        case .crawler: return Color(red: 0.72, green: 0.18, blue: 0.98)
        case .bomber:  return Color(red: 1.0, green: 0.28, blue: 0.08)
        case .wraith:  return Color(red: 0.18, green: 0.92, blue: 1.0)
        case .boss:    return Color(red: 1.0, green: 0.06, blue: 0.18)
        }
    }

    var baseSpeed: CGFloat {
        switch self {
        case .walker:  return 20
        case .runner:  return 34
        case .brute:   return 16
        case .crawler: return 38
        case .bomber:  return 22
        case .wraith:  return 24
        case .boss:    return 14
        }
    }

    var spriteSize: CGFloat {
        switch self {
        case .walker:  return 78
        case .runner:  return 80
        case .brute:   return 94
        case .crawler: return 76
        case .bomber:  return 90
        case .wraith:  return 86
        case .boss:    return 134
        }
    }

    var maxHP: Int {
        switch self {
        case .brute, .wraith: return 2
        case .boss:           return 14
        default:              return 1
        }
    }

    var points: Int {
        switch self {
        case .walker:  return 10
        case .runner:  return 20
        case .crawler: return 25
        case .brute:   return 40
        case .bomber:  return 50
        case .wraith:  return 60
        case .boss:    return 300
        }
    }
}

struct ZombieEntity: Identifiable, Codable {
    var id = UUID()
    var x: CGFloat
    var y: CGFloat
    var kind: ZombieKind
    var hp: Int
    var hitFlash: TimeInterval = 0
    var phase: Double = Double.random(in: 0...(2 * .pi))
}

struct DeadWaveSaveState: Codable {
    var zombies: [ZombieEntity]
    var kills: Int
    var wave: Int
    var lives: Int
    var headshots: Int
    var shotsFired: Int
}

struct SplatPixel: Identifiable {
    let id = UUID()
    var x: CGFloat; var y: CGFloat; var vx: CGFloat; var vy: CGFloat
    var size: CGFloat; var color: Color; var age: TimeInterval = 0; var life: TimeInterval = 0.48
}

struct ShellCasing: Identifiable {
    let id = UUID()
    var x: CGFloat; var y: CGFloat; var vx: CGFloat; var vy: CGFloat
    var rot: Double; var vrot: Double; var floorY: CGFloat; var bounced = false; var age: TimeInterval = 0
}

struct SmokePuff: Identifiable {
    let id = UUID()
    var x: CGFloat; var y: CGFloat; var vx: CGFloat; var vy: CGFloat
    var size: CGFloat; var age: TimeInterval = 0; var life: TimeInterval = 0.55
}

struct MuzzleRing: Identifiable {
    let id = UUID()
    var x: CGFloat; var y: CGFloat; var color: Color; var maxR: CGFloat; var age: TimeInterval = 0; var dur: TimeInterval = 0.22
}

struct SlimePuddle: Identifiable {
    let id = UUID()
    var x: CGFloat; var y: CGFloat; var rx: CGFloat; var ry: CGFloat; var color: Color; var age: TimeInterval = 0
}

struct PopText: Identifiable {
    let id = UUID()
    var x: CGFloat; var y: CGFloat; var text: String; var color: Color; var age: TimeInterval = 0
}

struct ShotTracer: Identifiable {
    let id = UUID()
    var from: CGPoint; var to: CGPoint; var color: Color; var age: TimeInterval = 0
}

@MainActor
final class DeadWaveEngine: ObservableObject {
    static let width: CGFloat = 456
    static let height: CGFloat = 382
    private static let hiKey = "LazyLauncher.Arcade.DeadWaveHI"
    private static let saveKey = "LazyLauncher.Arcade.DeadWaveSaveV1"

    @Published var zombies: [ZombieEntity] = []
    @Published var splats: [SplatPixel] = []
    @Published var casings: [ShellCasing] = []
    @Published var smoke: [SmokePuff] = []
    @Published var muzzleRings: [MuzzleRing] = []
    @Published var puddles: [SlimePuddle] = []
    @Published var popTexts: [PopText] = []
    @Published var tracers: [ShotTracer] = []

    @Published var crosshair = CGPoint(x: 320, y: 145)
    @Published var headLock = false
    @Published var recoilBloom: CGFloat = 0
    @Published var hitmarkerTimer: TimeInterval = 0
    @Published var hitmarkerHeadshot = false
    @Published var playerKickOffset = CGPoint.zero
    @Published var shake: CGFloat = 0
    @Published var flashAlpha: Double = 0
    @Published var flashColor: Color = .white
    @Published var slowMoTimer: TimeInterval = 0
    @Published var invulnTimer: TimeInterval = 0

    @Published var kills = 0
    @Published var wave = 1
    @Published var lives = 3
    @Published var streak = 0
    @Published var highScore = UserDefaults.standard.integer(forKey: hiKey)
    @Published var headshots = 0
    @Published var shotsFired = 0
    @Published var isGameOver = false
    @Published var muzzleFlash: TimeInterval = 0
    @Published var animTime: TimeInterval = 0

    var soundEnabled = false
    var isHoldingFire = false
    @Published var aiDronePos = CGPoint(x: 92, y: 84)
    @Published var aiLaserTarget: CGPoint? = nil
    @Published var aiLaserTimer: Double = 0
    private var aiFireCD: Double = 0.8
    private var fireCD: TimeInterval = 0
    private var spawnCD: TimeInterval = 0.25
    private var hitstopTimer: TimeInterval = 0
    private var lastSpawnedBossWave = 0
    private var last = Date()
    private var timer: AnyCancellable?
    private var kd: Any?

    let center = CGPoint(x: width / 2, y: height / 2)

    var heatFactor: Double { min(2.4, Double(shotsFired) / 30.0) }
    var threatPercent: Int { min(240, Int((heatFactor * 42).rounded())) }

    /// Tracer color evolves as your streak grows!
    var tracerColor: Color {
        if streak >= 10 { return Color(red: 1.0, green: 0.24, blue: 0.92) }
        if streak >= 5  { return Color(red: 1.0, green: 0.56, blue: 0.08) }
        return Color(red: 1.0, green: 0.92, blue: 0.25)
    }

    func start() {
        last = Date(); timer?.cancel()
        if zombies.isEmpty && !isGameOver {
            if !restoreState() { reset() }
        }
        registerAIHooks()
        timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect().sink { [weak self] _ in self?.tick() }
        if kd == nil {
            kd = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                guard let self, !AIBridgeController.shared.isTypingInChat else { return e }
                switch e.keyCode {
                case 15: if self.isGameOver { self.reset() }; return nil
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
                return AIBridgeState(updatedAt: Date().timeIntervalSince1970, isOpen: false, game: "Dead Wave", era: "", eraIndex: 0, score: 0, lives: 0, wave: 1, enemies: 0, bossActive: false, statusLine: "", liveGlitch: 0, liveTint: "none")
            }
            return AIBridgeState(updatedAt: Date().timeIntervalSince1970, isOpen: true, game: "Dead Wave",
                                 era: "SUMI-E", eraIndex: 0, score: self.kills, lives: self.lives, wave: self.wave,
                                 enemies: self.zombies.count, bossActive: self.zombies.contains { $0.kind == .boss },
                                 statusLine: "THREAT \(self.threatPercent)%", liveGlitch: b.liveGlitchIntensity, liveTint: b.liveTintName)
        }
        b.onSpawnEnemy = { [weak self] kindStr in
            guard let self else { return }
            if kindStr == "boss" { self.spawnBoss(); return }
            let k: ZombieKind
            switch kindStr {
            case "crawler": k = .crawler
            case "bomber":  k = .bomber
            case "wraith":  k = .wraith
            case "brute":   k = .brute
            case "runner":  k = .runner
            default:        k = .walker
            }
            self.zombies.append(ZombieEntity(x: .random(in: 30...(Self.width - 30)), y: 26, kind: k, hp: k.maxHP))
        }
        b.onDropItem = { [weak self] kindStr in
            guard let self else { return }
            if kindStr == "heal" { self.lives = min(3, self.lives + 1); self.popTexts.append(PopText(x: self.center.x, y: 80, text: "AI +1♥", color: .green)) }
            else if kindStr == "slowmo" || kindStr == "emp" { self.slowMoTimer = 5.0; self.popTexts.append(PopText(x: self.center.x, y: 80, text: "AI SLOW-MO!", color: .cyan)) }
        }
        b.onAIAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case "burst":
                self.aiFireCD = 0
                self.popTexts.append(PopText(x: self.aiDronePos.x, y: max(20, self.aiDronePos.y - 14), text: "AI BURST!", color: .cyan))
            case "rush":
                self.spawnZombie(); self.spawnZombie()
                self.popTexts.append(PopText(x: self.center.x, y: 54, text: "AI RUSH!", color: Color(red: 1.0, green: 0.28, blue: 0.72)))
            case "glitch":
                b.execute(AIBridgeCommand(cmd: "set_glitch", intensity: 0.55, tint: "magenta"))
            default:
                break
            }
        }
    }

    func saveState() {
        guard !isGameOver else {
            UserDefaults.standard.removeObject(forKey: Self.saveKey)
            return
        }
        let s = DeadWaveSaveState(zombies: zombies, kills: kills, wave: wave, lives: lives, headshots: headshots, shotsFired: shotsFired)
        if let data = try? JSONEncoder().encode(s) {
            UserDefaults.standard.set(data, forKey: Self.saveKey)
        }
    }

    func restoreState() -> Bool {
        guard let data = UserDefaults.standard.data(forKey: Self.saveKey),
              let s = try? JSONDecoder().decode(DeadWaveSaveState.self, from: data),
              s.lives > 0 else { return false }
        zombies = s.zombies
        kills = s.kills
        wave = max(1, s.wave)
        lives = min(3, max(1, s.lives))
        headshots = s.headshots
        shotsFired = s.shotsFired
        isGameOver = false
        return true
    }

    func reset() {
        UserDefaults.standard.removeObject(forKey: Self.saveKey)
        zombies.removeAll(); splats.removeAll(); puddles.removeAll()
        casings.removeAll(); smoke.removeAll(); muzzleRings.removeAll()
        popTexts.removeAll(); tracers.removeAll()
        kills = 0; wave = 1; lives = 3; streak = 0; headshots = 0; shotsFired = 0
        slowMoTimer = 0; invulnTimer = 0; hitstopTimer = 0; flashAlpha = 0; shake = 0
        lastSpawnedBossWave = 0; isGameOver = false; spawnCD = 0.25
        for _ in 0..<6 { spawnZombie() }
    }

    func aim(at pt: CGPoint) {
        crosshair = CGPoint(x: min(max(pt.x, 8), Self.width - 8),
                            y: min(max(pt.y, 8), Self.height - 8))
        // Check if hovering directly over a monster's head for LOCK-ON crosshair highlight!
        headLock = zombies.contains { z in
            let sc = depthScale(forY: z.y)
            let hy = z.y - (z.kind == .crawler ? 6 : 14) * sc
            return hypot(crosshair.x - z.x, crosshair.y - hy) < (z.kind == .boss ? 28 : 20 * sc)
        }
    }

    struct HeroPoseSpec {
        let asset: String
        let flipX: Bool
        let muzzleOffset: CGPoint
    }

    /// True 8-directional 2.5D upright perspective poses (feet ALWAYS planted firmly on the floor!)
    /// with pixel-verified shotgun barrel coordinates inside the 102×106 `.scaledToFit()` frame.
    func activeHeroPose() -> HeroPoseSpec {
        let dx = Double(crosshair.x - center.x)
        let dy = Double(crosshair.y - center.y)
        let deg = atan2(dy, dx) * 180.0 / .pi
        var oct = Int((deg / 45.0).rounded()) // -4..+4
        if oct == -4 { oct = 4 }
        switch oct {
        case 0:  return HeroPoseSpec(asset: "dw_survivor",    flipX: false, muzzleOffset: CGPoint(x:  48.86, y: -31.02)) // E   (0°)
        case 1:  return HeroPoseSpec(asset: "dw_survivor_se", flipX: false, muzzleOffset: CGPoint(x:  35.82, y:   1.30)) // SE  (+45°)
        case 2:  return HeroPoseSpec(asset: "dw_survivor_s",  flipX: false, muzzleOffset: CGPoint(x:   1.57, y:   3.71)) // S   (+90°)
        case 3:  return HeroPoseSpec(asset: "dw_survivor_se", flipX: true,  muzzleOffset: CGPoint(x: -35.82, y:   1.30)) // SW  (+135°)
        case 4:  return HeroPoseSpec(asset: "dw_survivor",    flipX: true,  muzzleOffset: CGPoint(x: -48.86, y: -31.02)) // W   (180°)
        case -3: return HeroPoseSpec(asset: "dw_survivor_ne", flipX: true,  muzzleOffset: CGPoint(x: -40.99, y: -50.10)) // NW  (-135°)
        case -2: return HeroPoseSpec(asset: "dw_survivor_n",  flipX: false, muzzleOffset: CGPoint(x:   8.36, y: -53.00)) // N   (-90°)
        case -1: return HeroPoseSpec(asset: "dw_survivor_ne", flipX: false, muzzleOffset: CGPoint(x:  40.99, y: -50.10)) // NE  (-45°)
        default: return HeroPoseSpec(asset: "dw_survivor",    flipX: false, muzzleOffset: CGPoint(x:  48.86, y: -31.02))
        }
    }

    func gunBarrelTip() -> CGPoint {
        let pose = activeHeroPose()
        return CGPoint(
            x: center.x + playerKickOffset.x + pose.muzzleOffset.x,
            y: center.y + playerKickOffset.y + pose.muzzleOffset.y
        )
    }

    func shoot(at pt: CGPoint) {
        guard !isGameOver else { return }
        aim(at: pt)
        shotsFired += 1
        muzzleFlash = 0.11
        recoilBloom = min(14, recoilBloom + 7.5)
        shake = min(8, shake + 1.8)
        ArcadeHubState.shared.bumpTVShake(2.2)

        let ang = atan2(pt.y - center.y, pt.x - center.x)
        // Physical recoil kick opposite firing direction!
        playerKickOffset = CGPoint(x: -CGFloat(cos(ang)) * 7.0, y: -CGFloat(sin(ang)) * 4.5)

        let tip = gunBarrelTip()
        let tc = tracerColor
        tracers.append(ShotTracer(from: tip, to: pt, color: tc))
        tracers.append(ShotTracer(from: tip, to: CGPoint(x: pt.x + .random(in: -14...14), y: pt.y + .random(in: -10...10)), color: tc))
        tracers.append(ShotTracer(from: tip, to: CGPoint(x: pt.x + .random(in: -18...18), y: pt.y + .random(in: -12...12)), color: .orange))

        // Muzzle shock ring + smoke puff + ejected spinning brass casing!
        muzzleRings.append(MuzzleRing(x: tip.x, y: tip.y, color: tc, maxR: 26))
        if smoke.count < 36 {
            smoke.append(SmokePuff(x: tip.x, y: tip.y, vx: .random(in: -16...16), vy: .random(in: -34 ... -16), size: .random(in: 5...9)))
        }
        if casings.count < 24 {
            let side: CGFloat = cos(ang) >= 0 ? -1 : 1
            casings.append(ShellCasing(
                x: center.x + side * 6, y: center.y - 6,
                vx: side * .random(in: 45...95), vy: .random(in: -135 ... -85),
                rot: .random(in: 0...(.pi * 2)), vrot: Double(side) * .random(in: 10...18),
                floorY: center.y + .random(in: 24...44)
            ))
        }

        // Wave progression + Boss every 5th wave!
        let computedWave = 1 + shotsFired / 18
        if computedWave > wave {
            wave = computedWave
            popTexts.append(PopText(x: center.x, y: 66, text: "WAVE \(wave)!", color: .orange))
            if wave % 5 == 0 && lastSpawnedBossWave != wave {
                lastSpawnedBossWave = wave
                spawnBoss()
            }
        }

        // Find best target hit
        var hitIndex: Int?
        var bestDist: CGFloat = 44
        var isHeadshot = false

        for i in zombies.indices {
            let z = zombies[i]
            let scale = depthScale(forY: z.y)
            let headY = z.y - (z.kind == .crawler ? 6 : 14) * scale
            let bodyY = z.y + 4 * scale
            let headR = (z.kind == .boss ? 28 : 22 * scale)
            let bodyR = (z.kind == .boss ? 48 : 34 * scale)
            let hd = hypot(pt.x - z.x, pt.y - headY)
            let bd = hypot(pt.x - z.x, pt.y - bodyY)
            if hd < headR && hd < bestDist {
                bestDist = hd; hitIndex = i; isHeadshot = true
            } else if bd < bodyR && bd < bestDist {
                bestDist = bd; hitIndex = i; isHeadshot = false
            }
        }

        if let idx = hitIndex {
            hitmarkerTimer = 0.16
            hitmarkerHeadshot = isHeadshot
            let dmg = isHeadshot ? 2 : 1
            zombies[idx].hp -= dmg
            zombies[idx].hitFlash = 0.12

            // Directional ink splatter spraying BEHIND the monster along bullet angle!
            let dirColor = isHeadshot ? Color(red: 1.0, green: 0.18, blue: 0.14) : zombies[idx].kind.splatColor
            spawnDirectionalSplat(at: CGPoint(x: zombies[idx].x, y: zombies[idx].y), angle: Double(ang), color: dirColor, count: isHeadshot ? 22 : 11)

            if zombies[idx].hp <= 0 {
                let dead = zombies.remove(at: idx)
                killMonster(dead, isHeadshot: isHeadshot, shotAngle: Double(ang))
            } else {
                // Knockback
                zombies[idx].x += CGFloat(cos(ang)) * 12
                zombies[idx].y += CGFloat(sin(ang)) * 12
                if isHeadshot {
                    triggerFlash(Color(red: 1.0, green: 0.85, blue: 0.25), alpha: 0.18)
                }
                if soundEnabled { NSSound(named: .init("Pop"))?.play() }
            }
        } else {
            // Floor ricochet sparks
            streak = 0
            spawnSplat(at: pt, color: .yellow, count: 5)
            if soundEnabled { NSSound(named: .init("Tink"))?.play() }
        }
    }

    private func killMonster(_ dead: ZombieEntity, isHeadshot: Bool, shotAngle: Double) {
        kills += 1
        streak += 1
        puddles.append(SlimePuddle(x: dead.x, y: dead.y + 18, rx: isHeadshot ? 18 : 13, ry: 6, color: dead.kind.splatColor))
        if puddles.count > 22 { puddles.removeFirst() }

        if dead.kind == .bomber {
            // CHAIN EXPLOSION! Blast nearby zombies!
            muzzleRings.append(MuzzleRing(x: dead.x, y: dead.y, color: .orange, maxR: 112, dur: 0.36))
            spawnSplat(at: CGPoint(x: dead.x, y: dead.y), color: .orange, count: 28)
            triggerFlash(.orange, alpha: 0.42)
            shake = 7.5
            hitstopTimer = 0.032
            popTexts.append(PopText(x: dead.x, y: dead.y - 24, text: "BOOM!", color: .orange))
            var killedChain = 0
            for j in (0..<zombies.count).reversed() {
                if hypot(zombies[j].x - dead.x, zombies[j].y - dead.y) < 105 {
                    let neighbor = zombies.remove(at: j)
                    kills += 1; killedChain += 1
                    spawnSplat(at: CGPoint(x: neighbor.x, y: neighbor.y), color: neighbor.kind.splatColor, count: 14)
                }
            }
            if killedChain > 0 {
                popTexts.append(PopText(x: dead.x, y: dead.y - 40, text: "+\(killedChain) CHAIN!", color: .yellow))
            }
        } else if dead.kind == .wraith {
            // Killing a Wraith triggers cinematic SLOW-MO!
            slowMoTimer = 4.5
            muzzleRings.append(MuzzleRing(x: dead.x, y: dead.y, color: .cyan, maxR: 140, dur: 0.44))
            triggerFlash(.cyan, alpha: 0.28)
            popTexts.append(PopText(x: dead.x, y: dead.y - 22, text: "SLOW-MO!", color: .cyan))
        } else if dead.kind == .boss {
            hitstopTimer = 0.055
            triggerFlash(.red, alpha: 0.50)
            shake = 9.0
            lives = min(3, lives + 1)
            muzzleRings.append(MuzzleRing(x: dead.x, y: dead.y, color: .red, maxR: 160, dur: 0.48))
            popTexts.append(PopText(x: center.x, y: 90, text: "BOSS SLAIN! +1♥", color: .yellow))
        }

        if isHeadshot {
            headshots += 1
            hitstopTimer = max(hitstopTimer, 0.028)
            triggerFlash(Color(red: 1.0, green: 0.88, blue: 0.22), alpha: 0.22)
            shake = min(9, shake + 3.5)
            ArcadeHubState.shared.bumpTVShake(4.2)
            popTexts.append(PopText(x: dead.x, y: dead.y - 26, text: "HEADSHOT!", color: Color(red: 1.0, green: 0.90, blue: 0.24)))
            if soundEnabled { NSSound(named: .init("Glass"))?.play() }
        } else if dead.kind != .bomber && dead.kind != .wraith && dead.kind != .boss {
            popTexts.append(PopText(x: dead.x, y: dead.y - 20, text: "+\(dead.kind.points)", color: .white))
            if soundEnabled { NSSound(named: .init("Pop"))?.play() }
        }

        if kills % 20 == 0 && lives < 3 {
            lives += 1
            popTexts.append(PopText(x: center.x, y: center.y - 38, text: "+1 HEART!", color: .green))
        }
        if kills > highScore {
            highScore = kills
            UserDefaults.standard.set(highScore, forKey: Self.hiKey)
        }
    }

    private func triggerFlash(_ color: Color, alpha: Double) {
        flashColor = color
        flashAlpha = max(flashAlpha, alpha)
    }

    func depthScale(forY y: CGFloat) -> CGFloat {
        0.74 + (y / Self.height) * 0.44
    }

    private func spawnSplat(at pt: CGPoint, color: Color, count: Int) {
        for _ in 0..<count {
            let ang = Double.random(in: 0...(2 * .pi))
            let spd = CGFloat.random(in: 48...195)
            splats.append(SplatPixel(x: pt.x, y: pt.y, vx: CGFloat(cos(ang)) * spd, vy: CGFloat(sin(ang)) * spd,
                                     size: .random(in: 2.4...5.2), color: color))
        }
    }

    private func spawnDirectionalSplat(at pt: CGPoint, angle: Double, color: Color, count: Int) {
        for _ in 0..<count {
            let spread = angle + Double.random(in: -0.58...0.58)
            let spd = CGFloat.random(in: 85...260)
            splats.append(SplatPixel(x: pt.x, y: pt.y, vx: CGFloat(cos(spread)) * spd, vy: CGFloat(sin(spread)) * spd,
                                     size: .random(in: 2.6...5.8), color: color, life: 0.52))
        }
    }

    private func spawnBoss() {
        zombies.append(ZombieEntity(x: Self.width / 2, y: 26, kind: .boss, hp: ZombieKind.boss.maxHP))
        popTexts.append(PopText(x: Self.width / 2, y: 84, text: "GIGA-BRUTE!", color: .red))
        triggerFlash(.red, alpha: 0.35)
    }

    private func spawnZombie() {
        let edge = Int.random(in: 0..<4)
        let x: CGFloat, y: CGFloat
        switch edge {
        case 0: x = .random(in: 24...(Self.width - 24)); y = 26
        case 1: x = .random(in: 24...(Self.width - 24)); y = Self.height + 8
        case 2: x = -14; y = .random(in: 36...(Self.height - 20))
        default: x = Self.width + 14; y = .random(in: 36...(Self.height - 20))
        }
        let roll = Double.random(in: 0...1)
        let kind: ZombieKind
        if roll < 0.24 { kind = .walker }
        else if roll < 0.42 { kind = .runner }
        else if roll < 0.58 { kind = .crawler }
        else if roll < 0.72 { kind = .brute }
        else if roll < 0.87 { kind = .bomber }
        else { kind = .wraith }
        zombies.append(ZombieEntity(x: x, y: y, kind: kind, hp: kind.maxHP))
    }

    private func tick() {
        let now = Date()
        let dt = min(now.timeIntervalSince(last), 0.04)
        last = now
        if AIBridgeController.shared.isPaused { return }
        if AIBridgeController.shared.isGodMode && isGameOver { isGameOver = false; lives = max(lives, 3) }
        animTime += dt
        let dtF = CGFloat(dt)

        if hitstopTimer > 0 { hitstopTimer = max(0, hitstopTimer - dt); return }

        if muzzleFlash > 0 { muzzleFlash = max(0, muzzleFlash - dt) }
        if hitmarkerTimer > 0 { hitmarkerTimer = max(0, hitmarkerTimer - dt) }
        if flashAlpha > 0 { flashAlpha = max(0, flashAlpha - dt * 3.6) }
        if invulnTimer > 0 { invulnTimer = max(0, invulnTimer - dt) }
        if slowMoTimer > 0 { slowMoTimer = max(0, slowMoTimer - dt) }
        shake = max(0, shake - dtF * 28)
        recoilBloom = max(0, recoilBloom - dtF * 34)
        playerKickOffset.x *= 0.78
        playerKickOffset.y *= 0.78

        let bridge = AIBridgeController.shared
        let tune = bridge.tuning

        fireCD = max(0, fireCD - dt)
        if isHoldingFire && fireCD <= 0 && !isGameOver {
            shoot(at: crosshair)
            fireCD = max(0.03, 0.09 * tune.fireCooldownScale)
        }

        splats = splats.compactMap {
            var s = $0; s.age += dt; s.x += s.vx * dtF; s.y += s.vy * dtF
            s.vx *= 0.90; s.vy *= 0.90
            return s.age < s.life ? s : nil
        }
        casings = casings.compactMap {
            var c = $0; c.age += dt; c.x += c.vx * dtF; c.y += c.vy * dtF
            c.vy += 420 * dtF; c.rot += c.vrot * dt
            if c.y >= c.floorY && !c.bounced {
                c.y = c.floorY; c.vy *= -0.38; c.vx *= 0.65; c.vrot *= 0.5; c.bounced = true
            }
            return c.age < 0.85 ? c : nil
        }
        smoke = smoke.compactMap {
            var p = $0; p.age += dt; p.x += p.vx * dtF; p.y += p.vy * dtF; p.size += 16 * dtF
            return p.age < p.life ? p : nil
        }
        muzzleRings = muzzleRings.compactMap { var r = $0; r.age += dt; return r.age < r.dur ? r : nil }
        puddles = puddles.compactMap { var p = $0; p.age += dt; return p.age < 10.0 ? p : nil }
        popTexts = popTexts.compactMap { var p = $0; p.age += dt; p.y -= 24 * dtF; return p.age < 0.74 ? p : nil }
        tracers = tracers.compactMap { var t = $0; t.age += dt; return t.age < 0.11 ? t : nil }

        guard !isGameOver else { return }

        let maxZombies = max(2, min(32, 8 + Int(heatFactor * 4) + tune.maxEnemiesBonus))
        spawnCD -= dt
        if spawnCD <= 0 && zombies.count < maxZombies {
            spawnZombie()
            spawnCD = max(0.28, (1.42 - heatFactor * 0.25) / max(0.3, tune.spawnRateScale))
        }

        // Hybrid 60 FPS AI Rival Drone in MCP PLAY mode
        if aiLaserTimer > 0 { aiLaserTimer = max(0, aiLaserTimer - dt) }
        if bridge.isPlayMode {
            let orbitSpeed = (bridge.aiOpponent.strategy == .aggressive ? 1.55 : (bridge.aiOpponent.strategy == .chaotic ? 2.15 : 1.05))
            let radX: CGFloat = 152
            let radY: CGFloat = 104
            aiDronePos = CGPoint(
                x: center.x + CGFloat(cos(animTime * orbitSpeed)) * radX,
                y: center.y - 24 + CGFloat(sin(animTime * orbitSpeed * 1.4)) * radY
            )
            aiFireCD -= dt
            let baseCD: Double = {
                switch bridge.aiOpponent.strategy {
                case .aggressive: return 0.62
                case .chaotic:    return 0.50
                case .defensive:  return 1.05
                case .balanced:   return 0.80
                }
            }()
            if aiFireCD <= 0, let targetIdx = zombies.indices.min(by: {
                hypot(zombies[$0].x - aiDronePos.x, zombies[$0].y - aiDronePos.y) <
                hypot(zombies[$1].x - aiDronePos.x, zombies[$1].y - aiDronePos.y)
            }) {
                let targetPos = CGPoint(x: zombies[targetIdx].x, y: zombies[targetIdx].y)
                aiLaserTarget = targetPos
                aiLaserTimer = 0.16
                let dmg = bridge.aiOpponent.difficulty >= 0.72 ? 2 : 1
                zombies[targetIdx].hp -= dmg
                zombies[targetIdx].hitFlash = 0.14
                if zombies[targetIdx].hp <= 0 {
                    let pts = max(10, zombies[targetIdx].kind.maxHP * 15)
                    bridge.recordAIScore(pts)
                    spawnSplat(at: targetPos, color: .cyan, count: 10)
                    popTexts.append(PopText(x: targetPos.x, y: targetPos.y - 10, text: "AI +\(pts)", color: .cyan))
                    zombies.remove(at: targetIdx)
                }
                aiFireCD = max(0.24, baseCD / max(0.35, bridge.aiOpponent.difficulty))
            }
        }

        let slowFactor: CGFloat = slowMoTimer > 0 ? 0.38 : 1.0
        let speedScale = (1.0 + CGFloat(heatFactor * 0.12)) * slowFactor * CGFloat(tune.enemySpeedScale)
        var surviving: [ZombieEntity] = []
        for var z in zombies {
            if z.hitFlash > 0 { z.hitFlash = max(0, z.hitFlash - dt) }
            let dx = center.x - z.x, dy = center.y - z.y
            let d = max(hypot(dx, dy), 1)
            var moveX = (dx / d) * z.kind.baseSpeed * speedScale * dtF
            var moveY = (dy / d) * z.kind.baseSpeed * speedScale * dtF
            // Unique movement per monster type!
            if z.kind == .crawler || z.kind == .wraith {
                let perpX = -dy / d, perpY = dx / d
                let amp: CGFloat = z.kind == .crawler ? 24 : 18
                let sway = CGFloat(sin(animTime * (z.kind == .crawler ? 7.0 : 3.2) + z.phase)) * amp * dtF * slowFactor
                moveX += perpX * sway; moveY += perpY * sway
            }
            z.x += moveX; z.y += moveY
            if d < 24 {
                if invulnTimer <= 0 {
                    invulnTimer = 1.25
                    triggerFlash(.red, alpha: 0.48)
                    shake = 7.0
                    spawnSplat(at: center, color: .red, count: 18)
                    if soundEnabled { NSSound(named: .init("Basso"))?.play() }
                    if !AIBridgeController.shared.isGodMode {
                        lives -= 1; streak = 0
                        if lives <= 0 { isGameOver = true }
                    }
                }
            } else {
                surviving.append(z)
            }
        }
        zombies = surviving.sorted { $0.y < $1.y }
    }
}

struct DeadWaveArcadeView: View {
    @StateObject private var game = DeadWaveEngine()
    @Binding var active: Bool
    @Binding var soundEnabled: Bool

    var body: some View {
        VStack(spacing: 4) {
            hudBar
            arenaView
            arcadeHint("CLICK/HOLD • 6 MONSTERS • BOMBER & WRAITH FX") { game.reset() }
        }
        .onAppear { game.soundEnabled = soundEnabled; if active { game.start() } }
        .onDisappear { game.stop() }
        .onChange(of: active) { _, on in if on { game.start() } else { game.stop() } }
        .onChange(of: soundEnabled) { _, s in game.soundEnabled = s }
    }

    private var hudBar: some View {
        HStack {
            Text("W\(game.wave)  \(game.threatPercent)%").foregroundColor(game.threatPercent >= 150 ? .red : .orange)
            Spacer()
            if game.slowMoTimer > 0 {
                Text("SLOW-MO").foregroundColor(.cyan)
            } else if game.streak >= 5 {
                Text("STREAK \(game.streak)").foregroundColor(.yellow)
            } else {
                Text("KILLS \(game.kills)").foregroundColor(Color(red: 0.30, green: 1.0, blue: 0.34))
            }
            Spacer()
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { i in
                    Image(systemName: "heart.fill")
                        .font(.system(size: 10))
                        .foregroundColor(i < game.lives ? Color(red: 1.0, green: 0.24, blue: 0.28) : Color.white.opacity(0.18))
                }
            }
        }
        .font(.system(size: 10.8, weight: .bold, design: .monospaced))
        .padding(.horizontal, 8)
    }

    private var arenaView: some View {
        let sx = game.shake > 0 ? CGFloat.random(in: -game.shake...game.shake) : 0
        let sy = game.shake > 0 ? CGFloat.random(in: -game.shake...game.shake) : 0

        return ZStack {
            // Arena base + perspective grid + puddles
            Canvas { ctx, size in
                var c = ctx; c.translateBy(x: sx, y: sy)
                c.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
                drawPerspectiveFloor(ctx: c, size: size)
                drawPuddles(ctx: c)
                drawSmokeAndCasings(ctx: c)
            }
            .frame(width: DeadWaveEngine.width, height: DeadWaveEngine.height)
            .allowsHitTesting(false)

            // Back monsters
            ForEach(game.zombies.filter { $0.y <= DeadWaveEngine.height / 2 }) { z in zombieSpriteView(z) }

            // Protagonist survivor: 8-directional 2.5D upright poses (feet ALWAYS planted on ground!)
            let showHero = game.invulnTimer <= 0 || Int(game.animTime * 20) % 2 == 0
            if showHero {
                let pose = game.activeHeroPose()
                LiveSpriteImage(name: pose.asset, interpolation: .high)
                    .scaledToFit()
                    .frame(width: 102, height: 106)
                    .scaleEffect(x: pose.flipX ? -1 : 1, y: 1)
                    .shadow(color: Color(red: 0.92, green: 0.16, blue: 0.56).opacity(0.35), radius: 8)
                    .position(x: game.center.x + game.playerKickOffset.x + sx,
                              y: game.center.y + game.playerKickOffset.y + sy)
                    .allowsHitTesting(false)
            }

            // Directional shot cone, tracers, muzzle rings rendered IN FRONT of hero so South (+90°) shots are never hidden behind skirt!
            Canvas { ctx, _ in
                var c = ctx; c.translateBy(x: sx, y: sy)
                drawShotBlast(ctx: c)
            }
            .frame(width: DeadWaveEngine.width, height: DeadWaveEngine.height)
            .allowsHitTesting(false)

            // Front monsters
            ForEach(game.zombies.filter { $0.y > DeadWaveEngine.height / 2 }) { z in zombieSpriteView(z) }

            // Foreground splatter + dynamic reactive crosshair + hitmarker X
            Canvas { ctx, _ in
                for s in game.splats {
                    let a = max(0, 1.0 - s.age / s.life)
                    ctx.fill(Path(CGRect(x: s.x - s.size / 2, y: s.y - s.size / 2, width: s.size, height: s.size)),
                             with: .color(s.color.opacity(a)))
                }
                drawCrosshairAndHitmarker(ctx: ctx, pt: game.crosshair)
            }
            .frame(width: DeadWaveEngine.width, height: DeadWaveEngine.height)
            .allowsHitTesting(false)

            // Slow-Mo cyan aura
            if game.slowMoTimer > 0 {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.cyan.opacity(0.45), lineWidth: 4)
                    .allowsHitTesting(false)
            }

            // Flash-light burst
            if game.flashAlpha > 0.01 {
                game.flashColor.opacity(game.flashAlpha).allowsHitTesting(false)
            }

            // Low-HP crimson pulse
            if game.lives == 1 && !game.isGameOver {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.red.opacity(0.28 + 0.28 * abs(sin(game.animTime * 6.0))), lineWidth: 4)
                    .allowsHitTesting(false)
            }

            // Interactive mouse area
            Color.clear
                .frame(width: DeadWaveEngine.width, height: DeadWaveEngine.height)
                .contentShape(Rectangle())
                .onContinuousHover { if case .active(let pt) = $0 { game.aim(at: pt) } }
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { v in game.aim(at: v.location); game.isHoldingFire = true }
                    .onEnded { v in game.isHoldingFire = false; game.shoot(at: v.location) })

            ForEach(game.popTexts) { pop in
                Text(pop.text)
                    .font(.system(size: (pop.text == "HEADSHOT!" || pop.text == "BOOM!") ? 12 : 10, weight: .black, design: .monospaced))
                    .foregroundColor(pop.color)
                    .shadow(color: .black, radius: 2)
                    .opacity(max(0, 1.0 - pop.age / 0.74))
                    .position(x: pop.x, y: pop.y)
                    .allowsHitTesting(false)
            }

            if game.isGameOver {
                VStack(spacing: 8) {
                    Text("OVERRUN").font(.system(size: 24, weight: .black, design: .monospaced)).foregroundColor(.red)
                    Text("KILLS \(game.kills)  •  HEADSHOTS \(game.headshots)").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundColor(.white)
                    Button { game.reset() } label: {
                        Text("PLAY AGAIN")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(.black)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Color.green).cornerRadius(6)
                    }.buttonStyle(.plain)
                }
                .padding(18)
                .background(Color.black.opacity(0.86))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.red.opacity(0.55), lineWidth: 1))
                .cornerRadius(12)
            }
        }
    }

    private func zombieSpriteView(_ z: ZombieEntity) -> some View {
        let scale = game.depthScale(forY: z.y)
        let sz = z.kind.spriteSize * scale
        let facingLeft = z.x > DeadWaveEngine.width / 2
        let wobble = sin(game.animTime * (z.kind == .wraith ? 3.5 : 6.5) + z.phase) * (z.kind == .wraith ? 5.0 : 3.5)
        let floatY: CGFloat = z.kind == .wraith ? CGFloat(sin(game.animTime * 4.0 + z.phase)) * 5 : 0
        return ZStack {
            Image(z.kind.assetName)
                .interpolation(.high)
                .resizable()
                .scaledToFit()
                .frame(width: sz, height: sz)
                .scaleEffect(x: facingLeft ? -1 : 1, y: 1)
                .rotationEffect(.degrees(wobble))
                .opacity(z.kind == .wraith ? 0.90 : 1.0)
                .brightness(z.hitFlash > 0 ? 0.65 : 0)
                .shadow(color: z.kind.splatColor.opacity(z.kind == .bomber ? 0.65 : 0.34), radius: z.kind == .bomber ? 10 : 6)

            if z.kind == .boss {
                let bw: CGFloat = 68
                let ratio = CGFloat(max(0, z.hp)) / CGFloat(ZombieKind.boss.maxHP)
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.black.opacity(0.75)).frame(width: bw, height: 6)
                    Rectangle().fill(Color.red).frame(width: bw * ratio, height: 6)
                }
                .offset(y: -sz * 0.56)
            }
        }
        .position(x: z.x, y: z.y + floatY)
        .allowsHitTesting(false)
    }

    private func drawPerspectiveFloor(ctx: GraphicsContext, size: CGSize) {
        for i in 0...10 {
            let t = CGFloat(i) / 10.0
            let y = 26 + pow(t, 1.35) * (size.height - 26)
            var line = Path(); line.move(to: CGPoint(x: 0, y: y)); line.addLine(to: CGPoint(x: size.width, y: y))
            ctx.stroke(line, with: .color(.white.opacity(0.05 + Double(t) * 0.06)), lineWidth: 0.8)
        }
        let vx = size.width / 2
        for i in -6...6 {
            var line = Path()
            line.move(to: CGPoint(x: vx + CGFloat(i) * 14, y: 26))
            line.addLine(to: CGPoint(x: vx + CGFloat(i) * 48, y: size.height))
            ctx.stroke(line, with: .color(.white.opacity(0.08)), lineWidth: 0.8)
        }
    }

    private func drawPuddles(ctx: GraphicsContext) {
        for p in game.puddles {
            let a = max(0, 1.0 - p.age / 10.0) * 0.55
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - p.rx, y: p.y - p.ry, width: p.rx * 2, height: p.ry * 2)),
                     with: .color(p.color.opacity(a)))
        }
    }

    private func drawSmokeAndCasings(ctx: GraphicsContext) {
        for s in game.smoke {
            let a = max(0, 1.0 - s.age / s.life) * 0.32
            ctx.fill(Path(ellipseIn: CGRect(x: s.x - s.size / 2, y: s.y - s.size / 2, width: s.size, height: s.size)),
                     with: .color(Color(white: 0.78).opacity(a)))
        }
        for c in game.casings {
            let a = max(0, 1.0 - c.age / 0.85)
            var cc = ctx
            cc.translateBy(x: c.x, y: c.y)
            cc.rotate(by: .radians(c.rot))
            cc.fill(Path(CGRect(x: -2.8, y: -1.4, width: 5.6, height: 2.8)),
                    with: .color(Color(red: 1.0, green: 0.82, blue: 0.24).opacity(a)))
        }
    }

    private func drawShotBlast(ctx: GraphicsContext) {
        for r in game.muzzleRings {
            let t = CGFloat(r.age / r.dur)
            let rad = 4 + t * r.maxR
            ctx.stroke(Path(ellipseIn: CGRect(x: r.x - rad, y: r.y - rad, width: rad * 2, height: rad * 2)),
                       with: .color(r.color.opacity(Double(1 - t) * 0.82)), lineWidth: 2.6 * (1 - t) + 0.5)
        }
        for (ti, t) in game.tracers.enumerated() {
            let a = max(0, 1.0 - t.age / 0.11)
            let baseAng = atan2(t.to.y - t.from.y, t.to.x - t.from.x)
            let bridge = AIBridgeController.shared
            for k in -2...2 {
                let spread = baseAng + Double(k) * 0.085
                let len = hypot(t.to.x - t.from.x, t.to.y - t.from.y) * (k == 0 ? 1.0 : 0.45)
                let end = CGPoint(x: t.from.x + CGFloat(cos(spread)) * len, y: t.from.y + CGFloat(sin(spread)) * len)
                var p = Path(); p.move(to: t.from); p.addLine(to: end)
                let baseCol: Color = k == 0 ? t.color : Color(red: 1.0, green: 0.48, blue: 0.08)
                let col = bridge.resolvedColor(named: bridge.tuning.laserColor, time: game.animTime, phase: Double(ti + k) * 0.14, fallback: baseCol)
                let lw = (k == 0 ? 3.2 : 1.9) * CGFloat(bridge.tuning.boltSizeScale)
                ctx.stroke(p, with: .color(col.opacity(a)), style: StrokeStyle(lineWidth: lw, lineCap: .round))
            }
        }
        if AIBridgeController.shared.isPlayMode {
            let d = game.aiDronePos
            let cyan = Color(red: 0.18, green: 0.90, blue: 1.0)
            if game.aiLaserTimer > 0, let tgt = game.aiLaserTarget {
                var lp = Path(); lp.move(to: d); lp.addLine(to: tgt)
                ctx.stroke(lp, with: .color(cyan.opacity(0.45)), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                ctx.stroke(lp, with: .color(.white.opacity(0.95)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            }
            ctx.fill(Path(ellipseIn: CGRect(x: d.x - 10, y: d.y - 10, width: 20, height: 20)), with: .color(cyan.opacity(0.24)))
            ctx.stroke(Path(ellipseIn: CGRect(x: d.x - 7, y: d.y - 7, width: 14, height: 14)), with: .color(cyan), lineWidth: 1.8)
            ctx.fill(Path(ellipseIn: CGRect(x: d.x - 2.5, y: d.y - 2.5, width: 5, height: 5)), with: .color(.white))
            ctx.draw(Text("AI").font(.system(size: 7.5, weight: .black, design: .monospaced)).foregroundColor(cyan),
                     at: CGPoint(x: d.x, y: d.y - 13))
        }
        if game.muzzleFlash > 0 {
            let tip = game.gunBarrelTip()
            let ang = atan2(game.crosshair.y - tip.y, game.crosshair.x - tip.x)
            var fc = ctx
            fc.translateBy(x: tip.x, y: tip.y)
            fc.rotate(by: .radians(ang))
            var cone = Path()
            cone.move(to: .zero)
            cone.addLine(to: CGPoint(x: 24, y: -11))
            cone.addLine(to: CGPoint(x: 28, y: 0))
            cone.addLine(to: CGPoint(x: 24, y: 11))
            cone.closeSubpath()
            fc.fill(cone, with: .color(Color(red: 1.0, green: 0.52, blue: 0.08).opacity(0.85)))
            fc.fill(Path(ellipseIn: CGRect(x: -6, y: -6, width: 18, height: 12)), with: .color(.white))
        }
    }

    private func drawCrosshairAndHitmarker(ctx: GraphicsContext, pt: CGPoint) {
        let r: CGFloat = 9 + game.recoilBloom
        let mainCol: Color = game.headLock ? Color(red: 1.0, green: 0.24, blue: 0.28) : .white
        ctx.stroke(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)),
                   with: .color(mainCol.opacity(0.95)), lineWidth: game.headLock ? 2.0 : 1.4)
        var h = Path()
        h.move(to: CGPoint(x: pt.x - r - 4, y: pt.y)); h.addLine(to: CGPoint(x: pt.x - 3 - game.recoilBloom * 0.4, y: pt.y))
        h.move(to: CGPoint(x: pt.x + 3 + game.recoilBloom * 0.4, y: pt.y)); h.addLine(to: CGPoint(x: pt.x + r + 4, y: pt.y))
        h.move(to: CGPoint(x: pt.x, y: pt.y - r - 4)); h.addLine(to: CGPoint(x: pt.x, y: pt.y - 3 - game.recoilBloom * 0.4))
        h.move(to: CGPoint(x: pt.x, y: pt.y + 3 + game.recoilBloom * 0.4)); h.addLine(to: CGPoint(x: pt.x, y: pt.y + r + 4))
        ctx.stroke(h, with: .color(mainCol), lineWidth: 1.3)
        ctx.fill(Path(ellipseIn: CGRect(x: pt.x - 1.6, y: pt.y - 1.6, width: 3.2, height: 3.2)),
                 with: .color(game.headLock ? .yellow : .red))

        // Crisp Call-of-Duty style X Hitmarker on hit!
        if game.hitmarkerTimer > 0 {
            let a = min(1.0, game.hitmarkerTimer / 0.16)
            let hc: Color = game.hitmarkerHeadshot ? Color(red: 1.0, green: 0.88, blue: 0.18) : .white
            let d1: CGFloat = game.hitmarkerHeadshot ? 5 : 4
            let d2: CGFloat = game.hitmarkerHeadshot ? 13 : 10
            var xPath = Path()
            for (sx, sy) in [(-1,-1),(1,-1),(-1,1),(1,1)] as [(CGFloat, CGFloat)] {
                xPath.move(to: CGPoint(x: pt.x + sx * d1, y: pt.y + sy * d1))
                xPath.addLine(to: CGPoint(x: pt.x + sx * d2, y: pt.y + sy * d2))
            }
            ctx.stroke(xPath, with: .color(hc.opacity(a)), style: StrokeStyle(lineWidth: game.hitmarkerHeadshot ? 2.4 : 1.7, lineCap: .round))
        }
    }
}
