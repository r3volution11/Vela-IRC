# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# The iPhone's and iPad's captures for render.sh (sourced, not run), as
# website/scripts/screenshots-ios.sh takes the site's:
#
# - Builds Vela for the Simulator (Debug, named "Vela" as the App Store's
#   is) into build/app-store/DerivedData-ios.
# - Makes Simulators of its own on the newest iOS runtime (27.2 when it's
#   there): an iPhone 17 Pro Max, whose screen is the App Store's 1320 ×
#   2868, and an iPad Pro 13-inch, turned to landscape (2752 × 2064) and set
#   to Full Screen Apps. They're deleted when the run ends, however it
#   ends. It never opens Simulator.app or touches any other Simulator.
# - Fixes the status bar at 9:41 with full bars and a full battery, sets
#   the Simulator's appearance to the theme, and launches the demo with
#   its clock at 9:41, Vela Night or Vela Day and the Modern preset. A
#   frame's content size (the largest accessibility text, say) is set
#   for its shot alone.
# - Shots that need a touch (Activity under the bell) are
#   Vela-iOSUITests/WebsiteScreenshotTests', taken after the others.
# - An iPhone shot that shows the Dynamic Island, which the Simulator draws
#   now and then, is taken again, and the top left corner its screenshots
#   round off in black is squared like the others (png.swift).
#
# - Never lets a Simulator crash-loop: it boots one only while the
#   runtime's files are there (a runtime's disk image can be away for a
#   while, being mounted again, and a Simulator booted then has SpringBoard
#   crash every few seconds, with a "quit unexpectedly" dialog on the Mac
#   each time), checks that SpringBoard comes up and stays up, and from
#   then on looks every two seconds for a crash. If there's one, the
#   Simulator is shut down at once and the run stops.
#
# Writes $captures/<device>/<NN>-<theme>.png, each checked to be the
# screen's full size. Uses render.sh's $root, $here, $captures and $clock.

zmodload zsh/datetime

# The Simulators this run made, deleted by ios_cleanup.
typeset -ga ios_created ios_jobs
# The runtime they run, and when they were first booted.
typeset -g ios_runtime="" ios_booted_at=0

ios_cleanup() {
  (( ${#ios_jobs} )) && kill "${ios_jobs[@]}" 2>/dev/null
  ios_jobs=()
  local udid
  for udid in "${ios_created[@]}"; do
    xcrun simctl shutdown "$udid" >/dev/null 2>&1
    xcrun simctl delete "$udid" >/dev/null 2>&1
  done
  ios_created=()
}

# ios_runtime_ready: whether the runtime's files are there now, its
# shared cache included.
ios_runtime_ready() {
  local runtime_root
  runtime_root=$(xcrun simctl list runtimes -j | python3 -I -c '
import json, sys
wanted = sys.argv[1]
for runtime in json.load(sys.stdin)["runtimes"]:
    if runtime["identifier"] == wanted:
        print(runtime.get("runtimeRoot", ""))
' "$ios_runtime")
  [[ -n $runtime_root && -d "$runtime_root/System/Library/Caches/com.apple.dyld" ]]
}

# ios_springboard <udid>: SpringBoard's process id, or nothing while it
# isn't running.
ios_springboard() {
  xcrun simctl spawn "$1" launchctl list 2>/dev/null | awk '$3 == "com.apple.SpringBoard" && $1 ~ /^[0-9]+$/ { print $1 }'
}

# ios_crashed <udid>: whether SpringBoard crashed on it since the run's
# Simulators were booted (its crash reports name the Simulator).
ios_crashed() {
  local reports=(~/Library/Logs/DiagnosticReports/SpringBoard-*.ips(N.ms-$(( EPOCHSECONDS - ios_booted_at + 5 ))))
  (( ${#reports} )) && grep -lq -- "$1" "${reports[@]}"
}

# ios_stop <udid> <why>: shuts a Simulator down at once, and says why.
ios_stop() {
  xcrun simctl shutdown "$1" >/dev/null 2>&1
  echo "Simulator $1: $2. Shut it down; nothing more is taken on it." >&2
}

# ios_boot <udid>: boots it, if the runtime is ready, and waits until
# SpringBoard is up and stays up for ten seconds. Shuts it down at once if
# SpringBoard crashes or doesn't come up in two minutes.
ios_boot() {
  local udid=$1 waiter waited=0 first second
  if ! ios_runtime_ready; then
    echo "The iOS runtime's files aren't there just now (its disk image may be being mounted again): not booting $udid. Try again in a few minutes." >&2
    return 1
  fi
  (( ios_booted_at )) || ios_booted_at=$EPOCHSECONDS
  xcrun simctl boot "$udid" || return 1
  xcrun simctl bootstatus "$udid" -b >/dev/null 2>&1 &
  waiter=$!
  while kill -0 $waiter 2>/dev/null; do
    if ios_crashed "$udid"; then
      kill $waiter 2>/dev/null
      ios_stop "$udid" "SpringBoard crashed as it booted"
      return 1
    fi
    if (( ++waited > 120 )); then
      kill $waiter 2>/dev/null
      ios_stop "$udid" "it didn't finish booting in two minutes"
      return 1
    fi
    sleep 1
  done
  first=$(ios_springboard "$udid")
  sleep 10
  second=$(ios_springboard "$udid")
  if [[ -z $first || $first != "$second" ]] || ios_crashed "$udid"; then
    ios_stop "$udid" "SpringBoard isn't staying up (it was ${first:-not running}, then ${second:-not running})"
    return 1
  fi
}

# ios_png <file>: Swift's PNG helper, png.swift.
ios_png() { swift "$here/png.swift" "$@" }

# ios_status_time <udid>: the status bar's 9:41, on the day the site's
# shots use. The iPad shows the date too, and gets its weekday right only
# just after an override of the time alone, so it's set again before each
# iPad shot.
ios_status_time() {
  local time=${(l:5::0:)clock} offset   # 09:41
  offset=$(date -j -f '%Y-%m-%d %H:%M' "2026-12-09 $time" +%z)
  xcrun simctl status_bar "$1" override --time "2026-12-09T${time}:00.000$offset"
}

ios_status_bar() {
  xcrun simctl status_bar "$1" override \
    --batteryState discharging --batteryLevel 100 --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --operatorName ''
  ios_status_time "$1"
}

# ios_island <png>: whether an iPhone shot shows the Dynamic Island, a
# black pill at the middle of the status bar, where Vela's background is
# never black.
ios_island() {
  local width
  width=$(sips -g pixelWidth "$1" | awk '/pixelWidth/ { print $2 }')
  local rgb=($(ios_png pixel "$1" $(( width / 2 )) $(( 95 * width / 1206 ))))
  (( rgb[1] <= 4 && rgb[2] <= 4 && rgb[3] <= 4 ))
}

# ios_size_ok <png> <device>: the screen's full size, the right way up.
ios_size_ok() {
  local size=($(sips -g pixelWidth -g pixelHeight "$1" | awk '/pixel(Width|Height)/ { print $2 }'))
  case $2 in
    iphone) [[ "$size[1]x$size[2]" == 1320x2868 ]] ;;
    ipad) [[ "$size[1]x$size[2]" == 2752x2064 ]] ;;
  esac
}

# ios_shot <device> <udid> <file> <kind> <theme> <size> <content size> <test> [demo args…]
ios_shot() {
  local device=$1 udid=$2 file=$3 theme=$5 content=$7
  shift 8
  local png="$captures/$device/$file.png"
  if ios_crashed "$udid"; then
    ios_stop "$udid" "SpringBoard crashed during the run"
    return 2
  fi
  local select=(--select "#vela")
  (( ${argv[(Ie)--select]} )) && select=()
  xcrun simctl ui "$udid" appearance "$([[ $theme == day ]] && echo light || echo dark)"
  [[ $content != - ]] && xcrun simctl ui "$udid" content_size "$content"
  local ok=1
  # --demo-moon-today: #vela's moon GIF holds the real Moon's phase on the
  # demo's date (or VELA_MOON_DATE's), not whichever frame was playing, so
  # every frame of a run shows the same Moon, as the website's screenshots
  # do ($moon, render.sh).
  if xcrun simctl launch --terminate-running-process "$udid" "$ios_bundle" \
      --demo --demo-clock "$clock" "${moon[@]}" --theme "$(theme_name "$theme")" --preset modern "${select[@]}" "$@" >/dev/null; then
    sleep "${VELA_SHOT_SETTLE:-12}"
    [[ $device == ipad ]] && { ios_status_time "$udid"; sleep 1.5 }
    xcrun simctl io "$udid" screenshot "$png" >/dev/null 2>&1 || ok=0
  else
    ok=0
  fi
  local tries=0
  while (( ok )) && [[ $device == iphone ]] && ios_island "$png" && (( ++tries <= 10 )); do
    sleep 1
    xcrun simctl io "$udid" screenshot "$png" >/dev/null 2>&1
  done
  # The text size goes back only once the shot's taken.
  [[ $content != - ]] && xcrun simctl ui "$udid" content_size large
  if (( ! ok )); then
    echo "$device/$file: no screenshot from the Simulator" >&2
    return 1
  fi
  [[ $device == iphone ]] && ios_png square-corner "$png"
  if ! ios_size_ok "$png" "$device"; then
    echo "$device/$file: not the screen's full size, the right way up" >&2
    return 1
  fi
  printf '  %-26s\n' "$device/$file.png"
}

# ios_tests <test> [shot…]: runs one of WebsiteScreenshotTests' tests on
# the Simulators the shots are for, saving the screenshots it attaches as
# $work/<shot>-take<n>.png.
ios_tests() {
  local test=$1
  shift
  local result="$ios_work/tests-$test.xcresult" destinations=() keeper=""
  if [[ $test == testShots ]]; then
    (( ${argv[(I)iphone-*]} )) && destinations+=(-destination "id=$ios_iphone")
    (( ${argv[(I)ipad-*]} )) && destinations+=(-destination "id=$ios_ipad")
  else
    destinations=(-destination "id=$ios_ipad")
  fi
  if [[ -n $ios_ipad ]]; then
    { while true; do ios_status_time "$ios_ipad" 2>/dev/null; sleep 2; done } &
    keeper=$!
    ios_jobs+=($keeper)
  fi
  rm -rf "$result"
  if ! TEST_RUNNER_VELA_WEBSITE_SCREENSHOTS=1 TEST_RUNNER_VELA_WEBSITE_SHOTS="$*" TEST_RUNNER_VELA_MOON_DATE="${VELA_MOON_DATE:-}" xcodebuild -project "$root/Vela.xcodeproj" \
      -scheme Vela-iOS -configuration Debug "${destinations[@]}" -derivedDataPath "$ios_derived" \
      -resultBundlePath "$result" "-only-testing:Vela-iOSUITests/WebsiteScreenshotTests/$test" \
      test-without-building >"$ios_work/tests-$test.log" 2>&1; then
    grep -E "error:|failed|Test Case .* (failed|skipped)" "$ios_work/tests-$test.log" | head -30 >&2
    cp "$ios_work/tests-$test.log" "$captures/ios-tests-$test.log"
    echo "(Its log is $captures/ios-tests-$test.log.)" >&2
  fi
  if [[ -n $keeper ]]; then
    kill "$keeper" 2>/dev/null
    ios_jobs=(${ios_jobs:#$keeper})
  fi
  [[ -d $result ]] || return 0
  xcrun xcresulttool export attachments --path "$result" --output-path "$ios_work/attachments-$test" >/dev/null 2>&1 &&
    [[ -f $ios_work/attachments-$test/manifest.json ]] || return 0
  python3 -I -c '
import json, os, shutil, sys
folder, work = sys.argv[1:]
for test in json.load(open(os.path.join(folder, "manifest.json"))):
    for attachment in test["attachments"]:
        name = attachment["suggestedHumanReadableName"].rsplit("_", 2)[0]
        shutil.copy(os.path.join(folder, attachment["exportedFileName"]), os.path.join(work, name + ".png"))
' "$ios_work/attachments-$test" "$ios_work"
}

# ios_device_job <device> <udid>: the device's launch shots.
ios_device_job() {
  local device=$1 udid=$2 line words failed=0
  # A first launch, unkept, so the shots don't wait for a cold start or
  # for the demo's images to download.
  xcrun simctl ui "$udid" appearance dark
  xcrun simctl launch --terminate-running-process "$udid" "$ios_bundle" --demo --demo-clock "$clock" "${moon[@]}" \
    --theme "Vela Night" --preset modern >/dev/null
  sleep $(( ${VELA_SHOT_SETTLE:-12} + 8 ))
  local result
  for line in "${(@f)$(capture_list "$device")}"; do
    words=(${(Q)${(z)line}})
    [[ ${words[2]} == launch ]] || continue
    ios_shot "$device" "$udid" "${words[@]}" && continue
    result=$?
    echo "$device/${words[1]}" >>"$ios_work/failed"
    failed=1
    # The Simulator's down: nothing more on it.
    (( result == 2 )) && break
  done
  return $failed
}

# capture_ios <device…>: iphone, ipad or both.
capture_ios() {
  local devices=("$@") runtime iphone_type ipad_type
  ios_work="$(mktemp -d -t vela-app-store-ios)"
  ios_derived="$root/build/app-store/DerivedData-ios"
  ios_iphone="" ios_ipad=""
  trap 'ios_cleanup; rm -rf "$ios_work"' EXIT
  trap 'exit 130' INT TERM HUP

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
iphone = next((t["identifier"] for t in types["devicetypes"] if t["name"] == "iPhone 17 Pro Max"), "")
pads = [t for t in types["devicetypes"] if re.fullmatch(r"iPad Pro 13-inch \(M(\d+)\)", t["name"])]
ipad = max(pads, key=lambda t: int(re.search(r"M(\d+)", t["name"]).group(1)))["identifier"] if pads else ""
print(runtime or "-", iphone or "-", ipad or "-")
')
  [[ $runtime != - ]] || { echo "No iOS Simulator runtime. Install one in Xcode → Settings → Components." >&2; return 1 }
  [[ $iphone_type != - && $ipad_type != - ]] || { echo "This Xcode has no iPhone 17 Pro Max or iPad Pro 13-inch Simulator." >&2; return 1 }

  ios_runtime=$runtime
  step "Making Simulators (${runtime##*.})"
  if (( ${devices[(Ie)iphone]} )); then
    ios_iphone=$(xcrun simctl create "Vela App Store iPhone ($$)" "$iphone_type" "$runtime")
    ios_created+=("$ios_iphone")
  fi
  if (( ${devices[(Ie)ipad]} )); then
    ios_ipad=$(xcrun simctl create "Vela App Store iPad ($$)" "$ipad_type" "$runtime")
    ios_created+=("$ios_ipad")
  fi
  local udid
  for udid in "${ios_created[@]}"; do ios_boot "$udid" || return 1; done

  step "Building Vela for the Simulator"
  if ! xcodebuild -project "$root/Vela.xcodeproj" -scheme Vela-iOS -configuration Debug \
      -destination "id=${ios_created[1]}" -derivedDataPath "$ios_derived" \
      INFOPLIST_KEY_CFBundleDisplayName=Vela build-for-testing >"$ios_work/build.log" 2>&1; then
    grep -E "error:|BUILD FAILED" "$ios_work/build.log" | head -40 >&2
    cp "$ios_work/build.log" "$captures/ios-build.log"
    echo "The iOS build failed; its log is $captures/ios-build.log." >&2
    return 1
  fi
  local product="$ios_derived/Build/Products/Debug-iphonesimulator/Vela.app"
  ios_bundle=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$product/Info.plist")

  for udid in "${ios_created[@]}"; do
    if [[ $udid == "$ios_ipad" ]]; then
      # Full Screen Apps, so Vela fills the screen with no window corner.
      # SpringBoard reads it as it starts, so the iPad starts again.
      xcrun simctl spawn "$udid" defaults write com.apple.springboard SBMedusaMultitaskingEnabled -bool false
      xcrun simctl shutdown "$udid"
      ios_boot "$udid" || return 1
    fi
    xcrun simctl install "$udid" "$product"
    ios_status_bar "$udid"
  done

  # From here on, a crash shuts its Simulator down within two seconds.
  {
    while true; do
      for udid in "${ios_created[@]}"; do
        if [[ ! -e $ios_work/stopped-$udid ]] && ios_crashed "$udid"; then
          ios_stop "$udid" "SpringBoard crashed during the run"
          touch "$ios_work/stopped-$udid"
        fi
      done
      sleep 2
    done
  } &
  ios_jobs+=($!)

  local device
  for device in "${devices[@]}"; do
    rm -rf "$captures/$device"
    mkdir -p "$captures/$device"
  done

  if [[ -n $ios_ipad ]]; then
    step "Turning the iPad to landscape"
    if ios_crashed "$ios_ipad"; then
      ios_stop "$ios_ipad" "SpringBoard crashed during the run"
      return 1
    fi
    xcrun simctl ui "$ios_ipad" appearance dark
    ios_tests testTurnIPadToLandscape
    local orientation
    orientation=$(xcrun simctl io "$ios_ipad" enumerate 2>/dev/null | awk -F': ' '/UI Orientation/ { print $2; exit }')
    if [[ $orientation != Landscape* ]]; then
      echo "The iPad didn't turn to landscape (it's $orientation)." >&2
      return 1
    fi
  fi

  step "Capturing ${(j: and :)devices}"
  : >"$ios_work/failed"
  local device_jobs=()
  [[ -n $ios_iphone ]] && { ios_device_job iphone "$ios_iphone" & device_jobs+=($!) }
  [[ -n $ios_ipad ]] && { ios_device_job ipad "$ios_ipad" & device_jobs+=($!) }
  ios_jobs+=($device_jobs)
  wait $device_jobs
  ios_jobs=(${ios_jobs:|device_jobs})

  # Then the shots that need a touch: <device>-<test shot> for each.
  local tests=() files=() line words
  for device in "${devices[@]}"; do
    for line in "${(@f)$(capture_list "$device")}"; do
      words=(${(Q)${(z)line}})
      [[ ${words[2]} == test ]] || continue
      tests+=("$device-${words[6]}")
      files+=("$device/${words[1]}")
    done
  done
  for udid in "${ios_created[@]}"; do
    if ios_crashed "$udid"; then
      ios_stop "$udid" "SpringBoard crashed during the run"
      return 1
    fi
  done
  if (( ${#tests} )); then
    step "Taking ${#tests} shots in WebsiteScreenshotTests"
    ios_tests testShots "${tests[@]}"
    # Once more for any that didn't come: a touch can miss on a busy Mac.
    local missing=() name found
    for name in "${tests[@]}"; do
      found=("$ios_work/$name"-take<->.png(N))
      (( ${#found} )) || missing+=("$name")
    done
    if (( ${#missing} )); then
      step "Again for ${(j:, :)missing}"
      ios_tests testShots "${missing[@]}"
    fi
    local i take takes
    for i in {1..${#tests}}; do
      device=${files[i]%%/*}
      takes=("$ios_work/${tests[i]}"-take<->.png(Nn))
      if (( ! ${#takes} )); then
        echo "${files[i]}: WebsiteScreenshotTests took no screenshot" >&2
        echo "${files[i]}" >>"$ios_work/failed"
        continue
      fi
      take=${takes[1]}
      if [[ $device == iphone ]]; then
        for take in "${takes[@]}"; do ios_island "$take" || break; done
        ios_island "$take" && take=${takes[1]}
      fi
      # A landscape iPad's is stored portrait, turned by its EXIF.
      ios_png upright "$take" "$captures/${files[i]}.png"
      [[ $device == iphone ]] && ios_png square-corner "$captures/${files[i]}.png"
      if ! ios_size_ok "$captures/${files[i]}.png" "$device"; then
        echo "${files[i]}: not the screen's full size, the right way up" >&2
        echo "${files[i]}" >>"$ios_work/failed"
        continue
      fi
      printf '  %-26s\n' "${files[i]}.png"
    done
  fi

  local failures=$(<"$ios_work/failed")
  ios_cleanup
  rm -rf "$ios_work"
  trap - EXIT INT TERM HUP
  if [[ -n $failures ]]; then
    echo "iOS captures not made: ${failures//$'\n'/ }" >&2
    return 1
  fi
}
