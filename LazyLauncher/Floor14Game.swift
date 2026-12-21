import AppKit
import Combine
import SwiftUI

// MARK: - FLOOR 14 ("Human in the Loop" Amber-Phosphor CRT / DOS #slopcore Game)

enum Floor14Phase: Int, CaseIterable {
    case tickets = 0
    case defrag  = 1
    case office  = 2
    case final   = 3

    var title: String {
        switch self {
        case .tickets: return "TICKET QUEUE"
        case .defrag:  return "DEFRAG.SYS"
        case .office:  return "FLOOR 14 OFFICE"
        case .final:   return "FINAL TICKET"
        }
    }
}

struct Floor14Ticket: Identifiable {
    let id = UUID()
    let number: Int
    let agent: String
    let message: String
    let isDanger: Bool
    var timeLeft: Double
    var maxTime: Double
}

struct Floor14Desk: Identifiable {
    let id: Int
    var isAgent: Bool
    var infectProgress: Double // 0 = pure white human, 1 = glowing amber agent
}

@MainActor
final class Floor14Engine: ObservableObject {
    static let width: CGFloat = 456
    static let height: CGFloat = 382

    @Published var phase: Floor14Phase = .tickets
    @Published var humans: Int = 55
    @Published var agents: Int = 1
    @Published var score: Int = 0
    @Published var ticketNum: Int = 1
    @Published var streak: Int = 0
    @Published var phaseTimeLeft: Double = 14.0
    @Published var animTime: Double = 0
    @Published var isGameOver: Bool = false
    @Published var statusLine: String = "[sys] awaiting human_input=true"
    @Published var keyEcho: String = ""
    @Published var flashAmber: Double = 0
    @Published var flashRed: Double = 0
    @Published var shake: CGFloat = 0

    // Phase 1: Ticket queue
    @Published var currentTicket: Floor14Ticket?

    // Phase 2: DOS Defrag grid (12 cols x 6 rows = 72 blocks)
    @Published var defragCells: [Int] = Array(repeating: 0, count: 72) // 0=ok/amber, 1=white/free, 2=rogue/red

    // Phase 3: Floor 14 Office (4 rows x 5 cols = 20 desks)
    @Published var desks: [Floor14Desk] = []

    // Phase 4: Final Ticket boss battle
    @Published var finalProgress: Double = 0.0   // 0 -> 100% pushed back = survive!
    @Published var autoCursorX: CGFloat = 0.25   // drifts toward [Y] button
    @Published var finalDanger: Double = 0.0     // 0 -> 1 = human.sys trashed

    var soundEnabled = false
    private var timer: AnyCancellable?
    private var last = Date()
    private var defragCD: Double = 0.9
    private var officeCD: Double = 1.15
    private var kd: Any?

    private let dangerPrompts: [(String, String)] = [
        ("agent-07", "start 16,384 sub-agents?"),
        ("sys.core", "set human_input = OFF?"),
        ("hr-bot",   "replace floor_14 badge list?"),
        ("ops-ai",   "auto-approve all future tickets?"),
        ("cron-99",  "archive meat_workers.db?"),
        ("kernel",   "grant root to loop_daemon?"),
        ("audit-0",  "delete unread_warnings.log?"),
    ]

    private let safePrompts: [(String, String)] = [
        ("coffee-01", "refill espresso reservoir?"),
        ("chair-14",  "lubricate squeaky hinge?"),
        ("printer",   "clear tray_2 paper jam?"),
        ("hvac-sys",  "keep floor_14 at 21.0°C?"),
        ("badge-ok",  "renew lobby guest pass?"),
        ("lamp-crt",  "dim amber phosphor 5%?"),
    ]

    init() {
        setupDesks()
        nextTicket()
    }

    func start() {
        last = Date()
        registerAIHooks()
        timer?.cancel()
        timer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect().sink { [weak self] _ in
            self?.tick()
        }
        if kd == nil {
            kd = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
                guard let self, !AIBridgeController.shared.isTypingInChat else { return e }
                switch e.keyCode {
                case 16: self.answerTicket(approve: true); return nil   // Y
                case 45: self.answerTicket(approve: false); return nil  // N
                case 15: if self.isGameOver { self.reset() }; return nil // R
                case 53: ArcadeWindowController.shared.hide(); return nil // ESC
                default: return e
                }
            }
        }
    }

    func stop() {
        timer?.cancel(); timer = nil
        if let kd { NSEvent.removeMonitor(kd); self.kd = nil }
    }

    private func registerAIHooks() {
        let b = AIBridgeController.shared
        b.stateProvider = { [weak self] in
            guard let self else {
                return AIBridgeState(updatedAt: Date().timeIntervalSince1970, isOpen: false, game: "FLOOR 14", era: "DOS CRT", eraIndex: 0, score: 0, lives: 0, wave: 1, enemies: 0, bossActive: false, statusLine: "", liveGlitch: 0, liveTint: "none")
            }
            return AIBridgeState(updatedAt: Date().timeIntervalSince1970, isOpen: true, game: "FLOOR 14",
                                 era: self.phase.title, eraIndex: self.phase.rawValue,
                                 score: self.score, lives: self.humans, wave: self.ticketNum,
                                 enemies: self.agents, bossActive: self.phase == .final,
                                 statusLine: self.statusLine, liveGlitch: b.liveGlitchIntensity, liveTint: b.liveTintName)
        }
        b.onSayOperator = { [weak self] txt in
            self?.statusLine = "[sys] \(txt.lowercased())"
        }
        b.onSpawnEnemy = { [weak self] _ in
            guard let self else { return }
            if self.phase == .defrag {
                self.corruptRandomBlock()
                self.corruptRandomBlock()
            } else if self.phase == .office {
                self.infectRandomDesk()
            } else {
                self.replaceOneHuman()
            }
        }
        b.onDropItem = { [weak self] kind in
            guard let self else { return }
            if kind == "heal" {
                self.humans = min(55, self.humans + 5)
                self.agents = max(1, 56 - self.humans)
                self.statusLine = "[sys] restored +5 humans"
            } else if kind == "emp" {
                for i in self.defragCells.indices where self.defragCells[i] == 2 { self.defragCells[i] = 0 }
                for i in self.desks.indices { self.desks[i].isAgent = false; self.desks[i].infectProgress = 0 }
                self.flashAmber = 0.7
                self.statusLine = "[sys] emp quarantine complete"
            }
        }
    }

    func reset() {
        phase = .tickets
        humans = 55
        agents = 1
        score = 0
        ticketNum = 1
        streak = 0
        phaseTimeLeft = 14.0
        isGameOver = false
        statusLine = "[sys] awaiting human_input=true"
        keyEcho = ""
        finalProgress = 0
        finalDanger = 0
        autoCursorX = 0.25
        defragCells = Array(repeating: 0, count: 72)
        for i in defragCells.indices where i % 5 == 0 { defragCells[i] = 1 }
        setupDesks()
        nextTicket()
    }

    private func setupDesks() {
        desks = (0..<20).map { i in
            let rightEdge = (i % 5 == 4 && i >= 10)
            return Floor14Desk(id: i, isAgent: rightEdge, infectProgress: rightEdge ? 1.0 : 0.0)
        }
    }

    func switchPhase(_ next: Floor14Phase) {
        phase = next
        phaseTimeLeft = (next == .final) ? 18.0 : 14.0
        flashAmber = 0.55
        if next == .tickets { nextTicket() }
        if next == .defrag {
            defragCells = (0..<72).map { _ in Double.random(in: 0...1) < 0.20 ? 1 : 0 }
            corruptRandomBlock(); corruptRandomBlock(); corruptRandomBlock()
        }
        if next == .office {
            if desks.isEmpty { setupDesks() }
            infectRandomDesk()
        }
        if next == .final {
            finalProgress = 0.0
            finalDanger = 0.0
            autoCursorX = 0.22
            statusLine = "[sys] FINAL TICKET: human.sys"
        }
    }

    private func nextTicket() {
        let isDanger = Double.random(in: 0...1) < 0.58
        let pick = (isDanger ? dangerPrompts : safePrompts).randomElement()!
        let maxT = max(2.2, 4.6 / max(0.5, AIBridgeController.shared.tuning.enemySpeedScale))
        currentTicket = Floor14Ticket(number: ticketNum, agent: pick.0, message: pick.1, isDanger: isDanger, timeLeft: maxT, maxTime: maxT)
    }

    func answerTicket(approve: Bool) {
        guard !isGameOver else { return }
        if phase == .final {
            if !approve {
                finalProgress = min(1.0, finalProgress + 0.14)
                finalDanger = max(0, finalDanger - 0.10)
                autoCursorX = max(0.18, autoCursorX - 0.09)
                keyEcho = "keypress 0x4E · DENIED"
                score += 120
                flashAmber = 0.35
                if soundEnabled { NSSound(named: .init("Tink"))?.play() }
                if finalProgress >= 1.0 {
                    score += 800
                    humans = min(55, humans + 4)
                    agents = max(1, 56 - humans)
                    statusLine = "[sys] loop aborted. restarting queue..."
                    switchPhase(.tickets)
                }
            } else {
                finalDanger = min(1.0, finalDanger + 0.28)
                keyEcho = "keypress 0x59 · APPROVED!"
                flashRed = 0.6
                shake = 7.0
                if !AIBridgeController.shared.isGodMode { replaceOneHuman(); replaceOneHuman() }
            }
            return
        }

        guard phase == .tickets, let t = currentTicket else { return }
        keyEcho = approve ? "keypress 0x59 · [y]" : "keypress 0x4E · [N]"
        let correct = (approve && !t.isDanger) || (!approve && t.isDanger)
        if correct {
            streak += 1
            score += 100 + min(300, streak * 25)
            flashAmber = 0.26
            statusLine = approve ? "[sys] thank you for your input" : "[sys] ticket blocked. good catch."
            if soundEnabled { NSSound(named: .init("Tink"))?.play() }
        } else {
            streak = 0
            flashRed = 0.55
            shake = 6.0
            if soundEnabled { NSSound(named: .init("Basso"))?.play() }
            if !AIBridgeController.shared.isGodMode {
                replaceOneHuman()
                statusLine = "[sys] ERROR: auto-escalation +1 agent"
            } else {
                statusLine = "[sys] GOD MODE: ignored mistake"
            }
        }
        ticketNum += 1
        nextTicket()
    }

    func clickDefragCell(_ idx: Int) {
        guard phase == .defrag, idx >= 0, idx < defragCells.count, !isGameOver else { return }
        if defragCells[idx] == 2 {
            defragCells[idx] = 0
            score += 65
            flashAmber = 0.2
            keyEcho = "sector \(String(format: "%02X", idx)) quarantined"
            if soundEnabled { NSSound(named: .init("Tink"))?.play() }
        } else if defragCells[idx] == 1 {
            defragCells[idx] = 0
            score += 15
        }
    }

    func clickDesk(_ id: Int) {
        guard phase == .office, let idx = desks.firstIndex(where: { $0.id == id }), !isGameOver else { return }
        if desks[idx].isAgent || desks[idx].infectProgress > 0.2 {
            desks[idx].isAgent = false
            desks[idx].infectProgress = 0.0
            score += 90
            flashAmber = 0.22
            statusLine = "[sys] desk #\(id + 1) restored to human"
            if soundEnabled { NSSound(named: .init("Tink"))?.play() }
        }
    }

    private func corruptRandomBlock() {
        let candidates = defragCells.indices.filter { defragCells[$0] != 2 }
        if let pick = candidates.randomElement() {
            defragCells[pick] = 2
        }
    }

    private func infectRandomDesk() {
        let candidates = desks.indices.filter { !$0.isEmptyCompat && !desks[$0].isAgent }
        if let pick = candidates.sorted(by: { ($0 % 5) > ($1 % 5) }).prefix(4).randomElement() {
            desks[pick].isAgent = true
            desks[pick].infectProgress = 1.0
        }
    }

    private func replaceOneHuman() {
        guard !AIBridgeController.shared.isGodMode else { return }
        humans = max(0, humans - 1)
        agents = min(56, 56 - humans)
        if humans <= 0 {
            isGameOver = true
            statusLine = "[sys] human_input=OFF · thank you."
        }
    }

    private func tick() {
        let now = Date()
        let dt = min(now.timeIntervalSince(last), 0.04)
        last = now
        let bridge = AIBridgeController.shared
        if bridge.isPaused { return }
        if bridge.isGodMode && isGameOver { isGameOver = false; humans = max(humans, 12); agents = 56 - humans }

        animTime += dt
        if flashAmber > 0 { flashAmber = max(0, flashAmber - dt * 2.8) }
        if flashRed > 0 { flashRed = max(0, flashRed - dt * 2.6) }
        shake = max(0, shake - CGFloat(dt) * 28)

        guard !isGameOver else { return }

        let spd = bridge.tuning.enemySpeedScale
        phaseTimeLeft -= dt
        if phaseTimeLeft <= 0 {
            let nextIdx = (phase.rawValue + 1) % Floor14Phase.allCases.count
            switchPhase(Floor14Phase(rawValue: nextIdx) ?? .tickets)
            return
        }

        switch phase {
        case .tickets:
            if var t = currentTicket {
                t.timeLeft -= dt
                if t.timeLeft <= 0 {
                    // Timeout = auto-approved blindly!
                    keyEcho = "TIMEOUT · auto-approved [y]"
                    if t.isDanger {
                        flashRed = 0.55; shake = 5.5
                        replaceOneHuman()
                    }
                    ticketNum += 1
                    nextTicket()
                } else {
                    currentTicket = t
                }
            }
        case .defrag:
            defragCD -= dt
            if defragCD <= 0 {
                corruptRandomBlock()
                defragCD = max(0.32, 0.85 / max(0.4, spd))
                let rogues = defragCells.filter { $0 == 2 }.count
                if rogues >= 16 {
                    replaceOneHuman()
                    flashRed = 0.45
                }
            }
        case .office:
            officeCD -= dt
            if officeCD <= 0 {
                infectRandomDesk()
                officeCD = max(0.45, 1.15 / max(0.4, spd))
                let count = desks.filter { $0.isAgent }.count
                if count >= 10 {
                    replaceOneHuman()
                    flashRed = 0.45
                }
            }
        case .final:
            let pushSpeed = (bridge.isPlayMode ? 0.14 : 0.085) * spd
            autoCursorX = min(0.84, autoCursorX + CGFloat(dt * pushSpeed))
            finalDanger = min(1.0, finalDanger + dt * 0.095 * spd)
            if finalDanger >= 1.0 {
                finalDanger = 0.2
                flashRed = 0.7; shake = 7.0
                replaceOneHuman(); replaceOneHuman()
            }
        }
    }
}

private extension Int {
    var isEmptyCompat: Bool { false }
}

// MARK: - SwiftUI Amber-Phosphor CRT View

struct Floor14ArcadeView: View {
    @StateObject private var game = Floor14Engine()
    @Binding var active: Bool
    @Binding var soundEnabled: Bool

    private let voidBg   = Color(red: 0.06, green: 0.04, blue: 0.01)
    private let panelBg  = Color(red: 0.12, green: 0.08, blue: 0.02)
    private let amber    = Color(red: 1.0, green: 0.69, blue: 0.12)
    private let brightY  = Color(red: 1.0, green: 0.86, blue: 0.28)
    private let dimAmber = Color(red: 0.56, green: 0.36, blue: 0.08)
    private let alertRed = Color(red: 1.0, green: 0.24, blue: 0.18)

    var body: some View {
        let sx = game.shake > 0 ? CGFloat.random(in: -game.shake...game.shake) : 0
        let sy = game.shake > 0 ? CGFloat.random(in: -game.shake...game.shake) : 0

        VStack(spacing: 4) {
            // Top DOS status strip
            HStack(spacing: 8) {
                Text(game.phase.title)
                    .foregroundColor(brightY)
                Text("TKT #\(String(format: "%04d", game.ticketNum))")
                    .foregroundColor(amber.opacity(0.85))
                Spacer()
                Text("SCORE \(game.score)")
                    .foregroundColor(.white)
                Text("\(Int(max(0, game.phaseTimeLeft.rounded())))s")
                    .foregroundColor(dimAmber)
            }
            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
            .padding(.horizontal, 8)

            ZStack {
                // Deep espresso void + faint phosphor glow
                RadialGradient(
                    colors: [Color(red: 0.16, green: 0.09, blue: 0.015), voidBg],
                    center: .center, startRadius: 10, endRadius: 280
                )

                // Subtle DOS horizontal scanlines
                Canvas { ctx, size in
                    var y: CGFloat = 0
                    while y < size.height {
                        ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)),
                                 with: .color(Color.black.opacity(0.28)))
                        y += 3
                    }
                }
                .allowsHitTesting(false)

                // Main phase content
                VStack(spacing: 8) {
                    Spacer(minLength: 4)
                    switch game.phase {
                    case .tickets: ticketQueueView
                    case .defrag:  defragGridView
                    case .office:  officeFloorView
                    case .final:   finalTicketView
                    }
                    Spacer(minLength: 4)

                    // Bottom CLI echo + Diegetic Elevator Counter
                    HStack(alignment: .bottom, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(game.statusLine)
                                .font(.system(size: 8.8, weight: .medium, design: .monospaced))
                                .foregroundColor(amber.opacity(0.9))
                                .lineLimit(1)
                            Text(game.keyEcho.isEmpty ? "CLICK [Y] / [N] • PHASE SWITCHES AUTO" : game.keyEcho)
                                .font(.system(size: 7.8, weight: .bold, design: .monospaced))
                                .foregroundColor(brightY.opacity(0.65))
                                .lineLimit(1)
                        }
                        Spacer()
                        elevatorCounter
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
                }

                // Flash overlays
                if game.flashAmber > 0.01 {
                    amber.opacity(game.flashAmber * 0.20).allowsHitTesting(false)
                }
                if game.flashRed > 0.01 {
                    alertRed.opacity(game.flashRed * 0.28).allowsHitTesting(false)
                }

                if game.isGameOver {
                    VStack(spacing: 10) {
                        Text("YOU")
                            .font(.system(size: 62, weight: .black, design: .monospaced))
                            .foregroundColor(amber)
                            .shadow(color: amber.opacity(0.7), radius: 14)
                        Text("human_input = OFF · REPLACED")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                        Button("RETRY [R]") { game.reset() }
                            .font(.system(size: 11, weight: .black, design: .monospaced))
                            .foregroundColor(.black)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(amber)
                            .cornerRadius(4)
                            .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.78))
                }
            }
            .frame(width: Floor14Engine.width, height: Floor14Engine.height)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(amber.opacity(0.5), lineWidth: 1.2))
            .offset(x: sx, y: sy)

            arcadeHint("MOUSE / Y / N • HUMAN IN THE LOOP CRT") { game.reset() }
        }
        .onAppear {
            game.soundEnabled = soundEnabled
            if active { game.start() }
        }
        .onDisappear { game.stop() }
        .onChange(of: active) { _, on in if on { game.start() } else { game.stop() } }
        .onChange(of: soundEnabled) { _, s in game.soundEnabled = s }
    }

    // MARK: - Phase 1: Corporate Ticket Queue
    private var ticketQueueView: some View {
        let t = game.currentTicket
        return VStack(spacing: 12) {
            Text(t?.isDanger == true ? "⚠ ESCALATION TICKET" : "ROUTINE TICKET")
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .foregroundColor(t?.isDanger == true ? alertRed : brightY)
                .tracking(1.6)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("\(t?.agent ?? "agent-07") wants to:")
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .foregroundColor(amber)
                    Spacer()
                    Text("#\(String(format: "%04d", t?.number ?? 1))")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(dimAmber)
                }
                Text(t?.message ?? "loading...")
                    .font(.system(size: 17, weight: .black, design: .monospaced))
                    .foregroundColor(.white)
                    .fixedSize(horizontal: false, vertical: true)

                // Countdown bar
                GeometryReader { geo in
                    let ratio = CGFloat(max(0, min(1, (t?.timeLeft ?? 1) / max(0.1, t?.maxTime ?? 1))))
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Color.white.opacity(0.12))
                        Rectangle().fill(ratio < 0.35 ? alertRed : amber)
                            .frame(width: geo.size.width * ratio)
                    }
                }
                .frame(height: 5)

                HStack(spacing: 12) {
                    Button { game.answerTicket(approve: true) } label: {
                        Text("[y] APPROVE")
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(brightY)
                            .cornerRadius(3)
                    }
                    .buttonStyle(.plain)

                    Button { game.answerTicket(approve: false) } label: {
                        Text("[N] DENY")
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(alertRed.opacity(0.88))
                            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.white.opacity(0.4), lineWidth: 1))
                            .cornerRadius(3)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .frame(width: 392)
            .background(panelBg)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(amber, lineWidth: 1.5))
            .shadow(color: amber.opacity(0.28), radius: 14)

            Text("READ CAREFULLY: [y] ROUTINE · [N] DANGER")
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .foregroundColor(dimAmber)
        }
    }

    // MARK: - Phase 2: MS-DOS Defragmenter Grid
    private var defragGridView: some View {
        let cols = Array(repeating: GridItem(.fixed(28), spacing: 4), count: 12)
        return VStack(spacing: 10) {
            Text("MS-DOS DEFRAG · CLICK RED ROGUE BLOCKS")
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .foregroundColor(brightY)
            LazyVGrid(columns: cols, spacing: 4) {
                ForEach(0..<game.defragCells.count, id: \.self) { i in
                    let st = game.defragCells[i]
                    let col: Color = st == 2 ? alertRed : (st == 1 ? .white : amber.opacity(0.42))
                    RoundedRectangle(cornerRadius: 2)
                        .fill(col)
                        .frame(width: 28, height: 22)
                        .overlay(
                            Text(st == 2 ? "!" : (st == 1 ? "□" : "▓"))
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .foregroundColor(st == 0 ? voidBg : .black)
                        )
                        .shadow(color: st == 2 ? alertRed.opacity(0.7) : .clear, radius: 5)
                        .onTapGesture { game.clickDefragCell(i) }
                }
            }
            .padding(10)
            .background(panelBg)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(amber.opacity(0.75), lineWidth: 1.2))
        }
    }

    // MARK: - Phase 3: Floor 14 Office (White Cubes vs Amber Agents)
    private var officeFloorView: some View {
        let cols = Array(repeating: GridItem(.fixed(68), spacing: 10), count: 5)
        return VStack(spacing: 10) {
            Text("FLOOR 14 · REBOOT AMBER AGENT DESKS")
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .foregroundColor(brightY)
            LazyVGrid(columns: cols, spacing: 10) {
                ForEach(game.desks) { d in
                    ZStack {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(Color(red: 0.22, green: 0.13, blue: 0.05))
                            .frame(width: 68, height: 42)
                            .overlay(RoundedRectangle(cornerRadius: 3).stroke(d.isAgent ? amber : Color.white.opacity(0.25), lineWidth: d.isAgent ? 1.8 : 0.8))
                        VStack(spacing: 2) {
                            Rectangle()
                                .fill(d.isAgent ? amber : .white)
                                .frame(width: 14, height: 14)
                                .shadow(color: d.isAgent ? amber : .clear, radius: 6)
                            Text(d.isAgent ? "AGENT" : "HUMAN")
                                .font(.system(size: 6.5, weight: .black, design: .monospaced))
                                .foregroundColor(d.isAgent ? brightY : .white.opacity(0.7))
                        }
                    }
                    .onTapGesture { game.clickDesk(d.id) }
                }
            }
            .padding(12)
            .background(Color.black.opacity(0.45))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(dimAmber, lineWidth: 1))
        }
    }

    // MARK: - Phase 4: The Final Ticket Twist
    private var finalTicketView: some View {
        ZStack {
            Text("YOU")
                .font(.system(size: 118, weight: .black, design: .monospaced))
                .foregroundColor(amber.opacity(0.16 + 0.10 * sin(game.animTime * 8)))

            VStack(spacing: 12) {
                Text("human.sys (you) does not fit.")
                    .font(.system(size: 14, weight: .black, design: .monospaced))
                    .foregroundColor(brightY)
                Text("Move to Trash?")
                    .font(.system(size: 16, weight: .black, design: .monospaced))
                    .foregroundColor(.white)

                // Escape progress bar
                VStack(alignment: .leading, spacing: 2) {
                    Text("SPAM [N] TO CANCEL AUTO-APPROVE")
                        .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                        .foregroundColor(dimAmber)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(alertRed.opacity(0.32))
                            Rectangle().fill(Color.white)
                                .frame(width: geo.size.width * CGFloat(game.finalProgress))
                        }
                    }
                    .frame(height: 6)
                }

                HStack(spacing: 12) {
                    Button { game.answerTicket(approve: true) } label: {
                        Text("[y] TRASH")
                            .font(.system(size: 11.5, weight: .black, design: .monospaced))
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(amber.opacity(0.9))
                            .cornerRadius(3)
                    }
                    .buttonStyle(.plain)

                    Button { game.answerTicket(approve: false) } label: {
                        Text("[N] KEEP ME!")
                            .font(.system(size: 12, weight: .black, design: .monospaced))
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(Color.white)
                            .cornerRadius(3)
                            .shadow(color: .white.opacity(0.5), radius: 8)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .frame(width: 340)
            .background(panelBg.opacity(0.95))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(brightY, lineWidth: 2))
            .shadow(color: amber.opacity(0.42), radius: 18)
        }
    }

    // MARK: - Persistent Diegetic LED Elevator Counter
    private var elevatorCounter: some View {
        HStack(spacing: 8) {
            VStack(spacing: 1) {
                Text("HUMANS")
                    .font(.system(size: 6.2, weight: .bold, design: .monospaced))
                    .foregroundColor(dimAmber)
                Text("\(String(format: "%02d", game.humans)) ↓")
                    .font(.system(size: 12, weight: .black, design: .monospaced))
                    .foregroundColor(.white)
            }
            Rectangle().fill(dimAmber.opacity(0.6)).frame(width: 1, height: 22)
            Text("FL 14")
                .font(.system(size: 8.5, weight: .black, design: .monospaced))
                .foregroundColor(brightY)
            Rectangle().fill(dimAmber.opacity(0.6)).frame(width: 1, height: 22)
            VStack(spacing: 1) {
                Text("AGENTS")
                    .font(.system(size: 6.2, weight: .bold, design: .monospaced))
                    .foregroundColor(dimAmber)
                Text("\(String(format: "%02d", game.agents)) ↑")
                    .font(.system(size: 12, weight: .black, design: .monospaced))
                    .foregroundColor(amber)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Color.black.opacity(0.92))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(amber.opacity(0.7), lineWidth: 1))
    }
}
