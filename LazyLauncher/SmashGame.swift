import AppKit
import Combine
import SwiftUI

struct SmashBlock: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var w: CGFloat
    var h: CGFloat
    var hp: Int
    var color: Color
    var alive: Bool = true
}

struct SmashShard: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
    var size: CGFloat
    var rot: Double
    var vrot: Double
    var color: Color
    var age: TimeInterval = 0
}

@MainActor
final class SmashEngine: ObservableObject {
    static let width: CGFloat = 456
    static let height: CGFloat = 382

    @Published var blocks: [SmashBlock] = []
    @Published var shards: [SmashShard] = []
    @Published var cursor = CGPoint(x: 228, y: 191)
    @Published var shattered = 0
    @Published var wave = 1
    @Published var waveFlash: Double = 0

    var soundEnabled = true
    private var timer: AnyCancellable?
    private var last = Date()
    private let palette: [Color] = [
        Color(red: 0.22, green: 0.92, blue: 1.0),
        Color(red: 0.98, green: 0.22, blue: 0.52),
        Color(red: 0.66, green: 0.44, blue: 1.0),
        Color(red: 0.26, green: 1.0, blue: 0.62)
    ]

    init() { buildWave() }

    func start() {
        last = Date()
        if blocks.isEmpty { buildWave() }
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
        wave = 1
        shattered = 0
        shards.removeAll()
        buildWave()
    }

    private func buildWave() {
        blocks.removeAll()
        let cols = 7
        let rows = min(7, 4 + (wave - 1) % 4)
        let bw: CGFloat = 54
        let bh: CGFloat = 26
        let gap: CGFloat = 6
        let totalW = CGFloat(cols) * bw + CGFloat(cols - 1) * gap
        let ox = (Self.width - totalW) / 2
        let oy: CGFloat = 52
        for r in 0..<rows {
            for c in 0..<cols {
                let col = palette[(r + c + wave) % palette.count]
                blocks.append(SmashBlock(
                    x: ox + CGFloat(c) * (bw + gap),
                    y: oy + CGFloat(r) * (bh + gap),
                    w: bw, h: bh, hp: 1, color: col
                ))
            }
        }
    }

    func smash(at pt: CGPoint, radius: CGFloat = 44) {
        cursor = pt
        var didHit = false
        for i in blocks.indices where blocks[i].alive {
            let b = blocks[i]
            let cx = b.x + b.w / 2
            let cy = b.y + b.h / 2
            if hypot(cx - pt.x, cy - pt.y) < radius + b.w * 0.35 {
                blocks[i].alive = false
                shattered += 1
                didHit = true
                spawnShards(from: b)
            }
        }
        if didHit {
            if soundEnabled { NSSound(named: .init("Glass"))?.play() }
            if !blocks.contains(where: { $0.alive }) {
                wave += 1
                waveFlash = 0.85
                buildWave()
            }
        }
    }

    private func spawnShards(from b: SmashBlock) {
        let cx = b.x + b.w / 2
        let cy = b.y + b.h / 2
        for _ in 0..<11 {
            let a = CGFloat.random(in: 0...(2 * .pi))
            let s = CGFloat.random(in: 65...210)
            shards.append(SmashShard(
                x: cx + CGFloat.random(in: -b.w * 0.35...b.w * 0.35),
                y: cy + CGFloat.random(in: -b.h * 0.35...b.h * 0.35),
                vx: cos(a) * s, vy: sin(a) * s - 40,
                size: CGFloat.random(in: 4...10),
                rot: Double.random(in: 0...(.pi * 2)),
                vrot: Double.random(in: -9...9),
                color: b.color
            ))
        }
    }

    private func tick() {
        let now = Date()
        let dt = min(now.timeIntervalSince(last), 0.04)
        last = now
        waveFlash = max(0, waveFlash - dt * 2.2)

        shards = shards.compactMap {
            var s = $0
            s.age += dt
            s.x += s.vx * CGFloat(dt)
            s.y += s.vy * CGFloat(dt)
            s.vy += 320 * CGFloat(dt)
            s.rot += s.vrot * dt
            return s.age < 0.95 ? s : nil
        }
    }
}

struct SmashHostView: View {
    @StateObject private var game = SmashEngine()
    @Binding var active: Bool
    @Binding var soundEnabled: Bool

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text("SHATTERED \(game.shattered)").foregroundColor(.cyan)
                Spacer()
                Text("WAVE \(game.wave)").foregroundColor(Color(red: 0.98, green: 0.28, blue: 0.62))
                Spacer()
                Text("LEFT \(game.blocks.filter { $0.alive }.count)").foregroundColor(.white.opacity(0.8))
            }
            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
            .padding(.horizontal, 8)

            ZStack {
                Canvas { ctx, size in
                    ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
                    for b in game.blocks where b.alive {
                        let r = CGRect(x: b.x, y: b.y, width: b.w, height: b.h)
                        ctx.fill(RoundedRectangle(cornerRadius: 4).path(in: r), with: .color(b.color.opacity(0.32)))
                        ctx.stroke(RoundedRectangle(cornerRadius: 4).path(in: r), with: .color(b.color.opacity(0.95)), lineWidth: 1.5)
                        ctx.fill(Path(CGRect(x: b.x + 5, y: b.y + 4, width: b.w - 10, height: 3)), with: .color(.white.opacity(0.45)))
                    }
                    for s in game.shards {
                        let a = max(0, 1.0 - s.age / 0.95)
                        var sc = ctx
                        sc.translateBy(x: s.x, y: s.y)
                        sc.rotate(by: .radians(s.rot))
                        sc.fill(Path(CGRect(x: -s.size / 2, y: -s.size / 2, width: s.size, height: s.size * 0.7)),
                                with: .color(s.color.opacity(a)))
                    }
                    // Shockwave ring under cursor
                    ctx.stroke(Path(ellipseIn: CGRect(x: game.cursor.x - 18, y: game.cursor.y - 18, width: 36, height: 36)),
                               with: .color(.white.opacity(0.45)), lineWidth: 1.2)
                }
                if game.waveFlash > 0.02 {
                    Color.white.opacity(game.waveFlash * 0.25).allowsHitTesting(false)
                }
            }
            .frame(width: SmashEngine.width, height: SmashEngine.height)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.16), lineWidth: 1))
            .contentShape(Rectangle())
            .onContinuousHover { if case .active(let pt) = $0 { game.cursor = pt } }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in game.smash(at: v.location, radius: 34) }
            )

            HStack {
                Text("CLICK OR DRAG TO SHATTER GLASS")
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
