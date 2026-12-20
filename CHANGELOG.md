# Changelog

All notable changes to LazyLauncher are documented in this file. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses semantic versioning.

## [Unreleased]

## [1.5.0] - 2026-12-20

- Re-style **Dead Wave** with high-resolution **Sumi-e Brush Ink** sprites (twin-tailed heroine with crimson-purple ribbon + matching ink zombies) with smooth anti-aliased rendering and crimson/magenta ink splatter.

## [1.4.0] - 2026-12-20

- Upgrade **Dead Wave** with **real 16-bit transparent PNG pixel-art sprites** (`dw_survivor`, `dw_walker`, `dw_runner`, `dw_brute`) with depth scaling, flip-toward-aim, wobble animation, and fiery shotgun blasts.
- Add dynamic **shot-driven escalation (`THREAT %`)**: the more you shoot, the faster and denser the zombie horde spawns from all sides!

## [1.3.0] - 2026-12-20

- Add **Dead Wave** — hard-mode mouse-aim precision zombie shooter with individual crosshair targeting, headshot criticals, pixel splatter bursts, walkers/runners/brutes, and escalating waves.

## [1.2.0] - 2026-12-20

- Show open window titles directly at the top of the right-click context menu (like the native Dock), including a Chrome AppleScript fallback when Accessibility permission isn't active yet.
- Simplify the **Arcade Hub** to keep only **Invaders** and **Harmonies**.
- Fix game-switcher button positions with fixed-width controls so `<` and `>` never shift when changing games.

## [1.1.0] - 2026-12-19

- Add **Ear** — a stylized polyphonic **Piano Ear Trainer** powered by `AVAudioEngine` with 5 levels (*Easy*, *Medium*, *2 Notes*, *3 Notes*, *Extreme* across 2 octaves), streak/accuracy stats, instant color feedback, and English UI.
- Remove *Kintsugi*, *Zero-G*, *Velvet*, *Harp*, *Cells*, and *Mirror* to keep a focused **12-experience** Arcade Hub.

## [1.0.0] - 2026-12-19

- Expand the **Arcade Hub** to **17 experiences** with a sleek **grid picker menu** and `< / >` quick switcher.
- Add 10 original antistress neon experiences: **Echo** (2s time-delayed gesture choreography), **Kintsugi** (golden crack welding), **Chroma** (liquid color fusion orbs), **Origami** (breathing light mesh), **Zero-G** (elliptical chime trails), **Velvet** (blow cosmic dust away), **Harp** (8 vibrating neon strings), **Cells** (align 96 glowing capsules), **Mirror** (6-axis rotating kaleidoscope), and **Embers** (warm rising sparks).

## [0.9.0] - 2026-12-19

- Expand the **Arcade Hub** with 6 original antistress neon experiences alongside pixel-art **Invaders**: **Resonance** (wave interference mandalas), **Prism** (exact-cut crystal slicing with slow-mo), **Sand** (granular neon falling sand with drain), **Hex** (honeycomb chain bloom), **Gravity** (magnetic stardust & supernova release), and **Snap** (magnetic geometric puzzle).

## [0.8.3] - 2026-12-19

- Replace Pac-Man and Snake with two original antistress neon arcade games: **Orbit** (hypnotic orbital timing & shockwave combos) and **Pop** (luminous floating bubble bursts with golden orbs).
- Keep **Invaders** and **Breaker** with pure black CRT canvas and full dual keyboard + mouse controls.

## [0.8.2] - 2026-12-19

- Fix running-state detection and **Quit** menu action for wrapper/launcher apps like **Hermes** (`com.nousresearch.hermes.setup` → `com.nousresearch.hermes`) and relocated desktop bundles.

## [0.8.1] - 2026-12-19

- Restore pure black CRT background in the **Arcade Hub** for maximum pixel-art contrast.
- Support both **keyboard and mouse** controls in all 4 games (Space Invaders, Pac-Man, Snake, Breakout).

## [0.8.0] - 2026-12-19

- Add a transparent floating **Arcade Hub** over the desktop that closes automatically when clicking outside.
- Add **Arcade Games** icon at the far right of the bar by default (freely movable and toggleable in **Shortcuts ▸** / **Bar Options ▸**).
- Add 4 mouse-only hard-mode arcade games: **Space Invaders** (pixel-art magenta/cyan/yellow sprites & fiery explosions), **Pac-Man** (aggressive ghost AI), **Snake** (fast lethal walls), and **Breakout** (armored bricks & narrow paddle).

## [0.7.0] - 2026-12-19

- Add **Drag & Drop** support on icons: drop files onto an app icon to open them with that app, onto a folder icon to move them safely, or onto Trash to recycle them.
- Add **Audio ▸** submenu on icons with quick per-app mute (Chrome tab mute, Spotify, Music) plus system mute and volume presets (25%, 50%, 75%, 100%).
- Add **Folder & Script shortcuts** (`Add Folder / Script…`) to pin folders or `.sh`/`.zsh`/`.bash`/`.command`/`.py`/`.scpt` scripts directly onto the bar.
- Add a floating **Space Invaders** arcade mini-game (`Play Space Invaders`) with waves, lives, high score, pause, and sound toggle.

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
