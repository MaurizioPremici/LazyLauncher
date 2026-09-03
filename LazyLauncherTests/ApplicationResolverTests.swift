import Foundation
import Testing
@testable import LazyLauncher

struct ApplicationResolverTests {
    @Test
    func validStoredPathWins() {
        let expected = URL(fileURLWithPath: "/Applications/Example.app")
        let resolver = ApplicationResolver(
            fileExists: { $0 == expected.path },
            bundleLookup: { _ in nil }
        )
        #expect(resolver.resolve(path: expected.path, bundleIdentifier: "example") == expected)
    }

    @Test
    func bundleLookupRecoversMovedApplication() {
        let moved = URL(fileURLWithPath: "/Applications/Moved.app")
        let resolver = ApplicationResolver(
            fileExists: { _ in false },
            bundleLookup: { _ in moved }
        )
        #expect(resolver.resolve(path: "/Old.app", bundleIdentifier: "example") == moved)
    }
}
