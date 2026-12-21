import AppKit
import Combine
import SwiftUI

enum WashRelicKind: Int, CaseIterable, Identifiable {
    case car = 0
    case brick
    case van
    case garage
    case moto
    case tile
    case boat
    case deck
    case fountain
    case stairs
    case patio
    case driveway

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .car:      return "SPORTS CAR"
        case .brick:    return "GRAFFITI WALL"
        case .van:      return "CLASSIC VAN"
        case .garage:   return "GRAFFITI DOOR"
        case .moto:     return "MOTORCYCLE"
        case .tile:     return "SUBWAY TAG"
        case .boat:     return "FISHING BOAT"
        case .deck:     return "DECK GRAFFITI"
        case .fountain: return "FOUNTAIN"
        case .stairs:   return "STAIRS TAG"
        case .patio:    return "STONE PATIO"
        case .driveway: return "OIL & PAINT"
        }
    }

    var assetName: String {
        switch self {
        case .car:      return "pw_car"
        case .brick:    return "pw_brick"
        case .van:      return "pw_van"
        case .garage:   return "pw_garage"
        case .moto:     return "pw_moto"
        case .tile:     return "pw_tile"
        case .boat:     return "pw_boat"
        case .deck:     return "pw_deck"
        case .fountain: return "pw_fountain"
        case .stairs:   return "pw_stairs"
        case .patio:    return "pw_patio"
        case .driveway: return "pw_driveway"
        }
    }

    var isGraffiti: Bool {
        switch self {
        case .brick, .garage, .tile, .deck, .stairs, .driveway: return true
        default: return false
        }
    }

    var graffitiWord: String {
        switch self {
        case .brick:    return "WILD"
        case .garage:   return "BOOM"
        case .tile:     return "TAG!"
        case .deck:     return "FLOW"
        case .stairs:   return "INK"
        case .driveway: return "ART"
        default:        return ""
        }
    }

    /// Normalized bounding region (0..1) of the object so stains stick ONLY to the object, never the whole screen!
    var stainRegion: CGRect {
        switch self {
        case .car:      return CGRect(x: 0.08, y: 0.42, width: 0.84, height: 0.36)
        case .van:      return CGRect(x: 0.10, y: 0.28, width: 0.80, height: 0.50)
        case .moto:     return CGRect(x: 0.14, y: 0.30, width: 0.72, height: 0.52)
        case .boat:     return CGRect(x: 0.08, y: 0.36, width: 0.84, height: 0.36)
        case .fountain: return CGRect(x: 0.24, y: 0.18, width: 0.52, height: 0.70)
        case .patio:    return CGRect(x: 0.12, y: 0.16, width: 0.76, height: 0.68)
        default:        return CGRect(x: 0.06, y: 0.12, width: 0.88, height: 0.76)
        }
    }

    var dirtStyle: Int {
        switch self {
        case .car, .van, .moto: return 0
        case .boat, .fountain, .patio: return 1
        default: return 2
        }
    }
}

enum WashNozzle: String, CaseIterable, Identifiable {
    case fine  = "FINE"
    case wide  = "WIDE"
    case turbo = "TURBO"

    var id: String { rawValue }

    var radius: CGFloat {
        switch self {
        case .fine:  return 17
        case .wide:  return 31
        case .turbo: return 48
        }
    }

    var power: CGFloat {
        switch self {
        case .fine:  return 0.96
        case .wide:  return 0.84
        case .turbo: return 0.70
        }
    }

    var jetWidth: CGFloat {
        switch self {
        case .fine:  return 2.6
        case .wide:  return 5.4
        case .turbo: return 8.2
        }
    }
}

struct WashParticle: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
    var size: CGFloat
    var color: Color
    var age: TimeInterval = 0
    var life: TimeInterval
}

struct WashSparkle: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var size: CGFloat
    var phase: Double
}

@MainActor
final class SoulWashEngine: ObservableObject {
    static let width: CGFloat = 456
    static let height: CGFloat = 382
    private static let maskW = 456
    private static let maskH = 382
    private static let gridW = 64
    private static let gridH = 54

    @Published var relic: WashRelicKind = .car
    @Published var nozzle: WashNozzle = .wide
    @Published var cursor = CGPoint(x: 228, y: 185)
    @Published var isSpraying = false
    @Published var cleanPercent: Double = 0
    @Published var isComplete = false
    @Published var grimeImage: CGImage?
    @Published var particles: [WashParticle] = []
    @Published var sparkles: [WashSparkle] = []
    @Published var flashAlpha: Double = 0
    @Published var animTime: TimeInterval = 0
    @Published var relicImage: NSImage?

    var soundEnabled = true
    var customImageLoader: ((String) -> NSImage?)?

    private var grimeContext: CGContext?
    private var grimeCells: [Float] = []
    private var activeMask: [Bool] = []
    private var activeCellCount: Int = 1
    private var lastSprayPoint: CGPoint?
    private var timer: AnyCancellable?
    private var lastTick = Date()
    private var soundAccum: TimeInterval = 0
    private var kd: Any?

    init(autoLoad: Bool = false) {
        if autoLoad { loadRelic(.car) }
    }

    func start() {
        lastTick = Date()
        if relicImage == nil || grimeContext == nil {
            loadRelic(relic)
        }
        timer?.cancel()
        timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect().sink { [weak self] _ in
            self?.tick()
        }
        if kd == nil {
            kd = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                guard let self, !AIBridgeController.shared.isTypingInChat else { return e }
                switch e.keyCode {
                case 18: self.nozzle = .fine; return nil
                case 19: self.nozzle = .wide; return nil
                case 20: self.nozzle = .turbo; return nil
                case 15: self.reset(); return nil
                case 49: if self.isComplete { self.nextRelic() }; return nil
                case 53: ArcadeWindowController.shared.hide(); return nil
                default: return e
                }
            }
        }
    }

    /// Releases bitmaps immediately when hidden or switching games to keep RAM footprint near zero.
    func stop() {
        timer?.cancel()
        timer = nil
        isSpraying = false
        lastSprayPoint = nil
        particles.removeAll()
        sparkles.removeAll()
        grimeContext = nil
        grimeImage = nil
        relicImage = nil
        grimeCells.removeAll()
        if let kd { NSEvent.removeMonitor(kd); self.kd = nil }
    }

    func nextRelic() {
        let all = WashRelicKind.allCases
        loadRelic(all[(relic.rawValue + 1) % all.count])
    }

    func prevRelic() {
        let all = WashRelicKind.allCases
        loadRelic(all[(relic.rawValue - 1 + all.count) % all.count])
    }

    func reset() {
        loadRelic(relic)
    }

    func loadRelic(_ kind: WashRelicKind) {
        relic = kind
        isComplete = false
        isSpraying = false
        lastSprayPoint = nil
        cleanPercent = 0
        particles.removeAll()
        sparkles.removeAll()
        flashAlpha = 0

        // Only keep the single active scene decoded in memory
        relicImage = customImageLoader?(kind.assetName) ?? NSImage(named: kind.assetName)
        buildGrimeLayer(for: kind, seed: kind.rawValue * 97 + 29)
    }

    private func buildGrimeLayer(for kind: WashRelicKind, seed: Int) {
        let w = Self.maskW
        let h = Self.maskH
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }

        ctx.translateBy(x: 0, y: CGFloat(h))
        ctx.scaleBy(x: 1, y: -1)
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))

        var rng = SeededRNG(state: UInt64(seed &* 2654435761))

        if kind.isGraffiti {
            paintGraffitiOverlay(in: ctx, kind: kind, w: w, h: h, rng: &rng)
        } else {
            paintLocalizedStains(in: ctx, kind: kind, w: w, h: h, rng: &rng)
        }

        // Sample actual painted alpha into our coverage grid so the player ONLY cleans actual stains/graffiti!
        activeMask = Array(repeating: false, count: Self.gridW * Self.gridH)
        grimeCells = Array(repeating: 0, count: Self.gridW * Self.gridH)
        var dirtyCount = 0
        if let rawCG = ctx.makeImage(),
           let sampleCtx = CGContext(data: nil, width: Self.gridW, height: Self.gridH,
                                     bitsPerComponent: 8, bytesPerRow: Self.gridW * 4,
                                     space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            sampleCtx.draw(rawCG, in: CGRect(x: 0, y: 0, width: Self.gridW, height: Self.gridH))
            if let ptr = sampleCtx.data?.assumingMemoryBound(to: UInt8.self) {
                for gy in 0..<Self.gridH {
                    for gx in 0..<Self.gridW {
                        // Flip Y back to match SwiftUI top-left coords
                        let sy = Self.gridH - 1 - gy
                        let alpha = ptr[(sy * Self.gridW + gx) * 4 + 3]
                        let idx = gy * Self.gridW + gx
                        if alpha > 24 {
                            activeMask[idx] = true
                            grimeCells[idx] = 1.0
                            dirtyCount += 1
                        }
                    }
                }
            }
        }
        activeCellCount = max(1, dirtyCount)
        grimeContext = ctx
        grimeImage = ctx.makeImage()
    }

    private func paintLocalizedStains(in ctx: CGContext, kind: WashRelicKind, w: Int, h: Int, rng: inout SeededRNG) {
        let cs = CGColorSpaceCreateDeviceRGB()
        let nr = kind.stainRegion
        let region = CGRect(x: nr.minX * CGFloat(w), y: nr.minY * CGFloat(h),
                            width: nr.width * CGFloat(w), height: nr.height * CGFloat(h))
        let style = kind.dirtStyle

        // Organic clusters of mud/grease/moss patches ONLY inside the object region
        for _ in 0..<18 {
            let cx = region.minX + rng.nextCGFloat() * region.width
            let cy = region.minY + rng.nextCGFloat() * region.height
            let clusterR = 16 + rng.nextCGFloat() * 34
            for _ in 0..<5 {
                let x = cx + (rng.nextCGFloat() - 0.5) * clusterR
                let y = cy + (rng.nextCGFloat() - 0.5) * clusterR * 0.7
                let r = 12 + rng.nextCGFloat() * 26
                let t = rng.nextCGFloat()
                let (cr, cg, cb, ca): (CGFloat, CGFloat, CGFloat, CGFloat)
                if style == 1 {
                    if t < 0.52 { (cr, cg, cb, ca) = (0.14, 0.24, 0.10, 0.76) }
                    else { (cr, cg, cb, ca) = (0.26, 0.19, 0.11, 0.72) }
                } else {
                    if t < 0.55 { (cr, cg, cb, ca) = (0.24, 0.16, 0.10, 0.80) }
                    else if t < 0.82 { (cr, cg, cb, ca) = (0.14, 0.10, 0.07, 0.78) }
                    else { (cr, cg, cb, ca) = (0.34, 0.25, 0.15, 0.68) }
                }
                let colors = [
                    CGColor(red: cr, green: cg, blue: cb, alpha: ca),
                    CGColor(red: cr, green: cg, blue: cb, alpha: ca * 0.55),
                    CGColor(red: cr, green: cg, blue: cb, alpha: 0)
                ] as CFArray
                if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 0.58, 1.0]) {
                    let pt = CGPoint(x: x, y: y)
                    ctx.drawRadialGradient(grad, startCenter: pt, startRadius: 0, endCenter: pt, endRadius: r, options: [])
                }
            }
        }

        // Splash droplets around the stains for tactile realism
        for _ in 0..<240 {
            let x = region.minX + rng.nextCGFloat() * region.width
            let y = region.minY + rng.nextCGFloat() * region.height
            let s = 1.4 + rng.nextCGFloat() * 4.2
            ctx.setFillColor(style == 1
                ? CGColor(red: 0.16, green: 0.22, blue: 0.10, alpha: 0.72)
                : CGColor(red: 0.22, green: 0.15, blue: 0.09, alpha: 0.74))
            ctx.fillEllipse(in: CGRect(x: x, y: y, width: s, height: s * 0.9))
        }
    }

    private func paintGraffitiOverlay(in ctx: CGContext, kind: WashRelicKind, w: Int, h: Int, rng: inout SeededRNG) {
        let cs = CGColorSpaceCreateDeviceRGB()
        let palettes: [[NSColor]] = [
            [NSColor(red: 0.98, green: 0.14, blue: 0.42, alpha: 0.96), NSColor(red: 0.14, green: 0.92, blue: 1.0, alpha: 0.94)],
            [NSColor(red: 1.0, green: 0.78, blue: 0.10, alpha: 0.96), NSColor(red: 0.62, green: 0.18, blue: 0.98, alpha: 0.94)],
            [NSColor(red: 0.18, green: 0.98, blue: 0.42, alpha: 0.96), NSColor(red: 0.98, green: 0.18, blue: 0.66, alpha: 0.94)]
        ]
        let pal = palettes[kind.rawValue % palettes.count]
        let primary = pal[0]
        let secondary = pal[1]

        // Soft spray-paint halo behind the tag
        for _ in 0..<18 {
            let x = 70 + rng.nextCGFloat() * CGFloat(w - 140)
            let y = 85 + rng.nextCGFloat() * CGFloat(h - 170)
            let r = 28 + rng.nextCGFloat() * 54
            let c = (rng.nextCGFloat() < 0.5 ? primary : secondary).cgColor
            let colors = [c.copy(alpha: 0.48)!, c.copy(alpha: 0.18)!, c.copy(alpha: 0)!] as CFArray
            if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 0.5, 1.0]) {
                let pt = CGPoint(x: x, y: y)
                ctx.drawRadialGradient(grad, startCenter: pt, startRadius: 0, endCenter: pt, endRadius: r, options: [])
            }
        }

        // Bold spray-paint throw-up text with thick black outline
        ctx.saveGState()
        let word = kind.graffitiWord as NSString
        let font = NSFont(name: "Marker Felt Wide", size: 96)
            ?? NSFont.systemFont(ofSize: 92, weight: .black)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
        let angle = CGFloat(-0.08 + rng.nextCGFloat() * 0.16)
        ctx.translateBy(x: CGFloat(w) / 2, y: CGFloat(h) / 2 - 10)
        ctx.rotate(by: angle)
        let attrsOutline: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.black,
            .strokeColor: NSColor.black,
            .strokeWidth: -10
        ]
        let attrsFill: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: primary,
            .strokeColor: secondary,
            .strokeWidth: -3.5
        ]
        let sz = word.size(withAttributes: attrsOutline)
        let drawPt = CGPoint(x: -sz.width / 2, y: -sz.height / 2)
        word.draw(at: CGPoint(x: drawPt.x + 5, y: drawPt.y + 6), withAttributes: attrsOutline)
        word.draw(at: drawPt, withAttributes: attrsFill)
        NSGraphicsContext.restoreGraphicsState()
        ctx.restoreGState()

        // Classic vertical paint drips hanging from the graffiti
        for _ in 0..<28 {
            let x = 75 + rng.nextCGFloat() * CGFloat(w - 150)
            let y0 = 155 + rng.nextCGFloat() * 80
            let len = 25 + rng.nextCGFloat() * 95
            let dw = 2.6 + rng.nextCGFloat() * 5.2
            let dc = (rng.nextCGFloat() < 0.65 ? primary : secondary).cgColor
            ctx.setFillColor(dc)
            ctx.fill(CGRect(x: x - dw / 2, y: y0, width: dw, height: len))
            ctx.fillEllipse(in: CGRect(x: x - dw * 0.72, y: y0 + len - dw, width: dw * 1.44, height: dw * 1.6))
        }

        // Extra spray splatters
        for _ in 0..<180 {
            let x = 50 + rng.nextCGFloat() * CGFloat(w - 100)
            let y = 55 + rng.nextCGFloat() * CGFloat(h - 110)
            let s = 2.0 + rng.nextCGFloat() * 6.0
            ctx.setFillColor((rng.nextCGFloat() < 0.55 ? primary : secondary).cgColor)
            ctx.fillEllipse(in: CGRect(x: x, y: y, width: s, height: s))
        }
    }

    func updateSpray(at pt: CGPoint, spraying: Bool) {
        cursor = CGPoint(x: min(max(pt.x, 8), Self.width - 8), y: min(max(pt.y, 8), Self.height - 8))
        isSpraying = spraying
        guard spraying, !isComplete else {
            lastSprayPoint = nil
            return
        }

        let from = lastSprayPoint ?? cursor
        let dist = hypot(cursor.x - from.x, cursor.y - from.y)
        let stepSize = max(6, nozzle.radius * 0.35)
        let steps = max(1, Int(dist / stepSize))
        for i in 0...steps {
            let t = steps == 0 ? 1 : CGFloat(i) / CGFloat(steps)
            let p = CGPoint(x: from.x + (cursor.x - from.x) * t, y: from.y + (cursor.y - from.y) * t)
            eraseGrime(at: p, emitParticles: i == steps)
        }
        lastSprayPoint = cursor
        grimeImage = grimeContext?.makeImage()
        recomputeCleanPercent()
    }

    func endSpray() {
        isSpraying = false
        lastSprayPoint = nil
    }

    private func eraseGrime(at pt: CGPoint, emitParticles: Bool) {
        guard let ctx = grimeContext else { return }
        let r = nozzle.radius
        let power = nozzle.power

        ctx.saveGState()
        ctx.setBlendMode(.destinationOut)
        let cs = CGColorSpaceCreateDeviceRGB()
        let colors = [
            CGColor(red: 1, green: 1, blue: 1, alpha: power),
            CGColor(red: 1, green: 1, blue: 1, alpha: power * 0.72),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 0.60, 1.0]) {
            ctx.drawRadialGradient(grad, startCenter: pt, startRadius: 0, endCenter: pt, endRadius: r, options: [])
        }
        ctx.restoreGState()

        let minGX = max(0, Int((pt.x - r) / Self.width * CGFloat(Self.gridW)))
        let maxGX = min(Self.gridW - 1, Int((pt.x + r) / Self.width * CGFloat(Self.gridW)))
        let minGY = max(0, Int((pt.y - r) / Self.height * CGFloat(Self.gridH)))
        let maxGY = min(Self.gridH - 1, Int((pt.y + r) / Self.height * CGFloat(Self.gridH)))

        var didRemove = false
        for gy in minGY...maxGY {
            for gx in minGX...maxGX {
                let idx = gy * Self.gridW + gx
                guard idx < grimeCells.count, idx < activeMask.count, activeMask[idx], grimeCells[idx] > 0.02 else { continue }
                let cx = (CGFloat(gx) + 0.5) / CGFloat(Self.gridW) * Self.width
                let cy = (CGFloat(gy) + 0.5) / CGFloat(Self.gridH) * Self.height
                let d = hypot(cx - pt.x, cy - pt.y)
                if d < r {
                    let falloff = Float(1.0 - (d / r) * 0.5)
                    let prev = grimeCells[idx]
                    grimeCells[idx] = max(0, prev - Float(power) * falloff * 0.94)
                    if prev > 0.25 && grimeCells[idx] <= 0.25 { didRemove = true }
                }
            }
        }

        if emitParticles && particles.count < 110 {
            let count = didRemove ? 7 : 3
            for i in 0..<count {
                let angle = CGFloat.random(in: 0...(2 * .pi))
                let speed = CGFloat.random(in: 42...135)
                let isMud = i % 3 == 0 && didRemove
                particles.append(WashParticle(
                    x: pt.x + CGFloat.random(in: -r * 0.35...r * 0.35),
                    y: pt.y + CGFloat.random(in: -r * 0.35...r * 0.35),
                    vx: cos(angle) * speed,
                    vy: sin(angle) * speed + (isMud ? 65 : -20),
                    size: isMud ? CGFloat.random(in: 2.2...4.0) : CGFloat.random(in: 1.8...3.4),
                    color: isMud
                        ? Color(red: 0.32, green: 0.24, blue: 0.16).opacity(0.84)
                        : (i % 2 == 0
                           ? Color(red: 0.72, green: 0.94, blue: 1.0).opacity(0.92)
                           : Color.white.opacity(0.86)),
                    life: isMud ? 0.36 : 0.24
                ))
            }
        }
    }

    private func recomputeCleanPercent() {
        guard !grimeCells.isEmpty else { return }
        var remaining: Float = 0
        for i in 0..<grimeCells.count where i < activeMask.count && activeMask[i] {
            remaining += grimeCells[i]
        }
        let ratio = 1.0 - Double(remaining) / Double(activeCellCount)
        cleanPercent = min(100, max(0, ratio * 100))

        if cleanPercent >= 94.0 && !isComplete {
            completeRelic()
        }
    }

    private func completeRelic() {
        isComplete = true
        isSpraying = false
        cleanPercent = 100
        flashAlpha = 0.90
        if let ctx = grimeContext {
            ctx.clear(CGRect(x: 0, y: 0, width: Self.maskW, height: Self.maskH))
            grimeImage = ctx.makeImage()
        }
        sparkles = (0..<18).map { i in
            WashSparkle(
                x: CGFloat.random(in: 60...(Self.width - 60)),
                y: CGFloat.random(in: 40...(Self.height - 55)),
                size: CGFloat.random(in: 3.5...7.5),
                phase: Double(i) * 0.45
            )
        }
        if soundEnabled { NSSound(named: .init("Glass"))?.play() }
    }

    private func tick() {
        let now = Date()
        let dt = min(now.timeIntervalSince(lastTick), 0.04)
        lastTick = now
        animTime += dt
        if flashAlpha > 0 { flashAlpha = max(0, flashAlpha - dt * 2.2) }

        if isSpraying && !isComplete {
            soundAccum += dt
            if soundAccum > 0.09 {
                soundAccum = 0
                if soundEnabled { NSSound(named: .init("Submarine"))?.play() }
            }
            if particles.count < 100 {
                particles.append(WashParticle(
                    x: cursor.x + CGFloat.random(in: -5...5),
                    y: cursor.y + CGFloat.random(in: -5...5),
                    vx: CGFloat.random(in: -65...65),
                    vy: CGFloat.random(in: -85...25),
                    size: CGFloat.random(in: 1.8...3.2),
                    color: Color(red: 0.72, green: 0.95, blue: 1.0).opacity(0.82),
                    life: 0.22
                ))
            }
        }

        particles = particles.compactMap {
            var p = $0
            p.age += dt
            p.x += p.vx * CGFloat(dt)
            p.y += p.vy * CGFloat(dt)
            p.vy += 240 * CGFloat(dt)
            return p.age < p.life ? p : nil
        }
    }
}

private struct SeededRNG {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
    mutating func nextCGFloat() -> CGFloat {
        CGFloat((next() >> 33) & 0xFFFF) / CGFloat(0xFFFF)
    }
}

struct SoulWashArcadeView: View {
    @ObservedObject var game: SoulWashEngine
    @Binding var active: Bool
    @Binding var soundEnabled: Bool

    var body: some View {
        VStack(spacing: 4) {
            hudBar
            playfieldView
            footerBar
        }
        .onAppear {
            game.soundEnabled = soundEnabled
            if active { game.start() }
        }
        .onDisappear { game.stop() }
        .onChange(of: active) { _, on in if on { game.start() } else { game.stop() } }
        .onChange(of: soundEnabled) { _, s in game.soundEnabled = s }
    }

    private var hudBar: some View {
        HStack(spacing: 6) {
            Text("\(game.relic.rawValue + 1)/12 \(game.relic.title)")
                .foregroundColor(.white.opacity(0.92))
                .lineLimit(1)

            Spacer(minLength: 4)

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color.white.opacity(0.14))
                    .frame(width: 78, height: 8)
                RoundedRectangle(cornerRadius: 3)
                    .fill(game.isComplete
                          ? Color(red: 0.24, green: 1.0, blue: 0.42)
                          : Color(red: 0.36, green: 0.92, blue: 1.0))
                    .frame(width: max(2, 78 * CGFloat(game.cleanPercent / 100.0)), height: 8)
            }

            Text(String(format: "%3.0f%%", game.cleanPercent))
                .foregroundColor(game.isComplete
                                 ? Color(red: 0.24, green: 1.0, blue: 0.42)
                                 : Color(red: 0.46, green: 0.95, blue: 1.0))
                .frame(width: 34, alignment: .trailing)

            HStack(spacing: 3) {
                ForEach(WashNozzle.allCases) { nz in
                    let on = game.nozzle == nz
                    Button { game.nozzle = nz } label: {
                        Text(nz.rawValue)
                            .font(.system(size: 8.2, weight: .bold, design: .monospaced))
                            .foregroundColor(on ? .black : .white.opacity(0.75))
                            .frame(width: 36, height: 18)
                            .background(on ? Color(red: 0.46, green: 0.95, blue: 1.0) : Color.white.opacity(0.10))
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .font(.system(size: 9.8, weight: .bold, design: .monospaced))
        .padding(.horizontal, 6)
    }

    private var playfieldView: some View {
        ZStack {
            Color.black

            if let img = game.relicImage {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: SoulWashEngine.width, height: SoulWashEngine.height)
                    .clipped()
            }

            if let grime = game.grimeImage {
                Image(decorative: grime, scale: 1.0, orientation: .up)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: SoulWashEngine.width, height: SoulWashEngine.height)
            }

            Canvas { ctx, size in
                drawOverlay(ctx: &ctx, size: size)
            }
            .allowsHitTesting(false)

            if game.flashAlpha > 0.01 {
                Color.white.opacity(game.flashAlpha * 0.50).allowsHitTesting(false)
            }

            if game.isComplete {
                completeOverlay
            }
        }
        .frame(width: SoulWashEngine.width, height: SoulWashEngine.height)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.16), lineWidth: 1))
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            if case .active(let pt) = phase { game.cursor = pt }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in game.updateSpray(at: v.location, spraying: true) }
                .onEnded { _ in game.endSpray() }
        )
    }

    private func drawOverlay(ctx: inout GraphicsContext, size: CGSize) {
        let nozzleOrigin = CGPoint(x: size.width / 2, y: size.height + 6)
        let target = game.cursor

        if game.isSpraying && !game.isComplete {
            let dx = target.x - nozzleOrigin.x
            let dy = target.y - nozzleOrigin.y
            let len = max(1, hypot(dx, dy))
            let nx = -dy / len
            let ny = dx / len
            let spread = game.nozzle.radius * 0.58

            var cone = Path()
            cone.move(to: nozzleOrigin)
            cone.addLine(to: CGPoint(x: target.x + nx * spread, y: target.y + ny * spread))
            cone.addLine(to: CGPoint(x: target.x - nx * spread, y: target.y - ny * spread))
            cone.closeSubpath()
            ctx.fill(cone, with: .color(Color(red: 0.55, green: 0.92, blue: 1.0).opacity(0.18)))

            var jet = Path()
            jet.move(to: nozzleOrigin)
            jet.addLine(to: target)
            ctx.stroke(jet, with: .color(Color(red: 0.42, green: 0.92, blue: 1.0).opacity(0.65)),
                       style: StrokeStyle(lineWidth: game.nozzle.jetWidth * 2.1, lineCap: .round))
            ctx.stroke(jet, with: .color(Color.white.opacity(0.95)),
                       style: StrokeStyle(lineWidth: max(1.6, game.nozzle.jetWidth * 0.72), lineCap: .round))

            let rr = game.nozzle.radius * 0.78
            let foamRect = CGRect(x: target.x - rr, y: target.y - rr, width: rr * 2, height: rr * 2)
            ctx.fill(Path(ellipseIn: foamRect), with: .color(Color(red: 0.80, green: 0.97, blue: 1.0).opacity(0.24)))
            ctx.stroke(Path(ellipseIn: foamRect), with: .color(Color.white.opacity(0.72)), lineWidth: 1.2)
        }

        if !game.isComplete {
            let r = game.nozzle.radius
            let ring = Path(ellipseIn: CGRect(x: target.x - r, y: target.y - r, width: r * 2, height: r * 2))
            let ringColor = Color(red: 0.62, green: 0.96, blue: 1.0).opacity(game.isSpraying ? 0.9 : 0.52)
            ctx.stroke(ring, with: .color(ringColor), style: StrokeStyle(lineWidth: 1.1, dash: game.isSpraying ? [] : [4, 3]))
        }

        let wandAngle = atan2(target.y - nozzleOrigin.y, target.x - nozzleOrigin.x)
        var wandCtx = ctx
        wandCtx.translateBy(x: size.width / 2, y: size.height - 2)
        wandCtx.rotate(by: .radians(wandAngle + .pi / 2))
        let wandBody = RoundedRectangle(cornerRadius: 2.5).path(in: CGRect(x: -5.5, y: -14, width: 11, height: 22))
        wandCtx.fill(wandBody, with: .color(Color(red: 0.24, green: 0.28, blue: 0.32)))
        wandCtx.stroke(wandBody, with: .color(Color.white.opacity(0.45)), lineWidth: 1)
        let tip = Path(CGRect(x: -3.2, y: -20, width: 6.4, height: 7))
        wandCtx.fill(tip, with: .color(Color(red: 0.48, green: 0.94, blue: 1.0)))

        for p in game.particles {
            let alpha = max(0, 1.0 - p.age / p.life)
            let pRect = CGRect(x: p.x - p.size / 2, y: p.y - p.size / 2, width: p.size, height: p.size)
            ctx.fill(Path(ellipseIn: pRect), with: .color(p.color.opacity(alpha)))
        }

        if game.isComplete {
            for s in game.sparkles {
                let tw = 0.45 + 0.55 * sin(game.animTime * 4.5 + s.phase)
                let d = s.size * tw
                var star = Path()
                star.move(to: CGPoint(x: s.x, y: s.y - d))
                star.addLine(to: CGPoint(x: s.x, y: s.y + d))
                star.move(to: CGPoint(x: s.x - d, y: s.y))
                star.addLine(to: CGPoint(x: s.x + d, y: s.y))
                ctx.stroke(star, with: .color(Color.white.opacity(0.9 * tw)), lineWidth: 1.4)
            }
        }
    }

    private var completeOverlay: some View {
        VStack(spacing: 8) {
            Text("SPOTLESS!")
                .font(.system(size: 20, weight: .black, design: .monospaced))
                .foregroundColor(Color(red: 0.24, green: 1.0, blue: 0.46))
            Text("100% CLEAN • \(game.relic.title)")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.9))
            Button { game.nextRelic() } label: {
                Text("NEXT JOB")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(.black)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color(red: 0.24, green: 1.0, blue: 0.46))
                    .cornerRadius(6)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(Color.black.opacity(0.84))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(red: 0.24, green: 1.0, blue: 0.46).opacity(0.55), lineWidth: 1))
        .cornerRadius(12)
    }

    private var footerBar: some View {
        HStack(spacing: 6) {
            Text("HOLD & DRAG TO WASH • 12 SCENARIOS")
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.58))
            Spacer()
            Button { game.prevRelic() } label: {
                Text("PREV")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.88))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Color.white.opacity(0.12)).cornerRadius(4)
            }.buttonStyle(.plain)
            Button { game.nextRelic() } label: {
                Text("NEXT")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.88))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Color.white.opacity(0.12)).cornerRadius(4)
            }.buttonStyle(.plain)
            Button { game.reset() } label: {
                Text("RESET")
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.88))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(Color.white.opacity(0.12)).cornerRadius(4)
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
    }
}

struct SoulWashHostView: View {
    @StateObject private var game = SoulWashEngine()
    @Binding var active: Bool
    @Binding var soundEnabled: Bool

    var body: some View {
        SoulWashArcadeView(game: game, active: $active, soundEnabled: $soundEnabled)
    }
}
