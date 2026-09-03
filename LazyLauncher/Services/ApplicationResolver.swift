import AppKit
import Foundation

struct ApplicationResolver {
    var fileExists: (String) -> Bool = FileManager.default.fileExists
    var bundleLookup: (String) -> URL? = {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)
    }

    func resolve(path: String, bundleIdentifier: String?) -> URL? {
        if fileExists(path) {
            return URL(fileURLWithPath: path)
        }

        guard let bundleIdentifier, !bundleIdentifier.isEmpty else {
            return nil
        }

        return bundleLookup(bundleIdentifier)
    }
}
