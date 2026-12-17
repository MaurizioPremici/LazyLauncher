import AppKit
import ImageIO
import UniformTypeIdentifiers

struct CustomIconStore {
    let directory: URL
    static let supportedTypes: [UTType] = [.image, .svg]
    private static let maximumSide = 512

    private func path(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension("png")
    }

    func image(for id: UUID) -> NSImage? {
        NSImage(contentsOf: path(id))
    }

    private static func thumbnail(at sourceURL: URL) throws -> CGImage? {
        if sourceURL.pathExtension.lowercased() == "svg" {
            // AppKit draws SVG directly at the target resolution, including viewBox-only files.
            guard let image = NSImage(data: try Data(contentsOf: sourceURL)),
                  image.size.width.isFinite, image.size.height.isFinite,
                  image.size.width > 0, image.size.height > 0 else { return nil }
            let longest = max(image.size.width, image.size.height)
            let side = CGFloat(maximumSide)
            var rect = CGRect(x: 0, y: 0,
                              width: max(1, (image.size.width / longest * side).rounded()),
                              height: max(1, (image.size.height / longest * side).rounded()))
            return image.cgImage(forProposedRect: &rect, context: nil, hints: nil)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumSide,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    // Render a bounded, oriented copy. The original image and app bundle stay untouched.
    func save(_ sourceURL: URL, for id: UUID) throws -> NSImage {
        guard let thumbnail = try Self.thumbnail(at: sourceURL),
              let bitmap = LauncherArtwork.normalized(thumbnail),
              let png = NSBitmapImageRep(cgImage: bitmap).representation(using: .png, properties: [:]),
              let icon = NSImage(data: png) else { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try png.write(to: path(id), options: .atomic)
        return icon
    }

    func remove(_ id: UUID) throws {
        if FileManager.default.fileExists(atPath: path(id).path) { try FileManager.default.removeItem(at: path(id)) }
    }
}
