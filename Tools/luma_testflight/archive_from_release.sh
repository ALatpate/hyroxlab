#!/usr/bin/env bash
# Sets the app of a published release out as an Xcode archive, so that TestFlight gets the very build
# that was released, and gets it in minutes instead of being compiled a second time.
#
#   Tools/luma_testflight/archive_from_release.sh Luma.ipa Luma-symbols.zip 1016 build/Luma.xcarchive
set -euo pipefail
IPA="$1"; SYMBOLS="$2"; BUILD="$3"; ARCHIVE="$4"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
unzip -q "$IPA" -d "$WORK"
APP=$(find "$WORK/Payload" -maxdepth 1 -name '*.app' -type d | head -1)
[ -n "$APP" ] || { echo "no app in $IPA" >&2; exit 1; }
for plist in "$APP/Info.plist" "$APP"/PlugIns/*.appex/Info.plist; do
  plutil -replace CFBundleVersion -string "$BUILD" "$plist"
done
rm -rf "$ARCHIVE"
mkdir -p "$ARCHIVE/Products/Applications" "$ARCHIVE/dSYMs"
mv "$APP" "$ARCHIVE/Products/Applications/"
if [ -f "$SYMBOLS" ]; then unzip -q "$SYMBOLS" -d "$ARCHIVE/dSYMs"; fi
NAME=$(basename "$APP")
INFO="$ARCHIVE/Products/Applications/$NAME/Info.plist"
read_info() { /usr/libexec/PlistBuddy -c "Print :$1" "$INFO"; }
P="$ARCHIVE/Info.plist"
plutil -create xml1 "$P"
plutil -insert ArchiveVersion -integer 2 "$P"
plutil -insert Name -string NOOPiOS "$P"
plutil -insert SchemeName -string NOOPiOS "$P"
plutil -insert CreationDate -date "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$P"
plutil -insert ApplicationProperties -dictionary "$P"
plutil -insert ApplicationProperties.ApplicationPath -string "Applications/$NAME" "$P"
plutil -insert ApplicationProperties.CFBundleIdentifier -string "$(read_info CFBundleIdentifier)" "$P"
plutil -insert ApplicationProperties.CFBundleShortVersionString -string "$(read_info CFBundleShortVersionString)" "$P"
plutil -insert ApplicationProperties.CFBundleVersion -string "$BUILD" "$P"
plutil -insert ApplicationProperties.SigningIdentity -string "" "$P"
plutil -insert ApplicationProperties.Architectures -array "$P"
plutil -insert ApplicationProperties.Architectures.0 -string arm64 "$P"
plutil -lint "$P"
