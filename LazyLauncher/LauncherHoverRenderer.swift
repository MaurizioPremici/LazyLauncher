import MetalKit

/// One pipeline for all windows. The texture and drawable belong to the hovered icon.
@MainActor
final class LauncherHoverRenderer {
    static let shared = LauncherHoverRenderer()
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let library = device.makeDefaultLibrary() else { return nil }
        let config = MTLRenderPipelineDescriptor()
        config.vertexFunction = library.makeFunction(name: "hoverVertex")
        config.fragmentFunction = library.makeFunction(name: "hoverFragment")
        config.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let pipeline = try? device.makeRenderPipelineState(descriptor: config) else { return nil }
        self.device = device
        self.queue = queue
        self.pipeline = pipeline
    }

    func texture(for image: CGImage) -> MTLTexture? {
        // AppKit may supply a cropped image with a padded stride or a wide-gamut
        // color space. Normalize once on entry, preserving premultiplied alpha.
        let w = image.width, h = image.height
        let spec = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h,
                                                           mipmapped: false)
        spec.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: spec),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = c.data else { return nil }
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        texture.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: data, bytesPerRow: c.bytesPerRow)
        return texture
    }

    private struct Uniforms {
        let canvas: SIMD4<Float>
        let motion: SIMD4<Float>
        let effect: SIMD4<Float>
        let interaction: SIMD4<Float>
    }

    func draw(_ texture: MTLTexture, into target: MTLTexture, center: CGPoint, side: CGFloat,
              style: LauncherEffectStyle, frame: LauncherHoverMotion.Frame) -> MTLCommandBuffer? {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let commands = queue.makeCommandBuffer(),
              let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        let dimension = Float(max(texture.width, texture.height))
        var uniforms = Uniforms(
            canvas: SIMD4(Float(center.x), Float(center.y), Float(side), Float(frame.time)),
            motion: SIMD4(Float(frame.offset.x / 100), Float(frame.offset.y / 100), Float(frame.scale), Float(frame.angle)),
            effect: SIMD4(Float(frame.strength), Float(style.shaderIndex ?? 0),
                          dimension / Float(texture.width), dimension / Float(texture.height)),
            interaction: SIMD4(Float(frame.pointer.x), Float(frame.pointer.y),
                               Float(frame.exitProgress), Float(frame.intensity))
        )
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.setFragmentTexture(texture, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        return commands
    }
}
