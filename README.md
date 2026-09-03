# LazyLauncher

LazyLauncher is a native, local-first macOS utility that keeps application shortcuts above normal windows and full-screen spaces. It is designed for the two or three applications you open constantly, without using the Dock.

<p align="center">
  <img src="docs/images/app-icon.png" width="128" alt="LazyLauncher app icon">
</p>

<p align="center">
  <img src="docs/images/manager.png" width="850" alt="LazyLauncher profile manager">
</p>

## Features

- Creates any number of launchers from applications in `/Applications`.
- Uses the application's official installed icon automatically.
- Shows a launcher on every connected display with an independent position per display.
- Opens, restores, and raises the linked application.
- Supports `Small` and `Medium` launcher sizes.
- Offers per-widget `Off`, `Subtle`, and `Playful` visual effects.
- Shows a thin green line while the linked application is running.
- Groups launchers into a compact row; dragging one moves the whole group.
- Stores separate launcher collections in user-created profiles.
- Starts at login when enabled.
- Sends no analytics or user data outside the Mac.

## Requirements

- macOS 15.3 or later
- Apple Silicon or Intel Mac supported by macOS 15
- Xcode 16.4 or later for development
- Accessibility permission for window discovery, restore, and raise

## Use

1. Open LazyLauncher and select **Create Launcher…**.
2. Choose an application from the Applications folder.
3. Drag the new floating icon to the preferred position.
4. Click the icon to open or restore its application.
5. Right-click the icon for effects, size, grouping, reassignment, or removal.

The context menu contains:

```text
New Launcher…
Open Application
Reassign Application…
Size
  Small
  Medium
Effects
  Off
  Subtle
  Playful
Opacity [slider]
Group / Ungroup
Quit Application
Remove Widget
```

**Group** links all ungrouped launchers in their current visual order without moving them. Dragging any member then moves the entire group while preserving the exact relative layout. **Ungroup** separates the launchers in place without closing applications or deleting launchers.

**Opacity** is adjusted directly with the mouse and is saved per widget. **Quit Application** asks macOS to quit the linked application normally; it does not remove the widget. **Remove Widget** deletes only the selected launcher and leaves the linked application running.

**Subtle** is the default effect: soft hover lift and glow, pressed feedback, a short launch pulse, and a fade when removing the widget. **Playful** uses only stronger Dock-style magnification and movement, without a colored glow or launch pulse. **Off** disables decorative animation. macOS Reduce Motion is always respected.

## Profiles

Use the profile picker in the manager window to create collections such as `Work`, `Music`, or `Development`. Only launchers from the active profile are visible. `Default` cannot be deleted.

## Accessibility permission

LazyLauncher uses the macOS Accessibility API only when you ask it to inspect, restore, or raise another application's window. If needed, open:

**System Settings → Privacy & Security → Accessibility**

and enable LazyLauncher. The app remains useful as a basic launcher without this permission, but precise window control is unavailable.

## Build and test

```bash
git clone <repository-url>
cd LazyLauncher
xcodebuild test \
  -project LazyLauncher.xcodeproj \
  -scheme LazyLauncher \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO
```

Open `LazyLauncher.xcodeproj` in Xcode for interactive development.

## Distribution

The release helper expects a valid Apple Developer ID certificate and a `notarytool` Keychain profile:

```bash
export DEVELOPER_ID_APPLICATION='Developer ID Application: Your Name (TEAMID)'
export NOTARY_KEYCHAIN_PROFILE='LazyLauncher-notary'
./scripts/release.sh
```

Credentials are read from the login Keychain and are never stored in this repository. See [PRIVACY.md](PRIVACY.md) and [CHANGELOG.md](CHANGELOG.md).

## License

MIT. See [LICENSE](LICENSE).
