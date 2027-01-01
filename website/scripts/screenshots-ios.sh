#!/bin/zsh
# Regenerates the iPhone and iPad screenshots on velairc.app
# (website/public/screenshots/ios/) from Vela's demo mode, on an iPhone 17
# Pro and an iPad Pro 13-inch Simulator. The Mac's are screenshots.sh.
#
#   website/scripts/screenshots-ios.sh                    # build, then shoot everything
#   website/scripts/screenshots-ios.sh iphone-sidebar ipad-rail
#                                                         # only the named shots
#   website/scripts/screenshots-ios.sh settings-typing    # a Mac shot's name: its iPhone and iPad shots
#   website/scripts/screenshots-ios.sh iphone             # every iPhone shot (or ipad, or hero)
#   website/scripts/screenshots-ios.sh --list             # every shot's name, and nothing else
#
# The site shows a Mac screenshot's iPhone and iPad versions by name:
# screenshots/<name>.webp has ios/iphone-<name>.webp and ios/ipad-<name>.webp
# (`shots` and `touch_shots` below; a Mac shot with no line there is the
# Mac's alone). Other shots, such as iphone-sidebar, are only on iPhone or
# iPad.
#
# It builds Vela for the Simulator once (Debug, in build/ios-screenshots,
# named "Vela" rather than "Vela Dev", as the App Store's is), then makes
# Simulators of its own on the newest iOS runtime (27.2 when it's there)
# and deletes them when it ends, however it ends; it never opens
# Simulator.app or touches any other Simulator. Every shot launches the
# app with demo arguments and saves what the Simulator shows, with the
# status bar at 9:41, full battery and full bars. The demo's clock starts
# at 9:41 too (--demo-clock), so its messages end just before the status
# bar's time, whenever the shots are taken. The iPhone and the iPad run
# side by side, the iPad in landscape and set to Full Screen Apps, so Vela
# fills its screen with no window corner to resize it by (full_screen).
#
# Shots are in Vela's own themes, Vela Night and (for -light and day
# shots) Vela Day, with the Modern preset, as the Mac's are, and the
# Simulator's appearance to match. A Settings pane scrolled down is a
# launch argument (--settings-scroll, in points, as on the Mac); shots that
# need a touch (a message's menu, Activity under the bell, an accent or
# icon picked, a scrolled conversation) are
# Vela-iOSUITests/WebsiteScreenshotTests', taken after the others, on both
# Simulators at once. Each shot is scaled
# to 1170 pixels wide (iPhone) or 1640 (iPad) and encoded as WebP.
#
# Each iPad shot keeps a large copy too, for the site's lightbox, before
# it's scaled: screenshots/large/ios/ipad-<name>.avif, the capture (2752
# pixels wide) narrowed to 2560, as screenshots.sh's are. The iPhone's
# need none: a capture is 1206 pixels wide, about the 1170 kept.
#
# Needs cwebp (`brew install webp`), avifenc (`brew install libavif`) and
# an iOS Simulator runtime (Xcode →
# Settings → Components); not the network: the demo's pictures, GIFs,
# videos and link cards are bundled with the app (DemoMedia.swift). A slow
# Mac may need more time for each shot to settle: VELA_SHOT_SETTLE=20
# (seconds; default 12).
set -euo pipefail
zmodload zsh/parameter

root="${0:A:h:h:h}"          # repository root
out="$root/website/public/screenshots/ios"
derived="$root/build/ios-screenshots"
settle=${VELA_SHOT_SETTLE:-12}
only=("$@")

# The shots a launch can reach, one per line: <name> <devices> <theme>
# [demo arguments…]. A name that starts with iphone-, ipad- or hero- is
# the file's name; any other is a Mac shot's (screenshots.sh), made as
# iphone-<name> and ipad-<name>. Devices: iphone, ipad or both. Theme:
# night (Vela Night), day (Vela Day) or a theme's name. Every shot also
# gets --preset modern and shows #vela unless its arguments say otherwise.
shots=(
  # The conversation: the demo's #vela, with a GIF, reactions, a mention
  # and a link card. The heroes are the home page's.
  'iphone-conversation        iphone night'
  'iphone-conversation-light  iphone day'
  'hero-iphone                iphone night'
  'hero-iphone-light          iphone day'
  'ipad-wide                  ipad   night'
  'ipad-wide-light            ipad   day'
  'hero-ipad                  ipad   night'
  'hero-ipad-light            ipad   day'
  'preset-modern              both   night'
  # The sidebar's and the member list's panels over the conversation, and
  # the tabs' overview, every open conversation as a card.
  'iphone-sidebar             iphone night  --panel sidebar'
  'iphone-members             iphone night  --panel members'
  'iphone-tab-overview        iphone night  --tab-overview'
  # The iPad's sidebar collapsed to a rail; Rail and Channels; floating
  # panes. On iPhone, the rail at the screen's edge.
  'ipad-rail                  ipad   night  --set sidebar.collapsed=true'
  'ipad-rail-and-channels     ipad   night  --set sidebar.wideStyle=railAndChannels'
  'ipad-floating              ipad   night  --set navigation.panes=floating'
  'sidebar-rail               ipad   night  --set sidebar.collapsed=true'
  'sidebar-rail               iphone night  --set sidebar.compactStyle=rail'
  # Message layouts, timestamps on the right, and Focus.
  'layout-classic             both   night  --set chat.layout=classic'
  'layout-columns             both   night  --set chat.layout=columns --window-sizes on --set chat.layoutBySize.narrow=columns'
  # Window sizes (guide/window-sizes.md), with the sizes on: the card
  # saying Columns shows as Modern, held until it's answered, on an iPhone
  # upright and on the iPad held as Narrow (a conversation that wide has it
  # in the corner); the iPad held as Medium with the member list shown, the
  # sidebar stepped back to its rail; and By Window Size open in Settings.
  'size-card                  both   night  --window-sizes on --window-size narrow --set chat.layout=columns --size-card-stays'
  'sidebar-step-back          ipad   night  --window-sizes on --window-size medium --set memberList.visible=true'
  'settings-messages-by-size  both   night  --window-sizes on --set chat.layout=columns --settings-pane messages --settings-section bySize'
  'settings-layout-by-size    both   night  --window-sizes on --settings-pane layout --settings-section bySize'
  # Custom in Name Above, and its format editor over Settings → Messages,
  # with the keyboard up (on iPhone, the insert buttons are above it).
  'layout-custom              both   night  --set chat.layout=custom'
  'message-format-editor      both   night  --settings-pane messages --set chat.layout=custom --set chat.customFormat=custom --set "chat.actionTemplate=* {nick} [{time}]<br>{text}" --set "chat.noticeTemplate=-{nick}- [{time}]<br>{text}" --format-editor'
  'timestamps-right           both   night  --set chat.timestampPosition.grouped=right'
  'layout-focus               both   night  --layout focus'
  # Tab stacks: at the top, in the title bar (on iPhone, its header) and
  # at the bottom; square and pill-shaped.
  'preset-tabbed              both   night  --preset tabbed'
  'tabs-title-bar             both   night  --preset tabbed --set tabs.placement=titleBar'
  'tabs-bottom                both   night  --preset tabbed --set tabs.placement=bottom'
  'tabs-square                both   night  --preset tabbed --set tabs.roundness=0'
  'tabs-pill                  both   night  --preset tabbed --set tabs.roundness=1'
  'theme-tokyo-night          both   "Tokyo Night"'
  # Search or Commands: on its commands, and searching messages (the
  # iPad's title bar field, iPhone's magnifying glass and its panel).
  'command-palette            both   night  --command-field "> unread"'
  'search-messages            both   night  --command-field release'
  # Find in Conversation: the system's find bar, on the third match of
  # "the" from the newest (nadia's, in view with the list at its newest;
  # the Mac's is on the fourth, ada's, which would scroll up under the
  # header here).
  'find-in-conversation       both   night  --find the --find-current 3'
  # Tiles (guide/tiles.md), as the Mac's (screenshots.sh): --tile names
  # each tile's conversation in reading order, and the first is the active
  # one. The Debug build has tiling on; a Release one needs --tiles. An iPad
  # holds four tiles and an iPhone two, upright and so one above the other:
  # iPhone's tiles-side-by-side is stacked (the guide's iPhone caption says
  # so), and its Tiles tab has two tiles where the iPad's has three, opened
  # at the newest so no Jump to Present covers a message.
  'tiles-side-by-side         both   night  --tiles --tile "#vela" --tile "#vela-offtopic" --active-tile 1'
  'tiles-grid                 ipad   night  --tiles --tile "#vela" --tile "#swift" --tile marisol --tile "Ergo Testnet/#ergo" --tile-arrangement grid --active-tile 1'
  'tiles-grid-day             ipad   day    --tiles --tile "#vela" --tile "#swift" --tile marisol --tile "Ergo Testnet/#ergo" --tile-arrangement grid --active-tile 1'
  'tiles-tabs                 ipad   night  --preset tabbed --tiles --tile "#vela" --tile "#swift" --tile "#vela-offtopic" --active-tile 1'
  'tiles-tabs                 iphone night  --preset tabbed --tiles --tile "#vela" --tile "#swift" --active-tile 1 --set chat.openAt=newest'
  # First launch: Find Your People by night and by day, and Quick Connect
  # over it, with its login open too. Adding a network or a bouncer.
  'welcome-night          both   night  --no-networks'
  'welcome-day            both   day    --no-networks'
  'quick-connect              both   night  --no-networks --quick-connect "##programming"'
  'quick-connect-login        both   night  --no-networks --quick-connect "##programming" --quick-connect-login'
  'add-network                both   night  --add-network'
  'add-bouncer                both   night  --add-bouncer'
  # Already Use Vela? and Choose a Nickname as the first launch shows
  # them, Customize Appearance at its first page, the sidebar's card with
  # no networks (iPhone's panel; the iPad's welcome shots show it), and
  # Libera.Chat asking for another nickname, with the sheet over its
  # console.
  'already-use-vela           both   night  --no-networks --setup-guide sync'
  'choose-a-nickname          both   night  --no-networks --setup-guide nick'
  'customize-appearance       both   night  --setup-guide theme'
  'iphone-empty-sidebar       iphone night  --no-networks --panel sidebar'
  'nick-taken                 both   night  --nick-taken --select "Libera.Chat/*"'
  # Finding channels: Discover, Find Channels and a network's channels.
  # The demo answers for erkstats.info offline.
  'discover                   both   night  --discover'
  'find-channels              both   night  --find-channels'
  'channel-list               both   night  --channel-list Libera.Chat'
  # Inline media. media-compact is #vela with every preview at its
  # smallest; the rest show #media (ada's video, theo's article and links
  # to an adult and a blocked site), the blurred #vela-offtopic, or
  # #macdev's two GIFs.
  'media-compact              both   night  --set media.linkPreviewSize=minimal --set media.videos=compact --set media.imageSize=thumbnail'
  'media-link-standard        both   night  --select "#media"'
  'media-link-large           both   night  --select "#media" --set media.linkPreviewSize=large'
  'media-videos-compact       ipad   night  --select "#media" --set media.videos=compact'
  'media-restrictions         both   night  --select "#media" --set media.blurImages=true'
  'media-blur                 both   night  --select "#vela-offtopic" --set "translation.autoTranslate=[]"'
  'media-gifs                 both   night  --select "#macdev" --set chat.openAt=newest'
  # Apple Intelligence: a Catch Me Up card (the demo's summaries are
  # canned), translated lines, and a Recap of Libera.Chat's last four hours.
  'ai-catch-up                both   night  --select "#swift" --set intelligence.catchUpThreshold=1 --catch-up'
  'ai-translate               both   night  --select "#vela-offtopic"'
  'recap-night            both   night  --recap --recap-place network --recap-span 240 --recap-output summary'
  # Settings, at the top of a pane. Updates isn't one on iPhone and iPad
  # (the App Store updates Vela), so asking for it opens Settings' list.
  # Integrations is Siri & Spotlight there.
  'iphone-settings            iphone night  --settings-pane updates'
  'settings-presets           both   night  --settings-pane presets'
  'settings-appearance-presets both  night  --settings-pane appearance'
  'settings-intelligence      both   night  --settings-pane intelligence'
  'settings-ai-providers      both   night  --settings-pane aiProviders'
  'settings-ai-privacy        both   night  --settings-pane aiPrivacy'
  'settings-siri              both   night  --settings-pane integrations'
  'settings-accessibility     both   night  --settings-pane accessibility'
  'settings-editor            both   night  --settings-pane advanced'
  # Settings scrolled down to a section, by --settings-scroll points: an
  # iPhone's page is longer than an iPad's (narrower), so each has its own.
  # Messages: Timestamps; Typing; Memory and History, as a new install has
  # them; the end of History and Chat Logs, turned on.
  'settings-timestamps        iphone night  --settings-pane messages --settings-scroll 2476'
  'settings-timestamps        ipad   night  --settings-pane messages --settings-scroll 2783'
  'settings-typing            iphone night  --settings-pane messages --settings-scroll 4403'
  'settings-typing            ipad   night  --settings-pane messages --settings-scroll 4549'
  'settings-history           iphone night  --settings-pane messages --settings-scroll 4975'
  'settings-history           ipad   night  --settings-pane messages --settings-scroll 5012'
  'settings-chat-logs         iphone night  --settings-pane messages --settings-scroll 5516 --set logging.enabled=true'
  'settings-chat-logs         ipad   night  --settings-pane messages --settings-scroll 5529 --set logging.enabled=true'
  # Networks: Connection, then Channels. Notifications: the app icon's
  # badge, the Mac's Dock section's counterpart, and Highlight Words.
  'settings-channels          iphone night  --settings-pane networks --settings-scroll 884'
  'settings-channels          ipad   night  --settings-pane networks --settings-scroll 812'
  'settings-dock              iphone night  --settings-pane notifications --settings-scroll 335'
  'settings-dock              ipad   night  --settings-pane notifications --settings-scroll 300'
  # Appearance: the last theme cards, then Day and Night; and Add Themes,
  # with what Settings says about a theme file with three mistakes
  # (screenshot-themes/harbor.json; THEMES is that folder), then App Icon.
  'settings-themes            iphone night  --settings-pane appearance --settings-scroll 3225'
  'settings-themes            ipad   night  --settings-pane appearance --settings-scroll 2390'
  'settings-theme-problems    iphone night  --settings-pane appearance --settings-scroll 4195 --themes-dir THEMES'
  'settings-theme-problems    ipad   night  --settings-pane appearance --settings-scroll 3165 --themes-dir THEMES'
)

# The shots that need a touch, taken by WebsiteScreenshotTests (its
# take(_:) says how): <name> <devices>, named as above. app-icon is
# settings-app-icon under the name the guide gives the Home Screen icon.
touch_shots=(
  'message-menu               iphone'
  'image-viewer               iphone'
  'media-videos-compact       iphone'
  'activity                   both'
  'accent-purple              both'
  'settings-accent            both'
  'settings-app-icon          both'
  'app-icon                   both'
  'settings-editor-modified   both'
  'welcome-topic              both'
  'recap-day              both'
  # TODO(tiles): iPhone's two tiles with the keyboard up: the tile being
  # typed in grows, the other folds to its header with its unread count
  # (guide/tiles.md#iphone). Needs a take(_:) case that taps the message
  # box in WebsiteScreenshotTests.
  # 'iphone-tiles-keyboard      iphone'
)

# file_name <name> <device>: the shot's file name, without .webp.
file_name() {
  [[ $1 == (iphone|ipad|hero)-* ]] && print -r -- "$1" || print -r -- "$2-$1"
}

# devices_of <devices>: iphone, ipad, or both of them.
devices_of() {
  [[ $1 == both ]] && print iphone ipad || print -r -- "$1"
}

# wanted <file name> <name>: whether to make that shot. Device names
# ("iphone", "ipad") and "hero" pick groups; a Mac shot's name picks its
# iPhone and iPad shots.
wanted() {
  (( ! ${#only} )) && return 0
  local file=$1 name=$2 group=${1%%-*}
  [[ $group == hero ]] && (( ${only[(Ie)${${1#hero-}%%-*}]} )) && return 0
  (( ${only[(Ie)$file]} || ${only[(Ie)$name]} || ${only[(Ie)$group]} ))
}

# Every file and name the tables make, for checking the names asked for.
known=(iphone ipad hero)
for line in "${shots[@]}" "${touch_shots[@]}"; do
  words=(${(Q)${(z)line}})
  known+=("${words[1]}")
  for device in $(devices_of "${words[2]}"); do known+=("$(file_name "${words[1]}" "$device")"); done
done
if [[ ${only[1]:-} == --list ]]; then
  print -l -- ${(u)${known:#(iphone|ipad|hero)}} | grep -E '^(iphone|ipad|hero)-' | sort
  exit 0
fi
for name in "${only[@]}"; do
  if (( ! ${known[(Ie)$name]} )); then
    echo "No shot named $name (website/scripts/screenshots-ios.sh --list)." >&2
    exit 2
  fi
done

need_iphone=0 need_ipad=0
for line in "${shots[@]}" "${touch_shots[@]}"; do
  words=(${(Q)${(z)line}})
  for device in $(devices_of "${words[2]}"); do
    wanted "$(file_name "${words[1]}" "$device")" "${words[1]}" && { [[ $device == iphone ]] && need_iphone=1 || need_ipad=1 }
  done
done

if ! command -v cwebp >/dev/null; then
  echo "cwebp not found. Install it with: brew install webp" >&2
  exit 1
fi
if ! command -v avifenc >/dev/null; then
  echo "avifenc not found. Install it with: brew install libavif" >&2
  exit 1
fi

# The time on the status bar, and on the demo's clock (24-hour, HH:MM).
clock="09:41"
# A day with no holiday touches (--holiday-date), so the welcome scene looks
# as it does most of the year, with no December snow or Santa, whatever the
# month (WebsiteScreenshotTests' shots give the same day).
holiday="2026-05-12"
# The moon GIF in #vela holds the real Moon's phase that morning, rather than
# whichever frame was playing, so every shot of a run shows the same Moon
# (WebsiteScreenshotTests' shots too). VELA_MOON_DATE=2026-12-31 holds that
# day's Moon instead, to retake a few shots beside ones taken that day
# (--demo-moon-date).
moon=(--demo-moon-today ${VELA_MOON_DATE:+--demo-moon-date} ${VELA_MOON_DATE:-})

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

# status_bar <udid>: $clock in this Mac's time zone (the Simulator's), on
# the day the shots were set up, so the iPad's date stays the same; a full
# battery (not charging) and full bars. The iPad shows the date too, and
# gets its weekday right only just after an override of the time alone
# (with other flags, or once an app launches, it shows "Sat Dec 9"), so
# the time comes last, on its own, and again just before each iPad shot.
offset=$(date -j -f '%Y-%m-%d %H:%M' "2026-12-09 $clock" +%z)
status_time() {
  xcrun simctl status_bar "$1" override --time "2026-12-09T${clock}:00.000$offset"
}
status_bar() {
  xcrun simctl status_bar "$1" override \
    --batteryState discharging --batteryLevel 100 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --operatorName ''
  status_time "$1"
}
# full_screen <udid>: an iPad set to Full Screen Apps (Settings →
# Multitasking & Gestures) rather than Windowed Apps, a new Simulator's
# setting, where Vela runs in a window and iPadOS draws the corner that
# resizes it at the screen's bottom right, in every shot. Full screen, the
# app fills the screen with no corner and no window controls. SpringBoard
# reads it as it starts, so the iPad starts again.
full_screen() {
  xcrun simctl spawn "$1" defaults write com.apple.springboard SBMedusaMultitaskingEnabled -bool false
  xcrun simctl shutdown "$1"
  xcrun simctl boot "$1"
  xcrun simctl bootstatus "$1" -b >/dev/null
}
for udid in "${created[@]}"; do
  xcrun simctl bootstatus "$udid" -b >/dev/null
  # A new Simulator's keyboard shows a tip about sliding to type over its
  # keys the first time it comes up (message-format-editor): seen already.
  xcrun simctl spawn "$udid" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
  xcrun simctl spawn "$udid" defaults write com.apple.keyboard.preferences DidShowGestureKeyboardIntroduction -bool true
  [[ $udid == "$ipad" ]] && full_screen "$udid"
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

# upright <png>: a UI test's screenshot of a landscape iPad is stored
# portrait, with an EXIF orientation saying how to turn it; cwebp ignores
# that, so the pixels are turned instead.
upright() {
  local angle
  angle=$(python3 -I -c '
import struct, sys
data = open(sys.argv[1], "rb").read()
pos, exif = 8, b""
while pos < len(data):
    length, kind = struct.unpack(">I4s", data[pos:pos + 8])
    if kind == b"eXIf": exif = data[pos + 8:pos + 8 + length]
    pos += 12 + length
orientation = 1
if exif[:2] in (b"MM", b"II"):
    order = ">" if exif[:2] == b"MM" else "<"
    ifd = struct.unpack(order + "I", exif[4:8])[0]
    for i in range(struct.unpack(order + "H", exif[ifd:ifd + 2])[0]):
        entry = exif[ifd + 2 + 12 * i:ifd + 14 + 12 * i]
        if struct.unpack(order + "H", entry[:2])[0] == 0x0112:
            orientation = struct.unpack(order + "H", entry[8:10])[0]
print({3: 180, 6: 90, 8: 270}.get(orientation, 0))
' "$1")
  (( angle )) && sips -r "$angle" "$1" >/dev/null
  return 0
}

# large_copy <png> <name>: screenshots/large/ios/<name>.avif, the capture
# narrowed to 2560 pixels if it's wider, never widened, in full colour
# (4:4:4), as screenshots.sh's large copies are.
large_width=2560
large_copy() {
  local png=$1 name=$2
  local big="${png:r}-large.png" large="$out/../large/ios/$name.avif"
  cp "$png" "$big"
  local width=$(sips -g pixelWidth "$big" | awk '/pixelWidth/ { print $2 }')
  (( width > large_width )) && sips --resampleWidth "$large_width" "$big" >/dev/null
  mkdir -p "${large:h}"
  avifenc -q 60 -s 6 --yuv 444 -j 2 "$big" "$large" >/dev/null
  rm -f "$big"
}

# save <png> <name> <width>: scales a capture and encodes it as WebP, after
# keeping a large copy of an iPad's.
save() {
  local png=$1 name=$2 width=$3
  [[ $name == ipad-* ]] && large_copy "$png" "$name"
  sips --resampleWidth "$width" "$png" >/dev/null
  cwebp -quiet -q 82 -m 6 -sharp_yuv "$png" -o "$out/$name.webp"
  printf '%-36s %4d KB\n' "$name.webp" $(( ($(stat -f %z "$out/$name.webp") + 512) / 1024 ))
}

# look <udid> <theme>: the theme's name for --theme, and the Simulator's
# light or dark appearance to match it.
theme_name() {
  case $1 in
    night) print "Vela Night" ;;
    day) print "Vela Day" ;;
    *) print -r -- "$1" ;;
  esac
}
appearance() {
  xcrun simctl ui "$1" appearance "$([[ $2 == day ]] && echo light || echo dark)"
}

# shot <udid> <width> <name> <theme> [demo args…]: launches the demo (on
# #vela unless the arguments say otherwise) with its clock at the status
# bar's time, waits for it to settle and saves the screen.
shot() {
  local udid=$1 width=$2 name=$3 theme=$4
  shift 4
  appearance "$udid" "$theme"
  if ! xcrun simctl launch --terminate-running-process "$udid" "$bundle_id" \
      --demo --demo-clock "$clock" --holiday-date "$holiday" "${moon[@]}" --window-sizes off --theme "$(theme_name "$theme")" --preset modern "$@" >/dev/null ||
    ! sleep "$settle" ||
    ! { [[ $udid != "$ipad" ]] || { status_time "$udid" && sleep 1.5 } } ||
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
  appearance "$1" night
  xcrun simctl launch --terminate-running-process "$1" "$bundle_id" --demo --demo-clock "$clock" --holiday-date "$holiday" "${moon[@]}" \
    --window-sizes off --theme "Vela Night" --preset modern >/dev/null
  sleep $(( settle + 8 ))
}

# ui_tests <test> [shot…]: runs one of WebsiteScreenshotTests' tests on
# the Simulators the shots are for (both at once), asking testShots for
# those shots, then saves the screenshots they attach (a few takes of each
# shot, <name>-take1…) as $work/<name>-take<n>.png. Meanwhile the iPad's
# time is set again and again, for its weekday (see status_bar).
ui_tests() {
  local test=$1
  shift
  local result="$work/tests-$test.xcresult" destinations=() keeper=""
  if [[ $test == testShots ]]; then
    (( ${argv[(I)iphone-*]} )) && destinations+=(-destination "id=$iphone")
    (( ${argv[(I)ipad-*]} )) && destinations+=(-destination "id=$ipad")
  else
    destinations=(-destination "id=$ipad")
  fi
  if [[ -n $ipad ]]; then
    { while true; do status_time "$ipad" 2>/dev/null; sleep 2; done } &
    keeper=$!
    jobs_started+=($keeper)
  fi
  if ! TEST_RUNNER_VELA_WEBSITE_SCREENSHOTS=1 TEST_RUNNER_VELA_WEBSITE_SHOTS="$*" TEST_RUNNER_VELA_MOON_DATE="${VELA_MOON_DATE:-}" xcodebuild -project "$root/Vela.xcodeproj" -scheme Vela-iOS \
      -configuration Debug "${destinations[@]}" -derivedDataPath "$derived" \
      -resultBundlePath "$result" "-only-testing:Vela-iOSUITests/WebsiteScreenshotTests/$test" \
      test-without-building >"$work/tests-$test.log" 2>&1; then
    grep -E "error:|failed|Test Case .* (failed|skipped)" "$work/tests-$test.log" | head -30 >&2 || true
  fi
  if [[ -n $keeper ]]; then
    kill "$keeper" 2>/dev/null || true
    jobs_started=(${jobs_started:#$keeper})
  fi
  [[ -d $result ]] || return 0
  xcrun xcresulttool export attachments --path "$result" --output-path "$work/attachments-$test" >/dev/null 2>&1 &&
    [[ -f $work/attachments-$test/manifest.json ]] || return 0
  python3 -I -c '
import json, os, shutil, sys
folder, work = sys.argv[1:]
for test in json.load(open(os.path.join(folder, "manifest.json"))):
    for attachment in test["attachments"]:
        name = attachment["suggestedHumanReadableName"].rsplit("_", 2)[0]
        shutil.copy(os.path.join(folder, attachment["exportedFileName"]), os.path.join(work, name + ".png"))
' "$work/attachments-$test" "$work"
}

# test_shot <name> <width>: saves the first take of a shot a UI test took
# that doesn't show the Dynamic Island (or the first, if they all do); an
# iPad's first take, turned upright.
test_shot() {
  local name=$1 width=$2
  local takes=("$work/$name"-take<->.png(Nn)) take
  if (( ${#takes} )); then
    if [[ $name == ipad-* ]]; then
      take=${takes[1]}
      upright "$take"
    else
      for take in "${takes[@]}"; do island "$take" || break; done
      island "$take" && take=${takes[1]}
    fi
    save "$take" "$name" "$width"
  else
    echo "$name: WebsiteScreenshotTests took no screenshot (see above)" >&2
    echo "$name" >>"$work/failed"
  fi
}

# The iPad turns to landscape first, through a UI test, before the
# Simulators' shots start: one xcodebuild at a time.
if [[ -n $ipad ]]; then
  echo "Turning the iPad to landscape…"
  appearance "$ipad" night
  ui_tests testTurnIPadToLandscape
  orientation=$(xcrun simctl io "$ipad" enumerate 2>/dev/null | awk -F': ' '/UI Orientation/ { print $2; exit }')
  if [[ $orientation != Landscape* ]]; then
    echo "The iPad didn't turn to landscape (it's $orientation)." >&2
    exit 1
  fi
fi

# device_job <iphone|ipad> <udid> <width>: the device's shots from `shots`.
device_job() {
  local device=$1 udid=$2 width=$3 line words devices file started=0
  for line in "${shots[@]}"; do
    words=(${(Q)${(z)line}})
    devices=($(devices_of "${words[2]}"))
    (( ${devices[(Ie)$device]} )) || continue
    file=$(file_name "${words[1]}" "$device")
    wanted "$file" "${words[1]}" || continue
    (( started++ )) || warm_up "$udid"
    shot "$udid" "$width" "$file" "${words[3]}" "${(@)${(@)words[4,-1]}/#%THEMES/$root/website/scripts/screenshot-themes}"
  done
}

[[ -n $iphone ]] && { device_job iphone "$iphone" 1170 & jobs_started+=($!) }
[[ -n $ipad ]] && { device_job ipad "$ipad" 1640 & jobs_started+=($!) }
wait
jobs_started=()

# Then the shots that need a touch, on both Simulators at once.
touch_files=()
for line in "${touch_shots[@]}"; do
  words=(${(Q)${(z)line}})
  for device in $(devices_of "${words[2]}"); do
    file=$(file_name "${words[1]}" "$device")
    wanted "$file" "${words[1]}" && touch_files+=("$file")
  done
done
if (( ${#touch_files} )); then
  echo "Taking ${#touch_files} shots in WebsiteScreenshotTests…"
  ui_tests testShots "${touch_files[@]}"
  for file in "${touch_files[@]}"; do
    test_shot "$file" $([[ $file == ipad-* ]] && echo 1640 || echo 1170)
  done
fi

if [[ -s $work/failed ]]; then
  echo "Not made: $(tr '\n' ' ' <"$work/failed")" >&2
  exit 1
fi
