#!/bin/zsh
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Makes the Mac App Store's three app previews for Vela 2.5, from Vela
# Dev's demo, recorded inside the vela-27.0 macOS VM so nothing appears
# or takes the focus on your own Mac:
#
#   build/app-store/previews/mac/1.mp4   Make It Yours
#   build/app-store/previews/mac/2.mp4   Fast and Smart
#   build/app-store/previews/mac/3.mp4   Yours, Everywhere
#
# each with its poster frame beside it (1.png…, 1920×1080, no alpha).
# Apple's rules for them: 1920×1080, 15–30 seconds, 30 fps, H.264, only
# Vela's own window on screen, and no transition that suggests something
# the app doesn't do (so the wipes are diagonal or a clock's, never
# sideways). They autoplay muted, so every shot has a caption, on a band
# above the window in Vela Night's colors, laid over the shots so the
# transitions never touch it; each file has a silent stereo AAC track.
#
#   design/app-store/previews/previews-mac.sh               # build, record, compose
#   design/app-store/previews/previews-mac.sh --app build/DerivedData/Build/Products/Debug/Vela.app
#   design/app-store/previews/previews-mac.sh --record sunrise editor
#                                       # record only those takes again
#   design/app-store/previews/previews-mac.sh --compose     # compose from the takes
#                                       # already recorded, no VM
#   design/app-store/previews/previews-mac.sh --compose --sheets <folder>
#                                       # also a contact sheet per preview
#                                       # (a frame every half second, to
#                                       # judge the pace by)
#
# Options:
#   --app <Vela.app>   an existing Debug build of Vela Dev (default: build it)
#   --record <take…>   record only these takes (all of them by default;
#                      mac-takes.zsh list names them), then compose
#   --compose          only compose, from build/app-store/previews/mac/takes
#                      (or VELA_PREVIEW_TAKES; VELA_PREVIEW_OUT puts the
#                      previews somewhere else)
#   --sheets <folder>  write mac-<n>-sheet.png contact sheets there too
#
# Each recording goes through website/scripts/video-tools/cadence.zsh
# first, as the site's clips do: a choppy one isn't kept, and the script
# says so (VELA_PREVIEW_CADENCE=report prints the numbers and keeps it).
# Every take gives the gate the inputs it sent (--inputs), the same way:
# a still that a click or a key ended, answered at once, is the flow's
# pace and not the app freezing. VELA_PREVIEW_RAW=<folder> keeps each
# recording there as screencapture made it, with its .length, .marks,
# .inputs and .aligned, kept or not, for looking into a take frame by
# frame.
#   -h, --help         this text
#
# The takes (mac-takes.zsh) run in the VM (VELA_VIDEO_VM, vela-27.0 by
# default; see the Tart notes in CONTRIBUTING), which must be stopped, or
# already running with a 1440x900 display. A stopped VM gets that display,
# starts headless, and is stopped with its display put back when the
# script ends, however it ends. The recording settings that
# website/scripts/video-tools/mac-flows.zsh sets up (Reduce Motion off,
# the Dock hidden) are put back too, and the folder the script copies in
# (~/vela-previews: Vela Dev, vinput and the takes) is removed.
# Config/Secrets.xcconfig never goes into the VM: the build carries no GIF
# key, and the takes don't need one. VELA_MOON_DATE=YYYY-MM-DD goes in with
# each take, so #vela's Moon holds that day's phase (--demo-moon-date).
#
# Recordings are kept in build/app-store/previews/mac/takes (the window,
# cut a point in from its edges with its corners squared, at 1920×960 and
# 30 fps), so captions and cuts can change without recording again.
# Needs Tart, ffmpeg and Swift (for captions.swift).
#
# Exit codes: 0 made; 1 a take or a preview failed; 2 bad options.
set -euo pipefail
setopt extended_glob
zmodload zsh/mathfunc

root="${0:A:h:h:h:h}"
here="${0:A:h}"
out_dir="${VELA_PREVIEW_OUT:-$root/build/app-store/previews/mac}"
takes_dir="${VELA_PREVIEW_TAKES:-$root/build/app-store/previews/mac/takes}"
vm=${VELA_VIDEO_VM:-vela-27.0}
ssh_dir=$HOME/.tart/vela-ssh
display=1440x900
vm_dir='$HOME/vela-previews'

script="${0:A}"
usage() { sed -n '5,/^set -euo/p' "$script" | sed '$d; s/^# \{0,1\}//' }

app="" record_only=() compose_only=0 sheets=""
while (( $# )); do
  case $1 in
    -h|--help) usage; exit 0 ;;
    --app) app=${2:?--app needs a path}; shift 2 ;;
    --compose) compose_only=1; shift ;;
    --sheets) sheets=${2:?--sheets needs a folder}; shift 2 ;;
    --record)
      shift
      while (( $# )) && [[ $1 != -* ]]; do record_only+=("$1"); shift; done
      (( ${#record_only} )) || { echo "--record needs take names" >&2; exit 2 } ;;
    *) echo "Unknown option: $1 (see --help)" >&2; exit 2 ;;
  esac
done

for tool in ffmpeg ffprobe; do
  command -v $tool >/dev/null || { echo "$tool not found (brew install ffmpeg)" >&2; exit 1 }
done

all_takes=($(zsh "$here/mac-takes.zsh" list))
takes=("${record_only[@]:-${all_takes[@]}}")
for take in "${takes[@]}"; do
  (( ${all_takes[(Ie)$take]} )) || { echo "No take named $take. The takes: ${all_takes[*]}" >&2; exit 2 }
done

gate=()                             # cadence.zsh's options
[[ ${VELA_PREVIEW_CADENCE:-} == report ]] && gate=(--report)

work="$(mktemp -d -t vela-previews-mac)"
mkdir -p "$takes_dir"

# MARK: Recording, in the VM

ip="" started=0 old_display="" set_up=0
vmssh() {
  ssh -i "$ssh_dir/id_ed25519" -o UserKnownHostsFile="$ssh_dir/known_hosts" -o StrictHostKeyChecking=accept-new \
    -o BatchMode=yes -o ConnectTimeout=5 "admin@$ip" "$@"
}
vmget() {
  scp -q -i "$ssh_dir/id_ed25519" -o UserKnownHostsFile="$ssh_dir/known_hosts" -o BatchMode=yes "admin@$ip:$1" "$2"
}
cleanup() {
  if (( set_up )); then
    vmssh "zsh $vm_dir/mac-flows.zsh restore; rm -rf $vm_dir /tmp/vela-previews" >/dev/null 2>&1 || true
  fi
  if (( started )); then
    echo "Stopping $vm…"
    tart stop "$vm" >/dev/null 2>&1 || true
    [[ -n $old_display ]] && tart set "$vm" --display "$old_display" || true
  fi
  rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

record_takes() {
  [[ -f $ssh_dir/id_ed25519 ]] || { echo "No VM SSH key at $ssh_dir/id_ed25519" >&2; exit 1 }
  command -v tart >/dev/null || { echo "tart not found" >&2; exit 1 }
  if [[ -z $app ]]; then
    echo "Building Vela Dev (Debug)…"
    xcodebuild -project "$root/Vela.xcodeproj" -scheme Vela -configuration Debug \
      -destination 'platform=macOS' -derivedDataPath "$root/build/DerivedData" -quiet build \
      2>&1 | grep -vE "CoreSimulator|appintentsmetadataprocessor|warning:|^$" || true
    app="$root/build/DerivedData/Build/Products/Debug/Vela.app"
  fi
  app="${app:A}"
  [[ -x $app/Contents/MacOS/Vela ]] || { echo "No Vela app at $app" >&2; exit 1 }

  # The VM: started here with a 1440x900 display, or already running with one.
  local state current
  read -r state current < <(tart get "$vm" --format json | python3 -I -c '
import json, sys
vm = json.load(sys.stdin)
print(vm["State"], vm["Display"])')
  if [[ $state == running ]]; then
    [[ $current == $display* ]] || {
      echo "$vm is running with a $current display. Stop it (tart stop $vm) and run this again." >&2
      exit 1
    }
  else
    old_display=${current%pt}
    started=1
    tart set "$vm" --display $display
    echo "Starting $vm…"
    tart run "$vm" --no-graphics >"$work/tart.log" 2>&1 &!
  fi
  local i
  for i in {1..90}; do ip=$(tart ip "$vm" 2>/dev/null) && vmssh true 2>/dev/null && break; ip=""; sleep 2; done
  [[ -n $ip ]] || { echo "$vm didn't come up." >&2; exit 1 }
  # Logged in at the console, where screencapture can record.
  for i in {1..60}; do vmssh 'who | grep -q console && screencapture -x /tmp/vela-probe.png' 2>/dev/null && break; sleep 2; done

  echo "Copying Vela Dev and the tools into $vm…"
  set_up=1
  { tar -C "$root/website/scripts/video-tools" -cf - vinput.swift mac-flows.zsh; } |
    vmssh "mkdir -p $vm_dir && tar -xf - -C $vm_dir && cd $vm_dir && swiftc -O vinput.swift -o vinput"
  tar -C "$here" -cf - mac-takes.zsh | vmssh "tar -xf - -C $vm_dir"
  COPYFILE_DISABLE=1 tar -C "${app:h}" -cf - "${app:t}" |
    vmssh "rm -rf $vm_dir/app && mkdir -p $vm_dir/app && tar -xf - -C $vm_dir/app && mv \"$vm_dir/app/${app:t}\" \"$vm_dir/app/Vela Dev.app\""
  vmssh "zsh $vm_dir/mac-flows.zsh setup"

  local failed=()
  for take in "${takes[@]}"; do
    echo "Recording $take…"
    if ! vmssh "mkdir -p /tmp/vela-previews && VELA_MOON_DATE=${(qq)VELA_MOON_DATE:-} zsh $vm_dir/mac-takes.zsh $take /tmp/vela-previews/$take.mov"; then
      failed+=("$take"); continue
    fi
    local mov="$work/$take.mov"
    vmget "/tmp/vela-previews/$take.mov" "$mov" && vmget "/tmp/vela-previews/$take.mov.length" "$mov.length" &&
      vmget "/tmp/vela-previews/$take.mov.marks" "$mov.marks" &&
      vmget "/tmp/vela-previews/$take.mov.inputs" "$mov.inputs" || { failed+=("$take"); continue }
    # The site's gate (website/scripts/video-tools/cadence.zsh): a take
    # that came out choppy, frames missed in steady motion or a freeze
    # and then a jump, isn't kept. VELA_PREVIEW_CADENCE=report prints the
    # numbers and keeps it anyway. Each take's inputs go with it, on the
    # recording's clock; a take whose jumps can't be found is judged
    # without them, so every freeze in it counts. Only the flow is judged,
    # up to its .length, not the pointer's jumps after it.
    local inputs=(--to "$(<"$mov.length")")
    if align_inputs "$mov"; then inputs+=(--inputs "$mov.aligned")
    else echo "$take: the pointer's jumps aren't in the recording; judged without its inputs" >&2; fi
    if [[ -n ${VELA_PREVIEW_RAW:-} ]]; then
      mkdir -p "$VELA_PREVIEW_RAW" && cp "$mov" "$mov".{length,marks,inputs} "$VELA_PREVIEW_RAW/"
      [[ -s $mov.aligned ]] && cp "$mov.aligned" "$VELA_PREVIEW_RAW/"
    fi
    if ! zsh "$root/website/scripts/video-tools/cadence.zsh" "${gate[@]}" "${inputs[@]}" "$mov"; then
      echo "$take: too choppy to use; record it again when the Mac is quieter" >&2
      failed+=("$take"); continue
    fi
    normalize "$take" "$mov" || failed+=("$take")
  done
  (( ${#failed} == 0 )) || { echo "Not recorded: ${failed[*]}" >&2; exit 1 }
}

# align_inputs <recording>: <recording>.aligned, its inputs on the
# recording's own clock. mac-takes.zsh counts them from when it started
# screencapture, whose first frame comes about a tenth of a second later,
# different in each take, and ends each take with three jumps of the
# pointer in the frame ("<seconds> sync <x> <y>"). Each jump shows on the
# first frame after it, in a patch around where it lands, that differs
# from the frame before; the lag is the longest of the three, the one that
# shows soonest after it's sent (the others waited part of a 60 Hz tick
# for the recorder's next frame). Fails, writing nothing, unless at least
# two are found, with lags under a quarter of a second.
align_inputs() {
  local mov=$1 pw ph px lag
  [[ -s $mov.inputs ]] || return 1
  IFS=x read -r pw ph < <(ffprobe -v error -select_streams v -show_entries stream=width,height -of csv=p=0:s=x "$mov")
  px=$(( pw / 1280 ))                  # pixels a point, as normalize takes it
  # The patch: from 10 points above and left of the jumps to 30 below and
  # right of them, where the arrow is drawn.
  local box
  box=($(awk '$2 == "sync" { if (!n++ || $3 < x0) x0 = $3; if ($3 > x1) x1 = $3; if (n == 1 || $4 < y0) y0 = $4; if ($4 > y1) y1 = $4 }
    END { if (n) print x0 - 10, y0 - 10, x1 - x0 + 40, y1 - y0 + 40 }' "$mov.inputs"))
  (( $#box == 4 )) || return 1
  lag=$(ffmpeg -nostdin -loglevel fatal -fflags +igndts -i "$mov" -an -fps_mode passthrough \
      -vf "crop=$(( box[3] * px )):$(( box[4] * px )):$(( box[1] * px )):$(( box[2] * px )),format=gray,tblend=all_mode=difference,signalstats,metadata=print:key=lavfi.signalstats.YMAX:file=-" \
      -f null - | awk -v inputs="$mov.inputs" '
    BEGIN { while ((getline line < inputs) > 0) { split(line, a, " "); if (a[2] == "sync") jump[++jumps] = a[1] + 0 } }
    /pts_time:/ { split($0, a, "pts_time:"); t = a[2] + 0 }
    /YMAX=/ {
      split($0, b, "="); if (b[2] + 0 < 64) next    # the arrow, drawn over the window, differs by far more
      for (k = 1; k <= jumps; k++)
        if (!(k in seen) && t >= jump[k] - 0.25 && t <= jump[k] + 0.02) { seen[k] = jump[k] - t; found++ }
    }
    END {
      best = -1
      for (k in seen) if (seen[k] > best) best = seen[k]
      if (found >= 2 && best > 0 && best < 0.25) printf "%.3f\n", best
    }')
  [[ -n $lag ]] || return 1
  awk -v lag=$lag '{ printf "%.3f %s\n", $1 - lag, $2 }' "$mov.inputs" >"$mov.aligned"
}

# MARK: Takes, made steady

# The window's rounded corners, squared: in a small square at each corner,
# what's outside a circle a little inside the window's curve takes the
# color of the first column past the square on its row (the sidebar's,
# the title bar's). Cheap, since only the four squares are worked on.
radius=22                           # at 1920×960 (the window's 13 points, and a little)
corner_filters() {
  local w=$1 h=$2 r=$radius s=$(( radius + 2 ))
  local x2=$(( w - s )) y2=$(( h - s ))
  # Each square's circle center, in the square: r from both frame edges.
  local tl="gt(hypot($r-X,$r-Y),$(( r - 2 )))" tr="gt(hypot(X-2,$r-Y),$(( r - 2 )))"
  local bl="gt(hypot($r-X,Y-2),$(( r - 2 )))" br="gt(hypot(X-2,Y-2),$(( r - 2 )))"
  geq() { print -rn -- "geq=r='if($1,r($2,Y),r(X,Y))':g='if($1,g($2,Y),g(X,Y))':b='if($1,b($2,Y),b(X,Y))'" }
  print -rn -- "format=gbrp,split=5[m][a][b][c][d];" \
"[a]crop=$s:$s:0:0,$(geq $tl $(( s - 1 )))[ta];" \
"[b]crop=$s:$s:$x2:0,$(geq $tr 0)[tb];" \
"[c]crop=$s:$s:0:$y2,$(geq $bl $(( s - 1 )))[tc];" \
"[d]crop=$s:$s:$x2:$y2,$(geq $br 0)[td];" \
"[m][ta]overlay=0:0[m1];[m1][tb]overlay=$x2:0[m2];[m2][tc]overlay=0:${y2}[m3];[m3][td]overlay=$x2:$y2" | tr -d ' '
}

# normalize <take> <recording>: takes/<take>.mp4, the window a point in
# from its edges, 1920×960 at a steady 30 fps (a recording has frames only
# where the screen changed: its still end is held for as long as the take
# ran on), nearly lossless, with its marks and inputs beside it.
normalize() {
  local take=$1 mov=$2
  local pw ph recorded length pad=""
  IFS=x read -r pw ph < <(ffprobe -v error -select_streams v -show_entries stream=width,height -of csv=p=0:s=x "$mov")
  recorded=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$mov")
  length=$(<"$mov.length")
  (( length > recorded + 0.05 )) && pad="tpad=stop_mode=clone:stop_duration=$(( length - recorded )),"
  local inset=$(( pw / 1280 ))        # a point, in pixels
  ffmpeg -nostdin -y -loglevel error -i "$mov" -filter_complex \
    "[0:v]${pad}fps=30,crop=$(( pw - 2 * inset )):$(( ph - 2 * inset )):$inset:$inset,scale=1920:960:flags=lanczos,$(corner_filters 1920 960),format=yuv444p,setsar=1[v]" \
    -map '[v]' -c:v libx264 -preset veryfast -crf 6 -pix_fmt yuv444p -an "$takes_dir/$take.mp4" || return 1
  cp "$mov.marks" "$takes_dir/$take.marks"
  if [[ -s $mov.aligned ]]; then cp "$mov.aligned" "$takes_dir/$take.inputs"; else rm -f "$takes_dir/$take.inputs"; fi
  # The sunrise's switch: the first frame noticeably brighter than the
  # first, as Vela Day fades in.
  if [[ $take == sunrise ]]; then
    local fade
    fade=$(ffmpeg -nostdin -loglevel error -i "$takes_dir/$take.mp4" -vf "signalstats,metadata=print:key=lavfi.signalstats.YAVG:file=-" -f null - |
      awk '/pts_time/ { split($0, a, "pts_time:"); t = a[2] + 0 } /YAVG/ { split($0, b, "="); y = b[2] + 0; if (first == "") first = y; if (y > first + 4) { print t; exit } }')
    [[ -n $fade ]] || { echo "sunrise: no switch to Vela Day in the recording" >&2; return 1 }
    print "fade $fade" >>"$takes_dir/$take.marks"
  fi
  printf '%-16s %5.1f s\n' "$take" "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$takes_dir/$take.mp4")"
}

# MARK: The previews

# Each shot: take | start | end | transition | caption. Start and end are
# seconds into the take, or a mark there ("fade", "palette+1.2"), each
# taken to the nearest frame. The transition is how the shot comes in from
# the one before (- for the first), chosen by what happens across the cut
# (Doug, Dec 12: a wipe for character where the subject changes, a
# dissolve where that makes more sense, never a dip to black):
#
#   cut    the same take carries on from the frame where the shot before
#          ended, and only the caption changes: no transition, nothing
#          overlaps, so time never runs back
#   fade   a straight dissolve, never through black: the same scene in
#          another state (a layout, the same conversation)
#   wipe   a diagonal wipe from the top left: on to another feature
#   clock  a clock's hand sweeping clockwise from 12: where time is the
#          subject (one or two in all nine previews)
#
# Any transition but a cut overlaps the two shots by its length. The pace
# is a first-time viewer's (Doug, Dec 12: "enough time for people to see
# what needs to be done"; mac-takes.zsh acts at that pace): a shot starts
# on a still screen, its transition in finished 0.8–1.0 s before anything
# moves (a take holds still for its first 1.6 s, so a shot starts near
# the take's start, or later where the first thing to move is the pointer
# coming in from below the window); and it ends once its last result has
# held 1.2–1.6 s, plus its transition out, which only ever starts on a
# settled screen. A caption that changes at a cut does
# so after the result before it has held, a beat before the next action.
# Apple's limit is 30 seconds, so where the pace didn't fit, moments
# were merged into one take (⌘K, ⇧⌘P and Catch Me Up; the theme picker
# and the high-contrast partners) or dropped (Reply without the mouse,
# Find channels across IRC, the third preview's high contrast, which
# the first shows, and for 2.5's tiles, the opening still, the sunrise
# and the layouts), not hurried.
#
# The band and the captions are a layer of their own over the screens,
# so a wipe never cuts through a caption and a dissolve never shows two
# bands: a caption crossfades into the next over a quarter second, at
# its transition's middle (or at a cut).
preview_1=(
  # Tiles first, 2.5's headline: ⌘D, ⇧⌘D, ⌘1 and ⇧⌘D again, each new
  # tile's conversation typed in, to a grid of four, held.
  "tiles|0.7|grid+2.0|-|Tiles: up to six conversations in one window."
  # Wipe: from the tiles to picking any theme, another feature. One take:
  # the caption changes just before the last arrow lands on Vela Night
  # High Contrast, so no transition.
  "themes|0.15|contrast-0.35|wipe|29 themes, previewed live."
  "themes|contrast-0.35|contrast+2.3|cut|High-contrast partners, at 7:1."
  # Wipe: on to the theme editor, the end.
  "editor|0.4|changed+2.2|wipe|Or make a theme of your own."
)
# (For 2.5's tiles, 2.0's opening ("Make Vela yours."), the switch at
# sunrise ("Day and night themes, switched at sunrise and sunset.") and
# the layouts ("Sidebar, tabs or just the conversation.") gave way: at a
# pace people can follow, they ran past 30 s. The iPhone's and iPad's
# previews still show the switch at sunset, and the tiles are the layout
# now. The takes are still here: sunrise, layout-sidebar, -tabs, -focus.)
preview_2=(
  # One take: ⌘K to #swift, ⇧⌘P to its layout, then Catch Me Up there;
  # each caption changes once the step before has held, so no transition.
  "palette|0.7|swift+1.05|-|⌘K jumps to any channel."
  "palette|swift+1.05|focus+1.5|cut|⇧⌘P runs any command."
  "palette|focus+1.5|catchup+3.4|cut|Catch Me Up on what you missed."
  # Clock: how far back Recap goes, time as the subject.
  "recap|0.5|span+3.5|clock|Recap any channel, over any span."
  # Wipe: on to translation, in #vela-offtopic.
  "translate|0.0|german+2.4|wipe|Translated under the original."
  # Wipe: on to Activity, from #vela.
  "activity|0.1|activity+2.6|wipe|Every mention, one place."
)
preview_3=(
  # One take: sync on, then what syncs; the caption changes before it
  # scrolls to the switches, so no transition.
  "sync|1.0|what-0.5|-|iCloud Sync, when you turn it on."
  "sync|what-0.5|files+2.4|cut|You choose what syncs."
  # Wipe: from iCloud Sync to Accessibility.
  "access|0.0|biggest+1.2|wipe|Text as big as you like."
  # One take: the caption changes just before the setting does.
  "access|biggest+1.2|nicks+2.2|cut|Nick colors for color blindness."
  # Wipe: on to AI Privacy.
  "privacy|0.95|scroll+3.45|wipe|What's sent where, in plain words."
)
# The poster frame of each, a take and a moment in it (seconds, or a
# mark): the grid of four tiles; the Catch Me Up card, filled in; iCloud
# Sync on and up to date.
typeset -A poster=(1 tiles@grid+1.0 2 palette@catchup+2.0 3 sync@what-1.0)

typeset -A seconds=(cut 0 fade 0.5 wipe 0.7 clock 0.8)   # each transition's length
caption_fade=0.25                   # a caption's crossfade into the next
fade_out=0.6                        # the end, to the band's color
band=116 rule=4                     # the caption band and its accent rule
# Vela Night (Packages/VelaKit/Sources/VelaTheme/BuiltInThemes/vela-night.json):
band_color=0x1B1F2B                 # window.border, darker than any surface
rule_color=0x1AC3FF                 # accent
text_color=0xEEFFFF                 # sidebar.activeForeground: 15.9:1 on the band
font=/Library/Fonts/SF-Pro-Display-Semibold.otf
[[ -f $font ]] || font=/System/Library/Fonts/SFNS.ttf
# The silent track: AudioToolbox's AAC at a constant 256 kbps, or
# ffmpeg's own where it's missing.
audio=(-c:a aac -b:a 256k)
ffmpeg -hide_banner -encoders 2>/dev/null | grep -q ' aac_at ' && audio=(-c:a aac_at -aac_at_mode cbr -b:a 256k)

# num <expression>: its value, to the millisecond, as ffmpeg takes it.
num() { printf '%.3f' $(( $1 )) }

# when <take> <time or mark±seconds>: seconds into the take.
when() {
  local take=$1 spec=$2 name offset=0 t
  if [[ $spec == <->(|.<->) ]]; then num $spec; return; fi
  if [[ $spec == (#b)([a-z]##)([-+][0-9.]##) ]]; then name=$match[1] offset=$match[2]; else name=$spec; fi
  t=$(awk -v n="$name" '$1 == n { print $2; exit }' "$takes_dir/$take.marks")
  [[ -n $t ]] || { echo "$take has no mark \"$name\"" >&2; return 1 }
  num "$t + $offset"
}

# wipe_expression <wipe|clock> <seconds>: xfade's custom expression, as
# compose.py makes it (keep the two in step). P runs from 1 to 0; q, 0 to
# 1, reaches 1 on the last frame. The edge is soft over a hundredth of the
# frame's width plus height, crisp like a film's wipe (xfade's diagbr and
# radial blend over a quarter of the frame). No st() or ld(): xfade works
# on slices of a frame at once, and they'd share those.
wipe_expression() {
  local kind=$1 frames=$(( int(rint($2 * 30)) )) k soft
  k=$(printf '%.6f' $(( frames / (frames - 1.0) )))
  if [[ $kind == wipe ]]; then
    soft=$(printf '%.6f' $(( 0.01 * sqrt(2.0) )))
    print -rn -- "A+(B-A)*clip(((1-P)*$k*$(printf '%.6f' $(( 1 + soft )))-(X+Y)/(W+H))/$soft,0,1)"
  else
    print -rn -- "A+(B-A)*clip(((1-P)*$k*1.045-mod(atan2(X-W/2,H/2-Y)/(2*PI)+1,1))*2*PI*max(hypot(X-W/2,H/2-Y),0.04*(W+H))/(0.01*(W+H)),0,1)"
  fi
}

compose() {
  local n=$1
  local shots=("${(@P)${:-preview_$n}}")
  local inputs=() graph="" i=0 total=0 take start end kind caption first last frames length offset seek
  local prev_take="" prev_last=-1 log=()
  local -a starts=() changes=() captions=() names=() firsts=() lasts=()
  for shot in "${shots[@]}"; do
    IFS='|' read -r take start end kind caption <<<"$shot"
    [[ -f $takes_dir/$take.mp4 ]] || { echo "Preview $n: no take $take in $takes_dir (record it first)" >&2; return 1 }
    start=$(when $take $start) && end=$(when $take $end) || return 1
    first=$(( int(rint(start * 30)) )) last=$(( int(rint(end * 30)) )) frames=$(( last - first ))
    if (( i == 0 )); then
      [[ $kind == - ]] || { echo "Preview $n: the first shot comes from nothing; its transition is -" >&2; return 1 }
      length=0
    else
      (( ${+seconds[$kind]} )) || { echo "Preview $n: $take: no transition \"$kind\" (cut, fade, wipe or clock)" >&2; return 1 }
      length=${seconds[$kind]}
    fi
    (( frames > 15 && frames > 2 * length * 30 )) || { echo "Preview $n: the $take shot is too short ($(num "$frames / 30.0") s)" >&2; return 1 }
    if [[ $kind == cut && $take == $prev_take ]] && (( first != prev_last )); then
      echo "Preview $n: a cut within $take carries on where the shot before ended, at $(num "$prev_last / 30.0") s" >&2
      return 1
    fi
    # From that frame on: a seek to half a frame before it, so the first
    # frame decoded is that one.
    seek=0; (( first > 0 )) && seek=$(printf '%.6f' $(( (first - 0.5) / 30.0 )))
    inputs+=(-ss $seek -i "$takes_dir/$take.mp4")
    graph+="[${i}:v]trim=end_frame=${frames},setpts=PTS-STARTPTS,fps=30,settb=AVTB,format=yuv444p,setsar=1[s$i];"
    if (( i == 0 )); then
      total=$(num "$frames / 30.0")
      graph+="[s0]null[x0];"
      starts+=(0) changes+=(0)
    else
      offset=$(num "$total - $length")
      starts+=($offset) changes+=($(num "$offset + $length / 2"))
      case $kind in
        cut) graph+="[x$(( i - 1 ))][s$i]concat=n=2:v=1:a=0[x$i];" ;;
        fade) graph+="[x$(( i - 1 ))][s$i]xfade=transition=fade:duration=${length}:offset=${offset}[x$i];" ;;
        *) graph+="[x$(( i - 1 ))][s$i]xfade=transition=custom:expr='$(wipe_expression $kind $length)':duration=${length}:offset=${offset}[x$i];" ;;
      esac
      total=$(num "$offset + $frames / 30.0")
    fi
    log+=("$(printf '  %6.2f  %-5s  %-14s %6.2f–%6.2f  %5.2f s  %s' ${starts[-1]} "${kind/-/}" $take \
      $(( first / 30.0 )) $(( last / 30.0 )) $(( frames / 30.0 )) "$caption")")
    captions+=("$caption") names+=($take) firsts+=($first) lasts+=($last)
    prev_take=$take prev_last=$last
    (( i += 1 ))
  done
  (( total >= 15 && total <= 30 )) || { printf 'Preview %s: %.2f s, outside 15–30 s\n' $n $total >&2; print -l $log >&2; return 1 }

  # The band and its rule over the screens, then the captions: one for
  # each run of shots that share it, crossfading into the next at the
  # middle of the transition between them.
  graph+="[x$(( i - 1 ))]pad=1920:1080:0:$(( band + rule )):color=$band_color,"
  graph+="drawbox=x=0:y=${band}:w=1920:h=${rule}:color=${rule_color}:t=fill[base0];"
  local -a seg_text=() seg_from=() seg_to=()
  local j
  for (( j = 1; j <= i; j++ )); do
    [[ ${#seg_text} -gt 0 && ${seg_text[-1]} == ${captions[j]} ]] && continue
    (( ${#seg_to} )) && seg_to[-1]=${changes[j]}
    seg_text+=("${captions[j]}") seg_from+=(${changes[j]}) seg_to+=($total)
  done
  # Each caption a PNG of the band's size, drawn by captions.swift (as the
  # iPhone's and iPad's are) in Inter SemiBold, left-aligned 64 pixels
  # in and centered in the band: Homebrew's ffmpeg has no drawtext. It
  # stops at a caption that needs more than one line.
  local spec="$work/captions-$n.json" png
  python3 -I - "$spec" "$work/caption-$n" "$band" "$text_color" "${seg_text[@]}" <<'PY' || return 1
import json, sys
spec, prefix, band, text, *captions = sys.argv[1:]
screen = {"x": 0, "y": 0, "width": 1, "height": 1, "radius": 0, "flushBottom": False}
layers = [{"out": f"{prefix}-{index}.png", "layer": "caption", "width": 1920, "height": int(band),
           "caption": caption, "fontSize": 50, "lineSpacing": 0, "paddingX": 64, "band": int(band),
           "background": "#000000", "text": "#" + text[2:], "edge": "#000000", "edgeWidth": 0,
           "screen": screen} for index, caption in enumerate(captions, 1)]
json.dump(layers, open(spec, "w"))
PY
  swift "$here/captions.swift" "$spec" >/dev/null || { echo "Preview $n: a caption doesn't fit its band" >&2; return 1 }
  local half=$(num "$caption_fade / 2") fades shown_from shown_to captions_in=()
  for (( j = 1; j <= ${#seg_text}; j++ )); do
    captions_in+=(-loop 1 -framerate 30 -t $total -i "$work/caption-$n-$j.png")
    fades="" shown_from=0 shown_to=$total
    if (( j > 1 )); then
      shown_from=$(num "${seg_from[j]} - $half")
      fades+=",fade=t=in:st=${shown_from}:d=${caption_fade}:alpha=1"
    fi
    if (( j < ${#seg_text} )); then
      shown_to=$(num "${seg_to[j]} + $half")
      fades+=",fade=t=out:st=$(num "${seg_to[j]} - $half"):d=${caption_fade}:alpha=1"
    fi
    graph+="[$(( i + j )):v]format=rgba${fades}[c$j];"
    graph+="[base$(( j - 1 ))][c$j]overlay=0:0:shortest=1:enable='between(t,$shown_from,$shown_to)'[base$j];"
  done
  graph+="[base${#seg_text}]fade=t=out:st=$(num "$total - $fade_out"):d=${fade_out}:color=${band_color},format=yuv420p[v]"

  local file="$out_dir/$n.mp4"
  # Apple's numbers: H.264 at 10–12 Mbps, stereo AAC at 256 kbps. Both
  # constant, so a screen that holds still doesn't fall below them (and
  # silence encodes at 256 kbps too).
  ffmpeg -nostdin -y -loglevel error "${inputs[@]}" \
    -f lavfi -t $total -i "anullsrc=channel_layout=stereo:sample_rate=48000" "${captions_in[@]}" \
    -filter_complex "$graph" -map '[v]' -map "${i}:a" \
    -c:v libx264 -preset slow -profile:v high -level:v 4.0 -pix_fmt yuv420p \
    -b:v 11M -minrate 11M -maxrate 11M -bufsize 11M -x264-params nal-hrd=cbr:force-cfr=1 -r 30 -g 30 \
    -color_primaries bt709 -color_trc bt709 -colorspace bt709 \
    "${audio[@]}" -ar 48000 -ac 2 -t $total -movflags +faststart "$file" || return 1

  # The poster frame: the first shot of its take that has that moment.
  local poster_take=${poster[$n]%@*} poster_at at=""
  poster_at=$(when $poster_take ${poster[$n]#*@}) || return 1
  for (( j = 1; j <= i; j++ )); do
    if [[ ${names[j]} == $poster_take ]] && (( poster_at * 30 >= firsts[j] && poster_at * 30 < lasts[j] )); then
      at=$(num "${starts[j]} + $poster_at - ${firsts[j]} / 30.0"); break
    fi
  done
  [[ -n $at ]] || { echo "Preview $n: the poster, $poster_take at $poster_at s, isn't in any shot" >&2; return 1 }
  ffmpeg -nostdin -y -loglevel error -ss $at -i "$file" -frames:v 1 -pix_fmt rgb24 "$out_dir/$n.png"
  printf '%s.mp4  %5.2f s  %d shots  %4.1f MB   poster at %s s\n' $n $total $i \
    $(( $(stat -f %z "$file") / 1048576.0 )) $at
  print -l $log
  if [[ -n $sheets ]]; then
    mkdir -p "$sheets"
    local rows=$(( (int(total * 2) + 1 + 5) / 6 )) label=""
    # Each frame's time on it, where ffmpeg has drawtext (Homebrew's
    # hasn't): otherwise they're half a second apart, in reading order.
    ffmpeg -hide_banner -filters 2>/dev/null | grep -q ' drawtext ' &&
      label="drawtext=fontfile=${font}:text='%{pts\:hms}':fontsize=20:fontcolor=white:box=1:boxcolor=black@0.6:x=8:y=h-th-8,"
    ffmpeg -nostdin -y -loglevel error -i "$file" -vf \
      "select='not(mod(n\,15))',scale=400:-2,${label}tile=6x${rows}:padding=6:margin=6:color=0x101010" \
      -frames:v 1 -fps_mode vfr "$sheets/mac-$n-sheet.png"
  fi
}

if (( ! compose_only )); then
  record_takes
fi
mkdir -p "$out_dir"
echo "Composing…"
failed=()
for n in 1 2 3; do echo "Preview $n:"; compose $n || failed+=("$n"); done
(( ${#failed} == 0 )) || { echo "Not made: ${failed[*]}" >&2; exit 1 }
