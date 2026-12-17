import AppKit
import Testing
@testable import LazyLauncher

struct ApplicationWindowServiceTests {
    @Test @MainActor
    func onlyRealWindowsIdentifyInteractiveBlenderProcesses() {
        let windows: [[String: Any]] = [
            [kCGWindowOwnerPID as String: 11, kCGWindowLayer as String: 0],
            [kCGWindowOwnerPID as String: 11, kCGWindowLayer as String: 0],
            [kCGWindowOwnerPID as String: 22, kCGWindowLayer as String: 30],
            [kCGWindowOwnerPID as String: 33],
            [kCGWindowLayer as String: 0]
        ]
        #expect(LauncherApplications.owners(in: windows) == [11])
        #expect(LauncherApplications.owners(in: []).isEmpty)
        #expect(!LauncherApplications.canQuit(.current))
    }

    @Test @MainActor
    func rapidClicksCoalesceAndAStaleProcessGetsOnlyOneRetry() async throws {
        var requests: [NSWorkspace.OpenConfiguration] = []
        var messages: [String] = []
        let service = ApplicationWindowService { _, config, finish in
            requests.append(config)
            finish(nil, NSError(domain: NSOSStatusErrorDomain, code: -600))
        }
        service.onError = { messages.append($0) }
        let url = URL(fileURLWithPath: "/Applications/TestApp.app")
        service.activate(url)
        service.activate(url)
        #expect(requests.count == 1)
        for _ in 0..<50 {
            if !messages.isEmpty { break }
            try await Task.sleep(for: .milliseconds(30))
        }
        #expect(requests.count == 2)
        #expect(requests.allSatisfy { !$0.promptsUserIfNeeded && !$0.allowsRunningApplicationSubstitution })
        #expect(messages.count == 1)
    }

    @Test @MainActor
    func closeAndFocusAreSeparateActions() {
        var events: [String] = []
        var choice = LauncherWindowChoice(title: "Example", minimized: false) { events.append("focus") }
        #expect(choice.close == nil)
        choice.close = { events.append("close") }
        choice.focus()
        #expect(events == ["focus"])
        choice.close?()
        #expect(events == ["focus", "close"])
    }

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
