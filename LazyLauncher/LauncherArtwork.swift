import AppKit

enum LauncherArtwork {
    static var desktopImage: NSImage {
        NSImage(size: NSSize(width: 128, height: 128), flipped: false) { rect in
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            let mask = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 29, yRadius: 29)
            mask.addClip()
            NSGradient(colors: [NSColor(srgbRed: 0.13, green: 0.21, blue: 0.72, alpha: 1),
                                NSColor(srgbRed: 0.12, green: 0.65, blue: 0.98, alpha: 1),
                                NSColor(srgbRed: 0.85, green: 0.99, blue: 0.98, alpha: 1)])?.draw(in: rect, angle: -78)
            NSColor.white.withAlphaComponent(0.94).setFill()
            NSBezierPath(ovalIn: NSRect(x: 79, y: 74, width: 25, height: 25)).fill()
            for (i, color) in [NSColor.systemCyan, NSColor.systemBlue, NSColor.systemIndigo].enumerated() {
                let wave = NSBezierPath()
                let y = CGFloat(69 - i * 18)
                wave.move(to: NSPoint(x: -8, y: y))
                wave.curve(to: NSPoint(x: 140, y: y - 5),
                           controlPoint1: NSPoint(x: 46, y: y + (i == 1 ? -62 : 42)),
                           controlPoint2: NSPoint(x: 82, y: y + (i == 1 ? 58 : -66)))
                wave.line(to: NSPoint(x: 140, y: -2))
                wave.line(to: NSPoint(x: -8, y: -2))
                wave.close()
                NSGradient(starting: color, ending: color.blended(withFraction: 0.45, of: .black) ?? color)?
                    .draw(in: wave, angle: -69)
            }
            NSColor.white.withAlphaComponent(0.6).setStroke()
            mask.lineWidth = 3
            mask.stroke()
            return true
        }
    }

    static var arcadeImage: NSImage {
        NSImage(size: NSSize(width: 128, height: 128), flipped: true) { rect in
            let mask = NSBezierPath(roundedRect: rect.insetBy(dx: 2, dy: 2), xRadius: 28, yRadius: 28)
            NSColor(srgbRed: 0.05, green: 0.06, blue: 0.09, alpha: 1).setFill()
            mask.fill()
            NSColor(srgbRed: 0.96, green: 0.17, blue: 0.92, alpha: 0.55).setStroke()
            mask.lineWidth = 3
            mask.stroke()

            let sprite: [String] = [
                "..#.....#..",
                "...#...#...",
                "..#######..",
                ".##.###.##.",
                "###########",
                "#.#######.#",
                "#.#.....#.#",
                "...##.##..."
            ]
            let p: CGFloat = 8
            let ox = (rect.width - CGFloat(sprite[0].count) * p) / 2
            let oy = (rect.height - CGFloat(sprite.count) * p) / 2 - 4
            for (r, line) in sprite.enumerated() {
                for (c, ch) in line.enumerated() where ch == "#" {
                    let color: NSColor = r < 2 ? NSColor(srgbRed: 0.96, green: 0.17, blue: 0.92, alpha: 1)
                        : (r < 5 ? NSColor(srgbRed: 0.15, green: 0.93, blue: 0.98, alpha: 1)
                        : NSColor(srgbRed: 0.98, green: 0.94, blue: 0.17, alpha: 1))
                    color.setFill()
                    NSBezierPath(rect: NSRect(x: ox + CGFloat(c) * p, y: oy + CGFloat(r) * p, width: p, height: p)).fill()
                }
            }
            NSColor(srgbRed: 0.18, green: 0.98, blue: 0.22, alpha: 1).setFill()
            NSBezierPath(rect: NSRect(x: 42, y: 98, width: 44, height: 10)).fill()
            NSBezierPath(rect: NSRect(x: 59, y: 90, width: 10, height: 8)).fill()
            return true
        }
    }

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
        if url == LauncherRecord.desktopURL { return desktopImage }
        if url == LauncherRecord.arcadeURL { return arcadeImage }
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
