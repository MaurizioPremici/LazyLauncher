import CoreGraphics

enum LauncherSize: String, Codable, CaseIterable {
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
}
