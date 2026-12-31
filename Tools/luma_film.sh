#!/bin/bash
# Films screens of the LumaGallery build in a simulator, for the pictures that move in README.md.
#
#   Tools/luma_film.sh <path/to/App.app> <outdir> <listfile>
#
# Each list line is  name|screen|scrollY|seconds|hour . One .mov per line.
set -uo pipefail
APP="$1"; OUT="$2"; LIST="$3"
mkdir -p "$OUT"
BID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devs = json.load(sys.stdin)["devices"]
want = ["iPhone 16e", "iPhone 17e", "iPhone 14", "iPhone 16", "iPhone 17"]
found = {d["name"]: d["udid"] for rt, items in sorted(devs.items()) if "iOS" in rt for d in items}
print(next((found[n] for n in want if n in found), next((u for n, u in found.items() if n.startswith("iPhone")), "")))')
[ -z "$UDID" ] && { echo "::error::no iPhone simulator available"; exit 1; }
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 --wifiBars 3 --cellularBars 4 --dataNetwork wifi 2>/dev/null || true
xcrun simctl install "$UDID" "$APP"
xcrun simctl launch "$UDID" "$BID" -lumaScreen today >/dev/null 2>&1 || true
sleep 15
READY="$(xcrun simctl get_app_container "$UDID" "$BID" data)/tmp/luma-ready"
while IFS='|' read -r name screen scroll seconds hour || [ -n "${name:-}" ]; do
  case "${name:-}" in ''|\#*) continue;; esac
  xcrun simctl terminate "$UDID" "$BID" 2>/dev/null || true
  rm -f "$READY"
  xcrun simctl launch "$UDID" "$BID" -lumaScreen "$screen" -lumaScroll "${scroll:-0}" -lumaData demo \
    -lumaFocus "" -lumaDraft "" -lumaHour "${hour:-9.5}" >/dev/null 2>&1 || { echo "launch failed: $name"; continue; }
  for _ in $(seq 1 180); do [ -f "$READY" ] && break; sleep 0.5; done
  sleep 2
  xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$OUT/$name.mov" >/dev/null 2>&1 &
  P=$!
  sleep "$((${seconds:-8} + 2))"
  # A recording that does not stop when asked is not waited for: the next screen matters more.
  kill -INT $P 2>/dev/null
  for _ in $(seq 1 40); do kill -0 $P 2>/dev/null || break; sleep 0.5; done
  kill -9 $P 2>/dev/null
  ls -l "$OUT/$name.mov" 2>/dev/null | awk '{print $5, $NF}'
done < "$LIST"
exit 0
