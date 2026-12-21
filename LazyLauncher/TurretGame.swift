import AppKit
import Combine
import SwiftUI

struct TurretEnemy: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var speed: CGFloat
    var hp: Int
    var radius: CGFloat
    var color: Color
}

struct TurretBolt: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
}

@MainActor
final class TurretEngine: ObservableObject {
    static let width: CGFloat = 456
    static let height: CGFloat = 382
    private static let hiKey = "LazyLauncher.Arcade.TurretHI"

    @Published var aimAngle: Double = 0
    @Published var enemies: [TurretEnemy] = []
    @Published var bolts: [TurretBolt] = []
    @Published var score = 0
    @Published var highScore = UserDefaults.standard.integer(forKey: hiKey)
    @Published var hp = 5
    @Published var wave = 1
    @Published var isGameOver = false

    var soundEnabled = true
    var isFiring = false
    private var fireCD: TimeInterval = 0
    private var spawnCD: TimeInterval = 0.6
    private var timer: AnyCancellable?
    private var last = Date()
    private let center = CGPoint(x: width / 2, y: height / 2)

    func start() {
        last = Date()
        if enemies.isEmpty && !isGameOver { reset() }
        timer?.cancel()
        timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect().sink { [weak self] _ in
            self?.tick()
        }
    }

    func stop() {
        timer?.cancel()
        timer = nil
        isFiring = false
    }

    func reset() {
        score = 0; hp = 5; wave = 1; isGameOver = false
        enemies.removeAll(); bolts.removeAll()
        spawnCD = 0.35
        for _ in 0..<4 { spawnEnemy() }
    }

    func aim(at pt: CGPoint) {
        aimAngle = atan2(Double(pt.y - center.y), Double(pt.x - center.x))
    }

    private func spawnEnemy() {
        let edge = Int.random(in: 0..<4)
        let x: CGFloat, y: CGFloat
        switch edge {
        case 0: x = .random(in: 16...(Self.width - 16)); y = -12
        case 1: x = .random(in: 16...(Self.width - 16)); y = Self.height + 12
        case 2: x = -12; y = .random(in: 16...(Self.height - 16))
        default: x = Self.width + 12; y = .random(in: 16...(Self.height - 16))
        }
        let heavy = Double.random(in: 0...1) < min(0.35, 0.08 + Double(wave) * 0.04)
        enemies.append(TurretEnemy(
            x: x, y: y,
            speed: (heavy ? 24 : 38) + CGFloat(min(40, wave * 4)),
            hp: heavy ? 2 : 1,
            radius: heavy ? 14 : 10,
            color: heavy ? Color(red: 1.0, green: 0.24, blue: 0.36) : Color(red: 0.98, green: 0.88, blue: 0.18)
        ))
    }

    private func tick() {
        let now = Date()
        let dt = min(now.timeIntervalSince(last), 0.04)
        last = now
        let dtF = CGFloat(dt)

        guard !isGameOver else { return }

        fireCD = max(0, fireCD - dt)
        if isFiring && fireCD <= 0 {
            let spd: CGFloat = 540
            for spread in [-0.11, 0.0, 0.11] {
                let ang = aimAngle + spread
                let dx = CGFloat(cos(ang)), dy = CGFloat(sin(ang))
                bolts.append(TurretBolt(x: center.x + dx * 22, y: center.y + dy * 22, vx: dx * spd, vy: dy * spd))
            }
            fireCD = 0.065
            ArcadeHubState.shared.bumpTVShake(1.9)
            if soundEnabled { NSSound(named: .init("Tink"))?.play() }
        }

        spawnCD -= dt
        if spawnCD <= 0 && enemies.count < min(28, 10 + wave * 2) {
            spawnEnemy()
            spawnCD = max(0.32, 1.05 - Double(wave) * 0.07)
        }

        var nextBolts: [TurretBolt] = []
        for var b in bolts {
            b.x += b.vx * dtF
            b.y += b.vy * dtF
            if b.x < -10 || b.x > Self.width + 10 || b.y < -10 || b.y > Self.height + 10 { continue }
            var hit = false
            for i in enemies.indices {
                if hypot(b.x - enemies[i].x, b.y - enemies[i].y) < enemies[i].radius + 4 {
                    enemies[i].hp -= 1
                    hit = true
                    if enemies[i].hp <= 0 {
                        enemies.remove(at: i)
                        score += 15
                        wave = 1 + score / 180
                        if score > highScore {
                            highScore = score
                            UserDefaults.standard.set(highScore, forKey: Self.hiKey)
                        }
                        if soundEnabled { NSSound(named: .init("Pop"))?.play() }
                    }
                    break
                }
            }
            if !hit { nextBolts.append(b) }
        }
        bolts = nextBolts

        var survivors: [TurretEnemy] = []
        for var e in enemies {
            let dx = center.x - e.x, dy = center.y - e.y
            let d = max(1, hypot(dx, dy))
            e.x += (dx / d) * e.speed * dtF
            e.y += (dy / d) * e.speed * dtF
            if d < 22 {
                if !AIBridgeController.shared.isGodMode {
                    hp -= 1
                    if soundEnabled { NSSound(named: .init("Basso"))?.play() }
                    if hp <= 0 { isGameOver = true }
                }
            } else {
                survivors.append(e)
            }
        }
        enemies = survivors
    }
}

struct TurretHostView: View {
    @StateObject private var game = TurretEngine()
    @Binding var active: Bool
    @Binding var soundEnabled: Bool

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text("SCORE \(game.score)").foregroundColor(.cyan)
                Spacer()
                Text("WAVE \(game.wave)").foregroundColor(.yellow)
                Spacer()
                Text("HI \(game.highScore)").foregroundColor(.white.opacity(0.8))
                Spacer()
                HStack(spacing: 3) {
                    ForEach(0..<5, id: \.self) { i in
                        Rectangle().fill(i < game.hp ? Color.green : Color.white.opacity(0.18)).frame(width: 8, height: 6)
                    }
                }
            }
            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
            .padding(.horizontal, 8)

            ZStack {
                Canvas { ctx, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
                    // Subtle radar rings
                    for r in [60, 120, 180] {
                        let rr = CGFloat(r)
                        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)),
                                   with: .color(Color.green.opacity(0.12)), lineWidth: 1)
                    }
                    // Enemies
                    for e in game.enemies {
                        let r = CGRect(x: e.x - e.radius, y: e.y - e.radius, width: e.radius * 2, height: e.radius * 2)
                        ctx.fill(Path(ellipseIn: r), with: .color(e.color.opacity(0.32)))
                        ctx.stroke(Path(ellipseIn: r), with: .color(e.color), lineWidth: 2)
                    }
                    // Bolts
                    for b in game.bolts {
                        ctx.fill(Path(ellipseIn: CGRect(x: b.x - 3, y: b.y - 3, width: 6, height: 6)), with: .color(.green))
                    }
                    // Central Turret
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - 16, y: c.y - 16, width: 32, height: 32)),
                             with: .color(Color(red: 0.14, green: 0.22, blue: 0.16)))
                    ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 16, y: c.y - 16, width: 32, height: 32)),
                               with: .color(.green), lineWidth: 2)
                    var tc = ctx
                    tc.translateBy(x: c.x, y: c.y)
                    tc.rotate(by: .radians(game.aimAngle))
                    tc.fill(Path(CGRect(x: 4, y: -4, width: 22, height: 8)), with: .color(.green))
                }

                if game.isGameOver {
                    VStack(spacing: 8) {
                        Text("TURRET DOWN").font(.system(size: 20, weight: .black, design: .monospaced)).foregroundColor(.red)
                        Text("SCORE \(game.score)").font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundColor(.white)
                        Button { game.reset() } label: {
                            Text("PLAY AGAIN").font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(.black).padding(.horizontal, 12).padding(.vertical, 6)
                                .background(Color.green).cornerRadius(6)
                        }.buttonStyle(.plain)
                    }
                    .padding(16)
                    .background(Color.black.opacity(0.85))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.red.opacity(0.5), lineWidth: 1))
                    .cornerRadius(10)
                }
            }
            .frame(width: TurretEngine.width, height: TurretEngine.height)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.16), lineWidth: 1))
            .contentShape(Rectangle())
            .onContinuousHover { if case .active(let pt) = $0 { game.aim(at: pt) } }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in game.aim(at: v.location); game.isFiring = true }
                    .onEnded { _ in game.isFiring = false }
            )

            HStack {
                Text("MOVE MOUSE AIM • HOLD CLICK FIRE")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.58))
                Spacer()
                Button { game.reset() } label: {
                    Text("RESET").font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.88))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color.white.opacity(0.12)).cornerRadius(4)
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
        }
        .onAppear { game.soundEnabled = soundEnabled; if active { game.start() } }
        .onDisappear { game.stop() }
        .onChange(of: active) { _, on in if on { game.start() } else { game.stop() } }
        .onChange(of: soundEnabled) { _, s in game.soundEnabled = s }
    }
}
