//
//  LauncherSize.swift
//  FloatLaunch
//
//  Created by Maurizio Premici on 03/09/2026.
//

import CoreGraphics

enum LauncherSize {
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
}
