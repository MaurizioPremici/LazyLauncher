import AppKit
import MetalKit
import Testing
@testable import LazyLauncher

struct HoverEffectTests {
    @Test(arguments: [LauncherEffectStyle.splash, .fire])
    func motionFadesToRestAndCanResumeWithoutJumping(_ style: LauncherEffectStyle) {
        var motion = LauncherHoverMotion(style: style, at: 0)
        let moving = motion.frame(at: 0.3)
        #expect(moving.intensity == 1)
        #expect(moving.offset != motion.frame(at: 0.55).offset)
        #expect(moving.angle != motion.frame(at: 0.55).angle)
        motion.setHovered(false, at: 0.6)
        let partial = motion.frame(at: 0.81)
        #expect(abs(partial.intensity - 0.5) < 0.001)
        motion.setHovered(true, at: 0.81)
        #expect(motion.frame(at: 0.81).offset == partial.offset)
        #expect(motion.frame(at: 0.81).angle == partial.angle)
        #expect(motion.frame(at: 1.0).intensity == 1)
        motion.setHovered(false, at: 1.0)
        let end = motion.frame(at: 1.0 + motion.settings.fadeOut + 0.01)
        #expect(end.intensity == 0)
        #expect(end.offset == .zero)
        #expect(end.scale == 1)
        #expect(end.angle == 0)
    }

    @Test(.enabled(if: MTLCreateSystemDefaultDevice()?.hasUnifiedMemory == true))
    @MainActor func gpuDrawsDifferentFramesAndRemovesAllParticlesOnExit() throws {
        let renderer = try #require(LauncherHoverRenderer.shared)
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let bitmap = try #require(CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8,
                                           bytesPerRow: 256, space: space,
                                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        bitmap.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        bitmap.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        let icon = try #require(bitmap.makeImage())
        let texture = try #require(renderer.texture(for: icon))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 144,
                                                                 height: 144, mipmapped: false)
        descriptor.usage = .renderTarget
        descriptor.storageMode = .shared
        let target = try #require(renderer.device.makeTexture(descriptor: descriptor))
        func render(_ motion: LauncherHoverMotion, at time: Double) throws -> [UInt32] {
            let frame = motion.frame(at: time, pointer: CGPoint(x: sin(time * 4), y: cos(time * 4)))
            let commands = try #require(renderer.draw(texture, into: target, center: CGPoint(x: 72, y: 72),
                                                       side: 64, style: motion.style, frame: frame))
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.status == .completed)
            var pixels = [UInt32](repeating: 0, count: 144 * 144)
            target.getBytes(&pixels, bytesPerRow: 144 * 4, from: MTLRegionMake2D(0, 0, 144, 144), mipmapLevel: 0)
            return pixels
        }
        let styles = LauncherEffectStyle.allCases.filter { $0.shaderIndex != nil }
        #expect(Set(styles.compactMap(\.shaderIndex)) == Set(0..<14))
        var restingPixels: [UInt32]?
        for style in styles {
            var motion = LauncherHoverMotion(style: style, at: 0)
            let first = try render(motion, at: 0.15)
            let second = try render(motion, at: 0.65)
            let animated = first != second
            #expect(animated, "Expected motion in \(style.title)")
            #expect(first.contains { $0 >> 24 > 0 })
            motion.setHovered(false, at: 0.65)
            let rest = try render(motion, at: 1.2)
            #expect(rest.filter { $0 >> 24 > 0 }.count == 64 * 64)
            #expect(rest[72 * 144 + 72] == 0xffff0000)
            if let restingPixels {
                let clean = rest == restingPixels
                #expect(clean, "Unexpected residual effect in \(style.title)")
            } else { restingPixels = rest }
        }
    }

    @Test func fullMenuFitsAtAllFourCornersOnEitherDisplay() {
        for screen in [CGRect(x: -1920, y: -105, width: 1920, height: 1080),
                       CGRect(x: 0, y: 0, width: 1280, height: 720)] {
            for x in [screen.minX, screen.maxX - 64] {
                for y in [screen.minY, screen.maxY - 64] {
                    let icon = CGRect(x: x, y: y, width: 64, height: 64)
                    let size = CGSize(width: 410, height: 675)
                    let p = LauncherMenuPlacement.origin(for: size, icon: icon, screen: screen)
                    let frame = CGRect(x: p.x, y: p.y - size.height, width: size.width, height: size.height)
                    #expect(screen.contains(frame))
                    #expect(!frame.intersects(icon))
                }
            }
        }
    }

    @Test func randomAvoidsOffAndThePreviousEffect() {
        var last: LauncherEffectStyle?
        for _ in 0..<120 {
            let next = LauncherEffectStyle.random.resolve(excluding: last)
            #expect(next != last && next != .random && next != .off)
            last = next
        }
    }

    @Test @MainActor func previewsDoNotCommitAndSlidersUseTheCurrentScope() throws {
        var edits: [(EffectParameter, Double, IconScope)] = []
        var effects: [LauncherEffectStyle] = []
        let panel = AppearanceControl(size: .small, opacity: 1, effect: .electric,
                                      image: NSImage(systemSymbolName: "folder.fill", accessibilityDescription: nil),
                                      onAdjustment: { edits.append(($0,$1,$2)) },
                                      onSize: { _,_ in }, onOpacity: { _,_ in },
                                      onEffect: { effect,_ in effects.append(effect) })
        let buttons = panel.subviews.compactMap { $0 as? NSButton }
        #expect(buttons.count == LauncherEffectStyle.allCases.count)
        for button in buttons {
            #expect(button.image != nil)
            #expect(panel.bounds.contains(button.frame))
            panel.preview(at: CGPoint(x: button.frame.midX, y: button.frame.midY))
        }
        panel.endTracking()
        #expect(effects.isEmpty && edits.isEmpty)
        let selector = try #require(panel.subviews.compactMap { $0 as? NSSegmentedControl }.first)
        let sliders = panel.subviews.compactMap { $0 as? NSSlider }.filter { $0.maxValue <= 3 }
        #expect(sliders.count == 3)
        for (i, slider) in sliders.enumerated() {
            selector.selectedSegment = i % 2
            slider.doubleValue = [1.73, 0.562, 0.313][i]
            _ = slider.sendAction(slider.action, to: slider.target)
        }
        #expect(edits.map { $0.0 } == [.speed, .intensity, .fadeOut])
        #expect(edits.map { $0.1 } == [1.7, 0.56, 0.31])
        #expect(edits.map { $0.2 } == [.allIcons, .thisIcon, .allIcons])
    }

    @Test func speedStrengthAndExitHaveIndependentTiming() {
        let base = LauncherHoverMotion(style: .splash, at: 0).frame(at: 0.4)
        var motion = LauncherHoverMotion(style: .splash, at: 0,
                                          settings: HoverSettings(speed: 2, intensity: 0.5, fadeOut: 1.0))
        let faster = motion.frame(at: 0.2)
        #expect(faster.time == base.time)
        #expect(faster.offset.y == base.offset.y / 2)
        motion.setHovered(false, at: 0.5)
        #expect(motion.frame(at: 1).intensity == 0.5)
        #expect(motion.frame(at: 1.5).offset == .zero)
        var instant = LauncherHoverMotion(style: .glitch, at: 0, settings: HoverSettings(fadeOut: 0))
        instant.setHovered(false, at: 0.4)
        #expect(instant.frame(at: 0.4).strength == 0)
    }

    @Test func adjustmentsPersistWithoutOverwritingOtherProperties() throws {
        var c = LauncherConfiguration.empty
        let a = LauncherRecord(profileID: c.activeProfileID, applicationPath: "/A.app")
        let created = c.createProfile(named: "Second")
        let profile = try #require(created)
        let b = LauncherRecord(profileID: profile.id, applicationPath: "/B.app")
        c.launchers = [a,b]
        c.rotationMultiplier = 2.5
        #expect(c.settings(for: a.id, style: .rotation).speed == 2.5)
        #expect(c.settings(for: a.id, style: .galaxy).speed == 1)
        c.adjust(.intensity, to: 0.44, for: a.id, scope: .thisIcon)
        c.adjust(.speed, to: 9, for: b.id, scope: .allIcons)
        c.adjust(.fadeOut, to: -1, for: b.id, scope: .thisIcon)
        let saved = try JSONDecoder().decode(LauncherConfiguration.self, from: JSONEncoder().encode(c))
        #expect(saved.settings(for: a.id, style: .fire) == HoverSettings(speed: 3, intensity: 0.44, fadeOut: 0.42))
        #expect(saved.settings(for: b.id, style: .smoke) == HoverSettings(speed: 3, intensity: 1, fadeOut: 0))
        #expect(saved.settings(for: UUID(), style: .smoke).speed == 3)
    }
}
