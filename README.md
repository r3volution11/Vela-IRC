<p align="center">
  <img src="docs/vela-icon.png" width="128" height="128" alt="Vela icon">
</p>

<h1 align="center">Vela</h1>

<p align="center">
  A modern IRC client for Mac, iPhone and iPad. Make it look and work the way you want.<br>
  IRCv3 · inline media · iCloud sync · on-device Apple Intelligence · VS Code-style themes
</p>

<p align="center">
  <a href="https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg"><b>Download for Mac</b></a> ·
  <a href="https://apps.apple.com/app/id6844703471"><b>App Store</b></a> ·
  <a href="https://velairc.app">Website &amp; docs</a> ·
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="ROADMAP.md">Roadmap</a>
</p>

<p align="center">
  <a href="https://github.com/r3volution11/Vela-IRC/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/r3volution11/Vela-IRC?label=release&color=ab47bc"></a>
  <a href="https://github.com/r3volution11/Vela-IRC/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/r3volution11/Vela-IRC/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="macOS 26+" src="https://img.shields.io/badge/macOS-26%2B-82aaff">
  <img alt="iOS and iPadOS 26+" src="https://img.shields.io/badge/iOS%20%26%20iPadOS-26%2B-82aaff">
  <a href="LICENSE"><img alt="License: MPL-2.0" src="https://img.shields.io/badge/license-MPL--2.0-c3e88d"></a>
</p>

<p align="center">
  <img src="docs/screenshots/modern-night.png" alt="Vela in Vela Night with the sidebar and Modern messages: grouped messages, an inline GIF, reactions and a link card" width="100%">
</p>

<table>
  <tr>
    <td><img src="docs/screenshots/focus-tabs-night.png" alt="Tabs in the title bar as pills, with Columns messages"></td>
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

Vela comes for Mac, iPhone and iPad:

| Device | Get it from | Updates |
|---|---|---|
| **iPhone and iPad** | The [App Store](https://apps.apple.com/app/id6844703471): search for **Vela IRC** | Through the App Store |
| **Mac** | The [Mac App Store](https://apps.apple.com/app/id6844703471) | Through the App Store |
| **Mac** | A direct download, **[Vela.dmg](https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg)** | Vela updates itself, with an optional Beta channel |

The two Mac editions are the same app, with the same settings, networks, history and saved passwords, so you can switch between them whenever you like. See [Install](https://velairc.app/guide/install#editions).

To install the direct download:

1. Download **[Vela.dmg](https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg)**, the latest release.
2. Open it and drag **Vela** into **Applications**.
3. Launch Vela from Applications or Spotlight.

Requirements:

- **Mac:** macOS 26 Tahoe or later, on Apple silicon or Intel.
- **iPhone and iPad:** iOS 26 or iPadOS 26 or later.
- **Catch Me Up, Recap's summaries and Writing Tools** use Apple Intelligence where your device has it, or a model of your own. Translation and everything else work without it.
- Direct download releases are signed with a Developer ID and notarized by Apple, so they open without security warnings.

The direct download updates itself: it checks once a day and offers a new version when you open it. **Vela → Check for Updates…** checks right away, and **Settings → Updates** has the switches, including the Beta channel. See [Updates](https://velairc.app/guide/updates). Vela 1.0 has no updater, so to move from 1.0, quit it and install the latest Vela.dmg over it once; your settings, networks and saved history stay. Vela from the App Store, on a Mac, iPhone or iPad, updates through the App Store.

The full user guide is at **[velairc.app](https://velairc.app)**.

## Why Vela?

IRC is simple, open and everywhere, but IRC clients on the Mac, iPhone and iPad have stood still. Vela pairs IRC's simplicity with what people now expect from chat: inline media, reactions, replies and a polished native interface. It is built around one idea: **make Vela work the way you want.**

- **Every pixel is themable.** You can import [VS Code](https://code.visualstudio.com) themes, edit themes live on the Mac and override any color from `settings.json`.
- **Navigation is your choice.** Use a sidebar (or a thin rail) if you're on many networks, [Vivaldi](https://vivaldi.com)-style tab stacks if you're on a few, or Focus for nothing but the conversation.
- **Several conversations at once.** Tiles show up to six conversations side by side in one window on the Mac, four on iPad and two on iPhone, each with its own message box.
- **Four message styles.** Pick Modern (grouped under each name), Classic IRC one-liners, Columns, or Custom: each message in a format you pick or write.
- **Presets get you started.** Pick a window layout, a message style and a density, in any combination, without getting into the weeds.
- **The same Vela on every device.** iCloud sync can bring your networks, passwords, themes and settings to your Macs, iPhones and iPads, and through soju or Ergo, what you read on one is read on the others.
- **It works with the rest of your devices.** Siri, Shortcuts, Spotlight and `vela://` links on every device, and Alfred, Raycast and AppleScript on the Mac, can all reach your conversations.

## Features

### Themes everywhere

- **Every surface** draws from named color tokens, the way VS Code themes work: the title bar, sidebar and rail, tabs, chat, input, member list, embeds and settings.
- **29 built-in themes:**
  - Vela originals: Vela Night (the default), Vela Midnight and Vela Twilight, their light partners Vela Day, Vela Noon and Vela Dawn, Vela Night High Contrast and Vela Day High Contrast for low vision, and Vela Graphite, Vela Paper and Vela Mist.
  - Material-inspired: Palenight (the default before 2.0), Lighter, Oceanic, Darker, Ocean, Deepforest, Volcano and Sandy Beach.
  - Thank you to [Mattia Astorino](https://github.com/equinusocio), whose Material Theme, Palenight above all, is where Vela's look began. It lives on as [Vira Theme](https://www.vira.build).
  - Ports of popular editor themes: [Dracula](https://draculatheme.com), [Nord](https://www.nordtheme.com), [Catppuccin](https://catppuccin.com) Latte and Mocha, [Tokyo Night](https://github.com/tokyo-night/tokyo-night-vscode-theme), [One Dark](https://binaryify.github.io/OneDark-Pro/), [Gruvbox](https://github.com/morhetz/gruvbox) Dark, [Solarized](https://ethanschoonover.com/solarized/) Dark and Light, and [Rosé Pine](https://rosepinetheme.com).
- **Select Theme** (⌃⌘T) previews each theme live as you move through the list.
- **Accent colors:** switch a theme's accent to one of its own colors in Settings → Appearance. Each theme keeps its own choice, and text stays readable.
- **Day and night themes:** switch between a theme you pick for each with Light and Dark Mode, at sunrise and sunset, or at set times. With Increase Contrast on, the high-contrast themes stand in.
- **Theme editor** on the Mac, with color wells for every token, contrast warnings and live preview of the whole app. Your themes reach your iPhone and iPad with iCloud sync, or from the Files app.
- **Import VS Code themes** (`.json` or `.vsix`). Editor, sidebar, list, input, badge and terminal ANSI colors map onto Vela's tokens automatically.
- **Theme files are JSON (comments allowed),** with `include` for inheritance and a published JSON Schema for autocomplete. They reload live as you edit them.
- **`appearance.colorCustomizations`** in `settings.json` overrides any token, globally or for one theme (`"[Palenight]": { … }`).
- **Holidays:** in December, snow settles on the welcome screen's valley, and through Christmas Day Santa crosses its sky. **Celebrate holidays**, in Settings → Appearance, turns them off.

### Navigation and layout

- **Sidebar:** a compact network/channel tree with unread and mention badges. It collapses to a thin icon rail, and the window buttons stack vertically to fit. Hover the rail to peek at the full tree.
- **Focus:** no sidebar and no tabs, just the conversation with its name and topic above it. Switch with ⌘P, ⌘1–⌘9 or the **Go** menu.
- **Tab stacks:** Vivaldi-style two-level tabs, with networks on top and that network's channels below.
  - Place them **at the top**, **in the title bar** or **above the input**.
  - Corners range from square to pill.
  - The network row hides automatically when you're on a single network.
  - Where too few fit in the title bar, as on an iPhone held upright, they move to the top, or wherever **When Tabs Don't Fit** says.
- **Tiles:** split the window with ⌘D (right) or ⇧⌘D (down), choose **Open in New Tile** from a conversation's menu, or drag a conversation onto a tile's edge. Up to six tiles on the Mac, four on iPad and two on iPhone.
  - Arrange them side by side, stacked or in a grid, and drag the dividers between them.
  - ⌘[ and ⌘] go from tile to tile, ⌘1–⌘6 straight to one, and ⌃⌘W closes a tile but keeps its conversation.
  - With tabs, a **Tiles** tab leads the network row, and **Tile Tab Stack** puts a network's conversations in tiles.
  - Tiles reopen at launch on the device where you made them, and never sync.
- **Leave, remove and reopen:** **Leave Channel** keeps a channel in the list, dimmed; a tab's × and **Remove Channel…** take it out, and off the network's auto-join list. Through ZNC or soju, leaving detaches the channel instead, so the bouncer stays in it and keeps its history, and a detached channel can be hidden. ⌘Z undoes each, and ⇧⌘T or **File → Recently Closed** reopens removed and hidden channels and closed conversations where they were.
- **Message layouts:**
  - **Modern** — one name header per run of messages
  - **Classic** — `[12:01] <nick> text`
  - **Columns** — time, right-aligned nick, then text; on a small screen or in a narrow window, the names and the time make room for the messages, and at the largest text sizes go on a line above them
  - **Custom** — each message in a format: `<nick> [time]` above the message (the default), an instant messenger's, the time after the text, a log file's, or one you write with `{nick}`, `{mode}`, `{account}`, `{time}`, `{text}`, a little Markdown and a few HTML tags
- **Fine-tuning:** fonts (including a monospace mode), line, message and grouped message spacing, timestamps, nick colors (in message text too) and optional avatars. Join/part/quit noise can be shown, collapsed into one line, or hidden.
- **Tabs fit the window:** when a row is too wide, the other tabs shrink, longest names first, so every tab stays in view, and the selected one keeps its whole name. A name cut short takes the room of its #, in the sidebar too.
- **Layouts fit the window,** as a responsive website's do: each window, conversation and tile is Narrow, Medium or Wide, and Short when it isn't very tall. Where Columns or both lists would squeeze the conversation, Vela shows Modern, or steps the sidebar back to its rail while the member list shows, and **By Window Size** in Settings chooses the message style, density and window layout for each size, or, with **Fit layouts to the window** off, keeps yours at every size.

### On iPhone and iPad

- **The same Vela, laid out for the screen.** On an iPad with room, it's the Mac's window: the sidebar or tabs, the conversation and the member list side by side, or a Discord-style **Rail and Channels** sidebar. On iPhone, the conversation fills the screen, and the sidebar and members slide in with a swipe.
- **Made for touch:** press and hold a message for reactions, **Reply**, **Copy Text** and the sender's menu, complete nicks, channels, commands and emoji from a row above the message box, and tap an image to see it full screen.
- **iPad has the Mac's menus** in its menu bar and the same keyboard shortcuts, down to picking a message with the arrow keys.
- **Room for the conversation:** in an iPad window under 1,120 points wide, such as an iPad held upright, showing the member list steps the sidebar back to a strip of icons, and where there's no room for it even then, the member list starts hidden. Under 640 points, the sidebar and the members are panels, as on iPhone.
- **Your Home Screen icon:** the same six as the Mac's Dock icon, with a badge counting what you haven't read.
- **Best with a bouncer.** iPhone and iPad suspend apps in the background, about 25 seconds after you leave. Vela keeps its connections open and checks them when you're back, rather than leaving and rejoining every network, but a suspended app can't stay in your channels for long. A soju or ZNC bouncer stays in them and keeps what you miss, and **Add Network** offers one first.

### Find your people

- **Discover:** search for what you're into, or pick a topic, and see the largest channels across IRC (from [erkstats.info](https://erkstats.info)) and the busiest on your networks. Vela keeps no list of its own and promotes no channel.
- **Find Channels** (⌘J) searches your networks' channels, and other networks', as you type.
- **Quick Connect** joins a channel on a network you haven't added, always over TLS, with just a nickname.
- **Channel links:** **Copy Link** (or **Share…** on iPhone and iPad) gives a link anyone can open, such as `https://velairc.app/join/?server=irc.libera.chat&channel=%23vela`. With Vela, it opens the channel; without it, the page says what the channel is and how to get Vela.

### Presets

**Settings → Presets** has three choices that combine freely, each changing only its own settings, with little 8-bit pictures of each choice in your theme's colors and a live preview. They're in the **View** menu and Search or Commands too. Presets never touch your theme, and you can keep tweaking afterwards.

| Choice | Options |
|---|---|
| **Window Layout** | **Sidebar**, **Tabs on Top**, **Tabs in Title Bar**, or **Focus** (no navigation at all: switch with ⌘P or ⌘1–⌘9) |
| **Message Style** | **Modern** (grouped under each name), **Classic IRC** (`[time] <nick> message`, monospaced), **Columns** or **Custom** (a format you pick or write) |
| **Density** | **Compact**, **Standard** or **Comfortable** line and message spacing (never your font size) |

### Messages and media

- **Inline images and animated GIFs.** Click one to view it full size.
- **Link previews** with the page title, description, site name and thumbnail, accented with the page's own theme color.
- **Video players** for YouTube, Vimeo, Twitch, Streamable and Reddit. The player loads only when you press play, and you can expand it to fill the window.
- **GIFs from Tenor, GIPHY, Imgur and KLIPY** play inline, on Tenor and GIPHY even from a link to the GIF's page. The website lists [every supported media site](https://velairc.app/reference/media-sites) and the links Vela recognizes on each; that list is generated from the code and checked against the real sites every week.
- **Your choice of size:** Minimal, Standard or Large link previews, full or compact videos, and full-size or thumbnail images.
- **Site rules and an adult-site filter:** show everything, text only or nothing per site. Adult sites' previews are hidden by default, checked on your device against a list bundled with Vela. Images can stay blurred until clicked.
- **[mIRC](https://www.mirc.com) formatting:** bold, italic, underline, strikethrough, monospace, colors (including hex) and reverse.
- **Reactions, replies, typing indicators and message deletion,** where the server supports IRCv3 message tags.
- **Activity:** a bell beside the member list button lists every time someone in a channel said your nick or a highlight word, or replied to you, while you weren't looking, including mentions your bouncer replays. Click one to jump to the message. Replies to you count as mentions everywhere, in notifications and badges too.
- **Day dividers, a "New" marker** at your last read position, and a "Jump to Present" button.

### Report, ignore and hide

Vela doesn't run IRC networks, so, like a web browser, it helps you reach the people who do, and keeps what you don't want to see out of sight.

- **Report Message…** and **Report *nick*…** list the channel's operators who are there, the network staff's email and its website, and draft an email for you to send. Vela collects no reports.
- **Ignore** hides someone at once: their messages, private messages, notifications, typing, reactions and invitations.
- **Hide This Message**, and **Hidden Words** for messages that say a word or phrase you choose.

### Apple Intelligence, Siri and Shortcuts

- **Catch Me Up:** back in a busy channel, a summary of what you missed, topic by topic, including what your bouncer replayed. Apple Intelligence writes it on your device, or a model of your own does. Letting long ones use Apple's Private Cloud Compute (macOS 27, opt-in) comes in a later version; for now it's only in development builds.
- **Recap:** a report in a window of its own (over the conversation on iPhone and iPad), for a channel, a network or everything, for anyone or one person, since your first unread message or over any span: an overview, the topics, what was for you (and whether you answered), what was decided and who'll do what, and the links shared, each linked to its message, with **More detail** on any of them. Or the same messages as a plain log, no Apple Intelligence needed. Copy, save or share it as Markdown; nothing is kept once you close it.
- **Your own AI models:** have Catch Me Up and Recap written by OpenAI, Anthropic (Claude) or Google Gemini with your own API key, or by a model on your Mac with Ollama or LM Studio, on any Mac. **Settings → AI Providers** finds Ollama and LM Studio when they're running (**Connect**: no key, no account) and walks you through getting a key, pasting it and testing it. **Settings → AI Privacy** says what's sent where, and takes your OK back. Vela asks before a provider is first sent anything, and never sends channel, network or server names; keys stay in your Keychain.
- **Translation:** translate a message from another language, or a whole channel as messages arrive, on your device with Apple's Translation framework. No Apple Intelligence needed.
- **Writing Tools** in the message field, where Apple Intelligence is available.
- **Siri and Shortcuts:** ask Siri to catch you up, check your mentions, send a message, open a channel or set you away, and use the same actions in your own shortcuts.
- **Spotlight:** your channels and the people you talk to in private show up in Spotlight, with **Search in Vela** for your messages. Spotlight can search your saved messages too, if you turn that on (off by default).

### IRC done properly

- **Secure connections:** TLS with certificate validation, plus an opt-in "Allow invalid certificates" for self-signed bouncers.
- **Authentication:** SASL PLAIN and EXTERNAL, client certificates, and server passwords. Passwords and other secrets live in the keychain, never in Vela's files.
- **IRCv3:**
  - `server-time`, `echo-message`, `batch`, `labeled-response`, `chathistory`
  - `message-tags`, `away-notify`, `account-notify`, `extended-join`, `multi-prefix`, `userhost-in-names`
  - `setname`, `chghost`, `invite-notify`, `cap-notify`, STS, `message-redaction`
- **Reconnection:** automatic, with backoff, including after sleep/wake and network changes.
- **Bouncers:**
  - **[ZNC](https://znc.in):** server-password login, `self-message`, `playback`, server-time.
  - **[soju](https://soju.im):** your bouncer's networks appear automatically, history comes from `chathistory`, and read markers keep your devices in step.
- **Scrollback:** kept in memory, or, with **Save message history** on, stored locally in SQLite with full-text indexing. Older history is paged in from disk, then from the server.

### iCloud sync

- **Your networks, passwords, themes and settings** can follow you between your Macs, iPhones and iPads signed in to the same Apple Account. It's off until you turn it on, on each device, and a new device asks at first launch.
- **Each device chooses what it shares:** settings sync in groups, and layout, badges, typing, the app icon and history stay on each device unless you choose otherwise.
- **No Vela server is involved.** Settings, networks and themes are files in a Vela folder in your iCloud Drive, yours to edit, and passwords go through iCloud Keychain, end-to-end encrypted. Message history stays on each device.

### Accessibility

- **VoiceOver, the keyboard alone and large text** work across Vela, on Mac, iPhone and iPad, as do your system's motion, contrast and color settings.
- **Two high-contrast themes,** Vela Night High Contrast and Vela Day High Contrast, with all text at 7:1, used automatically with Increase Contrast.
- **Color-blind-friendly nick colors,** underlined links, and shapes as well as color for unread, mentions and status.

### Fast to drive

- **The whole window from the keyboard:** ⌥⌘1 to ⌥⌘4 (or F6) move the keyboard between the sidebar or tabs, the messages, the message box and the member list. Pick a message with the arrow keys, then reply, react, copy or translate it with one key. ⌘W closes the tab and ⇧⌘W the window, as in a browser. On iPad, a keyboard brings the same shortcuts, all but ⇧⌘W: Vela has one window there.
- **Search or Commands,** one field in the title bar, VS Code style: type to search your messages (⇧⌘F), or type `>` first to run any command (⇧⌘P): layouts, message styles, densities, themes, network actions, every setting's switch and more. On iPhone and in narrow windows, it's a magnifying glass.
- **Settings editor:** every setting in one searchable list, VS Code style, with filters such as `@modified`, plus, on the Mac, a JSON view of `settings.json` that suggests settings and values, flags mistakes as you type and shows docs on hover.
- **Quick switcher** (⌘P or ⌘K) jumps to any channel or conversation with fuzzy search.
- **Message search:** Search or Commands (⇧⌘F) finds messages in your saved history and your open channels as you type, newest first, and shows each one in its conversation.
- **Find in Conversation** (⌘F) highlights words in the conversation you're in, as Safari does in a page, with ⌘G and ⇧⌘G to step through them, newest first. On iPhone and iPad it's the system's find bar.
- **Alfred and Raycast,** on the Mac: jump to a channel or private conversation, send a message, and open Catch Me Up or a Recap from Alfred (the workflow comes with Vela) or Raycast, mentions and unread first. Underneath are `vela://` links and an AppleScript dictionary, for your own scripts too. **Settings → Integrations** sets them up, with Siri, Shortcuts and Spotlight. See [Integrations](https://velairc.app/guide/integrations).
- **Composer:** Tab completion for nicks, channels, `/commands` and `:emoji:` shortcodes, plus per-channel history and drafts. An emoji and GIF picker (⇧⌘E), with GIFs from KLIPY or GIPHY sent as links, and a send button. Pasting multiple lines asks for confirmation before sending.
- **Typing options:** spelling, autocorrect and smart quotes (and on the Mac, grammar and text replacements), following your device's settings until you change them. Commands, nicks, channel names, links and code are never corrected.
- **User menu:** right-click (or touch and hold) a nick in the member list or in a message for Message, Mention, Whois, Ping, CTCP, Invite and Ignore, plus the ops, voices, kicks, bans and quiets your rank in the channel allows. Select several people in the member list to act on them all.
- **Slash commands:**
  - `/join`, `/part`, `/msg`, `/query`, `/me`, `/nick`, `/topic`, `/away`, `/whois`
  - `/mode`, `/kick`, `/kickban`, `/ban`, `/quiet`, `/op`, `/voice`, `/invite`
  - `/ctcp`, `/ping`, `/version`, `/raw`, `/ignore`, `/close`, `/clear`, `/quit`
  - Any other command is sent to the server as typed.

## Getting started

1. Open Vela. Signed in to iCloud, it asks first whether you already use Vela: **Sync with iCloud** brings your networks and settings from your other devices, and you're done. Otherwise it asks what people should call you: choose a nickname, with backups for when it's taken, or **Skip**. **Set Up a Bouncer…** and **Add a Network…** are right there too.
2. The welcome screen finds your people: type what you're into, or pick a topic, and choose a channel. **Quick Connect** checks your nickname and connects you, over TLS. **Customize Appearance** picks a theme, layout and text size, a page at a time.
3. Or bring your own network or bouncer: **Add a Network or Bouncer…** (⇧⌘N on a Mac). Pick a network such as Libera.Chat or OFTC, or enter a server, port and nickname yourself. On iPhone and iPad, Vela asks first whether to connect through a bouncer (recommended there) or directly.
4. Choose how to sign in: SASL for most networks, a server password for ZNC, or a client certificate.
5. Click **Add Network**. Vela connects and joins your auto-join channels. **Find Channels** (⌘J) finds more.

To have the same networks on your other devices, choose **Sync with iCloud** when a new one asks, or turn on **Settings → iCloud Sync → Sync with iCloud** on each one.

**Connecting through ZNC:** turn on **Bouncer → ZNC** and use your ZNC password in the form `username/network:password`. If your ZNC listener doesn't use TLS, turn TLS off for that network. If it uses a self-signed certificate, turn on **Allow invalid certificates** instead. Vela and your other clients can stay connected to ZNC at the same time.

**Connecting through soju:** turn on **Bouncer → soju**. Vela lists the networks on your bouncer and connects to each one.

## Keyboard shortcuts

| Action | Shortcut |
|---|---|
| Search messages (Search or Commands) | ⇧⌘F |
| Find in the conversation (next, previous) | ⌘F (⌘G, ⇧⌘G) |
| Run a command (Search or Commands, with `>`) | ⇧⌘P |
| Go to channel or conversation | ⌘P or ⌘K |
| Select theme | ⌃⌘T |
| Show/hide member list | ⇧⌘M |
| Collapse/expand sidebar | ⌃⌘S |
| Previous / next conversation | ⌥⌘↑ / ⌥⌘↓ |
| Next unread | ⌥⇧⌘↓ |
| Activity: your mentions in every channel | ⇧⌘A |
| Focus the sidebar or tabs / messages / message box / member list | ⌥⌘1 / ⌥⌘2 / ⌥⌘3 (or ⌘L) / ⌥⌘4 |
| Previous / next tab | ⇧⌘[ / ⇧⌘] |
| Split into tiles: right / down | ⌘D / ⇧⌘D |
| Previous / next tile, or tile 1–6 | ⌘[ / ⌘], or ⌘1 … ⌘6 |
| Close the tile, keeping its conversation | ⌃⌘W |
| Add network | ⇧⌘N |
| Join channel | ⌘J |
| Close the tab / the window | ⌘W / ⇧⌘W |
| Reopen closed channel or conversation | ⇧⌘T |
| Recap the channel you're in | ⇧⌘R |
| Undo leaving, removing, hiding or closing | ⌘Z |
| Bigger / smaller / actual-size text | ⌘+ / ⌘− / ⌘0 |
| Settings | ⌘, |

On iPad, and iPhone, with a keyboard, the same shortcuts work, apart from a few of the Mac's own. See [Keyboard Shortcuts](https://velairc.app/reference/keyboard-shortcuts).

## Customizing Vela

- **Settings** (⌘, on a Mac; on iPhone and iPad, the gear at the bottom of the sidebar, or at the end of the title bar with tabs or in Focus) has panes for Presets, Appearance, Layout, Messages, Media, Accessibility, Networks, Notifications, Intelligence, AI Providers, AI Privacy, Integrations (Siri & Spotlight on iPhone and iPad), iCloud Sync, Updates (in the direct download) and Advanced. Every change applies immediately, and on a Mac, the search field at the top of the sidebar finds any setting.
- **Settings → Advanced** is a VS Code-style settings editor: every setting with the right control for it, search and filters (`@modified`, `@unknown`, `@category:`, `@pane:`), and on the Mac, a JSON view with suggestions, inline problems, hover docs and the defaults alongside.
- **`settings.json`** holds everything, VS Code style. On a Mac, edit it in the settings editor's JSON view, or open it in your own editor from **Theme → Open settings.json**. Edits made in any editor apply live, and changes made in Vela keep your comments and formatting. With iCloud sync on, the settings your devices share are in a settings.json in iCloud Drive's Vela folder. Example:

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

- **Themes folder.** On a Mac, choose **Theme → Reveal Themes Folder**, drop theme files in, and they appear immediately. On iPhone and iPad, **Settings → Appearance → Add Themes** imports theme files from the Files app, and iCloud sync brings over the themes in your Mac's folder. See the [theme authoring guide](docs/THEMES.md) and the [JSON Schema](schemas/vela-theme.schema.json).

## Privacy

- **No telemetry, analytics or accounts.** Vela talks to the IRC servers you add, and otherwise only for things you use, such as link previews and GIF search.
- **Update checks send only Vela's version.** Once a day, the direct download asks velairc.app (hosted by GitHub Pages) whether there's a new version; updates download from GitHub. No system profile, identifier or usage data is sent. Turn the checks off in **Settings → Updates**. See [Privacy](https://velairc.app/help/privacy#updates).
- **Message history is saved only if you want.** **Save message history** (`history.save`) is off for new installs: messages, reactions, link previews and Activity stay in memory while Vela runs, and a bouncer or `chathistory` server fills them in again. Your channels and read positions are saved either way. Turned on, history goes in a local SQLite database, and **Delete Saved History…** removes it any time. Plain-text chat logs are a separate opt-in.
- **Link previews** fetch the linked page or image, which reveals your IP address to that site. You can control this:
  - Turn previews off entirely, or switch to click-to-load.
  - Disable media for a network or channel.
  - Set per-site rules: everything, text only or nothing.
- **No previews from your local network.** Vela never fetches previews from private, local or LAN addresses.
- **GIF search** sends what you search for, your IP address and Vela's app key to KLIPY (or GIPHY, with your own key), only while the GIFs tab is open: never at launch or when the picker opens on Emoji, and with no user ID or advertising ID. A GIF is sent as its link, which others' clients load from the service. Turn off **Search GIFs** (`gifs.enabled`) and Vela never contacts a GIF service.
- **Passwords, channel keys, certificates, AI providers' API keys and GIF service keys** are stored in the keychain, never in Vela's files. Vela is sandboxed.
- **iCloud sync is off until you turn it on,** and involves no Vela server: settings, networks and themes go to files in your own iCloud Drive, encrypted by Apple, and passwords through iCloud Keychain, end-to-end encrypted. Message history never syncs.
- **On-device intelligence.** Catch Me Up summaries, Recaps and translations are made on your device. A later version will let you send long catch-ups to Apple's Private Cloud Compute (off by default; encrypted, not stored, not readable by Apple); this one never does. Siri learns which channels you message, never what you wrote.
- **AI providers only if you add them.** Until you add OpenAI, Anthropic, Gemini or a server of your own, your messages go to no AI service. Once you do, Vela asks before it first sends one anything, and sends only the messages you ask about, their nicks and your nick, never channel, network or server names. See [AI privacy](https://velairc.app/guide/ai-privacy).
- **Spotlight gets names only,** your channels and the people you talk to in private, unless you turn on **Search messages in Spotlight**. Its index stays on your device.
- **Links and scripts stay on your device.** `vela://` and channel links only show things or offer to join, and on a Mac, only apps you allow in **System Settings → Privacy & Security → Automation** can script Vela. The Alfred workflow and the Raycast extension have no tracking.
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

Or open `Vela.xcodeproj` in Xcode (the project file, not the folder), choose the **Vela** scheme and **My Mac**, and press ⌘R. For iPhone and iPad, choose the **Vela-iOS** scheme and a simulator or your device; **Vela-AppStore** is the Mac App Store edition.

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

To build a signed and notarized release, see [docs/RELEASING.md](docs/RELEASING.md). Start with `scripts/release.sh --preflight`, which checks that everything is ready (git, version, changelog and release notes, CI, tests, website, generated files, media sites) and builds nothing. Then `scripts/release.sh --publish` builds, checks, tags and publishes the release on GitHub, and adds it to the update feed.

## Project layout

```
Vela/                    Thin macOS app target (entry point, app icon, entitlements, the Sparkle updater, the AppleScript dictionary, the bundled Alfred workflow)
Vela-AppStore/           The Mac App Store edition's differences from Vela/ (its Info.plist, entitlements and no updater of its own: the App Store updates it)
Vela-iOS/                Thin iPhone and iPad app target (entry point, alternate Home Screen icons; it shares the icon and App Shortcuts in Vela/)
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

Contributions are welcome, especially themes. See [CONTRIBUTING.md](CONTRIBUTING.md), and [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for a map of the code. [AGENTS.md](AGENTS.md) is the short list of what a change needs before it's done and what only the maintainer runs. Coding agents read it, and its folder-level companions, on their own; it reads just as well without one. The [roadmap](ROADMAP.md) lists what's planned next, including image uploads and per-channel themes.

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

- **Apple's platform:** Vela is written in [Swift](https://www.swift.org) with [SwiftUI](https://developer.apple.com/swiftui/), AppKit and UIKit, and uses Network, WebKit, AVKit, Foundation Models, Translation, Natural Language, App Intents, Core Spotlight and more. It's built in [Xcode](https://developer.apple.com/xcode/) and tested with Swift Testing, and the icon was made in [Icon Composer](https://developer.apple.com/icon-composer/).
- **Libraries:** [GRDB.swift](https://github.com/groue/GRDB.swift) (MIT) on the system's [SQLite](https://www.sqlite.org) for the message database, [ZIPFoundation](https://github.com/weichsel/ZIPFoundation) (MIT) for `.vsix` theme import, [Sparkle](https://sparkle-project.org) (MIT) for updates, and [Savage](https://github.com/r3volution11/Savage) (MIT) for the welcome screen's picture, on screen and as SVG.
- **Data:** [Sinfonietta/hostfiles](https://github.com/Sinfonietta/hostfiles) (MIT) for the adult-site filter's domain list.
- **Finding channels:** [erkstats.info](https://erkstats.info), which tracks IRC networks and channels and how busy they are, and shares it all through a free API that needs no key. Discover, Find Channels and the welcome screen search other networks with it.
- **IRC documentation:** the [Modern IRC Client Protocol](https://modern.ircdocs.horse/) and its formatting and CTCP specs, the [IRCv3 specifications](https://ircv3.net/irc/), and RFC 1459 and 2812.
- **Theme palettes:** Dracula, Nord, Catppuccin, Tokyo Night, One Dark Pro, Gruvbox, Solarized and Rosé Pine, with [Mattia Astorino](https://github.com/equinusocio)'s Material Theme (now [Vira Theme](https://www.vira.build)) and [Bear](https://bear.app) as inspiration ([details](docs/THEME-CREDITS.md)).
- **The website:** [VitePress](https://vitepress.dev), Vue, Vite, Shiki and MiniSearch.
- **Screenshot media:** public-domain imagery from NASA (Earth Observatory, the Scientific Visualization Studio, EPIC, SDO and the space station's crew), and Vela's own renders of its welcome scene and a screen recording of its window, all bundled with demo mode.

The full list, with links and licenses, is at **[velairc.app/help/license](https://velairc.app/help/license)**.

---

<sub>Vela was made with the help of AI. Its source code is open, so anyone can read exactly what it does.</sub>
