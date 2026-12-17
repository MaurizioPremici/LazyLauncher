# LazyLauncher Privacy Policy

Last updated: December 17, 2026

LazyLauncher is a local-only macOS application.

## Data handled locally

LazyLauncher stores the following information on your Mac:

- Profile names
- Selected application paths and bundle identifiers
- Launcher sizes, opacity, groups, screen positions and hover effect settings

The configuration is stored in `~/Library/Application Support/LazyLauncher/configuration.json`.

## Data transmission

LazyLauncher contains no analytics, advertising, tracking, telemetry, cloud synchronization, AI service, or external network integration. It does not send configuration, application names, or other user data off the Mac.

## Permissions

When you select New Window, LazyLauncher uses the chosen app’s menu through macOS Accessibility or an already running local Hammerspoon instance. The pointer position used for interactive effects stays in memory on this Mac.

Accessibility access is used to list, restore and raise application windows in response to user actions. When direct access is unavailable, LazyLauncher can ask an already running local Hammerspoon instance for the selected app’s window titles and minimized state. It uses the process and window identifiers to focus the selected window. Window titles are never written to the configuration or sent over the network. You can revoke this permission at any time in **System Settings → Privacy & Security → Accessibility**.
