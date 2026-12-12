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
#
#   zsh mac-takes.zsh <take> <out.mov>
#   zsh mac-takes.zsh list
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

# MARK: Helpers

# launch [demo args…]: Vela Dev's demo, fresh, as the Mac App Store
# edition with the Modern preset at 9:41, its window filling the frame.
# Vela Night unless the arguments pick a theme or theme switching.
launch() {
  quit_vela
  local theme=(--theme "Vela Night")
  [[ " $* " == *" --theme "* || " $* " == *appearance.switching* ]] && theme=()
  launched_at=$EPOCHREALTIME
  open -a "$app" --args --demo --demo-clock 9:41 --edition app-store --preset modern "${theme[@]}" "$@"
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
# record: starts recording the frame, with the pointer and its clicks.
record() {
  rm -f "$out" "$out.marks"
  : >"$out.marks"
  screencapture -x -v -k -R"${(j:,:)frame}" "$out" &
  recorder=$! started_at=$EPOCHREALTIME
  sleep 1                           # still, before anything moves
}

# mark <name>: notes this moment, for previews-mac.sh to cut at.
mark() {
  printf '%s %.3f\n' "$1" $(( EPOCHREALTIME - started_at )) >>"$out.marks"
}

# finish [seconds]: holds still, then stops recording, noting how long it
# really ran.
finish() {
  sleep ${1:-1.5}
  print -r -- $(( EPOCHREALTIME - started_at )) >"$out.length"
  kill -INT $recorder 2>/dev/null || true
  wait $recorder 2>/dev/null || true
  recorder=
  sleep 0.5
}

hold() { sleep $1 }
away() { $V move $outside ${1:-0.5} }   # the pointer out of the frame

# still [demo args…]: two seconds of a state, nothing moving.
still() {
  launch "$@"
  record
  finish 2.2
}

# MARK: 1. Make It Yours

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

# Select Theme (⌃⌘T): arrowing previews each theme live.
take_themes() {
  launch --select "#vela"
  record
  $V key ctrl+cmd+t
  mark palette
  hold 0.9
  local i
  for i in {1..5}; do
    $V key down
    hold 0.8
  done
  mark end
  finish 0.6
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
  $V click-el "Sidebar, 15" --role AXButton
  away 0.2
  sleep 1.5
  record
  $V click-el "Reset sidebar.background to its default" --offset -80,0
  hold 0.3
  $V key cmd+a
  $V type "#3A2452" 0.09
  hold 0.2
  $V key return
  mark changed
  away 0.6
  finish 1.6
}

take_hc_night() { still --theme "Vela Night High Contrast" --select "#vela" }
take_hc_day() { still --theme "Vela Day High Contrast" --select "#vela" }

# MARK: 2. Fast and Smart

# ⌘K, "sw", Return: #swift.
take_goto() {
  launch --select "#vela"
  record
  $V key cmd+k
  mark palette
  hold 0.5
  $V type sw 0.16
  hold 0.5
  $V key return
  mark swift
  finish 1.2
}

# ⇧⌘P, "focus", Return: Layout: Focus.
take_commands() {
  launch --select "#swift"
  record
  $V key cmd+shift+p
  mark palette
  hold 0.5
  $V type focus 0.1
  hold 0.7
  $V key return
  mark focus
  finish 1.5
}

# ⌥⌘2, ↑ ↑ to wren's question, R, a reply, Return.
take_reply() {
  launch --select "#vela"
  record
  $V key opt+cmd+2
  mark messages
  hold 0.45
  $V key up
  hold 0.35
  $V key up
  hold 0.45
  $V key r
  hold 0.4
  $V type "On it now" 0.07
  hold 0.25
  $V key return
  mark sent
  finish 1.4
}

# #swift's unread messages, Catch Me Up (the demo's summary is canned),
# and its topic, which jumps to the message it starts at.
take_catchup() {
  launch --select "#swift" --set intelligence.catchUpThreshold=1
  record
  hold 0.3
  $V click-el "Catch Me Up" --role AXButton
  mark catchup
  hold 2.0
  $V click-el "Nonisolated structs" --contains --role AXButton
  mark topic
  away 0.6
  finish 1.2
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
  $V click-el "4 hours" --role AXButton
  mark span
  away 0.5
  hold 2.2
  $V click-el "Where: #vela" --role AXMenuButton --nth 2
  hold 0.8
  $V click-el Libera.Chat --role AXMenuItem
  mark network
  away 0.5
  finish 2.5
}

# #vela-offtopic, translated under the original from the keyboard: ⌥⌘2,
# ↑ to the German line, T, ↑ to the Japanese line, T (canned
# translations).
take_translate() {
  launch --select "#vela-offtopic" --set 'translation.autoTranslate=[]' --set 'media.blurredBuffers=[]'
  record
  $V key opt+cmd+2
  mark messages
  hold 0.4
  $V key up
  hold 0.4
  $V key t
  mark german
  hold 1.1
  $V key up
  hold 0.4
  $V key t
  mark japanese
  finish 1.4
}

# ⇧⌘A, Activity, and a reply on another network.
take_activity() {
  launch --select "#vela"
  record
  $V key cmd+shift+a
  mark activity
  hold 1.4
  $V click-el "slingamn" --contains --role AXButton
  mark ergo
  away 0.5
  finish 1.2
}

# ⌘J, "rust": channels on your networks.
take_find() {
  launch --select "#vela"
  record
  $V key cmd+j
  mark sheet
  hold 0.7
  $V type rust 0.14
  mark typed
  hold 0.9
  $V move-el "##rust, Libera.Chat" --contains --role AXButton
  finish 1.2
}

# MARK: 3. Yours, Everywhere

# Settings → iCloud Sync, filling the frame: sync on (a folder stands in
# for iCloud Drive), then what syncs: this Mac keeps a look of its own,
# with the theme files (What Syncs → Themes) and the theme settings
# (Settings That Sync → Themes) off.
take_sync() {
  launch --select "#vela" --icloud
  settings "iCloud Sync" || return 1
  away 0.2
  sleep 1
  record
  $V click-el "Sync with iCloud" --role AXCheckBox
  mark on
  away 0.6
  hold 2.2
  $V move 900 520 0.5
  mark scroll
  $V scroll 14 40
  hold 0.6
  $V click-el Themes --role AXCheckBox --nth 1
  mark files
  hold 0.8
  $V click-el Themes --role AXCheckBox --nth 2
  mark settings
  away 0.6
  finish 1.4
}

# Settings → Accessibility beside the conversation (the sidebar a rail):
# the chat text bigger with ⌘+ (Text's slider follows), color-blind-
# friendly nick colors, then a high-contrast theme always.
take_access() {
  launch --select "#vela" --set sidebar.collapsed=true --set memberList.visible=false
  settings Accessibility 640 100 720 640 || return 1
  $V move 1000 500 0.2
  $V scroll 9 20
  away 0.2
  sleep 1.5
  record
  hold 0.2
  mark bigger
  local i
  for i in {1..7}; do
    $V key cmd+shift+=
    hold 0.22
  done
  hold 0.9
  $V click-el "Color-blind-friendly nick colors" --role AXCheckBox
  mark nicks
  hold 1.3
  $V move 1000 400 0.4
  $V scroll -12 30
  hold 0.5
  $V click-el "Use a high-contrast theme" --contains --role AXPopUpButton
  hold 0.6
  $V click-el Always --role AXMenuItem
  mark contrast
  away 0.6
  finish 1.6
}

# Settings → AI Privacy, filling the frame, read down a little.
take_privacy() {
  launch --select "#vela"
  settings "AI Privacy" || return 1
  away 0.2
  sleep 1
  record
  hold 1.2
  $V move 900 500 0.6
  mark scroll
  $V scroll 10 60
  hold 0.8
  away 0.6
  finish 1.6
}

takes=(sunrise themes layout-sidebar layout-tabs layout-focus editor hc-night hc-day
  goto commands reply catchup recap translate activity find sync access privacy)

take=$1 out=${2:-}
if [[ $take == list ]]; then print -l $takes; exit 0; fi
fn=take_${take//-/_}
(( $+functions[$fn] )) || { echo "No take named $take" >&2; exit 2 }
[[ -n $out ]] || { echo "usage: mac-takes.zsh <take> <out.mov>" >&2; exit 2 }
# A step that fails (an element that never appears) ends the take, and
# the recording with it, rather than leaving a clip of the wrong thing.
trap '[[ -n $recorder ]] && kill -INT $recorder 2>/dev/null; quit_vela' EXIT
setopt err_exit
$fn
setopt no_err_exit
quit_vela
[[ -s $out ]] || { echo "$take: nothing recorded" >&2; exit 1 }
