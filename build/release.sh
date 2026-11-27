#!/bin/bash
###############################################################################
#  FirstBornFix for Mac: build / sign / notarize FirstBornFix.app + .dmg
#
#  Usage:  build/release.sh [version]          (default 2.0.0)
#          build/release.sh [version] --unsigned   (local test build only)
#
#  Prereqs: "Developer ID Application: Catherine Gramze (AJHGU52KS3)" and the
#  notarytool keychain profile "clean-installer".
###############################################################################
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"

APP_NAME="FirstBornFix"
BUNDLE_ID="com.gramzesweatshop.firstbornfix"
VERSION="${1:-2.0.0}"
UNSIGNED="${2:-}"
SIGN_ID="Developer ID Application: Catherine Gramze (AJHGU52KS3)"
NOTARY_PROFILE="clean-installer"

BUILD="$ROOT/build"
APP="$BUILD/$APP_NAME.app"
DMG="$BUILD/$APP_NAME-$VERSION.dmg"

echo ">> Compiling the AppleScript app…"
rm -rf "$APP"
osacompile -o "$APP" "$ROOT/app/FirstBornFix.applescript"
cp "$ROOT/release/FirstBornFix.sh" "$APP/Contents/Resources/FirstBornFix.sh"
chmod 755 "$APP/Contents/Resources/FirstBornFix.sh"
[[ -f "$BUILD/AppIcon.icns" ]] && cp "$BUILD/AppIcon.icns" "$APP/Contents/Resources/applet.icns"

PB=/usr/libexec/PlistBuddy
P="$APP/Contents/Info.plist"
$PB -c "Set :CFBundleIdentifier $BUNDLE_ID" "$P" 2>/dev/null || $PB -c "Add :CFBundleIdentifier string $BUNDLE_ID" "$P"
$PB -c "Set :CFBundleName $APP_NAME" "$P"
$PB -c "Add :CFBundleShortVersionString string $VERSION" "$P" 2>/dev/null || $PB -c "Set :CFBundleShortVersionString $VERSION" "$P"
$PB -c "Add :CFBundleVersion string $VERSION" "$P" 2>/dev/null || $PB -c "Set :CFBundleVersion $VERSION" "$P"
$PB -c "Add :LSMinimumSystemVersion string 10.15" "$P" 2>/dev/null || $PB -c "Set :LSMinimumSystemVersion 10.15" "$P"
$PB -c "Add :NSHumanReadableCopyright string 'FirstBornFix for Mac © 2026 GramzeSweatshop. Method after LazyDuchess (Sims2RPC). Not affiliated with EA or Aspyr.'" "$P" 2>/dev/null || true
xattr -cr "$APP"

if [[ "$UNSIGNED" == "--unsigned" ]]; then
    codesign --force --sign - "$APP"
    echo ">> DONE (unsigned test build): $APP"
    exit 0
fi

echo ">> Signing with hardened runtime…"
codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

echo ">> Building + signing the .dmg…"
DMGSTAGE="$BUILD/dmgstage"; rm -rf "$DMGSTAGE"; mkdir -p "$DMGSTAGE"
cp -R "$APP" "$DMGSTAGE/"
cp "$ROOT/README.md" "$DMGSTAGE/Read Me.md"
rm -f "$DMG"
hdiutil create -volname "$APP_NAME $VERSION" -srcfolder "$DMGSTAGE" -ov -format UDZO "$DMG"
rm -rf "$DMGSTAGE"
codesign --force --timestamp --sign "$SIGN_ID" "$DMG"

echo ">> Notarizing (uploads to Apple, waits for the verdict)…"
xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait

echo ">> Stapling…"
xcrun stapler staple "$DMG"
xcrun stapler staple "$APP"

echo ">> Gatekeeper check:"
spctl -a -vv -t open --context context:primary-signature "$DMG" || true
spctl -a -vv "$APP" || true

echo ">> DONE: $DMG"
