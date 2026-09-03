# LazyLauncher 0.2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rename FloatLaunch to LazyLauncher and deliver version 0.2.0 with profiles, hover animation, accessible window selection, professional assets and documentation, CI, and a reproducible Developer ID distribution workflow.

**Architecture:** `LauncherManager` owns a versioned `LauncherConfiguration`, profile selection, persistence, and panel lifecycles. `ApplicationResolver` resolves moved apps, `ApplicationWindowService` owns Accessibility operations, and `FloatingLauncherWindowController` renders one panel per launcher per display. Release tooling remains separate from runtime code and never embeds credentials.

**Tech Stack:** Swift 5, SwiftUI, AppKit, ApplicationServices Accessibility API, ServiceManagement, Swift Testing, XCTest UI testing, Xcode 16.4, GitHub Actions, shell release tooling.

**Spec:** `docs/superpowers/specs/2026-09-03-lazylauncher-0.2-design.md`

## Global Constraints

- Product name is `LazyLauncher`; bundle identifier is `com.mauriziopremici.LazyLauncher`.
- Marketing version is `0.2.0`; build number is `1`; minimum macOS version remains `15.3`.
- Runtime remains local-only with no telemetry, cloud synchronization, AI, or external inference services.
- Accessibility is used only for user-requested window discovery, restore, and raise operations.
- UI copy and repository documentation are English.
- Existing FloatLaunch data migrates once into the `Default` profile.
- No new third-party runtime dependency is introduced.
- CI does not use signing credentials or attempt notarization.
- Actual notarization is not claimed until Apple returns a valid ticket and stapler validation succeeds.

---

## File Structure

- `LazyLauncher/LazyLauncherApp.swift`: SwiftUI scenes, menu-bar commands, login item, and single-instance startup.
- `LazyLauncher/Models/LauncherConfiguration.swift`: versioned configuration, profiles, launchers, and saved positions.
- `LazyLauncher/Services/ConfigurationStore.swift`: atomic load, migration, validation, and save.
- `LazyLauncher/Services/ApplicationResolver.swift`: path and bundle-identifier resolution.
- `LazyLauncher/Services/ApplicationWindowService.swift`: Accessibility permission, window listing, restore, and raise.
- `LazyLauncher/LauncherManager.swift`: active-profile state and launcher window-controller orchestration.
- `LazyLauncher/FloatingLauncherWindowController.swift`: widget view, hover animation, drag, and contextual menu.
- `LazyLauncher/ContentView.swift`: profile and launcher management interface.
- `LazyLauncherTests/`: model, migration, resolver, and persistence tests.
- `LazyLauncherUITests/`: profile-management UI tests.
- `LazyLauncher/Assets.xcassets/AppIcon.appiconset/`: generated icon renditions and manifest.
- `.github/workflows/ci.yml`: unsigned build and tests.
- `scripts/release.sh`: archive, export, notarize, staple, package, and checksum.
- `README.md`, `PRIVACY.md`, `CHANGELOG.md`, `LICENSE`: release documentation.

### Task 1: Preserve baseline and rename the product

**Files:**
- Rename: `FloatLaunch.xcodeproj` to `LazyLauncher.xcodeproj`
- Rename: `FloatLaunch/` to `LazyLauncher/`
- Rename: `FloatLaunchTests/` to `LazyLauncherTests/`
- Rename: `FloatLaunchUITests/` to `LazyLauncherUITests/`
- Rename: `LazyLauncher/FloatLaunchApp.swift` to `LazyLauncher/LazyLauncherApp.swift`
- Rename: `LazyLauncher/FloatLaunch.entitlements` to `LazyLauncher/LazyLauncher.entitlements`
- Modify: `LazyLauncher.xcodeproj/project.pbxproj`

**Interfaces:**
- Consumes: current passing FloatLaunch source tree and `FloatLaunch` scheme.
- Produces: buildable `LazyLauncher` scheme, `LazyLauncher.app`, `com.mauriziopremici.LazyLauncher`, version `0.2.0 (1)`.

- [ ] **Step 1: Verify and commit the current working baseline**

Run:

```bash
xcodebuild test -quiet -project FloatLaunch.xcodeproj -scheme FloatLaunch \
  -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO
git add FloatLaunch.xcodeproj FloatLaunch FloatLaunchTests FloatLaunchUITests
git commit -m "feat: complete FloatLaunch launcher prototype"
```

Expected: all current unit and UI tests pass before the rename.

- [ ] **Step 2: Rename project paths and product identifiers**

Run mechanical renames, then update `project.pbxproj` so all `FloatLaunch` names become `LazyLauncher`, `PRODUCT_BUNDLE_IDENTIFIER` becomes `com.mauriziopremici.LazyLauncher`, `MARKETING_VERSION` becomes `0.2.0`, and `CURRENT_PROJECT_VERSION` becomes `1`.

```bash
mv FloatLaunch LazyLauncher
mv FloatLaunchTests LazyLauncherTests
mv FloatLaunchUITests LazyLauncherUITests
mv FloatLaunch.xcodeproj LazyLauncher.xcodeproj
mv LazyLauncher/FloatLaunchApp.swift LazyLauncher/LazyLauncherApp.swift
mv LazyLauncher/FloatLaunch.entitlements LazyLauncher/LazyLauncher.entitlements
```

- [ ] **Step 3: Update source names and build settings**

Required resulting declarations:

```swift
@main
struct LazyLauncherApp: App { /* existing scenes */ }
```

Required Release build settings:

```text
PRODUCT_NAME = LazyLauncher
PRODUCT_BUNDLE_IDENTIFIER = com.mauriziopremici.LazyLauncher
CODE_SIGN_ENTITLEMENTS = LazyLauncher/LazyLauncher.entitlements
ENABLE_HARDENED_RUNTIME = YES
MARKETING_VERSION = 0.2.0
CURRENT_PROJECT_VERSION = 1
```

- [ ] **Step 4: Verify renamed targets**

```bash
xcodebuild -list -project LazyLauncher.xcodeproj
xcodebuild test -quiet -project LazyLauncher.xcodeproj -scheme LazyLauncher \
  -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO
```

Expected: the list contains `LazyLauncher`, `LazyLauncherTests`, and `LazyLauncherUITests`; all tests pass.

- [ ] **Step 5: Commit the rename**

```bash
git add -A
git commit -m "refactor: rename application to LazyLauncher"
```

### Task 2: Add versioned profiles and migration

**Files:**
- Create: `LazyLauncher/Models/LauncherConfiguration.swift`
- Create: `LazyLauncher/Services/ConfigurationStore.swift`
- Modify: `LazyLauncher/LauncherManager.swift`
- Test: `LazyLauncherTests/ConfigurationStoreTests.swift`

**Interfaces:**
- Produces: `ProfileRecord`, `LauncherRecord.profileID`, `LauncherConfiguration.currentSchemaVersion`, `ConfigurationStore.load()`, and `ConfigurationStore.save(_:)`.

- [ ] **Step 1: Write failing model and migration tests**

```swift
@Test func legacyLaunchersMigrateIntoDefaultProfile() throws {
    let legacy = try JSONEncoder().encode([
        LegacyLauncherRecord(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            applicationPath: "/Applications/Example.app",
            size: .medium,
            positions: [:]
        )
    ])
    let configuration = try ConfigurationStore.decodeLegacy(legacy)
    #expect(configuration.profiles.map(\.name) == ["Default"])
    #expect(configuration.launchers.first?.profileID == configuration.activeProfileID)
}

@Test func defaultProfileCannotBeDeleted() {
    var configuration = LauncherConfiguration.empty
    let defaultID = configuration.activeProfileID
    #expect(configuration.deleteProfile(id: defaultID) == false)
}
```

- [ ] **Step 2: Run tests and verify RED**

```bash
xcodebuild test -quiet -project LazyLauncher.xcodeproj -scheme LazyLauncher \
  -destination 'platform=macOS,arch=arm64' \
  -only-testing:LazyLauncherTests/ConfigurationStoreTests CODE_SIGNING_ALLOWED=NO
```

Expected: compile failure because the new configuration APIs do not exist.

- [ ] **Step 3: Implement the versioned model**

```swift
struct ProfileRecord: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var isDefault: Bool
}

struct LauncherConfiguration: Codable, Equatable {
    static let currentSchemaVersion = 2
    var schemaVersion: Int
    var activeProfileID: UUID
    var profiles: [ProfileRecord]
    var launchers: [LauncherRecord]
}

struct LauncherRecord: Codable, Identifiable, Equatable {
    let id: UUID
    var profileID: UUID
    var applicationPath: String
    var bundleIdentifier: String?
    var size: LauncherSize
    var positions: [String: SavedPosition]
}
```

`ConfigurationStore.load()` checks `~/Library/Application Support/LazyLauncher/configuration.json`, then migrates either `~/Library/Application Support/FloatLaunch/launchers.json` or the former sandbox-container path. `save(_:)` uses `Data.write(options: .atomic)`.

- [ ] **Step 4: Add manager profile operations**

```swift
func createProfile(named name: String) -> Bool
func renameProfile(id: UUID, to name: String) -> Bool
func deleteProfile(id: UUID) -> Bool
func activateProfile(id: UUID)
var activeProfile: ProfileRecord { get }
var visibleLaunchers: [LauncherRecord] { get }
```

Names are trimmed, non-empty, and unique case-insensitively. Profile switching closes all current controllers and recreates controllers only for `visibleLaunchers`.

- [ ] **Step 5: Verify GREEN and commit**

```bash
xcodebuild test -quiet -project LazyLauncher.xcodeproj -scheme LazyLauncher \
  -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO
git add LazyLauncher/Models LazyLauncher/Services/ConfigurationStore.swift \
  LazyLauncher/LauncherManager.swift LazyLauncherTests
git commit -m "feat: add persistent launcher profiles"
```

### Task 3: Add profile management UI

**Files:**
- Modify: `LazyLauncher/ContentView.swift`
- Modify: `LazyLauncher/LazyLauncherApp.swift`
- Test: `LazyLauncherUITests/ProfileManagementUITests.swift`

**Interfaces:**
- Consumes: Task 2 manager profile operations.
- Produces: manager profile picker and menu-bar profile picker.

- [ ] **Step 1: Write failing UI tests**

```swift
func testCreatesAndSelectsProfile() {
    let app = XCUIApplication()
    app.launchArguments = ["--ui-testing", "--reset-configuration"]
    app.launch()
    app.buttons["Add Profile"].click()
    app.textFields["Profile Name"].typeText("Development")
    app.buttons["Create Profile"].click()
    XCTAssertTrue(app.popUpButtons["Active Profile"].exists)
    XCTAssertEqual(app.popUpButtons["Active Profile"].value as? String, "Development")
}
```

- [ ] **Step 2: Verify RED**

Run only `LazyLauncherUITests/ProfileManagementUITests/testCreatesAndSelectsProfile`; expect missing accessibility identifiers.

- [ ] **Step 3: Implement profile UI**

The manager header contains a `Picker` with accessibility identifier `Active Profile`, an add button `Add Profile`, rename action, and delete action disabled for the default profile. Add and rename use SwiftUI sheets with validated text fields. The menu-bar menu contains a `Profiles` submenu with a checkmark on the active profile.

```swift
Picker("Profile", selection: $selectedProfileID) {
    ForEach(manager.profiles) { profile in
        Text(profile.name).tag(profile.id)
    }
}
.accessibilityIdentifier("Active Profile")
```

- [ ] **Step 4: Verify and commit**

```bash
xcodebuild test -quiet -project LazyLauncher.xcodeproj -scheme LazyLauncher \
  -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO
git add LazyLauncher/ContentView.swift LazyLauncher/LazyLauncherApp.swift LazyLauncherUITests
git commit -m "feat: add profile management interface"
```

### Task 4: Resolve moved applications and expose window operations

**Files:**
- Create: `LazyLauncher/Services/ApplicationResolver.swift`
- Rewrite: `LazyLauncher/Services/ApplicationWindowService.swift`
- Modify: `LazyLauncher/LauncherManager.swift`
- Test: `LazyLauncherTests/ApplicationResolverTests.swift`
- Test: `LazyLauncherTests/WindowDescriptorTests.swift`

**Interfaces:**
- Produces: `ApplicationResolver.resolve(path:bundleIdentifier:) -> URL?`, `ApplicationWindowDescriptor`, `ApplicationWindowService.windows(for:)`, and `ApplicationWindowService.restoreAndRaise(_:)`.

- [ ] **Step 1: Write failing resolver tests**

```swift
@Test func validStoredPathWins() {
    let expected = URL(fileURLWithPath: "/Applications/Example.app")
    let resolver = ApplicationResolver(fileExists: { $0 == expected.path }, bundleLookup: { _ in nil })
    #expect(resolver.resolve(path: expected.path, bundleIdentifier: "example") == expected)
}

@Test func bundleLookupRecoversMovedApplication() {
    let moved = URL(fileURLWithPath: "/Applications/Moved.app")
    let resolver = ApplicationResolver(fileExists: { _ in false }, bundleLookup: { _ in moved })
    #expect(resolver.resolve(path: "/Old.app", bundleIdentifier: "example") == moved)
}
```

- [ ] **Step 2: Verify RED, then implement resolver**

Production lookup uses `NSWorkspace.shared.urlForApplication(withBundleIdentifier:)`. The manager updates the saved path when bundle lookup recovers an app.

- [ ] **Step 3: Implement ephemeral window descriptors**

```swift
struct ApplicationWindowDescriptor: Identifiable {
    let id: String
    let title: String
    let element: AXUIElement
    let processIdentifier: pid_t
}
```

`windows(for:)` reads `kAXWindowsAttribute`, filters empty titles only when a better titled window exists, and generates process-scoped IDs. `restoreAndRaise(_:)` sets `kAXMinimizedAttribute` to false, performs `kAXRaiseAction`, yields activation, and activates the owner.

- [ ] **Step 4: Add permission state and settings link**

```swift
enum AccessibilityPermissionState { case granted, denied }
func permissionState(prompt: Bool) -> AccessibilityPermissionState
func openAccessibilitySettings()
```

The settings URL is `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility`. The manager displays a visible permission status and never claims window restore succeeded when Accessibility returns an error.

- [ ] **Step 5: Verify and commit**

```bash
xcodebuild test -quiet -project LazyLauncher.xcodeproj -scheme LazyLauncher \
  -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO
git add LazyLauncher/Services LazyLauncher/LauncherManager.swift LazyLauncherTests
git commit -m "feat: add application and window resolution"
```

### Task 5: Add dynamic Windows menu and hover animation

**Files:**
- Modify: `LazyLauncher/FloatingLauncherWindowController.swift`
- Modify: `LazyLauncher/LauncherManager.swift`
- Test: `LazyLauncherTests/LauncherMenuModelTests.swift`

**Interfaces:**
- Consumes: Task 4 window service.
- Produces: contextual `Windows` submenu and Reduce Motion-aware hover behavior.

- [ ] **Step 1: Write a failing menu-model test**

```swift
@Test func windowTitlesBecomeMenuEntries() {
    let entries = LauncherMenuModel.windowEntries(titles: ["README", "Terminal"])
    #expect(entries.map(\.title) == ["README", "Terminal"])
}
```

- [ ] **Step 2: Verify RED and implement menu entries**

The contextual menu order matches the spec. Window items are rebuilt on every right click and retain descriptors only for the life of that menu. Selecting an item calls the manager's window-selection closure.

- [ ] **Step 3: Implement hover animation**

```swift
override func updateTrackingAreas() {
    super.updateTrackingAreas()
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(NSTrackingArea(
        rect: bounds,
        options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
        owner: self,
        userInfo: nil
    ))
}
```

`mouseEntered` animates the image layer to scale `1.07` and translate upward `3`; `mouseExited` restores identity. If `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` is true, change only image opacity from `1.0` to `0.86` without movement.

- [ ] **Step 4: Verify and commit**

```bash
xcodebuild test -quiet -project LazyLauncher.xcodeproj -scheme LazyLauncher \
  -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO
git add LazyLauncher/FloatingLauncherWindowController.swift \
  LazyLauncher/LauncherManager.swift LazyLauncherTests/LauncherMenuModelTests.swift
git commit -m "feat: add window menu and hover animation"
```

### Task 6: Create and install the official app icon

**Files:**
- Create: `LazyLauncher/Assets.xcassets/AppIcon.appiconset/*.png`
- Create: `LazyLauncher/Assets.xcassets/AppIcon.appiconset/Contents.json`
- Create: `docs/images/lazylauncher-icon.png`

**Interfaces:**
- Produces: original 1024-pixel source and complete macOS AppIcon set.

- [ ] **Step 1: Generate the approved visual direction**

Generate a text-free 1024-by-1024 raster icon: dark rounded-square base, cyan floating tiles, restrained depth, high contrast, no third-party marks. Inspect the result at full size before accepting it.

- [ ] **Step 2: Produce deterministic renditions**

```bash
sips -z 16 16 master.png --out icon_16x16.png
sips -z 32 32 master.png --out icon_16x16@2x.png
sips -z 32 32 master.png --out icon_32x32.png
sips -z 64 64 master.png --out icon_32x32@2x.png
sips -z 128 128 master.png --out icon_128x128.png
sips -z 256 256 master.png --out icon_128x128@2x.png
sips -z 256 256 master.png --out icon_256x256.png
sips -z 512 512 master.png --out icon_256x256@2x.png
sips -z 512 512 master.png --out icon_512x512.png
sips -z 1024 1024 master.png --out icon_512x512@2x.png
```

- [ ] **Step 3: Verify small-size readability and asset compilation**

Render the 16-, 32-, and 128-point versions for visual inspection and run a Release build. Confirm `Assets.car` contains the app icon and the built app no longer uses the generic icon.

- [ ] **Step 4: Commit**

```bash
git add LazyLauncher/Assets.xcassets docs/images/lazylauncher-icon.png
git commit -m "design: add LazyLauncher application icon"
```

### Task 7: Add professional repository documentation

**Files:**
- Create: `README.md`
- Create: `PRIVACY.md`
- Create: `CHANGELOG.md`
- Create: `LICENSE`
- Create: `docs/images/manager.png`
- Create: `docs/images/widgets.png`
- Create: `.gitignore`

**Interfaces:**
- Produces: complete English-facing public repository documentation.

- [ ] **Step 1: Write MIT license and privacy statement**

`LICENSE` uses the standard MIT text with `Copyright (c) 2026 Maurizio Premici`. `PRIVACY.md` states that settings, app paths, bundle identifiers, window titles, and profiles stay local; Accessibility is used on demand; no telemetry or network service is present.

- [ ] **Step 2: Write README and changelog**

README sections are Overview, Features, Requirements, Installation, Accessibility Permission, Usage, Profiles, Building, Testing, Privacy, Contributing, and License. `CHANGELOG.md` follows Keep a Changelog and records `0.2.0 - 2026-09-03` without claiming notarization.

- [ ] **Step 3: Capture clean screenshots**

Capture only LazyLauncher UI and controlled sample widgets. Crop out unrelated desktop files, personal documents, usernames, and notifications. Reference relative paths from README.

- [ ] **Step 4: Commit**

```bash
git add README.md PRIVACY.md CHANGELOG.md LICENSE .gitignore docs/images
git commit -m "docs: prepare LazyLauncher public repository"
```

### Task 8: Add GitHub Actions CI

**Files:**
- Create: `.github/workflows/ci.yml`

**Interfaces:**
- Produces: unsigned build and test workflow with no secrets.

- [ ] **Step 1: Add workflow**

```yaml
name: CI
on:
  push:
  pull_request:
jobs:
  test:
    runs-on: macos-15
    timeout-minutes: 20
    steps:
      - uses: actions/checkout@v4
      - name: Select Xcode
        run: sudo xcode-select -s /Applications/Xcode_16.4.app
      - name: Build and test
        run: |
          xcodebuild test -quiet \
            -project LazyLauncher.xcodeproj \
            -scheme LazyLauncher \
            -destination 'platform=macOS' \
            CODE_SIGNING_ALLOWED=NO
```

- [ ] **Step 2: Validate workflow syntax and local command**

Run the exact `xcodebuild` command locally. Confirm the YAML contains no credential references and that the workflow path is correct.

- [ ] **Step 3: Commit**

```bash
git add .github/workflows/ci.yml
git commit -m "ci: add macOS build and test workflow"
```

### Task 9: Add hardened release and notarization tooling

**Files:**
- Modify: `LazyLauncher.xcodeproj/project.pbxproj`
- Create: `config/ExportOptions.plist`
- Create: `scripts/release.sh`
- Create: `docs/RELEASING.md`

**Interfaces:**
- Produces: `scripts/release.sh 0.2.0` consuming `DEVELOPER_ID_APPLICATION` and `NOTARY_KEYCHAIN_PROFILE` environment variables.

- [ ] **Step 1: Enable release protections**

Release configuration sets `ENABLE_HARDENED_RUNTIME = YES`, strips debug symbols appropriately, and does not contain `com.apple.security.get-task-allow`. The final entitlements file remains minimal and contains no sandbox entitlement because window control requires Accessibility access outside the app.

- [ ] **Step 2: Implement fail-fast release script**

The script uses `set -euo pipefail`, validates both required environment variables, archives with `xcodebuild archive`, exports with Developer ID, verifies with `codesign --verify --deep --strict --verbose=2`, submits with `xcrun notarytool submit --wait`, staples with `xcrun stapler staple`, validates with `xcrun stapler validate`, packages a versioned ZIP, and writes a SHA-256 checksum.

```bash
: "${DEVELOPER_ID_APPLICATION:?Set DEVELOPER_ID_APPLICATION}"
: "${NOTARY_KEYCHAIN_PROFILE:?Set NOTARY_KEYCHAIN_PROFILE}"
codesign --verify --deep --strict --verbose=2 "$APP_PATH"
xcrun notarytool submit "$ZIP_PATH" --keychain-profile "$NOTARY_KEYCHAIN_PROFILE" --wait
xcrun stapler staple "$APP_PATH"
xcrun stapler validate "$APP_PATH"
shasum -a 256 "$FINAL_ZIP" > "$FINAL_ZIP.sha256"
```

- [ ] **Step 3: Test the safe preflight path**

Run the script without variables and verify it stops before archive/upload with `Set DEVELOPER_ID_APPLICATION`. Run unsigned Release build separately and inspect entitlements. Do not claim Developer ID signing or notarization because no valid signing identity is installed.

- [ ] **Step 4: Commit**

```bash
git add LazyLauncher.xcodeproj config scripts docs/RELEASING.md
git commit -m "build: add hardened release workflow"
```

### Task 10: Final verification and local installation

**Files:**
- Modify only if verification reveals a concrete defect.

**Interfaces:**
- Consumes: all preceding tasks.
- Produces: locally validated LazyLauncher 0.2 and an explicit evidence report.

- [ ] **Step 1: Run full automated verification**

```bash
xcodebuild test -quiet -project LazyLauncher.xcodeproj -scheme LazyLauncher \
  -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO
xcodebuild build -quiet -project LazyLauncher.xcodeproj -scheme LazyLauncher \
  -configuration Release -destination 'platform=macOS,arch=arm64'
git diff --check
```

- [ ] **Step 2: Inspect Release metadata**

```bash
defaults read "$APP_PATH/Contents/Info" CFBundleDisplayName
defaults read "$APP_PATH/Contents/Info" CFBundleShortVersionString
codesign -d --entitlements :- "$APP_PATH"
codesign --verify --deep --strict --verbose=2 "$APP_PATH"
```

Expected: `LazyLauncher`, `0.2.0`, Hardened Runtime signature options, and no `get-task-allow` in a true distribution build.

- [ ] **Step 3: Run local integration checks**

Verify profile create/rename/delete, profile switching, per-display positions, app path recovery, menu window titles, minimizing and restoring Chrome and Visual Studio Code, foreground activation, hover behavior, Reduce Motion fallback, single-instance behavior, login registration, persistence, and forced-quit cleanup.

- [ ] **Step 4: Install without destroying the old app**

Move `/Applications/FloatLaunch.app` to a timestamped item in Trash, copy `LazyLauncher.app` to `/Applications`, launch it, approve Accessibility when macOS requests it, and enable the new login item. Preserve migrated configuration.

- [ ] **Step 5: Record unresolved external gates**

Report GitHub Actions as configured but not executed until a remote exists. Report Developer ID signing and notarization as blocked until a valid Developer ID Application identity and notary Keychain profile exist.
