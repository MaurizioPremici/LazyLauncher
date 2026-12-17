import AppKit
import Testing
@testable import LazyLauncher

struct ApplicationWindowServiceTests {
    private func window(_ pid: Int, visible: Bool = true, height: Int = 700) -> [String: Any] {
        [kCGWindowOwnerPID as String: pid, kCGWindowLayer as String: 0,
         kCGWindowBounds as String: ["Width": 1000, "Height": height],
         kCGWindowIsOnscreen as String: visible, kCGWindowAlpha as String: 1.0]
    }

    @Test
    func blenderActivationFollowsWindowOrderAndRemembersMinimizedSessions() {
        let windows = BlenderWindows([window(42), window(3), window(3), window(1),
                                      window(2, visible: false), window(4, height: 24)])
        let registered: [pid_t] = [1, 2, 3, 4, 5]
        #expect(windows.visible == [42, 3, 1])
        #expect(windows.target(registered: registered, active: nil, recent: nil) == 3)
        #expect(windows.target(registered: registered, active: nil, recent: 2) == 2)
        #expect(windows.target(registered: registered, active: 3, recent: 3) == 1)
        #expect(windows.target(registered: registered, active: nil, recent: 4) == 3)
        #expect(windows.target(registered: [4, 5], active: nil, recent: 5) == nil)
        #expect(windows.target(registered: [2], active: nil, recent: nil) == 2)
    }

    @Test
    func blenderDoesNotTreatOffscreenPanelsAsVisibleOrCycleToARender() {
        let windows = BlenderWindows([window(7, height: 24), window(7, visible: false), window(9)])
        #expect(windows.visible == [9])
        #expect(windows.target(registered: [7, 9], active: 9, recent: 7) == 9)
        #expect(windows.target(registered: [6, 9], active: nil, recent: 7) == 9)
    }

    @Test
    func chromePickerOpensOnlyWhenThereIsAChoice() {
        var first = LauncherWindowChoice(title: "One", minimized: false, focus: {})
        let minimized = LauncherWindowChoice(title: "Two", minimized: true, focus: {})
        #expect(!LauncherWindowChoice.needsPicker(nil))
        #expect(!LauncherWindowChoice.needsPicker([]))
        #expect(!LauncherWindowChoice.needsPicker([first]))
        #expect(LauncherWindowChoice.needsPicker([first, minimized]))
        first.tabs = [LauncherTabChoice(title: "One", selected: true, focus: {})]
        #expect(!LauncherWindowChoice.needsPicker([first]))
        first.tabs.append(LauncherTabChoice(title: "Two", selected: false, focus: {}))
        #expect(LauncherWindowChoice.needsPicker([first]))
        #expect(LauncherWindows.supportsTabs("com.google.Chrome"))
        #expect(!LauncherWindows.supportsTabs("com.google.Chrome.helper"))
        #expect(!LauncherWindows.supportsTabs("org.blenderfoundation.blender"))
    }

    @Test
    func tabLabelsDisambiguateEmptyAndDuplicateNames() {
        let labels = LauncherWindowChoice.labels(for: ["Inbox", "", "Inbox", " Other\nTitle "], fallback: "Tab")
        #expect(labels == ["Inbox (1)", "Tab 2", "Inbox (2)", "Other Title"])
    }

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
