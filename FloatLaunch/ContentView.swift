import AppKit
import SwiftUI

struct ContentView: View {

    @ObservedObject var manager: LauncherManager
    @ObservedObject var loginItem: LoginItemController

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("FloatLaunch")
                        .font(.largeTitle.bold())

                    Text(
                        "Floating shortcuts for your most-used applications."
                    )
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Create Launcher…") {
                    manager.createLauncherFromPicker()
                }
                .keyboardShortcut(.defaultAction)
            }

            Divider()

            if manager.launchers.isEmpty {
                ContentUnavailableView(
                    "No Launchers",
                    systemImage: "app.dashed",
                    description: Text(
                        "Choose an application to create your first floating launcher."
                    )
                )
                .frame(maxWidth: .infinity)
            } else {
                List {
                    ForEach(manager.launchers) { launcher in
                        HStack(spacing: 12) {
                            Image(
                                nsImage: NSWorkspace.shared.icon(
                                    forFile:
                                        launcher.applicationPath
                                )
                            )
                            .resizable()
                            .scaledToFit()
                            .frame(width: 38, height: 38)

                            VStack(
                                alignment: .leading,
                                spacing: 3
                            ) {
                                Text(launcher.applicationName)
                                    .font(.headline)

                                Text(launcher.size.title)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Button("Reassign…") {
                                manager.reassignLauncher(
                                    id: launcher.id
                                )
                            }

                            Button(
                                "Remove",
                                role: .destructive
                            ) {
                                manager.removeLauncher(
                                    id: launcher.id
                                )
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            Divider()

            Toggle(
                "Open FloatLaunch at Login",
                isOn: Binding(
                    get: {
                        loginItem.isEnabled
                    },
                    set: {
                        loginItem.setEnabled($0)
                    }
                )
            )

            if let error = loginItem.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            if let error = manager.persistenceError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(22)
        .frame(
            minWidth: 580,
            minHeight: 420
        )
    }
}
