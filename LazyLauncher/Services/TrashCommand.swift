import AppKit

/// One pending confirmation or Finder request across all profiles and screens.
@MainActor
final class TrashCommand: NSObject, NSMenuItemValidation {
    static let shared = TrashCommand(
        hasItems: { LauncherArtwork.trashIsFull },
        confirm: {
            NSApp.activate(ignoringOtherApps: true)
            return confirmation().runModal() == .alertSecondButtonReturn
        },
        empty: { try await FinderTrash.empty() },
        refresh: { LauncherManager.shared.refreshTrash() },
        report: { presentError($0) }
    )

    private let hasItems: () -> Bool
    private let confirm: () -> Bool
    private let empty: () async throws -> Void
    private let refresh: () -> Void
    private let report: (Error) -> Void
    private var busy = false

    init(hasItems: @escaping () -> Bool, confirm: @escaping () -> Bool,
         empty: @escaping () async throws -> Void, refresh: @escaping () -> Void,
         report: @escaping (Error) -> Void) {
        self.hasItems = hasItems
        self.confirm = confirm
        self.empty = empty
        self.refresh = refresh
        self.report = report
    }

    func addItem(to menu: NSMenu, for url: URL?) {
        guard url == LauncherRecord.trashURL, hasItems() else { return }
        let item = NSMenuItem(title: "Empty Trash…", action: #selector(selected), keyEquivalent: "")
        item.target = self
        item.image = NSImage(systemSymbolName: "trash", accessibilityDescription: nil)
        menu.addItem(item)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool { !busy && hasItems() }

    @objc private func selected() {
        Task { @MainActor in await perform() }
    }

    func perform() async {
        guard !busy, hasItems() else { return }
        busy = true
        defer {
            busy = false
            refresh()
        }
        guard confirm(), hasItems() else { return }
        do {
            try await empty()
        } catch {
            let failure = error as NSError
            if failure.domain == NSOSStatusErrorDomain && failure.code == Int(userCanceledErr) { return }
            report(error)
        }
    }

    static func confirmation() -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.icon = NSImage(named: NSImage.trashFullName)
        alert.messageText = "Empty the Trash?"
        alert.informativeText = "Finder will permanently delete all items in the Trash, including those on connected drives. This can’t be undone."
        let cancel = alert.addButton(withTitle: "Cancel")
        let remove = alert.addButton(withTitle: "Empty Trash")
        remove.hasDestructiveAction = true
        remove.keyEquivalent = ""
        cancel.keyEquivalent = "\r"
        alert.window.defaultButtonCell = cancel.cell as? NSButtonCell
        return alert
    }

    private static func presentError(_ error: Error) {
        let failure = error as NSError
        let denied = failure.domain == NSOSStatusErrorDomain && failure.code == Int(errAEEventNotPermitted)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Couldn’t empty the Trash"
        alert.informativeText = denied
            ? "In System Settings → Privacy & Security → Automation, enable Finder under LazyLauncher. You can also empty the Trash in Finder."
            : "Check the Trash in Finder. \(error.localizedDescription)"
        alert.addButton(withTitle: "OK")
        if denied { alert.addButton(withTitle: "Open Settings…") }
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertSecondButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }
}

enum FinderTrash {
    // Finder.sdef defines fndr/empt with an optional direct parameter.
    // Let Finder handle volume trash, locked files and any user interaction.
    static func event() -> NSAppleEventDescriptor {
        NSAppleEventDescriptor(eventClass: 0x666E6472, eventID: 0x656D7074,
                               targetDescriptor: NSAppleEventDescriptor(bundleIdentifier: "com.apple.finder"),
                               returnID: AEReturnID(kAutoGenerateReturnID),
                               transactionID: AETransactionID(kAnyTransactionID))
    }

    static func empty() async throws {
        try await Task.detached(priority: .userInitiated) {
            let reply = try event().sendEvent(options: [.waitForReply, .canInteract, .canSwitchLayer],
                                              timeout: 120)
            if let code = reply.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber))?.int32Value, code != 0 {
                throw NSError(domain: NSOSStatusErrorDomain, code: Int(code))
            }
        }.value
    }
}
