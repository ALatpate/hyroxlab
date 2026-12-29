#!/usr/bin/env bash
# Makes an unsigned archive ready for a TestFlight export: adds the privacy manifest and the
# export-compliance answer, then embeds each target's entitlements in an ad-hoc signature so that
# the export, which re-signs, knows which capabilities to ask for.
#
#   Tools/luma_testflight/prepare.sh path/to/Luma.xcarchive
set -euo pipefail
ARCHIVE="${1:?usage: $0 path/to/Luma.xcarchive}"
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
APP=$(find "$ARCHIVE/Products/Applications" -maxdepth 1 -name '*.app' -type d | head -1)
WIDGET="$APP/PlugIns/NOOPWidgets.appex"
[ -n "$APP" ] && [ -d "$WIDGET" ] || { echo "app or widget extension missing in $ARCHIVE" >&2; exit 1; }

cp "$HERE/PrivacyInfo.xcprivacy" "$APP/"
cp "$HERE/PrivacyInfo.xcprivacy" "$WIDGET/"
# Luma uses only the encryption of HTTPS and of Apple's own libraries.
plutil -replace ITSAppUsesNonExemptEncryption -bool NO "$APP/Info.plist"

GROUP=$(/usr/libexec/PlistBuddy -c 'Print :AppGroupIdentifier' "$APP/Info.plist")
[ -n "$GROUP" ] || { echo "AppGroupIdentifier is empty" >&2; exit 1; }
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
sed "s/\$(APP_GROUP_ID)/$GROUP/g" "$ROOT/StrandiOS/Resources/NOOP.entitlements" > "$TMP/app.plist"
sed "s/\$(APP_GROUP_ID)/$GROUP/g" "$ROOT/StrandiOSWidgets/NOOPWidgets.entitlements" > "$TMP/widget.plist"
plutil -lint "$TMP/app.plist" "$TMP/widget.plist"

codesign --force --deep --sign - "$APP"
codesign --force --sign - --entitlements "$TMP/widget.plist" "$WIDGET"
codesign --force --sign - --entitlements "$TMP/app.plist" "$APP"
codesign --verify --deep --strict "$APP"
for signed in "$APP" "$WIDGET"; do
  codesign -d --entitlements :- "$signed" 2>/dev/null > "$TMP/signed.plist"
  grep -q "$GROUP" "$TMP/signed.plist" || { echo "App Group missing from $signed" >&2; exit 1; }
done
echo "ready: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist") build $(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Info.plist"), $GROUP"
