# LazyLauncher Privacy Policy

Last updated: December 17, 2026

LazyLauncher is a local-only macOS application.

## Data handled locally

LazyLauncher stores the following information on your Mac:

- Profile names
- Selected application paths and bundle identifiers
- Launcher sizes, opacity, groups, screen positions, separators, profile switches and hover effect settings

The configuration is stored in `~/Library/Application Support/LazyLauncher/configuration.json`.

When you choose a custom icon, LazyLauncher stores a PNG copy in `~/Library/Application Support/LazyLauncher/Icons/`. It leaves the source file and the application bundle unchanged. Restoring the original icon or removing the shortcut deletes the local copy.

## Data transmission

LazyLauncher contains no analytics, advertising, tracking, telemetry, cloud synchronization, AI service, or external network integration. It does not send configuration, application names, or other user data off the Mac.

## Permissions

When you select New Window, LazyLauncher uses the chosen app’s menu through macOS Accessibility. The pointer position used for interactive effects and Auto Dim stays in memory on this Mac.

Accessibility access lets LazyLauncher list, restore, raise, move, resize or close the window you select. Window titles stay in memory. You can revoke this permission at any time in **System Settings → Privacy & Security → Accessibility**.

When Notification Badges is enabled for the active profile, LazyLauncher uses Accessibility to match Dock items to your shortcuts and check their badge labels every five seconds. Badge values stay in memory. LazyLauncher does not read notification contents or the Notification Center database.

To distinguish the Blender interface from background renders, LazyLauncher checks window ownership, dimensions, layer and visibility locally. It remembers the last active Blender process in memory. The Chrome picker reads tab labels and the selected state from the browser’s accessibility controls. It does not inspect page content, record tab titles or send them over the network.

When Include Trash is enabled, LazyLauncher checks the local Trash directory’s item count and ignores Finder’s metadata file. It does not read file contents. Choosing Empty Trash… and confirming sends a local Automation request to Finder to permanently empty the system Trash. You can revoke this permission in **System Settings → Privacy & Security → Automation**.
