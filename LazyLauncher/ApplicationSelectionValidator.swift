//
//  ApplicationSelectionValidator.swift
//  LazyLauncher
//
//  Created by Maurizio Premici on 03/09/2026.
//

import Foundation

enum ApplicationSelectionValidator {

    static func accepts(_ url: URL) -> Bool {
        url.pathExtension.caseInsensitiveCompare("app") == .orderedSame
    }
}
