import Foundation
import Testing
@testable import LazyLauncher

struct LazyLauncherTests {

    @Test
    func smallSizeUses48Points() {
        #expect(LauncherSize.small.points == 48)
    }

    @Test
    func mediumSizeUses72Points() {
        #expect(LauncherSize.medium.points == 72)
    }

    @Test
    func runningIndicatorUsesAHorizontalLine() {
        #expect(LauncherSize.small.runningIndicatorSize.width == 26)
        #expect(LauncherSize.small.runningIndicatorSize.height == 3)
        #expect(LauncherSize.medium.runningIndicatorSize.width == 38)
        #expect(LauncherSize.medium.runningIndicatorSize.height == 4)
    }

    @Test
    func acceptsApplicationBundleURL() {
        let url = URL(
            fileURLWithPath:
                "/Applications/Example.app"
        )

        #expect(
            ApplicationSelectionValidator.accepts(url)
        )
    }

    @Test
    func rejectsOrdinaryFileURL() {
        let url = URL(
            fileURLWithPath:
                "/Users/example/document.txt"
        )

        #expect(
            !ApplicationSelectionValidator.accepts(url)
        )
    }
}
