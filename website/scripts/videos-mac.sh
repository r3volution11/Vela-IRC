#!/bin/zsh
# Records the Mac's short looping videos on velairc.app
# (website/public/videos/mac-<flow>.mp4, and a .webp poster for each) from
# Vela Dev's demo mode, inside the vela-27.0 macOS VM, so nothing appears
# or takes the focus on your own Mac. The iPhone's and iPad's are videos.sh.
#
#   website/scripts/videos-mac.sh                      # build Vela Dev, then record all seventeen
#   website/scripts/videos-mac.sh recap themes         # only those flows
#   website/scripts/videos-mac.sh --app build/DerivedData/Build/Products/Debug/Vela.app discover
#                                                      # an existing Debug build
#
# The flows: quick-connect, discover, navigation, tabs, image-viewer,
# catch-up, recap, command-palette, themes, activity, What's New's for
# 2.5, tiles, find-in-conversation and search-or-commands, 2.6's,
# custom-formats and narrow-window, and 2.7's window-sizes (the home
# page's and the Window Sizes guide's too) and nick-width (each is a
# function in video-tools/mac-flows.zsh, which runs in the VM). Only when named, and
# with VELA_VIDEOS_DIR somewhere else: size-commit-live,
# size-commit-live-pause and size-commit-members, the window sizes'
# review takes, and demo-rail-narrow, demo mode's own clip (copy its
# mac-demo-rail-narrow.mp4 to VelaUI's Resources/DemoMedia/rail-narrow.mp4).
# 2.5's, 2.6's and 2.7's show the input: Vela Dev's marks at the pointer
# and its caption of the keys (--show-touches), with macOS's inline
# predictions off for that launch.
#
# The VM (VELA_VIDEO_VM, vela-27.0 by default; see the Tart notes in
# CONTRIBUTING) must be stopped, or already running with a 1440x900
# display. A stopped VM gets that display and at least 10 CPUs
# (VELA_VIDEO_VM_CPUS), so the recordings don't drop frames, starts
# headless, and is stopped with its display and CPUs put back when the
# script ends, however it ends. Inside
# it, video-tools/vinput (a Swift tool compiled there) moves the pointer
# and types like a person, and screencapture records the Vela window at 2x.
# The VM's settings that change for recording (Reduce Motion and Reduce
# Transparency off, the Dock hidden, overlay scroll bars, no focus rings)
# are put back at the end. Config/Secrets.xcconfig never goes into the
# VM: the build carries no GIF key, and the flows don't need one.
#
# A take that screencapture cut short (it stopped before the flow ended:
# it's no longer running when the flow ends, or the recording is more
# than a second shorter than the flow) is recorded again, up to three
# takes in all (VELA_VIDEO_TAKES), never padded out to its length; after
# that the flow isn't made. Each recording is cut to its window (a point
# in from the edges, with the corners squared), scaled to 1280 pixels wide
# (Recap's window: 1170) and encoded by video-encode.zsh, H.264 with no
# audio, its end faded back to its first frame so it loops. First it goes
# through video-tools/cadence.zsh: a recording that came out choppy
# (frames missed in steady motion, or a freeze and then a jump) isn't made
# into a clip, and the script says so; VELA_VIDEO_CADENCE=report prints
# the numbers and encodes it anyway.
# VELA_VIDEO_WORK=<folder> keeps the raw recordings. Needs Tart, ffmpeg and cwebp, and the VM's SSH
# key in ~/.tart/vela-ssh; not the network in the VM (the demo's media is
# bundled with the app, DemoMedia.swift).
set -euo pipefail
zmodload zsh/parameter
zmodload zsh/mathfunc

root="${0:A:h:h:h}"
tools="$root/website/scripts/video-tools"
# VELA_VIDEOS_DIR=<folder>: the clips go there instead (a trial's, kept out of the site).
export VELA_VIDEOS_DIR="${VELA_VIDEOS_DIR:-$root/website/public/videos}"
vm=${VELA_VIDEO_VM:-vela-27.0}
# Every flow's theme. Built-in themes come from the app, so a changed
# vela-night.json shows once Vela Dev is built again (no --app).
theme=${VELA_VIDEO_THEME:-Vela Night}
ssh_dir=$HOME/.tart/vela-ssh
display=1440x900
source "$root/website/scripts/video-encode.zsh"

all=(quick-connect discover navigation tabs image-viewer catch-up recap command-palette themes activity
  tiles find-in-conversation search-or-commands custom-formats narrow-window window-sizes nick-width)
# The window sizes' review takes (Vela 2.7), and demo mode's own clip
# (demo-rail-narrow, which becomes VelaUI's Resources/DemoMedia/rail-narrow.mp4):
# only when named, not for the site.
trial=(size-commit-live size-commit-live-pause size-commit-members demo-rail-narrow)
# A frame for each poster, in seconds into the clip.
typeset -A poster=(
  quick-connect 6.8 discover 6.0 navigation 4.6 tabs 0.5 image-viewer 3.2
  catch-up 7.0 recap 4.5 command-palette 5.0 themes 2.6 activity 3.0
  tiles 13.5 find-in-conversation 4.0 search-or-commands 4.0
  custom-formats 17.0 narrow-window 9.0 window-sizes 6.5 nick-width 6.5
  size-commit-live 4.5 size-commit-live-pause 4.5 size-commit-members 2.0
  demo-rail-narrow 0.5
)

app=""
flows=()
while (( $# )); do
  case $1 in
    --app) app=${2:?--app needs a path}; shift 2 ;;
    -h|--help) sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
    *) flows+=("$1"); shift ;;
  esac
done
(( ${#flows} )) || flows=("${all[@]}")
for flow in "${flows[@]}"; do
  (( ${all[(Ie)$flow]} || ${trial[(Ie)$flow]} )) || { echo "No Mac flow named $flow. The flows: ${all[*]}" >&2; exit 2 }
done
for tool in tart ffmpeg ffprobe cwebp; do
  command -v $tool >/dev/null || { echo "$tool not found (brew install ${${tool:#ffprobe}:-ffmpeg})" >&2; exit 1 }
done
[[ -f $ssh_dir/id_ed25519 ]] || { echo "No VM SSH key at $ssh_dir/id_ed25519" >&2; exit 1 }

if [[ -z $app ]]; then
  echo "Building Vela Dev (Debug)…"
  xcodebuild -project "$root/Vela.xcodeproj" -scheme Vela -configuration Debug \
    -destination 'platform=macOS' -derivedDataPath "$root/build/DerivedData" -quiet build \
    2>&1 | grep -vE "CoreSimulator|appintentsmetadataprocessor|^$" || true
  app="$root/build/DerivedData/Build/Products/Debug/Vela.app"
fi
app="${app:A}"
[[ -x $app/Contents/MacOS/Vela ]] || { echo "No Vela app at $app" >&2; exit 1 }
mkdir -p "$VELA_VIDEOS_DIR"

# VELA_VIDEO_WORK=<folder> keeps the raw recordings there, as videos.sh does.
work=${VELA_VIDEO_WORK:-}
if [[ -n $work ]]; then mkdir -p "$work"; else work="$(mktemp -d -t vela-videos-mac)"; fi
work=${work:A}
ip="" started=0 old_display="" old_cpus="" set_up=0
cpus=${VELA_VIDEO_VM_CPUS:-10}
gate=()                                 # cadence.zsh's options
[[ ${VELA_VIDEO_CADENCE:-} == report ]] && gate=(--report)
vmssh() {
  ssh -i "$ssh_dir/id_ed25519" -o UserKnownHostsFile="$ssh_dir/known_hosts" -o StrictHostKeyChecking=accept-new \
    -o BatchMode=yes -o ConnectTimeout=5 "admin@$ip" "$@"
}
vmget() {
  scp -q -i "$ssh_dir/id_ed25519" -o UserKnownHostsFile="$ssh_dir/known_hosts" -o BatchMode=yes "admin@$ip:$1" "$2"
}
cleanup() {
  if (( set_up )); then vmssh 'zsh ~/vtools/mac-flows.zsh restore' >/dev/null 2>&1 || true; fi
  if (( started )); then
    echo "Stopping $vm…"
    tart stop "$vm" >/dev/null 2>&1 || true
    [[ -n $old_display ]] && tart set "$vm" --display "$old_display" || true
    [[ -n $old_cpus ]] && tart set "$vm" --cpu "$old_cpus" || true
  fi
  [[ -n ${VELA_VIDEO_WORK:-} ]] || rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

# The VM: started here with a 1440x900 display, or already running with one.
read -r state current current_cpus < <(tart get "$vm" --format json | python3 -I -c '
import json, sys
vm = json.load(sys.stdin)
print(vm["State"], vm["Display"], vm["CPU"])')
if [[ $state == running ]]; then
  [[ $current == $display* ]] || {
    echo "$vm is running with a $current display. Stop it (tart stop $vm) and run this again." >&2
    exit 1
  }
else
  old_display=${current%pt}
  started=1
  tart set "$vm" --display $display
  (( current_cpus < cpus )) && { old_cpus=$current_cpus; tart set "$vm" --cpu $cpus }
  echo "Starting $vm…"
  tart run "$vm" --no-graphics >"$work/tart.log" 2>&1 &!
fi
for i in {1..90}; do ip=$(tart ip "$vm" 2>/dev/null) && vmssh true 2>/dev/null && break; ip=""; sleep 2; done
[[ -n $ip ]] || { echo "$vm didn't come up." >&2; exit 1 }
# Logged in at the console, where screencapture can record.
for i in {1..60}; do vmssh 'who | grep -q console && screencapture -x /tmp/vela-probe.png' 2>/dev/null && break; sleep 2; done

echo "Copying Vela Dev and the tools into $vm…"
tar -C "$tools" -cf - vinput.swift mac-flows.zsh |
  vmssh 'mkdir -p ~/vtools && tar -xf - -C ~/vtools && cd ~/vtools && swiftc -O vinput.swift -o vinput'
COPYFILE_DISABLE=1 tar -C "${app:h}" -cf - "${app:t}" |
  vmssh "rm -rf /tmp/vela-app && mkdir -p /tmp/vela-app ~/Applications && tar -xf - -C /tmp/vela-app &&
    rm -rf ~/Applications/'Vela Dev.app' && mv '/tmp/vela-app/${app:t}' ~/Applications/'Vela Dev.app'"
set_up=1
vmssh 'zsh ~/vtools/mac-flows.zsh setup'

# corners <width> <height> <radius>: ffmpeg filters that paint a window's
# rounded corners with the window's own color beside them, on that row.
corners() {
  local r=$3 cond sx
  cond="(lt(X,$r)+gt(X,W-1-$r))*(lt(Y,$r)+gt(Y,H-1-$r))*gt(hypot(if(lt(X,$r),$r-X,X-(W-1-$r)),if(lt(Y,$r),$r-Y,Y-(H-1-$r))),$r-2)"
  sx="if(lt(X,$r),$r,W-1-$r)"
  print -r -- "format=gbrp,geq=r='if($cond,r($sx,Y),r(X,Y))':g='if($cond,g($sx,Y),g(X,Y))':b='if($cond,b($sx,Y),b(X,Y))'"
}

# A recording has frames only where the screen changed, though
# screencapture writes a still screen's about once a second, and it starts
# a moment after the flow does: a whole take comes out 0.1-0.3 s shorter
# than the flow ran (37 takes measured), and the rest of its last frame is
# held for that. A take more than max_short seconds shorter was cut short (#196): in
# the VM, screencapture now and then stops by itself a few seconds in, and
# holding its last frame would freeze the clip part-way (cadence.zsh,
# reading the recording, passes it). It's recorded again, up to $takes
# times in all (VELA_VIDEO_TAKES).
max_short=1.0
takes=${VELA_VIDEO_TAKES:-3}

# take <flow>: records the flow once, into $work. Status 0 for a whole
# take; 75 for one cut short (mac-flows.zsh found screencapture gone at the
# end, or the recording is more than max_short shorter than the flow);
# 1 when the flow failed.
take() {
  local flow=$1 mov="$work/$1.mov" ran=0 recorded length
  # VELA_MOON_DATE goes in too, so #vela's Moon holds that day's phase (--demo-moon-date).
  vmssh "mkdir -p /tmp/vela-videos && VELA_VIDEO_THEME=${(qq)theme} VELA_MOON_DATE=${(qq)VELA_MOON_DATE:-} zsh ~/vtools/mac-flows.zsh $flow /tmp/vela-videos/$flow.mov" || ran=$?
  (( ran == 0 )) || return $(( ran == 75 ? 75 : 1 ))
  vmget "/tmp/vela-videos/$flow.mov" "$mov" && vmget "/tmp/vela-videos/$flow.mov.rect" "$mov.rect" &&
    vmget "/tmp/vela-videos/$flow.mov.length" "$mov.length" || return 1
  recorded=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$mov")
  length=$(<"$mov.length")
  if (( length - recorded > max_short )); then
    printf 'mac-%s: the recording is %.1f s of the flow'"'"'s %.1f s: screencapture stopped early\n' $flow $recorded $length >&2
    return 75
  fi
}

failed=()
for flow in "${flows[@]}"; do
  made=0 outcome=0
  for (( attempt = 1; attempt <= takes; attempt++ )); do
    echo "Recording $flow…${${attempt:#1}:+ (take $attempt of $takes)}"
    outcome=0
    take $flow || outcome=$?
    (( outcome == 0 )) && { made=1; break }
    (( outcome == 75 )) || break
    if (( attempt < takes )); then echo "mac-$flow: take $attempt was cut short; recording it again" >&2; fi
  done
  if (( ! made )); then
    (( outcome == 75 )) && echo "mac-$flow: cut short $takes times running" >&2
    failed+=("$flow"); continue
  fi
  mov="$work/$flow.mov"
  # The window, a point in from its edges, at most 1280 pixels wide.
  IFS=, read -r _ _ w h <"$mov.rect"
  IFS=x read -r pw ph < <(ffprobe -v error -select_streams v -show_entries stream=width,height -of csv=p=0:s=x "$mov")
  local_scale=$(( pw / w ))                                 # pixels per point (2)
  inset=$(( int(local_scale) ))
  width=$(( w * 1.5 > 1280 ? 1280 : int(w * 1.5) ))
  (( width % 2 )) && (( width -= 1 ))
  height=$(( int(rint(width * h / w / 2.0)) * 2 ))
  filters="crop=$(( pw - 2 * inset )):$(( ph - 2 * inset )):${inset}:${inset},scale=${width}:${height}:flags=lanczos,$(corners $width $height $(( int(ceil(14.0 * width / w)) )))"
  # The rest of its last frame, held for the flow's length (at most
  # max_short seconds, which take checked).
  recorded=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$mov")
  length=$(<"$mov.length")
  (( length > recorded + 0.05 )) && filters="tpad=stop_mode=clone:stop_duration=$(( length - recorded )),$filters"
  if ! zsh "$root/website/scripts/video-tools/cadence.zsh" "${gate[@]}" "$mov"; then
    echo "mac-$flow: too choppy to use; record it again" >&2
    failed+=("$flow"); continue
  fi
  encode_clip "$mov" "mac-$flow" $width 0.25 $(( length - 0.05 )) ${poster[$flow]} "$filters" || failed+=("$flow")
done

if (( ${#failed} )); then
  echo "Not made: ${failed[*]}" >&2
  exit 1
fi
