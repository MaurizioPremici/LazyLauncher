import AppKit
import Combine
import SwiftUI

enum ArcadeGameKind: String, CaseIterable, Identifiable {
    case invaders = "Invaders"
    case deadWave = "Dead Wave"
    case glitchZ = "HUMAN.EXE"
    case doom = "DOOM 3D"
    case soulWash = "PowerWash"
    case sniper = "Sniper"
    case smash = "Smash"
    case turret = "Turret"
    case harmonies = "Harmonies"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .invaders:  return "Inv"
        case .deadWave:  return "Dead"
        case .glitchZ:   return "Gltch"
        case .doom:      return "DOOM"
        case .soulWash:  return "Wash"
        case .sniper:    return "Snip"
        case .smash:     return "Smsh"
        case .turret:    return "Turr"
        case .harmonies: return "Harm"
        }
    }

    var symbol: String {
        switch self {
        case .invaders:  return "sparkles"
        case .deadWave:  return "scope"
        case .glitchZ:   return "bolt.horizontal.fill"
        case .doom:      return "flame.fill"
        case .soulWash:  return "drop.fill"
        case .sniper:    return "viewfinder"
        case .smash:     return "square.grid.2x2.fill"
        case .turret:    return "dot.radiowaves.left.and.right"
        case .harmonies: return "waveform.circle"
        }
    }
}

@MainActor
final class ArcadeWindowController: NSObject, NSWindowDelegate {
    static let shared = ArcadeWindowController()
    static let defaultSize = NSSize(width: 484, height: 514)
    static let frameKey = "LazyLauncher.Arcade.WindowFrameV5"
    private var panel: NSPanel?
    private var globalClickMonitor: Any?
    private var isVisible = false

    private override init() { super.init() }

    func toggle(near anchorFrame: NSRect? = nil, game: ArcadeGameKind? = nil) {
        if isVisible { hide() } else { show(near: anchorFrame, game: game) }
    }

    func show(near anchorFrame: NSRect? = nil, game: ArcadeGameKind? = nil) {
        if let game { ArcadeHubState.shared.selectedGame = game }
        if panel == nil {
            let view = ArcadeHubView(onClose: { [weak self] in self?.hide() })
            let hosting = NSHostingController(rootView: view)
            let p = NSPanel(
                contentRect: NSRect(origin: .zero, size: Self.defaultSize),
                styleMask: [.titled, .fullSizeContentView, .resizable, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.standardWindowButton(.closeButton)?.isHidden = true
            p.standardWindowButton(.miniaturizeButton)?.isHidden = true
            p.standardWindowButton(.zoomButton)?.isHidden = true
            p.isMovableByWindowBackground = false
            p.backgroundColor = .clear
            p.isOpaque = false
            p.hasShadow = true
            p.minSize = NSSize(width: 380, height: 404)
            p.maxSize = NSSize(width: 1120, height: 1180)
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.appearance = NSAppearance(named: .darkAqua)
            p.contentViewController = hosting
            p.delegate = self
            p.isReleasedWhenClosed = false
            self.panel = p
        }

        guard let panel else { return }
        // If caller didn't pass anchorFrame (e.g. from LauncherManager/status menu), auto-find the floating betterDock bar!
        let resolvedAnchor: NSRect? = anchorFrame ?? NSApp.windows.first(where: { win in
            win !== panel && win.isVisible && win is NSPanel && win.frame.width > 120 && win.frame.height < 140
        })?.frame

        let targetScreen = resolvedAnchor.flatMap { anchor in
            NSScreen.screens.first(where: { $0.frame.intersects(anchor) })
        } ?? NSScreen.main ?? NSScreen.screens.first

        if let saved = loadSavedFrame(), let screen = targetScreen {
            panel.setFrame(clamped(saved, inside: screen.visibleFrame), display: true)
        } else if let anchor = resolvedAnchor, let screen = targetScreen {
            let vf = screen.visibleFrame
            let size = Self.defaultSize
            // Place centered directly ABOVE the dock bar!
            var y = anchor.maxY + 8
            if y + size.height > vf.maxY - 6 {
                y = anchor.minY - size.height - 8
            }
            let x = anchor.midX - size.width / 2
            panel.setFrame(clamped(NSRect(origin: NSPoint(x: x, y: y), size: size), inside: vf), display: true)
        } else if let screen = targetScreen {
            let vf = screen.visibleFrame
            let size = Self.defaultSize
            let origin = NSPoint(
                x: vf.midX - size.width / 2,
                y: vf.minY + 14
            )
            panel.setFrame(NSRect(origin: origin, size: size), display: true)
        } else {
            panel.setContentSize(Self.defaultSize)
            panel.center()
        }

        isVisible = true
        ArcadeHubState.shared.selectedGame = .invaders
        ArcadeHubState.shared.isActive = true
        ArcadeHubState.shared.glitchID &+= 1
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        installOutsideClickMonitor()
    }

    func beginDrag() {
        guard let panel, let event = NSApp.currentEvent else { return }
        panel.performDrag(with: event)
    }

    func resetFrame() {
        guard let panel, let screen = panel.screen ?? NSScreen.main else { return }
        UserDefaults.standard.removeObject(forKey: Self.frameKey)
        let vf = screen.visibleFrame
        let origin = NSPoint(x: vf.midX - Self.defaultSize.width / 2, y: vf.midY - Self.defaultSize.height / 2)
        panel.setFrame(NSRect(origin: origin, size: Self.defaultSize), display: true, animate: true)
    }

    func hide() {
        saveFrame()
        isVisible = false
        ArcadeHubState.shared.isActive = false
        removeOutsideClickMonitor()
        panel?.orderOut(nil)
    }

    func windowDidResignKey(_ notification: Notification) { hide() }
    func windowDidMove(_ notification: Notification) { saveFrame() }
    func windowDidResize(_ notification: Notification) { saveFrame() }

    private func saveFrame() {
        guard let panel, isVisible else { return }
        UserDefaults.standard.set(NSStringFromRect(panel.frame), forKey: Self.frameKey)
    }

    private func loadSavedFrame() -> NSRect? {
        guard let str = UserDefaults.standard.string(forKey: Self.frameKey) else { return nil }
        let r = NSRectFromString(str)
        guard r.width >= 360 && r.height >= 380 else { return nil }
        return r
    }

    private func clamped(_ r: NSRect, inside vf: NSRect) -> NSRect {
        let w = min(r.width, vf.width - 20)
        let h = min(r.height, vf.height - 20)
        let x = min(max(r.origin.x, vf.minX + 10), vf.maxX - w - 10)
        let y = min(max(r.origin.y, vf.minY + 10), vf.maxY - h - 10)
        return NSRect(x: x, y: y, width: w, height: h)
    }

    private func installOutsideClickMonitor() {
        removeOutsideClickMonitor()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, let panel = self.panel, self.isVisible else { return }
            if !panel.frame.contains(NSEvent.mouseLocation) {
                Task { @MainActor in self.hide() }
            }
        }
    }

    private func removeOutsideClickMonitor() {
        if let m = globalClickMonitor { NSEvent.removeMonitor(m); globalClickMonitor = nil }
    }
}

@MainActor
final class ArcadeHubState: ObservableObject {
    static let shared = ArcadeHubState()
    @Published var selectedGame: ArcadeGameKind = .invaders
    @Published var isActive: Bool = false
    @Published var soundEnabled: Bool = false
    @Published var glitchID: Int = 0
    @Published var tvShake: CGFloat = 0

    func bumpTVShake(_ amount: CGFloat) {
        let clamped = min(7.0, max(tvShake, amount))
        tvShake = clamped
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) { [weak self] in
            guard let self else { return }
            withAnimation(.spring(response: 0.24, dampingFraction: 0.35)) {
                self.tvShake = 0
            }
        }
    }
}

struct ArcadeHubView: View {
    @ObservedObject private var hub = ArcadeHubState.shared
    let onClose: () -> Void
    @State private var beamProgress: CGFloat = 1.0
    @State private var staticPhase: CGFloat = 0
    @State private var glitchPhase: CGFloat = 0
    @State private var glitchJitter: CGFloat = 0
    @State private var glitchY: CGFloat = 0
    @State private var staticFrame: CGImage?
    @State private var humY: CGFloat = 0
    @State private var staticTick = 0
    private let staticTimer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()

    var body: some View {
        GeometryReader { geo in
            let baseW: CGFloat = 484
            let baseH: CGFloat = 514
            let scale = min(geo.size.width / baseW, geo.size.height / baseH)

            ZStack {
                Color.black
                hubContent(baseW: baseW, baseH: baseH)
                    .scaleEffect(scale)
                    .offset(x: glitchJitter, y: glitchY)
                    .frame(width: geo.size.width, height: geo.size.height)

                if staticPhase > 0.01, let noise = staticFrame {
                    Image(decorative: noise, scale: 1.0, orientation: .up)
                        .interpolation(.none)
                        .resizable()
                        .opacity(Double(staticPhase))
                        .allowsHitTesting(false)
                    LinearGradient(
                        colors: [.clear, Color.black.opacity(0.45 * Double(staticPhase)), .clear],
                        startPoint: .top, endPoint: .bottom
                    )
                    .frame(height: geo.size.height * 0.22)
                    .offset(y: (humY - 0.5) * geo.size.height)
                    .allowsHitTesting(false)
                }

                if glitchPhase > 0.01 {
                    GlitchOverlay(phase: glitchPhase)
                        .allowsHitTesting(false)
                }

                if beamProgress < 0.99 {
                    Color.black.allowsHitTesting(false)
                    Rectangle()
                        .fill(Color.white)
                        .frame(width: geo.size.width * min(1, beamProgress * 3.0), height: max(2.5, geo.size.height * beamProgress))
                        .shadow(color: Color(red: 0.72, green: 0.94, blue: 1.0), radius: 10)
                        .allowsHitTesting(false)
                }
            }
            .background(Color.black)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(
                glitchPhase > 0.25 ? Color(red: 0.16, green: 0.96, blue: 1.0).opacity(0.85) : Color.white.opacity(0.22),
                lineWidth: glitchPhase > 0.25 ? 1.8 : 1.2
            ))
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .frame(minWidth: 380, minHeight: 404)
        .onReceive(staticTimer) { _ in
            if staticPhase > 0.01 {
                staticTick &+= 1
                humY = (humY + 0.09).truncatingRemainder(dividingBy: 1.0)
                staticFrame = StaticNoiseGenerator.makeFrame(seed: staticTick)
            }
        }
        .onChange(of: hub.glitchID) { _, _ in triggerOpenSequence() }
        .onAppear { triggerOpenSequence() }
    }

    private func hubContent(baseW: CGFloat, baseH: CGFloat) -> some View {
        VStack(spacing: 6) {
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    Button { cycle(-1) } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(width: 26, height: 26)
                            .background(Color.white.opacity(0.1))
                            .cornerRadius(6)
                    }
                    .buttonStyle(.plain)

                    Button { cycle(1) } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(width: 26, height: 26)
                            .background(Color.white.opacity(0.1))
                            .cornerRadius(6)
                    }
                    .buttonStyle(.plain)

                    HStack(spacing: 5) {
                        Image(systemName: hub.selectedGame.symbol)
                        Text(hub.selectedGame.rawValue)
                    }
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(.black)
                    .frame(width: 124, height: 26)
                    .background(Color(red: 0.22, green: 0.98, blue: 0.28))
                    .cornerRadius(7)
                    .onTapGesture(count: 2) { ArcadeWindowController.shared.resetFrame() }
                    .gesture(DragGesture(minimumDistance: 2).onChanged { _ in ArcadeWindowController.shared.beginDrag() })

                    Color.clear
                        .frame(height: 26)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 2).onChanged { _ in ArcadeWindowController.shared.beginDrag() })

                    Text("100% MOUSE")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.45))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.06))
                        .cornerRadius(4)

                    Button { hub.soundEnabled.toggle() } label: {
                        Image(systemName: hub.soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(width: 24, height: 24)
                            .background(Color.white.opacity(0.1))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(width: 24, height: 24)
                            .background(Color.white.opacity(0.1))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }

                // Equal-width fixed tab strip so buttons NEVER shift
                HStack(spacing: 4) {
                    ForEach(ArcadeGameKind.allCases) { kind in
                        let isOn = hub.selectedGame == kind
                        Button { hub.selectedGame = kind } label: {
                            Text(kind.shortLabel)
                                .font(.system(size: 9.2, weight: .bold, design: .monospaced))
                                .foregroundColor(isOn ? .black : .white.opacity(0.8))
                                .frame(maxWidth: .infinity)
                                .frame(height: 22)
                                .background(isOn ? Color.white.opacity(0.92) : Color.white.opacity(0.1))
                                .cornerRadius(5)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            activeGameView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
        }
        .frame(width: baseW, height: baseH)
        .background(Color.black)
    }

    private func triggerOpenSequence() {
        beamProgress = 0.02
        staticPhase = 1.0
        staticFrame = StaticNoiseGenerator.makeFrame(seed: 1)
        glitchPhase = 0
        glitchJitter = 0
        glitchY = 0

        withAnimation(.easeOut(duration: 0.14)) {
            beamProgress = 1.0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            staticPhase = 0.25
            glitchPhase = 1.0
            glitchJitter = -7
            glitchY = 3
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.58) {
            staticPhase = 0
            glitchPhase = 0.72
            glitchJitter = 6
            glitchY = -2
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.72) {
            glitchPhase = 0.40
            glitchJitter = -3
            glitchY = 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.86) {
            withAnimation(.easeOut(duration: 0.12)) {
                glitchPhase = 0
                glitchJitter = 0
                glitchY = 0
                staticFrame = nil
            }
        }
    }

    private func cycle(_ delta: Int) {
        let all = ArcadeGameKind.allCases
        guard let idx = all.firstIndex(of: hub.selectedGame) else { return }
        hub.selectedGame = all[(idx + delta + all.count) % all.count]
    }

    @ViewBuilder
    private var activeGameView: some View {
        switch hub.selectedGame {
        case .invaders:  InvadersHostView(active: $hub.isActive, soundEnabled: $hub.soundEnabled)
        case .deadWave:  DeadWaveArcadeView(active: $hub.isActive, soundEnabled: $hub.soundEnabled)
        case .glitchZ:   GlitchZombieHostView(active: $hub.isActive, soundEnabled: $hub.soundEnabled)
        case .doom:      DoomHostView(active: $hub.isActive, soundEnabled: $hub.soundEnabled)
        case .soulWash:  SoulWashHostView(active: $hub.isActive, soundEnabled: $hub.soundEnabled)
        case .sniper:    SniperHostView(active: $hub.isActive, soundEnabled: $hub.soundEnabled)
        case .smash:     SmashHostView(active: $hub.isActive, soundEnabled: $hub.soundEnabled)
        case .turret:    TurretHostView(active: $hub.isActive, soundEnabled: $hub.soundEnabled)
        case .harmonies: ResonanceArcadeView(active: $hub.isActive, soundEnabled: $hub.soundEnabled)
        }
    }
}

/// Real fine-grain analog CRT static noise pixel buffer (160x120 LCG, ~76 KB temporary buffer, freed when idle).
private enum StaticNoiseGenerator {
    static let w = 160
    static let h = 120
    static func makeFrame(seed: Int) -> CGImage? {
        var bytes = [UInt8](repeating: 255, count: w * h * 4)
        var s = UInt64(truncatingIfNeeded: seed &* 2654435761 &+ 1013904223)
        for i in 0..<(w * h) {
            s = s &* 6364136223846793005 &+ 1442695040888963407
            let v = UInt8((s >> 48) & 0xFF)
            // Slight phosphor grain contrast (classic snowy CRT look)
            let bright: UInt8 = v > 155 ? min(255, v &+ 20) : (v < 70 ? v / 2 : v)
            let idx = i * 4
            bytes[idx] = bright
            bytes[idx + 1] = bright
            bytes[idx + 2] = min(255, bright &+ 6)
            bytes[idx + 3] = 255
        }
        let cs = CGColorSpaceCreateDeviceRGB()
        return bytes.withUnsafeMutableBytes { ptr -> CGImage? in
            guard let ctx = CGContext(data: ptr.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: cs,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            return ctx.makeImage()
        }
    }
}

func arcadeHint(_ text: String, onReset: @escaping () -> Void) -> some View {
    HStack {
        Text(text).font(.system(size: 8.5, weight: .bold, design: .monospaced)).foregroundColor(.white.opacity(0.58))
        Spacer()
        Button("RESET", action: onReset).font(.system(size: 9, weight: .bold, design: .monospaced)).controlSize(.mini)
    }
    .padding(.horizontal, 10)
}

private struct GlitchOverlay: View {
    let phase: CGFloat

    var body: some View {
        Canvas { ctx, size in
            // Thin realistic VHS horizontal sync-tear slices + red/cyan phosphor bleed
            let slices = 11
            for i in 0..<slices {
                let y = size.height * CGFloat(((i * 29 + Int(phase * 137)) % 94) + 3) / 100.0
                let h = CGFloat(1.5 + Double(i % 4) * 2.2) * (0.6 + phase * 0.8)
                let shift = (i % 2 == 0 ? 1 : -1) * CGFloat(6 + (i % 5) * 4) * phase
                let col: Color
                switch i % 3 {
                case 0: col = Color(red: 1.0, green: 0.14, blue: 0.22).opacity(Double(phase) * 0.34)
                case 1: col = Color(red: 0.12, green: 0.94, blue: 1.0).opacity(Double(phase) * 0.34)
                default: col = Color.white.opacity(Double(phase) * 0.42)
                }
                ctx.fill(Path(CGRect(x: shift, y: y, width: size.width, height: h)), with: .color(col))
            }
            // Subtle CRT phosphor scanlines
            var scan: CGFloat = 0
            while scan < size.height {
                ctx.fill(Path(CGRect(x: 0, y: scan, width: size.width, height: 1.0)),
                         with: .color(Color.black.opacity(0.22)))
                scan += 3
            }
        }
    }
}

// MARK: - 2. Harmonies (Resonance — Concentric Wave Interference)

struct WaveRing: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var radius: CGFloat = 8
    var maxRadius: CGFloat = 290
    var color: Color
    var alpha: Double = 0.95
}

struct Sparkle: Identifiable {
    let id = UUID()
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
    var life: Double = 0
    var color: Color
}

@MainActor
final class ResonanceEngine: ObservableObject {
    static let width: CGFloat = 456
    static let height: CGFloat = 382

    @Published var rings: [WaveRing] = []
    @Published var sparks: [Sparkle] = []
    @Published var harmonies = 0

    var soundEnabled = true
    private var timer: AnyCancellable?
    private var last = Date()
    private var colorIdx = 0
    private var kd: Any?
    private let palette: [Color] = [
        Color(red: 0.14, green: 0.92, blue: 1.0),
        Color(red: 0.98, green: 0.18, blue: 0.90),
        Color(red: 0.24, green: 1.0, blue: 0.56),
        Color(red: 0.62, green: 0.44, blue: 1.0)
    ]

    func start() {
        last = Date(); timer?.cancel()
        if rings.isEmpty { emit(at: CGPoint(x: Self.width / 2, y: Self.height / 2)) }
        timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect().sink { [weak self] _ in self?.tick() }
        if kd == nil {
            kd = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                guard let self else { return e }
                switch e.keyCode {
                case 49: self.emit(at: CGPoint(x: .random(in: 80...(Self.width - 80)), y: .random(in: 80...(Self.height - 80)))); return nil
                case 15: self.reset(); return nil
                case 53: ArcadeWindowController.shared.hide(); return nil
                default: return e
                }
            }
        }
    }

    func stop() { timer?.cancel(); timer = nil; if let kd { NSEvent.removeMonitor(kd); self.kd = nil } }
    func reset() { rings.removeAll(); sparks.removeAll(); harmonies = 0 }

    func emit(at pt: CGPoint) {
        let col = palette[colorIdx % palette.count]; colorIdx += 1
        rings.append(WaveRing(x: pt.x, y: pt.y, color: col))
        if soundEnabled { NSSound(named: .init("Tink"))?.play() }
    }

    private func tick() {
        let now = Date(); let dt = min(now.timeIntervalSince(last), 0.04); last = now
        var nextRings: [WaveRing] = []
        for var r in rings {
            r.radius += 92 * CGFloat(dt)
            r.alpha = max(0, 1.0 - Double(r.radius / r.maxRadius))
            if r.radius < r.maxRadius { nextRings.append(r) }
        }
        rings = nextRings

        if rings.count >= 2 && sparks.count < 160 {
            for i in 0..<(rings.count - 1) {
                for j in (i + 1)..<rings.count {
                    let a = rings[i], b = rings[j]
                    let d = hypot(b.x - a.x, b.y - a.y)
                    if d > 12 && d < a.radius + b.radius && d > abs(a.radius - b.radius) {
                        if Double.random(in: 0...1) < 0.09 {
                            let mx = (a.x + b.x) / 2
                            let my = (a.y + b.y) / 2
                            sparks.append(Sparkle(x: mx + .random(in: -18...18), y: my + .random(in: -18...18),
                                                  vx: .random(in: -30...30), vy: .random(in: -30...30),
                                                  color: Color(red: 1.0, green: 0.90, blue: 0.25)))
                            harmonies += 1
                            if soundEnabled && harmonies % 12 == 0 { NSSound(named: .init("Glass"))?.play() }
                        }
                    }
                }
            }
        }

        sparks = sparks.compactMap {
            var s = $0; s.life += dt; s.x += s.vx * CGFloat(dt); s.y += s.vy * CGFloat(dt)
            return s.life < 0.7 ? s : nil
        }
    }
}

struct ResonanceArcadeView: View {
    @StateObject private var game = ResonanceEngine()
    @Binding var active: Bool
    @Binding var soundEnabled: Bool

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text("HARMONIES \(game.harmonies)")
                Spacer()
                Text("RINGS \(game.rings.count)").foregroundColor(.yellow)
            }
            .font(.system(size: 11, weight: .bold, design: .monospaced))
            .foregroundColor(.cyan)
            .padding(.horizontal, 8)

            Canvas { ctx, _ in
                for r in game.rings {
                    let rect = CGRect(x: r.x - r.radius, y: r.y - r.radius, width: r.radius * 2, height: r.radius * 2)
                    ctx.stroke(Path(ellipseIn: rect), with: .color(r.color.opacity(r.alpha * 0.85)), lineWidth: 2.2)
                }
                for s in game.sparks {
                    let a = max(0, 1.0 - s.life / 0.7)
                    ctx.fill(Path(ellipseIn: CGRect(x: s.x - 2.5, y: s.y - 2.5, width: 5, height: 5)), with: .color(s.color.opacity(a)))
                }
            }
            .frame(width: ResonanceEngine.width, height: ResonanceEngine.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onEnded { v in game.emit(at: v.location) })

            arcadeHint("CLICK ANYWHERE OR SPACE • RIPPLE MANDALAS") { game.reset() }
        }
        .onAppear { game.soundEnabled = soundEnabled; if active { game.start() } }
        .onDisappear { game.stop() }
        .onChange(of: active) { _, on in if on { game.start() } else { game.stop() } }
        .onChange(of: soundEnabled) { _, s in game.soundEnabled = s }
    }
}
