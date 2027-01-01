#!/bin/zsh
# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# The takes of the Mac App Store previews, run inside the macOS VM by
# previews-mac.sh (never on your own Mac: it drives the real pointer and
# keyboard). Each take launches Vela Dev's demo as the Mac App Store
# edition, in a 1280×640-point window, records that part of the screen
# with screencapture while vinput (website/scripts/video-tools) clicks and
# types like a person, and leaves:
#
#   <out.mov>          the recording, 2560×1280 pixels at 2x
#   <out.mov>.length   how long it really ran, in seconds (a recording has
#                      frames only where the screen changed)
#   <out.mov>.marks    "<name> <seconds>" for moments previews-mac.sh cuts
#                      at, counted from the start of the recording
#   <out.mov>.inputs   "<seconds> <kind>" for every input vinput sent while
#                      recording (a mouse button's down and up, a key, a
#                      typed character, a scroll's start), counted the same
#                      way, and last the pointer's three jumps in the frame
#                      that end every take ("<seconds> sync <x> <y>", in
#                      points from the frame's corner), for the gate:
#                      previews-mac.sh finds the jumps in the frames, puts
#                      the inputs on the recording's own clock and gives
#                      them to cadence.zsh --inputs
#
# The marks and inputs count from when screencapture was started, and its
# first frame comes about a tenth of a second later (0.08-0.13 s in the
# VM, different in each take), so a moment shows in the recording about
# that much before its mark. The cuts were timed on the marks as they are;
# the inputs, which the gate needs to the frame, are put right by the
# jumps.
#
#   zsh mac-takes.zsh <take> <out.mov>
#   zsh mac-takes.zsh list
#
# The pace is a first-time viewer's (Doug, Dec 12: "make sure you're doing
# things with enough time for people to see what needs to be done"): each
# take starts still for long enough that its shot's transition in is over
# a good beat before anything moves; keys and clicks come about 0.7 s
# apart, typing about 7 characters a second, and the pointer glides at a
# pace the eye can follow; and every result (a palette opening, a summary,
# a theme) holds 1.2–1.6 s before the next step, or before the transition
# out, which previews-mac.sh starts no earlier than that.
#
# The VM's settings for recording (Reduce Motion off, the Dock hidden, the
# screen at 1440×900 points) come from website/scripts/video-tools/
# mac-flows.zsh setup, which previews-mac.sh runs first and undoes last.
set -uo pipefail
zmodload zsh/datetime

tools=${0:A:h}
V=$tools/vinput
app=$tools/app/"Vela Dev.app"
frame=(80 100 1280 640)            # what's recorded: the main window, x y w h
outside=(720 860)                  # where the pointer waits, out of the frame
sync_at=(1320 700 1300 690)        # where it jumps as a take ends (finish), to
                                   # and fro: near the frame's far corner

# The pace.
lead=1.6                           # still, from the start of a recording: a shot
                                   # that starts there with a 0.7 s wipe has
                                   # 0.9 s of still screen once it's in
beat=0.7                           # between key presses or clicks
per_key=0.11                       # typing: vinput adds 40 ms a key, so about
                                   # 7 characters a second
glide=0.8                          # the pointer's way to what it clicks

# MARK: Helpers

# launch [demo args…]: Vela Dev's demo, fresh, as the Mac App Store
# edition with the Modern preset at 9:41, its window filling the frame.
# Vela Night unless the arguments pick a theme or theme switching.
launch() {
  quit_vela
  # Settings opens on the pane it showed last (Vela.settingsPane): on
  # Presets, its first, in every take, so that `settings` finds the pane's
  # row in the sidebar, not a button of the same name in the pane left
  # showing (Advanced's categories: Accessibility, iCloud Sync).
  defaults delete io.github.r3volution11.Vela.dev Vela.settingsPane 2>/dev/null || true
  local theme=(--theme "Vela Night")
  [[ " $* " == *" --theme "* || " $* " == *appearance.switching* ]] && theme=()
  launched_at=$EPOCHREALTIME
  # #vela's Moon GIF holds the real Moon's phase (--demo-moon-today), as
  # in the site's screenshots, rather than running through a month every
  # 2 s; VELA_MOON_DATE=2026-12-31 holds that day's (--demo-moon-date). Now and then Launch Services answers a quit app's relaunch with
  # -600 (no such process): once more, a moment later.
  open -a "$app" --args --demo --demo-clock 9:41 --demo-moon-today ${VELA_MOON_DATE:+--demo-moon-date} ${VELA_MOON_DATE:-} --edition app-store --preset modern "${theme[@]}" "$@" ||
    { sleep 1.5; open -a "$app" --args --demo --demo-clock 9:41 --demo-moon-today ${VELA_MOON_DATE:+--demo-moon-date} ${VELA_MOON_DATE:-} --edition app-store --preset modern "${theme[@]}" "$@" }
  local i
  for i in {1..80}; do
    osascript -e 'tell application "System Events" to tell process "Vela" to get name of window 1' >/dev/null 2>&1 && break
    sleep 0.25
  done
  sleep 0.5
  place 1 "${frame[@]}"
  # Let the demo's images and link cards load. The message list lays
  # itself out again for its new size only when something moves over it,
  # so the pointer passes over it first, not while recording.
  sleep 3
  $V move 700 450 0.3
  sleep 0.5
  $V move $outside 0.3
  sleep ${settle:-4}
}

quit_vela() {
  pkill -x Vela 2>/dev/null || true
  local i
  for i in {1..50}; do pgrep -x Vela >/dev/null || break; sleep 0.1; done
}

# place <index or title> <x> <y> <w> <h>: a window's place and size (set
# one at a time: System Events refuses both at once).
place() {
  local target="window $1"
  [[ $1 != <-> ]] && target="window \"$1\""
  osascript -e "tell application \"System Events\" to tell process \"Vela\" to set position of $target to {$2, $3}" >/dev/null
  osascript -e "tell application \"System Events\" to tell process \"Vela\" to set size of $target to {$4, $5}" >/dev/null
}

# wait_window <title, or the start of one>: until Vela has that window.
wait_window() {
  local i
  for i in {1..40}; do
    osascript -e 'tell application "System Events" to tell process "Vela" to get name of every window' 2>/dev/null | grep -q -- "$1" && return 0
    sleep 0.25
  done
  echo "$take: no window \"$1\"" >&2
  return 1
}

# window_named <start of a title>: its full title.
window_named() {
  osascript -e 'tell application "System Events" to tell process "Vela" to get name of every window' |
    tr ',' '\n' | sed 's/^ //' | grep -m1 -- "$1"
}

# settings <pane title> [x y w h]: Settings on that pane, in the frame (or
# where given).
settings() {
  local pane=$1; shift
  local where=(${@:-${frame[@]}})
  $V key cmd+,
  wait_window "Vela Settings" || return 1
  sleep 0.5
  place "$(window_named 'Vela Settings')" "${where[@]}"
  $V click-el "$pane" --role AXButton --window 1
  sleep 1
}

recorder= started_at=
# record: starts recording the frame, with the pointer and its clicks,
# and holds still for the lead.
record() {
  rm -f "$out" "$out.marks" "$out.inputs" "$out.inputs.wall"
  : >"$out.marks"
  : >"$out.inputs.wall"
  export VINPUT_LOG=$out.inputs.wall   # vinput notes each input's time there
  screencapture -x -v -k -R"${(j:,:)frame}" "$out" &
  recorder=$! started_at=$EPOCHREALTIME
  sleep $lead
}

# mark <name>: notes this moment, for previews-mac.sh to cut at.
mark() {
  printf '%s %.3f\n' "$1" $(( EPOCHREALTIME - started_at )) >>"$out.marks"
}

# finish [seconds]: holds still, then stops recording, noting how long it
# really ran. After that, past the end of any shot cut from the take, the
# pointer jumps in the frame three times, 0.6 s apart (vinput sync), for
# the gate to line the inputs up with the frames: each shows on the next
# frame the recorder takes, up to a 60 Hz tick later, so the one that
# shows soonest after it's sent is the truest.
finish() {
  sleep ${1:-1.5}
  print -r -- $(( EPOCHREALTIME - started_at )) >"$out.length"
  local jump
  for jump in 1 2 3; do
    sleep 0.6
    if (( jump == 2 )); then $V sync $sync_at[3,4]; else $V sync $sync_at[1,2]; fi
  done
  sleep 0.4
  kill -INT $recorder 2>/dev/null || true
  wait $recorder 2>/dev/null || true
  recorder=
  unset VINPUT_LOG
  # The jumps' points, from the frame's corner.
  awk -v s=$started_at -v fx=$frame[1] -v fy=$frame[2] -v ax=$sync_at[1] -v ay=$sync_at[2] \
      -v bx=$sync_at[3] -v by=$sync_at[4] '
    { printf "%.3f %s", $1 - s, $2 }
    $2 == "sync" { jumps++; printf " %d %d", (jumps == 2 ? bx : ax) - fx, (jumps == 2 ? by : ay) - fy }
    { printf "\n" }' "$out.inputs.wall" >"$out.inputs"
  rm -f "$out.inputs.wall"
  sleep 0.5
}

hold() { sleep $1 }
away() { $V move $outside ${1:-0.5} }   # the pointer out of the frame

# to <label> [element options]: the pointer glides to an element at the
# pace the eye can follow (vinput's own glides are quicker), leaving its
# point in $at. --offset dx,dy moves the point from the element's center.
at=()
to() {
  local dx=0 dy=0 rect i
  for (( i = 1; i < $#; i++ )); do
    [[ $argv[i] == --offset ]] && IFS=, read -r dx dy <<<"$argv[i+1]"
  done
  rect=($($V wait-el "$@")) && (( $#rect == 4 )) || { echo "$take: no element \"$1\"" >&2; return 1 }
  at=($(printf '%.0f' $(( rect[1] + rect[3] / 2.0 + dx ))) $(printf '%.0f' $(( rect[2] + rect[4] / 2.0 + dy ))))
  $V move $at $glide
}

# tap <label> [element options]: glides there, rests a moment, clicks.
tap() {
  to "$@" || return 1
  $V click $at
}

# still [demo args…]: a state, nothing moving, for $still_for seconds
# after the lead.
still() {
  launch "$@"
  record
  finish ${still_for:-2.2}
}

# MARK: 1. Make It Yours

# Tiles, 2.5's headline: from #vela, Split Right (⌘D) and #swift typed
# into the new tile, Split Down (⇧⌘D) and #vela-offtopic under it, then
# ⌘1 back to #vela's tile and Split Down again for marisol: a grid of
# four. Without the member list, so four tiles have room. A new tile's
# field has the keys as it opens, so each conversation is typed straight
# in, and no element is looked for (that takes a moment in a window of
# tiles), so the pace is the take's own.
#
# Once before the camera rolls, each split and each conversation's first
# tile, closed again (⌃⌘W): a Debug build in the VM takes a moment over
# the first of each, building its views, and froze where they came in.
take_tiles() {
  launch --select "#vela" --set memberList.visible=false
  local warm
  for warm in sw off mar; do
    $V key cmd+d
    hold 0.6
    $V type $warm 0.05
    hold 0.3
    $V key return
    hold 1.2
    $V key ctrl+cmd+w
    hold 1.0
  done
  $V key cmd+shift+d
  hold 0.8
  $V key escape
  hold 2.5
  record
  $V key cmd+d
  mark right
  hold $beat
  $V type sw $per_key
  hold 0.4
  $V key return
  mark swift
  hold 1.2
  $V key cmd+shift+d
  mark down
  hold $beat
  $V type off $per_key
  hold 0.4
  $V key return
  mark off
  hold 1.2
  $V key cmd+1
  mark back
  hold $beat
  $V key cmd+shift+d
  hold $beat
  $V type mar $per_key
  hold 0.4
  $V key return
  mark grid
  finish 2.4
}

# Vela Night, then the switch to Vela Day fading in on its own. The demo's
# clock starts at 9:41 and day starts at 9:42 (At set times: the same fade
# as at sunrise), so the switch comes about 61 seconds after launch.
take_sunrise() {
  settle=2 launch --select "#vela" --set appearance.switching=times \
    --set appearance.dayStarts=09:42 --set appearance.nightStarts=19:00
  while (( EPOCHREALTIME < launched_at + 52 )); do sleep 0.2; done
  record
  mark start
  while (( EPOCHREALTIME < launched_at + 67 )); do sleep 0.2; done
  finish 0.5
}

# Select Theme (⌃⌘T): arrowing previews each theme live, up from
# Catppuccin Latte to Volcano and Vela Twilight, each held long enough to
# see, and then to Vela Night High Contrast, the high-contrast partners'
# moment (previews-mac.sh changes the caption just before it).
take_themes() {
  launch --theme "Catppuccin Latte" --select "#vela"
  record
  $V key ctrl+cmd+t
  mark palette
  hold 1.8                          # it takes half a second to appear
  $V key up                         # Volcano
  hold 1.3
  $V key up                         # Vela Twilight
  mark twilight
  hold 1.3
  $V key up                         # Vela Night High Contrast
  mark contrast
  finish 2.6
}

take_layout_sidebar() { still --select "#vela" }
take_layout_tabs() { still --layout tabsOnTop --select "#swift" --select "#vela" }
take_layout_focus() { still --layout focus --select "#vela" }

# The theme editor over the window: a new sidebar color, previewed live
# everywhere.
take_editor() {
  launch --select "#vela"
  $V key cmd+shift+p
  hold 0.6
  $V type "theme editor" 0.02
  hold 0.6
  $V key return
  wait_window "Theme Editor" || return 1
  sleep 1
  place "Theme Editor" 540 120 800 600
  # The Sidebar group, "Sidebar, <its number of colors>" (15 in 2.0).
  $V click-el "Sidebar, " --contains --role AXButton
  away 0.2
  sleep 1.5
  record
  tap "Reset sidebar.background to its default" --offset -80,0
  mark field
  hold $beat
  $V key cmd+a
  hold $beat
  $V type "#3A2452" $per_key
  hold $beat
  $V key return
  mark changed
  finish 2.6
}

# The high-contrast partners, a still long enough to read a caption (the
# previews show them in the themes take now).
take_hc_night() { still_for=3.4 still --theme "Vela Night High Contrast" --select "#vela" }
take_hc_day() { still_for=3.4 still --theme "Vela Day High Contrast" --select "#vela" }

# MARK: 2. Fast and Smart

# The palette, from the keyboard: ⌘K, "sw", Return, and #swift; then
# ⇧⌘P, "focus", Return, and Layout: Focus; then #swift's unread
# messages, Catch Me Up (the demo's summary is canned), held to be read.
# One take, so the captions change between them with no transition.
take_palette() {
  launch --select "#vela" --set intelligence.catchUpThreshold=1
  record
  $V key cmd+k
  mark palette
  hold 1.3
  $V type sw $per_key
  hold 0.7
  $V key return
  mark swift
  hold 1.5                          # the caption changes in here
  $V key cmd+shift+p
  mark commands
  hold 1.3
  $V type focus $per_key
  hold 0.7
  $V key return
  mark focus
  hold 1.7                          # and in here
  tap "Catch Me Up" --role AXButton
  mark catchup
  finish 4.0
}

# ⌥⌘2, ↑ ↑ to wren's question, R, a reply, Return.
take_reply() {
  launch --select "#vela"
  record
  $V key opt+cmd+2
  mark messages
  hold $beat
  $V key up
  hold $beat
  $V key up
  hold $beat
  $V key r
  hold 1.0
  $V type "On it now" $per_key
  hold $beat
  $V key return
  mark sent
  finish 2.4
}

# #swift's unread messages, Catch Me Up (the demo's summary is canned),
# held to be read, and then its topic, which jumps to the message it
# starts at.
take_catchup() {
  launch --select "#swift" --set intelligence.catchUpThreshold=1
  record
  tap "Catch Me Up" --role AXButton
  mark catchup
  hold 3.4                          # long enough to cut out of, settled
  tap "Nonisolated structs" --contains --role AXButton
  mark topic
  finish 2.4
}

# The Recap window, filling the frame: how far back, then the whole
# network (the demo's recaps are canned).
take_recap() {
  launch --select "#vela"
  $V key cmd+shift+r
  wait_window "Recap of #vela" || return 1
  sleep 1
  place "Recap of #vela" "${frame[@]}"
  sleep 1
  record
  tap "4 hours" --role AXButton
  mark span
  away 1.0                          # off the report as it fills in
  hold 3.2
  # One menu button since 2.7 (menuLabelIsOneElement): it was three,
  # the words and the chevron, and the second was the one to press.
  tap "Where: #vela" --role AXMenuButton
  hold 1.2
  tap Libera.Chat --role AXMenuItem
  mark network
  away 1.0
  finish 2.8
}

# #vela-offtopic, translated under the original from the keyboard: ⌥⌘2,
# ↑ to the German line, T, then ↑ to the Japanese line, T (canned
# translations). The German one holds long enough to cut out of.
take_translate() {
  launch --select "#vela-offtopic" --set 'translation.autoTranslate=[]' --set 'media.blurredBuffers=[]'
  record
  $V key opt+cmd+2
  mark messages
  hold 0.6
  $V key up
  hold 0.6
  $V key t
  mark german
  hold 2.6
  $V key up
  hold 0.6
  $V key t
  mark japanese
  finish 2.4
}

# ⇧⌘A, Activity, held to be read, and then a reply on another network.
take_activity() {
  launch --select "#vela"
  record
  $V key cmd+shift+a
  mark activity
  hold 2.8                          # long enough to cut out of, settled
  tap "slingamn" --contains --role AXButton
  mark ergo
  finish 2.4
}

# ⌘J, "rust": channels on your networks.
take_find() {
  launch --select "#vela"
  record
  $V key cmd+j
  mark sheet
  hold 1.4
  $V type rust $per_key
  mark typed
  hold 1.4
  to "##rust, Libera.Chat" --contains --role AXButton
  finish 1.8
}

# MARK: 3. Yours, Everywhere

# Settings → iCloud Sync, filling the frame: sync on (a folder stands in
# for iCloud Drive), held until it's up to date, then what syncs: this
# Mac keeps a look of its own, with the theme files (What Syncs → Themes)
# off.
take_sync() {
  launch --select "#vela" --icloud
  settings "iCloud Sync" || return 1
  away 0.2
  sleep 1
  record
  tap "Sync with iCloud" --role AXCheckBox
  mark on
  hold 4.0                          # Syncing…, then Up to date, held
  mark what                         # the caption changes just before
  $V move 900 520 $glide
  $V scroll 14 70                   # about a second
  hold 1.0
  tap Themes --role AXCheckBox --nth 1
  mark files
  finish 2.4
}

# Settings → Accessibility beside the conversation (the sidebar a rail),
# scrolled so Color and Text both show: the chat text bigger with ⌘+
# (Text's slider follows), then color-blind-friendly nick colors.
take_access() {
  launch --select "#vela" --set sidebar.collapsed=true --set memberList.visible=false
  settings Accessibility 640 100 720 640 || return 1
  $V move 1000 500 0.2
  $V scroll 9 20
  away 0.2
  sleep 1.5
  record
  mark bigger
  local i
  for i in {1..5}; do
    (( i > 1 )) && hold 0.55
    $V key cmd+shift+=
  done
  mark biggest
  hold 1.5
  tap "Color-blind-friendly nick colors" --role AXCheckBox
  mark nicks
  finish 2.4
}

# Settings → AI Privacy, filling the frame, read down a little.
take_privacy() {
  launch --select "#vela"
  settings "AI Privacy" || return 1
  away 0.2
  sleep 1
  record
  hold 0.6
  $V move 900 500 $glide
  mark scroll
  $V scroll 10 80                   # about a second and a half
  finish 2.6
}

takes=(tiles sunrise themes layout-sidebar layout-tabs layout-focus editor hc-night hc-day
  palette reply catchup recap translate activity find sync access privacy)

take=$1 out=${2:-}
if [[ $take == list ]]; then print -l $takes; exit 0; fi
fn=take_${take//-/_}
(( $+functions[$fn] )) || { echo "No take named $take" >&2; exit 2 }
[[ -n $out ]] || { echo "usage: mac-takes.zsh <take> <out.mov>" >&2; exit 2 }
# A step that fails (an element that never appears) ends the take, and
# the recording with it, rather than leaving a clip of the wrong thing.
# err_return, not err_exit, as in mac-flows.zsh: zsh 5.9 skips the EXIT
# trap when err_exit ends the script from inside a function, which left
# screencapture recording and Vela open after a failed step, and
# previews-mac.sh's ssh waiting on them for good. err_return unwinds to
# here, and the failure ends the script at its top level, where the trap
# runs. A signal ends it by way of exit too, so the trap runs then as well.
trap '[[ -n $recorder ]] && { kill -INT $recorder; sleep 1; kill -KILL $recorder } 2>/dev/null; quit_vela' EXIT
trap 'exit 130' INT TERM HUP
setopt err_return
$fn
setopt no_err_return
quit_vela
[[ -s $out ]] || { echo "$take: nothing recorded" >&2; exit 1 }
