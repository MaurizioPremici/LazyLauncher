import CoreGraphics

enum LauncherSize: String, Codable, CaseIterable, Equatable {
    case small
    case medium

    var points: CGFloat {
        switch self {
        case .small:
            return 48
        case .medium:
            return 72
        }
    }

    var title: String {
        switch self {
        case .small:
            return "Small"
        case .medium:
            return "Medium"
        }
    }

    var runningIndicatorSize: CGSize {
        switch self {
        case .small:
            return CGSize(width: 26, height: 3)
        case .medium:
            return CGSize(width: 38, height: 4)
        }
    }
}
