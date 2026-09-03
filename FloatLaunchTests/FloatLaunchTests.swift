import Testing
@testable import FloatLaunch

struct FloatLaunchTests {

    @Test
    func smallSizeUses48Points() {
        #expect(LauncherSize.small.points == 48)
    }

    @Test
    func mediumSizeUses72Points() {
        #expect(LauncherSize.medium.points == 72)
    }
}
