#!/bin/zsh
# Regenerates every screenshot on velairc.app from Vela's demo mode (the main
# window, or a Settings pane), plus the social card and the README's
# screenshots. Shots render offscreen (no screen-recording permission, and
# Vela never takes the focus) with scripts/demo-screenshot.sh, then are
# downscaled with sips and encoded as WebP.
#
# The site's pictures open large in a lightbox (Lightbox.vue): the home
# page's shots, every shot of the layout showcase, and every documentation
# shot that opens large (a window, at least 1.15 times as wide as it's
# tall: lightbox.ts, opensLarge) also keep a large copy in
# screenshots/large/, from the same capture, up to 2560 px wide, as AVIF
# (about a third smaller than WebP at that size). A page loads one only
# when its lightbox opens. screenshots-ios.sh does the same for the iPad's.
#
#   website/scripts/screenshots.sh                  # build Release, then shoot everything
#   website/scripts/screenshots.sh build/Vela.app   # use an existing build
#   website/scripts/screenshots.sh build/Vela.app theme-nord home-night
#                                                   # only the named shots
#   website/scripts/screenshots.sh build/Vela.app layouts tweaks
#                                                   # only the home page's layout showcase
#
# Needs cwebp (`brew install webp`), avifenc (`brew install libavif`) and
# Node (for the showcase's list of themes); not the network: the pictures,
# GIFs, videos and link cards in the demo's channels are bundled with the
# app (DemoMedia.swift).
set -euo pipefail

root="${0:A:h:h:h}"          # repository root
out="$root/website/public/screenshots"
public="$root/website/public"
work="$(mktemp -d -t vela-screenshots)"
trap 'rm -rf "$work"' EXIT

if ! command -v cwebp >/dev/null; then
  echo "cwebp not found. Install it with: brew install webp" >&2
  exit 1
fi
if ! command -v avifenc >/dev/null; then
  echo "avifenc not found. Install it with: brew install libavif" >&2
  exit 1
fi

app="${1:-}"
[[ $# -gt 0 ]] && shift
only=("$@")

if [[ -z "$app" ]]; then
  echo "Building Vela (Release)…"
  xcodebuild -project "$root/Vela.xcodeproj" -scheme Vela -configuration Release \
    -destination 'platform=macOS' -derivedDataPath "$root/build/DerivedData" -quiet build \
    2>&1 | grep -vE "CoreSimulator|appintentsmetadataprocessor|^$" || true
  app="$root/build/DerivedData/Build/Products/Release/Vela.app"
fi
app="${app:A}"
[[ -x "$app/Contents/MacOS/Vela" ]] || { echo "No Vela app at $app" >&2; exit 1; }
mkdir -p "$out"

# Every shot's demo starts its clock at 9:41, as the iPhone and iPad shots
# do (screenshots-ios.sh): the messages show the same times in every shot,
# however long the run takes, and #vela never crosses midnight into a Today
# divider, whatever the time of day. They're dated a day with no holiday
# touches too (--holiday-date), so the welcome scene looks as it does most
# of the year, with no December snow or Santa, whatever the month. And the
# layouts don't fit the window's size (--window-sizes off): each shot shows
# the window layout, message style and density it names, at any size. The
# moon GIF in #vela holds the real Moon's phase that morning
# (--demo-moon-today), rather than whichever frame was playing, so every
# shot of a run shows the same Moon. VELA_MOON_DATE=2026-12-31 holds that
# day's Moon instead, to retake a few shots beside ones taken that day
# (--demo-moon-date).
clock=(--demo-clock 9:41 --holiday-date 2026-05-12 --window-sizes off --demo-moon-today ${VELA_MOON_DATE:+--demo-moon-date} ${VELA_MOON_DATE:-})

# The home page's shots that open large, besides the layout showcase's
# (website/index.md: the Inline Media, Apple Intelligence, Integrations and
# Privacy rows, and the theme mosaic), whatever their shape.
large_shots=(home-night home-day media-compact ai-catch-up settings-integrations
  theme-dracula theme-nord theme-catppuccin-latte theme-tokyo-night theme-vela-paper theme-gruvbox-dark)
large_width=2560

# opens_large <capture.png> <name>: whether a shot needs a large copy: the
# home page's (large_shots), and any other at least 1.15 times as wide as
# it's tall, as the documentation's pictures that open large are
# (lightbox.ts, opensLarge). A Settings pane or a sheet taller than that
# is shown across the page at about its own size, so it doesn't open.
opens_large() {
  (( ${large_shots[(Ie)$2]} )) && return 0
  local size=($(sips -g pixelWidth -g pixelHeight "$1" | awk '/pixel(Width|Height)/ { print $2 }'))
  (( size[1] * 100 >= size[2] * 115 ))
}

# large_copy <capture.png> <name>: screenshots/large/<name>.avif, the capture
# itself (a window at 2x), narrowed to large_width if it's wider, never
# widened. Full-colour (4:4:4), so coloured text stays sharp. Call it before
# the capture is downscaled.
large_copy() {
  local png=$1 name=$2
  local big="$work/${name//\//-}-large.png"
  cp "$png" "$big"
  local width=$(sips -g pixelWidth "$big" | awk '/pixelWidth/ { print $2 }')
  (( width > large_width )) && sips --resampleWidth "$large_width" "$big" >/dev/null
  mkdir -p "$out/large/${name:h}"
  avifenc -q 60 -s 6 --yuv 444 -j 2 "$big" "$out/large/$name.avif" >/dev/null
  rm -f "$big"
}

# shot <name> <window size> <output width> [demo args…]
# Shows #vela unless the demo args --select another buffer, or open none
# (--no-networks, --no-selection). The demo's media takes a moment to load
# and decode, even from the bundle, hence --snapshot-delay 8.
shot() {
  local name=$1 size=$2 width=$3
  shift 3
  if (( ${#only} )) && (( ! ${only[(Ie)$name]} )); then return; fi
  local select=(--select "#vela")
  (( ${argv[(Ie)--select]} || ${argv[(Ie)--no-networks]} || ${argv[(Ie)--no-selection]} )) && select=()
  "$root/scripts/demo-screenshot.sh" "$app" "$work/$name.png" \
    --size "$size" --snapshot-delay 8 "${clock[@]}" "${select[@]}" "$@" >/dev/null
  local large=
  if opens_large "$work/$name.png" "$name"; then
    large_copy "$work/$name.png" "$name"
    large=", large $(du -h "$out/large/$name.avif" | cut -f1)"
  fi
  sips -Z "$width" "$work/$name.png" >/dev/null
  cwebp -quiet -q 82 -m 6 -sharp_yuv "$work/$name.png" -o "$out/$name.webp"
  printf '%-28s %s%s\n' "$name.webp" "$(du -h "$out/$name.webp" | cut -f1)" "$large"
}

# Home page: the Inline Media row, in the default dark and light themes.
shot home-night 1400x900 1600 --theme "Vela Night" --preset modern
shot home-day   1400x900 1600 --theme "Vela Day"  --preset modern

# The hero with Vela 2.5's tiles, in the same window: #vela on the left and
# #swift over #vela-offtopic on its right (--tile-splits: Split Right, then
# Split Down), at the widest space between the tiles (navigation.tileGap
# 12: above 0, each tile is a rounded panel over the theme's tile.gap
# color), with #vela the active tile. home-night and home-day stay for the
# Inline Media row.
shot hero-tiles-night 1400x900 1600 --theme "Vela Night" --preset modern --set "navigation.tileGap=12" --tile "#vela" --tile "#swift" --tile "#vela-offtopic" --tile-splits trailing,bottom --active-tile 1
shot hero-tiles-day   1400x900 1600 --theme "Vela Day"   --preset modern --set "navigation.tileGap=12" --tile "#vela" --tile "#swift" --tile "#vela-offtopic" --tile-splits trailing,bottom --active-tile 1

# First launch: the welcome screen (Find Your People) before any network is
# added, at night in the default dark theme and by day in the light one;
# with a topic's channels; and Quick Connect, drawn on its own (a sheet
# isn't in the window's view tree), also with its "I have an account" login
# open.
shot welcome-night 1280x800 1400 --theme "Vela Night" --preset modern --no-networks
shot welcome-day   1280x800 1400 --theme "Vela Day"  --preset modern --no-networks
shot welcome-topic     1280x800 1400 --theme "Vela Night" --preset modern --no-networks --topic programming
shot quick-connect     480x580  960  --theme "Vela Night" --preset modern --quick-connect "##programming"
shot quick-connect-login 480x760 1240 --theme "Vela Night" --preset modern --quick-connect "##programming" --quick-connect-login
# Already Use Vela? and Choose a Nickname, as the first launch shows them
# (the welcome shots above have Choose a Nickname's two buttons, and the
# sidebar's card); Customize Appearance at its first page; and Libera.Chat
# asking for another nickname, with its console's sheet.
shot already-use-vela     1280x800 1400 --theme "Vela Night" --preset modern --no-networks --setup-guide sync
shot choose-a-nickname    1280x800 1400 --theme "Vela Night" --preset modern --no-networks --setup-guide nick
shot customize-appearance 1280x800 1400 --theme "Vela Night" --preset modern --setup-guide theme
shot nick-taken           1280x800 1400 --theme "Vela Night" --preset modern --nick-taken --select "Libera.Chat/*"

# Whole setups, all in Vela Night so they compare at a glance: Vela 1.0–1.4's
# presets (--preset), still used across the guide for a sidebar with Modern
# messages, Classic IRC, tabs on top and tabs in the title bar with Columns.
# Settings → Presets itself is the settings-presets pane shot below.
for preset in classic modern tabbed focus; do
  shot "preset-$preset" 1280x800 1400 --theme "Vela Night" --preset "$preset"
done
# The Focus layout (Settings → Presets): no sidebar and no tabs.
shot layout-focus 1280x800 1400 --theme "Vela Night" --preset modern --layout focus

# Message layouts (the grouped layout is preset-modern).
shot layout-classic 1280x800 1400 --theme "Vela Night" --preset modern --set chat.layout=classic
shot layout-columns 1280x800 1400 --theme "Vela Night" --preset modern --set chat.layout=columns
# Custom, in its default format (Name Above); and its format editor, a
# sheet drawn on its own (--format-editor), with the templates Name Above
# starts Write Your Own… from.
shot layout-custom  1280x800 1400 --theme "Vela Night" --preset modern --set chat.layout=custom
shot message-format-editor 620x640 1240 --theme "Vela Night" --preset modern --set chat.layout=custom \
  --set chat.customFormat=custom --set "chat.actionTemplate=* {nick} [{time}]<br>{text}" \
  --set "chat.noticeTemplate=-{nick}- [{time}]<br>{text}" --format-editor
# Modern with each group's time at the right edge (chat.timestampPosition.grouped).
shot timestamps-right 1280x800 1400 --theme "Vela Night" --preset modern --set chat.timestampPosition.grouped=right

# Window sizes (guide/window-sizes.md), with the sizes on (a later
# --window-sizes on wins over the clock's off): Columns in a Narrow window,
# shown as Modern, with the card that says so held until it's answered
# (--size-card-stays); and a Medium window with the member list shown, the
# sidebar stepped back to its rail.
shot size-card         480x700 960  --theme "Vela Night" --preset modern --window-sizes on --set chat.layout=columns --size-card-stays
shot sidebar-step-back 860x640 1400 --theme "Vela Night" --preset modern --window-sizes on --set memberList.visible=true

# Tab stacks: placements and roundness (top + 0.5 is preset-tabbed).
shot tabs-title-bar 1280x800 1400 --theme "Vela Night" --preset tabbed --set tabs.placement=titleBar
shot tabs-bottom    1280x800 1400 --theme "Vela Night" --preset tabbed --set tabs.placement=bottom
shot tabs-square    1280x800 1400 --theme "Vela Night" --preset tabbed --set tabs.roundness=0
shot tabs-pill      1280x800 1400 --theme "Vela Night" --preset tabbed --set tabs.roundness=1

# The collapsed sidebar (rail).
shot sidebar-rail   1280x800 1400 --theme "Vela Night" --preset modern --set sidebar.collapsed=true

# Search or Commands: on its commands (⇧⌘P), each with what it does, and
# searching messages (⇧⌘F), each dropping down from the title bar's field.
shot command-palette  1280x800 1400 --theme "Vela Night" --preset modern --command-field "> unread"
shot search-messages  1280x800 1400 --theme "Vela Night" --preset modern --command-field release
# Find in Conversation (⌘F): the bar under the title bar, on the fourth
# match of "the" from the newest.
shot find-in-conversation 1280x800 1400 --theme "Vela Night" --preset modern --find the --find-current 4

# Tiles (--tiles turns tiling on in a Release build; Vela Dev has it): two
# conversations side by side; four in a grid, by night and by day; and with
# tabs, the Tiles tab in the network row and a tab for each tile below it.
# --tile names each tile's conversation in reading order, and the first is
# the active one. A bigger window, so each tile has room for its messages.
tiles=(--tiles --tile "#vela" --tile "#swift" --tile marisol --tile "Ergo Testnet/#ergo" --tile-arrangement grid --active-tile 1)
shot tiles-side-by-side 1440x900 1600 --theme "Vela Night" --preset modern --tiles --tile "#vela" --tile "#vela-offtopic" --active-tile 1
shot tiles-grid         1440x900 1600 --theme "Vela Night" --preset modern "${tiles[@]}"
shot tiles-grid-day     1440x900 1600 --theme "Vela Day"   --preset modern "${tiles[@]}"
shot tiles-tabs         1440x900 1600 --theme "Vela Night" --preset tabbed --tiles --tile "#vela" --tile "#swift" --tile "#vela-offtopic" --active-tile 1

# The home page's layout showcase (.vitepress/theme/layoutShowcase.json):
# every window layout, message style and density in each of its themes
# (layouts/; Custom in its first format, Name Above, as on a new install),
# then each option of its "Make It Yours" cards (tweaks/). These
# run four at a time (set VELA_SHOT_JOBS to change that): each demo run is
# its own instance of Vela, with its own settings and Themes folder. Name
# "layouts" or "tweaks", or single shots such as
# layouts/dracula-focus-classic-compact, to make only those.
zmodload zsh/parameter
showcase="$root/website/.vitepress/theme/layoutShowcase.json"
# "id:Name" for each of the showcase's themes, the names from the theme files.
showcase_themes=(${(f)"$(node -e '
  const fs = require("fs")
  const [showcase, dir] = process.argv.slice(1)
  for (const id of JSON.parse(fs.readFileSync(showcase, "utf8")).themes)
    console.log(`${id}:${fs.readFileSync(`${dir}/${id}.json`, "utf8").match(/"name":\s*"([^"]+)"/)[1]}`)
' "$showcase" "$root/Packages/VelaKit/Sources/VelaTheme/BuiltInThemes")"})
mkdir -p "$out/layouts" "$out/tweaks"

# showcase_shot <name> <group> <window size> <output width> [demo args…]
showcase_shot() {
  local name=$1 group=$2 size=$3 width=$4
  shift 4
  if (( ${#only} )) && (( ! ${only[(Ie)$name]} && ! ${only[(Ie)$group]} )); then return; fi
  while (( ${#jobstates} >= ${VELA_SHOT_JOBS:-4} )); do sleep 0.2; done
  (
    local png="$work/${name//\//-}.png"
    if ! "$root/scripts/demo-screenshot.sh" "$app" "$png" --size "$size" "${clock[@]}" "$@" >/dev/null; then
      echo "$name: snapshot failed" >&2
      exit 1
    fi
    large_copy "$png" "$name"
    sips -Z "$width" "$png" >/dev/null
    cwebp -quiet -q 82 -m 6 -sharp_yuv "$png" -o "$out/$name.webp"
    printf '%-44s %s, large %s\n' "$name.webp" "$(du -h "$out/$name.webp" | cut -f1)" "$(du -h "$out/large/$name.avif" | cut -f1)"
  ) &
}

for entry in "${showcase_themes[@]}"; do
  for layout in sidebar tabsOnTop tabsInTitleBar focus; do
    for style in modern classic columns custom; do
      for density in compact standard comfortable; do
        showcase_shot "layouts/${entry%%:*}-$layout-$style-$density" layouts 1280x800 1600 \
          --snapshot-delay 8 --select "#vela" --theme "${entry#*:}" --preset modern \
          --layout "$layout" --message-style "$style" --density "$density"
      done
    done
  done
done

# The cards: a small window on #swift (a few lines of plain text), without
# the member list, so the sidebar fits and the tabs and the conversation get
# the room. card <theme id:Name> <card> <option> [demo args…]
card() {
  local theme=$1 name="$2-$3"
  shift 3
  showcase_shot "tweaks/${theme%%:*}-$name" tweaks 640x416 720 --snapshot-delay 5 --select "#swift" \
    --theme "${theme#*:}" --preset modern --set memberList.visible=false "$@"
}
for entry in "${showcase_themes[@]}"; do
  card "$entry" sidebar open --layout sidebar
  card "$entry" sidebar rail --layout sidebar --set sidebar.collapsed=true
  for placement in top titleBar bottom; do
    card "$entry" tab-placement "$placement" --layout tabsOnTop --set "tabs.placement=$placement"
  done
  card "$entry" tab-corners square  --layout tabsOnTop --set tabs.roundness=0
  card "$entry" tab-corners rounded --layout tabsOnTop
  card "$entry" tab-corners pill    --layout tabsOnTop --set tabs.roundness=1
  for position in top left right; do
    card "$entry" times "$position" --layout focus --set "chat.timestampPosition.grouped=$position"
  done
  card "$entry" avatars off --layout focus
  card "$entry" avatars on  --layout focus --set chat.showAvatars=true
  card "$entry" text-size small    --layout focus --set chat.fontSize=11
  card "$entry" text-size standard --layout focus
  card "$entry" text-size large    --layout focus --set chat.fontSize=16
done
wait

# Inline media. media-compact is #vela with every preview at its smallest;
# the rest show the demo's #media channel (ada's video, theo's article and
# links to an adult and a blocked site) or its blurred #vela-offtopic.
shot media-compact        1280x800 1400 --theme "Vela Night" --preset modern \
  --set media.linkPreviewSize=minimal --set media.videos=compact --set media.imageSize=thumbnail
shot media-link-standard  1280x800 1400 --theme "Vela Night" --preset modern --select "#media"
shot media-link-large     1280x800 1400 --theme "Vela Night" --preset modern --select "#media" \
  --set media.linkPreviewSize=large
shot media-videos-compact 1280x800 1400 --theme "Vela Night" --preset modern --select "#media" \
  --set media.videos=compact
shot media-restrictions   1280x800 1400 --theme "Vela Night" --preset modern --select "#media" \
  --set media.blurImages=true
shot media-blur           1280x800 1400 --theme "Vela Night" --preset modern --select "#vela-offtopic" \
  --set 'translation.autoTranslate=[]'
# #macdev's two unread lines are GIFs; open at the newest so both are in
# view. Each shows its first frame (a snapshot is a still).
shot media-gifs           1280x800 1400 --theme "Vela Night" --preset modern --select "#macdev" \
  --set chat.openAt=newest

# Apple Intelligence: a Catch Me Up card (the demo's summaries are canned)
# and #vela-offtopic's Spanish, Japanese and German lines, translated.
shot ai-catch-up  1280x800 1400 --theme "Vela Night" --preset modern --select "#swift" \
  --set intelligence.catchUpThreshold=1 --catch-up
shot ai-translate 1280x800 1400 --theme "Vela Night" --preset modern --select "#vela-offtopic"

# Recap: Libera.Chat's last four hours (canned results), and in Vela Day,
# #vela's, scrolled down to More detail on its first topic and For you.
shot recap-night 780x1000 1100 --theme "Vela Night" --preset modern --recap --recap-place network --recap-span 240
shot recap-day   780x1000 1100 --theme "Vela Day" --preset modern --recap --recap-span 240 \
  --recap-detail --settings-scroll 290

# Activity: the bell's list of mentions, highlight words and replies, open
# under the bell in #vela's header.
shot activity 1280x800 1400 --theme "Vela Night" --preset modern --activity

# A theme accent other than the default, in the main window.
shot accent-purple 1280x800 1400 --theme "Vela Night" --preset modern --accent Purple

# Settings panes, 820 points wide; the heights crop each shot to whole
# sections. --settings-scroll scrolls the pane down first, and a large number
# scrolls to the end. Keep every shot at least 560 points tall: Settings'
# sidebar needs that much to show all its panes.
pane() {
  local name=$1 size=$2 pane=$3
  shift 3
  shot "$name" "$size" 1200 --theme "Vela Night" --preset modern --settings-pane "$pane" "$@"
}
# Settings → Presets: the window layouts, message styles and densities, down
# to the preview.
pane settings-presets      820x1337 presets
# By Window Size, open, in Settings → Messages (with Columns, so Narrow
# and Medium name what Vela shows for it) and in Settings → Layout.
pane settings-messages-by-size 820x900 messages --window-sizes on --set chat.layout=columns --settings-section bySize
pane settings-layout-by-size   820x900 layout --window-sizes on --settings-section bySize
# The Presets rows at the top of Settings → Appearance.
pane settings-appearance-presets 820x560 appearance
# The whole Intelligence pane: Catch Me Up, Recap, Translation, Writing
# Tools, and the links to AI Providers, AI Privacy and Integrations.
pane settings-intelligence 820x1030 intelligence
# AI Providers and the whole of AI Privacy. Demo mode has no providers and
# never looks for Ollama or LM Studio, so these show Apple Intelligence, the
# default model and the empty states.
pane settings-ai-providers 820x640 aiProviders
pane settings-ai-privacy   820x780 aiPrivacy
# Integrations: Alfred, Raycast, and Shortcuts and Siri; then Shortcuts and
# Siri, and Spotlight; then Spotlight, and AppleScript and vela:// links, at
# the end. Alfred's line says whether it's installed on this Mac.
pane settings-integrations 820x845 integrations
pane settings-siri         820x604 integrations --settings-scroll 452
pane settings-automation   820x593 integrations --settings-scroll 9999
# Timestamps, with Position for the current layout (Modern) and Other
# layouts, and the first rows of Conversation.
pane settings-timestamps   820x606 messages --settings-scroll 1146
# Typing and Memory; then the end of Typing, Memory and History (Save message
# history, off as for a new install); Chat logs follows them at the end of
# the pane.
pane settings-typing       820x633 messages --settings-scroll 2182
pane settings-history      820x560 messages --settings-scroll 2532
pane settings-chat-logs    820x575 messages --settings-scroll 9999 --set logging.enabled=true
# Scrolled past Your Nickname, to the networks, Connection and Channels.
pane settings-channels     820x736 networks --settings-scroll 400
# Updates, in the demo's "up to date" state.
pane settings-updates      820x620 updates
# Appearance from the top down to Accent color and the first theme cards.
pane settings-accent       820x952 appearance --accent Cyan
# The last two rows of theme cards, drawn from each theme's colors, down to
# the end of "Make Your Own".
pane settings-themes       820x725 appearance --settings-scroll 1628
pane settings-app-icon     820x748 appearance --settings-scroll 9999 --set appearance.appIcon=sunrise
pane settings-dock         820x580 notifications --settings-scroll 262
# The whole of Settings → Accessibility, in Vela's default theme.
shot settings-accessibility 820x900 1200 --theme "Vela Night" --preset modern --settings-pane accessibility
# A theme file with typos (screenshot-themes/harbor.json, copied into the
# demo's own Themes folder): what Settings → Appearance says about it.
pane settings-theme-problems 820x580 appearance --themes-dir "$root/website/scripts/screenshot-themes" \
  --settings-scroll 2792

# The settings editor (Settings → Advanced): the UI view, filtered to
# @modified, and the JSON view of a small settings.json with a typo and a
# bad value. --settings-json-text saves the file first; the other
# --settings-json-* flags take a UTF-16 offset into the text (ASCII here).
pane settings-editor          820x660 advanced
pane settings-editor-modified 820x600 advanced --settings-search "@modified"
settings_json=$(cat <<'EOF'
// Comments and trailing commas are fine.
{
    // Always Palenight
    "appearance.theme": "Palenight",
    "appearance.switching": "fixed",
    "appearance.messageBoxBorder": "accent",

    /* Messages */
    "chat.layout": "columns",
    "chat.fontSzie": 14,
    "chat.clock": "24-hour",
    "chat.timestampSeconds": true,

    // Three months is plenty
    "history.retentionDays": 90,
}
EOF
)
# The same file with a setting half typed, for the suggestions list.
settings_json_typing=${settings_json/'"chat.timestampSeconds": true,'/'"chat.timestampSeconds": true,
    "media.'}
offset() { local index=${1[(i)$2]}; print $(( index - 1 )) }   # where $2 starts in $1
json() {
  local name=$1 size=$2
  shift 2
  shot "$name" "$size" 1400 --theme "Vela Night" --preset modern --settings-pane advanced \
    --settings-mode json --settings-json-text "$settings_json" "$@"
}
json settings-json          1040x620 --settings-json-defaults
json settings-json-complete 820x600 --settings-json-unsaved "$settings_json_typing" \
  --settings-json-complete $(( $(offset "$settings_json_typing" '"media.') + 7 ))
json settings-json-problems 820x560 --settings-json-problems \
  --settings-json-hover $(( $(offset "$settings_json" '"chat.fontSzie"') + 3 ))
json settings-json-hover    820x560 \
  --settings-json-hover $(( $(offset "$settings_json" '"history.retentionDays"') + 3 ))

# One shot per built-in theme, for the theme gallery.
themes=(
  vela-night:"Vela Night" vela-midnight:"Vela Midnight" vela-twilight:"Vela Twilight"
  vela-day:"Vela Day" vela-noon:"Vela Noon" vela-dawn:"Vela Dawn"
  vela-night-high-contrast:"Vela Night High Contrast" vela-day-high-contrast:"Vela Day High Contrast"
  palenight:Palenight lighter:Lighter oceanic:Oceanic darker:Darker ocean:Ocean
  deepforest:Deepforest volcano:Volcano sandy-beach:"Sandy Beach"
  vela-graphite:"Vela Graphite" vela-paper:"Vela Paper" vela-mist:"Vela Mist"
  dracula:Dracula nord:Nord catppuccin-latte:"Catppuccin Latte" catppuccin-mocha:"Catppuccin Mocha"
  tokyo-night:"Tokyo Night" one-dark:"One Dark" gruvbox-dark:"Gruvbox Dark"
  solarized-dark:"Solarized Dark" solarized-light:"Solarized Light" rose-pine:"Rosé Pine"
)
for entry in "${themes[@]}"; do
  shot "theme-${entry%%:*}" 1280x800 1200 --theme "${entry#*:}" --preset modern
done

# Finding channels: Discover, Find Channels and a network's channels. The
# demo answers for erkstats.info offline.
shot discover      1280x800 1400 --theme "Vela Night" --preset modern --discover
shot find-channels 700x640  1000 --theme "Vela Night" --preset modern --find-channels
shot channel-list  1000x700 1200 --theme "Vela Night" --preset modern --channel-list Libera.Chat

# Social card (Open Graph / Twitter): the app icon, name and tagline beside the
# hero window, drawn by social-card.swift.
if (( ! ${#only} )) || (( ${only[(Ie)og-image]} )); then
  "$root/scripts/demo-screenshot.sh" "$app" "$work/og-shot.png" \
    --size 1400x900 --snapshot-delay 8 "${clock[@]}" --select "#vela" --theme "Vela Night" --preset modern >/dev/null
  swift "$root/website/scripts/social-card.swift" \
    "$root/docs/vela-icon.png" "$work/og-shot.png" "$work/og-image.png"
  sips -s format jpeg -s formatOptions 86 "$work/og-image.png" --out "$public/og-image.jpg" >/dev/null
  printf '%-28s %s\n' "og-image.jpg" "$(du -h "$public/og-image.jpg" | cut -f1)"
fi

# The README's screenshots (docs/screenshots), as PNGs 1600 pixels wide.
readme() {
  local name=$1 size=$2
  shift 2
  if (( ${#only} )) && (( ! ${only[(Ie)$name]} )); then return; fi
  "$root/scripts/demo-screenshot.sh" "$app" "$work/$name.png" \
    --size "$size" --snapshot-delay 8 "${clock[@]}" --select "#vela" "$@" >/dev/null
  sips -Z 1600 "$work/$name.png" --out "$root/docs/screenshots/$name.png" >/dev/null
  printf '%-28s %s\n' "$name.png" "$(du -h "$root/docs/screenshots/$name.png" | cut -f1)"
}
readme modern-night         1400x900 --theme "Vela Night"       --preset modern
readme classic-graphite     1400x900 --theme "Vela Graphite" --preset classic
readme focus-tabs-night     1280x800 --theme "Vela Night"       --preset focus
readme tabbed-day           1280x800 --theme "Vela Day"        --preset tabbed
