import AppKit
import Combine
import SwiftUI

struct DoomEnemy: Codable {
    var id = UUID()
    var x: Double
    var y: Double
    var hp: Int
    var alive: Bool = true
    var hitFlash: Double = 0
    var attackCD: Double = 1.2
    var speed: Double
    var kind: Int // 0 = Imp, 1 = Cyber-Fiend
}

struct DoomPickup: Codable {
    var x: Double
    var y: Double
    var kind: Int // 0 = medkit, 1 = ammo
    var active: Bool = true
}

struct DoomSaveState: Codable {
    var level: Int
    var health: Int
    var ammo: Int
    var armor: Int
    var kills: Int
    var posX: Double
    var posY: Double
    var dirX: Double
    var dirY: Double
    var planeX: Double
    var planeY: Double
    var enemies: [DoomEnemy]
    var pickups: [DoomPickup]
}

@MainActor
final class DoomEngine: ObservableObject {
    static let viewW: CGFloat = 456
    static let viewH: CGFloat = 334
    static let bufW = 280
    static let bufH = 196
    static let texSize = 32

    @Published var frameImage: CGImage?
    @Published var health = 100
    @Published var ammo = 24
    @Published var armor = 50
    @Published var kills = 0
    @Published var totalEnemies = 0
    @Published var level = 1
    @Published var isGameOver = false
    @Published var isVictory = false
    @Published var muzzleFlash: Double = 0
    @Published var damageFlash: Double = 0
    @Published var recoil: Double = 0
    @Published var walkBob: Double = 0
    @Published var crosshair = CGPoint(x: 228, y: 167)
    @Published var isAdvancing = false
    var isHoldingFire = false
    var waypointIdx = 0
    private var waypoints: [(x: Double, y: Double, lx: Double, ly: Double)] = []

    static let saveKey = "LazyLauncher.Arcade.DoomSaveV1"
    static let levelNames = ["E1M1 HANGAR", "E1M2 REACTOR", "E1M3 HELL GATE"]

    var soundEnabled = true
    var enablePersistence = true

    // Player camera state
    var posX = 2.5
    var posY = 2.5
    var dirX = 1.0
    var dirY = 0.0
    var planeX = 0.0
    var planeY = 0.66

    var enemies: [DoomEnemy] = []
    var pickups: [DoomPickup] = []
    var map: [[Int]] = []

    private var textures: [[UInt32]] = []
    private var enemySprites: [[UInt32]] = []
    private var pickupSprites: [[UInt32]] = []
    private var pixels: [UInt32] = Array(repeating: 0xFF000000, count: bufW * bufH)
    private var zBuffer: [Double] = Array(repeating: 1e9, count: bufW)

    private var keys = Set<UInt16>()
    private var kd: Any?, ku: Any?
    private var timer: AnyCancellable?
    private var lastTick = Date()
    private var fireCD: Double = 0

    init(autoStartRender: Bool = true, enablePersistence: Bool = true) {
        self.enablePersistence = enablePersistence
        buildProceduralTextures()
        buildProceduralSprites()
        if enablePersistence, restoreState() {
            if autoStartRender { renderFrame() }
        } else {
            loadLevel(1)
            if autoStartRender { renderFrame() }
        }
    }

    func start() {
        lastTick = Date()
        timer?.cancel()
        timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect().sink { [weak self] _ in
            self?.tick()
        }
        if kd == nil {
            kd = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                guard let self, !AIBridgeController.shared.isTypingInChat else { return e }
                self.keys.insert(e.keyCode)
                switch e.keyCode {
                case 49: self.shoot(); return nil
                case 15: if self.isGameOver || self.isVictory { self.resetLevel() }; return nil
                case 53: ArcadeWindowController.shared.hide(); return nil
                case 123, 124, 125, 126, 13, 0, 1, 2: return nil
                default: return e
                }
            }
        }
        if ku == nil {
            ku = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { [weak self] e in
                guard !AIBridgeController.shared.isTypingInChat else { return e }
                self?.keys.remove(e.keyCode)
                return e
            }
        }
    }

    func stop() {
        saveState()
        timer?.cancel()
        timer = nil
        keys.removeAll()
        if let kd { NSEvent.removeMonitor(kd); self.kd = nil }
        if let ku { NSEvent.removeMonitor(ku); self.ku = nil }
    }

    func saveState() {
        guard enablePersistence, !isGameOver else { return }
        let s = DoomSaveState(
            level: level, health: health, ammo: ammo, armor: armor, kills: kills,
            posX: posX, posY: posY, dirX: dirX, dirY: dirY, planeX: planeX, planeY: planeY,
            enemies: enemies, pickups: pickups
        )
        if let data = try? JSONEncoder().encode(s) {
            UserDefaults.standard.set(data, forKey: Self.saveKey)
        }
    }

    func restoreState() -> Bool {
        guard let data = UserDefaults.standard.data(forKey: Self.saveKey),
              let s = try? JSONDecoder().decode(DoomSaveState.self, from: data) else {
            return false
        }
        level = max(1, min(3, s.level))
        map = Self.mapForLevel(level)
        health = s.health
        ammo = s.ammo
        armor = s.armor
        kills = s.kills
        posX = s.posX
        posY = s.posY
        dirX = s.dirX
        dirY = s.dirY
        planeX = s.planeX
        planeY = s.planeY
        enemies = s.enemies
        pickups = s.pickups
        totalEnemies = enemies.count
        isGameOver = health <= 0
        isVictory = kills >= totalEnemies && totalEnemies > 0
        return true
    }

    func clearSave() {
        UserDefaults.standard.removeObject(forKey: Self.saveKey)
    }

    func nextLevel() {
        let next = level >= 3 ? 1 : level + 1
        loadLevel(next, keepStats: next > 1)
    }

    func resetLevel() {
        clearSave()
        loadLevel(level, keepStats: false)
    }

    static func mapForLevel(_ lvl: Int) -> [[Int]] {
        switch lvl {
        case 2:
            return [
                [1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1],
                [1,0,0,0,3,0,0,0,0,0,0,3,0,0,0,1],
                [1,0,0,0,0,0,1,0,0,1,0,0,0,0,0,1],
                [1,0,1,0,0,0,1,0,0,1,0,0,0,1,0,1],
                [1,0,1,0,0,0,0,0,0,0,0,0,0,1,0,1],
                [1,0,0,0,3,0,0,0,0,0,0,3,0,0,0,1],
                [1,0,0,0,0,0,2,0,0,2,0,0,0,0,0,1],
                [1,0,0,1,0,0,2,0,0,2,0,0,1,0,0,1],
                [1,0,0,1,0,0,0,0,0,0,0,0,1,0,0,1],
                [1,0,0,0,0,0,0,3,3,0,0,0,0,0,0,1],
                [1,0,2,2,0,0,0,0,0,0,0,0,2,2,0,1],
                [1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1],
                [1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1],
                [1,0,3,0,0,0,0,0,0,0,0,0,0,3,0,1],
                [1,0,0,0,0,0,0,4,4,0,0,0,0,0,0,1],
                [1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1]
            ]
        case 3:
            return [
                [2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2],
                [2,0,0,0,0,0,0,2,2,0,0,0,0,0,0,2],
                [2,0,0,0,2,0,0,0,0,0,0,2,0,0,0,2],
                [2,0,2,0,2,0,0,0,0,0,0,2,0,2,0,2],
                [2,0,2,0,0,0,2,0,0,2,0,0,0,2,0,2],
                [2,0,0,0,0,0,2,0,0,2,0,0,0,0,0,2],
                [2,0,0,0,0,0,0,0,0,0,0,0,0,0,0,2],
                [2,2,0,0,2,0,0,0,0,0,0,2,0,0,2,2],
                [2,2,0,0,2,0,0,4,4,0,0,2,0,0,2,2],
                [2,0,0,0,0,0,0,0,0,0,0,0,0,0,0,2],
                [2,0,0,2,0,0,2,0,0,2,0,0,2,0,0,2],
                [2,0,0,2,0,0,0,0,0,0,0,0,2,0,0,2],
                [2,0,0,0,0,0,0,0,0,0,0,0,0,0,0,2],
                [2,0,2,2,0,0,0,2,2,0,0,0,2,2,0,2],
                [2,0,0,0,0,0,0,0,0,0,0,0,0,0,0,2],
                [2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2]
            ]
        default:
            return [
                [2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2],
                [2,0,0,0,0,0,1,0,0,0,0,0,0,0,0,2],
                [2,0,0,0,0,0,0,0,0,1,3,1,0,0,0,2],
                [2,0,1,0,0,0,0,0,0,0,0,0,0,1,0,2],
                [2,0,1,0,0,2,2,0,0,2,2,0,0,1,0,2],
                [2,0,0,0,0,2,0,0,0,0,2,0,0,0,0,2],
                [2,0,0,0,0,0,0,0,0,0,0,0,0,0,0,2],
                [2,3,0,0,0,0,0,1,1,0,0,0,0,0,3,2],
                [2,0,0,0,0,0,0,1,1,0,0,0,0,0,0,2],
                [2,0,0,2,0,0,0,0,0,0,0,0,2,0,0,2],
                [2,0,0,2,0,0,0,0,0,0,0,0,2,0,0,2],
                [2,0,0,0,0,0,2,0,0,2,0,0,0,0,0,2],
                [2,0,1,1,0,0,2,0,0,2,0,0,1,1,0,2],
                [2,0,0,0,0,0,0,0,0,0,0,0,0,0,0,2],
                [2,0,0,0,0,0,0,4,4,0,0,0,0,0,0,2],
                [2,2,2,2,2,2,2,2,2,2,2,2,2,2,2,2]
            ]
        }
    }

    static func waypointsForLevel(_ lvl: Int) -> [(x: Double, y: Double, lx: Double, ly: Double)] {
        switch lvl {
        case 2:
            return [
                (2.5, 2.5, 1.0, 0.0),
                (5.2, 2.5, 0.85, 0.5),
                (8.0, 4.5, 0.0, 1.0),
                (8.0, 7.8, -0.6, 0.8),
                (4.8, 8.2, 1.0, 0.0),
                (11.0, 8.2, 0.0, 1.0),
                (11.0, 11.8, -1.0, 0.0),
                (5.5, 12.2, 0.5, 0.5)
            ]
        case 3:
            return [
                (2.5, 2.5, 1.0, 0.0),
                (6.0, 2.5, 1.0, 0.0),
                (8.0, 4.2, 0.0, 1.0),
                (8.0, 6.2, -1.0, 0.0),
                (4.5, 6.2, 1.0, 0.0),
                (11.5, 6.2, 0.0, 1.0),
                (11.5, 9.8, -1.0, 0.0),
                (5.8, 10.0, 0.5, 0.8),
                (8.0, 12.8, 1.0, 0.0)
            ]
        default:
            return [
                (2.5, 2.5, 1.0, 0.0),
                (5.0, 2.5, 1.0, 0.0),
                (8.2, 3.2, 0.6, 0.8),
                (8.2, 6.2, 0.9, 0.2),
                (11.8, 6.2, -0.6, 0.8),
                (11.0, 9.8, -1.0, 0.0),
                (5.2, 9.8, 0.5, 0.8),
                (8.0, 12.8, 0.0, 1.0)
            ]
        }
    }

    func loadLevel(_ lvl: Int, keepStats: Bool = false) {
        level = max(1, min(3, lvl))
        if !keepStats {
            health = 100
            ammo = 48
            armor = 50
        } else {
            health = min(100, health + 35)
            ammo += 28
        }
        kills = 0
        isGameOver = false
        isVictory = false
        muzzleFlash = 0
        damageFlash = 0
        recoil = 0
        walkBob = 0
        waypointIdx = 0
        waypoints = Self.waypointsForLevel(level)

        map = Self.mapForLevel(level)
        posX = 2.5
        posY = 2.5
        dirX = 1.0
        dirY = 0.0
        planeX = 0.0
        planeY = 0.66

        switch level {
        case 2:
            enemies = [
                DoomEnemy(x: 5.5, y: 2.5, hp: 2, speed: 0.85, kind: 0),
                DoomEnemy(x: 8.5, y: 4.5, hp: 3, speed: 0.68, kind: 1),
                DoomEnemy(x: 12.5, y: 2.5, hp: 2, speed: 0.88, kind: 0),
                DoomEnemy(x: 4.5, y: 8.2, hp: 3, speed: 0.72, kind: 1),
                DoomEnemy(x: 11.5, y: 8.2, hp: 2, speed: 0.90, kind: 0),
                DoomEnemy(x: 7.5, y: 11.5, hp: 3, speed: 0.74, kind: 1),
                DoomEnemy(x: 13.0, y: 12.0, hp: 2, speed: 0.92, kind: 0),
                DoomEnemy(x: 3.5, y: 12.5, hp: 3, speed: 0.70, kind: 1)
            ]
            pickups = [
                DoomPickup(x: 4.5, y: 4.0, kind: 1),
                DoomPickup(x: 8.0, y: 8.0, kind: 0),
                DoomPickup(x: 12.8, y: 6.5, kind: 1),
                DoomPickup(x: 2.5, y: 11.5, kind: 0)
            ]
        case 3:
            enemies = [
                DoomEnemy(x: 6.0, y: 2.5, hp: 3, speed: 0.90, kind: 1),
                DoomEnemy(x: 10.0, y: 2.5, hp: 3, speed: 0.92, kind: 1),
                DoomEnemy(x: 8.0, y: 6.0, hp: 4, speed: 0.76, kind: 1),
                DoomEnemy(x: 3.5, y: 6.5, hp: 2, speed: 0.98, kind: 0),
                DoomEnemy(x: 12.5, y: 6.5, hp: 2, speed: 0.98, kind: 0),
                DoomEnemy(x: 5.5, y: 10.0, hp: 3, speed: 0.85, kind: 1),
                DoomEnemy(x: 10.5, y: 10.0, hp: 3, speed: 0.85, kind: 1),
                DoomEnemy(x: 8.0, y: 12.5, hp: 4, speed: 0.78, kind: 1),
                DoomEnemy(x: 13.5, y: 12.5, hp: 2, speed: 1.0, kind: 0)
            ]
            pickups = [
                DoomPickup(x: 3.2, y: 2.2, kind: 1),
                DoomPickup(x: 8.0, y: 4.5, kind: 0),
                DoomPickup(x: 13.2, y: 9.5, kind: 1),
                DoomPickup(x: 2.8, y: 12.5, kind: 0)
            ]
        default:
            enemies = [
                DoomEnemy(x: 6.2, y: 2.5, hp: 2, speed: 0.78, kind: 0),
                DoomEnemy(x: 9.8, y: 3.1, hp: 3, speed: 0.62, kind: 1),
                DoomEnemy(x: 12.5, y: 6.2, hp: 2, speed: 0.85, kind: 0),
                DoomEnemy(x: 7.5, y: 6.4, hp: 2, speed: 0.75, kind: 0),
                DoomEnemy(x: 4.5, y: 9.5, hp: 3, speed: 0.60, kind: 1),
                DoomEnemy(x: 11.2, y: 10.6, hp: 2, speed: 0.82, kind: 0),
                DoomEnemy(x: 8.0, y: 13.0, hp: 4, speed: 0.56, kind: 1)
            ]
            pickups = [
                DoomPickup(x: 4.2, y: 2.2, kind: 1),
                DoomPickup(x: 8.5, y: 5.5, kind: 0),
                DoomPickup(x: 2.4, y: 8.5, kind: 1),
                DoomPickup(x: 13.2, y: 12.5, kind: 0)
            ]
        }
        totalEnemies = enemies.count
        renderFrame()
    }

    func rotate(by angle: Double) {
        let oldDirX = dirX
        dirX = dirX * cos(angle) - dirY * sin(angle)
        dirY = oldDirX * sin(angle) + dirY * cos(angle)
        let oldPlaneX = planeX
        planeX = planeX * cos(angle) - planeY * sin(angle)
        planeY = oldPlaneX * sin(angle) + planeY * cos(angle)
    }

    func aim(at pt: CGPoint) {
        crosshair = CGPoint(x: min(max(pt.x, 8), Self.viewW - 8),
                            y: min(max(pt.y, 8), Self.viewH - 8))
    }

    func shoot() {
        guard !isGameOver, !isVictory, fireCD <= 0 else { return }
        if ammo <= 0 {
            // Fast auto-reload on click so mouse-only never deadlocks
            ammo = 28
            fireCD = 0.25
            if soundEnabled { NSSound(named: .init("Tink"))?.play() }
            return
        }
        ammo -= 1
        fireCD = 0.12
        muzzleFlash = 0.13
        recoil = 0.92
        ArcadeHubState.shared.bumpTVShake(4.0)
        if soundEnabled { NSSound(named: .init("Pop"))?.play() }

        // Compute world ray through mouse crosshair position (classic rail-shooter aim!)
        let camX = 2.0 * Double(crosshair.x) / Double(Self.viewW) - 1.0
        let aimDX = dirX + planeX * camX
        let aimDY = dirY + planeY * camX
        let aimLen = max(0.0001, hypot(aimDX, aimDY))
        let rx = aimDX / aimLen
        let ry = aimDY / aimLen

        // Check shooting pickups directly from afar
        for i in pickups.indices where pickups[i].active {
            let dx = pickups[i].x - posX
            let dy = pickups[i].y - posY
            let dist = hypot(dx, dy)
            guard dist > 0.2 && dist < 11.0 else { continue }
            let dot = (dx * rx + dy * ry) / dist
            if dot > 0.96 && !wallBetween(x1: posX, y1: posY, x2: pickups[i].x, y2: pickups[i].y) {
                if pickups[i].kind == 0 { health = min(100, health + 30) }
                else { ammo += 16 }
                pickups[i].active = false
                if soundEnabled { NSSound(named: .init("Submarine"))?.play() }
                return
            }
        }

        // Hitscan check against enemies along crosshair ray
        var bestIdx: Int?
        var bestDist = 14.0
        for i in enemies.indices where enemies[i].alive {
            let dx = enemies[i].x - posX
            let dy = enemies[i].y - posY
            let dist = hypot(dx, dy)
            guard dist > 0.2 && dist < bestDist else { continue }
            let dot = (dx * rx + dy * ry) / dist
            // Generous mouse-only rail-shooter hit cone
            let hitThreshold = dist < 3.0 ? 0.91 : 0.955
            if dot > hitThreshold && !wallBetween(x1: posX, y1: posY, x2: enemies[i].x, y2: enemies[i].y) {
                bestDist = dist
                bestIdx = i
            }
        }
        if let idx = bestIdx {
            enemies[idx].hp -= 1
            enemies[idx].hitFlash = 0.16
            if enemies[idx].hp <= 0 {
                enemies[idx].alive = false
                kills += 1
                if soundEnabled { NSSound(named: .init("Glass"))?.play() }
                if kills >= totalEnemies { isVictory = true }
            }
        }
    }

    private func wallBetween(x1: Double, y1: Double, x2: Double, y2: Double) -> Bool {
        let steps = Int(hypot(x2 - x1, y2 - y1) * 10)
        guard steps > 1 else { return false }
        for s in 1..<steps {
            let t = Double(s) / Double(steps)
            let mx = Int(x1 + (x2 - x1) * t)
            let my = Int(y1 + (y2 - y1) * t)
            if mx >= 0 && my >= 0 && mx < map[0].count && my < map.count && map[my][mx] > 0 {
                return true
            }
        }
        return false
    }

    private func isWalkable(_ x: Double, _ y: Double) -> Bool {
        let pad = 0.24
        for oy in [-pad, pad] {
            for ox in [-pad, pad] {
                let mx = Int(x + ox), my = Int(y + oy)
                if my < 0 || my >= map.count || mx < 0 || mx >= map[0].count || map[my][mx] > 0 {
                    return false
                }
            }
        }
        return true
    }

    private func tick() {
        let now = Date()
        let dt = min(now.timeIntervalSince(lastTick), 0.04)
        lastTick = now

        fireCD = max(0, fireCD - dt)
        muzzleFlash = max(0, muzzleFlash - dt)
        damageFlash = max(0, damageFlash - dt * 2.5)
        recoil = max(0, recoil - dt * 5.2)

        guard !isGameOver, !isVictory else {
            renderFrame()
            return
        }

        let moveSpeed = 2.9 * dt
        let rotSpeed = 2.2 * dt
        var moving = false

        if isHoldingFire && fireCD <= 0 {
            shoot()
        }

        // Check if any visible enemy is close ahead — if not, smoothly advance on rails!
        let enemyInSight = enemies.contains { e in
            guard e.alive else { return false }
            let d = hypot(e.x - posX, e.y - posY)
            return d < 6.8 && !wallBetween(x1: posX, y1: posY, x2: e.x, y2: e.y)
        }

        if waypoints.isEmpty { waypoints = Self.waypointsForLevel(level) }

        if !enemyInSight && waypointIdx < waypoints.count {
            let wp = waypoints[waypointIdx]
            let dx = wp.x - posX
            let dy = wp.y - posY
            let dist = hypot(dx, dy)
            isAdvancing = true
            if dist < 0.28 {
                waypointIdx += 1
                if waypointIdx >= waypoints.count {
                    // Loop back to nearest living enemy so the player is never stuck
                    if let target = enemies.first(where: { $0.alive }) {
                        waypoints.append((target.x * 0.65 + posX * 0.35, target.y * 0.65 + posY * 0.35, target.x - posX, target.y - posY))
                    }
                }
            } else {
                let spd = 1.65 * dt
                let nx = posX + (dx / dist) * spd
                let ny = posY + (dy / dist) * spd
                if isWalkable(nx, posY) { posX = nx }
                if isWalkable(posX, ny) { posY = ny }
                moving = true
            }
            // Smoothly steer camera toward next waypoint or nearest alive enemy
            let lookTarget: (Double, Double) = {
                if let ne = enemies.filter({ $0.alive }).min(by: { hypot($0.x - posX, $0.y - posY) < hypot($1.x - posX, $1.y - posY) }) {
                    return (ne.x - posX, ne.y - posY)
                }
                return (wp.lx, wp.ly)
            }()
            let lLen = max(0.001, hypot(lookTarget.0, lookTarget.1))
            let tDX = lookTarget.0 / lLen
            let tDY = lookTarget.1 / lLen
            dirX = dirX + (tDX - dirX) * min(1, dt * 3.2)
            dirY = dirY + (tDY - dirY) * min(1, dt * 3.2)
            let norm = max(0.001, hypot(dirX, dirY))
            dirX /= norm; dirY /= norm
            planeX = -dirY * 0.66
            planeY = dirX * 0.66
        } else {
            isAdvancing = false
            // Gently face the closest visible enemy during combat stop
            if let ne = enemies.filter({ $0.alive && !wallBetween(x1: posX, y1: posY, x2: $0.x, y2: $0.y) })
                .min(by: { hypot($0.x - posX, $0.y - posY) < hypot($1.x - posX, $1.y - posY) }) {
                let dx = ne.x - posX, dy = ne.y - posY
                let len = max(0.001, hypot(dx, dy))
                let tDX = dx / len, tDY = dy / len
                dirX += (tDX - dirX) * min(1, dt * 2.4)
                dirY += (tDY - dirY) * min(1, dt * 2.4)
                let norm = max(0.001, hypot(dirX, dirY))
                dirX /= norm; dirY /= norm
                planeX = -dirY * 0.66
                planeY = dirX * 0.66
            }
        }

        // Optional keyboard controls still work if desired
        if keys.contains(13) || keys.contains(126) {
            let nx = posX + dirX * moveSpeed, ny = posY + dirY * moveSpeed
            if isWalkable(nx, posY) { posX = nx; moving = true }
            if isWalkable(posX, ny) { posY = ny; moving = true }
        }
        if keys.contains(1) || keys.contains(125) {
            let nx = posX - dirX * moveSpeed, ny = posY - dirY * moveSpeed
            if isWalkable(nx, posY) { posX = nx; moving = true }
            if isWalkable(posX, ny) { posY = ny; moving = true }
        }
        if keys.contains(123) || keys.contains(0) { rotate(by: -rotSpeed) }
        if keys.contains(124) || keys.contains(2) { rotate(by: rotSpeed) }

        if moving { walkBob += dt * 11.0 }

        // Pickups
        for i in pickups.indices where pickups[i].active {
            if hypot(pickups[i].x - posX, pickups[i].y - posY) < 0.72 {
                if pickups[i].kind == 0 && health < 100 {
                    health = min(100, health + 30); pickups[i].active = false
                } else if pickups[i].kind == 1 {
                    ammo += 12; pickups[i].active = false
                }
            }
        }

        // Enemy AI
        for i in enemies.indices where enemies[i].alive {
            enemies[i].hitFlash = max(0, enemies[i].hitFlash - dt)
            let dx = posX - enemies[i].x
            let dy = posY - enemies[i].y
            let dist = hypot(dx, dy)
            if dist < 8.5 && !wallBetween(x1: enemies[i].x, y1: enemies[i].y, x2: posX, y2: posY) {
                if dist > 1.15 {
                    let nx = enemies[i].x + (dx / dist) * enemies[i].speed * dt
                    let ny = enemies[i].y + (dy / dist) * enemies[i].speed * dt
                    if isWalkable(nx, enemies[i].y) { enemies[i].x = nx }
                    if isWalkable(enemies[i].x, ny) { enemies[i].y = ny }
                } else {
                    enemies[i].attackCD -= dt
                    if enemies[i].attackCD <= 0 {
                        enemies[i].attackCD = 1.1
                        let dmg = enemies[i].kind == 1 ? 14 : 9
                        if armor > 0 {
                            let absorbed = min(armor, dmg / 2)
                            armor -= absorbed
                            health = max(0, health - (dmg - absorbed))
                        } else {
                            health = max(0, health - dmg)
                        }
                        damageFlash = 0.75
                        if health <= 0 {
                            if !AIBridgeController.shared.isGodMode { isGameOver = true } else { health = 100 }
                        }
                    }
                }
            }
        }

        renderFrame()
    }

    // MARK: - Raycaster Rendering

    func renderFrame() {
        let w = Self.bufW
        let h = Self.bufH
        let ts = Self.texSize

        // 1. Ceiling & Floor shading
        for y in 0..<h {
            let isFloor = y >= h / 2
            let t = isFloor ? Double(y - h / 2) / Double(h / 2) : Double(h / 2 - y) / Double(h / 2)
            let shade = max(0.08, min(1.0, t * 1.15))
            let r: UInt32
            let g: UInt32
            let b: UInt32
            if isFloor {
                r = UInt32(58.0 * shade)
                g = UInt32(46.0 * shade)
                b = UInt32(42.0 * shade)
            } else {
                r = UInt32(34.0 * shade)
                g = UInt32(28.0 * shade)
                b = UInt32(38.0 * shade)
            }
            let col: UInt32 = (255 << 24) | (b << 16) | (g << 8) | r
            let row = y * w
            for x in 0..<w { pixels[row + x] = col }
        }

        // 2. Textured Walls (DDA)
        for x in 0..<w {
            let camX = 2.0 * Double(x) / Double(w) - 1.0
            let rayDirX = dirX + planeX * camX
            let rayDirY = dirY + planeY * camX

            var mapX = Int(posX)
            var mapY = Int(posY)
            let deltaDistX = rayDirX == 0 ? 1e30 : abs(1.0 / rayDirX)
            let deltaDistY = rayDirY == 0 ? 1e30 : abs(1.0 / rayDirY)
            var stepX = 0, stepY = 0
            var sideDistX = 0.0, sideDistY = 0.0

            if rayDirX < 0 { stepX = -1; sideDistX = (posX - Double(mapX)) * deltaDistX }
            else { stepX = 1; sideDistX = (Double(mapX) + 1.0 - posX) * deltaDistX }
            if rayDirY < 0 { stepY = -1; sideDistY = (posY - Double(mapY)) * deltaDistY }
            else { stepY = 1; sideDistY = (Double(mapY) + 1.0 - posY) * deltaDistY }

            var hit = 0, side = 0, steps = 0
            while hit == 0 && steps < 32 {
                steps += 1
                if sideDistX < sideDistY { sideDistX += deltaDistX; mapX += stepX; side = 0 }
                else { sideDistY += deltaDistY; mapY += stepY; side = 1 }
                if mapY >= 0 && mapY < map.count && mapX >= 0 && mapX < map[0].count {
                    hit = map[mapY][mapX]
                } else {
                    hit = 2
                }
            }

            let perpDist = max(0.05, side == 0 ? sideDistX - deltaDistX : sideDistY - deltaDistY)
            zBuffer[x] = perpDist

            let lineH = Int(Double(h) / perpDist)
            let drawStart = max(0, -lineH / 2 + h / 2)
            let drawEnd = min(h - 1, lineH / 2 + h / 2)

            var wallX = side == 0 ? posY + perpDist * rayDirY : posX + perpDist * rayDirX
            wallX -= floor(wallX)
            var texX = Int(wallX * Double(ts))
            if (side == 0 && rayDirX > 0) || (side == 1 && rayDirY < 0) { texX = ts - texX - 1 }
            texX = max(0, min(ts - 1, texX))

            let texIdx = max(0, min(textures.count - 1, hit - 1))
            let fog = max(0.14, min(1.0, 1.0 / (1.0 + perpDist * 0.19))) * (side == 1 ? 0.72 : 1.0)
            let step = Double(ts) / Double(max(1, lineH))
            var texPos = (Double(drawStart) - Double(h) / 2.0 + Double(lineH) / 2.0) * step

            for y in drawStart...drawEnd {
                let texY = max(0, min(ts - 1, Int(texPos) & (ts - 1)))
                texPos += step
                let raw = textures[texIdx][texY * ts + texX]
                pixels[y * w + x] = shadeRGBA(raw, factor: fog)
            }
        }

        // 3. Billboarded Sprites (enemies + pickups sorted back-to-front)
        struct DrawItem { var dist: Double; var x: Double; var y: Double; var sprite: [UInt32]; var scale: Double; var flash: Bool }
        var items: [DrawItem] = []
        for e in enemies where e.alive {
            items.append(DrawItem(dist: hypot(e.x - posX, e.y - posY), x: e.x, y: e.y,
                                  sprite: enemySprites[e.kind % enemySprites.count],
                                  scale: e.kind == 1 ? 1.08 : 0.90, flash: e.hitFlash > 0))
        }
        for p in pickups where p.active {
            items.append(DrawItem(dist: hypot(p.x - posX, p.y - posY), x: p.x, y: p.y,
                                  sprite: pickupSprites[p.kind % pickupSprites.count],
                                  scale: 0.42, flash: false))
        }
        items.sort { $0.dist > $1.dist }

        let invDet = 1.0 / (planeX * dirY - dirX * planeY)
        for item in items {
            let sx = item.x - posX
            let sy = item.y - posY
            let transformX = invDet * (dirY * sx - dirX * sy)
            let transformY = invDet * (-planeY * sx + planeX * sy)
            guard transformY > 0.15 else { continue }

            let screenX = Int((Double(w) / 2.0) * (1.0 + transformX / transformY))
            let spH = abs(Int(Double(h) / transformY * item.scale))
            let spW = spH
            let yOffset = item.scale < 0.6 ? Int(Double(h) / transformY * 0.28) : 0
            let startY = max(0, -spH / 2 + h / 2 + yOffset)
            let endY = min(h - 1, spH / 2 + h / 2 + yOffset)
            let startX = max(0, -spW / 2 + screenX)
            let endX = min(w - 1, spW / 2 + screenX)
            let fog = max(0.22, min(1.0, 1.0 / (1.0 + transformY * 0.16)))

            guard startX <= endX, startY <= endY else { continue }
            for stripe in startX...endX {
                if transformY >= zBuffer[stripe] { continue }
                let tx = max(0, min(15, Int(Double(stripe - (-spW / 2 + screenX)) * 16.0 / Double(max(1, spW)))))
                for y in startY...endY {
                    let ty = max(0, min(15, Int(Double(y - (-spH / 2 + h / 2 + yOffset)) * 16.0 / Double(max(1, spH)))))
                    let col = item.sprite[ty * 16 + tx]
                    if (col >> 24) == 0 { continue }
                    pixels[y * w + stripe] = item.flash ? 0xFFFFFFFF : shadeRGBA(col, factor: fog)
                }
            }
        }

        // Convert RGBA buffer to CGImage
        let cs = CGColorSpaceCreateDeviceRGB()
        if let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8,
                               bytesPerRow: w * 4, space: cs,
                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            frameImage = ctx.makeImage()
        }
    }

    private func shadeRGBA(_ c: UInt32, factor: Double) -> UInt32 {
        let r = UInt32(Double(c & 0xFF) * factor)
        let g = UInt32(Double((c >> 8) & 0xFF) * factor)
        let b = UInt32(Double((c >> 16) & 0xFF) * factor)
        return 0xFF000000 | (min(255, b) << 16) | (min(255, g) << 8) | min(255, r)
    }

    private func pack(_ r: Int, _ g: Int, _ b: Int, _ a: Int = 255) -> UInt32 {
        (UInt32(a) << 24) | (UInt32(b) << 16) | (UInt32(g) << 8) | UInt32(r)
    }

    private func buildProceduralTextures() {
        let ts = Self.texSize
        // 0: Rusted steel industrial panel
        var steel = Array(repeating: pack(92, 92, 96), count: ts * ts)
        for y in 0..<ts {
            for x in 0..<ts {
                let border = x == 0 || y == 0 || x == ts - 1 || y == ts - 1
                let rivet = (x == 3 || x == ts - 4) && (y == 3 || y == ts - 4)
                let seam = x == ts / 2 || y == ts / 2
                let noise = ((x * 37 ^ y * 91) & 15) - 8
                let rust = ((x * 13 + y * 29) % 41 == 0)
                if border || seam { steel[y * ts + x] = pack(34, 32, 34) }
                else if rivet { steel[y * ts + x] = pack(148, 148, 152) }
                else if rust { steel[y * ts + x] = pack(112, 62, 42) }
                else { steel[y * ts + x] = pack(max(0, 96 + noise), max(0, 96 + noise), max(0, 102 + noise)) }
            }
        }
        // 1: Cracked Hell Brick (classic red-brown Doom brick)
        var brick = Array(repeating: pack(132, 52, 42), count: ts * ts)
        for y in 0..<ts {
            let row = y / 8
            let offset = (row % 2) * 8
            for x in 0..<ts {
                let mortar = (y % 8 == 0) || ((x + offset) % 16 == 0)
                let noise = ((x * 53 ^ y * 27) & 19) - 9
                if mortar { brick[y * ts + x] = pack(42, 24, 22) }
                else { brick[y * ts + x] = pack(min(255, max(0, 146 + noise)), min(255, max(0, 56 + noise / 2)), min(255, max(0, 44 + noise / 2))) }
            }
        }
        // 2: Tech Console (glowing green/amber CRT stripes)
        var tech = steel
        for y in 8..<22 {
            for x in 5..<27 {
                if x == 5 || x == 26 || y == 8 || y == 21 { tech[y * ts + x] = pack(24, 28, 30) }
                else if y % 3 == 0 && x % 4 != 0 { tech[y * ts + x] = pack(54, 224, 96) }
                else if y == 14 && x > 14 && x < 23 { tech[y * ts + x] = pack(245, 168, 42) }
                else { tech[y * ts + x] = pack(16, 48, 28) }
            }
        }
        // 3: Hazard / Exit Door (yellow-black stripes + red EXIT sign)
        var exit = steel
        for y in 0..<ts {
            for x in 0..<ts {
                if y > 24 || y < 5 {
                    let stripe = ((x + y) / 4) % 2 == 0
                    exit[y * ts + x] = stripe ? pack(214, 174, 34) : pack(28, 26, 24)
                } else if y >= 10 && y <= 18 && x >= 7 && x <= 24 {
                    exit[y * ts + x] = pack(210, 42, 36)
                }
            }
        }
        textures = [steel, brick, tech, exit]
    }

    private func buildProceduralSprites() {
        let mapChar: [Character: UInt32] = [
            ".": 0,
            "K": pack(26, 18, 20),
            "R": pack(204, 42, 36),
            "D": pack(124, 26, 22),
            "S": pack(172, 118, 86),
            "B": pack(112, 74, 52),
            "W": pack(242, 232, 210),
            "Y": pack(255, 220, 48),
            "G": pack(62, 226, 86),
            "C": pack(110, 218, 255)
        ]
        func parse(_ rows: [String]) -> [UInt32] {
            var out: [UInt32] = []
            for r in rows {
                for ch in r { out.append(mapChar[ch] ?? 0) }
            }
            return out
        }

        let imp = parse([
            "................",
            "....W..KK..W....",
            "....WSBBBBWS....",
            "....SBYYYYBS....",
            "....SBKSSKBS....",
            "...SBBWWWWBBS...",
            "..SSBSSSSSSBSS..",
            "..SB.SBSSBS.BS..",
            ".RS..SSSSSS..SR.",
            ".YY..SBBBBSS.YY.",
            ".....SB..BS.....",
            "....SSB..BSS....",
            "....SB....BS....",
            "...SSB....BSS...",
            "...KKK....KKK...",
            "................"
        ])

        let fiend = parse([
            "...WW......WW...",
            "..WRRKKKKKKRRW..",
            "...RRRRRRRRRR...",
            "...RRYKRRKYRR...",
            "..RRRRRRRRRRRR..",
            "..DRWWWWWWWWRD..",
            ".DRRKDDDDDDKRRD.",
            ".DRRRRRRRRRRRRD.",
            ".DR.RRRRRRRR.RD.",
            ".W..DDRRRRDD..W.",
            "....DDR..RDD....",
            "...DDRR..RRDD...",
            "...DRR....RRD...",
            "..DDRR....RRDD..",
            "..KKKK....KKKK..",
            "................"
        ])

        let medkit = parse([
            "................",
            "................",
            "................",
            "................",
            "......KKKK......",
            "....KKWWWWKK....",
            "...KWWWRRWWWK...",
            "...KWWWRRWWWK...",
            "...KWRRRRRRWK...",
            "...KWWWRRWWWK...",
            "...KWWWRRWWWK...",
            "....KKWWWWKK....",
            "......KKKK......",
            "................",
            "................",
            "................"
        ])

        let ammoBox = parse([
            "................",
            "................",
            "................",
            "................",
            ".....KKKKKK.....",
            "...KKGGGGGGKK...",
            "...KGGYYYYGGK...",
            "...KGGGGGGGGK...",
            "...KGGYCCYGGK...",
            "...KGGYCCYGGK...",
            "...KGGGGGGGGK...",
            "...KKKKKKKKKK...",
            "................",
            "................",
            "................",
            "................"
        ])

        enemySprites = [imp, fiend]
        pickupSprites = [medkit, ammoBox]
    }
}

struct DoomArcadeView: View {
    @ObservedObject var game: DoomEngine
    @Binding var active: Bool
    @Binding var soundEnabled: Bool

    var body: some View {
        VStack(spacing: 4) {
            viewportView
            classicStatusBar
            footerView
        }
        .onAppear {
            game.soundEnabled = soundEnabled
            if active { game.start() }
        }
        .onDisappear { game.stop() }
        .onChange(of: active) { _, on in if on { game.start() } else { game.stop() } }
        .onChange(of: soundEnabled) { _, s in game.soundEnabled = s }
    }

    private var viewportView: some View {
        ZStack {
            Color.black

            if let img = game.frameImage {
                Image(decorative: img, scale: 1.0, orientation: .up)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: DoomEngine.viewW, height: DoomEngine.viewH)
            }

            // First-person retro shotgun viewmodel & muzzle flash
            Canvas { ctx, size in
                drawCrosshair(ctx: &ctx, size: size)
                drawShotgun(ctx: &ctx, size: size)
            }
            .allowsHitTesting(false)

            if game.damageFlash > 0.02 {
                Color.red.opacity(game.damageFlash * 0.42)
                    .allowsHitTesting(false)
            }

            if game.isGameOver || game.isVictory {
                VStack(spacing: 8) {
                    Text(game.isVictory ? "SECTOR CLEARED" : "YOU DIED")
                        .font(.system(size: 22, weight: .black, design: .monospaced))
                        .foregroundColor(game.isVictory ? Color(red: 0.24, green: 1.0, blue: 0.42) : .red)
                    Text("KILLS \(game.kills)/\(game.totalEnemies)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                    Button { game.isVictory ? game.nextLevel() : game.resetLevel() } label: {
                        Text(game.isVictory ? "NEXT LEVEL" : "PLAY AGAIN (R)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(.black)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color(red: 0.24, green: 0.98, blue: 0.32))
                            .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
                .background(Color.black.opacity(0.84))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.red.opacity(0.55), lineWidth: 1))
                .cornerRadius(10)
            }
        }
        .frame(width: DoomEngine.viewW, height: DoomEngine.viewH)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.18), lineWidth: 1))
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            if case .active(let pt) = phase {
                game.aim(at: pt)
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    game.aim(at: v.location)
                    game.isHoldingFire = true
                }
                .onEnded { _ in
                    game.isHoldingFire = false
                }
        )
    }

    private func drawCrosshair(ctx: inout GraphicsContext, size: CGSize) {
        let cx = game.crosshair.x
        let cy = game.crosshair.y
        let col = Color(red: 0.98, green: 0.88, blue: 0.24).opacity(0.92)
        ctx.stroke(Path(ellipseIn: CGRect(x: cx - 10, y: cy - 10, width: 20, height: 20)), with: .color(col.opacity(0.6)), lineWidth: 1.2)
        ctx.fill(Path(CGRect(x: cx - 13, y: cy - 1, width: 8, height: 2)), with: .color(col))
        ctx.fill(Path(CGRect(x: cx + 5, y: cy - 1, width: 8, height: 2)), with: .color(col))
        ctx.fill(Path(CGRect(x: cx - 1, y: cy - 13, width: 2, height: 8)), with: .color(col))
        ctx.fill(Path(CGRect(x: cx - 1, y: cy + 5, width: 2, height: 8)), with: .color(col))
        ctx.fill(Path(ellipseIn: CGRect(x: cx - 1.5, y: cy - 1.5, width: 3, height: 3)), with: .color(.red))
    }

    private func drawShotgun(ctx: inout GraphicsContext, size: CGSize) {
        let bobX = CGFloat(sin(game.walkBob)) * 6.0
        let bobY = CGFloat(abs(cos(game.walkBob))) * 5.0
        let kickY = CGFloat(game.recoil) * 18.0
        let aimShiftX = (game.crosshair.x - size.width / 2) * 0.28
        let cx = size.width / 2 + bobX + aimShiftX
        let baseY = size.height + 6 + bobY + kickY

        // Fiery muzzle flash when shooting
        if game.muzzleFlash > 0.01 {
            let fScale = CGFloat(0.75 + game.muzzleFlash * 4.0)
            let fy = baseY - 122
            var outer = Path()
            outer.addEllipse(in: CGRect(x: cx - 34 * fScale, y: fy - 30 * fScale, width: 68 * fScale, height: 56 * fScale))
            ctx.fill(outer, with: .color(Color(red: 1.0, green: 0.42, blue: 0.06).opacity(0.92)))
            var mid = Path()
            mid.addEllipse(in: CGRect(x: cx - 22 * fScale, y: fy - 18 * fScale, width: 44 * fScale, height: 34 * fScale))
            ctx.fill(mid, with: .color(Color(red: 1.0, green: 0.88, blue: 0.22).opacity(0.96)))
            var core = Path()
            core.addEllipse(in: CGRect(x: cx - 10 * fScale, y: fy - 8 * fScale, width: 20 * fScale, height: 16 * fScale))
            ctx.fill(core, with: .color(.white))
        }

        // Pixel-chunky shotgun barrel
        ctx.fill(Path(CGRect(x: cx - 14, y: baseY - 114, width: 28, height: 78)), with: .color(Color(red: 0.24, green: 0.25, blue: 0.28)))
        ctx.fill(Path(CGRect(x: cx - 10, y: baseY - 114, width: 9, height: 74)), with: .color(Color(red: 0.56, green: 0.58, blue: 0.62)))
        ctx.fill(Path(CGRect(x: cx + 2, y: baseY - 114, width: 9, height: 74)), with: .color(Color(red: 0.14, green: 0.15, blue: 0.18)))
        // Barrel bore holes
        ctx.fill(Path(CGRect(x: cx - 10, y: baseY - 114, width: 8, height: 6)), with: .color(.black))
        ctx.fill(Path(CGRect(x: cx + 2, y: baseY - 114, width: 8, height: 6)), with: .color(.black))
        // Wooden pump forend
        ctx.fill(Path(CGRect(x: cx - 18, y: baseY - 56, width: 36, height: 26)), with: .color(Color(red: 0.44, green: 0.26, blue: 0.14)))
        ctx.fill(Path(CGRect(x: cx - 15, y: baseY - 52, width: 12, height: 18)), with: .color(Color(red: 0.62, green: 0.38, blue: 0.20)))
        // Gloved hands
        ctx.fill(Path(CGRect(x: cx - 22, y: baseY - 34, width: 44, height: 38)), with: .color(Color(red: 0.32, green: 0.28, blue: 0.24)))
    }

    private var classicStatusBar: some View {
        HStack(spacing: 0) {
            statusBox(label: "AMMO", value: "\(game.ammo)", color: Color(red: 0.98, green: 0.28, blue: 0.22))
            statusBox(label: "HEALTH", value: "\(game.health)%", color: Color(red: 0.98, green: 0.28, blue: 0.22))

            // Retro face portrait cell
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(red: 0.22, green: 0.22, blue: 0.24))
                    .frame(width: 44, height: 38)
                VStack(spacing: 2) {
                    HStack(spacing: 7) {
                        Rectangle().fill(game.muzzleFlash > 0 ? Color.yellow : Color.white).frame(width: 5, height: 4)
                        Rectangle().fill(game.muzzleFlash > 0 ? Color.yellow : Color.white).frame(width: 5, height: 4)
                    }
                    Rectangle()
                        .fill(game.health < 40 ? Color.red : Color(red: 0.88, green: 0.68, blue: 0.54))
                        .frame(width: game.muzzleFlash > 0 ? 12 : 14, height: game.muzzleFlash > 0 ? 6 : 3)
                }
                .padding(.top, 2)
                .frame(width: 28, height: 28)
                .background(Color(red: 0.82, green: 0.58, blue: 0.44))
                .cornerRadius(4)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black.opacity(0.6), lineWidth: 1))
            }
            .padding(.horizontal, 8)

            statusBox(label: "ARMOR", value: "\(game.armor)%", color: Color(red: 0.28, green: 0.92, blue: 0.42))
            statusBox(label: "KILLS", value: "\(game.kills)/\(game.totalEnemies)", color: Color(red: 1.0, green: 0.84, blue: 0.22))
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(Color(red: 0.16, green: 0.16, blue: 0.18))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.white.opacity(0.22), lineWidth: 1))
        .cornerRadius(5)
        .frame(width: DoomEngine.viewW)
    }

    private func statusBox(label: String, value: String, color: Color) -> some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 16, weight: .black, design: .monospaced))
                .foregroundColor(color)
            Text(label)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.68))
        }
        .frame(maxWidth: .infinity)
    }

    private var footerView: some View {
        HStack {
            Text("\(DoomEngine.levelNames[max(0, min(2, game.level - 1))]) • AUTO-RAIL • MOUSE AIM & FIRE")
                .font(.system(size: 8.0, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.58))
            Spacer()
            Button { game.resetLevel() } label: {
                Text("RESET")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.88))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.12))
                    .cornerRadius(4)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
    }
}

struct DoomHostView: View {
    @StateObject private var game = DoomEngine()
    @Binding var active: Bool
    @Binding var soundEnabled: Bool

    var body: some View {
        DoomArcadeView(game: game, active: $active, soundEnabled: $soundEnabled)
    }
}
