#!/bin/zsh
# Regenerates the iPhone and iPad screenshots on velairc.app
# (website/public/screenshots/ios/) from Vela's demo mode, on an iPhone 17
# Pro and an iPad Pro 13-inch Simulator. The Mac's are screenshots.sh.
#
#   website/scripts/screenshots-ios.sh                    # build, then shoot everything
#   website/scripts/screenshots-ios.sh iphone-sidebar ipad-rail
#                                                         # only the named shots
#   website/scripts/screenshots-ios.sh iphone             # every iPhone shot (or ipad, or hero)
#
# It builds Vela for the Simulator once (Debug, in build/ios-screenshots,
# named "Vela" rather than "Vela Dev", as the iPad's status bar shows it),
# then makes Simulators of its own on the newest iOS runtime (27.2 when
# it's there) and deletes them when it ends, however it ends; it never
# opens Simulator.app or touches any other Simulator. Every shot launches
# the app with demo arguments and saves what the Simulator shows, with the
# status bar at 9:41, full battery and full bars. The iPhone and the iPad
# run side by side.
#
# Dark shots are in Palenight, -light ones in Lighter, with the Simulator's
# appearance to match. A message's menu and the image viewer need a touch,
# so Vela-iOSUITests/WebsiteScreenshotTests takes those, and turns the
# iPad to landscape for its shots. Each shot is scaled to 1170 pixels wide
# (iPhone) or 1640 (iPad) and encoded as WebP.
#
# Needs cwebp (`brew install webp`), an iOS Simulator runtime (Xcode →
# Settings → Components) and network access: the demo's #vela shows a GIF,
# a video and a link card that load from the web. A slow Mac may need more
# time for each shot to settle: VELA_SHOT_SETTLE=20 (seconds; default 12).
# The demo's messages are timed back from now, so take the shots after
# 3 AM (between midnight and 3 AM, #vela shows a "Today" divider).
set -euo pipefail
zmodload zsh/parameter

root="${0:A:h:h:h}"          # repository root
out="$root/website/public/screenshots/ios"
derived="$root/build/ios-screenshots"
settle=${VELA_SHOT_SETTLE:-12}
only=("$@")

if ! command -v cwebp >/dev/null; then
  echo "cwebp not found. Install it with: brew install webp" >&2
  exit 1
fi

# The demo's messages are timed back from now, #vela's over three hours:
# before 3 AM they cross midnight, and the conversation shows a "Today"
# divider between them.
early=""
if (( ${$(date +%H)#0} < 3 )); then
  early="Before 3 AM the demo's #vela crosses midnight, so the conversation shows a Today divider. Take the shots later in the day."
  echo "$early" >&2
fi

work="$(mktemp -d -t vela-screenshots-ios)"
created=()                   # the Simulators this run made, by UDID
jobs_started=()
cleanup() {
  (( ${#jobs_started} )) && kill "${jobs_started[@]}" 2>/dev/null || true
  for udid in "${created[@]}"; do
    xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    xcrun simctl delete "$udid" >/dev/null 2>&1 || true
  done
  rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

# wanted <name>: whether to make that shot. Device names ("iphone", "ipad")
# and "hero" pick groups.
wanted() {
  (( ! ${#only} )) && return 0
  local name=$1 group=${1%%-*}
  [[ $group == hero ]] && (( ${only[(Ie)${${1#hero-}%%-*}]} )) && return 0
  (( ${only[(Ie)$name]} || ${only[(Ie)$group]} ))
}

iphone_shots=(iphone-conversation iphone-conversation-light iphone-sidebar iphone-members
  iphone-tab-overview iphone-message-menu iphone-image-viewer iphone-welcome iphone-quick-connect
  iphone-palette iphone-settings hero-iphone hero-iphone-light)
ipad_shots=(ipad-wide ipad-wide-light ipad-rail ipad-rail-and-channels ipad-floating
  hero-ipad hero-ipad-light)
for name in "${only[@]}"; do
  if [[ $name != (iphone|ipad|hero) ]] && (( ! ${iphone_shots[(Ie)$name]} && ! ${ipad_shots[(Ie)$name]} )); then
    echo "No shot named $name." >&2
    exit 2
  fi
done
need_iphone=0 need_ipad=0
for name in "${iphone_shots[@]}"; do wanted "$name" && need_iphone=1; done
for name in "${ipad_shots[@]}"; do wanted "$name" && need_ipad=1; done

# The newest plain iOS runtime (27.2 when installed), and the newest
# iPhone 17 Pro and iPad Pro 13-inch.
read -r runtime iphone_type ipad_type < <(
  { xcrun simctl list runtimes -j; echo; xcrun simctl list devicetypes -j; } | python3 -I -c '
import json, re, sys
raw = sys.stdin.read()
decoder = json.JSONDecoder()
runtimes, end = decoder.raw_decode(raw)
types, _ = decoder.raw_decode(raw[end:].lstrip())
def version(identifier):
    return [int(p) for p in re.search(r"iOS-([\d-]+)$", identifier).group(1).split("-")]
plain = [r["identifier"] for r in runtimes["runtimes"]
         if r.get("isAvailable") and re.search(r"\.iOS-\d+-\d+$", r["identifier"])]
preferred = "com.apple.CoreSimulator.SimRuntime.iOS-27-2"
runtime = preferred if preferred in plain else max(plain, key=version, default="")
iphone = next((t["identifier"] for t in types["devicetypes"] if t["name"] == "iPhone 17 Pro"), "")
pads = [t for t in types["devicetypes"] if re.fullmatch(r"iPad Pro 13-inch \(M(\d+)\)", t["name"])]
ipad = max(pads, key=lambda t: int(re.search(r"M(\d+)", t["name"]).group(1)))["identifier"] if pads else ""
print(runtime or "-", iphone or "-", ipad or "-")
')
[[ $runtime != - ]] || { echo "No iOS Simulator runtime. Install one in Xcode → Settings → Components." >&2; exit 1; }
[[ $iphone_type != - && $ipad_type != - ]] || { echo "This Xcode has no iPhone 17 Pro or iPad Pro 13-inch Simulator." >&2; exit 1; }

iphone="" ipad=""
if (( need_iphone )); then
  iphone=$(xcrun simctl create "Vela Screenshots iPhone ($$)" "$iphone_type" "$runtime")
  created+=("$iphone")
fi
if (( need_ipad )); then
  ipad=$(xcrun simctl create "Vela Screenshots iPad ($$)" "$ipad_type" "$runtime")
  created+=("$ipad")
fi
echo "Simulators (${runtime##*.}): ${created[*]}"
for udid in "${created[@]}"; do xcrun simctl boot "$udid"; done

echo "Building Vela for the Simulator…"
if ! xcodebuild -project "$root/Vela.xcodeproj" -scheme Vela-iOS -configuration Debug \
    -destination "id=${created[1]}" -derivedDataPath "$derived" \
    INFOPLIST_KEY_CFBundleDisplayName=Vela build-for-testing >"$work/build.log" 2>&1; then
  grep -E "error:|BUILD FAILED" "$work/build.log" | head -40 >&2 || true
  echo "Build failed; the whole log was $work/build.log." >&2
  exit 1
fi
product="$derived/Build/Products/Debug-iphonesimulator/Vela.app"
bundle_id=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$product/Info.plist")
mkdir -p "$out"

# status_bar <udid>: 9:41 in this Mac's time zone (the Simulator's), on
# the day the shots were set up, so the iPad's date stays the same; a full
# battery (not charging) and full bars. The iPad shows the date too, and
# gets its weekday right only just after an override of the time alone
# (with other flags, or once an app launches, it shows "Sat Dec 9"), so
# the time comes last, on its own, and again just before each iPad shot.
offset=$(date -j -f '%Y-%m-%d %H:%M' '2026-12-09 09:41' +%z)
status_bar() {
  xcrun simctl status_bar "$1" override \
    --batteryState discharging --batteryLevel 100 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --operatorName ''
  xcrun simctl status_bar "$1" override --time "2026-12-09T09:41:00.000$offset"
}
for udid in "${created[@]}"; do
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl install "$udid" "$product"
  status_bar "$udid"
done

# island <png>: whether an iPhone shot shows the Dynamic Island. The
# Simulator draws it as a black pill now and then, for no reason the app
# can see; a shot that has it is taken again. It's at the middle of the
# screen's top, 95 pixels down on an iPhone 17 Pro (1206 wide), where the
# status bar's background is never black. Reads the PNG with no libraries.
island() {
  python3 -I -c '
import struct, sys, zlib
data = open(sys.argv[1], "rb").read()
pos, idat, header = 8, b"", None
while pos < len(data):
    length, kind = struct.unpack(">I4s", data[pos:pos + 8])
    if kind == b"IHDR": header = struct.unpack(">IIBBBBB", data[pos + 8:pos + 8 + length])
    elif kind == b"IDAT": idat += data[pos + 8:pos + 8 + length]
    pos += 12 + length
width, height, depth, color, _, _, interlace = header
if depth != 8 or interlace or color not in (2, 6) or width > height: sys.exit(1)
bpp = 4 if color == 6 else 3
x, y, stride = width // 2, round(95 * width / 1206), width * bpp
raw = zlib.decompress(idat)
previous = bytearray(stride)
for row in range(y + 1):     # undo the PNG filters down to that row
    start = row * (stride + 1)
    kind, line = raw[start], bytearray(raw[start + 1:start + 1 + stride])
    for i in range(stride):
        a = line[i - bpp] if i >= bpp else 0
        b = previous[i]
        c = previous[i - bpp] if i >= bpp else 0
        if kind == 1: line[i] = (line[i] + a) & 255
        elif kind == 2: line[i] = (line[i] + b) & 255
        elif kind == 3: line[i] = (line[i] + (a + b) // 2) & 255
        elif kind == 4:
            p = a + b - c
            pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
            line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
    previous = line
sys.exit(0 if max(previous[x * bpp:x * bpp + 3]) <= 4 else 1)
' "$1"
}

# save <png> <name> <width>: scales a capture and encodes it as WebP.
save() {
  local png=$1 name=$2 width=$3
  sips --resampleWidth "$width" "$png" >/dev/null
  cwebp -quiet -q 82 -m 6 -sharp_yuv "$png" -o "$out/$name.webp"
  printf '%-30s %4d KB\n' "$name.webp" $(( ($(stat -f %z "$out/$name.webp") + 512) / 1024 ))
}

# appearance <udid> <palenight|lighter>: the Simulator's light or dark
# appearance, for the theme.
appearance() {
  xcrun simctl ui "$1" appearance "$([[ $2 == lighter ]] && echo light || echo dark)"
}

# shot <udid> <width> <name> <palenight|lighter> [demo args…]: launches the
# demo (on #vela unless the arguments say otherwise), waits for it to
# settle and saves the screen.
shot() {
  local udid=$1 width=$2 name=$3 theme=$4
  shift 4
  wanted "$name" || return 0
  appearance "$udid" "$theme"
  if ! xcrun simctl launch --terminate-running-process "$udid" "$bundle_id" \
      --demo --theme "${(C)theme}" "$@" >/dev/null ||
    ! sleep "$settle" ||
    ! { [[ $udid != "$ipad" ]] || { status_bar "$udid" && sleep 1.5 } } ||
    ! xcrun simctl io "$udid" screenshot "$work/$name.png" >/dev/null 2>&1; then
    echo "$name: no screenshot from the Simulator" >&2
    echo "$name" >>"$work/failed"
    return 0
  fi
  local tries=0
  while island "$work/$name.png" && (( ++tries <= 10 )); do
    sleep 1
    xcrun simctl io "$udid" screenshot "$work/$name.png" >/dev/null 2>&1
  done
  save "$work/$name.png" "$name" "$width"
}

# warm_up <udid>: a first launch, unrecorded, so the shots after it don't
# wait for a cold start or for the demo's images to download.
warm_up() {
  appearance "$1" palenight
  xcrun simctl launch --terminate-running-process "$1" "$bundle_id" --demo --theme Palenight >/dev/null
  sleep $(( settle + 8 ))
}

# ui_tests <udid> <test…>: runs WebsiteScreenshotTests' tests on that
# Simulator, then saves the screenshots they attach (a few takes of each
# shot, <name>-take1…) as $work/<name>-take<n>.png.
ui_tests() {
  local udid=$1
  shift
  local result="$work/tests-$udid.xcresult" only_testing=()
  for test in "$@"; do only_testing+=("-only-testing:Vela-iOSUITests/WebsiteScreenshotTests/$test"); done
  if ! TEST_RUNNER_VELA_WEBSITE_SCREENSHOTS=1 xcodebuild -project "$root/Vela.xcodeproj" -scheme Vela-iOS \
      -configuration Debug -destination "id=$udid" -derivedDataPath "$derived" \
      -resultBundlePath "$result" "${only_testing[@]}" test-without-building >"$work/tests-$udid.log" 2>&1; then
    grep -E "error:|failed|Test Case .* (failed|skipped)" "$work/tests-$udid.log" | head -20 >&2 || true
  fi
  [[ -d $result ]] || return 0
  xcrun xcresulttool export attachments --path "$result" --output-path "$work/attachments-$udid" >/dev/null 2>&1 &&
    [[ -f $work/attachments-$udid/manifest.json ]] || return 0
  python3 -I -c '
import json, os, shutil, sys
folder, work = sys.argv[1:]
for test in json.load(open(os.path.join(folder, "manifest.json"))):
    for attachment in test["attachments"]:
        name = attachment["suggestedHumanReadableName"].rsplit("_", 2)[0]
        shutil.copy(os.path.join(folder, attachment["exportedFileName"]), os.path.join(work, name + ".png"))
' "$work/attachments-$udid" "$work"
}

# test_shot <name> <width>: saves the first take of a shot a UI test took
# that doesn't show the Dynamic Island (or the first, if they all do).
test_shot() {
  local name=$1 width=$2
  wanted "$name" || return 0
  local takes=("$work/$name"-take<->.png(Nn)) take
  if (( ${#takes} )); then
    for take in "${takes[@]}"; do island "$take" || break; done
    island "$take" && take=${takes[1]}
    save "$take" "$name" "$width"
  else
    echo "$name: WebsiteScreenshotTests took no screenshot (see above)" >&2
    echo "$name" >>"$work/failed"
  fi
}

# The iPad turns to landscape first, through a UI test, before the iPhone's
# shots start: one xcodebuild at a time.
if [[ -n $ipad ]]; then
  echo "Turning the iPad to landscape…"
  appearance "$ipad" palenight
  ui_tests "$ipad" testTurnIPadToLandscape
  orientation=$(xcrun simctl io "$ipad" enumerate 2>/dev/null | awk -F': ' '/UI Orientation/ { print $2; exit }')
  if [[ $orientation != Landscape* ]]; then
    echo "The iPad didn't turn to landscape (it's $orientation)." >&2
    exit 1
  fi
fi

iphone_job() {
  local d=$iphone w=1170
  warm_up "$d"
  # The conversation: the demo's #vela, with a GIF, reactions, a mention
  # and a link card.
  shot "$d" $w iphone-conversation       palenight
  shot "$d" $w iphone-conversation-light lighter
  shot "$d" $w hero-iphone               palenight
  shot "$d" $w hero-iphone-light         lighter
  # The sidebar's and the member list's panels, over the conversation.
  shot "$d" $w iphone-sidebar            palenight --panel sidebar
  shot "$d" $w iphone-members            palenight --panel members
  # The tabs' overview: every open conversation as a card.
  shot "$d" $w iphone-tab-overview       palenight --tab-overview
  # First launch: Find Your People, and Quick Connect over it.
  shot "$d" $w iphone-welcome            palenight --no-networks
  shot "$d" $w iphone-quick-connect      palenight --no-networks --quick-connect "##programming"
  # The command palette, with its commands.
  shot "$d" $w iphone-palette            palenight --palette commands
  # Settings' list of panes. Updates isn't one of them on iPhone (the App
  # Store updates Vela), so asking for it opens Settings at the list.
  shot "$d" $w iphone-settings           palenight --settings-pane updates
  # A message's menu and the image viewer, from WebsiteScreenshotTests.
  local tests=()
  wanted iphone-message-menu && tests+=(testMessageMenu)
  wanted iphone-image-viewer && tests+=(testImageViewer)
  if (( ${#tests} )); then
    appearance "$d" palenight
    ui_tests "$d" "${tests[@]}"
    test_shot iphone-message-menu $w
    test_shot iphone-image-viewer $w
  fi
}

ipad_job() {
  local d=$ipad w=1640
  warm_up "$d"
  # Landscape: the sidebar, #vela and the member list side by side.
  shot "$d" $w ipad-wide              palenight
  shot "$d" $w ipad-wide-light        lighter
  shot "$d" $w hero-ipad              palenight
  shot "$d" $w hero-ipad-light        lighter
  # The sidebar collapsed to a rail of networks and channels.
  shot "$d" $w ipad-rail              palenight --set sidebar.collapsed=true
  # Rail and Channels: the networks' icons, and one network's channels.
  shot "$d" $w ipad-rail-and-channels palenight --set sidebar.wideStyle=railAndChannels
  # Floating panes: the sidebar and the member list as rounded panels.
  shot "$d" $w ipad-floating          palenight --set navigation.panes=floating
}

[[ -n $iphone ]] && { iphone_job & jobs_started+=($!) }
[[ -n $ipad ]] && { ipad_job & jobs_started+=($!) }
wait
jobs_started=()
[[ -z $early ]] || echo "$early" >&2

if [[ -s $work/failed ]]; then
  echo "Not made: $(tr '\n' ' ' <"$work/failed")" >&2
  exit 1
fi
