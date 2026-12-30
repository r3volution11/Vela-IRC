---
title: Search or Commands
description: Search messages or run any command from one field (⇧⌘F, or ⇧⌘P for commands), find words in a conversation (⌘F), jump to any conversation (⌘P), and preview themes live (⌃⌘T).
covers: [themes, ai-providers, settings-file]
---

# Search or Commands {#command-palette-quick-switcher}

Vela has a [VS Code](https://code.visualstudio.com)-style **Search or Commands** field for your messages and every command, and a palette that floats at the top of the window for going to a conversation and picking a theme (and, from AI commands, a [model](#choose-a-model)):

| Press | To |
| --- | --- |
| <kbd>⇧⌘F</kbd> | Search your messages, in [Search or Commands](#search-or-commands) |
| <kbd>⌘F</kbd> | Find words in the conversation you're in, with [Find in Conversation](#find-in-conversation) |
| <kbd>⇧⌘P</kbd> | Run any command or change a setting, in Search or Commands |
| <kbd>⌘P</kbd> (or <kbd>⌘K</kbd> on a Mac) | Go to a channel, conversation or network console |
| <kbd>⌃⌘T</kbd> | Select a theme, previewing each one live |

::: device mac ipad
They're also in the menu bar<Device ipad> (on iPad, with a keyboard)</Device>: **Edit → Search Messages…**, **Edit → Find**<Device mac> **→ Find in Conversation…**</Device>, **View → Command Palette…**, **Go → Go to Conversation…** and **Theme → Select Theme…**.
:::

::: device touch
With a keyboard, <kbd>⇧⌘F</kbd>, <kbd>⌘F</kbd>, <kbd>⇧⌘P</kbd>, <kbd>⌘P</kbd> and <kbd>⌃⌘T</kbd> work as on a Mac (<kbd>⌘K</kbd> is the Mac's alone). Without one:

- **Tap <Device ipad>the Search or Commands field, or </Device>the magnifying glass** at the top of the conversation to search, and type <kbd>></kbd> first for commands.
- **Touch and hold the conversation's name** at the top and choose **Commands…** (Search or Commands' list of commands), **Go to Conversation…** or **Find in Conversation…**.
- **In the More menu,** when the title bar's buttons fold into one (with big text, or on a narrow iPhone), **Commands…**, **Search Messages** and **Find in Conversation…** are there too.
- **In the [Focus layout](/guide/presets#focus),** tap the conversation's name for **Go to Conversation…**.

Tap a row to choose it. To close the list, tap outside it, or in Search or Commands tap its **×**.
:::

## Search or Commands

One field searches your messages and runs your commands, as VS Code's does.

::: device mac
It's in the title bar, before its buttons, and reads **Search or type > for commands**. Click it, or press <kbd>⇧⌘F</kbd> (as in VS Code), and start typing: what it finds drops down from the field. When the title bar is short of room for it (in a narrow window), and with [tabs in the title bar](/guide/tab-stacks), a magnifying glass takes its place, and the list opens at the top of the window with a field of its own.
:::

::: device ipad
It's in the title bar, before its buttons, and reads **Search or type > for commands**. Tap it, or press <kbd>⇧⌘F</kbd> with a keyboard, and start typing: what it finds drops down from the field. At the largest text sizes, in a window too narrow for the panes side by side, where the title bar is short of room, and with [tabs in the title bar](/guide/tab-stacks), a magnifying glass takes its place, and the list opens at the top of the screen with a field of its own.
:::

::: device iphone
Tap the magnifying glass at the top of the conversation (or press <kbd>⇧⌘F</kbd> with a keyboard). The list opens at the top of the screen, with a field of its own to type in.
:::

- **Type some words** to [search your messages](#search-messages).
- **Type <kbd>></kbd> first** to list commands and settings instead, as VS Code's command palette does: `>unread` finds **Go: Next Unread** and **Layout: Show Unread Counts on Tabs**. A setting's switch is checked while it's on, and choosing it turns it on or off. See [Run a Command](#run-a-command) and [Change a Setting](#change-a-setting).
- <kbd>⇧⌘P</kbd><Device touch> (or **Commands…**)</Device> opens it with `> ` filled in. Delete the `>` (one <kbd>Backspace</kbd> after `> `) to go back to messages.
- Move with <kbd>↑</kbd> <kbd>↓</kbd> (or <kbd>⌃P</kbd> <kbd>⌃N</kbd>, and <kbd>Page Up</kbd> <kbd>Page Down</kbd>), and press <kbd>Return</kbd> to choose.
- **To close it,** <Device mac>click</Device><Device touch>tap</Device> the **×** at the end of the line at the top of the list (beside the field, when the list has one of its own), <Device mac>click</Device><Device touch>tap</Device> outside the list, or press <kbd>Esc</kbd><Device touch> with a keyboard</Device>.
- Pressing <kbd>⇧⌘F</kbd> or <kbd>⇧⌘P</kbd> again closes it; the other one switches it to its own list.
- **After a command, or when you close it,** the keys go back to the message box, unless the command takes them somewhere else, as **Go: Focus Messages** does.<Device touch> That's with a keyboard: when you opened it with <kbd>⇧⌘F</kbd> or <kbd>⇧⌘P</kbd>, or with a keyboard attached. Opened by touch without one, from **Commands…** or the magnifying glass, the on-screen keyboard goes away with the list rather than coming back for the message box, and a command for typing, such as **Go: Focus Message Box**, brings it up.</Device>

The line at the top of the list says which list it's showing, and how to get to the other one.<Device mac> In the Settings window, <kbd>⌘F</kbd> searches settings (and finds text in settings.json's view).</Device>

<DeviceVideo name="command-palette" alt="Using Search or Commands: opening it on commands with > filled in, typing a few letters to find View: Toggle Member List, and choosing it" />

## The Palette

<kbd>⌘P</kbd> and <kbd>⌃⌘T</kbd> open the palette, which floats at the top of the window. Start typing to filter; matching is fuzzy, so `vl` finds `#vela`. Move with <kbd>↑</kbd> <kbd>↓</kbd> (or <kbd>⌃P</kbd> <kbd>⌃N</kbd>), press <kbd>Return</kbd> to choose and <kbd>Esc</kbd> to close. Pressing the same shortcut again also closes it.<Device touch> With a keyboard, the field has the keys as the palette opens, and closing it gives them back to the message box. Without one, tap the field to type: the on-screen keyboard doesn't come up over the list until you do.</Device>

## Go to a Conversation

<kbd>⌘P</kbd> (or, on a Mac, <kbd>⌘K</kbd>, if your fingers know [Slack](https://slack.com) and [Discord](https://discord.com)) lists every channel, private conversation and network console, with unread and mention badges. With nothing typed, the ones you visited most recently come first.

Add the network's name to narrow things down: `vela libera` finds `#vela` on Libera.Chat. Type `>` to switch to commands here too, and <kbd>Backspace</kbd> in the empty field to switch back.

## Run a Command

<Screenshot src="/screenshots/command-palette.webp" alt="Search or Commands in Vela Night: the field in the title bar reads > unread, and under it a list drops down, headed Commands and settings, delete > to search messages, with Go: Next Unread and Go: Previous Unread and their shortcuts, then Layout: Show Unread Counts in the Sidebar and Chat: Show New Line, each checked, each with a short line under its name saying what it does" alt-iphone="Search or Commands on iPhone, opened from the magnifying glass: a panel at the top of the screen with a field of its own reading > unread, above commands and settings, each with a short line under its name saying what it does, the switches that are on checked" alt-ipad="Search or Commands on iPad: the field in the title bar reads > unread, and under it a list of commands and settings drops down, each with a short line under its name saying what it does, its shortcut or a check on the right" caption="Search or Commands on its commands (⇧⌘P)." caption-iphone="Search or Commands on iPhone, on its commands." caption-ipad="Search or Commands on iPad, on its commands." />

In [Search or Commands](#search-or-commands), <kbd>></kbd> first (<kbd>⇧⌘P</kbd><Device touch>, or **Commands…**</Device>, fills it in) lists everything you can do, named by category, such as **View: Toggle Member List** or **Layout: Focus**. Under each name, a short sentence says what it does; VoiceOver reads it after the name. Recently used commands come first, the current choice of a setting is checked, and shortcuts are shown on the right. Commands that don't apply right now are hidden.

| Category | Commands |
| --- | --- |
| **View** | Toggle Sidebar (with the sidebar), Toggle Member List, Show Channel Title Bar (with tabs), Toggle Full Screen |
| **Tabs** | Move to Bottom, Always Show Server Row (with tabs), Move Channel Left / Right (Up / Down with the sidebar, and Move Conversation for a conversation; not in Focus) |
| **Tiles** | Split Right, Split Down (Split on iPhone), Close Tile, Previous / Next Tile, Side by Side, Stacked, Grid (not on iPhone), Tile Tab Stack, Untile, Show Tiles (while the tiles are put away); see [Tiles](/guide/tiles) |
| **Layout** | Sidebar, Tabs on Top, Tabs in Title Bar, Focus (the [window layouts](/guide/presets#window-layout)) |
| **Message Style** | Modern, Classic IRC, Columns, Custom |
| **Density** | Compact, Standard, Comfortable |
| **Chat** | Find in Conversation…, Toggle Timestamps, Timestamps on the Left / on the Right / at the Top / at the Bottom (for the layout you're using), Toggle Monospace Font, Toggle Nick Colors, Toggle Nick Colors in Messages, Toggle Avatars, Toggle mIRC Formatting, Show / Collapse / Hide Join/Part Messages, Open Channels at Newest Messages, Show New Line, Save Message History, Delete Saved History…, Save Chat Logs, Show Chat Logs |
| **Media** | Load Previews Automatically, Toggle Link Previews, Minimal / Standard / Large Link Previews, Play Videos Inline, Compact Videos, Videos as Links, Full-Size Images, Image Thumbnails, Hide Adult Site Previews, Blur Images Until Clicked |
| **Text** | Bigger, Smaller, Actual Size |
| **Typing** | Check Spelling While Typing, Check Grammar, Correct Spelling Automatically, Use Text Replacements, Use Smart Quotes and Dashes, Use Writing Tools (Check Grammar and Use Text Replacements on a Mac only), Message Box Border: None / Subtle / Accent When Typing |
| **Message Box** | Emoji & GIFs… (Emoji… with [GIF search](/guide/emoji-and-gifs#turning-off) off) |
| **Theme** | Select Theme…, Switch Themes (Never, With Light and Dark Mode, At Sunrise and Sunset, At Set Times), High Contrast Theme (With Increase Contrast, Always, Never), Toggle Holiday Touches, Next Accent Color, Reset Accent Color, Open Theme Editor, Import Theme…, Reveal Themes Folder |
| **Appearance** | Next App Icon, and App Icon: _name_ for each [Dock icon](/customize/app-icon) |
| **Notifications** | Show Dock Badge |
| **Settings** | Open Settings, Search…, Open settings.json, Intelligence, AI Providers, AI Privacy, Integrations |
| **Integrations** | Install Alfred Workflow… (Download Alfred Workflow in the Mac App Store edition; see [Integrations](/guide/integrations)), and Open in Raycast Store once the Raycast extension is in the Store |
| **Go** | Go to Conversation…, Search Messages…, Previous / Next Conversation, Previous / Next Tab, Previous / Next Network, Previous / Next Unread, Focus Sidebar (or Focus Tabs), Focus Messages, Focus Message Box, Focus Member List, Focus Next / Previous Area |
| **Buffer** | Mark as Read, Mark All as Read, Mute / Unmute, Enable / Disable Inline Media, Blur Images, Translate Messages Automatically, Catch Me Up, Catch Me Up With… and Recap With… (once you've [added a provider](/guide/ai-models)), Recap…, Recap Conversations with…, Don't Log This Channel (while chat logs are on), Close (a conversation), Reopen Closed Channel, and Reopen _#channel_ (_network_) for each one in File → Recently Closed |
| **Channel** | Find Channels…, Discover, Leave _#channel_ or Join _#channel_, Hide _#channel_ (a channel detached on a bouncer), Remove _#channel_, and Show _#channel_ (_network_) for each [hidden channel](/guide/joining-channels#hidden-channels) |
| **Network** | Add Network…, Recap _network_… and Recap All Networks… (see [Recap](/guide/recap)), Sort Channels A–Z (for the network you're in), Move Network Left / Right (Up / Down with the sidebar; not in Focus), and Connect, Disconnect, Reconnect, All Channels on _network_…, Edit… and Remove… for each network |
| **AI** | Set Default Model…, Manage Providers… (see [AI providers](/guide/ai-models)) |
| **Updates** | Switch to Beta, or Switch to Stable while you get betas (see [Stable and Beta Versions](/guide/updates#channels)); only in the direct download, not in Vela from the App Store |
| **iCloud** | Sync with iCloud (checked while it's on), Sync Now (while it's on) and Show Sync Settings (see [iCloud Sync](/guide/icloud-sync)) |
| **Help** | Set Up Vela…, Customize Appearance… and Choose a Nickname… (see [First Launch](/guide/first-launch#make-it-yours)), What's New in Vela, About Vela, Check for Updates… (the direct download only) |

::: device touch
On iPhone and iPad, the commands leave out what only the Mac has: **Toggle Full Screen**, **Open Theme Editor**, **Import Theme…** and **Reveal Themes Folder** (import themes in **Settings → Appearance** instead), **Open settings.json**, **Show Chat Logs**, the **App Icon** and **Integrations** commands, and **Updates**.
:::

**Activity**, **Mark All Activity as Read** and **Clear Activity** are there too: type "activity" to find them. See [Activity](/guide/activity).

Every other switch and choice in Settings is there too, under its Settings group: see [Change a Setting](#change-a-setting).

Commands also match words that aren't in their names: "nick list" finds Toggle Member List, "zen" or "distraction free" finds Layout: Focus, "spacing" finds the densities, "zoom in" finds Bigger, "nsfw" finds Hide Adult Site Previews, "alphabetical" finds Sort Channels A–Z, "summary" finds Catch Me Up, "report" finds Recap, "api key" or "ollama" finds Manage Providers and Settings: AI Providers, "consent" finds Settings: AI Privacy, "autocorrect" finds Correct Spelling Automatically, and "alfred", "raycast" or "spotlight" finds Settings: Integrations, and "onboarding" or "tour" finds Set Up Vela.

Typing also finds commands by their descriptions, listed after the ones whose names match: "people" finds Toggle Member List ("Shows or hides the people in the channel"). A description matches from the start of a word, once you've typed three letters.

## Change a Setting

Every setting that's a switch or a choice is among the commands (type <kbd>></kbd> first in [Search or Commands](#search-or-commands)), named by its group in Settings, such as **Messages: Large Emoji** or **Connection: Reconnect Automatically**. A switch is checked while it's on, and choosing it turns it on or off. A choice ends in **…**, such as **Messages: Clock Format…**, and shows what it's set to on the right; choosing it lists its values, with the one in effect checked and highlighted, and **Return** picks one. Settings that already have a command of their own, such as **Chat: Toggle Timestamps**, are listed once, under that command.

**Settings → Accessibility**'s switches and choices are under **Accessibility:**, such as **Accessibility: Reduce Motion…** and **Accessibility: Underline Links**. See [Accessibility](/guide/accessibility#settings).

Settings that only mean something on the Mac, such as the Dock's, aren't listed on iPhone and iPad, and those that only mean something on iPhone and iPad, such as **Layout: Sidebar on iPhone…**, aren't listed on the Mac. **Layout: Rotate on iPhone…** is on iPhone alone. For text, numbers and lists, use **Settings: Search…** or [settings.json](/customize/settings-json).

## Choose a Model

**AI: Set Default Model…**, **Buffer: Catch Me Up With…** and **Buffer: Recap With…** open the palette's list of models: Apple's first (**Automatic (Apple)**, then **Apple Intelligence on this <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device>**), then each provider you've added, under its name, with its recommended model marked **recommended**. The model in use is checked, and the highlight starts on it. **Return** makes it the default, or catches up or writes the Recap with it; **Esc** leaves things as they were. Apple's models aren't listed while Apple Intelligence can't run. **AI: Manage Providers…** opens **Settings → AI Providers**, where you add them. See [AI providers](/guide/ai-models).

## Search Messages

<Screenshot src="/screenshots/search-messages.webp" alt="Search or Commands in Vela Night: the field in the title bar reads release, and under it a list drops down, headed Messages, type > for commands and settings, with two messages found: nadia's reads the release notes in #vela on Libera.Chat, highlighted, and rafael's question about the upgrade notes and the release team in #debian on OFTC, each with where and when" alt-iphone="Search or Commands on iPhone, opened from the magnifying glass: a panel at the top of the screen with a field of its own reading release, above two messages found, nadia's in #vela and rafael's in #debian, each with where and when" alt-ipad="Search or Commands on iPad: the field in the title bar reads release, and under it two messages found drop down, nadia's in #vela and rafael's in #debian, each with where and when" caption="Searching messages (⇧⌘F)." caption-iphone="Searching messages on iPhone." caption-ipad="Searching messages on iPad." />

Type a few words in [Search or Commands](#search-or-commands) (<kbd>⇧⌘F</kbd>, or <Device mac>click the field</Device><Device ipad>tap the field</Device><Device iphone>tap the magnifying glass</Device>) to find messages in your [saved history](/guide/messages-and-layouts#scrollback-and-history) and in what your open channels and conversations hold, newest first. <kbd>↑</kbd> <kbd>↓</kbd> move, <kbd>Return</kbd> shows the message in its conversation, and <kbd>Esc</kbd> or the **×** closes it. **Go: Search Messages…** among the commands opens it too. See [Message search](/guide/automation#message-search).

<DeviceVideo name="search-or-commands" devices="mac" alt="Search or Commands on the Mac: a click in the title bar's field and release finds two messages, which drop down from it. Then, with > in front, toggle member finds View: Toggle Member List, and Return hides the member list" />

## Find in Conversation

<Screenshot src="/screenshots/find-in-conversation.webp" alt="Find in Conversation in Vela Night: a bar under the title bar with a field reading the, 4 of 17, an up and a down arrow, and Done. In the messages below, every the is tinted, and the one in ada's me waiting for the next beta is filled with the accent and bold" alt-iphone="Find in Conversation on iPhone: the system's find bar at the bottom of the screen reads the, and in the messages above it every the is tinted, the one in nadia's reads the release notes filled with the accent and bold" alt-ipad="Find in Conversation on iPad: the system's find bar under the message box reads the, 3 of 17, and in the messages every the is tinted, the one in nadia's reads the release notes filled with the accent and bold" caption="Finding in the conversation (⌘F)." caption-iphone="Finding in the conversation on iPhone." caption-ipad="Finding in the conversation on iPad." />

::: device mac
<kbd>⌘F</kbd> (**Edit → Find → Find in Conversation…**) opens a bar under the title bar and the tabs, as Safari's and Xcode's do, with the keys in its field. Type a few words: every match in the conversation is tinted, the one you're on is filled with your theme's accent and bold, and the bar says where you are ("4 of 17").
:::

::: device touch
With a keyboard, <kbd>⌘F</kbd> (**Edit → Find**<Device ipad> in the menu bar</Device>) opens the system's find bar. Without one, touch and hold the conversation's name and choose **Find in Conversation…** (it's in the **More** menu too, when the title bar's buttons fold into one). Type a few words: every match in the conversation is tinted, the one you're on is filled with your theme's accent and bold, and the bar says where you are ("4 of 17").
:::

- **Match 1 is the newest.** <kbd>⌘G</kbd><Device mac>, <kbd>Return</kbd> or <kbd>↑</kbd></Device><Device touch> or the bar's arrow</Device> goes to the next one up, older, and <kbd>⇧⌘G</kbd><Device mac>, <kbd>⇧Return</kbd> or <kbd>↓</kbd></Device><Device touch> or the other arrow</Device> back down, newer. After the oldest, it goes round to the newest.
- **The conversation scrolls only when the match is out of view,** even partly, to bring it to the middle (at once, with [Reduce Motion](/guide/accessibility#motion)).
- <kbd>Esc</kbd> or **Done** closes it and clears the highlights. Going to another conversation closes it too.<Device mac> <kbd>⌘F</kbd> while it's open puts the keys back in its field.</Device>
- **It finds what the conversation has loaded,** ignoring case and accents<Device touch> (the find bar's options can match case, or find only the starts of words or whole words)</Device>, and leaves out [hidden messages](/guide/report-and-hide#hidden-messages). New messages are found as they come in. To search everything Vela saved, across your conversations, use [Search Messages](#search-messages) (<kbd>⇧⌘F</kbd>).
- **Not by color alone:** with **Differentiate Without Color**, every match is underlined too. VoiceOver says how many it found, then "Match 3 of 12" and the line at each step. See [Accessibility](/guide/accessibility#differentiate-without-color).

<DeviceVideo name="find-in-conversation" devices="mac" alt="Find in Conversation on the Mac: ⌘F opens the bar under the title bar, and typing theme shows 1 of 2, the conversation scrolling up to priya's the vibe for the Ocean theme with theme tinted. Return goes on to the older match, kenji's the new theme engine landed, scrolling further up, Shift-Return comes back down to the newer one, and Esc closes the bar" />

Themes color it with `chat.findHighlightBackground`, `chat.findCurrentMatchBackground` and `chat.findCurrentMatchForeground`<Device mac>, and the bar with `chat.findBarBackground` and `chat.findBarBorder`</Device>. See [Theme tokens](/reference/theme-tokens).

## Select a Theme

<kbd>⌃⌘T</kbd> (or **Theme → Select Theme…**) lists every theme. As you move through the list, the whole app switches to the highlighted theme, so you can see it on your own conversations. **Return** keeps it; **Esc** goes back to the theme you had.

::: device touch
Without a keyboard, choose **Theme: Select Theme…** among the commands (**Commands…**, or <kbd>></kbd> in Search or Commands) and tap a theme to use it. **Settings → Appearance** has every theme too, as a gallery.
:::

Your own themes are marked **custom**, and the theme in use is marked **current**. When themes switch between day and night, the theme you pick becomes the theme for now, by day or at night, and switching stays on. See [Choosing a theme](/customize/themes).
