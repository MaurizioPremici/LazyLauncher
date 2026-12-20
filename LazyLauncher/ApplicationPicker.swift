//
//  ApplicationPicker.swift
//  LazyLauncher
//
//  Created by Maurizio Premici on 03/09/2026.
import AppKit
import UniformTypeIdentifiers

enum ApplicationPicker {

    @MainActor
    static func chooseApplication() -> URL? {
        let panel = NSOpenPanel()

        panel.title = "Choose Application"
        panel.message = "Select an application to create its floating launcher."
        panel.prompt = "Choose"
        panel.directoryURL = URL(
            fileURLWithPath: "/Applications",
            isDirectory: true
        )

        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = false
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false
        panel.resolvesAliases = true

        guard panel.runModal() == .OK else {
            return nil
        }

        return panel.url
    }

    @MainActor
    static func chooseFolderOrScript() -> URL? {
        let panel = NSOpenPanel()
        panel.title = "Choose Folder or Script"
        panel.message = "Select a folder or script (.sh, .zsh, .command, .py, .scpt) to pin on betterDock."
        panel.prompt = "Pin"
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser
        panel.allowedContentTypes = [.folder, .shellScript, .pythonScript, .appleScript, .data]
        panel.allowsMultipleSelection = false
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.canCreateDirectories = false
        panel.resolvesAliases = true

        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }
}
