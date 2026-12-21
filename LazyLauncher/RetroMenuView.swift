import SwiftUI

// MARK: - Artistic Interactive Metadata

extension ArcadeGameKind {
    var menuSubtitle: String {
        switch self {
        case .invaders:  return "CLASSIC PIXELS • MODERN FX"
        case .deadWave:  return "SUMI-E HORROR SHOOTER"
        case .glitchZ:   return "13 ERAS • MORPHING HORROR"
        case .doom:      return "AUTO-RAIL 3D RAYCASTER"
        case .soulWash:  return "12 SCENARIOS • GRAFFITI & MUD"
        case .sniper:    return "NIGHT OPTIC • 2.5X ZOOM"
        case .smash:     return "SHATTER NEON GLASS WALLS"
        case .turret:    return "360° PLASMA DEFENSE"
        case .harmonies: return "INTERFERENCE MANDALAS"
        case .floor14:   return "HUMAN IN THE LOOP"
        }
    }

    var secondaryAccent: Color {
        switch self {
        case .invaders:  return Color(red: 0.14, green: 0.90, blue: 1.0)
        case .deadWave:  return Color(red: 0.98, green: 0.62, blue: 0.24)
        case .glitchZ:   return Color(red: 1.0, green: 0.18, blue: 0.62)
        case .doom:      return Color(red: 1.0, green: 0.18, blue: 0.18)
        case .soulWash:  return Color(red: 0.22, green: 0.64, blue: 1.0)
        case .sniper:    return Color(red: 0.10, green: 0.78, blue: 0.44)
        case .smash:     return Color(red: 0.42, green: 0.88, blue: 1.0)
        case .turret:    return Color(red: 1.0, green: 0.48, blue: 0.14)
        case .harmonies: return Color(red: 0.16, green: 0.94, blue: 1.0)
        case .floor14:   return Color(red: 1.0, green: 0.69, blue: 0.12)
        }
    }

    var indexLabel: String {
        guard let idx = Self.allCases.firstIndex(of: self) else { return "01" }
        return String(format: "%02d", idx + 1)
    }
}

// MARK: - Main Artistic Interactive Cartridge Menu

struct RetroCartridgeMenu: View {
    let selected: ArcadeGameKind
    @Binding var mcpEnabled: Bool
    @Binding var soundEnabled: Bool
    let onSelect: (ArcadeGameKind) -> Void
    var onReplayIntro: (() -> Void)? = nil

    @State private var previewed: ArcadeGameKind
    @State private var hoveredCart: ArcadeGameKind?
    @State private var heroHovered = false
    @State private var mouseNorm: CGSize = .zero
    @State private var switchFlash: Double = 0

    init(
        selected: ArcadeGameKind,
        mcpEnabled: Binding<Bool>,
        soundEnabled: Binding<Bool>,
        onSelect: @escaping (ArcadeGameKind) -> Void,
        onReplayIntro: (() -> Void)? = nil
    ) {
        self.selected = selected
        self._mcpEnabled = mcpEnabled
        self._soundEnabled = soundEnabled
        self.onSelect = onSelect
        self.onReplayIntro = onReplayIntro
        self._previewed = State(initialValue: selected)
    }

    private let columns = [
        GridItem(.flexible(), spacing: 7),
        GridItem(.flexible(), spacing: 7),
        GridItem(.flexible(), spacing: 7)
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                menuBackdrop(time: t, game: previewed)
                    .allowsHitTesting(false)

                VStack(spacing: 8) {
                    biosHeaderBar(time: t, game: previewed)

                    heroShowcase(time: t, game: previewed)
                        .padding(.horizontal, 9)

                    cartridgeRack(time: t)
                        .padding(.horizontal, 9)

                    consoleFooterDeck(time: t)
                        .padding(.horizontal, 9)
                }
                .padding(.top, 7)
                .padding(.bottom, 7)
            }
        }
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case .active(let loc):
                let nx = max(-1, min(1, (loc.x / 232.0) - 1.0))
                let ny = max(-1, min(1, (loc.y / 210.0) - 1.0))
                mouseNorm = CGSize(width: nx, height: ny)
            case .ended:
                withAnimation(.easeOut(duration: 0.35)) {
                    mouseNorm = .zero
                }
            }
        }
        .onChange(of: selected) { _, newValue in
            setPreview(newValue)
        }
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .stroke(
                    LinearGradient(
                        colors: [
                            previewed.accent.opacity(0.55),
                            Color.white.opacity(0.14),
                            previewed.secondaryAccent.opacity(0.42)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.15
                )
        )
    }

    private func setPreview(_ game: ArcadeGameKind) {
        guard game != previewed else { return }
        withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
            previewed = game
            switchFlash = 1.0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
            withAnimation(.easeOut(duration: 0.16)) {
                switchFlash = 0
            }
        }
    }

    // MARK: - Living Vaporcore CRT Backdrop

    private func menuBackdrop(time: Double, game: ArcadeGameKind) -> some View {
        let px = mouseNorm.width
        let py = mouseNorm.height
        return Canvas { ctx, size in
            // Deep obsidian base
            let bgRect = CGRect(origin: .zero, size: size)
            ctx.fill(
                Path(bgRect),
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.02, green: 0.02, blue: 0.045),
                        Color(red: 0.03, green: 0.02, blue: 0.06),
                        Color(red: 0.015, green: 0.015, blue: 0.028)
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )

            // Reactive atmospheric radial aura following hovered cartridge + subtle mouse parallax
            let auraCenter = CGPoint(x: size.width * 0.5 + px * 26, y: size.height * 0.30 + py * 14)
            ctx.fill(
                Path(bgRect),
                with: .radialGradient(
                    Gradient(colors: [game.accent.opacity(0.22), game.secondaryAccent.opacity(0.08), .clear]),
                    center: auraCenter,
                    startRadius: 8,
                    endRadius: size.width * 0.72
                )
            )

            // Scrolling perspective synthwave grid at bottom half
            let horizonY = size.height * 0.54 + py * 5
            let vpX = size.width * 0.5 - px * 16
            var gridPath = Path()
            for i in -8...8 {
                let xBottom = vpX + CGFloat(i) * 44
                let xTop = vpX + CGFloat(i) * 8
                gridPath.move(to: CGPoint(x: xTop, y: horizonY))
                gridPath.addLine(to: CGPoint(x: xBottom, y: size.height))
            }
            let phase = (time * 0.35).truncatingRemainder(dividingBy: 1.0)
            for row in 0..<10 {
                let p = (Double(row) + phase) / 10.0
                let persp = p * p
                let y = horizonY + (size.height - horizonY) * CGFloat(persp)
                gridPath.move(to: CGPoint(x: 0, y: y))
                gridPath.addLine(to: CGPoint(x: size.width, y: y))
            }
            ctx.stroke(gridPath, with: .color(game.accent.opacity(0.14)), lineWidth: 0.75)

            // Horizon phosphor beam
            let hRect = CGRect(x: 0, y: horizonY - 1, width: size.width, height: 2)
            ctx.fill(
                Path(hRect),
                with: .linearGradient(
                    Gradient(colors: [.clear, game.accent.opacity(0.32), .clear]),
                    startPoint: CGPoint(x: 0, y: horizonY),
                    endPoint: CGPoint(x: size.width, y: horizonY)
                )
            )

            // Floating ambient phosphor dust stars
            for i in 0..<24 {
                let fi = Double(i)
                let bx = fmod(fi * 73.13 + sin(time * 0.25 + fi) * 14.0, Double(size.width))
                let by = fmod(fi * 41.7 + time * (6.0 + fi.truncatingRemainder(dividingBy: 5.0) * 1.8), Double(size.height))
                let sx = CGFloat(bx) + px * CGFloat(3 + i % 6)
                let sy = CGFloat(by) + py * CGFloat(2 + i % 4)
                let tw = 0.22 + 0.45 * (0.5 + 0.5 * sin(time * 2.1 + fi * 1.7))
                let r: CGFloat = (i % 4 == 0) ? 1.8 : 1.0
                ctx.fill(
                    Path(ellipseIn: CGRect(x: sx, y: sy, width: r, height: r)),
                    with: .color((i % 2 == 0 ? game.accent : Color.white).opacity(tw * 0.55))
                )
            }

            // Delicate CRT scanlines
            var y: CGFloat = 0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(Color.black.opacity(0.20)))
                y += 3
            }

            // Subtle vignette corners
            ctx.fill(
                Path(bgRect),
                with: .radialGradient(
                    Gradient(colors: [.clear, Color.black.opacity(0.45)]),
                    center: CGPoint(x: size.width * 0.5, y: size.height * 0.5),
                    startRadius: size.width * 0.30,
                    endRadius: size.width * 0.72
                )
            )
        }
    }

    // MARK: - Top BIOS Header Strip

    private func biosHeaderBar(time: Double, game: ArcadeGameKind) -> some View {
        let pulse = 0.55 + 0.45 * sin(time * 4.5)
        return HStack(spacing: 7) {
            Circle()
                .fill(game.accent)
                .frame(width: 6, height: 6)
                .shadow(color: game.accent, radius: 5)
                .opacity(0.5 + 0.5 * pulse)

            Text("BETTERDOCK")
                .font(.system(size: 11, weight: .black, design: .monospaced))
                .foregroundColor(.white)
                .tracking(1.8)

            Text("// BIOS 6.0")
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundColor(game.accent)
                .tracking(1.1)

            Spacer()

            HStack(spacing: 5) {
                Text("CART \(game.indexLabel)/09")
                    .font(.system(size: 8.2, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.75))
                Circle()
                    .fill(mcpEnabled ? Color(red: 0.22, green: 1.0, blue: 0.34) : Color.white.opacity(0.28))
                    .frame(width: 5, height: 5)
                Text(mcpEnabled ? "AI" : "LOCAL")
                    .font(.system(size: 7.8, weight: .black, design: .monospaced))
                    .foregroundColor(mcpEnabled ? Color(red: 0.22, green: 1.0, blue: 0.34) : .white.opacity(0.5))
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color.white.opacity(0.06))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.white.opacity(0.14), lineWidth: 0.8))
            .cornerRadius(4)
        }
        .padding(.horizontal, 12)
        .frame(height: 22)
    }

    // MARK: - Hero Interactive Live Art Showcase

    private func heroShowcase(time: Double, game: ArcadeGameKind) -> some View {
        Button {
            onSelect(game)
        } label: {
            ZStack {
                HeroArtworkCanvas(
                    game: game,
                    time: time,
                    parallax: mouseNorm,
                    mcpEnabled: mcpEnabled
                )

                // Micro CRT tear flash on cartridge hover transition
                if switchFlash > 0.02 {
                    Canvas { ctx, size in
                        for i in 0..<7 {
                            let ry = CGFloat((i * 27 + Int(time * 240)) % 95) * size.height / 100.0
                            let rh: CGFloat = 2.0 + CGFloat(i % 3) * 2.5
                            let color = i % 2 == 0 ? game.accent : game.secondaryAccent
                            ctx.fill(
                                Path(CGRect(x: 0, y: ry, width: size.width, height: rh)),
                                with: .color(color.opacity(0.32 * switchFlash))
                            )
                        }
                    }
                    .allowsHitTesting(false)
                }

                // Soft bottom scrim so typography stays razor-sharp over any artwork
                LinearGradient(
                    colors: [.clear, .clear, Color.black.opacity(0.52), Color.black.opacity(0.90)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)

                // Top-left floating genre pill + Top-right index chip
                VStack {
                    HStack {
                        HStack(spacing: 4) {
                            Rectangle()
                                .fill(game.accent)
                                .frame(width: 4, height: 8)
                            Text(game.cartTag)
                                .font(.system(size: 7.5, weight: .black, design: .monospaced))
                                .foregroundColor(.white)
                                .tracking(0.9)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.62))
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(game.accent.opacity(0.65), lineWidth: 0.9))
                        .cornerRadius(3)

                        Spacer()

                        Text("100% MOUSE")
                            .font(.system(size: 7.0, weight: .bold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.68))
                            .tracking(0.8)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2.5)
                            .background(Color.black.opacity(0.55))
                            .cornerRadius(3)
                    }
                    Spacer()
                }
                .padding(8)

                // Bottom hero title + subtitle + glowing PLAY button
                VStack {
                    Spacer()
                    HStack(alignment: .bottom, spacing: 10) {
                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(game.rawValue.uppercased())
                                .font(.system(size: 19, weight: .black, design: .monospaced))
                                .foregroundColor(.white)
                                .shadow(color: game.accent.opacity(0.85), radius: 8)
                                .shadow(color: .black, radius: 2, y: 1)
                                .tracking(1.1)
                                .lineLimit(1)
                            Text(game.menuSubtitle)
                                .font(.system(size: 7.8, weight: .bold, design: .monospaced))
                                .foregroundColor(game.accent.opacity(0.95))
                                .tracking(1.0)
                                .lineLimit(1)
                        }

                        Spacer()

                        HStack(spacing: 4) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 8.5, weight: .black))
                            Text("PLAY")
                                .font(.system(size: 9.5, weight: .black, design: .monospaced))
                                .tracking(1.0)
                        }
                        .foregroundColor(.black)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            LinearGradient(
                                colors: [game.accent, heroHovered ? .white : game.accent.opacity(0.85)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .cornerRadius(5)
                        .shadow(color: game.accent.opacity(heroHovered ? 0.95 : 0.55), radius: heroHovered ? 10 : 5)
                        .scaleEffect(heroHovered ? 1.06 : 1.0)
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
                }

                // Crisp double-tone arcade bezel corners
                HeroCornerBrackets(color: game.accent.opacity(heroHovered ? 0.95 : 0.65))
                    .allowsHitTesting(false)
            }
            .frame(height: 192)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(heroHovered ? Color.white.opacity(0.85) : game.accent.opacity(0.65), lineWidth: heroHovered ? 1.6 : 1.2)
            )
            .shadow(color: game.accent.opacity(heroHovered ? 0.42 : 0.22), radius: heroHovered ? 14 : 8, y: 2)
            .scaleEffect(heroHovered ? 1.008 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.72), value: heroHovered)
        }
        .buttonStyle(.plain)
        .onHover { heroHovered = $0 }
    }

    // MARK: - 3x3 Tactile Beveled Cartridge Rack

    private func cartridgeRack(time: Double) -> some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(ArcadeGameKind.allCases) { kind in
                let isFeatured = previewed == kind
                let isHovered = hoveredCart == kind
                let isLastSelected = selected == kind

                Button {
                    onSelect(kind)
                } label: {
                    ZStack(alignment: .leading) {
                        // Cartridge body
                        RoundedRectangle(cornerRadius: 6)
                            .fill(
                                LinearGradient(
                                    colors: isFeatured
                                        ? [kind.accent.opacity(0.24), Color(red: 0.08, green: 0.09, blue: 0.14)]
                                        : [Color.white.opacity(0.08), Color.white.opacity(0.03)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )

                        // Left phosphor edge rail
                        RoundedRectangle(cornerRadius: 2)
                            .fill(isFeatured ? kind.accent : kind.accent.opacity(0.45))
                            .frame(width: isFeatured ? 3.5 : 2.2)
                            .padding(.vertical, 6)
                            .padding(.leading, 3.5)
                            .shadow(color: isFeatured ? kind.accent : .clear, radius: 4)

                        // Subtle cartridge top grip ridges
                        VStack {
                            HStack(spacing: 2.5) {
                                Spacer()
                                ForEach(0..<4, id: \.self) { _ in
                                    Capsule()
                                        .fill(Color.white.opacity(isFeatured ? 0.28 : 0.11))
                                        .frame(width: 6, height: 1.8)
                                }
                            }
                            .padding(.trailing, 7)
                            .padding(.top, 3)
                            Spacer()
                        }

                        // Specular sweep shine across active/hovered cartridge
                        if isFeatured {
                            let sweep = CGFloat((time * 0.55).truncatingRemainder(dividingBy: 1.8)) - 0.4
                            GeometryReader { g in
                                LinearGradient(
                                    colors: [.clear, .white.opacity(0.14), .clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                                .frame(width: 42)
                                .rotationEffect(.degrees(18))
                                .offset(x: sweep * g.size.width)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .allowsHitTesting(false)
                        }

                        // Cartridge label layout
                        HStack(spacing: 7) {
                            Image(systemName: kind.symbol)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(isFeatured ? kind.accent : kind.accent.opacity(0.75))
                                .shadow(color: isFeatured ? kind.accent.opacity(0.7) : .clear, radius: 4)
                                .frame(width: 18)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(kind.rawValue.uppercased())
                                    .font(.system(size: 8.6, weight: .black, design: .monospaced))
                                    .foregroundColor(isFeatured ? .white : .white.opacity(0.84))
                                    .lineLimit(1)
                                HStack(spacing: 3) {
                                    Text(kind.indexLabel)
                                        .font(.system(size: 6.7, weight: .bold, design: .monospaced))
                                        .foregroundColor(kind.accent.opacity(isFeatured ? 0.95 : 0.65))
                                    Text("• \(kind.cartTag)")
                                        .font(.system(size: 6.5, weight: .semibold, design: .monospaced))
                                        .foregroundColor(.white.opacity(isFeatured ? 0.72 : 0.44))
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.leading, 11)
                        .padding(.trailing, 5)
                    }
                    .frame(height: 41)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(
                                isHovered
                                    ? Color.white.opacity(0.9)
                                    : (isFeatured ? kind.accent.opacity(0.88) : (isLastSelected ? kind.accent.opacity(0.45) : Color.white.opacity(0.14))),
                                lineWidth: isFeatured ? 1.25 : 0.9
                            )
                    )
                    .shadow(color: isFeatured ? kind.accent.opacity(0.32) : .clear, radius: 6, y: 1)
                    .offset(y: isHovered ? -2.0 : 0)
                    .animation(.spring(response: 0.20, dampingFraction: 0.70), value: isHovered)
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside {
                        hoveredCart = kind
                        setPreview(kind)
                    } else if hoveredCart == kind {
                        hoveredCart = nil
                    }
                }
            }
        }
    }

    // MARK: - Illuminated Hardware Console Footer Deck

    private func consoleFooterDeck(time: Double) -> some View {
        let aiGreen = Color(red: 0.22, green: 1.0, blue: 0.36)
        return HStack(spacing: 7) {
            // Dual MCP Mode Switch: EDITING (live 0-rebuild) vs PLAY (VS AI opponent)
            HStack(spacing: 5) {
                let isEdit = AIBridgeController.shared.isEditingMode
                let isPlay = AIBridgeController.shared.isPlayMode
                let editAmber = Color(red: 0.98, green: 0.74, blue: 0.18)
                let playCyan = Color(red: 0.18, green: 0.90, blue: 1.0)

                Button {
                    AIBridgeController.shared.toggleMode(.editing)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(isEdit ? editAmber : .white.opacity(0.55))
                        VStack(alignment: .leading, spacing: 0.5) {
                            Text("MCP EDITING")
                                .font(.system(size: 8.0, weight: .black, design: .monospaced))
                                .foregroundColor(isEdit ? editAmber : .white)
                            Text(isEdit ? "LIVE • 0 REBUILD" : "MODIFICA LIVE")
                                .font(.system(size: 6.2, weight: .bold, design: .monospaced))
                                .foregroundColor(isEdit ? editAmber.opacity(0.9) : .white.opacity(0.42))
                        }
                        Spacer(minLength: 0)
                        Circle()
                            .fill(isEdit ? editAmber : Color.white.opacity(0.18))
                            .frame(width: 7, height: 7)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 36)
                    .frame(maxWidth: .infinity)
                    .background(isEdit ? editAmber.opacity(0.14) : Color.white.opacity(0.05))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(isEdit ? editAmber.opacity(0.75) : Color.white.opacity(0.15), lineWidth: 1.1))
                    .cornerRadius(6)
                }
                .buttonStyle(.plain)

                Button {
                    AIBridgeController.shared.toggleMode(.play)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "gamecontroller.fill")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(isPlay ? playCyan : .white.opacity(0.55))
                        VStack(alignment: .leading, spacing: 0.5) {
                            Text("MCP PLAY")
                                .font(.system(size: 8.0, weight: .black, design: .monospaced))
                                .foregroundColor(isPlay ? playCyan : .white)
                            Text(isPlay ? "VS AI • ATTIVO" : "SFIDA L'AI")
                                .font(.system(size: 6.2, weight: .bold, design: .monospaced))
                                .foregroundColor(isPlay ? playCyan.opacity(0.9) : .white.opacity(0.42))
                        }
                        Spacer(minLength: 0)
                        Circle()
                            .fill(isPlay ? playCyan : Color.white.opacity(0.18))
                            .frame(width: 7, height: 7)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 36)
                    .frame(maxWidth: .infinity)
                    .background(isPlay ? playCyan.opacity(0.14) : Color.white.opacity(0.05))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(isPlay ? playCyan.opacity(0.75) : Color.white.opacity(0.15), lineWidth: 1.1))
                    .cornerRadius(6)
                }
                .buttonStyle(.plain)
            }

            // Sound Hardware Toggle
            Button { soundEnabled.toggle() } label: {
                HStack(spacing: 4) {
                    Image(systemName: soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.system(size: 10.5, weight: .bold))
                    Text(soundEnabled ? "SFX ON" : "MUTE")
                        .font(.system(size: 8.2, weight: .black, design: .monospaced))
                        .tracking(0.4)
                }
                .foregroundColor(soundEnabled ? .black : .white.opacity(0.75))
                .padding(.horizontal, 10)
                .frame(height: 36)
                .background(soundEnabled ? Color(red: 1.0, green: 0.86, blue: 0.20) : Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(soundEnabled ? Color.white.opacity(0.65) : Color.white.opacity(0.16), lineWidth: 1.0)
                )
                .cornerRadius(6)
                .shadow(color: soundEnabled ? Color.yellow.opacity(0.35) : .clear, radius: 5)
            }
            .buttonStyle(.plain)

            // Replay CRT Boot Sequence Button
            if let onReplayIntro {
                Button(action: onReplayIntro) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(previewed.accent.opacity(0.9))
                        .frame(width: 32, height: 36)
                        .background(Color.white.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(previewed.accent.opacity(0.35), lineWidth: 1.0)
                        )
                        .cornerRadius(6)
                }
                .buttonStyle(.plain)
                .help("Replay CRT static & glitch boot")
            }
        }
    }
}

// MARK: - Decorative CRT Corner Brackets

private struct HeroCornerBrackets: View {
    let color: Color

    var body: some View {
        Canvas { ctx, size in
            let len: CGFloat = 12
            let pad: CGFloat = 3
            var p = Path()
            // Top-left
            p.move(to: CGPoint(x: pad, y: pad + len))
            p.addLine(to: CGPoint(x: pad, y: pad))
            p.addLine(to: CGPoint(x: pad + len, y: pad))
            // Top-right
            p.move(to: CGPoint(x: size.width - pad - len, y: pad))
            p.addLine(to: CGPoint(x: size.width - pad, y: pad))
            p.addLine(to: CGPoint(x: size.width - pad, y: pad + len))
            // Bottom-left
            p.move(to: CGPoint(x: pad, y: size.height - pad - len))
            p.addLine(to: CGPoint(x: pad, y: size.height - pad))
            p.addLine(to: CGPoint(x: pad + len, y: size.height - pad))
            // Bottom-right
            p.move(to: CGPoint(x: size.width - pad - len, y: size.height - pad))
            p.addLine(to: CGPoint(x: size.width - pad, y: size.height - pad))
            p.addLine(to: CGPoint(x: size.width - pad, y: size.height - pad - len))
            ctx.stroke(p, with: .color(color), lineWidth: 1.6)
        }
    }
}

// MARK: - Live Animated Artwork per Game

private struct HeroArtworkCanvas: View {
    let game: ArcadeGameKind
    let time: Double
    let parallax: CGSize
    let mcpEnabled: Bool

    var body: some View {
        switch game {
        case .invaders:  invadersScene
        case .deadWave:  deadWaveScene
        case .glitchZ:   glitchZScene
        case .doom:      doomScene
        case .soulWash:  powerWashScene
        case .sniper:    sniperScene
        case .smash:     smashScene
        case .turret:    turretScene
        case .harmonies: harmoniesScene
        case .floor14:   floor14Scene
        }
    }

    // 1. Space Invaders — Authentic Pixel Matrices + Modern Neon Glow
    private var invadersScene: some View {
        Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size)
            ctx.fill(Path(rect), with: .linearGradient(
                Gradient(colors: [Color(red: 0.01, green: 0.03, blue: 0.06), Color(red: 0.02, green: 0.07, blue: 0.04)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
            ))

            // Parallax starfield
            for i in 0..<28 {
                let fi = Double(i)
                let x = fmod(fi * 59.3 + Double(parallax.width) * 8.0, Double(size.width))
                let y = fmod(fi * 31.7 + time * (10 + fi.truncatingRemainder(dividingBy: 4) * 5), Double(size.height))
                ctx.fill(Path(CGRect(x: x, y: y, width: 1.5, height: 1.5)),
                         with: .color(Color.white.opacity(0.25 + 0.35 * sin(time * 3 + fi))))
            }

            // Classic UFO gliding across top
            let ufoX = CGFloat(fmod(time * 44, Double(size.width + 90))) - 45
            drawPixelSprite(ctx: &ctx, rows: MenuPixels.ufo, x: ufoX, y: 18, px: 2.2, color: Color(red: 1.0, green: 0.24, blue: 0.72))

            // Classic marching alien formation
            let frameB = Int(time * 2.2) % 2 == 1
            let swayX = CGFloat(sin(time * 1.1) * 24) - parallax.width * 6
            let colors: [Color] = [
                Color(red: 0.16, green: 0.96, blue: 1.0),
                Color(red: 0.24, green: 1.0, blue: 0.34),
                Color(red: 1.0, green: 0.88, blue: 0.22)
            ]
            for row in 0..<3 {
                let rows = row == 0 ? (frameB ? MenuPixels.squidB : MenuPixels.squidA)
                         : row == 1 ? (frameB ? MenuPixels.crabB : MenuPixels.crabA)
                         : (frameB ? MenuPixels.octoB : MenuPixels.octoA)
                for col in 0..<7 {
                    let gx = size.width * 0.5 - 126 + CGFloat(col * 36) + swayX
                    let gy = 38 + CGFloat(row * 22) - parallax.height * 3
                    drawPixelSprite(ctx: &ctx, rows: rows, x: gx, y: gy, px: 2.0, color: colors[row])
                }
            }

            // Player cannon + soaring glowing laser beam (kept cleanly above the bottom title scrim!)
            let shipX = size.width * 0.5 + CGFloat(sin(time * 1.45) * 68)
            let shipY = size.height - 62
            let beamProgress = CGFloat(fmod(time * 1.9, 1.0))
            let beamY = shipY - 8 - beamProgress * 82
            ctx.fill(Path(CGRect(x: shipX + 10, y: beamY, width: 2.6, height: 18)),
                     with: .color(Color(red: 0.32, green: 1.0, blue: 0.45)))
            ctx.fill(Path(CGRect(x: shipX + 8.5, y: beamY - 2, width: 5.6, height: 22)),
                     with: .color(Color(red: 0.20, green: 1.0, blue: 0.38).opacity(0.28)))
            drawPixelSprite(ctx: &ctx, rows: MenuPixels.cannon, x: shipX, y: shipY, px: 2.1, color: Color(red: 0.24, green: 1.0, blue: 0.34))

            // Subtle explosion burst near top wave
            let expR = 4 + beamProgress * 18
            ctx.stroke(Path(ellipseIn: CGRect(x: size.width * 0.5 + swayX - expR, y: 74 - expR, width: expR * 2, height: expR * 2)),
                       with: .color(Color(red: 0.16, green: 0.96, blue: 1.0).opacity(Double(1.0 - beamProgress) * 0.55)), lineWidth: 1.5)
        }
    }

    // 2. Dead Wave — Sumi-e Crimson Blood Moon + Bundled Ink Sprites
    private var deadWaveScene: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.10, green: 0.02, blue: 0.03), Color(red: 0.22, green: 0.04, blue: 0.05), Color(red: 0.04, green: 0.02, blue: 0.03)],
                startPoint: .top, endPoint: .bottom
            )

            Canvas { ctx, size in
                drawDeadWaveBackdrop(ctx: &ctx, size: size)
            }

            deadWaveSprites
        }
    }

    private func drawDeadWaveBackdrop(ctx: inout GraphicsContext, size: CGSize) {
        let mx: CGFloat = size.width * 0.62 - parallax.width * 10
        let my: CGFloat = size.height * 0.40 - parallax.height * 6
        let r: CGFloat = 56
        let moonRect = CGRect(x: mx - r, y: my - r, width: r * 2, height: r * 2)
        let moonGrad = Gradient(colors: [
            Color(red: 1.0, green: 0.20, blue: 0.26).opacity(0.88),
            Color(red: 0.65, green: 0.04, blue: 0.10).opacity(0.55),
            .clear
        ])
        ctx.fill(Path(ellipseIn: moonRect),
                 with: .radialGradient(moonGrad, center: CGPoint(x: mx, y: my), startRadius: 6, endRadius: r * 1.45))

        let wDouble = Double(size.width)
        let hDouble = Double(size.height)
        for i in 0..<18 {
            let fi = Double(i)
            let rawX = (wDouble - time * (26.0 + fi * 1.7) + fi * 44.0).truncatingRemainder(dividingBy: wDouble + 20.0)
            let pxVal = rawX < 0 ? rawX + wDouble + 20.0 : rawX
            let pyVal = (fi * 23.0 + time * 14.0).truncatingRemainder(dividingBy: hDouble)
            let petal = CGRect(x: CGFloat(pxVal - 10.0), y: CGFloat(pyVal), width: 4.5, height: 2.2)
            ctx.fill(Path(ellipseIn: petal), with: .color(Color(red: 1.0, green: 0.22, blue: 0.30).opacity(0.55)))
        }

        let pulse = fmod(time * 1.6, 1.0)
        if pulse < 0.45 {
            let a = 1.0 - pulse / 0.45
            let pCG = CGFloat(pulse)
            var slash = Path()
            slash.move(to: CGPoint(x: 112, y: 88))
            slash.addLine(to: CGPoint(x: 280 + pCG * 90, y: 74 - pCG * 14))
            ctx.stroke(slash, with: .color(Color(red: 1.0, green: 0.85, blue: 0.45).opacity(a)), lineWidth: 2.2)
        }
    }

    private var deadWaveSprites: some View {
        HStack {
            Image("dw_survivor")
                .resizable()
                .scaledToFit()
                .frame(height: 136)
                .offset(x: 34 - parallax.width * 7, y: 4 - parallax.height * 4)
                .shadow(color: Color.red.opacity(0.45), radius: 9)
            Spacer()
            ZStack {
                Image("dw_wraith")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 108)
                    .opacity(0.65)
                    .offset(x: -60 + CGFloat(sin(time * 1.8) * 6), y: -12)
                Image("dw_brute")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 126)
                    .offset(x: 30 + parallax.width * 5, y: 8)
                Image("dw_walker")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 108)
                    .offset(x: -16 + CGFloat(cos(time * 2.0) * 5) + parallax.width * 8, y: 14)
            }
            .padding(.trailing, 32)
        }
    }

    // 3. HUMAN.EXE — Iconic Rotating PC-98 Crimson Spiral + Operator Bust + DMG Dialog!
    private var glitchZScene: some View {
        ZStack {
            // Hypnotic rotating PC-98 / vaporcore spiral
            Canvas { ctx, size in
                let cx = size.width * 0.5 - parallax.width * 8
                let cy = size.height * 0.46 - parallax.height * 5
                ctx.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .color(Color(red: 0.04, green: 0.01, blue: 0.04)))

                let armCount = 7
                for arm in 0..<armCount {
                    var path = Path()
                    let baseAngle = Double(arm) * (2.0 * .pi / Double(armCount)) + time * 1.35
                    for step in 0...38 {
                        let s = Double(step) / 38.0
                        let r = s * Double(max(size.width, size.height)) * 0.72
                        let ang = baseAngle + s * 2.7
                        let x = cx + CGFloat(cos(ang) * r)
                        let y = cy + CGFloat(sin(ang) * r)
                        if step == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    let col = arm % 2 == 0
                        ? Color(red: 0.98, green: 0.14, blue: 0.28).opacity(0.75)
                        : Color(red: 0.66, green: 0.90, blue: 0.14).opacity(0.32)
                    ctx.stroke(path, with: .color(col), lineWidth: 16)
                }

                // Concentric retro CRT rings
                for ring in 1...4 {
                    let rr = CGFloat(ring) * 38 + CGFloat(fmod(time * 24, 38))
                    ctx.stroke(
                        Path(ellipseIn: CGRect(x: cx - rr, y: cy - rr, width: rr * 2, height: rr * 2)),
                        with: .color(Color.white.opacity(0.12)), lineWidth: 1.0
                    )
                }
            }

            // Flanking ghostly pixel sprites
            HStack {
                Image("gz_cat")
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 82)
                    .opacity(0.90)
                    .offset(x: 34 + CGFloat(sin(time * 2.5) * 6) + parallax.width * 10, y: -14)
                Spacer()
                Image("gz_angel")
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 108)
                    .opacity(0.88)
                    .offset(x: -26 + CGFloat(cos(time * 2.0) * 6) + parallax.width * 8, y: -6)
            }

            // Iconic centered operator portrait
            Image("gz_hero")
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(height: 142)
                .offset(x: -parallax.width * 5, y: 6 - parallax.height * 4)
                .shadow(color: Color(red: 1.0, green: 0.18, blue: 0.42).opacity(0.55), radius: 10)

            // Mini GameBoy-inspired double-border dialog chip with animated squiggly waveform
            VStack {
                Spacer()
                HStack {
                    VStack(spacing: 1.5) {
                        Text(mcpEnabled ? "AI LINK ONLINE..." : "IT'S JUST A...")
                            .font(.system(size: 7.4, weight: .black, design: .monospaced))
                            .foregroundColor(Color(red: 0.10, green: 0.16, blue: 0.04))
                            .tracking(0.8)
                        Canvas { ctx, s in
                            var wave = Path()
                            for x in stride(from: 0, through: s.width, by: 2) {
                                let y = s.height * 0.5 + sin(Double(x) * 0.35 + time * 12) * 1.4
                                if x == 0 { wave.move(to: CGPoint(x: x, y: y)) } else { wave.addLine(to: CGPoint(x: x, y: y)) }
                            }
                            ctx.stroke(wave, with: .color(Color(red: 0.10, green: 0.16, blue: 0.04)), lineWidth: 1.1)
                        }
                        .frame(width: 88, height: 4)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color(red: 0.68, green: 0.84, blue: 0.12))
                    .overlay(Rectangle().stroke(Color(red: 0.10, green: 0.16, blue: 0.04), lineWidth: 1.4))
                    .padding(.leading, 10)
                    .padding(.bottom, 50)
                    Spacer()
                }
            }
        }
    }

    // 4. DOOM 3D — Scrolling Pseudo-3D Hell Corridor
    private var doomScene: some View {
        Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size)
            ctx.fill(Path(rect), with: .linearGradient(
                Gradient(colors: [Color(red: 0.16, green: 0.04, blue: 0.02), Color(red: 0.04, green: 0.01, blue: 0.01), Color(red: 0.22, green: 0.06, blue: 0.02)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
            ))

            let vx = size.width * 0.5 - parallax.width * 18
            let vy = size.height * 0.44 - parallax.height * 10

            // Moving perspective corridor frames
            let speed = fmod(time * 0.9, 1.0)
            for i in 0..<7 {
                let depth = (Double(i) + speed) / 7.0
                let scale = depth * depth
                let hw = size.width * 0.55 * CGFloat(scale)
                let hh = size.height * 0.58 * CGFloat(scale)
                let box = CGRect(x: vx - hw, y: vy - hh, width: hw * 2, height: hh * 2)
                let orange = Color(red: 1.0, green: 0.44, blue: 0.10)
                ctx.stroke(Path(box), with: .color(orange.opacity(0.18 + 0.52 * depth)), lineWidth: CGFloat(1.0 + depth * 2.2))

                // Glowing firelight wall torches
                if i % 2 == 0 {
                    let tGlow = CGFloat(4 + depth * 12)
                    let leftPt = CGPoint(x: box.minX + 3, y: vy)
                    let rightPt = CGPoint(x: box.maxX - 3, y: vy)
                    ctx.fill(Path(ellipseIn: CGRect(x: leftPt.x - tGlow, y: leftPt.y - tGlow, width: tGlow * 2, height: tGlow * 2)),
                             with: .color(Color.orange.opacity(0.32 * depth)))
                    ctx.fill(Path(ellipseIn: CGRect(x: rightPt.x - tGlow, y: rightPt.y - tGlow, width: tGlow * 2, height: tGlow * 2)),
                             with: .color(Color.orange.opacity(0.32 * depth)))
                }
            }

            // Glowing demon eyes in the distance
            let pulse = 0.65 + 0.35 * sin(time * 5.0)
            ctx.fill(Path(ellipseIn: CGRect(x: vx - 11, y: vy - 3, width: 5, height: 3.5)),
                     with: .color(Color.red.opacity(pulse)))
            ctx.fill(Path(ellipseIn: CGRect(x: vx + 6, y: vy - 3, width: 5, height: 3.5)),
                     with: .color(Color.red.opacity(pulse)))

            // Floating embers
            for i in 0..<18 {
                let fi = Double(i)
                let ex = fmod(fi * 49.0 + sin(time + fi) * 18, Double(size.width))
                let ey = size.height - CGFloat(fmod(time * 36 + fi * 21, Double(size.height)))
                ctx.fill(Path(ellipseIn: CGRect(x: ex, y: ey, width: 2.2, height: 2.2)),
                         with: .color(Color(red: 1.0, green: 0.65, blue: 0.16).opacity(0.75)))
            }

            // Crisp tactical crosshair
            let cx = vx + CGFloat(sin(time * 1.4) * 26)
            let cy = vy + CGFloat(cos(time * 1.1) * 8)
            var ch = Path()
            ch.move(to: CGPoint(x: cx - 10, y: cy)); ch.addLine(to: CGPoint(x: cx - 3, y: cy))
            ch.move(to: CGPoint(x: cx + 3, y: cy)); ch.addLine(to: CGPoint(x: cx + 10, y: cy))
            ch.move(to: CGPoint(x: cx, y: cy - 10)); ch.addLine(to: CGPoint(x: cx, y: cy - 3))
            ch.move(to: CGPoint(x: cx, y: cy + 3)); ch.addLine(to: CGPoint(x: cx, y: cy + 10))
            ctx.stroke(ch, with: .color(Color(red: 1.0, green: 0.86, blue: 0.25)), lineWidth: 1.5)
        }
    }

    // 5. PowerWash — Real Car Photo + Animated Diagonal Water Jet Wipe!
    private var powerWashScene: some View {
        GeometryReader { geo in
            let wipe = CGFloat(0.22 + 0.56 * (0.5 + 0.5 * sin(time * 0.95)))
            let splitX = geo.size.width * wipe

            ZStack {
                // Clean gleaming photo base
                Image("pw_car")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .brightness(0.06)
                    .saturation(1.18)

                // Dirty mud-covered side clipped to the right of the jet wipe
                ZStack {
                    Image("pw_car")
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                        .colorMultiply(Color(red: 0.42, green: 0.34, blue: 0.24))
                        .opacity(0.92)
                }
                .mask(
                    HStack(spacing: 0) {
                        Color.clear.frame(width: max(0, splitX))
                        Color.black
                    }
                )

                // Sparkling cyan high-pressure spray jet beam & bubbles
                Canvas { ctx, size in
                    var jetLine = Path()
                    jetLine.move(to: CGPoint(x: splitX, y: 0))
                    jetLine.addLine(to: CGPoint(x: splitX, y: size.height))
                    ctx.stroke(jetLine, with: .color(Color(red: 0.46, green: 0.96, blue: 1.0).opacity(0.95)), lineWidth: 2.6)
                    ctx.stroke(jetLine, with: .color(Color.white.opacity(0.55)), lineWidth: 7)

                    // Rising soap bubbles along the clean boundary
                    for i in 0..<18 {
                        let fi = Double(i)
                        let bx = splitX - CGFloat(fmod(fi * 17, 52)) + CGFloat(sin(time * 3 + fi) * 4)
                        let by = size.height - CGFloat(fmod(time * (32 + fi * 2.2) + fi * 19, Double(size.height)))
                        let r = CGFloat(2.0 + fi.truncatingRemainder(dividingBy: 3.5))
                        ctx.stroke(Path(ellipseIn: CGRect(x: bx - r, y: by - r, width: r * 2, height: r * 2)),
                                   with: .color(Color(red: 0.72, green: 0.98, blue: 1.0).opacity(0.72)), lineWidth: 1.0)
                    }
                }
            }
        }
    }

    // 6. Sniper — Emerald Night-Vision Optic Scope
    private var sniperScene: some View {
        Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size)
            ctx.fill(Path(rect), with: .linearGradient(
                Gradient(colors: [Color(red: 0.01, green: 0.09, blue: 0.06), Color(red: 0.02, green: 0.16, blue: 0.10)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
            ))

            // Rooftop silhouette skyline
            let bars: [CGFloat] = [52, 74, 44, 88, 62, 95, 58, 70, 48, 82, 60]
            let bw = size.width / CGFloat(bars.count)
            for (i, h) in bars.enumerated() {
                ctx.fill(Path(CGRect(x: CGFloat(i) * bw, y: size.height - h, width: bw - 2, height: h)),
                         with: .color(Color.black.opacity(0.55)))
            }

            // Drifting magnified optic circle
            let cx = size.width * 0.54 + CGFloat(sin(time * 0.95) * 44) - parallax.width * 10
            let cy = size.height * 0.44 + CGFloat(cos(time * 1.15) * 14) - parallax.height * 6
            let r: CGFloat = 52
            let neon = Color(red: 0.24, green: 1.0, blue: 0.64)

            ctx.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                     with: .radialGradient(Gradient(colors: [neon.opacity(0.24), .clear]),
                                           center: CGPoint(x: cx, y: cy), startRadius: 4, endRadius: r))
            ctx.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                       with: .color(neon.opacity(0.9)), lineWidth: 1.8)
            var hair = Path()
            hair.move(to: CGPoint(x: cx - r, y: cy)); hair.addLine(to: CGPoint(x: cx + r, y: cy))
            hair.move(to: CGPoint(x: cx, y: cy - r)); hair.addLine(to: CGPoint(x: cx, y: cy + r))
            ctx.stroke(hair, with: .color(neon.opacity(0.65)), lineWidth: 0.9)

            // Pulsing ruby lock dot
            ctx.fill(Path(ellipseIn: CGRect(x: cx - 3, y: cy - 3, width: 6, height: 6)),
                     with: .color(Color.red.opacity(0.6 + 0.4 * sin(time * 6))))
        }
    }

    // 7. Smash — Shimmering Neon Glass Blocks + Shattering Shards
    private var smashScene: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Color(red: 0.08, green: 0.01, blue: 0.09), Color(red: 0.02, green: 0.02, blue: 0.08)]),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)
            ))

            let cols = 7
            let bw: CGFloat = 46
            let bh: CGFloat = 22
            let startX = size.width * 0.5 - CGFloat(cols) * (bw + 5) * 0.5 - parallax.width * 8
            let startY: CGFloat = 34
            let palette: [Color] = [
                Color(red: 1.0, green: 0.24, blue: 0.68),
                Color(red: 0.26, green: 0.92, blue: 1.0),
                Color(red: 0.68, green: 0.40, blue: 1.0),
                Color(red: 1.0, green: 0.84, blue: 0.22)
            ]

            for r in 0..<3 {
                for c in 0..<cols {
                    let bx = startX + CGFloat(c) * (bw + 5)
                    let by = startY + CGFloat(r) * (bh + 6)
                    let dist = abs(sin(time * 1.4 + Double(c * 2 + r)))
                    if r == 1 && c == 3 && dist > 0.72 { continue } // Shattered gap!
                    let col = palette[(r + c) % palette.count]
                    let rr = RoundedRectangle(cornerRadius: 4).path(in: CGRect(x: bx, y: by, width: bw, height: bh))
                    ctx.fill(rr, with: .color(col.opacity(0.28 + 0.22 * dist)))
                    ctx.stroke(rr, with: .color(col.opacity(0.9)), lineWidth: 1.2)
                }
            }

            // Flying prism shards from center block
            let cx = size.width * 0.5 - parallax.width * 8
            let cy = startY + bh + 16
            let p = CGFloat(fmod(time * 1.15, 1.0))
            for i in 0..<12 {
                let ang = Double(i) * (2.0 * .pi / 12.0) + 0.2
                let d = p * 82
                let sx = cx + CGFloat(cos(ang)) * d
                let sy = cy + CGFloat(sin(ang)) * d + p * p * 28
                let tri = Path { path in
                    path.move(to: CGPoint(x: sx, y: sy - 5))
                    path.addLine(to: CGPoint(x: sx + 5, y: sy + 4))
                    path.addLine(to: CGPoint(x: sx - 4, y: sy + 3))
                    path.closeSubpath()
                }
                ctx.fill(tri, with: .color(palette[i % palette.count].opacity(Double(1.0 - p))))
            }
        }
    }

    // 8. Turret — 360° Golden Radar Sweep + Triple Plasma Fan
    private var turretScene: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .radialGradient(Gradient(colors: [Color(red: 0.08, green: 0.07, blue: 0.02), Color.black]),
                                           center: CGPoint(x: size.width * 0.5, y: size.height * 0.5),
                                           startRadius: 10, endRadius: size.width * 0.6))

            let cx = size.width * 0.5 - parallax.width * 6
            let cy = size.height * 0.48 - parallax.height * 4
            let gold = Color(red: 1.0, green: 0.90, blue: 0.22)

            for ring in 1...4 {
                let r = CGFloat(ring) * 26
                ctx.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                           with: .color(gold.opacity(0.18)), lineWidth: 0.9)
            }

            // Rotating radar cone + triple-fan plasma tracers
            let ang = time * 1.9
            var cone = Path()
            cone.move(to: CGPoint(x: cx, y: cy))
            cone.addArc(center: CGPoint(x: cx, y: cy), radius: 112,
                        startAngle: .radians(ang - 0.38), endAngle: .radians(ang), clockwise: false)
            cone.closeSubpath()
            ctx.fill(cone, with: .color(gold.opacity(0.16)))

            let pulse = CGFloat(fmod(time * 2.4, 1.0))
            for spread in [-0.22, 0.0, 0.22] {
                let a = ang + spread
                let d1 = 16 + pulse * 86
                var bolt = Path()
                bolt.move(to: CGPoint(x: cx + CGFloat(cos(a)) * d1, y: cy + CGFloat(sin(a)) * d1))
                bolt.addLine(to: CGPoint(x: cx + CGFloat(cos(a)) * (d1 + 14), y: cy + CGFloat(sin(a)) * (d1 + 14)))
                ctx.stroke(bolt, with: .color(gold), lineWidth: 2.2)
            }

            // Central armored core
            ctx.fill(Path(ellipseIn: CGRect(x: cx - 10, y: cy - 10, width: 20, height: 20)), with: .color(gold))
            ctx.stroke(Path(ellipseIn: CGRect(x: cx - 14, y: cy - 14, width: 28, height: 28)),
                       with: .color(Color.orange.opacity(0.75)), lineWidth: 1.4)
        }
    }

    private var floor14Scene: some View {
        let amber = Color(red: 1.0, green: 0.69, blue: 0.12)
        return ZStack {
            Color(red: 0.06, green: 0.04, blue: 0.01)
            VStack(spacing: 4) {
                Text("YOU")
                    .font(.system(size: 26, weight: .black, design: .monospaced))
                    .foregroundColor(amber)
                    .shadow(color: amber.opacity(0.65), radius: 8)
                Text("HUMANS 55 ↓ · AGENTS 01 ↑")
                    .font(.system(size: 6.8, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.85))
                HStack(spacing: 5) {
                    Text("[y]")
                        .font(.system(size: 7.5, weight: .black, design: .monospaced))
                        .foregroundColor(.black)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(amber).cornerRadius(2)
                    Text("[N]")
                        .font(.system(size: 7.5, weight: .black, design: .monospaced))
                        .foregroundColor(.white)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Color.red.opacity(0.85)).cornerRadius(2)
                }
            }
        }
    }

    // 9. Harmonies — Serene Concentric Interference Ripple Mandalas
    private var harmoniesScene: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(
                        Gradient(colors: [Color(red: 0.03, green: 0.01, blue: 0.07), Color(red: 0.01, green: 0.02, blue: 0.06)]),
                        startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)
                     ))

            let centers: [(CGPoint, Color)] = [
                (CGPoint(x: size.width * 0.34 - parallax.width * 9, y: size.height * 0.44), Color(red: 0.16, green: 0.94, blue: 1.0)),
                (CGPoint(x: size.width * 0.66 + parallax.width * 9, y: size.height * 0.46), Color(red: 0.98, green: 0.24, blue: 0.88)),
                (CGPoint(x: size.width * 0.50, y: size.height * 0.30 - parallax.height * 8), Color(red: 0.64, green: 0.46, blue: 1.0))
            ]

            for (idx, item) in centers.enumerated() {
                for ring in 0..<5 {
                    let phase = fmod(time * 0.42 + Double(ring) * 0.2 + Double(idx) * 0.13, 1.0)
                    let r = CGFloat(phase) * 140
                    ctx.stroke(
                        Path(ellipseIn: CGRect(x: item.0.x - r, y: item.0.y - r, width: r * 2, height: r * 2)),
                        with: .color(item.1.opacity((1.0 - phase) * 0.72)),
                        lineWidth: 1.6
                    )
                }
                ctx.fill(Path(ellipseIn: CGRect(x: item.0.x - 3.5, y: item.0.y - 3.5, width: 7, height: 7)),
                         with: .color(.white.opacity(0.85)))
            }
        }
    }

    private func drawPixelSprite(ctx: inout GraphicsContext, rows: [String], x: CGFloat, y: CGFloat, px: CGFloat, color: Color) {
        for (ry, row) in rows.enumerated() {
            for (rx, ch) in row.enumerated() where ch == "#" {
                let r = CGRect(x: x + CGFloat(rx) * px, y: y + CGFloat(ry) * px, width: px + 0.2, height: px + 0.2)
                ctx.fill(Path(r), with: .color(color))
            }
        }
    }
}

// MARK: - Authentic 1978 Invaders Matrices for Hero Preview

private enum MenuPixels {
    static let squidA = ["....###....", "...#####...", "..#######..", ".##.###.##.", ".#########.", "...#.#.#...", "..#.#.#.#..", ".#.#...#.#."]
    static let squidB = ["....###....", "...#####...", "..#######..", ".##.###.##.", ".#########.", "..#.#.#.#..", ".#.#.#.#.#.", "...#...#..."]
    static let crabA  = ["..#.....#..", "...#...#...", "..#######..", ".##.###.##.", "###########", "#.#######.#", "#.#.....#.#", "...##.##..."]
    static let crabB  = ["..#.....#..", "#..#...#..#", "#.#######.#", "###.###.###", "###########", ".#########.", "..#.....#..", ".#.......#."]
    static let octoA  = ["....####....", ".##########.", "############", "###..##..###", "############", "..###..###..", ".##..##..##.", "##........##"]
    static let octoB  = ["....####....", ".##########.", "############", "###..##..###", "############", "...##..##...", "..##.##.##..", "#..#....#..#"]
    static let ufo    = [".....######.....", "...##########...", "..############..", ".##.##.##.##.##.", "################", "..###..##..###..", "...#........#..."]
    static let cannon = [".....#.....", "....###....", "....###....", ".#########.", "###########", "###########", "###########"]
}
