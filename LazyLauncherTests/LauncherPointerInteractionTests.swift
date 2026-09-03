import AppKit
import Testing
@testable import LazyLauncher

struct LauncherPointerInteractionTests {
    @Test
    func smallPointerJitterRemainsAClick() {
        var interaction = LauncherPointerInteraction()
        interaction.begin(at: .zero)

        let movement = interaction.move(to: NSPoint(x: 0.5, y: 0.5))

        #expect(movement == nil)
        #expect(interaction.end() == .activate)
    }

    @Test
    func deliberateMovementBecomesADrag() {
        var interaction = LauncherPointerInteraction()
        interaction.begin(at: .zero)

        let movement = interaction.move(to: NSPoint(x: 4, y: 0))

        #expect(movement == NSPoint(x: 4, y: 0))
        #expect(interaction.end() == .finishDrag)
    }
}
