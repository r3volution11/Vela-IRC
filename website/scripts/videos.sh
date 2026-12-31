#!/bin/zsh
# Records the short looping videos on velairc.app (website/public/videos/:
# <device>-<flow>.mp4, and a .webp poster for each, played by the site's
# <DeviceVideo name="<flow>">) from Vela's demo mode, on an iPhone 17 Pro
# and an iPad Pro 13-inch Simulator, and on the Mac in a VM
# (videos-mac.sh).
#
#   website/scripts/videos.sh                          # every flow on every device
#   website/scripts/videos.sh iphone                   # every iPhone flow (or ipad, or mac)
#   website/scripts/videos.sh discover                 # one flow on all three devices
#   website/scripts/videos.sh ipad-tabs iphone-recap   # single clips
#   website/scripts/videos.sh mac-themes iphone        # any mix of those
#
# The flows, each a guide page's: quick-connect, discover, navigation,
# tabs, image-viewer, catch-up, recap, command-palette, themes, activity.
# Every device has those ten. What's New in 2.5 has three more, which show
# the touches and keys (--show-touches): tiles (iPad and Mac), and
# find-in-conversation and search-or-commands (Mac). What's New in 2.6 has
# two, on the Mac: custom-formats and narrow-window. So has 2.7's:
# window-sizes, the home page's and the Window Sizes guide's too, and
# nick-width.
#
# iPhone and iPad: it builds Vela for the Simulator (Debug, in
# build/ios-videos, named "Vela" as the App Store's is), makes
# Simulators of its own on the newest iOS runtime (27.2 when it's there)
# and deletes them when it ends, however it ends; it never opens
# Simulator.app or touches another Simulator. The status bar reads 9:41
# with a full battery, and the demo's clock starts at 9:41 too. The iPad is
# in landscape, set to Full Screen Apps, so Vela fills its screen with no
# window corner to resize it by. Vela-iOSUITests/WebsiteVideoTests drives
# each flow like a person, with pauses to follow it by, and writes a line
# to a file of markers as each flow is ready to start and as it ends; this
# script records the Simulator's screen (simctl io recordVideo, H.264) from
# one to the other. The iPhone and the iPad run side by side.
#
# Mac: videos-mac.sh records in the vela-27.0 VM, so nothing shows or takes
# the focus on this Mac (see its notes).
#
# Every clip is in Vela Night (VELA_VIDEO_THEME for another), cut to the
# flow, scaled (iPhone 600 pixels wide, iPad and Mac 1280) and encoded by
# video-encode.zsh: H.264 at 60 fps with no audio, its end faded back to
# its first frame so it loops, and a WebP poster. The iPhone's Dynamic
# Island, which the Simulator records, is painted over, as the site's
# screenshots leave it out. Needs ffmpeg and cwebp (`brew install ffmpeg
# webp`) and an iOS Simulator runtime; not the network: the demo's media
# is bundled with the app (DemoMedia.swift). Built-in themes are compiled
# into the app, so a changed theme file shows in the next run's build.
#
# While working on a flow: VELA_VIDEO_IPHONE=<udid> or VELA_VIDEO_IPAD=<udid>
# reuses a booted Simulator of yours (left as it is), and
# VELA_VIDEO_WORK=<folder> keeps the raw recordings, markers and test logs.
#
# Each recording goes through video-tools/cadence.zsh before it's encoded:
# one that came out choppy (frames missed in steady motion, or a freeze
# and then a jump) isn't made into a clip, and the script says so. Run
# it again when the Mac is quieter. VELA_VIDEO_CADENCE=report prints the
# numbers and encodes it anyway. Nor is a take whose recording stopped
# before its flow ended (simctl's recorder was gone at the flow's end):
# its last frame isn't held to make up the length.
set -euo pipefail
zmodload zsh/parameter zsh/datetime

root="${0:A:h:h:h}"          # repository root
export VELA_VIDEOS_DIR="$root/website/public/videos"
derived="$root/build/ios-videos"
theme=${VELA_VIDEO_THEME:-Vela Night}
source "$root/website/scripts/video-encode.zsh"
gate=()                                 # cadence.zsh's options
[[ ${VELA_VIDEO_CADENCE:-} == report ]] && gate=(--report)

flows=(quick-connect discover navigation tabs image-viewer catch-up recap command-palette themes activity
  tiles find-in-conversation search-or-commands custom-formats narrow-window window-sizes nick-width)
devices=(iphone ipad mac)
# The flows only some devices have; the rest are on every one.
typeset -A only_on=(tiles "ipad mac" find-in-conversation mac search-or-commands mac
  custom-formats mac narrow-window mac window-sizes mac nick-width mac)
# Each flow's test in WebsiteVideoTests.
typeset -A tests=(
  quick-connect testQuickConnect discover testDiscover navigation testNavigation tabs testTabs
  image-viewer testImageViewer catch-up testCatchUp recap testRecap command-palette testCommandPalette
  themes testThemes activity testActivity tiles testTiles
)
# The poster: a frame this far into each clip, in seconds.
typeset -A iphone_poster=(
  quick-connect 5.5 discover 8 navigation 2 tabs 5.5 image-viewer 4.5
  catch-up 6 recap 12 command-palette 6 themes 2.5 activity 2.5
)
typeset -A ipad_poster=(
  quick-connect 5 discover 9.2 navigation 2.5 tabs 3.5 image-viewer 5
  catch-up 5 recap 11.5 command-palette 6.5 themes 2.5 activity 2.5 tiles 11.5
)

# The clips asked for, as device-flow: every one with no arguments.
wanted=()
for arg in "${@:-all}"; do
  case $arg in
    all) for d in "${devices[@]}"; do for f in "${flows[@]}"; do wanted+=("$d-$f"); done; done ;;
    iphone|ipad|mac) for f in "${flows[@]}"; do wanted+=("$arg-$f"); done ;;
    -h|--help) sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
    *)
      if (( ${flows[(Ie)$arg]} )); then
        for d in "${devices[@]}"; do wanted+=("$d-$arg"); done
      elif [[ $arg == (iphone|ipad|mac)-* ]] && (( ${flows[(Ie)${arg#*-}]} )); then
        [[ -z ${only_on[${arg#*-}]:-} || " ${only_on[${arg#*-}]} " == *" ${arg%%-*} "* ]] || {
          echo "No $arg: ${arg#*-} is only on ${only_on[${arg#*-}]}." >&2
          exit 2
        }
        wanted+=("$arg")
      else
        echo "No flow or clip named $arg. Flows: ${flows[*]}; devices: ${devices[*]}." >&2
        exit 2
      fi ;;
  esac
done
# Only the devices a flow is on.
kept=()
for clip in "${wanted[@]}"; do
  flow=${clip#*-}
  [[ -z ${only_on[$flow]:-} || " ${only_on[$flow]} " == *" ${clip%%-*} "* ]] && kept+=("$clip")
done
wanted=(${(u)kept})
iphone_flows=() ipad_flows=() mac_flows=()
for clip in "${wanted[@]}"; do
  case $clip in
    iphone-*) iphone_flows+=("${clip#iphone-}") ;;
    ipad-*) ipad_flows+=("${clip#ipad-}") ;;
    mac-*) mac_flows+=("${clip#mac-}") ;;
  esac
done

for tool in ffmpeg ffprobe cwebp; do
  command -v $tool >/dev/null || { echo "$tool not found. Install it with: brew install ${${tool/ffprobe/ffmpeg}/cwebp/webp}" >&2; exit 1 }
done
mkdir -p "$VELA_VIDEOS_DIR"

# VELA_VIDEO_WORK keeps the recordings and logs in that folder.
work=${VELA_VIDEO_WORK:-}
if [[ -n $work ]]; then mkdir -p "$work"; rm -f "$work/failed"; else work="$(mktemp -d -t vela-videos)"; fi
work=${work:A}
created=()                   # the Simulators this run made, by UDID
jobs_started=()
cleanup() {
  (( ${#jobs_started} )) && kill "${jobs_started[@]}" 2>/dev/null || true
  pkill -INT -f "recordVideo.*$work" 2>/dev/null || true
  for udid in "${created[@]}"; do
    xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    xcrun simctl delete "$udid" >/dev/null 2>&1 || true
  done
  [[ -n ${VELA_VIDEO_WORK:-} ]] || rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

failed=()

# ---- iPhone and iPad -------------------------------------------------------

if (( ${#iphone_flows} || ${#ipad_flows} )); then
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

  # VELA_VIDEO_IPHONE or VELA_VIDEO_IPAD (a UDID) reuse a Simulator you
  # made and booted, which is left as it is, rather than making one.
  iphone="" ipad=""
  if (( ${#iphone_flows} )); then
    iphone=${VELA_VIDEO_IPHONE:-}
    [[ -n $iphone ]] || { iphone=$(xcrun simctl create "Vela Videos iPhone ($$)" "$iphone_type" "$runtime") && created+=("$iphone") }
  fi
  if (( ${#ipad_flows} )); then
    ipad=${VELA_VIDEO_IPAD:-}
    [[ -n $ipad ]] || { ipad=$(xcrun simctl create "Vela Videos iPad ($$)" "$ipad_type" "$runtime") && created+=("$ipad") }
  fi
  simulators=(${iphone:-} ${ipad:-})
  echo "Simulators (${runtime##*.}): ${simulators[*]}"
  for udid in "${created[@]}"; do xcrun simctl boot "$udid"; done

  echo "Building Vela for the Simulator…"
  if ! xcodebuild -project "$root/Vela.xcodeproj" -scheme Vela-iOS -configuration Debug \
      -destination "id=${simulators[1]}" -derivedDataPath "$derived" \
      INFOPLIST_KEY_CFBundleDisplayName=Vela build-for-testing >"$work/build.log" 2>&1; then
    grep -E "error:|BUILD FAILED" "$work/build.log" | head -40 >&2 || true
    echo "Build failed; the whole log was $work/build.log." >&2
    exit 1
  fi

  # status_bar <udid>: 9:41 in this Mac's time zone, on the day the shots
  # were set up (as screenshots-ios.sh's), a full battery (not charging)
  # and full bars. The iPad shows the date too, and gets its weekday right
  # only just after an override of the time alone, so the time comes last,
  # on its own, and again as each flow starts.
  offset=$(date -j -f '%Y-%m-%d %H:%M' "2026-12-09 09:41" +%z)
  status_time() { xcrun simctl status_bar "$1" override --time "2026-12-09T09:41:00.000$offset"; }
  status_bar() {
    xcrun simctl status_bar "$1" override \
      --batteryState discharging --batteryLevel 100 --dataNetwork wifi --wifiMode active --wifiBars 3 \
      --cellularMode active --cellularBars 4 --operatorName ''
    status_time "$1"
  }
  # full_screen <udid>: an iPad set to Full Screen Apps (Settings →
  # Multitasking & Gestures) rather than Windowed Apps, a new Simulator's
  # setting, where Vela runs in a window and iPadOS draws the corner that
  # resizes it at the screen's bottom right, in every frame. Full screen,
  # the app fills the screen with no corner and no window controls.
  # SpringBoard reads it as it starts, so the iPad starts again. (An iPad
  # of yours, VELA_VIDEO_IPAD, is left as it is: set it yourself.)
  full_screen() {
    xcrun simctl spawn "$1" defaults write com.apple.springboard SBMedusaMultitaskingEnabled -bool false
    xcrun simctl shutdown "$1"
    xcrun simctl boot "$1"
    xcrun simctl bootstatus "$1" -b >/dev/null
  }
  for udid in "${simulators[@]}"; do
    xcrun simctl bootstatus "$udid" -b >/dev/null
    [[ $udid == "$ipad" ]] && (( ${created[(Ie)$udid]} )) && full_screen "$udid"
    # Vela Night is dark: the keyboard and the system's sheets match it.
    xcrun simctl ui "$udid" appearance dark
    status_bar "$udid"
  done

  # record <udid> <folder>: follows WebsiteVideoTests' markers, a line
  # "<flow> ready|end <time>" each. At "ready" it sets the status bar's
  # time again, starts recording the screen to <folder>/<flow>.mp4 and,
  # once the Simulator says it has started, tells the test to go on (the
  # file <markers>.go-<flow>); at "end" it stops. <folder>/<flow>.times
  # gets when the recording started and when the flow ended. A flow that
  # never ends (its test failed) leaves no clip. A recorder that had
  # already stopped by itself at "end" cut the take short, and leaves
  # <folder>/<flow>.stopped (#196).
  record() {
    local udid=$1 dir=$2 markers=$2/markers.txt recorder="" seen=0 line flow event time
    local lines=()
    stop_recording() {
      [[ -n $recorder ]] || return 0
      # || true: under set -e, a recorder that had already stopped ended
      # this loop, and the device's later flows went unrecorded.
      kill -INT $recorder 2>/dev/null || true
      wait $recorder 2>/dev/null || true
      recorder=""
    }
    while true; do
      lines=(${(f)"$(<"$markers")"})
      while (( seen < ${#lines} )); do
        line=${lines[++seen]}
        [[ -n $line ]] || continue
        read -r flow event time <<<"$line"
        case $event in
          ready)
            stop_recording
            status_time "$udid"
            xcrun simctl io "$udid" recordVideo --codec h264 --force "$dir/$flow.mp4" >"$dir/$flow.log" 2>&1 &
            recorder=$!
            for _ in {1..100}; do grep -qs "Recording started" "$dir/$flow.log" && break; sleep 0.1; done
            print -r -- "$EPOCHREALTIME" >"$dir/$flow.times"
            : >"$markers.go-$flow"
            ;;
          end)
            print -r -- "$time" >>"$dir/$flow.times"
            [[ -n $recorder ]] && ! kill -0 $recorder 2>/dev/null && : >"$dir/$flow.stopped"
            stop_recording
            ;;
          finished) stop_recording; return 0 ;;
        esac
      done
      sleep 0.1
    done
  }

  # run_device <udid> <device> <flows…>: runs the flows' tests while
  # recording, then cuts and encodes each clip.
  run_device() {
    local udid=$1 device=$2
    shift 2
    local dir="$work/$device" only_testing=() flow
    mkdir -p "$dir"
    # A kept folder's last run: its results bundle would stop xcodebuild,
    # and its recordings would be encoded again as if they were new.
    rm -rf "$dir/tests.xcresult"
    for flow in "$@"; do rm -f "$dir/$flow".{mp4,times,log,stopped}; done
    : >"$dir/markers.txt"
    for flow in "$@"; do only_testing+=("-only-testing:Vela-iOSUITests/WebsiteVideoTests/${tests[$flow]}"); done
    record "$udid" "$dir" &
    local recorder_job=$!
    if ! TEST_RUNNER_VELA_WEBSITE_VIDEOS=1 TEST_RUNNER_VELA_VIDEO_MARKERS="$dir/markers.txt" \
        TEST_RUNNER_VELA_VIDEO_THEME="$theme" xcodebuild -project "$root/Vela.xcodeproj" -scheme Vela-iOS \
        -configuration Debug -destination "id=$udid" -derivedDataPath "$derived" \
        -resultBundlePath "$dir/tests.xcresult" "${only_testing[@]}" test-without-building >"$dir/tests.log" 2>&1; then
      grep -E "error:|Test Case .* (failed|skipped)" "$dir/tests.log" | head -20 >&2 || true
    fi
    print -r -- "- finished 0" >>"$dir/markers.txt"
    wait $recorder_job 2>/dev/null || true
    local width=600 times=() length recorded filters poster_at rotation
    [[ $device == ipad ]] && width=1280
    for flow in "$@"; do
      times=(${(f)"$(cat "$dir/$flow.times" 2>/dev/null)"})
      if [[ ! -s $dir/$flow.mp4 ]] || (( ${#times} < 2 )); then
        echo "$device-$flow: not recorded (see $dir/tests.log)" >&2
        echo "$device-$flow" >>"$work/failed"
        continue
      fi
      # A take the Simulator stopped recording part-way through: holding
      # its last frame would freeze the clip there, and cadence.zsh, which
      # reads the recording, would pass it.
      if [[ -e $dir/$flow.stopped ]]; then
        echo "$device-$flow: the Simulator stopped recording before the flow ended ($(tail -1 "$dir/$flow.log" 2>/dev/null)); record it again" >&2
        echo "$device-$flow" >>"$work/failed"
        continue
      fi
      # The recording has frames only where the screen changed: its still
      # end, held for as long as the flow ran on. (Unlike the Mac's, its
      # length can't tell a take cut short: the Simulator writes nothing
      # while the screen is still, and a still end can run several seconds.)
      length=$(( times[2] - times[1] )) filters=""
      recorded=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$dir/$flow.mp4")
      (( length > recorded + 0.05 )) && filters="tpad=stop_mode=clone:stop_duration=$(( length - recorded ))"
      # The Simulator records the screen upright and says how to turn a
      # landscape iPad's picture, which ffmpeg does by itself; a recording
      # begun before the iPad turned says nothing, and lies on its side.
      if [[ $device == ipad ]]; then
        rotation=$(ffprobe -v error -select_streams v -show_entries stream_side_data=rotation -of csv=p=0 "$dir/$flow.mp4")
        [[ -z $rotation ]] && filters+="${filters:+,}transpose=2"
        poster_at=${ipad_poster[$flow]}
      else
        # The Dynamic Island, which the Simulator draws into its
        # recordings (and the site's screenshots leave out): painted over,
        # each row in the status bar's color just beside it.
        local in='between(X,0.338*W,0.662*W)*between(Y,0.03*W,0.131*W)' beside='0.333*W,Y'
        filters+="${filters:+,}split[screen][top];[top]crop=iw:ceil(iw*0.14):0:0,format=gbrp,geq="
        filters+="r='if($in,r($beside),r(X,Y))':g='if($in,g($beside),g(X,Y))':b='if($in,b($beside),b(X,Y))'[island];"
        filters+="[screen][island]overlay=0:0"
        poster_at=${iphone_poster[$flow]}
      fi
      if ! zsh "$root/website/scripts/video-tools/cadence.zsh" "${gate[@]}" "$dir/$flow.mp4"; then
        echo "$device-$flow: too choppy to use; record it again when this Mac is quieter" >&2
        echo "$device-$flow" >>"$work/failed"
        continue
      fi
      encode_clip "$dir/$flow.mp4" "$device-$flow" $width 0.3 $(( length - 0.1 )) $poster_at "$filters" ||
        echo "$device-$flow" >>"$work/failed"
    done
  }

  (( ${#iphone_flows} )) && { run_device "$iphone" iphone "${iphone_flows[@]}" & jobs_started+=($!) }
  (( ${#ipad_flows} )) && { run_device "$ipad" ipad "${ipad_flows[@]}" & jobs_started+=($!) }
fi

wait
jobs_started=()

# ---- Mac --------------------------------------------------------------------

# After the Simulators, so their recordings have the Mac to themselves.
if (( ${#mac_flows} )); then
  VELA_VIDEO_THEME="$theme" "$root/website/scripts/videos-mac.sh" "${mac_flows[@]}" || echo "mac" >>"$work/failed"
fi

if [[ -s $work/failed ]]; then
  echo "Not made: $(sort -u "$work/failed" | tr '\n' ' ')" >&2
  exit 1
fi
