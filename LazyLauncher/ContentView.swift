import AppKit
import SwiftUI

struct ContentView: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var manager: LauncherManager
    @ObservedObject var loginItem: LoginItemController
    @State private var editor: ProfileEditor?
    @State private var showDeleteConfirmation = false
    @State private var showCustomization = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            Divider()
            profileBar
            launcherList
            Divider()
            settings
        }
        .padding(22)
        .frame(minWidth: 640, minHeight: 480)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginItem.refresh()
        }
        .sheet(item: $editor) { editor in
            ProfileEditorSheet(editor: editor, manager: manager)
        }
        .confirmationDialog(
            "Delete \(manager.activeProfile.name)?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Profile", role: .destructive) {
                _ = manager.deleteProfile(id: manager.activeProfile.id)
            }
        } message: {
            Text("This also removes the launchers stored in this profile. Linked applications are not affected.")
        }
        .onAppear {
            loginItem.refresh()
            ManagerWindowPresenter.shared.register {
                openWindow(id: "manager")
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("LazyLauncher").font(.largeTitle.bold())
                Text("Floating shortcuts for your most-used applications.")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Customize", systemImage: "slider.horizontal.3") { showCustomization.toggle() }
                .popover(isPresented: $showCustomization, arrowEdge: .bottom) {
                    BarPreferences(manager: manager)
                }
            Button("Create Launcher…") { manager.createLauncherFromPicker() }
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("Create Launcher")
        }
    }

    private var profileBar: some View {
        HStack(spacing: 10) {
            Text("Profile").font(.headline)
            Picker(
                "Profile",
                selection: Binding(
                    get: { manager.configuration.activeProfileID },
                    set: { manager.activateProfile(id: $0) }
                )
            ) {
                ForEach(manager.profiles) { Text($0.name).tag($0.id) }
            }
            .labelsHidden()
            .frame(width: 190)
            .accessibilityIdentifier("Active Profile")

            Button {
                editor = .create
            } label: {
                Label("Add Profile", systemImage: "plus")
            }
            .accessibilityIdentifier("Add Profile")

            Button("Rename…") {
                editor = .rename(manager.activeProfile)
            }

            Button("Delete…", role: .destructive) {
                showDeleteConfirmation = true
            }
            .disabled(manager.activeProfile.isDefault)
            Spacer()
        }
    }

    @ViewBuilder
    private var launcherList: some View {
        if manager.launchers.isEmpty {
            ContentUnavailableView(
                "No Launchers in \(manager.activeProfile.name)",
                systemImage: "app.dashed",
                description: Text("Choose an application to create a floating launcher.")
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                ForEach(manager.launchers) { launcher in
                    HStack(spacing: 12) {
                        launcherIcon(launcher)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(launcher.applicationName).font(.headline)
                            HStack(spacing: 8) {
                                Text(launcher.size.title)
                                if launcher.groupID != nil {
                                    Label("Grouped", systemImage: "rectangle.3.group")
                                }
                                if manager.isApplicationRunning(launcher) {
                                    Text("Running").foregroundStyle(.green)
                                }
                                if !launcher.isShortcut && !FileManager.default.fileExists(atPath: launcher.applicationPath) {
                                    Text("Application missing").foregroundStyle(.red)
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Menu {
                            Button("Custom Icon…") { manager.chooseIcon(launcher.id) }
                            if manager.customIcon(launcher.id) != nil {
                                Button("Restore Original Icon") { manager.restoreIcon(launcher.id) }
                            }
                            Toggle("Separator Before", isOn: Binding(
                                get: { manager.hasSeparator(launcher.id) },
                                set: { _ in manager.toggleSeparator(launcher.id) }
                            ))
                        } label: { Image(systemName: "ellipsis.circle") }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .accessibilityLabel("Customize \(launcher.applicationName)")
                        if !launcher.isShortcut {
                            Button("Reassign…") { manager.reassignLauncher(id: launcher.id) }
                        }
                        Button("Remove", role: .destructive) {
                            manager.removeLauncher(id: launcher.id)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func launcherIcon(_ launcher: LauncherRecord) -> some View {
        let image: NSImage
        if let custom = manager.customIcon(launcher.id) {
            image = custom
        } else if launcher.isDesktop {
            image = LauncherArtwork.desktopImage
        } else if launcher.isTrash {
            image = LauncherArtwork.trashImage
        } else if FileManager.default.fileExists(atPath: launcher.applicationPath) {
            image = NSWorkspace.shared.icon(forFile: launcher.applicationPath)
        } else {
            image = NSImage(
                systemSymbolName: "questionmark.app.dashed",
                accessibilityDescription: "Missing application"
            ) ?? NSImage(size: NSSize(width: 38, height: 38))
        }
        return Image(nsImage: image)
            .resizable()
            .scaledToFit()
            .frame(width: 38, height: 38)
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Toggle(
                    "Start at Login",
                    isOn: Binding(
                        get: { loginItem.isEnabled },
                        set: { loginItem.setEnabled($0) }
                    )
                )
                if loginItem.needsApproval {
                    Button("Allow in Login Items…") { loginItem.openSettings() }
                }
                Spacer()
                if manager.accessibilityGranted {
                    Label("Accessibility enabled", systemImage: "checkmark.shield")
                        .foregroundStyle(.green)
                } else {
                    Button("Enable Accessibility…") {
                        manager.requestAccessibilityPermission()
                        manager.openAccessibilitySettings()
                    }
                }
            }
            if let error = loginItem.errorMessage ?? manager.persistenceError ?? manager.actionError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
            Text("LazyLauncher works locally. No analytics or user data leave this Mac.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private enum ProfileEditor: Identifiable {
    case create
    case rename(ProfileRecord)

    var id: String {
        switch self {
        case .create: "create"
        case .rename(let profile): "rename-\(profile.id)"
        }
    }
}

private struct ProfileEditorSheet: View {
    let editor: ProfileEditor
    @ObservedObject var manager: LauncherManager
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var validationError: String?

    init(editor: ProfileEditor, manager: LauncherManager) {
        self.editor = editor
        self.manager = manager
        switch editor {
        case .create: _name = State(initialValue: "")
        case .rename(let profile): _name = State(initialValue: profile.name)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.title2.bold())
            TextField("Profile Name", text: $name)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("Profile Name")
            if let validationError {
                Text(validationError).font(.caption).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button(actionTitle) { submit() }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier(actionTitle)
            }
        }
        .padding(22)
        .frame(width: 360)
    }

    private var title: String {
        switch editor { case .create: "New Profile"; case .rename: "Rename Profile" }
    }
    private var actionTitle: String {
        switch editor { case .create: "Create Profile"; case .rename: "Save" }
    }

    private func submit() {
        let succeeded: Bool
        switch editor {
        case .create:
            succeeded = manager.createProfile(named: name)
        case .rename(let profile):
            succeeded = manager.renameProfile(id: profile.id, to: name)
        }
        if succeeded { dismiss() }
        else { validationError = "Enter a unique, non-empty profile name." }
    }
}

private struct BarPreferences: View {
    @ObservedObject var manager: LauncherManager

    private func setting(_ title: String, symbol: String, hint: String? = nil, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .frame(width: 18)
                    .foregroundStyle(isOn.wrappedValue ? Color.accentColor : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body)
                    if let hint {
                        Text(hint).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text("Customize").font(.title2.bold()).fixedSize()
                Spacer()
                Label(manager.activeProfile.name, systemImage: "person.crop.circle")
                    .lineLimit(1).foregroundStyle(.secondary)
            }
            Divider()
            ForEach(BarFeature.allCases, id: \.self) { feature in
                setting(feature.title, symbol: feature.symbol, hint: feature.hint, isOn: Binding(
                    get: { manager.activeProfile.enabled(feature) },
                    set: { manager.setFeature(feature, enabled: $0) }
                ))
            }
            if manager.activeProfile.enabled(.badges) && !manager.accessibilityGranted {
                Button("Enable Accessibility for Dock badges…") {
                    manager.requestAccessibilityPermission()
                    manager.openAccessibilitySettings()
                }
                .buttonStyle(.link)
            }
            Divider()
            Text("Shortcuts").font(.headline)
            setting("Show Desktop", symbol: "desktopcomputer", isOn: Binding(
                get: { manager.includesDesktop }, set: { manager.setIncludesDesktop($0) }
            ))
            setting("Trash", symbol: "trash", isOn: Binding(
                get: { manager.includesTrash }, set: { manager.setIncludesTrash($0) }
            ))
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .frame(width: 266)
        .padding(18)
    }
}
