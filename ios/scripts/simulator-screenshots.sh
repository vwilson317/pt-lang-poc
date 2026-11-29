#!/usr/bin/env bash
# Smoke test used by CI: boots an iPhone simulator, launches Papo in demo mode on each tab,
# fails if the app isn't running afterwards (crash), and saves a screenshot per tab.
#
#   ios/scripts/simulator-screenshots.sh path/to/Papo.app [output-dir]
set -euo pipefail

APP="$1"
OUT="${2:-screenshots}"
BUNDLE_ID="com.ptlangpoc.papo"
mkdir -p "$OUT"

UDID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
runtimes = json.load(sys.stdin)["devices"]
devices = [d for runtime, ds in runtimes.items() if "iOS" in runtime for d in ds]
pick = [d for d in devices if d["name"].startswith("iPhone 16")] or [d for d in devices if d["name"].startswith("iPhone")]
print(pick[0]["udid"])
')
echo "Using simulator $UDID"

xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 || true
xcrun simctl install "$UDID" "$APP"

for tab in chat reply play words; do
  xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
  xcrun simctl launch "$UDID" "$BUNDLE_ID" -PapoDemo YES -PapoTab "$tab"
  sleep 8
  xcrun simctl io "$UDID" screenshot "$OUT/$tab.png"
  xcrun simctl spawn "$UDID" launchctl list > "$OUT/launchctl-$tab.txt"
  if ! grep -q "$BUNDLE_ID" "$OUT/launchctl-$tab.txt"; then
    echo "::error::Papo is not running after opening the $tab tab (crash?)"
    exit 1
  fi
  rm "$OUT/launchctl-$tab.txt"
  echo "✓ $tab tab launched"
done

DATA=$(xcrun simctl get_app_container "$UDID" "$BUNDLE_ID" data)
echo "--- Documents/ ---"
ls -la "$DATA/Documents"
echo "--- vocabulary.json (first lines) ---"
head -n 30 "$DATA/Documents/vocabulary.json"
echo "--- progress.json ---"
cat "$DATA/Documents/progress.json" 2>/dev/null || echo "(none yet)"
