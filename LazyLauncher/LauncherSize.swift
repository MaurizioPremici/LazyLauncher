import CoreGraphics

struct LauncherSize: Codable, Equatable {
    static let minimum = 24
    static let maximum = 120
    static let small = LauncherSize(points: 48)
    static let medium = LauncherSize(points: 72)

    private let value: Int

    init(points: Int) {
        value = min(max(points, Self.minimum), Self.maximum)
    }

    var points: CGFloat { CGFloat(value) }
    var title: String { "\(value) pt" }

    // A standard macOS icon fills roughly 81% of its nominal square.
    // Keep that visible size while reserving a fixed strip for the running mark.
    var artworkSide: CGFloat { (points * 0.81).rounded() }
    static let markerStrip: CGFloat = 3
    var panelSide: CGFloat { artworkSide + Self.markerStrip }
    var artworkFrame: CGRect {
        CGRect(x: 1, y: Self.markerStrip, width: artworkSide, height: artworkSide)
    }

    var runningIndicatorSize: CGSize {
        CGSize(width: (points / 2 + 2).rounded(), height: (points / 18).rounded())
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let number = try? container.decode(Int.self) {
            self.init(points: number)
            return
        }
        switch try container.decode(String.self) {
        case "small": self = .small
        case "medium": self = .medium
        default:
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Invalid launcher size")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}
