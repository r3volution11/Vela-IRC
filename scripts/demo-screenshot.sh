#!/bin/zsh
# Renders Vela's main window (or a Settings pane) in demo mode to a PNG and
# quits. The window is hosted offscreen and stays invisible, and Vela opens
# hidden without taking the focus; no screen-recording permission needed.
#
#   scripts/demo-screenshot.sh <Vela.app> <out.png> [demo args…]
#   scripts/demo-screenshot.sh build/Vela.app shot.png --theme Lighter --preset tabbed --size 1280x800
#
# Demo args: --theme <name>,
#            --layout sidebar|tabsOnTop|tabsInTitleBar|focus,
#            --message-style modern|classic|columns|custom,
#            --density compact|standard|comfortable (Settings → Presets),
#            --preset classic|modern|tabbed|focus (Vela 1.0–1.4's whole setups),
#            --set key=value (any settings.json key), --size WxH,
#            --snapshot-delay <seconds> (default 3; raise it for remote images),
#            --demo-clock <H:MM> (the demo's time as it starts, 24-hour, e.g.
#              9:41 or 21:05: its messages and the times shown against now
#              count from it, not from the real time),
#            --demo-moon-today (#vela's moon GIF holds the real Moon's
#              phase on the demo's date, rather than whichever frame was
#              playing), --demo-moon-date <YYYY-MM-DD> (that day's Moon,
#              at the demo's time of day),
#            --select <buffer> ("#swift" or "OFTC/#debian"), --catch-up,
#            --activity (the Activity list open under the bell),
#            --palette commands|buffers (Search or Commands on its
#              commands, or Go to Conversation, open),
#            --command-field <text> (Search or Commands open with <text>
#              typed: "release" searches messages, "> unread" lists
#              commands),
#            --no-networks (no networks: the first launch's welcome screen),
#            --topic <id> (the welcome screen or Discover on a topic, e.g.
#              programming, with its channels),
#            --channel-list <network> (that network's channel list window,
#              1000x700; --channel-list-select <channel> selects one, with
#              its topic and Join beside the list),
#            --quick-connect <channel> (Quick Connect for a demo channel, e.g.
#              "##programming", drawn on its own, 480x600 unless --size is
#              given; --quick-connect-phase connecting|joining|nick-in-use|
#              registered-only|cannot-connect|login-failed shows it at that
#              step, and --quick-connect-login opens its "I have an
#              account" login),
#            --no-selection (the demo's networks with no conversation open),
#            --demo-busy (more than fits, for rows that scroll: Libera.Chat
#              with 32 channels, some with long names, and four private
#              conversations, and six networks in all, with unread lines
#              and mentions spread across them; #vela stays open),
#            --setup-guide sync|nick|theme|layout|text|sidebar (Set Up Vela
#              open on that page; sync is Already Use Vela? and nick is
#              Your Nickname, as on first launch),
#            --icloud-networks (with sync: another device's networks are
#              in iCloud, and Sync with iCloud brings the demo's after two
#              seconds), --icloud-slow (with sync: iCloud never answers),
#              --icloud-sync (with sync: Sync with iCloud chosen at once),
#            --nick-filled (Choose a Nickname filled in, with two backups),
#              --nick-advanced (its Advanced open), --nick-focus (its
#              nickname field focused),
#            --nick-taken (Libera.Chat asking for another nickname, its
#              console open unless --select picks another conversation),
#            --welcome-search <text> (Find Your People's search typed, the
#              field focused), --setup-guide-offer (the card offering
#              Customize Appearance to Vela 1 upgraders),
#            --history-kept (the card saying chat history is still saved,
#              as after an upgrade that kept it; the cards come once the
#              launch settles, so give --snapshot-delay 6),
#            --size-card-stays (the window size's card, which comes a
#              second after Vela shows Modern for Columns in a narrow
#              window, stays until it's answered rather than going after
#              a few moments),
#            --accent <name> (one of the theme's accent swatches, e.g. Cyan),
#            --whats-new (the What's New window, 560x640 unless --size is
#              given; --whats-new-frame poster|<seconds> shows a still of
#              each headline's clip, as a snapshot can't show one playing,
#              and --settings-scroll <points> scrolls it down),
#            --settings-pane <pane> (presets, appearance, layout, messages,
#              media, networks, notifications, intelligence, aiProviders,
#              aiPrivacy, integrations, updates, advanced; renders the
#              Settings window instead, 820x600 unless --size is given),
#            --settings-scroll <points> (scroll the pane down first),
#            --settings-section <id> (scroll the pane to that section,
#              e.g. bySize, which opens By Window Size),
#            --ai-providers (AI providers set up, for Settings → AI
#              Providers and AI Privacy: OpenAI, Anthropic, Google Gemini
#              and Ollama, with LM Studio found running; never online),
#            --theme-editor <theme> (renders the Theme Editor started from
#              that theme, 760x680 unless --size is given),
#            --themes-dir <folder> (theme files to offer, e.g. one with
#              "vibrancy"; copied in, so the folder is never changed)
#
# Demo mode never touches your real Themes folder: without --themes-dir it
# shows the built-in themes only.
set -euo pipefail
app="${1:A}"; out="${2:A}"; shift 2
rm -f "$out"
# The app is sandboxed, so it writes into its container's tmp and we copy out.
# Release builds are io.github.r3volution11.Vela; Debug ("Vela Dev") builds
# end in .dev and have their own container.
bundle_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist" 2>/dev/null || echo io.github.r3volution11.Vela)
container_tmp="$HOME/Library/Containers/$bundle_id/Data/tmp"
mkdir -p "$container_tmp"
tmp_out="$container_tmp/snapshot-$$.png"
# The sandbox can't read arbitrary folders, so --themes-dir is staged in the
# container's tmp first.
args=()
staged_themes=""
while (( $# )); do
  if [[ "$1" == --themes-dir && $# -ge 2 ]]; then
    staged_themes="$container_tmp/themes-$$"
    rm -rf "$staged_themes"; mkdir -p "$staged_themes"
    cp "${2:A}"/*.json(N) "${2:A}"/*.jsonc(N) "$staged_themes"/ 2>/dev/null || true
    args+=(--themes-dir "$staged_themes")
    shift 2
  else
    args+=("$1")
    shift
  fi
done
# Launched hidden (-j) and in the background (-g), as a new instance (-n)
# that this waits for (-W): running the binary directly would activate Vela
# and take the focus from whatever you're working in.
open -g -j -n -W -a "$app" --args --demo --snapshot "$tmp_out" "${args[@]}" >/dev/null 2>&1 || true
[[ -n "$staged_themes" ]] && rm -rf "$staged_themes"
if [[ -f "$tmp_out" ]]; then mv "$tmp_out" "$out"; echo "$out"; else echo "snapshot failed" >&2; exit 1; fi
