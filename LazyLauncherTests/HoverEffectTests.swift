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
        let end = motion.frame(at: 1.0 + LauncherHoverMotion.fadeDuration + 0.01)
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
            let commands = try #require(renderer.draw(texture, into: target, center: CGPoint(x: 72, y: 72),
                                                       side: 64, style: motion.style, frame: motion.frame(at: time)))
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.status == .completed)
            var pixels = [UInt32](repeating: 0, count: 144 * 144)
            target.getBytes(&pixels, bytesPerRow: 144 * 4, from: MTLRegionMake2D(0, 0, 144, 144), mipmapLevel: 0)
            return pixels
        }
        for style in [LauncherEffectStyle.splash, .fire] {
            var motion = LauncherHoverMotion(style: style, at: 0)
            let first = try render(motion, at: 0.15)
            let second = try render(motion, at: 0.65)
            #expect(first != second)
            #expect(first.filter { $0 >> 24 > 0 }.count > 64 * 64)
            motion.setHovered(false, at: 0.65)
            let rest = try render(motion, at: 1.2)
            #expect(rest.filter { $0 >> 24 > 0 }.count == 64 * 64)
            #expect(rest[72 * 144 + 72] == 0xffff0000)
        }
    }

    @Test func fullMenuFitsAtAllFourCornersOnEitherDisplay() {
        for screen in [CGRect(x: -1920, y: -105, width: 1920, height: 1080),
                       CGRect(x: 0, y: 0, width: 1280, height: 720)] {
            for x in [screen.minX, screen.maxX - 64] {
                for y in [screen.minY, screen.maxY - 64] {
                    let icon = CGRect(x: x, y: y, width: 64, height: 64)
                    let size = CGSize(width: 324, height: 470)
                    let p = LauncherMenuPlacement.origin(for: size, icon: icon, screen: screen)
                    let frame = CGRect(x: p.x, y: p.y - size.height, width: size.width, height: size.height)
                    #expect(screen.contains(frame))
                    #expect(!frame.intersects(icon))
                }
            }
        }
    }
}
