#!/bin/zsh
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Makes Vela's App Store screenshots: ten frames each for the Mac
# (2880 × 1800), iPhone (1320 × 2868) and iPad (2752 × 2064, landscape),
# each the real app in demo mode under a caption band, as PNGs with no
# alpha channel. The captions, themes and states are frames.mjs; the band
# is template.html.
#
#   design/app-store/screenshots/render.sh                 # capture and render everything
#   design/app-store/screenshots/render.sh mac             # one device (or iphone, ipad)
#   design/app-store/screenshots/render.sh --render-only   # render again from the last captures
#   design/app-store/screenshots/render.sh --app build/…/Vela.app mac
#                                                          # capture the Mac from an existing build
#
# Options:
#   --app <Vela.app>      The Mac app to capture (otherwise built, Release).
#   --render-only         Skip capturing: lay out and render from the
#                         captures already in build/app-store/captures.
#   --review <dir>        Where the contact sheets and band crops go
#                         (default build/app-store/screenshots/review).
#   -h, --help            This.
#
# What it does:
#   1. Measures every caption (render.mjs layout). Each device's bands are
#      as tall as its tallest caption needs, and the screen starts below.
#   2. Captures each frame's screen in demo mode, its clock at 9:41, in
#      Vela Night or Vela Day with the Modern preset:
#      - the Mac with scripts/demo-screenshot.sh, offscreen, never taking
#        the focus, its window sized so the screen under the band is
#        captured at its own resolution (2×), as the Mac App Store
#        edition; a Settings pane is drawn as its own window over the main
#        window (capture-mac.zsh);
#      - iPhone and iPad on Simulators of the run's own (iPhone 17 Pro Max,
#        whose screen is 1320 × 2868, and iPad Pro 13-inch in landscape),
#        with the status bar at 9:41, full bars and battery, and the
#        Simulator's appearance matching the theme; deleted when the run
#        ends, however it ends. Shots that need a touch go through
#        Vela-iOSUITests/WebsiteScreenshotTests (capture-ios.zsh).
#   3. Renders each frame in headless Chrome at its exact pixel size, and
#      fails any frame whose caption doesn't fit its band, runs over the
#      screen, isn't all in Inter or is under 3:1 (title) or 4.5:1 (line)
#      against its band, or whose capture would be scaled (render.mjs).
#
# Writes build/app-store/screenshots/{mac,iphone,ipad}/01.png … 10.png (the
# captures are in build/app-store/captures), and for review a contact
# sheet per device (contact-<device>.png), a 1:1 crop of each band
# (bands/<device>/NN.png) and report.json, with each caption's contrast.
#
# Needs Xcode with an iOS Simulator runtime, Google Chrome, Node 22 or
# later, and network access (the demo's images load from the web). Never
# opens Simulator.app and never takes the focus. A slow Mac may need more
# time for each iOS shot to settle: VELA_SHOT_SETTLE=20 (seconds; default
# 12). VELA_MOON_DATE=2026-12-31 holds #vela's Moon as it was that day, to
# retake a few frames beside ones taken then (--demo-moon-date). Exits 1
# if a capture or a frame failed, 2 for a usage error.
set -euo pipefail
zmodload zsh/parameter

self="${0:A}"
usage() { sed -n '5,/^set -euo/p' "$self" | sed '$d' | sed 's/^# \{0,1\}//'; }

here="${self:h}"
root="${here:h:h:h}"
cd "$root"

mac_app=""
render_only=0
review="$root/build/app-store/screenshots/review"
wanted=()
while (( $# )); do
  case $1 in
    -h|--help) usage; exit 0 ;;
    --app) [[ $# -ge 2 ]] || { echo "--app needs a path" >&2; exit 2 }; mac_app="${2:A}"; shift 2 ;;
    --render-only) render_only=1; shift ;;
    --review) [[ $# -ge 2 ]] || { echo "--review needs a folder" >&2; exit 2 }; review="${2:A}"; shift 2 ;;
    mac|iphone|ipad) wanted+=("$1"); shift ;;
    *) echo "Unknown option or device: $1 (see --help)" >&2; exit 2 ;;
  esac
done
(( ${#wanted} )) || wanted=(mac iphone ipad)

captures="$root/build/app-store/captures"
out="$root/build/app-store/screenshots"
mkdir -p "$captures" "$out" "$review"

command -v node >/dev/null || { echo "Node isn't installed." >&2; exit 1 }
[[ -x "${VELA_CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}" ]] ||
  { echo "Google Chrome isn't in /Applications (or set VELA_CHROME)." >&2; exit 1 }

step() { print -P "%F{magenta}==>%f %B$1%b" }

# The demo's clock and the iOS status bar's time.
clock="9:41"
# #vela's moon GIF holds the real Moon's phase on the demo's date
# (--demo-moon-today), or on VELA_MOON_DATE's day (--demo-moon-date).
moon=(--demo-moon-today ${VELA_MOON_DATE:+--demo-moon-date} ${VELA_MOON_DATE:-})

# theme_name <night|day>: the theme's name for --theme.
theme_name() { [[ $1 == day ]] && print "Vela Day" || print "Vela Night" }

# capture_list <device>: the device's captures (render.mjs captures).
capture_list() { node "$here/render.mjs" captures "$1" "$captures/layout.json" }

step "Measuring the captions"
node "$here/render.mjs" layout "$captures" "${wanted[@]}"

failed=0
if (( ! render_only )); then
  if (( ${wanted[(Ie)mac]} )); then
    source "$here/capture-mac.zsh"
    capture_mac || failed=1
  fi
  if (( ${wanted[(Ie)iphone]} || ${wanted[(Ie)ipad]} )); then
    source "$here/capture-ios.zsh"
    capture_ios ${wanted:#mac} || failed=1
  fi
fi

step "Rendering"
node "$here/render.mjs" render "$captures" "$out" "$review" "${wanted[@]}" || failed=1

step "Checking the files"
typeset -A sizes=(mac 2880x1800 iphone 1320x2868 ipad 2752x2064)
for device in "${wanted[@]}"; do
  for n in {01..10}; do
    file="$out/$device/$n.png"
    if [[ ! -f $file ]]; then
      echo "$device/$n.png: missing" >&2; failed=1; continue
    fi
    info=$(sips -g pixelWidth -g pixelHeight -g hasAlpha "$file")
    width=$(awk '/pixelWidth/ { print $2 }' <<<"$info")
    height=$(awk '/pixelHeight/ { print $2 }' <<<"$info")
    alpha=$(awk '/hasAlpha/ { print $2 }' <<<"$info")
    if [[ "${width}x${height}" != ${sizes[$device]} || $alpha != no ]]; then
      echo "$device/$n.png: ${width}×${height}, alpha $alpha (wanted ${sizes[$device]}, no alpha)" >&2
      failed=1
    fi
  done
  (( failed )) || echo "$device: 10 frames, ${sizes[$device]}, no alpha"
done
echo "Frames: $out/{${(j:,:)wanted}}"
echo "Review: $review"
exit $failed
