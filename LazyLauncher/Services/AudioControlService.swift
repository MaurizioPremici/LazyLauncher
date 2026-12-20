import AppKit
import Foundation

@MainActor
enum AudioControlService {
    private static var savedVolumes: [String: Int] = [:]

    static func supportsDirectAppMute(bundleID: String?) -> Bool {
        guard let id = bundleID else { return false }
        return [
            "com.google.Chrome",
            "com.google.Chrome.beta",
            "com.google.Chrome.canary",
            "com.spotify.client",
            "com.apple.Music"
        ].contains(id)
    }

    static func appMuteTitle(for bundleID: String?) -> String {
        switch bundleID {
        case "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary":
            return "Mute / Unmute Chrome Tab"
        case "com.spotify.client", "com.apple.Music":
            return savedVolumes[bundleID ?? ""] != nil ? "Unmute App" : "Mute App"
        default:
            return "Mute System Audio"
        }
    }

    static func toggleAppMute(bundleID: String?) {
        guard let id = bundleID else {
            toggleSystemMute()
            return
        }
        switch id {
        case "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary":
            let appName = id.contains("canary") ? "Google Chrome Canary" : (id.contains("beta") ? "Google Chrome Beta" : "Google Chrome")
            runAppleScript("""
                tell application "\(appName)"
                    if (count of windows) > 0 then
                        execute active tab of front window javascript "document.querySelectorAll('video,audio').forEach(el => el.muted = !el.muted);"
                    end if
                end tell
                """)
        case "com.spotify.client":
            toggleScriptedVolume(appName: "Spotify", key: id)
        case "com.apple.Music":
            toggleScriptedVolume(appName: "Music", key: id)
        default:
            toggleSystemMute()
        }
    }

    private static func toggleScriptedVolume(appName: String, key: String) {
        if let previous = savedVolumes.removeValue(forKey: key) {
            runAppleScript("tell application \"\(appName)\" to set sound volume to \(previous)")
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let output = runAppleScriptSync("tell application \"\(appName)\" to get sound volume")
            let current = Int(output?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 70
            DispatchQueue.main.async {
                savedVolumes[key] = current > 0 ? current : 70
                runAppleScript("tell application \"\(appName)\" to set sound volume to 0")
            }
        }
    }

    static func toggleSystemMute() {
        runAppleScript("set volume output muted not (output muted of (get volume settings))")
    }

    static func setSystemVolume(_ percent: Int) {
        let clamped = max(0, min(100, percent))
        runAppleScript("set volume output volume \(clamped)")
    }

    static func systemVolumePercent() -> Int {
        let out = runAppleScriptSync("output volume of (get volume settings)")
        return Int(out?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 50
    }

    private static func runAppleScript(_ source: String) {
        DispatchQueue.global(qos: .userInitiated).async {
            _ = runAppleScriptSync(source)
        }
    }

    @discardableResult
    nonisolated private static func runAppleScriptSync(_ source: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", source]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)
        } catch {
            return nil
        }
    }
}
