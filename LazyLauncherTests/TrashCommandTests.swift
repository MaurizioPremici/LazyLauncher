import AppKit
import Testing
@testable import LazyLauncher

@MainActor
struct TrashCommandTests {
    @Test
    func menuOnlyOffersTheCommandOnANonemptyTrash() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let command = TrashCommand(hasItems: { LauncherArtwork.containsItems(at: directory) },
                                   confirm: { false }, empty: { Issue.record("Unexpected request") },
                                   refresh: {}, report: { _ in Issue.record("Unexpected error") })
        let menu = NSMenu()
        command.addItem(to: menu, for: LauncherRecord.trashURL)
        #expect(menu.items.isEmpty)
        let sample = directory.appendingPathComponent("Sample")
        try Data().write(to: sample)
        command.addItem(to: menu, for: nil)
        command.addItem(to: menu, for: Bundle.main.bundleURL)
        #expect(menu.items.isEmpty)
        command.addItem(to: menu, for: LauncherRecord.trashURL)
        let entry = try #require(menu.item(withTitle: "Empty Trash…"))
        #expect(command.validateMenuItem(entry))
        #expect(entry.keyEquivalent.isEmpty)
        try FileManager.default.removeItem(at: sample)
        #expect(!command.validateMenuItem(entry))
    }

    @Test
    func clearingRequiresConsentAndAFreshCheck() async {
        var full = false, approve = false, changedExternally = false
        var questions = 0, requests = 0, refreshes = 0
        let command = TrashCommand(hasItems: { full }, confirm: {
            questions += 1
            if changedExternally { full = false }
            return approve
        }, empty: {
            requests += 1
            full = false
        }, refresh: { refreshes += 1 }, report: { _ in Issue.record("Unexpected error") })
        await command.perform()
        #expect(questions == 0)
        full = true
        await command.perform()
        #expect(full && questions == 1 && requests == 0)
        approve = true
        changedExternally = true
        await command.perform()
        #expect(requests == 0)
        full = true
        changedExternally = false
        await command.perform()
        #expect(!full && requests == 1 && refreshes == 3)
    }

    @Test
    func preventsDuplicateRequestsAndHandlesFinderCancellationAndDenial() async {
        var requests = 0
        var failures = [Int]()
        var command: TrashCommand!
        command = TrashCommand(hasItems: { true }, confirm: { true }, empty: {
            requests += 1
            if requests == 1 { await command.perform() }
            throw NSError(domain: NSOSStatusErrorDomain, code: requests == 1 ? -128 : -1743)
        }, refresh: {}, report: { failures.append(($0 as NSError).code) })
        await command.perform()
        #expect(requests == 1 && failures.isEmpty)
        await command.perform()
        #expect(requests == 2 && failures == [-1743])
        command = nil
    }

    @Test
    func cancelIsDefaultAndFinderEventIsAddressedWithoutSendingIt() {
        let alert = TrashCommand.confirmation()
        #expect(alert.buttons.map(\.title) == ["Cancel", "Empty Trash"])
        #expect(alert.window.defaultButtonCell === alert.buttons[0].cell)
        #expect(alert.buttons[1].keyEquivalent.isEmpty && alert.buttons[1].hasDestructiveAction)
        let event = FinderTrash.event()
        #expect(event.eventClass == 0x666E6472 && event.eventID == 0x656D7074)
        let target = event.attributeDescriptor(forKeyword: AEKeyword(keyAddressAttr))
        #expect(target?.data == Data("com.apple.finder".utf8))
    }
}
