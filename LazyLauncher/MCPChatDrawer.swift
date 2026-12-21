import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Persistent Reference Photo Store (saved inside ai_bridge/dock_refs/)

struct DockRefItem: Codable, Identifiable, Equatable {
    var id: String
    var filename: String
    var label: String
    var comment: String
    var width: Int
    var height: Int
    var starred: Bool
    var createdAt: TimeInterval

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        filename = try c.decode(String.self, forKey: .filename)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? filename
        comment = try c.decodeIfPresent(String.self, forKey: .comment) ?? ""
        width = try c.decodeIfPresent(Int.self, forKey: .width) ?? 0
        height = try c.decodeIfPresent(Int.self, forKey: .height) ?? 0
        starred = try c.decodeIfPresent(Bool.self, forKey: .starred) ?? false
        createdAt = try c.decodeIfPresent(TimeInterval.self, forKey: .createdAt) ?? Date().timeIntervalSince1970
    }

    init(id: String, filename: String, label: String, comment: String = "", width: Int, height: Int, starred: Bool = false, createdAt: TimeInterval = Date().timeIntervalSince1970) {
        self.id = id
        self.filename = filename
        self.label = label
        self.comment = comment
        self.width = width
        self.height = height
        self.starred = starred
        self.createdAt = createdAt
    }
}

enum DockRefsStore {
    static var refsDir: URL {
        let appSup = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSup.appendingPathComponent("LazyLauncher/ai_bridge/dock_refs", isDirectory: true)
    }

    static var indexURL: URL { refsDir.appendingPathComponent("refs_index.json") }

    static func ensureDir() {
        try? FileManager.default.createDirectory(at: refsDir, withIntermediateDirectories: true)
    }

    static func fileURL(for filename: String) -> URL {
        let safe = URL(fileURLWithPath: filename).lastPathComponent
        return refsDir.appendingPathComponent(safe)
    }

    static func load() -> [DockRefItem] {
        ensureDir()
        guard let data = try? Data(contentsOf: indexURL),
              let items = try? JSONDecoder().decode([DockRefItem].self, from: data) else {
            return []
        }
        return items.filter { FileManager.default.fileExists(atPath: fileURL(for: $0.filename).path) }
    }

    static func save(_ items: [DockRefItem]) {
        ensureDir()
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted]
        if let data = try? enc.encode(items) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }

    @discardableResult
    static func addImage(_ image: NSImage, label: String? = nil, comment: String = "") -> DockRefItem? {
        ensureDir()
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        let maxSide: CGFloat = 1280
        let w = CGFloat(rep.pixelsWide)
        let h = CGFloat(rep.pixelsHigh)
        guard w > 0, h > 0 else { return nil }
        let ratio = min(1.0, maxSide / max(w, h))
        let outW = max(1, Int((w * ratio).rounded()))
        let outH = max(1, Int((h * ratio).rounded()))

        let finalImage: NSImage
        if ratio < 1.0 {
            finalImage = NSImage(size: NSSize(width: outW, height: outH))
            finalImage.lockFocus()
            image.draw(in: NSRect(x: 0, y: 0, width: outW, height: outH))
            finalImage.unlockFocus()
        } else {
            finalImage = image
        }
        guard let outTiff = finalImage.tiffRepresentation,
              let outRep = NSBitmapImageRep(data: outTiff),
              let jpg = outRep.representation(using: .jpeg, properties: [.compressionFactor: 0.86]) else { return nil }

        let id = "ref_\(Int(Date().timeIntervalSince1970 * 1000))"
        let fname = "\(id).jpg"
        do {
            try jpg.write(to: fileURL(for: fname), options: .atomic)
        } catch {
            return nil
        }
        var items = load()
        for i in items.indices { items[i].starred = false }
        let item = DockRefItem(id: id, filename: fname, label: label ?? "ref_\(items.count + 1).jpg", comment: comment, width: outW, height: outH, starred: true)
        items.insert(item, at: 0)
        save(items)
        return item
    }

    static func imageFromPasteboard(_ pb: NSPasteboard = .general) -> (NSImage, String)? {
        // 1. Copied file URLs from Finder (modern API)
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] {
            for url in urls {
                if let img = NSImage(contentsOf: url) {
                    return (img, url.lastPathComponent)
                }
            }
        }
        // 2. Legacy Finder filename list fallback
        if let paths = pb.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String] {
            for path in paths {
                let url = URL(fileURLWithPath: path)
                if let img = NSImage(contentsOf: url) {
                    return (img, url.lastPathComponent)
                }
            }
        }
        // 3. Raw PNG / TIFF image data (screenshots, browser "Copy Image", Preview)
        if let png = pb.data(forType: .png), let img = NSImage(data: png) {
            return (img, "pasted_\(Int(Date().timeIntervalSince1970) % 10000).png")
        }
        if let tiff = pb.data(forType: .tiff), let img = NSImage(data: tiff) {
            return (img, "pasted_\(Int(Date().timeIntervalSince1970) % 10000).png")
        }
        // 4. Direct NSImage fallback
        if let img = NSImage(pasteboard: pb) {
            return (img, "pasted_\(Int(Date().timeIntervalSince1970) % 10000).jpg")
        }
        return nil
    }
}

// MARK: - WhatsApp-Style Vertical Slim MCP Chat Model & Drawer

struct MCPChatMessage: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var role: String                  // "user" | "ai" | "approval"
    var text: String
    var imageFilename: String? = nil  // stored inside ai_bridge/dock_refs/
    var timestamp: TimeInterval = Date().timeIntervalSince1970
    var resolved: String? = nil       // nil | "confirmed" | "cancelled" | "tested"
}

struct MCPChatDrawer: View {
    @ObservedObject private var bridge = AIBridgeController.shared
    @State private var draft = ""
    @State private var pendingImage: NSImage? = nil
    @State private var pendingLabel: String = ""
    @State private var isDropTargeted = false
    @State private var keyMonitor: Any?
    @State private var statusHint: String? = nil
    let onClose: () -> Void

    private let waGreen = Color(red: 0.14, green: 0.78, blue: 0.40)
    private let editAmber = Color(red: 0.98, green: 0.74, blue: 0.18)
    private let playCyan = Color(red: 0.18, green: 0.90, blue: 1.0)
    private let waMine = Color(red: 0.08, green: 0.36, blue: 0.24)
    private let waTheirs = Color(red: 0.16, green: 0.17, blue: 0.20)
    private let panelBg = Color(red: 0.08, green: 0.09, blue: 0.11).opacity(0.97)
    private let headerBg = Color(red: 0.11, green: 0.12, blue: 0.15)
    private let border = Color.white.opacity(0.14)

    private var accentColor: Color {
        bridge.isPlayMode ? playCyan : (bridge.isEditingMode ? editAmber : waGreen)
    }

    private var headerSubtitle: String {
        if bridge.isPlayMode {
            let pct = Int((bridge.aiOpponent.difficulty * 100).rounded())
            return "VS AI • \(bridge.aiOpponent.strategy.shortLabel) • \(pct)%"
        }
        let stagedParts: [String] = [
            bridge.stagedSpriteCount > 0 ? "\(bridge.stagedSpriteCount) sprite" : nil,
            bridge.hasStagedTuning ? "tuning" : nil
        ].compactMap { $0 }
        if !stagedParts.isEmpty {
            return "EDIT LIVE • \(stagedParts.joined(separator: " + "))"
        }
        return "EDIT LIVE • God Mode"
    }

    var body: some View {
        VStack(spacing: 0) {
            // Mode-aware WhatsApp-like top header
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(accentColor).frame(width: 28, height: 28)
                    Image(systemName: bridge.isPlayMode ? "gamecontroller.fill" : "slider.horizontal.3")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.black)
                }
                VStack(alignment: .leading, spacing: 0.5) {
                    Text(bridge.isPlayMode ? "MCP PLAY • AI" : "MCP EDITING")
                        .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                        .foregroundColor(.white)
                    Text(headerSubtitle)
                        .font(.system(size: 10.2, weight: .medium))
                        .foregroundColor(accentColor)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    bridge.isChatDetached.toggle()
                } label: {
                    Image(systemName: bridge.isChatDetached ? "arrow.down.right.and.arrow.up.left" : "arrow.up.right.square")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8))
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help(bridge.isChatDetached ? "Aggancia la chat dentro al gioco" : "Stacca la chat in finestra flottante trascinabile")

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.75))
                        .frame(width: 26, height: 26)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(headerBg)

            // Compact contextual action strip below header
            if bridge.isEditingMode {
                HStack(spacing: 6) {
                    if bridge.hasPendingStage {
                        Button("Conferma") { bridge.confirmStaging() }
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.black)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(waGreen)
                            .cornerRadius(5)
                            .buttonStyle(.plain)
                        Button("Annulla") { bridge.cancelStaging() }
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(Color(red: 0.85, green: 0.24, blue: 0.28))
                            .cornerRadius(5)
                            .buttonStyle(.plain)
                    }
                    Spacer()
                    Button {
                        bridge.requestSaveAndCompile()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "hammer.fill")
                                .font(.system(size: 9.5, weight: .bold))
                            Text(bridge.compileRequested ? "Inviato!" : "Salva & Compila")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundColor(.black)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(editAmber)
                        .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.32))
            } else if bridge.isPlayMode {
                HStack(spacing: 4) {
                    Text("AI:")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .foregroundColor(playCyan)
                    ForEach(AIStrategy.allCases) { strat in
                        let on = bridge.aiOpponent.strategy == strat
                        Button(strat.shortLabel) {
                            bridge.setAIStrategy(strat)
                        }
                        .font(.system(size: 9.2, weight: .bold, design: .monospaced))
                        .foregroundColor(on ? .black : .white.opacity(0.8))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(on ? playCyan : Color.white.opacity(0.10))
                        .cornerRadius(4)
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    Text("PT \(bridge.aiOpponent.aiScore)")
                        .font(.system(size: 9.5, weight: .black, design: .monospaced))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.32))
            }

            Rectangle().fill(border).frame(height: 1)

            // Large readable vertical message feed
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        if bridge.chatMessages.isEmpty {
                            Text("Scrivi qui o incolla una foto (Cmd+V). Quando finisco ti arriva la notifica qui.")
                                .font(.system(size: 13))
                                .foregroundColor(.white.opacity(0.55))
                                .padding(.vertical, 18)
                                .padding(.horizontal, 6)
                        } else {
                            ForEach(bridge.chatMessages) { msg in
                                messageRow(msg)
                                    .id(msg.id)
                            }
                            if bridge.aiTyping {
                                TypingDotsBubble(bg: waTheirs)
                                    .id("typing_dots")
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 10)
                }
                .onChange(of: bridge.chatMessages.count) { _, _ in
                    if let last = bridge.chatMessages.last {
                        withAnimation(.easeOut(duration: 0.16)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
                .onChange(of: bridge.aiTyping) { _, typing in
                    if typing {
                        withAnimation(.easeOut(duration: 0.16)) {
                            proxy.scrollTo("typing_dots", anchor: .bottom)
                        }
                    }
                }
                .onAppear {
                    if let last = bridge.chatMessages.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }

            if let pendingImage {
                HStack(spacing: 8) {
                    Image(nsImage: pendingImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    Text(pendingLabel.isEmpty ? "Foto allegata" : pendingLabel)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer()
                    Button {
                        self.pendingImage = nil
                        self.pendingLabel = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundColor(.white.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.07))
                .overlay(alignment: .top) { Rectangle().fill(border).frame(height: 1) }
            }

            if let statusHint {
                Text(statusHint)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(waGreen)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
            }

            Rectangle().fill(border).frame(height: 1)

            // Big comfortable input bar: Attach + Paste + Text + Send circle
            HStack(spacing: 6) {
                Button { handleBrowse() } label: {
                    Image(systemName: "photo")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white.opacity(0.85))
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(0.09))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Carica foto")

                Button { handlePasteButton() } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.85))
                        .frame(width: 30, height: 30)
                        .background(Color.white.opacity(0.09))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Incolla foto o testo (Cmd+V)")

                TextField(pendingImage == nil ? "Messaggio…" : "Commento…", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundColor(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.black.opacity(0.5))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(border, lineWidth: 1))
                    .onSubmit { send() }

                Button { send() } label: {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 32, height: 32)
                        .background(waGreen)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .background(headerBg)
        }
        .background(panelBg)
        .overlay(alignment: .leading) {
            Rectangle().fill(border).frame(width: 1)
        }
        .overlay(
            Rectangle()
                .strokeBorder(isDropTargeted ? Color.yellow : Color.clear,
                              style: StrokeStyle(lineWidth: 2.2, dash: [6, 4]))
        )
        .onDrop(of: [UTType.fileURL, UTType.image, UTType.png], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
        .onAppear { installSmartPasteMonitor() }
        .onDisappear { removePasteMonitor() }
    }

    @ViewBuilder
    private func messageRow(_ msg: MCPChatMessage) -> some View {
        if msg.role == "approval" {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Circle().fill(waGreen).frame(width: 8, height: 8)
                    Text("Modifiche pronte")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(waGreen)
                    Spacer()
                    if let r = msg.resolved {
                        Text(r.capitalized)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.65))
                    }
                }
                Text(msg.text)
                    .font(.system(size: 13))
                    .foregroundColor(.white)
                    .fixedSize(horizontal: false, vertical: true)

                if msg.resolved == nil {
                    HStack(spacing: 6) {
                        Button("Prova") {
                            bridge.markApproval(id: msg.id, state: "tested")
                            bridge.isPaused = false
                            bridge.pendingReviewMessage = nil
                            onClose()
                        }
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.16))
                        .cornerRadius(7).buttonStyle(.plain)

                        Button("Conferma") {
                            bridge.markApproval(id: msg.id, state: "confirmed")
                            bridge.confirmStaging()
                        }
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(waGreen)
                        .cornerRadius(7).buttonStyle(.plain)

                        Button("Cancella") {
                            bridge.markApproval(id: msg.id, state: "cancelled")
                            bridge.cancelStaging()
                        }
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color(red: 0.85, green: 0.24, blue: 0.28))
                        .cornerRadius(7).buttonStyle(.plain)
                    }
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 0.08, green: 0.16, blue: 0.12))
            .overlay(RoundedRectangle(cornerRadius: 11).stroke(waGreen.opacity(0.75), lineWidth: 1.2))
            .cornerRadius(11)
        } else {
            let isUser = (msg.role == "user")
            HStack {
                if isUser { Spacer(minLength: 28) }
                VStack(alignment: isUser ? .trailing : .leading, spacing: 5) {
                    if let fname = msg.imageFilename,
                       let img = NSImage(contentsOf: DockRefsStore.fileURL(for: fname)) {
                        Image(nsImage: img)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 190, maxHeight: 150)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    if !msg.text.isEmpty {
                        Text(msg.text)
                            .font(.system(size: 13.5))
                            .foregroundColor(.white)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(isUser ? waMine : waTheirs)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                if !isUser { Spacer(minLength: 28) }
            }
        }
    }

    private func send() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        var didSend = false
        if let img = pendingImage {
            if let saved = DockRefsStore.addImage(img, label: pendingLabel.isEmpty ? nil : pendingLabel, comment: trimmed) {
                bridge.appendChatMessage(role: "user", text: trimmed, imageFilename: saved.filename)
                flashHint("Foto inviata")
                didSend = true
            }
            pendingImage = nil
            pendingLabel = ""
            draft = ""
        } else if !trimmed.isEmpty {
            bridge.appendChatMessage(role: "user", text: trimmed)
            draft = ""
            didSend = true
        }
        if didSend {
            // Automatically show WhatsApp-style 3 dots while waiting for AI reply!
            bridge.aiTyping = true
            let sentCount = bridge.chatMessages.count
            DispatchQueue.main.asyncAfter(deadline: .now() + 25.0) {
                if bridge.chatMessages.count == sentCount && bridge.aiTyping {
                    bridge.aiTyping = false
                }
            }
        }
    }

    private func handleBrowse() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .png, .jpeg]
        panel.allowsMultipleSelection = false
        panel.prompt = "Allega"
        if panel.runModal() == .OK, let url = panel.url, let img = NSImage(contentsOf: url) {
            pendingImage = img
            pendingLabel = url.lastPathComponent
            flashHint("Foto allegata")
        }
    }

    private func handlePasteButton() {
        if let (img, lbl) = DockRefsStore.imageFromPasteboard() {
            pendingImage = img
            pendingLabel = lbl
            flashHint("Foto incollata — premi invio")
        } else if let str = NSPasteboard.general.string(forType: .string), !str.isEmpty {
            draft += str
        } else {
            flashHint("Appunti vuoti")
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let p = providers.first else { return false }
        if p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                guard let url, let img = NSImage(contentsOf: url) else { return }
                DispatchQueue.main.async {
                    pendingImage = img
                    pendingLabel = url.lastPathComponent
                    flashHint("Foto allegata")
                }
            }
            return true
        }
        if p.canLoadObject(ofClass: NSImage.self) {
            p.loadObject(ofClass: NSImage.self) { obj, _ in
                guard let img = obj as? NSImage else { return }
                DispatchQueue.main.async {
                    pendingImage = img
                    pendingLabel = "dropped_\(Int(Date().timeIntervalSince1970) % 10000).jpg"
                    flashHint("Foto allegata")
                }
            }
            return true
        }
        return false
    }

    private func installSmartPasteMonitor() {
        removePasteMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { ev in
            if ev.modifierFlags.contains(.command), ev.charactersIgnoringModifiers?.lowercased() == "v" {
                if let (img, lbl) = DockRefsStore.imageFromPasteboard() {
                    pendingImage = img
                    pendingLabel = lbl
                    flashHint("Foto incollata — premi invio")
                    return nil
                }
            }
            return ev
        }
    }

    private func removePasteMonitor() {
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
    }

    private func flashHint(_ text: String) {
        statusHint = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            if statusHint == text { statusHint = nil }
        }
    }
}

// MARK: - Detachable Floating Chat Window Controller

@MainActor
final class FloatingChatPanelController {
    static let shared = FloatingChatPanelController()
    private var panel: NSPanel?

    private init() {}

    func sync(visible: Bool, anchorFrame: NSRect) {
        if visible {
            show(near: anchorFrame)
        } else {
            hide()
        }
    }

    func show(near anchorFrame: NSRect) {
        if panel == nil {
            let root = MCPChatDrawer(onClose: {
                AIBridgeController.shared.showingChat = false
                FloatingChatPanelController.shared.hide()
            })
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.22), lineWidth: 1))

            let p = NSPanel(
                contentRect: NSRect(x: anchorFrame.maxX + 12, y: anchorFrame.minY, width: 268, height: 368),
                styleMask: [.titled, .fullSizeContentView, .resizable],
                backing: .buffered,
                defer: false
            )
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.standardWindowButton(.closeButton)?.isHidden = true
            p.standardWindowButton(.miniaturizeButton)?.isHidden = true
            p.standardWindowButton(.zoomButton)?.isHidden = true
            p.isMovableByWindowBackground = true
            p.hidesOnDeactivate = false
            p.backgroundColor = .clear
            p.isOpaque = false
            p.hasShadow = true
            p.level = .floating
            p.minSize = NSSize(width: 230, height: 260)
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.appearance = NSAppearance(named: .darkAqua)
            p.contentViewController = NSHostingController(rootView: root)
            p.isReleasedWhenClosed = false
            panel = p
        }
        panel?.orderFront(nil)
    }

    func hide() {
        panel?.orderOut(nil)
    }
}

// MARK: - WhatsApp-style Bouncing 3-Dot Typing Indicator

private struct TypingDotsBubble: View {
    let bg: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in
                    let wave = sin(t * 6.5 - Double(i) * 1.1)
                    let dy = CGFloat(max(0, wave) * -4.0)
                    let op = 0.42 + max(0, wave) * 0.58
                    Circle()
                        .fill(Color.white.opacity(op))
                        .frame(width: 7, height: 7)
                        .offset(y: dy)
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 10)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
