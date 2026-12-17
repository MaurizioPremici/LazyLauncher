import AppKit

struct BarDecoration: Equatable {
    let frame: CGRect
    let glass: Bool
    let dividers: [CGRect]

    static func make(frames: [CGRect], separators: Set<Int>, glass: Bool, screen: CGRect) -> [BarDecoration] {
        guard glass || !separators.isEmpty else { return [] }
        return LauncherLayout.runs(frames).compactMap { run in
            let marked = run.filter { separators.contains($0) }
            guard glass || !marked.isEmpty else { return nil }
            let members = run.map { frames[$0] }
            let bounds = members.reduce(CGRect.null) { $0.union($1) }
            let axis = LauncherLayout.direction(of: members)
            let horizontal = axis == .horizontal
            let padding = min(7, max(4, (min(bounds.width, bounds.height) * 0.17).rounded()))
            let inset = marked.isEmpty ? padding : padding + 4
            let region = bounds.insetBy(dx: horizontal ? -inset : -padding,
                                        dy: horizontal ? -padding : -inset).intersection(screen)
            guard !region.isNull, !region.isEmpty else { return nil }
            let dividers = marked.map { i -> CGRect in
                let item = frames[i]
                let length = (item.width * 0.62).rounded()
                let halfGap = (LauncherLayout.dividerSpace + axis.gap) / 2
                if horizontal {
                    return CGRect(x: max(1, (item.minX - region.minX - halfGap).rounded()),
                                  y: (item.midY - region.minY - length / 2).rounded(), width: 1, height: length)
                }
                return CGRect(x: (item.midX - region.minX - length / 2).rounded(),
                              y: min(region.height - 2, (item.maxY - region.minY + halfGap).rounded()),
                              width: length, height: 1)
            }
            return BarDecoration(frame: region, glass: glass, dividers: dividers)
        }
    }
}

@MainActor
private final class BarSurface: NSView {
    private let material = NSVisualEffectView()
    private let finish = Finish()
    private var decoration: BarDecoration?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        material.blendingMode = .behindWindow
        material.material = .popover
        material.state = .active
        material.wantsLayer = true
        material.layer?.masksToBounds = true
        material.layer?.cornerCurve = .continuous
        for view in [material, finish] {
            view.frame = bounds
            view.autoresizingMask = [.width, .height]
            addSubview(view)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(_ value: BarDecoration) {
        guard decoration != value else { return }
        decoration = value
        material.isHidden = !value.glass
        let radius = min(28, min(value.frame.width, value.frame.height) * 0.3)
        material.layer?.cornerRadius = radius
        finish.radius = radius
        finish.decoration = value
        finish.needsDisplay = true
    }

    private final class Finish: NSView {
        var radius: CGFloat = 0
        var decoration: BarDecoration?
        override func draw(_ dirtyRect: NSRect) {
            guard let decoration else { return }
            if decoration.glass {
                let edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
                NSGradient(colors: [.white.withAlphaComponent(0.20), .white.withAlphaComponent(0.03),
                                    .black.withAlphaComponent(0.055)])?.draw(in: edge, angle: -86)
                NSColor.white.withAlphaComponent(0.34).setStroke()
                edge.lineWidth = 1
                edge.stroke()
            }
            for line in decoration.dividers {
                let shadow = line.insetBy(dx: -0.75, dy: -0.75)
                NSColor.black.withAlphaComponent(0.30).setFill()
                NSBezierPath(roundedRect: shadow, xRadius: 1.5, yRadius: 1.5).fill()
                NSColor.white.withAlphaComponent(0.76).setFill()
                NSBezierPath(roundedRect: line, xRadius: 0.5, yRadius: 0.5).fill()
            }
        }
    }
}

/// Plates sit one level behind the launchers. No background panel takes input.
@MainActor
final class BarSurfaces {
    private var panels: [NSPanel] = []

    func update(_ decorations: [BarDecoration], dimmed: Bool) {
        while panels.count > decorations.count { panels.removeLast().close() }
        for (index, value) in decorations.enumerated() {
            if index == panels.count {
                let panel = NSPanel(contentRect: value.frame, styleMask: [.borderless, .nonactivatingPanel],
                                    backing: .buffered, defer: false)
                panel.isOpaque = false
                panel.isReleasedWhenClosed = false
                panel.backgroundColor = .clear
                panel.ignoresMouseEvents = true
                panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1)
                panel.hidesOnDeactivate = false
                panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
                panel.contentView = BarSurface(frame: CGRect(origin: .zero, size: value.frame.size))
                panels.append(panel)
            }
            let panel = panels[index]
            panel.hasShadow = value.glass
            panel.alphaValue = dimmed ? 0.40 : 1
            if panel.frame != value.frame { panel.setFrame(value.frame, display: true) }
            (panel.contentView as? BarSurface)?.apply(value)
            if !panel.isVisible { panel.orderFrontRegardless() }
        }
    }

    func setDimmed(_ dimmed: Bool) {
        for panel in panels { panel.animator().alphaValue = dimmed ? 0.40 : 1 }
    }
}
