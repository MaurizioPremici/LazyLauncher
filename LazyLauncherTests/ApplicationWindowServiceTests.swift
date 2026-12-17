import AppKit
import Testing
@testable import LazyLauncher

struct ApplicationWindowServiceTests {
    @Test func newWindowIsLimitedToWindowShortcuts() {
        for id in ["com.google.Chrome", "com.apple.Safari", "com.brave.Browser",
                   "org.mozilla.firefox", "com.microsoft.edgemac", "com.apple.finder"] {
            #expect(LauncherWindows.canCreateWindow(for: id))
        }
        for id in ["com.apple.mail", "com.apple.TextEdit", "com.google.Chrome.fake", ""] {
            #expect(!LauncherWindows.canCreateWindow(for: id))
        }
    }

    @Test @MainActor
    func runningApplicationActivationStillSendsWorkspaceOpenRequest() throws {
        var openedURLs: [URL] = []
        var activatesValues: [Bool] = []
        var createsNewInstanceValues: [Bool] = []
        let service = ApplicationWindowService(
            openApplication: { url, configuration, _ in
                openedURLs.append(url)
                activatesValues.append(configuration.activates)
                createsNewInstanceValues.append(
                    configuration.createsNewApplicationInstance
                )
            }
        )
        let applicationURL = Bundle.main.bundleURL
        let bundleIdentifier = try #require(Bundle(url: applicationURL)?.bundleIdentifier)
        #expect(
            !NSRunningApplication.runningApplications(
                withBundleIdentifier: bundleIdentifier
            ).isEmpty
        )

        service.activate(applicationURL)

        #expect(openedURLs == [applicationURL])
        #expect(activatesValues == [true])
        #expect(createsNewInstanceValues == [false])
    }
}
