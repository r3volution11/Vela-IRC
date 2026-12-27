# Vela Roadmap

## Milestone 1: a usable v1 (shipped in 1.0.0)

- [x] Project scaffold: Xcode app target, `VelaKit` package, CI, MPL-2.0
- [x] Demo mode with offscreen screenshots (`scripts/demo-screenshot.sh`)
- [x] **IRC core**
  - [x] Message parsing with IRCv3 tags
  - [x] TLS connections
  - [x] CAP 302 negotiation
  - [x] SASL PLAIN/EXTERNAL and client certificates
  - [x] ISUPPORT and casemapping
  - [x] Reconnect with backoff
  - [x] STS
- [x] **Storage**
  - [x] SQLite scrollback with FTS5
  - [x] [VS Code](https://code.visualstudio.com)-style `settings.json` with live reload
  - [x] Comment- and format-preserving writes to `settings.json`, with validation (unknown keys, types, ranges)
  - [x] Network configs
  - [x] Keychain secrets
- [x] **Theme engine**
  - [x] Token registry with fallback chains
  - [x] JSON(C) theme files, `include`, and `colorCustomizations` overrides
  - [x] Live reload
  - [x] VS Code theme import (`.json` / `.vsix`)
  - [x] Generated JSON Schema
  - [x] ~21 built-in themes
  - [x] Per-theme accent colors, picked from each theme's own palette
- [x] **Window**
  - [x] Fully themed custom 3-pane window shell
  - [x] Compact sidebar that collapses to a rail
  - [x] [Vivaldi](https://vivaldi.com)-style two-level tab stacks (top / title bar / bottom, square-to-pill corners)
  - [x] Member list
- [x] **Presets:** a window layout (Sidebar, Tabs on Top, Tabs in Title Bar, Focus), a message style (Modern, Classic IRC, Columns) and a density (Compact, Standard, Comfortable), combined freely
- [x] **Message layouts:** Classic, Modern and Columns
- [x] **Chat rendering**
  - [x] [mIRC](https://www.mirc.com) formatting and colors
  - [x] Nick colors
  - [x] Collapsed join/part
  - [x] Unread markers and day separators
- [x] **Inline media**
  - [x] Images and animated GIF/WebP
  - [x] Link previews in three sizes (Minimal, Standard, Large)
  - [x] YouTube/Vimeo/Twitch/Streamable players: compact or full, expand to fill the window, one at a time, pause when out of view
  - [x] Media policy: per network/channel, per-site rules (everything / text only / nothing), size limits
  - [x] Adult-site filter with a bundled, on-device list and RTA label detection
  - [x] Blur images until clicked, everywhere or per channel
- [x] **IRCv3 chat**
  - [x] Reactions, replies, typing indicators, redaction
  - [x] `chathistory` paging
- [x] **Bouncers:** [soju](https://soju.im) (`bouncer-networks`) and [ZNC](https://znc.in) (`playback`, `self-message`)
- [x] **Settings window**
  - [x] Theme gallery
  - [x] Network editor with SASL and certificates
  - [x] Notifications
  - [x] VS Code-style settings editor: every setting in a searchable UI view (filters, Modified, chip fields, per-theme color overrides, unknown keys), and a JSON view with completion, inline problems, hover docs and the defaults alongside
- [x] **Basic in-app theme editor** with live preview
- [x] **Typing:** IRC-safe spelling, grammar, autocorrect, text replacements and smart quotes, following macOS until changed
- [x] **Apple Intelligence**
  - [x] Catch Me Up: on-device summaries of what you missed
  - [x] Writing Tools in the message field
  - [x] On-device message translation, per message or per channel
- [x] **Siri, Shortcuts and Spotlight:** App Shortcuts phrases, Shortcuts actions, channel names in Spotlight, and the macOS 27 Siri messages domain

## Milestone 2: updates and the keyboard (1.1.0)

- [x] **Updates:** Vela updates itself with [Sparkle](https://sparkle-project.org), from a signed feed on velairc.app, with an About window and **Settings → Updates**
- [x] **What's New** after an update, with notices about anything that changed for you
- [x] **Keyboard navigation everywhere:** focus areas for the sidebar or tabs, the messages, the message box and the member list (⌥⌘1–⌥⌘4, F6), messages from the keyboard, Safari-style tab switching, moving tabs, and ⌘W to close the tab
- [x] **Channels:** Leave and Remove, detach and hide on bouncers, Reopen Closed Channel (⇧⌘T) and undo
- [x] **Message history saving is optional,** off for new installs
- [x] **Emoji picker and send button** in the message box
- [x] **Tabs shrink to fit** before they scroll
- [x] **Nick colors in message text,** with your own nick's color kept for you
- [x] **Catch Me Up:** bouncer replays count, one summary at a time, progress, and Siri hands long catch-ups to Vela
- [x] **A redesigned welcome screen**

## Milestone 3: your models, your tools (1.5.0)

- [x] **Presets** as three choices that combine freely: window layout, message style and density, with the new **Focus** layout
- [x] **AI providers:** Catch Me Up and Recap with OpenAI, Anthropic or Google Gemini and your own key, or Ollama and LM Studio on your Mac, with **Settings → AI Privacy**
- [x] **Automation:** `vela://` links and an AppleScript dictionary
- [x] **Message search,** and your saved messages in Spotlight (opt-in)
- [x] **Integrations:** **Settings → Integrations**, an Alfred workflow and a Raycast extension

## Milestone 4: GIFs and your mentions (1.6.0)

- [x] **GIF search** in the emoji picker, from KLIPY (or GIPHY with your own key), sent as a link
- [x] **Activity:** your mentions, highlight words and replies to you in every channel, in a list behind a bell, with a jump to each message
- [x] **Replies to you count as mentions,** in notifications and badges too

## Milestone 5: betas (1.6.1)

- [x] **Beta updates:** choose **Stable** or **Beta** in **Settings → Updates** to get early versions in the same Vela, with your own networks and history

## Milestone 6: Vela on iPhone, iPad and the Mac App Store (2.0)

- [x] **Vela on iPhone and iPad:** the same Vela, laid out for touch, with the Mac's menus and shortcuts on iPad
- [x] **The Mac App Store edition,** beside the direct download, with Community Terms in App Store builds
- [x] **iCloud sync** of networks, passwords, settings and themes
- [x] **Discover and Find Channels,** **Quick Connect** for networks you haven't added, and channel links that open in Vela
- [x] **Report, Ignore and Hide**
- [x] **Day and night themes,** with Vela Night and its partners, and two high-contrast themes
- [x] **Accessibility across Vela:** VoiceOver, the keyboard alone, large text, and the system's motion, contrast and color settings
- [x] **Read markers** (`draft/read-marker`), so what you read on one device is read on the others

## Milestone 7: tiles (2.5)

- [x] **Tiles:** several conversations at once in one window, up to six on the Mac, four on iPad and two on iPhone, each with its own message box
- [x] Split, drag onto a tile, arrange side by side, stacked or in a grid, and resize with the dividers
- [x] Tiles in the tab stacks, with Tile Tab Stack and Untile
- [x] Folding when the window is too small, and on iPhone while the keyboard is up
- [x] Tiles reopen at launch on each device, never synced

## Milestone 8: message formats (2.6)

- [x] **A Custom message layout:** each message drawn in a format, Name Above, Instant Message, Time After the Text or Log File, or one you write
- [x] A format editor with buttons to insert fields and styles, a live preview, and plain words for what's wrong with a template

## Milestone 9: window sizes (2.7)

- [x] **Layouts that fit the window:** each window, conversation and tile is Narrow, Medium, Wide or Short, and Vela picks what fits there, as a responsive website does
- [x] **By Window Size** in Settings → Messages and Settings → Layout, to choose the message style, the density and the window layout for each size
- [x] **Fit layouts to the window,** one switch to turn the sizes off and keep your layout at every size, as 2.6 did

## Later

- **Private Cloud Compute for long catch-ups** in releases (opt-in, macOS 27; built, in development builds for now), once Apple grants Vela the entitlement

- **Uploads:** paste or drag images, via IRCv3 FILEHOST (soju) and a custom uploader config
- **Per-network/per-channel themes**
- **More IRCv3:**
  - `draft/multiline`
  - `draft/metadata-2` avatars
  - Message edits once the spec is ratified
- **IRC scripts and plugins** inside Vela
- **DCC** file transfer and chat
- **Accessibility:** a full VoiceOver audit
