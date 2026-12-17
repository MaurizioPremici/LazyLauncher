# LazyLauncher

LazyLauncher is a native macOS utility for placing application shortcuts directly over your workspace. Launchers remain accessible above regular windows and full-screen Spaces, giving frequently used applications a dedicated control surface without relying on the Dock.

<p align="center">
  <img src="docs/images/app-icon.png" width="128" alt="LazyLauncher app icon">
</p>

<p align="center">
  <img src="docs/images/lazylauncher-workspace.jpg" width="440" alt="LazyLauncher shortcuts arranged beside a full-screen workspace">
</p>

## Why LazyLauncher

The Dock is designed as a general application bar. LazyLauncher is designed for the smaller set of applications that must remain immediately accessible throughout a working session. It does not replace, modify, hide, or interfere with the macOS Dock; it adds a faster, freely positionable way to reach selected applications.

- **Always within reach:** launchers stay above regular windows and full-screen applications.
- **Less pointer travel:** place shortcuts beside the area where you actually work instead of moving to a fixed screen edge.
- **Fewer interruptions:** recall an application without leaving the current full-screen workspace to reveal the Dock.
- **Independent multi-display layouts:** every monitor keeps its own launcher positions.
- **Focused workspaces:** profiles such as `Work`, `Development`, and `Music` show only the tools needed for that activity.
- **Movable groups:** arrange launchers visually, group them, and move the entire arrangement while preserving relative positions.
- **Direct application control:** open, restore, raise, or quit the linked application from the floating icon.
- **Persistent layout:** launcher size, opacity, profile, group, and monitor position are restored between sessions.
- **Custom artwork** lets you replace the app icon in LazyLauncher and restore the original at any time.
- **Local-first operation:** no account, analytics, cloud service, AI model, advertising, or external API.

LazyLauncher complements the Dock without changing any macOS system component or normal Dock behavior. It is most useful for applications that are opened or recalled repeatedly while other apps remain full screen.

## Features

- Unlimited application launchers created from `.app` bundles.
- Floating panels visible across macOS Spaces, including full-screen Spaces.
- One launcher copy per connected display with independent saved positions.
- Application launch, activation, unhide, minimized-window restore, and raise behavior.
- Apply size (24–120 pt, 48 pt by default), opacity (25–100%), and hover effects to one icon or all profiles.
- Preview 16 hover effects before picking one, or choose Random for a different effect each time.
- Adjust animation speed, intensity and fade duration for one icon or all profiles.
- Right-click for **New Window** in supported apps or **Show Windows** in running apps. Hold the right mouse button to go straight to the window picker.
- Thin green running-state line beneath active applications.
- Grouping and independent horizontal or vertical alignment on each display.
- User-defined profiles with immediate switching from the widget menu or manager.
- Context-menu access to the manager, application reassignment, quitting, and widget removal.
- Start at Login and Find in Finder in the widget and menu bar menus.
- An optional Trash shortcut for each profile, with empty and full artwork.
- Move an app window to another display or reveal the desktop.
- Frosted glass, separators, custom icons, Dock badges, idle dimming and position locking.
- Automatic recovery when an application moves but retains its bundle identifier.
- Reduce Motion support.
- Local JSON configuration with migration from earlier FloatLaunch builds.

## Requirements

- macOS 15.3 or later.
- Apple Silicon or an Intel Mac supported by macOS 15.
- Xcode 16.4 or later when installing from source.
- Enable macOS Accessibility to manage windows and tabs or display Dock badges. The launcher works without any third-party utilities.

## Installation from source

Prebuilt Developer ID releases are not available yet. The current version can be installed and run through Xcode:

```bash
git clone https://github.com/MaurizioPremici/LazyLauncher.git
cd LazyLauncher
open LazyLauncher.xcodeproj
```

In Xcode:

1. Select the `LazyLauncher` scheme and the `My Mac` destination.
2. Open **Signing & Capabilities** and select your Apple development team if Xcode requests a signing identity.
3. Press **Run** or use `Command-R`.
4. For window controls, the Chrome tab picker or notification badges, enable LazyLauncher in **System Settings → Privacy & Security → Accessibility**.

The first launch creates the local configuration at:

```text
~/Library/Application Support/LazyLauncher/configuration.json
```

## Usage

1. Open LazyLauncher and select **Create Launcher…**.
2. Choose an application from the Applications folder.
3. Drag the floating icon to the preferred position.
4. Click the icon to open, restore, or bring its application forward.
5. Right-click a widget to manage its application, appearance, group or profile. Pick **Show Windows** to switch between windows of a running app. Choose **New Window** to open a window in supported browsers, Finder or Terminal.
6. Hold the right mouse button for about 0.45 seconds to reach the window picker directly. A long left click also opens the chooser when available. Dragging cancels the hold.

Hover over an icon to see its application name, including when you use custom artwork or turn animations off. The name appears beside a vertical bar or above or below a horizontal bar. It leaves space for the hover effect and passes mouse clicks through.

With Accessibility enabled and multiple windows or tabs in Google Chrome, a single click opens a picker. Tabs are grouped by window, with a checkmark next to the active tab. Select a row to bring that page forward. Windows without a visible tab strip appear as a single row. When there is only one page, a click brings Chrome forward directly.

### Widget menu

The top section opens or shows the linked app, reveals it in Finder, or requests a normal quit. The widget stays in place when you quit the app.

With two or more displays, right-click a running app and choose **Move to Display**. Pick a display, then a window if there are several. The window keeps its relative position and shrinks if necessary to fit. Exit full screen before moving a window.

Choose **LazyLauncher → Show Desktop** to reveal the desktop. Use the same command to return to your windows. **Include Show Desktop** adds a dedicated shortcut to the active profile. Both commands are also in the menu bar.

**Close Window…** lets you select one window with an enabled close button. **Quit** requests a normal exit from the selected app. Both respect the app’s save prompts. Blender opens a graphical session even when a background render is registered with macOS. Its background workers are excluded from the window and quit commands.

Click Blender to return to the last session you used. If Blender is already in front, another click switches to the next visible session. LazyLauncher checks whether a minimized window came back and can send a macOS reopen request to the default session. Enable **Accessibility** in the manager to restore a specific minimized window when multiple Blender instances are running.

To add the system Trash to the current profile, right-click any widget and select **LazyLauncher → Include Trash**. You can also use the menu bar or the manager. Click the shortcut to open Trash in Finder. Turning the option off leaves your files untouched. The shortcut is off by default.

Right-click a full Trash shortcut and choose **Empty Trash…**. The default button is **Cancel**. Confirming asks Finder to permanently empty the system Trash, including items on connected drives. macOS may ask for permission to control Finder the first time. You can review this under **System Settings → Privacy & Security → Automation**.

Each menu opens with **All icons** selected. Changes to Size, Opacity, Hover effect and its controls apply to all icons in every profile. Choose **This icon** to adjust just the icon you clicked on all displays. Selecting a scope by itself leaves everything unchanged. Icons stay close together even when their sizes differ.

Hover over an effect button to see a sample using your icon. Click to apply it.

- **Motion** includes Rotate, Magnify, Magnetic and Bounce. Magnify reaches 170% at normal intensity. Magnetic tracks the pointer.
- **Elements** include Splash, Fire, Electric, Freeze, Smoke and Liquid.
- **Light and particles** include Stardust, Galaxy, Vortex, Glass, Glitch and Butterfly.
- **Random** avoids the previous effect on that icon. **Off** disables animations. All effects respect Reduce Motion. Magnify is the fallback if Metal is unavailable.

Speed ranges from 0.5× to 3×, Intensity from 10% to 150%, and Fade Out from 0 to 1.5 seconds. Each control follows **Apply to**. A short hover on Rotate completes one turn.

Use **Layout** to group icons or arrange them horizontally or vertically on this display. **Profiles** changes the active profile. **LazyLauncher** contains Show Manager, New Launcher, and Start at Login.

### Customize

Right-click a widget and open **Customize**. The switches under **This profile** apply to every icon in the active profile on all displays. They are also available from **Customize** in the manager.

- **Glass Mode** puts a frosted background behind each row or column of icons. The background passes clicks through.
- **Show Running Indicators** displays a green line under each open app by default. Turn it off to hide the lines while keeping the same icon positions and window controls.
- **Notification Badges** mirrors available macOS Dock badges every five seconds. Counts over 99 appear as **99+**. A dot indicates a badge without a count.
- **Auto Dim** fades the bar to 40% of its configured opacity after three seconds away. Move the pointer over an icon to restore the previous opacity.
- **Lock Position** prevents accidental drags. Clicks and explicit layout commands still work.

Under **This icon**, choose **Custom Icon…** to import an SVG, PNG, JPEG or another supported image. LazyLauncher renders SVG artwork locally, preserves transparency and keeps a PNG copy so you can move the original. Choose **Restore Original Icon** to undo the change. **Separator Before** adds or removes a divider next to this icon in both orientations. **Change App…** assigns a different application. **Remove Widget** removes the shortcut and leaves the application running.

## Profiles and groups

Profiles maintain separate launcher collections for different activities. Switch profiles from the manager or directly from any widget's contextual menu.

**Layout → Group Icons** aligns the ungrouped icons in a row or column on each display. It keeps the visual order, orientation and separators for that display. Vertical bars leave four points below the green running indicator. Drag any member to move the group. **Ungroup** makes the icons independently movable and keeps their current positions.

## Privacy and permissions

LazyLauncher does not transmit data. Selected application paths, profile names, display positions, groups, sizes, opacity, and effect preferences remain on the Mac.

LazyLauncher uses native macOS Accessibility for window actions, tab selection and optional Dock badges. Window titles and badge values stay in memory only while needed. Ordinary launcher clicks work without this permission.

See [PRIVACY.md](PRIVACY.md) for the complete policy.

## Build and test

```bash
xcodebuild test \
  -project LazyLauncher.xcodeproj \
  -scheme LazyLauncher \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO
```

GitHub Actions runs the same build and test suite for pushes and pull requests.

## Signed distribution

The release helper requires an Apple Developer ID certificate and a configured `notarytool` Keychain profile:

```bash
export DEVELOPER_ID_APPLICATION='Developer ID Application: Your Name (TEAMID)'
export NOTARY_KEYCHAIN_PROFILE='LazyLauncher-notary'
./scripts/release.sh
```

The script archives, signs, notarizes, staples, verifies, packages, and generates a SHA-256 checksum. Credentials remain in the macOS Keychain and are never stored in the repository.

## License

LazyLauncher is available under the MIT License. See [LICENSE](LICENSE).
