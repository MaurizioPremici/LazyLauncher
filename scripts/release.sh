#!/bin/bash
set -euo pipefail

if [[ -z "${DEVELOPER_ID_APPLICATION:-}" ]]; then
  echo "DEVELOPER_ID_APPLICATION is required." >&2
  exit 2
fi

if [[ -z "${NOTARY_KEYCHAIN_PROFILE:-}" ]]; then
  echo "NOTARY_KEYCHAIN_PROFILE is required." >&2
  exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="$PROJECT_DIR/build/release"
ARCHIVE_PATH="$BUILD_DIR/LazyLauncher.xcarchive"
APP_PATH="$ARCHIVE_PATH/Products/Applications/LazyLauncher.app"
SUBMISSION_ZIP="$BUILD_DIR/LazyLauncher-notarization.zip"
FINAL_ZIP="$BUILD_DIR/LazyLauncher-0.5.1.zip"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

xcodebuild archive \
  -project "$PROJECT_DIR/LazyLauncher.xcodeproj" \
  -scheme LazyLauncher \
  -configuration Release \
  -archivePath "$ARCHIVE_PATH" \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="$DEVELOPER_ID_APPLICATION" \
  OTHER_CODE_SIGN_FLAGS="--timestamp"

codesign --verify --deep --strict --verbose=2 "$APP_PATH"
codesign --display --verbose=4 "$APP_PATH"

ditto -c -k --keepParent "$APP_PATH" "$SUBMISSION_ZIP"
xcrun notarytool submit "$SUBMISSION_ZIP" \
  --keychain-profile "$NOTARY_KEYCHAIN_PROFILE" \
  --wait

xcrun stapler staple "$APP_PATH"
xcrun stapler validate "$APP_PATH"
spctl --assess --type execute --verbose=4 "$APP_PATH"

ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$FINAL_ZIP"
openssl dgst -sha256 -r "$FINAL_ZIP" > "$FINAL_ZIP.sha256"

echo "Release created: $FINAL_ZIP"
