#!/bin/zsh
# Records and makes the App Store's app previews for iPhone and iPad
# (build/app-store/previews/{iphone,ipad}/{1,2,3}.mp4, each with its
# poster frame, <n>.png) from Vela's demo mode, in an iPhone 17 Pro and an
# iPad Pro 13-inch Simulator of its own.
#
#   design/app-store/previews/previews-ios.sh                    # record every shot, then make all six
#   design/app-store/previews/previews-ios.sh iphone             # one device's shots and previews (or ipad)
#   design/app-store/previews/previews-ios.sh ipad test2_4Recap  # record one test's shots again, then compose
#   design/app-store/previews/previews-ios.sh --compose          # make the previews from the shots on hand
#
# Each preview is a few shots, each a test in Vela-iOSUITests/
# AppPreviewTests that plays one moment like a person would, at a pace a
# first-time viewer can follow (its `Pace`), and writes markers as it
# starts and ends; this script records the Simulator's
# screen (simctl io recordVideo, H.264) from one to the other, and keeps
# each shot in build/app-store/previews/shots/<device>/<shot>.mp4. When a
# shot asks for a system setting (Increase Contrast, the text size, Light
# or Dark), it sets it with `simctl ui` and answers. compose.py then cuts
# the shots, joins them by the transition its list gives each cut (a cut,
# a dissolve, a diagonal wipe or now and then a clock wipe), lays the
# captions over them (captions.swift draws them in Inter, in Vela
# Night's colors), fades the end, adds a silent stereo AAC track and
# saves a poster frame: Apple's app preview format (H.264 at 30 fps, 15–30
# seconds; iPhone 886 × 1920, iPad 1600 × 1200 in landscape). compose.py
# lists the shots, their captions and transitions.
#
# Like website/scripts/videos.sh: it builds Vela for the Simulator (Debug,
# in build/app-store/previews/DerivedData, named "Vela"), makes its own
# Simulators on iOS 27.2 (or the newest iOS) and deletes them when it ends,
# however it ends; it never opens Simulator.app or touches another
# Simulator, and never takes the focus. The status bar reads 9:41 with a
# full battery and full bars, and the demo's clock starts at 9:41 too. The
# iPad is in landscape, set to Full Screen Apps. The iPhone and the iPad
# record side by side. Needs ffmpeg (`brew install ffmpeg`) and Xcode with
# an iOS Simulator runtime; the demo's media is bundled with the app, so
# no network.
#
# Before the first take, the Mac settles: a Simulator is busy for its
# first minutes after it boots, and so is a Mac running other Simulators
# or VMs, and takes recorded then come out choppy. So the script waits
# until the 1-minute load is under the Mac's number of cores
# (VELA_PREVIEW_QUIET_LOAD), for up to 20 minutes
# (VELA_PREVIEW_SETTLE_MINUTES, 0 doesn't wait), and then records anyway.
# Each shot it records goes through website/scripts/video-tools/cadence.zsh,
# the site's gate, and the choppy ones are listed at the end to record
# again (they're kept, to compare takes).
#
# While working on a shot: VELA_PREVIEW_IPHONE=<udid> or
# VELA_PREVIEW_IPAD=<udid> reuses a booted Simulator of yours (its
# settings are changed as above, and put back to Dark, standard text and
# Increase Contrast off), VELA_PREVIEW_NO_BUILD=1 skips the build, and
# VELA_PREVIEW_PEEK=<folder> has the tests save screenshots and
# accessibility trees there, and VELA_PREVIEW_NO_COMPOSE=1 records
# without making the previews. VELA_PREVIEW_SHEETS=<folder> saves a contact
# sheet of each preview there (a frame every half second), for review.
# VELA_PREVIEW_CONFIGURATION=Release builds and records the Release app
# (in DerivedData-Release) in place of Vela Dev: demo mode and the flags
# the shots use work there too, to tell whether a shot stutters only in Debug.
# It's the real Vela's bundle id, in the run's own Simulators; delete
# that folder afterwards.
set -euo pipefail
zmodload zsh/parameter zsh/datetime

here="${0:A:h}"
root="${here:h:h:h}"          # repository root
out="$root/build/app-store/previews"
configuration=${VELA_PREVIEW_CONFIGURATION:-Debug}
derived="$out/DerivedData"
[[ $configuration == Debug ]] || derived="$out/DerivedData-$configuration"
shots_dir="$out/shots"

# The shots whose stills are held on purpose, each with why. In these,
# cadence.zsh excuses a freeze that ends where the shot asked the Simulator
# for a change (its `simctl ui` requests, which record() writes to
# <shot>.sims in seconds into the recording), one for each request. Any
# other freeze in the shot still fails.
#   3-3-text: the text size, a step about every 0.3 s, and the still
#             between steps is held on purpose (the Moon's GIF filled it
#             until --demo-moon-today held the Moon).
held_shots=(3-3-text)

tests_all=(
  test1_0Tiles test1_1Night test1_2Sunset test1_3Themes test1_4Sidebar test1_5Overview test1_4Layout
  test1_6Styles test1_7Contrast test2_2Commands test2_3CatchUp test2_4Recap test2_5Translate
  test2_6Activity test3_1Sync test3_3Text test3_4Accessibility test3_6Privacy
)

devices=() tests=() compose_only=0
for arg in "$@"; do
  case $arg in
    iphone|ipad) devices+=($arg) ;;
    --compose) compose_only=1 ;;
    test*) tests+=($arg) ;;
    -h|--help) sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown argument $arg: give iphone, ipad, test names or --compose." >&2; exit 2 ;;
  esac
done
(( ${#devices} )) || devices=(iphone ipad)
(( ${#tests} )) || tests=("${tests_all[@]}")

command -v ffmpeg >/dev/null || { echo "ffmpeg not found. Install it with: brew install ffmpeg" >&2; exit 1 }

compose() {
  local sheets=()
  [[ -z ${VELA_PREVIEW_SHEETS:-} ]] || sheets=(--sheets "$VELA_PREVIEW_SHEETS")
  python3 -I "$here/compose.py" --shots "$shots_dir" --out "$out" "${sheets[@]}" "${devices[@]}"
}
if (( compose_only )); then compose; exit; fi

work="$(mktemp -d -t vela-previews)"
created=()                   # the Simulators this run made, by UDID
jobs_started=()
cleanup() {
  (( ${#jobs_started} )) && kill "${jobs_started[@]}" 2>/dev/null || true
  pkill -INT -f "recordVideo.*$work" 2>/dev/null || true
  for udid in "${created[@]}"; do
    xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    xcrun simctl delete "$udid" >/dev/null 2>&1 || true
  done
  rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP

# iOS 27.2 when it's installed, else the newest; an iPhone 17 Pro and the
# newest iPad Pro 13-inch.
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

typeset -A udids
for device in "${devices[@]}"; do
  if [[ $device == iphone ]]; then
    udids[iphone]=${VELA_PREVIEW_IPHONE:-}
    [[ -n ${udids[iphone]} ]] || { udids[iphone]=$(xcrun simctl create "Vela Previews iPhone ($$)" "$iphone_type" "$runtime") && created+=(${udids[iphone]}) }
  else
    udids[ipad]=${VELA_PREVIEW_IPAD:-}
    [[ -n ${udids[ipad]} ]] || { udids[ipad]=$(xcrun simctl create "Vela Previews iPad ($$)" "$ipad_type" "$runtime") && created+=(${udids[ipad]}) }
  fi
done
echo "Simulators (${runtime##*.}): ${(v)udids}"
for udid in "${created[@]}"; do xcrun simctl boot "$udid"; done

if [[ -z ${VELA_PREVIEW_NO_BUILD:-} ]]; then
  echo "Building Vela for the Simulator…"
  first=${${(v)udids}[1]}
  if ! xcodebuild -project "$root/Vela.xcodeproj" -scheme Vela-iOS -configuration "$configuration" \
      -destination "id=$first" -derivedDataPath "$derived" \
      INFOPLIST_KEY_CFBundleDisplayName=Vela build-for-testing >"$work/build.log" 2>&1; then
    grep -E "error:|BUILD FAILED" "$work/build.log" | head -40 >&2 || true
    cp "$work/build.log" "$out/build.log" 2>/dev/null || true
    echo "Build failed; the whole log is $out/build.log." >&2
    exit 1
  fi
fi

# The status bar at 9:41 in this Mac's time zone, on the day the site's
# shots were set up, with a full battery (not charging) and full bars. The
# time goes last, on its own, so the iPad's weekday is right, and again as
# each shot starts (see website/scripts/videos.sh).
offset=$(date -j -f '%Y-%m-%d %H:%M' "2026-12-09 09:41" +%z)
status_time() { xcrun simctl status_bar "$1" override --time "2026-12-09T09:41:00.000$offset"; }
status_bar() {
  xcrun simctl status_bar "$1" override \
    --batteryState discharging --batteryLevel 100 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --operatorName ''
  status_time "$1"
}
# The system settings the shots change, back to how they start.
system_defaults() {
  xcrun simctl ui "$1" appearance dark
  xcrun simctl ui "$1" increase_contrast disabled
  xcrun simctl ui "$1" content_size large
}
for device in "${devices[@]}"; do
  udid=${udids[$device]}
  xcrun simctl bootstatus "$udid" -b >/dev/null
  # Full Screen Apps rather than Windowed Apps, a new iPad's setting, so
  # Vela fills the screen with no window corner (videos.sh says more).
  if [[ $device == ipad ]] && (( ${created[(Ie)$udid]} )); then
    xcrun simctl spawn "$udid" defaults write com.apple.springboard SBMedusaMultitaskingEnabled -bool false
    xcrun simctl shutdown "$udid"
    xcrun simctl boot "$udid"
    xcrun simctl bootstatus "$udid" -b >/dev/null
  fi
  system_defaults "$udid"
  status_bar "$udid"
done

# settle: waits for the Mac to quiet down (the header says why).
settle() {
  local quiet=${VELA_PREVIEW_QUIET_LOAD:-$(sysctl -n hw.ncpu)} minutes=${VELA_PREVIEW_SETTLE_MINUTES:-20}
  local start=$SECONDS load
  while true; do
    load=$(sysctl -n vm.loadavg | awk '{print $2}')
    if (( load < quiet )); then echo "Load $load, under $quiet: recording."; return 0; fi
    if (( SECONDS - start >= minutes * 60 )); then
      echo "Load $load after $minutes minutes, not under $quiet: recording anyway." >&2
      return 0
    fi
    sleep 15
  done
}

# record <udid> <folder> <markers>: follows the tests' markers, a line
# "<shot> ready|end <time>" or "<shot> sim <id> <simctl arguments>" each.
# At "ready" it sets the status bar's time again, starts recording to
# <folder>/<shot>.mp4 and, once the Simulator says it has started, tells
# the test to go on (<markers>.go-<shot>); at "end" it stops, and
# <folder>/<shot>.times gets when the recording started and when the shot
# ended. "sim" runs `xcrun simctl ui …` on this Simulator (nothing else)
# and answers with <markers>.sim-<id>.
record() {
  local udid=$1 dir=$2 markers=$3 recorder="" seen=0 line shot event rest
  local lines=()
  stop_recording() {
    [[ -n $recorder ]] || return 0
    kill -INT $recorder 2>/dev/null
    wait $recorder 2>/dev/null || true
    recorder=""
  }
  while true; do
    lines=(${(f)"$(<"$markers")"})
    while (( seen < ${#lines} )); do
      line=${lines[++seen]}
      [[ -n $line ]] || continue
      read -r shot event rest <<<"$line"
      case $event in
        ready)
          stop_recording
          status_time "$udid"
          rm -f "$dir/$shot.mp4" "$dir/$shot.times" "$dir/$shot.sims" "$work/$shot-$udid.sims"
          xcrun simctl io "$udid" recordVideo --codec h264 --force "$work/$shot-$udid.mp4" >"$work/$shot-$udid.log" 2>&1 &
          recorder=$!
          for _ in {1..100}; do grep -qs "Recording started" "$work/$shot-$udid.log" && break; sleep 0.1; done
          print -r -- "$EPOCHREALTIME" >"$work/$shot-$udid.times"
          : >"$markers.go-$shot"
          ;;
        end)
          print -r -- "$rest" >>"$work/$shot-$udid.times"
          stop_recording
          mv "$work/$shot-$udid.mp4" "$dir/$shot.mp4"
          mv "$work/$shot-$udid.times" "$dir/$shot.times"
          # Its `simctl ui` requests, in seconds into the recording.
          if [[ -s $work/$shot-$udid.sims ]]; then
            local began=${${(f)"$(<"$dir/$shot.times")"}[1]} at
            for at in ${(f)"$(<"$work/$shot-$udid.sims")"}; do printf '%.3f\n' $(( at - began )); done >"$dir/$shot.sims"
            rm -f "$work/$shot-$udid.sims"
          fi
          ;;
        sim)
          local id=${rest%% *} command=${rest#* }
          if [[ $command == ui\ * ]]; then
            print -r -- "$EPOCHREALTIME" >>"$work/$shot-$udid.sims"
            xcrun simctl ui "$udid" ${=command#ui } >/dev/null 2>&1 || echo "simctl ui ${command#ui }: failed" >&2
          fi
          : >"$markers.sim-$id"
          ;;
        finished) stop_recording; return 0 ;;
      esac
    done
    sleep 0.05
  done
}

# run_device <device>: runs the tests while recording their shots.
run_device() {
  local device=$1 udid=${udids[$1]} dir="$shots_dir/$1" markers="$work/$1-markers.txt" only=() test
  mkdir -p "$dir"
  : >"$markers"
  for test in "${tests[@]}"; do only+=("-only-testing:Vela-iOSUITests/AppPreviewTests/$test"); done
  record "$udid" "$dir" "$markers" &
  local recorder_job=$!
  if ! TEST_RUNNER_VELA_APP_PREVIEWS=1 TEST_RUNNER_VELA_VIDEO_MARKERS="$markers" \
      TEST_RUNNER_VELA_PREVIEW_PEEK="${VELA_PREVIEW_PEEK:-}" TEST_RUNNER_VELA_MOON_DATE="${VELA_MOON_DATE:-}" xcodebuild -project "$root/Vela.xcodeproj" -scheme Vela-iOS \
      -configuration "$configuration" -destination "id=$udid" -derivedDataPath "$derived" \
      -resultBundlePath "$work/$device.xcresult" "${only[@]}" test-without-building >"$out/tests-$device.log" 2>&1; then
    echo "$device: a test failed (see $out/tests-$device.log)" >&2
    grep -E "error:|Test Case .* failed" "$out/tests-$device.log" | head -20 >&2 || true
  fi
  print -r -- "- finished 0" >>"$markers"
  wait $recorder_job 2>/dev/null || true
  system_defaults "$udid"
  check_shots "$device" "$dir"
}

# check_shots <device> <folder>: each shot this run recorded, through the
# site's cadence gate, with held_shots' stills excused. "Late" isn't
# judged: with #vela's Moon held, a shot that's still but for the typing
# dots is mostly late by their own rhythm, so hitches and freezes decide.
check_shots() {
  local device=$1 dir=$2 f shot choppy=() held=()
  for f in "$dir"/*.mp4(N); do
    [[ $f -nt $work/started ]] || continue
    shot=${f:t:r} held=()
    if (( ${held_shots[(Ie)$shot]} )) && [[ -s $dir/$shot.sims ]]; then held=(--held "$dir/$shot.sims"); fi
    print -rn -- "$device "
    # --max-late 100: where the only motion is the typing dots, "late"
    # measures their rhythm, not choppiness; hitches and freezes still
    # catch a choppy shot.
    zsh "$root/website/scripts/video-tools/cadence.zsh" --max-late 100 "${held[@]}" "$f" || choppy+=($shot)
  done
  (( ${#choppy} == 0 )) || echo "$device: too choppy, record again when the Mac is quieter: ${choppy[*]}" >&2
}

mkdir -p "$out"
settle
: >"$work/started"
for device in "${devices[@]}"; do
  run_device $device &
  jobs_started+=($!)
done
wait
jobs_started=()

[[ -n ${VELA_PREVIEW_NO_COMPOSE:-} ]] || compose
