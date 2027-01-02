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
# iPad is in landscape, set to Full Screen Apps. Needs ffmpeg (`brew
# install ffmpeg`) and Xcode with an iOS Simulator runtime; the demo's
# media is bundled with the app, so no network.
#
# Each take plays in a Simulator of its own. Now and then the Simulator
# drops frames from its recording for a tenth of a second or more: as a
# menu opens, a palette comes in or a drag ends, while Vela and the
# Simulator's renderer go on drawing (#307). It drops them far more often
# in a Simulator that has already played a take. So the script sets up one
# Simulator for each device (Dark, standard text, the iPad's Full Screen
# Apps), shuts it down, and plays each test in a clone of it, booted for
# that take (and left to go quiet, as quiet_simulator says) and deleted
# after. Each shot goes through website/scripts/video-tools/
# cadence.zsh, the site's gate, and a test plays again in a new clone, up
# to VELA_PREVIEW_TAKES takes (6), until each of its shots has passed in
# one take; each shot keeps its own. A shot that freezes at the same
# moments in three takes in a row isn't played for again: that stall comes
# with the flow (Vela applying a theme, say), not the Simulator. A shot
# with no smooth take keeps the one with the fewest freezes, and is listed
# at the end. Every take stays in build/app-store/previews/takes/<device>/
# <test>-<take>/, to compare; the next run of that test clears its own. The
# iPhone and the iPad record one after the other (VELA_PREVIEW_PARALLEL=1
# records them side by side: quicker, and choppier).
#
# Before the first take, the Mac settles: a Simulator is busy for its
# first minutes after it boots, and so is a Mac running other Simulators
# or VMs. So the script waits until the 1-minute load is under the Mac's
# number of cores (VELA_PREVIEW_QUIET_LOAD), for up to 20 minutes
# (VELA_PREVIEW_SETTLE_MINUTES, 0 doesn't wait), and then records anyway.
# To pause a run between takes, for work that needs a quiet Mac, create
# build/app-store/previews/PAUSE: the next take waits until it's deleted,
# then for the load again.
#
# While working on a shot: VELA_PREVIEW_IPHONE=<udid> or
# VELA_PREVIEW_IPAD=<udid> plays every take in a booted Simulator of yours
# (its settings are changed as above, and put back to Dark, standard text
# and Increase Contrast off after each take), VELA_PREVIEW_NO_BUILD=1 skips the build, and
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
zmodload zsh/parameter zsh/datetime zsh/system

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
typeset -A shot_passed shot_freezes shot_longest   # gate_take's verdicts on a take's shots
# ours: the UDIDs of every Simulator this run made, the takes' clones with
# them (with VELA_PREVIEW_PARALLEL, a device's clones are made in a job of
# its own, so created doesn't list them): each is named "Vela Previews …
# (<this run's pid>)".
ours() {
  xcrun simctl list devices -j 2>/dev/null | python3 -I -c '
import json, sys
suffix = " (" + sys.argv[1] + ")"
for devices in json.load(sys.stdin)["devices"].values():
    for d in devices:
        if d["name"].startswith("Vela Previews ") and d["name"].endswith(suffix):
            print(d["udid"])
' "$$"
}
main_pid=$sysparams[pid]
cleanup() {
  # Only the script itself: a background job or a $(…) shares its traps.
  (( sysparams[pid] == main_pid )) || return 0
  trap - EXIT ZERR
  (( ${#jobs_started} )) && kill "${jobs_started[@]}" 2>/dev/null || true
  pkill -INT -f "recordVideo.*$work" 2>/dev/null || true
  for udid in "${created[@]}" ${(f)"$(ours)"}; do
    xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    xcrun simctl delete "$udid" >/dev/null 2>&1 || true
  done
  rm -rf "$work"
}
trap cleanup EXIT
# zsh 5.9 skips the EXIT trap (and zshexit) when err_exit or a signal ends
# the script from inside a function, as #201 found for the clips: that
# left a stopped run's Simulators booted. So a failure cleans up as it
# happens (ZERR, which a guarded command, in an if or before || or &&,
# doesn't set off), and so does a signal.
trap cleanup ZERR
trap 'cleanup; exit 130' INT TERM HUP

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
  # A Simulator this run made is the one each take's clone is made from,
  # and a Simulator is cloned shut down.
  (( ! ${created[(Ie)$udid]} )) || xcrun simctl shutdown "$udid"
done

# take_simulator <device>: sets take_udid to the Simulator for one take: a
# clone of the device's Simulator, booted, with the status bar and settings
# set again, or the Simulator of yours VELA_PREVIEW_IPHONE/IPAD gives.
take_simulator() {
  local device=$1 template=${udids[$1]}
  take_udid=$template
  (( ${created[(Ie)$template]} )) || return 0
  take_udid=$(xcrun simctl clone "$template" "Vela Previews $device take ($$)")
  xcrun simctl boot "$take_udid"
  xcrun simctl bootstatus "$take_udid" -b >/dev/null
  system_defaults "$take_udid"
  status_bar "$take_udid"
  quiet_simulator "$take_udid"
}
# quiet_simulator <udid>: waits until the Simulator's own processes (the
# children of its launchd_sim) together use under VELA_PREVIEW_SIM_QUIET
# percent of a core (40) for three checks in a row, 2 s apart, for up to
# VELA_PREVIEW_BOOT_SETTLE seconds (120). Every boot, a clone's too, runs
# 30 to 40 seconds of work at 10 to 15 cores after bootstatus says it's
# ready (Shortcuts, wallpaper posters, Spotlight), and a take recorded
# through it drops more frames.
quiet_simulator() {
  local udid=$1 limit=${VELA_PREVIEW_BOOT_SETTLE:-120} most=${VELA_PREVIEW_SIM_QUIET:-40}
  local start=$EPOCHSECONDS quiet=0 sim cpu
  sim=$(ps -Ao pid=,command= | awk -v u="$udid" '!found && $2 ~ /launchd_sim$/ && index($0, u) { print $1; found = 1 }')
  [[ -n $sim ]] || { sleep 20; return 0 }
  while (( EPOCHSECONDS - start < limit )); do
    cpu=$(ps -Ao ppid=,%cpu= | awk -v p="$sim" '$1 == p { s += $2 } END { printf "%.0f", s }')
    if (( cpu < most )); then
      (( ++quiet < 3 )) || { echo "  Simulator quiet after $(( EPOCHSECONDS - start )) s."; return 0 }
    else
      quiet=0
    fi
    sleep 2
  done
  echo "  Simulator still at ${cpu}% after $limit s; recording anyway." >&2
}
# drop_simulator <device> <udid>: after a take, deletes its clone, or puts a
# Simulator of yours back to how the takes start.
drop_simulator() {
  if [[ $2 == ${udids[$1]} ]]; then
    system_defaults "$2"
  else
    xcrun simctl shutdown "$2" >/dev/null 2>&1 || true
    xcrun simctl delete "$2" >/dev/null 2>&1 || true
  fi
}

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

# wait_unpaused: before a take, waits while $out/PAUSE is there, and then
# for the Mac to settle (the header says why).
wait_unpaused() {
  [[ -e $out/PAUSE ]] || return 0
  echo "Paused before the next take: delete $out/PAUSE to go on."
  while [[ -e $out/PAUSE ]]; do sleep 5; done
  echo "Going on."
  settle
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

# gate_take <device> <folder>: the shots of one take through the site's
# cadence gate, with held_shots' stills excused. "Late" isn't judged: with
# #vela's Moon held, a shot that's still but for the typing dots is mostly
# late by their own rhythm, so hitches and freezes decide. Sets, for each
# shot, shot_passed (1 or 0), shot_freezes and shot_longest (its longest
# freeze, in ms), and writes the times it froze at to <shot>.freezes.
gate_take() {
  local device=$1 dir=$2 f shot report line held=() times=()
  shot_passed=() shot_freezes=() shot_longest=()
  for f in "$dir"/*.mp4(N); do
    shot=${f:t:r} held=()
    if (( ${held_shots[(Ie)$shot]} )) && [[ -s $dir/$shot.sims ]]; then held=(--held "$dir/$shot.sims"); fi
    # --max-late 100: where the only motion is the typing dots, "late"
    # measures their rhythm, not choppiness; hitches and freezes still
    # catch a choppy shot.
    shot_passed[$shot]=1
    report=$(zsh "$root/website/scripts/video-tools/cadence.zsh" --max-late 100 "${held[@]}" "$f") || shot_passed[$shot]=0
    print -r -- "$device $report"
    shot_freezes[$shot]=0
    [[ ! $report =~ '([0-9]+) freezes' ]] || shot_freezes[$shot]=$match[1]
    times=() shot_longest[$shot]=0
    for line in ${(f)report}; do
      [[ $line =~ 'froze at ([0-9.]+) s \(([0-9]+) ms\)' ]] || continue
      times+=($match[1])
      (( match[2] <= shot_longest[$shot] )) || shot_longest[$shot]=$match[2]
    done
    print -rl -- $times >"$dir/$shot.freezes"
  done
}

# same_freezes <device> <test> <shot> <take>: whether the shot froze at the
# same moments (within 0.2 s) in this take and the two before it: a stall
# that comes with the flow itself (Vela's own, as a theme is applied or a
# conversation opens for the first time), which another take won't change.
same_freezes() {
  (( $4 >= 3 )) || return 1
  python3 -I -c '
import sys
takes = [[float(x) for x in open(p).read().split()] for p in sys.argv[1:]]
last = takes[-1]
sys.exit(0 if last and all(len(t) == len(last) and all(abs(a - b) <= 0.2 for a, b in zip(t, last)) for t in takes) else 1)
' "$out/takes/$1/$2-$(( $4 - 2 ))/$3.freezes" "$out/takes/$1/$2-$(( $4 - 1 ))/$3.freezes" \
    "$out/takes/$1/$2-$4/$3.freezes" 2>/dev/null
}

# run_device <device>: plays each test in a Simulator of its own while
# recording its shots, and again in a new one, up to VELA_PREVIEW_TAKES
# takes, while any of its shots hasn't passed in a take yet (the header says
# why). Each shot is its own recording, so each keeps its own best take:
# the first that passes, or else the one with the fewest freezes, and of
# those the one whose longest freeze is shortest. A shot
# that freezes at the same moments in three takes in a row isn't played for
# again: that stall is the flow's own, and is listed at the end.
run_device() {
  local device=$1 dir="$shots_dir/$1" takes=${VELA_PREVIEW_TAKES:-6} test take takedir markers
  local udid recorder_job tested f shot choppy=() recorded=() stale=() all=() settled=() left=()
  typeset -A best best_freezes best_longest verdict
  mkdir -p "$dir"
  for test in "${tests[@]}"; do
    stale=("$out/takes/$device/$test"-*(N))
    (( ! ${#stale} )) || rm -rf "${stale[@]}"
    best=() best_freezes=() best_longest=() verdict=()
    for take in {1..$takes}; do
      takedir="$out/takes/$device/$test-$take" markers="$out/takes/$device/$test-$take/markers.txt"
      mkdir -p "$takedir"
      : >"$markers"
      wait_unpaused
      take_simulator $device
      udid=$take_udid
      record "$udid" "$takedir" "$markers" &
      recorder_job=$!
      tested=1
      TEST_RUNNER_VELA_APP_PREVIEWS=1 TEST_RUNNER_VELA_VIDEO_MARKERS="$markers" \
        TEST_RUNNER_VELA_PREVIEW_PEEK="${VELA_PREVIEW_PEEK:-}" TEST_RUNNER_VELA_MOON_DATE="${VELA_MOON_DATE:-}" \
        xcodebuild -project "$root/Vela.xcodeproj" -scheme Vela-iOS \
        -configuration "$configuration" -destination "id=$udid" -derivedDataPath "$derived" \
        -resultBundlePath "$takedir/result.xcresult" "-only-testing:Vela-iOSUITests/AppPreviewTests/$test" \
        test-without-building >"$takedir/test.log" 2>&1 || tested=0
      print -r -- "- finished 0" >>"$markers"
      wait $recorder_job 2>/dev/null || true
      drop_simulator $device "$udid"
      recorded=("$takedir"/*.mp4(N))
      if (( ! tested )); then
        # A failed take's shots aren't kept: the test went wrong somewhere.
        echo "$device $test, take $take: the test failed (see $takedir/test.log)" >&2
        grep -E "error:|Test Case .* failed" "$takedir/test.log" | head -20 >&2 || true
        continue
      fi
      # A test for the other device skips, with no shots.
      (( ${#recorded} )) || break
      gate_take $device "$takedir"
      for shot in ${(k)shot_passed}; do
        [[ -z ${verdict[$shot]:-} ]] || continue
        if (( ${shot_passed[$shot]} )); then
          best[$shot]=$takedir verdict[$shot]=passed
          continue
        fi
        if [[ -z ${best_freezes[$shot]:-} ]] || (( shot_freezes[$shot] < best_freezes[$shot] )) ||
            (( shot_freezes[$shot] == best_freezes[$shot] && shot_longest[$shot] < best_longest[$shot] )); then
          best[$shot]=$takedir best_freezes[$shot]=$shot_freezes[$shot] best_longest[$shot]=$shot_longest[$shot]
        fi
        if same_freezes $device $test $shot $take; then verdict[$shot]=same; fi
      done
      all=(${(k)shot_passed}) settled=(${(k)verdict})
      left=(${all:|settled})
      (( ${#left} )) || break
      (( take == takes )) || echo "$device $test: ${(j:, :)left} choppy in take $take; playing it again in a new Simulator."
    done
    for shot in ${(k)best}; do
      rm -f "$dir/$shot".{mp4,times,sims}
      cp "${best[$shot]}/$shot".{mp4,times} "$dir/"
      [[ ! -f ${best[$shot]}/$shot.sims ]] || cp "${best[$shot]}/$shot.sims" "$dir/"
      case ${verdict[$shot]:-} in
        passed) ;;
        same) choppy+=("$shot (froze at the same moments in 3 takes; kept ${best[$shot]:t}, ${best_freezes[$shot]} freezes, the longest ${best_longest[$shot]} ms)") ;;
        *) choppy+=("$shot (no smooth take in $takes; kept ${best[$shot]:t}, ${best_freezes[$shot]} freezes, the longest ${best_longest[$shot]} ms)") ;;
      esac
    done
  done
  (( ${#choppy} == 0 )) || print -rl -- "$device, still choppy:" "  "${^choppy} >&2
}

mkdir -p "$out"
settle
for device in "${devices[@]}"; do
  if [[ -n ${VELA_PREVIEW_PARALLEL:-} ]]; then
    run_device $device &
    jobs_started+=($!)
  else
    run_device $device
  fi
done
wait
jobs_started=()

[[ -n ${VELA_PREVIEW_NO_COMPOSE:-} ]] || compose
