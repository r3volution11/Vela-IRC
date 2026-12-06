#!/bin/zsh
# Builds Vela Dev for iPhone and iPad and runs it on the Simulator or on
# your own iPhone or iPad, with no need to open Xcode.
#
#   scripts/run-ios.sh                      # the iPhone 17 Simulator
#   scripts/run-ios.sh --sim "iPad Air 11-inch (M4)"
#   scripts/run-ios.sh --device Dradis      # a paired iPhone or iPad, by name
#   scripts/run-ios.sh --demo               # offline sample content
#   scripts/run-ios.sh --demo --screenshot shot.png   # (Simulator) save a screenshot
#   scripts/run-ios.sh --demo -- --panel sidebar      # more arguments for the app
#
# Vela Dev (bundle ID io.github.r3volution11.Vela.dev) is a separate app from
# the App Store's Vela, as on the Mac: its own settings, networks and data.
#
# The Simulator runs headless: the script never opens Simulator.app, so it
# doesn't take the focus. Open Simulator.app yourself to see and use the
# app (it shows the device the script booted). The newest iOS runtime with
# a device of that name wins.
#
# A device needs Developer Mode on (Settings → Privacy & Security), and to
# be unlocked when the app installs. Xcode signs automatically with your
# development team (Config/Vela-iOS.xcconfig says how to set yours); the
# first build for a device can take a minute while it makes a profile.
# `xcrun devicectl list devices` lists the paired ones.
set -euo pipefail
cd "${0:A:h}/.."

simulator="iPhone 17"
device=""
screenshot=""
args=()
while (( $# )); do
  case "$1" in
    --sim) simulator="$2"; shift 2 ;;
    --device) device="$2"; shift 2 ;;
    --screenshot) screenshot="${2:A}"; shift 2 ;;
    --demo) args+=(--demo); shift ;;
    --) shift; args+=("$@"); break ;;
    -h|--help) sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option: $1 (see --help)" >&2; exit 2 ;;
  esac
done

bundle_id=$(xcodebuild -project Vela.xcodeproj -target Vela-iOS -configuration Debug -showBuildSettings 2>/dev/null \
  | awk -F' = ' '/ PRODUCT_BUNDLE_IDENTIFIER = / { print $2; exit }')

if [[ -n "$device" ]]; then
  [[ -z "$screenshot" ]] || { echo "--screenshot works on the Simulator only." >&2; exit 2; }
  echo "Building Vela Dev for $device…"
  xcodebuild -project Vela.xcodeproj -scheme Vela-iOS -configuration Debug \
    -destination "platform=iOS,name=$device" -derivedDataPath build/ios-dd \
    -allowProvisioningUpdates -quiet build 2>&1 | grep -vE "appintentsmetadataprocessor|^$" || true
  product="build/ios-dd/Build/Products/Debug-iphoneos/Vela.app"
  [[ -d "$product" ]] || { echo "Build failed — see the output above." >&2; exit 1; }
  echo "Installing on $device…"
  xcrun devicectl device install app --device "$device" "$product" >/dev/null
  echo "Launching Vela Dev on $device"
  xcrun devicectl device process launch --device "$device" --terminate-existing "$bundle_id" "${args[@]}" >/dev/null
  exit 0
fi

# The named Simulator device on the newest iOS runtime that has one.
udid=$(xcrun simctl list devices available -j | python3 -I -c '
import json, sys
name = sys.argv[1]
runtimes = json.load(sys.stdin)["devices"]
def version(runtime):
    tail = runtime.rsplit(".", 1)[-1]          # iOS-27-2
    return [int(p) for p in tail.split("-")[1:] if p.isdigit()]
best = None
for runtime, devices in runtimes.items():
    if ".SimRuntime.iOS-" not in runtime:
        continue
    for d in devices:
        if d["name"] == name and (best is None or version(runtime) > version(best[0])):
            best = (runtime, d["udid"])
print(best[1] if best else "")
' "$simulator")
[[ -n "$udid" ]] || { echo "No Simulator device named \"$simulator\". \`xcrun simctl list devices available\` lists them." >&2; exit 1; }

echo "Building Vela Dev for the Simulator…"
xcodebuild -project Vela.xcodeproj -scheme Vela-iOS -configuration Debug \
  -destination "platform=iOS Simulator,id=$udid" -derivedDataPath build/ios-dd \
  -quiet build 2>&1 | grep -vE "appintentsmetadataprocessor|^$" || true
product="build/ios-dd/Build/Products/Debug-iphonesimulator/Vela.app"
[[ -d "$product" ]] || { echo "Build failed — see the output above." >&2; exit 1; }

xcrun simctl bootstatus "$udid" -b >/dev/null
xcrun simctl install "$udid" "$product"
xcrun simctl terminate "$udid" "$bundle_id" 2>/dev/null || true
echo "Launching Vela Dev on $simulator"
xcrun simctl launch "$udid" "$bundle_id" "${args[@]}" >/dev/null

if [[ -n "$screenshot" ]]; then
  # Give the first layout, images and animations time to settle.
  sleep 5
  xcrun simctl io "$udid" screenshot "$screenshot" >/dev/null 2>&1
  echo "Saved $screenshot"
fi
