import AppKit
import Combine
import SwiftUI

struct SniperTarget: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var radius: CGFloat
    var age: TimeInterval = 0
    var life: TimeInterval
    var isBonus: Bool
}

struct SniperFX: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
    var color: Color
    var age: TimeInterval = 0
}

@MainActor
final class SniperEngine: ObservableObject {
    static let width: CGFloat = 456
    static let height: CGFloat = 382
    private static let hiKey = "LazyLauncher.Arcade.SniperHI"

    @Published var aimPoint = CGPoint(x: 228, y: 191)
    @Published var zoomed = false
    @Published var targets: [SniperTarget] = []
    @Published var fx: [SniperFX] = []
    @Published var score = 0
    @Published var highScore = UserDefaults.standard.integer(forKey: hiKey)
    @Published var streak = 0
    @Published var missed = 0
    @Published var recoil: Double = 0
    @Published var flashAlpha: Double = 0
    @Published var isGameOver = false
    @Published var swayTime: Double = 0

    var soundEnabled = true
    private var timer: AnyCancellable?
    private var last = Date()
    private var spawnCD: TimeInterval = 0.6

    func start() {
        last = Date()
        if targets.isEmpty && !isGameOver { reset() }
        timer?.cancel()
        timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect().sink { [weak self] _ in
            self?.tick()
        }
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    func reset() {
        score = 0; streak = 0; missed = 0; isGameOver = false
        targets.removeAll(); fx.removeAll()
        spawnCD = 0.4
        spawnTarget()
        spawnTarget()
    }

    func effectiveAim() -> CGPoint {
        let swayAmp: CGFloat = zoomed ? 2.0 : 4.2
        return CGPoint(
            x: aimPoint.x + CGFloat(sin(swayTime * 1.9)) * swayAmp,
            y: aimPoint.y + CGFloat(cos(swayTime * 1.3)) * swayAmp * 0.7
        )
    }

    func fire() {
        guard !isGameOver else { return }
        let pt = effectiveAim()
        recoil = 1.0
        flashAlpha = 0.55
        ArcadeHubState.shared.bumpTVShake(4.5)

        var hitIdx: Int?
        var bestDist: CGFloat = 1e9
        for i in targets.indices {
            let d = hypot(pt.x - targets[i].x, pt.y - targets[i].y)
            let hitR = targets[i].radius + (zoomed ? 8 : 5)
            if d < hitR && d < bestDist {
                bestDist = d
                hitIdx = i
            }
        }

        if let idx = hitIdx {
            let t = targets.remove(at: idx)
            let isBullseye = bestDist < t.radius * 0.42
            streak += 1
            let pts = (t.isBonus ? 50 : 20) + (isBullseye ? 20 : 0) + min(40, streak * 4)
            score += pts
            if score > highScore {
                highScore = score
                UserDefaults.standard.set(highScore, forKey: Self.hiKey)
            }
            let col: Color = isBullseye ? .yellow : (t.isBonus ? .cyan : Color(red: 1.0, green: 0.28, blue: 0.34))
            spawnBurst(at: CGPoint(x: t.x, y: t.y), color: col, count: isBullseye ? 18 : 12)
            if soundEnabled { NSSound(named: .init(isBullseye ? "Glass" : "Pop"))?.play() }
        } else {
            streak = 0
            spawnBurst(at: pt, color: .white.opacity(0.7), count: 5)
            if soundEnabled { NSSound(named: .init("Tink"))?.play() }
        }
    }

    private func spawnTarget() {
        let isBonus = Double.random(in: 0...1) < 0.22
        let r: CGFloat = isBonus ? 14 : CGFloat.random(in: 17...23)
        let y = CGFloat.random(in: 95...(Self.height - 95))
        let x = CGFloat.random(in: 50...(Self.width - 50))
        let speedScale = 1.0 + CGFloat(min(1.6, Double(score) / 420.0))
        let vx = (Bool.random() ? 1 : -1) * CGFloat.random(in: 24...58) * speedScale * (isBonus ? 1.35 : 1.0)
        targets.append(SniperTarget(x: x, y: y, vx: vx, radius: r, life: isBonus ? 3.2 : 4.8, isBonus: isBonus))
    }

    private func spawnBurst(at pt: CGPoint, color: Color, count: Int) {
        for _ in 0..<count {
            let a = CGFloat.random(in: 0...(2 * .pi))
            let s = CGFloat.random(in: 50...175)
            fx.append(SniperFX(x: pt.x, y: pt.y, vx: cos(a) * s, vy: sin(a) * s, color: color))
        }
    }

    private func tick() {
        let now = Date()
        let dt = min(now.timeIntervalSince(last), 0.04)
        last = now
        swayTime += dt
        recoil = max(0, recoil - dt * 5.0)
        flashAlpha = max(0, flashAlpha - dt * 4.5)

        fx = fx.compactMap {
            var p = $0
            p.age += dt
            p.x += p.vx * CGFloat(dt)
            p.y += p.vy * CGFloat(dt)
            p.vx *= 0.92; p.vy *= 0.92
            return p.age < 0.45 ? p : nil
        }

        guard !isGameOver else { return }

        spawnCD -= dt
        if spawnCD <= 0 && targets.count < 5 {
            spawnTarget()
            spawnCD = max(0.55, 1.35 - Double(score) / 500.0)
        }

        var alive: [SniperTarget] = []
        for var t in targets {
            t.age += dt
            t.x += t.vx * CGFloat(dt)
            if t.x < 28 || t.x > Self.width - 28 { t.vx *= -1 }
            if t.age >= t.life {
                if !t.isBonus {
                    missed += 1
                    streak = 0
                    if missed >= 6 && !AIBridgeController.shared.isGodMode { isGameOver = true }
                }
            } else {
                alive.append(t)
            }
        }
        targets = alive
    }
}

struct SniperHostView: View {
    @StateObject private var game = SniperEngine()
    @Binding var active: Bool
    @Binding var soundEnabled: Bool

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text("SCORE \(game.score)").foregroundColor(.cyan)
                Spacer()
                Text("STREAK x\(max(1, game.streak))").foregroundColor(.yellow)
                Spacer()
                Text("MISS \(game.missed)/6").foregroundColor(game.missed >= 4 ? .red : .white.opacity(0.8))
                Spacer()
                Button { game.zoomed.toggle() } label: {
                    Text(game.zoomed ? "2.5X" : "1.0X")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundColor(game.zoomed ? .black : .white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(game.zoomed ? Color.green : Color.white.opacity(0.14))
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
            }
            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
            .padding(.horizontal, 8)

            ZStack {
                Canvas { ctx, size in
                    drawScene(ctx: &ctx, size: size)
                }
                if game.flashAlpha > 0.02 {
                    Color.white.opacity(game.flashAlpha * 0.35).allowsHitTesting(false)
                }
                if game.isGameOver {
                    VStack(spacing: 8) {
                        Text("OUT OF RANGE").font(.system(size: 20, weight: .black, design: .monospaced)).foregroundColor(.red)
                        Text("SCORE \(game.score) • HI \(game.highScore)").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundColor(.white)
                        Button { game.reset() } label: {
                            Text("PLAY AGAIN")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundColor(.black)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(Color.green).cornerRadius(6)
                        }.buttonStyle(.plain)
                    }
                    .padding(16)
                    .background(Color.black.opacity(0.85))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.red.opacity(0.5), lineWidth: 1))
                    .cornerRadius(10)
                }
            }
            .frame(width: SniperEngine.width, height: SniperEngine.height)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.16), lineWidth: 1))
            .contentShape(Rectangle())
            .onContinuousHover { if case .active(let pt) = $0 { game.aimPoint = pt } }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in game.aimPoint = v.location }
                    .onEnded { _ in game.fire() }
            )

            HStack {
                Text("MOUSE AIM • CLICK FIRE • TOGGLE ZOOM")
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

    private func drawScene(ctx: inout GraphicsContext, size: CGSize) {
        // Dark night sky + distant skyline
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(colors: [Color(red: 0.03, green: 0.05, blue: 0.09), Color(red: 0.07, green: 0.03, blue: 0.06)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        let heights: [CGFloat] = [90, 140, 110, 185, 130, 75, 165, 120, 95, 155]
        let bw = size.width / CGFloat(heights.count)
        for (i, h) in heights.enumerated() {
            ctx.fill(Path(CGRect(x: CGFloat(i) * bw, y: size.height - h, width: bw - 2, height: h)),
                     with: .color(Color(red: 0.04, green: 0.04, blue: 0.06)))
        }

        // Targets
        for t in game.targets {
            let ratio = max(0, 1.0 - t.age / t.life)
            let col: Color = t.isBonus ? .cyan : Color(red: 0.98, green: 0.22, blue: 0.28)
            let rect = CGRect(x: t.x - t.radius, y: t.y - t.radius, width: t.radius * 2, height: t.radius * 2)
            ctx.fill(Path(ellipseIn: rect), with: .color(col.opacity(0.26)))
            ctx.stroke(Path(ellipseIn: rect), with: .color(col), lineWidth: 2.0)
            let inner = t.radius * 0.45
            ctx.fill(Path(ellipseIn: CGRect(x: t.x - inner, y: t.y - inner, width: inner * 2, height: inner * 2)), with: .color(col))
            // Life ring
            let lr = t.radius + 5
            ctx.stroke(Path(ellipseIn: CGRect(x: t.x - lr, y: t.y - lr, width: lr * 2, height: lr * 2)),
                       with: .color(.white.opacity(ratio * 0.45)), lineWidth: 1.0)
        }

        // Particles
        for p in game.fx {
            let a = max(0, 1.0 - p.age / 0.45)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)), with: .color(p.color.opacity(a)))
        }

        // Scope vignette / crosshair
        let pt = game.effectiveAim()
        let kick = CGFloat(game.recoil) * 10
        let cy = pt.y - kick
        let sr: CGFloat = game.zoomed ? 58 : 42
        let scopeCol = Color(red: 0.26, green: 1.0, blue: 0.36)
        ctx.stroke(Path(ellipseIn: CGRect(x: pt.x - sr, y: cy - sr, width: sr * 2, height: sr * 2)),
                   with: .color(scopeCol.opacity(0.85)), lineWidth: 2.0)
        var lines = Path()
        lines.move(to: CGPoint(x: pt.x - sr - 10, y: cy))
        lines.addLine(to: CGPoint(x: pt.x + sr + 10, y: cy))
        lines.move(to: CGPoint(x: pt.x, y: cy - sr - 10))
        lines.addLine(to: CGPoint(x: pt.x, y: cy + sr + 10))
        ctx.stroke(lines, with: .color(scopeCol.opacity(0.55)), lineWidth: 1.0)
        ctx.fill(Path(ellipseIn: CGRect(x: pt.x - 2, y: cy - 2, width: 4, height: 4)), with: .color(.red))
    }
}
