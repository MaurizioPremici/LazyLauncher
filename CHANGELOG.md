# Changelog

All notable changes to LazyLauncher are documented in this file. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses semantic versioning.

## [Unreleased]

## [0.6.7] - 2026-12-19

- Restore the Chrome window/tab picker on left-click when multiple windows or tabs are open (requires Accessibility permission).
- Add **Quit LazyLauncher** inside **Options ▸** in the icon context menu for easy access.

## [0.6.6] - 2026-12-19

- Reorganize the icon context menu: group window actions under **Windows ▸** and collapse secondary icon, layout, profile, bar, and app controls under a single **Options ▸** submenu.
- Reorganize the menu bar menu into clear sections (quick actions, **Profiles ▸**, **Shortcuts ▸**, system settings, quit).
- Fix Chrome left-click and right-click responsiveness by activating immediately on left-click (tab/window picker remains available via hold or **Windows ▸ Show Windows**) and verifying right-button hold state before opening the hold picker.

## [0.6.5] - 2026-12-17

- Draw the green running indicators at 80% of each icon's opacity.
- Soften hover labels with 75% text opacity and a more translucent background.

## [0.6.4] - 2026-12-17

- Add one point of clearance below the green running indicators on new and existing vertical bars.
- Toggle **Show Running Indicators** in **Customize** for each profile. The lines are visible by default.

## [0.6.3] - 2026-12-17

- Place app names closer to the hovered icon in horizontal and vertical bars, with room for each animation.

## [0.6.2] - 2026-12-17

- Restore minimized Blender windows and return to the last active session. Click again to switch between visible Blender sessions.
- Show the original application name on hover, including for custom icons. Keep the label separate from animations and click targets.

## [0.6.1] - 2026-12-17

- Leave three points between the green running indicator and the next icon in vertical bars.
- Align shortcuts when grouping them, preserving the visual order and orientation on each display.
- Import SVG icons using AppKit and keep a local PNG copy with transparency.

## [0.6.0] - 2026-12-17

- Move a window to another display and toggle Show Desktop from the menu bar or a dedicated shortcut.
- Customize each profile with Glass Mode, Notification Badges, Auto Dim and Lock Position.
- Reduce icon size down to 24 pt. The default stays at 48 pt.
- Import or reset individual icons and add separators to horizontal and vertical bars.
- Use native macOS Accessibility for window actions and Dock badges. No third-party helper is required.
- Find Change App and Remove Widget under Customize in each widget menu.

## [0.5.3] - 2026-12-17

- Choose among Chrome tabs and windows with a click. The picker groups tabs by window and marks the active tab.
- Right-click a full Trash shortcut and choose Empty Trash… to request a confirmed empty through Finder.

## [0.5.2] - 2026-12-17

- Add or remove the Trash shortcut per profile with Include Trash in the widget menu, menu bar or manager.
- Select an individual window with Close Window… or use Quit for a normal application exit.
- Keep background Blender workers separate from the desktop app when opening, showing or quitting.
- Combine repeated launch requests and wait for a normal quit before reopening an app.

## [0.5.1] - 2026-12-17

- Every widget menu opens with All icons selected. Choose This icon for individual changes.
- Right-click to access New Window in supported apps and Show Windows in running apps.

## [0.5.0] - 2026-12-17

- Added twelve hover effects, a Random option, and an animated preview in the English widget menu.
- Speed, Intensity and Fade Out can be changed for the selected icon or all icons.
- A long right click opens the window list with New Window in supported apps. A short right click opens settings.

## [0.4.0] - 2026-12-17

- Choose This icon or All icons for size, opacity, and hover effects.
- Select Splash or Fire for moving icons with water, sparks, and a smooth fade.
- Magnify now grows to 170% and eases back to the original size.
- The widget menu keeps appearance controls together and fits beside the icon near screen edges.
- Bars with mixed icon sizes keep consistent spacing horizontally and vertically.

## [0.3.1] - 2026-12-17

### Added

- Choose an open window by holding the icon of an app with multiple windows.
- Arrange grouped or free icons horizontally or vertically on each monitor.
- Adjust icon size and rotation speed across all profiles.
- Set opacity by percentage for the selected icon or every icon.
- Access Start at Login and Find in Finder from the widget menu.

### Changed

- Rotation replaces Subtle. Selecting an effect applies it to every widget across all profiles.
- The size slider starts at 48 points. Existing Small and Medium settings load as 48 and 72 points.

### Fixed

- Horizontal and vertical bars stay compact when resized, accounting for transparent icon borders.
- Magnification and rotation draw above the original click target so the icon remains visible during the animation.
- Running apps receive the normal macOS reopen request before window restoration and activation.
- Small involuntary pointer movements no longer cancel clicks.

## [0.2.0] - 2026-09-03

### Added

- Unlimited floating application launchers on every connected display.
- Independent launcher positions per display.
- Application icon extraction and moved-application recovery by bundle identifier.
- Application open, restore, and raise behavior.
- Small and medium launcher sizes.
- Lightweight hover animation with Reduce Motion support.
- User-defined profiles with a protected Default profile.
- `Group` and `Ungroup` actions with group-aware dragging.
- Per-widget opacity slider controlled directly with the mouse.
- `Quit Application` action that leaves the widget in place.
- `Remove Widget` action that leaves the linked application running.
- Per-widget `Off`, `Subtle`, and `Magnification` visual effects.
- Dock-style magnification without colored glow or launch pulse.
- Manager access and profile switching from every widget menu.
- Green running-application line and Reduce Motion-aware feedback.
- Login item, menu-bar controls, local configuration migration, and visible error states.
- Automated tests, GitHub Actions workflow, privacy policy, release tooling, and original app icon.

### Changed

- Renamed the product from FloatLaunch to LazyLauncher.
- Changed the bundle identifier to `com.mauriziopremici.LazyLauncher`.
