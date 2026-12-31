#!/bin/zsh
# The Mac flows of velairc.app's videos, run inside the macOS VM by
# videos-mac.sh (never on your own Mac: it drives the real pointer and
# keyboard). Each flow launches Vela Dev's demo in a 1280×800 window,
# records it with screencapture while vinput clicks and types like a
# person, and leaves the recording at <out.mov>, with the part of the
# screen it shows (x,y,w,h in points) in <out.mov>.rect.
#
#   zsh mac-flows.zsh <flow> <out.mov>
#   zsh mac-flows.zsh setup      # the VM's settings for recording (once)
#   zsh mac-flows.zsh restore    # the VM's settings as they were
#
# A flow exits with status 75 (EX_TEMPFAIL) when screencapture stopped
# before the take ended, and with another when a step failed.
#
# setup keeps the settings it changes in ~/vtools/saved-settings, and
# restore puts them back: Reduce Motion and Reduce Transparency off (so
# Vela animates as it does for most people), no keyboard-navigation focus
# rings, scroll bars only while scrolling, the Dock hidden (so a 1280×800
# window fits), and the screen at 1440×900 points.
set -uo pipefail
zmodload zsh/datetime

tools=${0:A:h}
theme=${VELA_VIDEO_THEME:-Vela Night}  # every flow's theme (videos-mac.sh passes it)
V=$tools/vinput
app=~/Applications/"Vela Dev.app"
saved=$tools/saved-settings
window=(80 60 1280 800)            # the main window: x y width height
park=(180 640)                     # where the pointer rests: the sidebar, below its rows
clicks=-k                          # screencapture draws the clicks, unless Vela does (shown)

# MARK: The VM's settings

dock_autohide() {
  osascript -e "tell application \"System Events\" to set autohide of dock preferences to $1" >/dev/null
}

setup() {
  if [[ ! -f $saved ]]; then
    {
      print "keyboardUIMode=$(defaults read -g AppleKeyboardUIMode 2>/dev/null)"
      print "scrollBars=$(defaults read -g AppleShowScrollBars 2>/dev/null)"
      print "reduceMotion=$(defaults read com.apple.universalaccess reduceMotion 2>/dev/null)"
      print "reduceTransparency=$(defaults read com.apple.universalaccess reduceTransparency 2>/dev/null)"
      print "dockAutohide=$(defaults read com.apple.dock autohide 2>/dev/null)"
      print "display=$($V display | tr ' ' x)"
    } >"$saved"
  fi
  defaults write -g AppleKeyboardUIMode -int 0
  defaults write -g AppleShowScrollBars -string WhenScrolling
  defaults write com.apple.universalaccess reduceMotion -bool false
  defaults write com.apple.universalaccess reduceTransparency -bool false
  dock_autohide true
  $V display 1440 900
}

restore() {
  [[ -f $saved ]] || return 0
  local key value
  while IFS='=' read -r key value; do
    case $key in
      keyboardUIMode) [[ -n $value ]] && defaults write -g AppleKeyboardUIMode -int $value || defaults delete -g AppleKeyboardUIMode 2>/dev/null ;;
      scrollBars) [[ -n $value ]] && defaults write -g AppleShowScrollBars -string $value || defaults delete -g AppleShowScrollBars 2>/dev/null ;;
      reduceMotion) defaults write com.apple.universalaccess reduceMotion -bool $([[ $value == 1 ]] && echo true || echo false) ;;
      reduceTransparency) defaults write com.apple.universalaccess reduceTransparency -bool $([[ $value == 1 ]] && echo true || echo false) ;;
      dockAutohide)
        [[ $value == 1 ]] && dock_autohide true || dock_autohide false
        [[ -z $value ]] && defaults delete com.apple.dock autohide 2>/dev/null ;;
      # Only where that size is still offered: a VM whose display
      # videos-mac.sh changed gets it back from Tart when it stops.
      display) [[ -n $value ]] && { $V display ${value%x*} ${value#*x} 2>/dev/null || true } ;;
    esac
  done <"$saved"
  rm -f "$saved"
}

# MARK: Helpers

# launch [demo args…]: Vela Dev's demo, fresh, its window placed and sized.
launch() {
  quit_vela
  open -a "$app" --args --demo --demo-clock 9:41 --window-sizes off --theme "$theme" "$@"
  local i
  for i in {1..80}; do
    osascript -e 'tell application "System Events" to tell process "Vela" to get name of window 1' >/dev/null 2>&1 && break
    sleep 0.25
  done
  sleep 0.5
  place_window 1 "${window[@]}"
  # Let the demo's images and link cards load. The message list lays
  # itself out again for its new size only when something moves over it,
  # so the pointer passes over it first, not while recording.
  sleep 3
  $V move 700 450 0.3
  sleep 0.5
  $V move $park 0.3
  sleep ${settle:-5}
}

# launch_shown [demo args…]: as launch, with the input shown: Vela Dev
# draws each click and drag, and a caption of the keys pressed, at the
# window's bottom left (--show-touches), in place of screencapture's
# clicks. The text system's inline predictions, completions and
# corrections are off for this launch only (the argument domain, never the
# VM's settings): a prediction would sit in the clip, and the keys that
# match it never reach Vela, so the caption would miss them.
launch_shown() {
  clicks=
  launch --show-touches -NSAutomaticInlinePredictionEnabled NO -NSAutomaticTextCompletionEnabled NO \
    -NSAutomaticSpellingCorrectionEnabled NO -NSAutomaticQuoteSubstitutionEnabled NO \
    -NSAutomaticDashSubstitutionEnabled NO -NSAutomaticCapitalizationEnabled NO \
    -NSAutomaticPeriodSubstitutionEnabled NO "$@"
}

quit_vela() {
  pkill -x Vela 2>/dev/null || true
  local i
  for i in {1..50}; do pgrep -x Vela >/dev/null || break; sleep 0.1; done
}

# place_window <index or title> <x> <y> <w> <h>
place_window() {
  local target="window $1"
  [[ $1 != <-> ]] && target="window \"$1\""
  osascript -e "tell application \"System Events\" to tell process \"Vela\" to tell $target to set {position, size} to {{$2, $3}, {$4, $5}}" >/dev/null
}

# window_frame <title>: "x y w h" of that window.
window_frame() {
  osascript -e "tell application \"System Events\" to tell process \"Vela\" to get {position, size} of window \"$1\"" | tr -d ' ' | tr ',' ' '
}

# wait_window <title>: until Vela has that window (up to 10 s).
wait_window() {
  local i
  for i in {1..40}; do
    osascript -e "tell application \"System Events\" to tell process \"Vela\" to get name of window \"$1\"" >/dev/null 2>&1 && return 0
    sleep 0.25
  done
  echo "$flow: no window \"$1\"" >&2
  return 1
}

# scroll_to <y> <element args…>: scrolls (the pointer must be over the
# scroll view) until the element's top is near y.
scroll_to() {
  local target=$1
  shift
  local i top
  for i in {1..8}; do
    top=$($V wait-el "$@" | cut -d' ' -f2)
    [[ -n $top ]] || return 1
    (( top > target - 12 && top < target + 12 )) && return 0
    $V scroll $(( (top - target) / 16.0 )) 12
    sleep 0.8
  done
}

# dismiss_notifications: closes what's showing at the screen's top right
# (the VM's "App Background Activity", for a login item, comes up at every
# start and stays), which would sit over the title bar in every frame. Each
# notification's Close action, as VoiceOver would choose it.
dismiss_notifications() {
  osascript >/dev/null 2>&1 <<'APPLESCRIPT' || true
on closeIn(e)
	tell application "System Events"
		try
			repeat with a in (actions of e)
				if (name of a) contains "Name:Close" then
					perform a
					return
				end if
			end repeat
		end try
		try
			repeat with c in (UI elements of e)
				my closeIn(c)
			end repeat
		end try
	end tell
end closeIn
tell application "System Events"
	if exists process "NotificationCenter" then
		tell process "NotificationCenter"
			if exists window "Notification Center" then my closeIn(window "Notification Center")
		end tell
	end if
end tell
APPLESCRIPT
  sleep 0.8
}

recorder= started_at=
# record [x y w h]: starts recording that part of the screen (the main
# window unless given), with the pointer and its clicks.
record() {
  local rect=(${@:-${window[@]}})
  print -r -- "${(j:,:)rect}" >"$out.rect"
  dismiss_notifications
  rm -f "$out"
  screencapture -x -v ${clicks:+$clicks} -R"${(j:,:)rect}" "$out" &
  recorder=$! started_at=$EPOCHREALTIME
  sleep 1.3                         # still, before anything moves
}

# finish [seconds]: holds still, then stops recording. <out.mov>.length
# says how long the take ran, for videos-mac.sh to check the recording
# against. screencapture sometimes stops by itself part-way through a take
# (#196): if it's no longer running here, the flow ends with status 75, a
# take cut short, which videos-mac.sh records again.
finish() {
  sleep ${1:-1.6}
  print -r -- $(( EPOCHREALTIME - started_at )) >"$out.length"
  if ! kill -0 $recorder 2>/dev/null; then
    echo "$flow: screencapture stopped by itself before the take ended" >&2
    recorder=
    exit 75                         # exit, not return: zsh runs the EXIT trap for it
  fi
  kill -INT $recorder 2>/dev/null || true
  wait $recorder 2>/dev/null || true
  recorder=
  sleep 0.5
}

hold() { sleep $1 }
rest() { $V move $park }            # the pointer back to its resting place

# center <element args…>: "x y" of the element's center, in screen points.
center() {
  local box=($($V wait-el "$@"))
  (( ${#box} == 4 )) || { echo "$flow: no element $1" >&2; return 1 }
  print -r -- "$(( box[1] + box[3] / 2 )) $(( box[2] + box[4] / 2 ))"
}

# frame_of <element args…>: "x y w h" of the element, in screen points.
frame_of() {
  local box=($($V wait-el "$@"))
  (( ${#box} == 4 )) || { echo "$flow: no element $1" >&2; return 1 }
  print -r -- "${box[*]}"
}

# MARK: The flows

# Find Your People: a topic, a channel, Quick Connect, a nickname, and the
# channel open.
flow_quick_connect() {
  launch --no-networks
  record
  $V click-el Programming --role AXButton
  hold 1.4
  $V click-el "##programming, Libera.Chat" --contains --role AXButton
  hold 1.4
  $V type stargazer 0.12
  hold 0.8
  $V click-el "Connect and Join"
  rest
  finish 3.6
}

# Discover from the sidebar, a search, and a topic.
flow_discover() {
  launch
  record
  $V click-el Discover --role AXButton
  hold 1.2
  $V click-el "Rust, retro computing, jazz, Debian, chess…" --role AXTextField
  hold 0.3
  $V type swift 0.15
  rest
  hold 1.6
  $V click-el "Linux and Unix" --role AXButton
  rest
  finish 2.2
}

# A channel in the sidebar, then the sidebar collapsed to a rail, the rail
# floating the sidebar out while the pointer's on it, a channel there, and
# the sidebar kept open again.
flow_navigation() {
  launch
  record
  $V click-el "#swift" --role AXButton
  hold 1.3
  $V click-el "Collapse Sidebar"
  hold 1.4
  $V move-el "#vela" --role AXButton
  hold 1.2
  # The floating sidebar's #vela, over the rail's.
  $V click-el "#vela" --role AXButton --nth 2
  hold 1.0
  $V click-el "Keep Sidebar Open"
  rest
  finish 1.8
}

# Tabs on top: a channel, another network's stack and a channel there, and
# back.
flow_tabs() {
  park=(1270 720)                  # the member list, below its rows
  launch --layout tabsOnTop
  record
  $V click-el "#swift" --role AXButton
  hold 1.1
  $V click-el "Ergo Testnet" --role AXButton
  hold 0.8
  $V click-el "#ergo" --role AXButton
  hold 1.2
  $V click-el "Libera.Chat" --role AXButton
  hold 0.9
  $V click-el "#vela" --role AXButton
  rest
  finish 1.5
}

# lukas's aurora in #vela-offtopic, full size, and closed. (The Mac's
# viewer shows an image fitted to the window; it has no zoom.) The demo
# blurs that channel's images and translates its lines; not here.
flow_image_viewer() {
  launch --select "#vela-offtopic" --set 'media.blurredBuffers=[]' --set 'translation.autoTranslate=[]'
  local image=("Image: aurora-st-lawrence" --contains --role AXButton)
  $V move 700 450 0.1
  scroll_to 228 "${image[@]}"
  rest
  sleep 2.5                         # no hover left over, and no tooltip
  record
  $V click-el "${image[@]}"
  $V move 720 700 0.7
  hold 2.8
  $V click-el Close --role AXButton
  rest
  finish 1.8
}

# Catch Me Up on #swift's unread messages (the demo's summaries are canned).
flow_catch_up() {
  launch --set intelligence.catchUpThreshold=1
  record
  $V click-el "#swift" --role AXButton
  hold 1.4
  $V click-el "Catch Me Up" --role AXButton
  rest
  finish 4.5
}

# Recap: how far back, then the whole network (canned summaries). Records
# the Recap window.
flow_recap() {
  launch
  $V key cmd+shift+r
  wait_window "Recap of #vela" || return 1
  sleep 1.5
  local frame=($(window_frame "Recap of #vela"))
  park=($(( frame[1] + 420 )) $(( frame[2] + 620 )))
  rest
  sleep 1
  record $frame
  $V click-el "4 hours" --role AXButton
  rest
  hold 3.2
  $V click-el "Where: #vela" --role AXMenuButton --nth 2
  hold 0.9
  $V click-el Libera.Chat --role AXMenuItem
  rest
  finish 5.5
}

# The command palette: a search, and a command.
flow_command_palette() {
  launch
  record
  $V key cmd+shift+p
  hold 1.0
  $V type "member list" 0.13
  hold 1.3
  $V click-el "View: Toggle Member List" --contains --role AXButton
  rest
  finish 2
}

# Settings → Appearance over the window: a few themes, then back to the
# flows' own (Vela Night).
flow_themes() {
  launch
  $V key cmd+,
  local i
  for i in {1..40}; do
    osascript -e 'tell application "System Events" to tell process "Vela" to get name of window 1' 2>/dev/null | grep -q Settings && break
    sleep 0.25
  done
  place_window 1 310 90 820 740
  $V click-el Appearance --role AXButton --window 1
  sleep 1
  $V move 820 500 0.1
  $V scroll 90 30
  sleep 1.5
  scroll_to 300 "Vela Day, light theme" --role AXButton
  park=(420 740)                   # Settings' sidebar, below its panes
  rest
  sleep 2
  record
  local card
  for card in "Vela Day, light theme" "Tokyo Night, dark theme" "Vela Dawn, light theme"; do
    $V click-el "$card" --role AXButton
    rest
    hold 1.1
  done
  $V click-el "$theme," --contains --role AXButton   # back to where it started
  rest
  finish 1.4
}

# Activity: the bell, and a reply in another network's channel.
flow_activity() {
  launch
  record
  $V click-el "Activity, 2 unread" --role AXButton
  hold 1.8
  $V click-el "slingamn replied to you" --contains --role AXButton
  rest
  finish 2.4
}

# What's New in 2.5 (WhatsNewHeadlines), with the input shown
# (launch_shown): the touch marks at the pointer and the keys' caption.

# Tiles: Split Right (⌘D) and Split Down (⇧⌘D), each choosing its
# conversation in the new tile's field; marisol dragged from the sidebar
# onto the bottom of #vela's tile; the divider between the columns
# dragged; and Grid, from the title bar's commands, evening them out
# again. Without the member list, so four tiles have room.
#
# Finding elements takes a moment in a window of tiles, so a run first
# goes through the splits unrecorded and notes where everything is; the
# demo starts again (with no tiles: it doesn't keep them), and the
# recorded run goes by those places. A new tile's field has the keys as
# it opens, so the conversations are typed straight in.
flow_tiles() {
  launch_shown --set memberList.visible=false
  local row=($(center "Conversation with marisol" --role AXButton))
  $V key cmd+d
  hold 1
  $V type swift 0.05
  $V key return
  hold 1
  $V key cmd+shift+d
  hold 1
  $V type off 0.05
  $V key return
  hold 1.5
  local tile=($(frame_of "#vela, Libera.Chat, Tile 1 of 3" --contains))
  local n box=() divider=()
  for n in 1 2; do
    box=($($V find "Divider between" --contains --role AXSlider --nth $n))
    (( ${#box} == 4 && box[4] > box[3] * 4 )) && { divider=($box); break }
  done
  (( ${#row} == 2 && ${#tile} == 4 && ${#divider} == 4 )) || {
    echo "$flow: couldn't find where everything is" >&2
    return 1
  }
  local dx=$(( divider[1] + divider[3] / 2 )) dy=$(( divider[2] + divider[4] / 3 ))

  launch_shown --set memberList.visible=false
  record
  $V key cmd+d
  hold 0.6
  $V type swift 0.1
  hold 0.2
  $V key return
  hold 0.7
  $V key cmd+shift+d
  hold 0.6
  $V type off 0.11
  hold 0.2
  $V key return
  hold 0.7
  $V drag $row $(( tile[1] + tile[3] / 2 )) $(( tile[2] + tile[4] - 80 ))
  hold 0.7
  $V drag $dx $dy $(( dx - 160 )) $dy
  hold 0.6
  $V key cmd+shift+p
  hold 0.3
  $V type grid 0.1
  hold 0.3
  $V key return
  rest
  finish 1.3
}

# Find in Conversation: ⌘F and "theme", which #vela says twice, far
# apart: an hour ago under the Barents Sea bloom ("the Ocean theme", match 1)
# and at the top ("the new theme engine", match 2). Return goes up to
# the older one and ⇧Return back down, the list scrolling to each, then
# Esc. (A short word like "the" matches everywhere, and nobody can tell
# what's being looked for.)
flow_find_in_conversation() {
  launch_shown
  record
  $V key cmd+f
  hold 0.8
  $V type theme 0.16
  hold 1.6
  $V key return
  hold 1.5
  $V key shift+return
  hold 1.5
  $V key escape
  finish 1.2
}

# Search or Commands: the title bar's field, a search of your messages,
# then > and a command.
flow_search_or_commands() {
  launch_shown
  record
  $V click-el "Search or Commands" --role AXTextField
  hold 0.3
  $V type release 0.13
  hold 1.6
  $V key cmd+a
  hold 0.3
  $V type "> toggle member" 0.11
  hold 1.2
  $V key return
  rest
  finish 1.4
}

# What's New in 2.6, with the input shown, as 2.5's.

backdrop=
# plain_backdrop: the other apps hidden, and a plain backdrop in Vela
# Night's window.background (vinput backdrop) over the VM's desktop
# picture, for a flow whose window doesn't fill what it records. It goes
# when the flow ends.
plain_backdrop() {
  osascript -e 'tell application "System Events" to set visible of every process whose visible is true and name is not "Vela" to false' >/dev/null 2>&1 || true
  local color='#282E3F'
  [[ $theme == "Vela Day" ]] && color='#FBFCFE'   # Vela Day's window.background
  $V backdrop $color >/dev/null &
  backdrop=$!
  sleep 1.5
}

# settings_window: the Settings window's title ("Messages — Vela Settings"),
# once it's open (up to 10 s). By its title: with the input shown, window 1
# is the panel the marks are drawn in.
settings_window() {
  local i title
  for i in {1..40}; do
    title=$(osascript -e 'tell application "System Events" to tell process "Vela" to get name of first window whose name contains "Vela Settings"' 2>/dev/null)
    [[ -n $title ]] && { print -r -- "$title"; return 0 }
    sleep 0.25
  done
  echo "$flow: no Settings window" >&2
  return 1
}

# Custom formats: Settings → Messages, where themes has it, on its own.
# The Custom layout and three of its formats (Name Above, Instant Message,
# Time After the Text), each changing the preview, then Write Your Own…
# and a format of one's own typed in its editor, a time in brackets before
# the nick, in the editor's preview and then the pane's, and back to
# Modern, where it began. The main window is closed, over a plain
# backdrop: behind Settings, it laid its conversation out again at every
# change of layout, and the recording froze each time (about 0.2 s).
flow_custom_formats() {
  launch_shown
  $V key cmd+,
  local title
  title=$(settings_window)
  osascript -e 'tell application "System Events" to tell process "Vela" to click (first button of window "Vela" whose subrole is "AXCloseButton")' >/dev/null
  plain_backdrop
  place_window "$title" 310 90 820 740
  # The sidebar's Messages, not the Advanced pane's filter of that name.
  local n box=()
  for n in 1 2 3; do
    box=($($V find Messages --role AXButton --nth $n))
    (( ${#box} == 4 && box[1] < 310 + 200 )) && break
    box=()
  done
  (( ${#box} == 4 )) || { echo "$flow: no Messages pane" >&2; return 1 }
  $V click $(( box[1] + box[3] / 2 )) $(( box[2] + box[4] / 2 ))
  $V wait-el Custom --role AXButton >/dev/null
  park=(420 740)                   # Settings' sidebar, below its panes
  rest
  sleep 2.5                        # the caption of ⌘, gone
  record
  $V click-el Custom --role AXButton
  hold 1.3
  local format
  for format in "Instant Message" "Time After the Text"; do
    $V click-el "Message format" --role AXPopUpButton
    hold 0.45
    $V click-el "$format" --role AXMenuItem
    hold 1.3
  done
  $V click-el "Message format" --role AXPopUpButton
  hold 0.45
  $V click-el "Write Your Own…" --role AXMenuItem
  hold 1.1
  # The editor opens with the message's template selected. The space
  # before {text} hardly changes the picture (the cursor moves a letter,
  # and the caption shows no space at its end), so it and the brace go
  # together: apart, the screen is still for over 100 ms and then the
  # line under the field changes, which cadence.zsh counts as a freeze.
  $V key cmd+a
  hold 0.3
  $V type "[{time}] <{nick}>" 0.07
  $V type " {" 0
  $V type "text}" 0.07
  hold 1.6
  $V click-el Done --role AXButton
  hold 1.5
  $V click-el Modern --role AXButton
  rest
  finish 1.4
}

# The window getting narrower, then wider: tabs in the title bar, with the
# member list. Its right edge dragged slowly in to the narrowest it goes
# (640 points) and back out: the tabs shrink, move under the title bar once
# fewer than three fit there, where Search or Commands appears and then
# turns into a magnifying glass, and shrink again; wider, it all comes
# back. Beside it, the plain backdrop.
flow_narrow_window() {
  park=(1270 720)                  # the member list, below its rows
  launch_shown --layout tabsInTitleBar
  plain_backdrop
  local edge=$(( window[1] + window[3] )) y=$(( window[2] + 420 )) narrow=$(( window[1] + 640 ))
  record
  $V drag $edge $y $narrow $y 6
  hold 1.2
  $V drag $narrow $y $edge $y 5.5
  rest
  finish 1.4
}

# Vela 2.7's, with the input shown, as 2.5's and 2.6's.

# Window sizes: What's New's Layouts Fit the Window, the home page's and
# the Window Sizes guide's. Columns in
# #vela with the member list, the window sizes on, and the window's right
# edge dragged slowly in from 1280 points (Wide) to 740 (Medium): the
# messages become Modern and the sidebar steps back to its rail, and once
# it's let go, the card says so. A pause on that, then back out: Columns
# comes back, and the card goes. Beside it, the plain backdrop.
flow_window_sizes() {
  park=(1270 720)                  # the member list, below its rows
  launch_shown --window-sizes on --message-style columns
  plain_backdrop
  local edge=$(( window[1] + window[3] )) y=$(( window[2] + 420 )) medium=$(( window[1] + 740 ))
  record
  $V drag $edge $y $medium $y 2.2
  hold 2.5                         # the card comes a second or so after it's let go
  $V drag $medium $y $edge $y 2.1
  rest
  finish 0.6
}

# Nick width: What's New's, and the Nick Width guide's. Settings →
# Messages on its own, over the plain backdrop, as custom-formats has it,
# with Custom and a format of one's own, the time in brackets and the
# status and nick in angle brackets, whose texts start wherever each nick
# ends. Edit… opens the format editor, and Nick width's stepper goes up
# from Off: at 10 characters the editor's preview lines up in columns,
# the long nick ending in "…", and three more steps widen the column.
# Done shows it in the pane's preview.
flow_nick_width() {
  launch_shown --message-style custom --set chat.customFormat=custom \
    --set 'chat.messageTemplate=[{time}] <{mode}{nick}> {text}'
  $V key cmd+,
  local title
  title=$(settings_window)
  osascript -e 'tell application "System Events" to tell process "Vela" to click (first button of window "Vela" whose subrole is "AXCloseButton")' >/dev/null
  plain_backdrop
  place_window "$title" 310 90 820 740
  # The sidebar's Messages, not the Advanced pane's filter of that name.
  local n box=()
  for n in 1 2 3; do
    box=($($V find Messages --role AXButton --nth $n))
    (( ${#box} == 4 && box[1] < 310 + 200 )) && break
    box=()
  done
  (( ${#box} == 4 )) || { echo "$flow: no Messages pane" >&2; return 1 }
  $V click $(( box[1] + box[3] / 2 )) $(( box[2] + box[4] / 2 ))
  local edit=($(center "Edit…" --role AXButton))
  park=(420 740)                   # Settings' sidebar, below its panes
  rest
  sleep 2.5                        # the caption of ⌘, gone
  # vinput rests a moment on a point before it presses. Here, with
  # nothing playing (Settings alone, and the template field's fading
  # cursor breaking a longer still into shorter ones), that's a still
  # screen ending in the click's mark, or in a stepper's new value, which
  # comes in the same frame as the mark: cadence.zsh counts one of
  # 100-650 ms as a freeze. So each click after a pause comes as the
  # pointer arrives, with no rest (vinput click's 0), and the quick steps
  # come while the last one's mark is still fading.
  record
  $V click $edit 0.65 0
  hold 0.6                         # the sheet in, and still
  local stepper=($(frame_of "Nick width" --role AXIncrementor)) done_at=($(center Done --role AXButton))
  # The stepper's upper arrow, a little above its middle.
  local up=($(( stepper[1] + stepper[3] / 2 )) $(( stepper[2] + stepper[4] / 2 - 6 )))
  $V click $up 0.7 0               # Off → 10 characters
  $V move $(( up[1] + 18 )) $(( up[2] + 20 )) 0.5   # off the arrow, a little
  hold 0.7
  $V click $up 0.35 0              # 11
  local step
  for step in 1 2; do              # 12, 13
    hold 0.15
    $V click $up 0
  done
  hold 1.1
  $V click $done_at 0.6 0
  rest
  finish 1.6
}

# Demo mode's own clip, not the site's: wren's "quick capture" in #vela
# (Resources/DemoMedia/rail-narrow.mp4 in VelaUI, DemoMedia.swift). The
# Sidebar layout in #vela with the member list and the window sizes on,
# the window's right edge dragged in by hand from 1280 points to 760
# (Medium): the sidebar steps back to its rail. A pause there, then back
# out, and the sidebar comes back. Beside it, the plain backdrop.
flow_demo_rail_narrow() {
  park=(1270 720)                  # the member list, below its rows
  launch_shown --window-sizes on
  plain_backdrop
  local edge=$(( window[1] + window[3] )) y=$(( window[2] + 420 )) medium=$(( window[1] + 760 ))
  record
  $V drag $edge $y $medium $y 2.8
  hold 1.8
  $V drag $medium $y $edge $y 2.6
  rest
  finish 1.2
}

# The topic over the messages, with tabs in the title bar: scrolling up to
# older messages slides it away under the tabs, and coming back to the
# newest brings it back.
flow_floating_topic() {
  launch_shown --layout tabsInTitleBar --message-style columns --set memberList.visible=false
  $V move 700 450 0.3
  record
  hold 0.8
  $V scroll -14 40
  hold 1.4
  $V scroll -10 30
  hold 1.4
  $V scroll 40 70
  finish 1.8
}

# Window sizes (Vela 2.7): only when named, not on velairc.app yet.
# Columns in #vela, with 1,000 older lines above the demo's own
# (--demo-history, Vela Dev only) and the member list, the window sizes
# on: the messages and the panes each change as their own room crosses
# its line, while the edge is still held, and the messages once a drag.
#
# size-commit-live: the window's right edge dragged by hand from 1280
# points (Wide) in to 740 (Medium), let go, and back out.
flow_size_commit_live() {
  park=(1270 720)                  # the member list, below its rows
  launch_shown --window-sizes on --message-style columns --demo-history 1000
  plain_backdrop
  local edge=$(( window[1] + window[3] )) y=$(( window[2] + 420 )) medium=$(( window[1] + 740 ))
  record
  $V drag $edge $y $medium $y 2.6
  hold 2.2
  $V drag $medium $y $edge $y 2.6
  hold 2.2
  rest
  finish 1
}

# Slower, with a pause where the messages have gone to Modern and the
# sidebar is still there (the window still Wide, from VELA_SIZE_PAUSE_AT,
# 910 points by default: Modern comes at 936 with the member list open,
# the rail below 884). Then on in to 740, a pause, and back out with a
# pause there too.
flow_size_commit_live_pause() {
  park=(1270 720)
  launch_shown --window-sizes on --message-style columns --demo-history 1000
  plain_backdrop
  local edge=$(( window[1] + window[3] )) y=$(( window[2] + 420 ))
  local pause=$(( window[1] + ${VELA_SIZE_PAUSE_AT:-910} )) medium=$(( window[1] + 740 ))
  record
  $V drag-path $edge $y $pause $y 2.4 2.4 $medium $y 1.6 0
  hold 1.8
  $V drag-path $medium $y $pause $y 1.6 2.4 $edge $y 2.0 0
  hold 1.8
  rest
  finish 1
}

# No resize: a Wide window (924 points) in Columns without the member
# list, then the member list opened (⇧⌘M), where the conversation,
# narrower now, goes to Modern with the sidebar as it was; then closed
# again, and Columns comes back. A pane shown isn't live: the
# conversation's own room decides, once it settles.
flow_size_commit_members() {
  park=(1100 700)                  # off the window: no hover marks on the rows
  # 924 points: Wide (from 910), and Columns' line falls between the
  # conversation's width with the member list (Modern below 936) and without.
  window=(80 60 924 800)
  launch_shown --window-sizes on --message-style columns --demo-history 1000 --set memberList.visible=false
  plain_backdrop
  rest
  record
  hold 1.2
  $V key cmd+shift+m
  rest
  hold 2.6
  $V key cmd+shift+m
  rest
  finish 2.4
}

flow=$1 out=${2:-}
case $flow in
  setup) setup; exit ;;
  restore) quit_vela; restore; exit ;;
esac
fn=flow_${flow//-/_}
(( $+functions[$fn] )) || { echo "No flow named $flow" >&2; exit 2 }
[[ -n $out ]] || { echo "usage: mac-flows.zsh <flow> <out.mov>" >&2; exit 2 }
# A step that fails (an element that never appears) ends the flow, and
# the recording with it, rather than leaving a clip of the wrong thing.
# err_return, not err_exit: zsh 5.9 skips the EXIT trap when err_exit ends
# the script from inside a function, which left screencapture recording
# and Vela open after a failed step. err_return unwinds to here, and the
# failure ends the script at its top level, where the trap runs.
trap '[[ -n $recorder ]] && { kill -INT $recorder; sleep 1; kill -KILL $recorder } 2>/dev/null; [[ -n $backdrop ]] && kill $backdrop 2>/dev/null; quit_vela' EXIT
setopt err_return
$fn
setopt no_err_return
quit_vela
[[ -s $out ]] || { echo "$flow: nothing recorded" >&2; exit 1 }
