<p align="center">
  <img src="docs/vela-icon.png" width="128" height="128" alt="Vela icon">
</p>

<h1 align="center">Vela</h1>

<p align="center">
  A modern, deeply themable IRC client for macOS.<br>
  IRCv3 · inline media · on-device Apple Intelligence · VS Code-style themes
</p>

<p align="center">
  <a href="https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg"><b>Download for macOS</b></a> ·
  <a href="https://velairc.app">Website &amp; docs</a> ·
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="ROADMAP.md">Roadmap</a>
</p>

<p align="center">
  <a href="https://github.com/r3volution11/Vela-IRC/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/r3volution11/Vela-IRC?label=release&color=ab47bc"></a>
  <a href="https://github.com/r3volution11/Vela-IRC/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/r3volution11/Vela-IRC/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="macOS 26+" src="https://img.shields.io/badge/macOS-26%2B-82aaff">
  <a href="LICENSE"><img alt="License: MPL-2.0" src="https://img.shields.io/badge/license-MPL--2.0-c3e88d"></a>
</p>

<p align="center">
  <img src="docs/screenshots/modern-palenight.png" alt="Vela in Palenight with the sidebar and Modern messages: grouped messages, an inline GIF, reactions and a link card" width="100%">
</p>

<table>
  <tr>
    <td><img src="docs/screenshots/focus-tabs-palenight.png" alt="Tabs in the title bar as pills, with Columns messages"></td>
    <td><img src="docs/screenshots/classic-graphite.png" alt="Classic IRC messages in Vela Graphite: monospace one-line messages"></td>
  </tr>
  <tr>
    <td align="center"><sub>Tabs in the title bar · Columns</sub></td>
    <td align="center"><sub>Classic IRC · Vela Graphite</sub></td>
  </tr>
</table>

## Contents

- [Install](#install)
- [Why Vela?](#why-vela)
- [Features](#features)
- [Getting started](#getting-started)
- [Keyboard shortcuts](#keyboard-shortcuts)
- [Customizing Vela](#customizing-vela)
- [Privacy](#privacy)
- [Building from source](#building-from-source)
- [Project layout](#project-layout)
- [Contributing](#contributing)
- [License and credits](#license-and-credits)

## Install

1. Download **[Vela.dmg](https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg)**, the latest release.
2. Open it and drag **Vela** into **Applications**.
3. Launch Vela from Applications or Spotlight.

Requirements:

- macOS 26 Tahoe or later, on Apple silicon or Intel.
- Releases are signed with a Developer ID and notarized by Apple, so they open without security warnings.

Vela updates itself from version 1.1: it checks once a day and offers a new version when you open it. **Vela → Check for Updates…** checks right away, and **Settings → Updates** has the switches. See [Updates](https://velairc.app/guide/updates). Vela 1.0 has no updater, so to move from 1.0, quit it and install the latest Vela.dmg over it once; your settings, networks and saved history stay.

The full user guide is at **[velairc.app](https://velairc.app)**.

## Why Vela?

IRC is simple, open and everywhere, but IRC clients on the Mac have stood still. Vela pairs IRC's simplicity with what people now expect from chat: inline media, reactions, replies and a polished native interface. It is built around one idea: **make Vela work the way you want.**

- **Every pixel is themable.** You can import [VS Code](https://code.visualstudio.com) themes, edit themes live and override any color from `settings.json`.
- **Navigation is your choice.** Use a sidebar (or a thin rail) if you're on many networks, [Vivaldi](https://vivaldi.com)-style tab stacks if you're on a few, or Focus for nothing but the conversation.
- **Three message styles.** Pick Modern (grouped under each name), Classic IRC one-liners, or Columns.
- **Presets get you started.** Pick a window layout, a message style and a density, in any combination, without getting into the weeds.
- **It works with the rest of your Mac.** Siri, Shortcuts, Spotlight, Alfred, Raycast, AppleScript and `vela://` links can all reach your conversations.

## Features

### Themes everywhere

- **Every surface** draws from named color tokens, the way VS Code themes work: the title bar, sidebar and rail, tabs, chat, input, member list, embeds and settings.
- **29 built-in themes:**
  - Vela originals: Vela Night (the default), Vela Midnight and Vela Twilight, their light partners Vela Day, Vela Noon and Vela Dawn, Vela Night High Contrast and Vela Day High Contrast for low vision, and Vela Graphite, Vela Paper and Vela Mist.
  - Material-inspired: Palenight, Lighter (the default light theme), Oceanic, Darker, Ocean, Deepforest, Volcano and Sandy Beach.
  - Thank you to [Mattia Astorino](https://github.com/equinusocio), whose Material Theme, Palenight above all, is where Vela's look began. It lives on as [Vira Theme](https://www.vira.build).
  - Ports of popular editor themes: [Dracula](https://draculatheme.com), [Nord](https://www.nordtheme.com), [Catppuccin](https://catppuccin.com) Latte and Mocha, [Tokyo Night](https://github.com/tokyo-night/tokyo-night-vscode-theme), [One Dark](https://binaryify.github.io/OneDark-Pro/), [Gruvbox](https://github.com/morhetz/gruvbox) Dark, [Solarized](https://ethanschoonover.com/solarized/) Dark and Light, and [Rosé Pine](https://rosepinetheme.com).
- **Select Theme** in the command palette previews each theme live as you move through the list.
- **Accent colors:** switch a theme's accent to one of its own colors in Settings → Appearance. Each theme keeps its own choice, and text stays readable.
- **Can follow macOS** light and dark appearance, using a theme you pick for each.
- **Theme editor** with color wells for every token, contrast warnings and live preview of the whole app.
- **Import VS Code themes** (`.json` or `.vsix`). Editor, sidebar, list, input, badge and terminal ANSI colors map onto Vela's tokens automatically.
- **Theme files are JSON (comments allowed),** with `include` for inheritance and a published JSON Schema for autocomplete. They reload live as you edit them.
- **`appearance.colorCustomizations`** in `settings.json` overrides any token, globally or for one theme (`"[Palenight]": { … }`).

### Navigation and layout

- **Sidebar:** a compact network/channel tree with unread and mention badges. It collapses to a thin icon rail, and the window buttons stack vertically to fit. Hover the rail to peek at the full tree.
- **Focus:** no sidebar and no tabs, just the conversation with its name and topic above it. Switch with ⌘P, ⌘1–⌘9 or the **Go** menu.
- **Tab stacks:** Vivaldi-style two-level tabs, with networks on top and that network's channels below.
  - Place them **at the top**, **in the title bar** or **above the input**.
  - Corners range from square to pill.
  - The network row hides automatically when you're on a single network.
- **Leave, remove and reopen:** **Leave Channel** keeps a channel in the list, dimmed; a tab's × and **Remove Channel…** take it out, and off the network's auto-join list. Through ZNC or soju, leaving detaches the channel instead, so the bouncer stays in it and keeps its history, and a detached channel can be hidden. ⌘Z undoes each, and ⇧⌘T or **File → Recently Closed** reopens removed and hidden channels and closed conversations where they were.
- **Message layouts:**
  - **Modern** — one name header per run of messages
  - **Classic** — `[12:01] <nick> text`
  - **Compact columns** — time, right-aligned nick, then text
- **Fine-tuning:** fonts (including a monospace mode), line and message spacing, timestamps, nick colors (in message text too) and optional avatars. Join/part/quit noise can be shown, collapsed into one line, or hidden.
- **Tabs fit the window:** when a row is too wide, the other tabs shrink, longest names first, so every tab stays in view, and the selected one keeps its whole name.

### Presets

**Settings → Presets** has three choices that combine freely, each changing only its own settings, with little 8-bit pictures of each choice in your theme's colors and a live preview. They're in the **View** menu and the command palette too. Presets never touch your theme, and you can keep tweaking afterwards.

| Choice | Options |
|---|---|
| **Window Layout** | **Sidebar**, **Tabs on Top**, **Tabs in Title Bar**, or **Focus** (no navigation at all: switch with ⌘P or ⌘1–⌘9) |
| **Message Style** | **Modern** (grouped under each name), **Classic IRC** (`[time] <nick> message`, monospaced) or **Columns** |
| **Density** | **Compact**, **Standard** or **Comfortable** line and message spacing (never your font size) |

### Messages and media

- **Inline images and animated GIFs.** Click one to view it full size.
- **Link previews** with the page title, description, site name and thumbnail, accented with the page's own theme color.
- **Video players** for YouTube, Vimeo, Twitch, Streamable and Reddit. The player loads only when you press play, and you can expand it to fill the window.
- **GIFs from Tenor, GIPHY, Imgur and KLIPY** play inline, on Tenor and GIPHY even from a link to the GIF's page. The website lists [every supported media site](https://velairc.app/reference/media-sites) and the links Vela recognizes on each; that list is generated from the code and checked against the real sites every week.
- **Your choice of size:** Minimal, Standard or Large link previews, full or compact videos, and full-size or thumbnail images.
- **Site rules and an adult-site filter:** show everything, text only or nothing per site. Adult sites' previews are hidden by default, checked on your Mac against a list bundled with Vela. Images can stay blurred until clicked.
- **[mIRC](https://www.mirc.com) formatting:** bold, italic, underline, strikethrough, monospace, colors (including hex) and reverse.
- **Reactions, replies, typing indicators and message deletion,** where the server supports IRCv3 message tags.
- **Activity:** a bell beside the member list button lists every time someone in a channel said your nick or a highlight word, or replied to you, while you weren't looking, including mentions your bouncer replays. Click one to jump to the message. Replies to you count as mentions everywhere, in notifications and badges too.
- **Day dividers, a "New" marker** at your last read position, and a "Jump to Present" button.

### Apple Intelligence, Siri and Shortcuts

- **Catch Me Up:** back in a busy channel, a summary of what you missed, topic by topic, including what your bouncer replayed. Apple Intelligence writes it on your Mac, or a model of your own does. Letting long ones use Apple's Private Cloud Compute (macOS 27, opt-in) comes in a later version; for now it's only in development builds.
- **Recap:** a report in a window of its own, for a channel, a network or everything, for anyone or one person, since your first unread message or over any span: an overview, the topics, what was for you (and whether you answered), what was decided and who'll do what, and the links shared, each linked to its message, with **More detail** on any of them. Or the same messages as a plain log, no Apple Intelligence needed. Copy or save it as Markdown; nothing is kept once you close it.
- **Your own AI models:** have Catch Me Up and Recap written by OpenAI, Anthropic (Claude) or Google Gemini with your own API key, or by a model on your Mac with Ollama or LM Studio, on any Mac. **Settings → AI Providers** finds Ollama and LM Studio when they're running (**Connect**: no key, no account) and walks you through getting a key, pasting it and testing it. **Settings → AI Privacy** says what's sent where, and takes your OK back. Vela asks before a provider is first sent anything, and never sends channel, network or server names; keys stay in your Keychain.
- **Translation:** translate a message from another language, or a whole channel as messages arrive, on your Mac with Apple's Translation framework. No Apple Intelligence needed.
- **Writing Tools** in the message field, where Apple Intelligence is available.
- **Siri and Shortcuts:** ask Siri to catch you up, check your mentions, send a message, open a channel or set you away, and use the same actions in your own shortcuts.
- **Spotlight:** your channels and the people you talk to in private show up in Spotlight, with **Search in Vela** for your messages. Spotlight can search your saved messages too, if you turn that on (off by default).

### IRC done properly

- **Secure connections:** TLS with certificate validation, plus an opt-in "Allow invalid certificates" for self-signed bouncers.
- **Authentication:** SASL PLAIN and EXTERNAL, client certificates, and server passwords. All secrets live in the macOS Keychain.
- **IRCv3:**
  - `server-time`, `echo-message`, `batch`, `labeled-response`, `chathistory`
  - `message-tags`, `away-notify`, `account-notify`, `extended-join`, `multi-prefix`, `userhost-in-names`
  - `setname`, `chghost`, `invite-notify`, `cap-notify`, STS, `message-redaction`
- **Reconnection:** automatic, with backoff, including after sleep/wake and network changes.
- **Bouncers:**
  - **[ZNC](https://znc.in):** server-password login, `self-message`, `playback`, server-time.
  - **[soju](https://soju.im):** your bouncer's networks appear automatically, and history comes from `chathistory`.
- **Scrollback:** kept in memory, or, with **Save message history** on, stored locally in SQLite with full-text indexing. Older history is paged in from disk, then from the server.

### Fast to drive

- **The whole window from the keyboard:** ⌥⌘1 to ⌥⌘4 (or F6) move the keyboard between the sidebar or tabs, the messages, the message box and the member list. Pick a message with the arrow keys, then reply, react, copy or translate it with one key. ⌘W closes the tab and ⇧⌘W the window, as in a browser.
- **Command palette** (⇧⌘P) runs any command: layouts, message styles, densities, themes, network actions, settings and more.
- **Settings editor:** every setting in one searchable list, VS Code style, with filters such as `@modified`, plus a JSON view of `settings.json` that suggests settings and values, flags mistakes as you type and shows docs on hover.
- **Quick switcher** (⌘P or ⌘K) jumps to any channel or conversation with fuzzy search.
- **Message search:** **Search Messages…** in the command palette finds messages in your saved history and your open channels, newest first, and shows each one in its conversation.
- **Alfred and Raycast:** jump to a channel or private conversation, send a message, and open Catch Me Up or a Recap from Alfred (the workflow comes with Vela) or Raycast, mentions and unread first. Underneath are `vela://` links and an AppleScript dictionary, for your own scripts too. **Settings → Integrations** sets them up, with Siri, Shortcuts and Spotlight. See [Integrations](https://velairc.app/guide/integrations).
- **Composer:** Tab completion for nicks, channels, `/commands` and `:emoji:` shortcodes, plus per-channel history and drafts. An emoji and GIF picker (⇧⌘E), with GIFs from KLIPY or GIPHY sent as links, and a send button. Pasting multiple lines asks for confirmation before sending.
- **Typing options:** spelling, grammar, autocorrect, text replacements and smart quotes, following your Mac's settings until you change them. Commands, nicks, channel names, links and code are never corrected.
- **User menu:** right-click a nick in the member list or in a message for Message, Mention, Whois, Ping, CTCP, Invite and Ignore, plus the ops, voices, kicks, bans and quiets your rank in the channel allows. Select several people in the member list to act on them all.
- **Slash commands:**
  - `/join`, `/part`, `/msg`, `/query`, `/me`, `/nick`, `/topic`, `/away`, `/whois`
  - `/mode`, `/kick`, `/kickban`, `/ban`, `/quiet`, `/op`, `/voice`, `/invite`
  - `/ctcp`, `/ping`, `/version`, `/raw`, `/ignore`, `/close`, `/clear`, `/quit`
  - Any other command is sent to the server as typed.

## Getting started

1. Open Vela and click **Add Network…** (⇧⌘N).
2. Pick a preset such as Libera.Chat or OFTC, or enter a server, port and nickname yourself.
3. Choose how to sign in: SASL for most networks, a server password for ZNC, or a client certificate.
4. Click **Save**. Vela connects and joins your auto-join channels. Press ⌘J to join more.

**Connecting through ZNC:** turn on **Bouncer → ZNC** and use your ZNC password in the form `username/network:password`. If your ZNC listener doesn't use TLS, turn TLS off for that network. If it uses a self-signed certificate, turn on **Allow invalid certificates** instead. Vela and your other clients can stay connected to ZNC at the same time.

**Connecting through soju:** turn on **Bouncer → soju**. Vela lists the networks on your bouncer and connects to each one.

## Keyboard shortcuts

| Action | Shortcut |
|---|---|
| Command palette | ⇧⌘P |
| Go to channel or conversation | ⌘P or ⌘K |
| Select theme | ⌃⌘T |
| Show/hide member list | ⇧⌘M |
| Collapse/expand sidebar | ⌃⌘S |
| Previous / next conversation | ⌥⌘↑ / ⌥⌘↓ |
| Next unread | ⌥⇧⌘↓ |
| Activity: your mentions in every channel | ⇧⌘A |
| Focus the sidebar or tabs / messages / message box / member list | ⌥⌘1 / ⌥⌘2 / ⌥⌘3 (or ⌘L) / ⌥⌘4 |
| Previous / next tab | ⇧⌘[ / ⇧⌘] |
| Add network | ⇧⌘N |
| Join channel | ⌘J |
| Close the tab / the window | ⌘W / ⇧⌘W |
| Reopen closed channel or conversation | ⇧⌘T |
| Recap the channel you're in | ⇧⌘R |
| Undo leaving, removing, hiding or closing | ⌘Z |
| Bigger / smaller / actual-size text | ⌘+ / ⌘− / ⌘0 |
| Settings | ⌘, |

## Customizing Vela

- **Settings** (⌘,) has panes for Presets, Appearance, Layout, Messages, Media, Networks, Notifications, Intelligence, AI Providers, AI Privacy, Integrations, Updates and Advanced. Every change applies immediately, and the search field at the top of the sidebar finds any setting.
- **Settings → Advanced** is a VS Code-style settings editor: every setting with the right control for it, search and filters (`@modified`, `@unknown`, `@category:`, `@pane:`), and a JSON view with suggestions, inline problems, hover docs and the defaults alongside.
- **`settings.json`** holds everything, VS Code style. Edit it in the settings editor's JSON view, or open it in your own editor from **Theme → Open settings.json**. Edits made in any editor apply live, and changes made in Vela keep your comments and formatting. Example:

  ```jsonc
  {
    "appearance.theme": "Tokyo Night",
    "appearance.switching": "fixed",
    "appearance.colorCustomizations": {
      "chat.background": "#16161e",
      "[Tokyo Night]": { "accent": "#ff9e64" }
    },
    "navigation.style": "tabs",
    "tabs.placement": "titleBar",
    "tabs.roundness": 1,
    "chat.layout": "columns",
    "chat.showJoinPart": "hide",
    "media.siteRules": { "example.com": "block", "news.example": "textOnly" }
  }
  ```

- **Themes folder.** Choose **Theme → Reveal Themes Folder**, drop theme files in, and they appear immediately. See the [theme authoring guide](docs/THEMES.md) and the [JSON Schema](schemas/vela-theme.schema.json).

## Privacy

- **No telemetry, analytics or accounts.** Vela talks to the IRC servers you add, and otherwise only for things you use, such as link previews and GIF search.
- **Update checks send only Vela's version.** Once a day, Vela asks velairc.app (hosted by GitHub Pages) whether there's a new version; updates download from GitHub. No system profile, identifier or usage data is sent. Turn the checks off in **Settings → Updates**. See [Privacy](https://velairc.app/help/privacy#updates).
- **Message history is saved only if you want.** **Save message history** (`history.save`) is off for new installs: messages, reactions, link previews and Activity stay in memory while Vela runs, and a bouncer or `chathistory` server fills them in again. Your channels and read positions are saved either way. Turned on, history goes in a local SQLite database, and **Delete Saved History…** removes it any time. Plain-text chat logs are a separate opt-in.
- **Link previews** fetch the linked page or image, which reveals your IP address to that site. You can control this:
  - Turn previews off entirely, or switch to click-to-load.
  - Disable media for a network or channel.
  - Set per-site rules: everything, text only or nothing.
- **No previews from your local network.** Vela never fetches previews from private, local or LAN addresses.
- **GIF search** sends what you search for, your IP address and Vela's app key to KLIPY (or GIPHY, with your own key), only while the GIFs tab is open: never at launch or when the picker opens on Emoji, and with no user ID or advertising ID. A GIF is sent as its link, which others' clients load from the service. Turn off **Search GIFs** (`gifs.enabled`) and Vela never contacts a GIF service.
- **Passwords, channel keys, certificates, AI providers' API keys and GIF service keys** are stored in the macOS Keychain. Vela is sandboxed.
- **On-device intelligence.** Catch Me Up summaries, Recaps and translations are made on your Mac. A later version will let you send long catch-ups to Apple's Private Cloud Compute (off by default; encrypted, not stored, not readable by Apple); this one never does. Siri learns which channels you message, never what you wrote.
- **AI providers only if you add them.** Until you add OpenAI, Anthropic, Gemini or a server of your own, your messages go to no AI service. Once you do, Vela asks before it first sends one anything, and sends only the messages you ask about, their nicks and your nick, never channel, network or server names. See [AI privacy](https://velairc.app/guide/ai-privacy).
- **Spotlight gets names only,** your channels and the people you talk to in private, unless you turn on **Search messages in Spotlight**. Its index stays on your Mac.
- **Links and scripts stay on your Mac.** `vela://` links only show things, and only apps you allow in **System Settings → Privacy & Security → Automation** can script Vela. The Alfred workflow and the Raycast extension have no tracking.
- **The website is separate.** velairc.app uses Google Analytics, asks visitors in the EU, EEA, UK and Switzerland first, and honors Global Privacy Control. The app never does any of this. See [Privacy](https://velairc.app/help/privacy#this-website).

## Building from source

You need Xcode 27 or later.

```sh
git clone git@github.com:r3volution11/Vela-IRC.git
cd Vela-IRC
scripts/run.sh               # build (Release) and launch build/Vela.app
scripts/run.sh --dev         # build (Debug) and launch "build/Vela Dev.app"
scripts/run.sh --demo        # launch with offline sample content
```

Or open `Vela.xcodeproj` in Xcode (the project file, not the folder), choose the **Vela** scheme and **My Mac**, and press ⌘R.

**Release and development builds run side by side.** Debug builds (`scripts/run.sh --dev`, or ⌘R in Xcode) are a separate app, **Vela Dev** (bundle id `io.github.r3volution11.Vela.dev`), with its own icon: the Sunrise colorway with two more stars, in the Dock and Finder alike. Because macOS keys an app's sandbox to its bundle id, Vela Dev has its own settings, networks, message history, Keychain items, notifications and Siri & Shortcuts registration. So you can keep your everyday Vela connected while you test changes, and nothing you do in the dev build touches it. If the Keychain asks for your password after every build, run `scripts/dev-signing.sh` once: it signs Vela Dev with your own certificate, so each build has the same identity (see [CONTRIBUTING](CONTRIBUTING.md)). `scripts/run.sh` with no flag builds the Release configuration as `build/Vela.app`, the same identity that `scripts/release.sh` signs and ships.

```sh
swift test --package-path Packages/VelaKit                    # unit tests (2,000+)
VELA_LIVE_TESTS=1 swift test --package-path Packages/VelaKit \
  --filter "LiveNetwork|LiveSession"                          # live TLS + IRCv3 checks against public servers
scripts/check-media-sites.sh                                  # check the supported media sites against the real sites
scripts/demo-screenshot.sh build/Vela.app shot.png --theme Lighter --preset tabbed   # offscreen screenshot
scripts/demo-screenshot.sh build/Vela.app shot.png --themes-dir my-themes --theme "Harbor"  # with themes from a folder
scripts/demo-screenshot.sh build/Vela.app shot.png --no-networks --theme Lighter  # the welcome screen, with no networks
```

Demo mode uses a temporary Themes folder, so it never shows or changes your
own themes; `--themes-dir <folder>` copies a folder's theme files into it.

To build a signed and notarized release, see [docs/RELEASING.md](docs/RELEASING.md). Start with `scripts/release.sh --preflight`, which checks that everything is ready (git, version and changelog, CI, tests, website, generated files, media sites) and builds nothing. Then `scripts/release.sh --publish` builds, checks, tags and publishes the release on GitHub, and adds it to the update feed.

## Project layout

```
Vela/                    Thin macOS app target (entry point, app icon, entitlements, the Sparkle updater, the AppleScript dictionary, the bundled Alfred workflow)
Vela-iOS/                Thin iPhone and iPad app target, coming in Vela 2.0 (entry point; it shares the icon and App Shortcuts in Vela/)
Packages/VelaKit/
  Sources/VelaFoundation JSON with comments, file watching, nick colors
  Sources/VelaIRC        IRC protocol, IRCv3 negotiation, SASL, TLS connection
  Sources/VelaStore      SQLite scrollback, settings.json, networks, Keychain, presets
  Sources/VelaTheme      Token registry, theme loading, VS Code import, live reload
  Sources/VelaMedia      Link detection, previews, images, video embeds
  Sources/VelaCore       App and session models tying it together
  Sources/VelaIntelligence Catch Me Up summaries, Recaps and message translation (Apple Intelligence, AI providers, Translation)
  Sources/VelaIntents    Siri, Shortcuts and Spotlight (App Intents), vela:// links and AppleScript
  Sources/VelaUI         SwiftUI views, scenes, command palette
schemas/                 JSON Schema for theme files
integrations/            Where the Alfred workflow and the Raycast extension live, and the record of the bundled workflow
website/                 velairc.app (VitePress)
docs/                    Architecture guide, theme authoring guide, credits, release process
design/app-icon/         App icon generators and geometry (see its README)
scripts/                 run, release, update signing and testing, screenshot, icon export and media site check tools, git hooks
```

## Getting help

Ask in **#vela** on **Libera.Chat**, Vela's own channel: server `irc.libera.chat`, port 6697 with TLS, or [web chat](https://web.libera.chat/#vela). Report bugs and request features in [GitHub issues](https://github.com/r3volution11/Vela-IRC/issues/new/choose). The [user guide](https://velairc.app) covers every feature, and its [troubleshooting page](https://velairc.app/help/troubleshooting) the common problems.

## Contributing

Contributions are welcome, especially themes. See [CONTRIBUTING.md](CONTRIBUTING.md), and [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for a map of the code. The [roadmap](ROADMAP.md) lists what's planned next, including image uploads and iCloud sync.

### Working across Vela and the extensions

The [Alfred workflow](https://github.com/r3volution11/vela-alfred-workflow) and the [Raycast extension](https://github.com/r3volution11/vela-raycast-extension) have their own repositories, and build on Vela's AppleScript dictionary (`Vela/Vela.sdef`). For a change that spans them, change Vela's dictionary first: additions are safe, while removals and renames come only after both are updated, and raise `scripting version`. Their CI checks their terms against `Vela.sdef` on `main` and `next`. Use branches with the same name in each repository, then refresh the workflow Vela bundles with `scripts/update-alfred-workflow.sh`. See [CONTRIBUTING.md](CONTRIBUTING.md#working-across-vela-and-the-extensions).

## License and credits

Vela is licensed under the [Mozilla Public License 2.0](LICENSE):

- You can use, modify and distribute it, including in paid or App Store builds.
- Changes to Vela's own source files must stay open.
- The license doesn't cover the Vela name or icon (MPL 2.0, section 2.3). If you publish your own build or fork, give it a different name and icon.

Third-party components and ported themes keep their own licenses. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and [docs/THEME-CREDITS.md](docs/THEME-CREDITS.md). The Material-inspired themes are original designs inspired by the classic Material Theme palettes; Vela is not affiliated with Material Theme or Vira Software.

### Acknowledgements

Vela builds on a lot of other people's work. Thank you to:

- **Apple's platform:** Vela is written in [Swift](https://www.swift.org) with [SwiftUI](https://developer.apple.com/swiftui/) and AppKit, and uses Network, WebKit, AVKit, Foundation Models, Translation, Natural Language, App Intents, Core Spotlight and more. It's built in [Xcode](https://developer.apple.com/xcode/) and tested with Swift Testing, and the icon was made in [Icon Composer](https://developer.apple.com/icon-composer/).
- **Libraries:** [GRDB.swift](https://github.com/groue/GRDB.swift) (MIT) on macOS's [SQLite](https://www.sqlite.org) for the message database, [ZIPFoundation](https://github.com/weichsel/ZIPFoundation) (MIT) for `.vsix` theme import, [Sparkle](https://sparkle-project.org) (MIT) for updates, and [Savage](https://github.com/r3volution11/Savage) (MIT) for the welcome screen's picture, on screen and as SVG.
- **Data:** [Sinfonietta/hostfiles](https://github.com/Sinfonietta/hostfiles) (MIT) for the adult-site filter's domain list.
- **IRC documentation:** the [Modern IRC Client Protocol](https://modern.ircdocs.horse/) and its formatting and CTCP specs, the [IRCv3 specifications](https://ircv3.net/irc/), and RFC 1459 and 2812.
- **Theme palettes:** Dracula, Nord, Catppuccin, Tokyo Night, One Dark Pro, Gruvbox, Solarized and Rosé Pine, with [Mattia Astorino](https://github.com/equinusocio)'s Material Theme (now [Vira Theme](https://www.vira.build)) and [Bear](https://bear.app) as inspiration ([details](docs/THEME-CREDITS.md)).
- **The website:** [VitePress](https://vitepress.dev), Vue, Vite, Shiki and MiniSearch.
- **Screenshot media:** *Big Buck Bunny* (© 2008 Blender Foundation, CC BY 3.0), an ESO image (ESO/VVVX survey, CC BY 4.0), and public-domain images and animations from NASA, ESA and the U.S. Air Force, via Wikimedia Commons, GIPHY and Tenor.

The full list, with links and licenses, is at **[velairc.app/help/license](https://velairc.app/help/license)**.

---

<sub>Vela was made with the help of AI. Its source code is open, so anyone can read exactly what it does.</sub>
