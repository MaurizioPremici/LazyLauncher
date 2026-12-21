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
    case floor14 = "FLOOR 14"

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
        case .floor14:   return "FL14"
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
        case .floor14:   return "terminal.fill"
        }
    }

    var cartTag: String {
        switch self {
        case .invaders:  return "ARCADE 78"
        case .deadWave:  return "SUMI-E"
        case .glitchZ:   return "13 ERAS"
        case .doom:      return "3D RAIL"
        case .soulWash:  return "12 JOBS"
        case .sniper:    return "OPTIC"
        case .smash:     return "PHYSICS"
        case .turret:    return "360° DEF"
        case .harmonies: return "AMBIENT"
        case .floor14:   return "DOS CRT"
        }
    }

    var accent: Color {
        switch self {
        case .invaders:  return Color(red: 0.22, green: 1.0, blue: 0.30)
        case .deadWave:  return Color(red: 1.0, green: 0.22, blue: 0.34)
        case .glitchZ:   return Color(red: 0.66, green: 0.90, blue: 0.14)
        case .doom:      return Color(red: 1.0, green: 0.56, blue: 0.12)
        case .soulWash:  return Color(red: 0.36, green: 0.92, blue: 1.0)
        case .sniper:    return Color(red: 0.24, green: 0.98, blue: 0.64)
        case .smash:     return Color(red: 0.98, green: 0.28, blue: 0.68)
        case .turret:    return Color(red: 0.98, green: 0.92, blue: 0.20)
        case .harmonies: return Color(red: 0.66, green: 0.48, blue: 1.0)
        case .floor14:   return Color(red: 1.0, green: 0.69, blue: 0.12)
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
                styleMask: [.titled, .fullSizeContentView, .resizable],
                backing: .buffered,
                defer: false
            )
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.standardWindowButton(.closeButton)?.isHidden = true
            p.standardWindowButton(.miniaturizeButton)?.isHidden = true
            p.standardWindowButton(.zoomButton)?.isHidden = true
            p.isMovableByWindowBackground = false
            p.hidesOnDeactivate = false
            p.backgroundColor = .clear
            p.isOpaque = false
            p.hasShadow = true
            p.minSize = NSSize(width: 380, height: 404)
            p.maxSize = NSSize(width: 1800, height: 1200)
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
        ArcadeHubState.shared.isActive = true
        ArcadeHubState.shared.showingMenu = (game == nil)
        ArcadeHubState.shared.glitchID &+= 1
        AIBridgeController.shared.start()
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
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

    static let chatWidth: CGFloat = 256
    private var chatExtraWidth: CGFloat = 0

    func setChatOpen(_ open: Bool) {
        // Chat floats inside the overlay or detaches to its own draggable NSPanel.
        guard let panel else { return }
        if chatExtraWidth != 0 {
            var frame = panel.frame
            frame.size.width = max(380, frame.size.width - chatExtraWidth)
            chatExtraWidth = 0
            panel.setFrame(frame, display: true, animate: true)
        }
        FloatingChatPanelController.shared.sync(
            visible: open && AIBridgeController.shared.isChatDetached,
            anchorFrame: panel.frame
        )
    }

    func captureSnapshot() {
        guard let view = panel?.contentView else { return }
        let bounds = view.bounds
        guard bounds.width > 10, bounds.height > 10,
              let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { return }
        view.cacheDisplay(in: bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        let out = AIBridgeController.shared.bridgeDir.appendingPathComponent("snapshot.png")
        try? png.write(to: out, options: .atomic)
    }

    func hide() {
        chatExtraWidth = 0
        ArcadeHubState.shared.isActive = false
        AIBridgeController.shared.showingChat = false
        FloatingChatPanelController.shared.hide()
        saveFrame()
        isVisible = false
        AIBridgeController.shared.stop()
        removeOutsideClickMonitor()
        panel?.orderOut(nil)
    }

    // Keep panel open while moving between games, chat, or MCP tool calls.
    func windowDidResignKey(_ notification: Notification) { saveFrame() }
    func windowDidMove(_ notification: Notification) { saveFrame() }
    func windowDidResize(_ notification: Notification) { saveFrame() }

    private func saveFrame() {
        guard let panel, isVisible else { return }
        var r = panel.frame
        r.size.width = max(360, r.size.width - chatExtraWidth)
        UserDefaults.standard.set(NSStringFromRect(r), forKey: Self.frameKey)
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
    @Published var showingMenu: Bool = true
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
    @ObservedObject private var bridge = AIBridgeController.shared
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
        let chatDocked = bridge.isEnabled && bridge.showingChat && !bridge.isChatDetached
        ZStack(alignment: .bottomTrailing) {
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

                    if glitchPhase > 0.01 || bridge.liveGlitchIntensity > 0.02 {
                        GlitchOverlay(phase: max(glitchPhase, CGFloat(bridge.liveGlitchIntensity)))
                            .allowsHitTesting(false)
                    }

                    // Dynamic ABOVE-game live layers (clip strictly to game viewport!)
                    let aboveLayers = bridge.tuning.layers.filter { $0.enabled && $0.placement == "above" }
                    if !aboveLayers.isEmpty {
                        LiveLayerStackView(layers: aboveLayers)
                            .allowsHitTesting(false)
                    }

                    if bridge.liveTintName != "none" {
                        bridge.liveTintColor
                            .opacity(0.24)
                            .blendMode(.multiply)
                            .allowsHitTesting(false)
                    }

                    // Subtle toast pill near bottom-right when AI finishes or starts typing while chat is closed
                    if bridge.isEnabled, let toast = bridge.statusToast, !bridge.showingChat {
                        VStack {
                            Spacer()
                            HStack {
                                Spacer()
                                Text(toast)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 5)
                                    .background(Color(red: 0.14, green: 0.78, blue: 0.40))
                                    .clipShape(Capsule())
                                    .shadow(color: .black.opacity(0.45), radius: 5)
                                    .padding(.trailing, 14)
                                    .padding(.bottom, 34)
                            }
                        }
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
                .clipped()
            }
            .frame(minWidth: 380, minHeight: 404)

            // Compact floating Facebook Messenger-style chat OVERLAY (zero blank column!)
            if chatDocked {
                MCPChatDrawer(onClose: {
                    bridge.showingChat = false
                })
                .frame(width: 248, height: 326)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.22), lineWidth: 1))
                .shadow(color: .black.opacity(0.65), radius: 14, x: 0, y: 4)
                .padding(.trailing, 8)
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.22, dampingFraction: 0.85), value: chatDocked)
        .background(Color.black)
        .overlay(alignment: .bottomTrailing) {
            Canvas { ctx, size in
                var p = Path()
                for i in 0..<3 {
                    let off = CGFloat(i) * 4.5 + 3
                    p.move(to: CGPoint(x: size.width - off, y: size.height - 2))
                    p.addLine(to: CGPoint(x: size.width - 2, y: size.height - off))
                }
                ctx.stroke(p, with: .color(Color.white.opacity(0.42)), lineWidth: 1.2)
            }
            .frame(width: 18, height: 18)
            .padding(3)
            .allowsHitTesting(false)
        }
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(
            glitchPhase > 0.25 ? Color(red: 0.16, green: 0.96, blue: 1.0).opacity(0.85) : Color.white.opacity(0.22),
            lineWidth: glitchPhase > 0.25 ? 1.8 : 1.2
        ))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .onChange(of: bridge.showingChat) { _, open in
            ArcadeWindowController.shared.setChatOpen(open)
        }
        .onChange(of: bridge.isChatDetached) { _, _ in
            ArcadeWindowController.shared.setChatOpen(bridge.showingChat)
        }
        .onChange(of: chatDocked) { _, isOpen in
            ArcadeWindowController.shared.setChatOpen(isOpen || (bridge.showingChat && bridge.isChatDetached))
        }
        .onReceive(staticTimer) { _ in
            if staticPhase > 0.01 {
                staticTick &+= 1
                humY = (humY + 0.09).truncatingRemainder(dividingBy: 1.0)
                staticFrame = StaticNoiseGenerator.makeFrame(seed: staticTick)
            }
        }
        .onChange(of: hub.glitchID) { _, _ in triggerOpenSequence() }
        .onAppear {
            triggerOpenSequence()
            if chatDocked { ArcadeWindowController.shared.setChatOpen(true) }
        }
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
                        Image(systemName: hub.showingMenu ? "square.grid.3x3.fill" : hub.selectedGame.symbol)
                        Text(hub.showingMenu ? "SELECT CART" : hub.selectedGame.rawValue)
                    }
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundColor(.black)
                    .frame(width: 108, height: 26)
                    .background(Color(red: 0.22, green: 0.98, blue: 0.28))
                    .cornerRadius(7)
                    .onTapGesture(count: 1) {
                        hub.showingMenu.toggle()
                    }
                    .onTapGesture(count: 2) { ArcadeWindowController.shared.resetFrame() }
                    .gesture(DragGesture(minimumDistance: 2).onChanged { _ in ArcadeWindowController.shared.beginDrag() })

                    Color.clear
                        .frame(height: 26)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 2).onChanged { _ in ArcadeWindowController.shared.beginDrag() })

                    // Compact live Pause/Play toggle while MCP EDITING is ON
                    if bridge.isEditingMode {
                        Button { bridge.isPaused.toggle() } label: {
                            Image(systemName: bridge.isPaused ? "play.fill" : "pause.fill")
                                .font(.system(size: 8.8, weight: .bold))
                                .foregroundColor(bridge.isPaused ? .black : .yellow)
                                .frame(width: 22, height: 22)
                                .background(bridge.isPaused ? Color.yellow : Color.yellow.opacity(0.14))
                                .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.yellow.opacity(0.55), lineWidth: 1))
                                .cornerRadius(4)
                        }
                        .buttonStyle(.plain)
                        .help(bridge.isPaused ? "Riprendi il gioco" : "Metti in pausa mentre l'AI modifica")
                    }

                    // Always-visible Chat button whenever EDIT or PLAY is active
                    if bridge.isEnabled {
                        Button {
                            bridge.showingChat.toggle()
                            if bridge.showingChat { bridge.unreadChatCount = 0 }
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: bridge.aiTyping ? "ellipsis.bubble.fill" : "bubble.left.and.bubble.right.fill")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(width: 24, height: 22)
                                    .background(bridge.showingChat ? Color(red: 0.14, green: 0.78, blue: 0.40) : Color(red: 0.14, green: 0.78, blue: 0.40).opacity(0.28))
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(red: 0.14, green: 0.78, blue: 0.40).opacity(0.75), lineWidth: 1))
                                    .cornerRadius(4)
                                if bridge.unreadChatCount > 0 {
                                    Circle()
                                        .fill(Color.red)
                                        .frame(width: 7, height: 7)
                                        .offset(x: 2, y: -2)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .help("Apri/Chiudi AI Chat laterale")
                    }

                    // Dual MCP mode pills: EDIT (live 0-rebuild) & PLAY (VS AI opponent)
                    Button { bridge.toggleMode(.editing) } label: {
                        HStack(spacing: 3) {
                            Circle()
                                .fill(bridge.isEditingMode ? Color(red: 0.98, green: 0.74, blue: 0.18) : Color.white.opacity(0.28))
                                .frame(width: 5.5, height: 5.5)
                            Text("EDIT")
                                .font(.system(size: 8.2, weight: .black, design: .monospaced))
                                .foregroundColor(bridge.isEditingMode ? Color(red: 0.98, green: 0.74, blue: 0.18) : .white.opacity(0.55))
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(bridge.isEditingMode ? Color(red: 0.98, green: 0.74, blue: 0.18).opacity(0.16) : Color.white.opacity(0.07))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(
                            bridge.isEditingMode ? Color(red: 0.98, green: 0.74, blue: 0.18).opacity(0.65) : Color.white.opacity(0.12),
                            lineWidth: 1
                        ))
                        .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                    .help("MCP EDITING: anteprima live 0 rebuild + God Mode + Salva & Compila")

                    Button { bridge.toggleMode(.play) } label: {
                        HStack(spacing: 3) {
                            Circle()
                                .fill(bridge.isPlayMode ? Color(red: 0.18, green: 0.90, blue: 1.0) : Color.white.opacity(0.28))
                                .frame(width: 5.5, height: 5.5)
                            Text("PLAY")
                                .font(.system(size: 8.2, weight: .black, design: .monospaced))
                                .foregroundColor(bridge.isPlayMode ? Color(red: 0.18, green: 0.90, blue: 1.0) : .white.opacity(0.55))
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 4)
                        .background(bridge.isPlayMode ? Color(red: 0.18, green: 0.90, blue: 1.0).opacity(0.16) : Color.white.opacity(0.07))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(
                            bridge.isPlayMode ? Color(red: 0.18, green: 0.90, blue: 1.0).opacity(0.65) : Color.white.opacity(0.12),
                            lineWidth: 1
                        ))
                        .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                    .help("MCP PLAY: sfida l'AI come secondo giocatore/avversario")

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
                        let isOn = !hub.showingMenu && hub.selectedGame == kind
                        Button {
                            hub.selectedGame = kind
                            hub.showingMenu = false
                        } label: {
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

            Group {
                if hub.showingMenu {
                    RetroCartridgeMenu(
                        selected: hub.selectedGame,
                        mcpEnabled: $bridge.isEnabled,
                        soundEnabled: $hub.soundEnabled,
                        onSelect: { kind in
                            hub.selectedGame = kind
                            hub.showingMenu = false
                        },
                        onReplayIntro: {
                            triggerOpenSequence()
                        }
                    )
                } else {
                    ZStack {
                        // Dynamic BELOW-game live layers (never block ship/enemy visibility!)
                        let belowLayers = bridge.tuning.layers.filter { $0.enabled && $0.placement == "below" }
                        if !belowLayers.isEmpty {
                            LiveLayerStackView(layers: belowLayers)
                                .allowsHitTesting(false)
                        }
                        activeGameView
                    }
                    .clipped()
                }
            }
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
        hub.showingMenu = false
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
        case .floor14:   Floor14ArcadeView(active: $hub.isActive, soundEnabled: $hub.soundEnabled)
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
    ArcadeHintBar(text: text, onReset: onReset)
}

private struct ArcadeHintBar: View {
    @ObservedObject private var bridge = AIBridgeController.shared
    let text: String
    let onReset: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(text)
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.58))
                .lineLimit(1)
            Spacer()
            if bridge.isEditingMode {
                Button {
                    bridge.showingChat.toggle()
                    if bridge.showingChat { bridge.unreadChatCount = 0 }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        HStack(spacing: 4) {
                            Image(systemName: bridge.aiTyping ? "ellipsis" : "message.fill")
                                .font(.system(size: 10, weight: .bold))
                            Text("CHAT")
                                .font(.system(size: 8.5, weight: .black, design: .monospaced))
                        }
                        .foregroundColor(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(Color(red: 0.14, green: 0.78, blue: 0.40))
                        .clipShape(Capsule())
                        if bridge.unreadChatCount > 0 {
                            Text("\(min(99, bridge.unreadChatCount))")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(.white)
                                .frame(minWidth: 14, minHeight: 14)
                                .background(Color.red)
                                .clipShape(Circle())
                                .offset(x: 4, y: -4)
                        }
                    }
                }
                .buttonStyle(.plain)
                .help("Apri AI Chat laterale (senza coprire il gioco)")
            } else {
                HStack(spacing: 6) {
                    if bridge.isPlayMode {
                        Text("AI \(bridge.aiOpponent.aiScore)")
                            .font(.system(size: 8.5, weight: .black, design: .monospaced))
                            .foregroundColor(Color(red: 0.18, green: 0.90, blue: 1.0))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(red: 0.18, green: 0.90, blue: 1.0).opacity(0.14))
                            .cornerRadius(4)
                    }
                    Button("RESET", action: {
                        bridge.resetAIScore()
                        onReset()
                    })
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .controlSize(.mini)
                }
            }
        }
        .padding(.horizontal, 10)
    }
}

private struct LiveLayerStackView: View {
    let layers: [LiveLayer]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(layers) { layer in
                    layerView(layer, time: t)
                        .opacity(layer.opacity)
                        .blendMode(resolvedBlend(layer.blendMode))
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private func resolvedBlend(_ name: String) -> BlendMode {
        switch name.lowercased() {
        case "screen":      return .screen
        case "multiply":    return .multiply
        case "pluslighter": return .plusLighter
        default:            return .normal
        }
    }

    @ViewBuilder
    private func layerView(_ layer: LiveLayer, time: Double) -> some View {
        let baseCol = AIBridgeController.shared.resolvedColor(named: layer.color, time: time * max(0.2, layer.speed), fallback: .cyan)
        switch layer.kind {
        case "tint":
            baseCol
        case "vignette":
            RadialGradient(
                colors: [.clear, baseCol.opacity(0.95 * layer.intensity)],
                center: .center, startRadius: 40, endRadius: 270
            )
        case "flash":
            let pulse = 0.5 + 0.5 * sin(time * 8.0 * max(0.2, layer.speed))
            baseCol.opacity(pulse * layer.intensity)
        case "grid":
            Canvas { ctx, size in
                let step: CGFloat = max(14, 34 - CGFloat(layer.intensity) * 14)
                let scroll = CGFloat((time * 32.0 * layer.speed).truncatingRemainder(dividingBy: Double(step)))
                var p = Path()
                var x: CGFloat = 0
                while x < size.width {
                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height))
                    x += step
                }
                var y: CGFloat = scroll
                while y < size.height {
                    p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y))
                    y += step
                }
                ctx.stroke(p, with: .color(baseCol), lineWidth: 1.0)
            }
        case "scanlines":
            Canvas { ctx, size in
                let gap: CGFloat = max(2, 5 - CGFloat(layer.intensity) * 2)
                var y: CGFloat = 0
                while y < size.height {
                    ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1.2)), with: .color(baseCol))
                    y += gap
                }
            }
        case "noise":
            Canvas { ctx, size in
                let count = Int(90 + layer.intensity * 260)
                var seed = UInt64(truncatingIfNeeded: Int(time * 24.0 * max(0.2, layer.speed)) &* 2654435761 &+ 97)
                for _ in 0..<count {
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    let nx = CGFloat((seed >> 32) & 0xFFFF) / 65535.0 * size.width
                    seed = seed &* 6364136223846793005 &+ 1442695040888963407
                    let ny = CGFloat((seed >> 32) & 0xFFFF) / 65535.0 * size.height
                    let sz = CGFloat(1.5 + (Double(seed & 0x3)) * 1.1)
                    ctx.fill(Path(CGRect(x: nx, y: ny, width: sz, height: sz)), with: .color(baseCol))
                }
            }
        case "glitch":
            Canvas { ctx, size in
                let slices = Int(4 + layer.intensity * 10)
                let tick = Int(time * 14.0 * max(0.2, layer.speed))
                for i in 0..<slices {
                    let y = size.height * CGFloat(((i * 37 + tick * 19) % 94) + 3) / 100.0
                    let h = CGFloat(1.5 + Double(i % 4) * 2.0) * CGFloat(0.6 + layer.intensity * 0.8)
                    let shift = (i % 2 == 0 ? 1 : -1) * CGFloat(6 + (i % 5) * 5) * CGFloat(layer.intensity)
                    ctx.fill(Path(CGRect(x: shift, y: y, width: size.width, height: h)), with: .color(baseCol))
                }
            }
        default:
            Color.clear
        }
    }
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
                guard let self, !AIBridgeController.shared.isTypingInChat else { return e }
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
