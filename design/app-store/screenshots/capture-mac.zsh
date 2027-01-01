# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# The Mac's captures for render.sh (sourced, not run): capture_mac builds
# Vela (Release) unless render.sh was given --app, then renders each of
# frames.mjs's Mac screens with scripts/demo-screenshot.sh, offscreen and
# without taking the focus, into $captures/mac/<NN>-<theme>.png (and
# <NN>-<theme>-window.png for a Settings pane drawn over the main window).
#
# The app is captured as a copy with a bundle ID of its own
# (io.github.r3volution11.Vela.app-store-shots, signed ad hoc with the
# build's entitlements), so it never shares one with the Vela you use: it
# gets its own sandbox container, Siri, Shortcuts and Spotlight never see
# two Velas, and a launch that macOS holds back for Vela (while an update
# installs, say) doesn't hold it back. Neither the copy nor the Release
# build this made is left behind: a second app with Vela's bundle ID, or
# a second "Vela", confuses Siri, Shortcuts and Spotlight.
#
# A main window is captured at the size layout.json gives the screen under
# the band, in points: demo-screenshot.sh's --size is the window's content,
# without its title bar, so the first capture measures the title bar and
# the rest are sized for it. Each capture is checked to be exactly the size
# asked for, at 2×. Runs VELA_SHOT_JOBS captures at a time (default 3).
# Uses render.sh's $root, $here, $captures, $clock, $mac_app and helpers.

typeset -gi mac_title_bar=32   # points; measured by the first capture

# mac_shot <file> <kind> <theme> <size> <content size> <test> [demo args…]
mac_shot() {
  local file=$1 kind=$2 theme=$3 size=$4
  shift 6
  local width=${size%x*} height=${size#*x}
  local select=(--select "#vela")
  (( ${argv[(Ie)--select]} )) && select=()
  local png="$captures/mac/$file.png"
  local tries=0 actual
  while true; do
    # --demo-moon-today: #vela's moon GIF holds the real Moon's phase on the
    # demo's date (or VELA_MOON_DATE's), as on iPhone and iPad and in the
    # website's screenshots ($moon, render.sh).
    if ! "$root/scripts/demo-screenshot.sh" "$mac_app" "$png" --size "${width}x$(( height - mac_title_bar ))" \
        --snapshot-delay 8 --demo-clock "$clock" "${moon[@]}" --theme "$(theme_name "$theme")" --preset modern \
        --edition app-store "${select[@]}" "$@" >/dev/null; then
      echo "mac/$file: no snapshot" >&2
      return 1
    fi
    actual=($(sips -g pixelWidth -g pixelHeight "$png" | awk '/pixel(Width|Height)/ { print $2 }'))
    if (( actual[1] == width * 2 && actual[2] == height * 2 )); then
      printf '  %-22s %s × %s\n' "mac/$file.png" "$actual[1]" "$actual[2]"
      return 0
    fi
    # The title bar isn't the height assumed: size for it, and again.
    if (( ++tries > 2 || actual[1] != width * 2 )); then
      echo "mac/$file: $actual[1] × $actual[2], not $(( width * 2 )) × $(( height * 2 ))" >&2
      return 1
    fi
    mac_title_bar=$(( mac_title_bar + actual[2] / 2 - height ))
  done
}

capture_mac() {
  local built=""
  if [[ -z $mac_app ]]; then
    step "Building Vela for the Mac (Release)"
    if ! xcodebuild -project "$root/Vela.xcodeproj" -scheme Vela -configuration Release \
        -destination 'platform=macOS' -derivedDataPath "$root/build/app-store/DerivedData-mac" -quiet build \
        >"$captures/mac-build.log" 2>&1; then
      grep -E "error:|BUILD FAILED" "$captures/mac-build.log" | head -40 >&2 || true
      echo "The Mac build failed; its log is $captures/mac-build.log." >&2
      return 1
    fi
    mac_app="$root/build/app-store/DerivedData-mac/Build/Products/Release/Vela.app"
    built=$mac_app
  fi
  [[ -x "$mac_app/Contents/MacOS/Vela" ]] || { echo "No Vela app at $mac_app" >&2; return 1 }
  # The copy with its own bundle ID (see above).
  local copy="$root/build/app-store/mac-app/Vela.app" entitlements="$captures/mac-entitlements.plist"
  if [[ ${mac_app:A} == ${copy:A} ]]; then
    echo "Give --app the Vela you built, not the copy in build/app-store/mac-app." >&2
    return 1
  fi
  rm -rf "${copy:h}"
  mkdir -p "${copy:h}"
  ditto "$mac_app" "$copy"
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier io.github.r3volution11.Vela.app-store-shots" "$copy/Contents/Info.plist"
  codesign -d --entitlements - --xml "$mac_app" >"$entitlements" 2>/dev/null
  if ! codesign --force --sign - --options runtime --entitlements "$entitlements" "$copy" 2>"$captures/mac-sign.log"; then
    cat "$captures/mac-sign.log" >&2
    echo "Couldn't sign the copy of Vela for the screenshots." >&2
    return 1
  fi
  # The Release build itself isn't needed again (the next run builds it).
  [[ -n $built ]] && rm -rf "$built"
  mac_app=$copy
  step "Capturing the Mac"
  rm -rf "$captures/mac"
  mkdir -p "$captures/mac"
  local lines=("${(@f)$(capture_list mac)}") line words failures="$captures/mac/.failed"
  local -a pids
  : >"$failures"
  # The first alone, so the title bar is measured once for the rest.
  words=(${(Q)${(z)lines[1]}})
  mac_shot "${words[@]}" || echo "${words[1]}" >>"$failures"
  for line in "${lines[@]:1}"; do
    words=(${(Q)${(z)line}})
    while (( ${#jobstates} >= ${VELA_SHOT_JOBS:-3} )); do sleep 0.2; done
    { mac_shot "${words[@]}" || echo "${words[1]}" >>"$failures" } &
  done
  wait
  rm -rf "${copy:h}"
  if [[ -s $failures ]]; then
    echo "Mac captures not made: $(tr '\n' ' ' <"$failures")" >&2
    return 1
  fi
  rm -f "$failures"
}
