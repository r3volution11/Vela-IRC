#!/bin/zsh
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# Makes the Mac App Store's three app previews for Vela 2.0, from Vela
# Dev's demo, recorded inside the vela-27.0 macOS VM so nothing appears
# or takes the focus on your own Mac:
#
#   build/app-store/previews/mac/1.mp4   Make It Yours
#   build/app-store/previews/mac/2.mp4   Fast and Smart
#   build/app-store/previews/mac/3.mp4   Yours, Everywhere
#
# each with its poster frame beside it (1.png…, 1920×1080, no alpha).
# Apple's rules for them: 1920×1080, 15–30 seconds, 30 fps, H.264, only
# Vela's own window on screen, dissolves and fades only. They autoplay
# muted, so every shot has a caption, burned in on a band above the
# window in Vela Night's colors; each file has a silent stereo AAC track.
#
#   design/app-store/previews/previews-mac.sh               # build, record, compose
#   design/app-store/previews/previews-mac.sh --app build/DerivedData/Build/Products/Debug/Vela.app
#   design/app-store/previews/previews-mac.sh --record sunrise editor
#                                       # record only those takes again
#   design/app-store/previews/previews-mac.sh --compose     # compose from the takes
#                                       # already recorded, no VM
#   design/app-store/previews/previews-mac.sh --compose --sheets <folder>
#                                       # also a contact sheet per preview
#                                       # (a frame every 2 seconds)
#
# Options:
#   --app <Vela.app>   an existing Debug build of Vela Dev (default: build it)
#   --record <take…>   record only these takes (all of them by default;
#                      mac-takes.zsh list names them), then compose
#   --compose          only compose, from build/app-store/previews/mac/takes
#   --sheets <folder>  write mac-<n>-sheet.png contact sheets there too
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
# key, and the takes don't need one.
#
# Recordings are kept in build/app-store/previews/mac/takes (the window,
# cut a point in from its edges with its corners squared, at 1920×960 and
# 30 fps), so captions and cuts can change without recording again.
# Needs Tart, ffmpeg and the SF Pro font (falls back to the system font).
#
# Exit codes: 0 made; 1 a take or a preview failed; 2 bad options.
set -euo pipefail
setopt extended_glob
zmodload zsh/mathfunc

root="${0:A:h:h:h:h}"
here="${0:A:h}"
out_dir="${VELA_PREVIEW_OUT:-$root/build/app-store/previews/mac}"
takes_dir="$root/build/app-store/previews/mac/takes"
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
    if ! vmssh "mkdir -p /tmp/vela-previews && zsh $vm_dir/mac-takes.zsh $take /tmp/vela-previews/$take.mov"; then
      failed+=("$take"); continue
    fi
    local mov="$work/$take.mov"
    vmget "/tmp/vela-previews/$take.mov" "$mov" && vmget "/tmp/vela-previews/$take.mov.length" "$mov.length" &&
      vmget "/tmp/vela-previews/$take.mov.marks" "$mov.marks" || { failed+=("$take"); continue }
    normalize "$take" "$mov" || failed+=("$take")
  done
  (( ${#failed} == 0 )) || { echo "Not recorded: ${failed[*]}" >&2; exit 1 }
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
# ran on), nearly lossless, with its marks beside it.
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

# Each shot: take | start | end | caption. Start and end are seconds into
# the take, or a mark there ("fade", "palette+1.2"). A shot dissolves into
# the next over half a second; shots with the same caption are one shot
# cut together. Where a caption changes within a take, the two shots
# overlap by the dissolve, so only the caption dissolves.
preview_1=(
  "sunrise|fade-5.2|fade-0.9|Make Vela yours."
  "sunrise|fade-1.4|fade+2.8|Day and night themes, switched at sunrise and sunset."
  "themes|palette-0.5|palette+3.5|29 themes, previewed live."
  "layout-sidebar|0.3|2.2|Sidebar, tabs or just the conversation."
  "layout-tabs|0.3|2.2|Sidebar, tabs or just the conversation."
  "layout-focus|0.3|2.4|Sidebar, tabs or just the conversation."
  "editor|0.4|changed+1.7|Or make a theme of your own."
  "hc-night|0.3|3.1|High-contrast partners, at 7:1."
)
preview_2=(
  "goto|palette-0.5|swift+1.1|⌘K jumps to any channel."
  "commands|palette-0.3|focus+1.3|⇧⌘P runs any command."
  "reply|messages-0.3|sent+0.9|Reply without the mouse."
  "catchup|catchup-0.6|topic+1.0|Catch Me Up on what you missed."
  "recap|0.5|span+2.6|Recap any channel, over any span."
  "translate|messages-0.3|japanese+1.0|Translated under the original."
  "activity|activity-0.3|ergo+0.9|Every mention, one place."
  "find|sheet-0.3|typed+1.5|Find channels across IRC."
)
preview_3=(
  "sync|0.8|scroll+0.25|iCloud Sync, when you turn it on."
  "sync|scroll-0.25|settings+1.1|You choose what syncs."
  "access|bigger-0.4|nicks-0.45|Text as big as you like."
  "access|nicks-0.95|contrast-2.1|Nick colors for color blindness."
  "access|contrast-2.6|contrast+1.6|High contrast, at 7:1."
  "privacy|0.3|scroll+2.2|What's sent where, in plain words."
)
# The poster frame of each, in seconds into the preview: Vela Night in
# #vela; the Catch Me Up card, filled in; iCloud Sync on and up to date.
typeset -A poster=(1 1.5 2 12.9 3 4.6)

dissolve=${VELA_PREVIEW_CUT_SECONDS:-0.7}   # between shots with different captions
cut=${VELA_PREVIEW_CUT:-fadeblack}         # their ffmpeg xfade transition
same=0.35                           # between cuts of one shot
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

compose() {
  local n=$1
  local shots=("${(@P)${:-preview_$n}}")
  local inputs=() graph="" i=0 prev_caption="" total=0 offset x transition take start end caption d
  for shot in "${shots[@]}"; do
    IFS='|' read -r take start end caption <<<"$shot"
    [[ -f $takes_dir/$take.mp4 ]] || { echo "Preview $n: no take $take (record it first)" >&2; return 1 }
    start=$(when $take $start) && end=$(when $take $end) || return 1
    d=$(num "$end - $start")
    (( d > 0.5 )) || { echo "Preview $n: the $take shot is too short ($d s)" >&2; return 1 }
    printf '  %-14s %6.2f–%6.2f  %4.2f s  %s\n' $take $start $end $d "$caption"
    print -rn -- "$caption" >"$work/caption-$n-$i.txt"
    inputs+=(-ss $start -t $d -i "$takes_dir/$take.mp4")
    graph+="[${i}:v]fps=30,settb=AVTB,setpts=PTS-STARTPTS,format=yuv444p,"
    graph+="pad=1920:1080:0:$(( band + rule )):color=$band_color,"
    graph+="drawbox=x=0:y=${band}:w=1920:h=${rule}:color=${rule_color}:t=fill,"
    graph+="drawtext=fontfile=${font}:textfile=${work}/caption-${n}-${i}.txt:fontsize=50:fontcolor=${text_color}:x=64:y=($band-th)/2:y_align=font[s$i];"
    if (( i == 0 )); then
      total=$d
      graph+="[s0]null[x0];"
    else
      # A new caption: a dip to dark, so two screens and two captions
      # never show at once (Doug, Dec 12: too noisy). One caption's cuts
      # crossfade.
      x=$dissolve transition=$cut
      [[ $caption == $prev_caption ]] && x=$same transition=fade
      offset=$(num "$total - $x")
      graph+="[x$(( i - 1 ))][s$i]xfade=transition=${transition}:duration=${x}:offset=${offset}[x$i];"
      total=$(num "$total + $d - $x")
    fi
    prev_caption=$caption
    (( i += 1 ))
  done
  (( total >= 15 && total <= 30 )) || { printf 'Preview %s: %.2f s, outside 15–30 s\n' $n $total >&2; return 1 }
  graph+="[x$(( i - 1 ))]fade=t=out:st=$(num "$total - $fade_out"):d=${fade_out}:color=${band_color},format=yuv420p[v]"
  local file="$out_dir/$n.mp4"
  # Apple's numbers: H.264 at 10–12 Mbps, stereo AAC at 256 kbps. Both
  # constant, so a screen that holds still doesn't fall below them (and
  # silence encodes at 256 kbps too).
  ffmpeg -nostdin -y -loglevel error "${inputs[@]}" \
    -f lavfi -t $total -i "anullsrc=channel_layout=stereo:sample_rate=48000" \
    -filter_complex "$graph" -map '[v]' -map "${i}:a" \
    -c:v libx264 -preset slow -profile:v high -level:v 4.0 -pix_fmt yuv420p \
    -b:v 11M -minrate 11M -maxrate 11M -bufsize 11M -x264-params nal-hrd=cbr:force-cfr=1 -r 30 -g 30 \
    -color_primaries bt709 -color_trc bt709 -colorspace bt709 \
    "${audio[@]}" -ar 48000 -ac 2 -t $total -movflags +faststart "$file" || return 1
  ffmpeg -nostdin -y -loglevel error -ss ${poster[$n]} -i "$file" -frames:v 1 -pix_fmt rgb24 "$out_dir/$n.png"
  printf '%s.mp4  %5.2f s  %d shots  %4.1f MB   poster at %s s\n' $n $total $i \
    $(( $(stat -f %z "$file") / 1048576.0 )) ${poster[$n]}
  if [[ -n $sheets ]]; then
    mkdir -p "$sheets"
    ffmpeg -nostdin -y -loglevel error -i "$file" -vf \
      "select='isnan(prev_selected_t)+gte(t-prev_selected_t,1.99)',scale=640:-2,drawtext=fontfile=${font}:text='%{pts\:hms}':fontsize=22:fontcolor=white:box=1:boxcolor=black@0.6:x=8:y=h-th-8,tile=3x5:padding=6:margin=6:color=0x101010" \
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
