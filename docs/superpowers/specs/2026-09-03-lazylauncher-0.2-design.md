# LazyLauncher 0.2 Design

## Objective

Turn the current FloatLaunch prototype into LazyLauncher 0.2, a professional local-first macOS utility for persistent floating application launchers. The release adds lightweight hover animation, user-defined profiles, per-application window selection, release documentation, automated tests, and a reproducible distribution workflow.

## Product identity and migration

- Product name, Xcode project, target, scheme, executable, and installed app become `LazyLauncher`.
- The bundle identifier becomes `com.mauriziopremici.LazyLauncher`.
- The version becomes `0.2.0` with build number `1`.
- Existing FloatLaunch launcher data is migrated once into LazyLauncher's Application Support directory.
- Existing launchers are assigned to a new `Default` profile.
- The old FloatLaunch application is not silently deleted. Local installation tooling moves it to Trash before installing LazyLauncher.
- Because the bundle identifier changes, macOS may require Accessibility approval again and the LazyLauncher login item must be enabled once.

## Profiles

Profiles are user-created collections of launchers. The application starts with one non-deletable `Default` profile.

Users can:

- create a profile;
- rename a profile;
- delete a non-default profile after confirmation;
- switch the active profile from the manager window or menu-bar menu.

Only launchers belonging to the active profile are displayed. Switching profiles closes the current profile's panels and opens the selected profile's panels. Launcher size and per-monitor positions remain independent within each profile.

The persistent model contains:

- `ProfileRecord`: stable UUID and user-visible name;
- `LauncherRecord`: stable UUID, profile UUID, application path, bundle identifier, size, and per-display positions;
- `LauncherConfiguration`: schema version, active profile UUID, profiles, and launchers.

The store writes JSON atomically. Invalid data produces a visible error and is not silently discarded.

## Application identity

Each launcher stores both the selected application path and bundle identifier. On launch, LazyLauncher first checks the stored path and then asks Launch Services to resolve the bundle identifier. This allows a launcher to recover when an application is updated or moved.

If the application cannot be found, the widget remains manageable and displays a missing-application state instead of silently failing.

## Window selection

The contextual menu gains a `Windows` submenu populated at the moment the menu opens. It lists the current application's accessible windows by title.

Selecting a window:

1. clears its minimized state when necessary;
2. performs the Accessibility `Raise` action;
3. activates the owning application.

Window identifiers and Accessibility objects are not persisted because they are process-scoped and become invalid when the target application exits. If Accessibility permission is unavailable, the menu explains that permission is required and offers to open the correct System Settings page.

The normal launcher click continues to open a closed application or restore and raise an existing application window.

## Hover animation

Hovering over a widget uses a short AppKit animation:

- scale from 1.00 to 1.07;
- move upward by 3 points;
- duration approximately 140 milliseconds;
- reverse smoothly when the pointer leaves.

The animation does not continuously consume CPU, does not change the saved position, and respects Reduce Motion by falling back to a simple highlight.

## Manager and contextual menus

The manager window supports profile creation, rename, deletion, and selection. Its launcher list shows the application icon, name, active profile, size, running state, and missing-application state.

The widget contextual menu is:

```text
New Launcher…
Open Application
Windows
Reassign Application…
Size
  Small
  Medium
Close Widget
```

Creating a launcher assigns it to the active profile. Closing a widget removes only that launcher record and never terminates the linked application.

## Permissions and privacy

LazyLauncher remains local-first and sends no analytics, configuration, application names, window titles, or other user data to external services.

Accessibility permission is used only to inspect, restore, and raise windows selected by the user. The manager displays current permission status, explains why the permission is needed, and links to System Settings.

The app is intended for direct Developer ID distribution rather than the Mac App Store because its core window-control behavior depends on Accessibility control of other applications.

## Visual identity

The app icon uses an original, text-free design: a dark rounded-square base with cyan floating tiles and restrained depth. A 1024-by-1024 master image is converted into the required macOS AppIcon sizes and stored in `Assets.xcassets/AppIcon.appiconset`.

The design must remain legible at 16 and 32 points and must not imitate another product's protected iconography.

## Repository documentation

The repository contains:

- `README.md`: English overview, requirements, installation, usage, permissions, development, testing, and screenshots;
- `LICENSE`: MIT License;
- `PRIVACY.md`: explicit local-only data handling statement;
- `CHANGELOG.md`: Keep a Changelog structure with version 0.2.0;
- `docs/images/`: curated screenshots without unrelated personal desktop content.

## Continuous integration

`.github/workflows/ci.yml` builds the app and runs unit and UI tests on an appropriate GitHub-hosted macOS runner. CI uses no signing credentials and never attempts notarization. Generated build products are not committed.

## Distribution

Release configuration enables Hardened Runtime and excludes the debug-only `get-task-allow` entitlement. Distribution scripts:

1. archive the app;
2. export using a Developer ID Application identity;
3. verify the signature and hardened runtime;
4. submit with `notarytool` using a Keychain profile;
5. staple and validate the ticket;
6. create a versioned ZIP or DMG;
7. generate checksums.

No credentials or secrets are committed. Actual Developer ID signing and notarization remain blocked until a valid Developer ID identity and Apple notarization credentials are installed.

## Verification

Verification is separated into:

- unit tests for profiles, migration, bundle resolution, and persistence;
- UI tests for profile management and launcher creation flows that do not require controlling third-party applications;
- local integration checks for Accessibility permission, hover behavior, window listing, minimizing, restoring, and raising;
- Release build checks for entitlements, Hardened Runtime, product metadata, and package contents;
- GitHub Actions evidence after a remote repository is configured and the workflow runs;
- notarization evidence only after Apple returns and the build staples a valid ticket.

Passing local tests is not presented as proof of GitHub Actions execution, Developer ID signing, or Apple notarization.

## Out of scope for 0.2

- AI or external inference services;
- custom image uploads;
- 3D characters or pet systems;
- automatic updater;
- cloud synchronization;
- telemetry;
- Mac App Store distribution.
