import AppKit

enum LauncherArtwork {
    static var trashIsFull: Bool { containsItems(at: LauncherRecord.trashURL) }

    static func containsItems(at directory: URL) -> Bool {
        var url = directory
        url.removeCachedResourceValue(forKey: .directoryEntryCountKey)
        guard let count = try? url.resourceValues(forKeys: [.directoryEntryCountKey]).directoryEntryCount,
              count > 0 else { return false }
        return count > 1 || !FileManager.default.fileExists(atPath: url.appendingPathComponent(".DS_Store").path)
    }

    static var trashImage: NSImage {
        NSImage(named: trashIsFull ? NSImage.trashFullName : NSImage.trashEmptyName)
            ?? NSWorkspace.shared.icon(forFile: LauncherRecord.trashURL.path)
    }

    // Normalize once at load time. Bundle icons often include a transparent
    // border of about 10% per side, but the amount varies between apps.
    static func image(for url: URL) -> NSImage {
        let original = url == LauncherRecord.trashURL ? trashImage : NSWorkspace.shared.icon(forFile: url.path)
        var rect = CGRect(x: 0, y: 0, width: 256, height: 256)
        guard let source = original.cgImage(forProposedRect: &rect, context: nil, hints: nil),
              let image = normalized(source) else { return original }
        return NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    }

    static func normalized(_ source: CGImage) -> CGImage? {
        let w = source.width, h = source.height
        guard let context = CGContext(data: nil, width: w, height: h,
                                      bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = context.data else { return nil }
        context.draw(source, in: CGRect(x: 0, y: 0, width: w, height: h))
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        var left = w, right = -1, top = h, bottom = -1
        for y in 0..<h {
            let row = y * context.bytesPerRow
            for x in 0..<w where pixels[row + 4 * x + 3] >= 64 {
                left = min(left, x)
                top = min(top, y)
                right = max(right, x)
                bottom = max(bottom, y)
            }
        }
        guard left <= right && top <= bottom else { return nil }
        let bounds = CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)
        let crop = bounds.insetBy(dx: -1, dy: -1).intersection(CGRect(x: 0, y: 0, width: w, height: h))
        return source.cropping(to: crop)
    }
}
