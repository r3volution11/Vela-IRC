---
title: Command Palette & Quick Switcher
description: Run any Vela command with the command palette (⇧⌘P, or Commands… on iPhone and iPad), jump to any channel or conversation (⌘P), and preview themes live with Select Theme (⌃⌘T).
---

# Command Palette & Quick Switcher

Vela has a [VS Code](https://code.visualstudio.com)-style palette that floats at the top of the window. It opens in three ways (and AI commands open its list of [models](#choose-a-model)):

| Press | To |
| --- | --- |
| <kbd>⇧⌘P</kbd> | Run any command |
| <kbd>⌘P</kbd> (or <kbd>⌘K</kbd> on a Mac) | Go to a channel, conversation or network console |
| <kbd>⌃⌘T</kbd> | Select a theme, previewing each one live |

::: device mac ipad
They're also in the menu bar<Device ipad> (on iPad, with a keyboard)</Device>: **View → Command Palette…**, **Go → Go to Conversation…** and **Theme → Select Theme…**.
:::

::: device touch
With a keyboard, <kbd>⇧⌘P</kbd>, <kbd>⌘P</kbd> and <kbd>⌃⌘T</kbd> open it, as on a Mac (<kbd>⌘K</kbd> is the Mac's alone). Without one:

- **Touch and hold the conversation's name** at the top and choose **Commands…** or **Go to Conversation…**.
- **In the More menu,** when the title bar's buttons fold into one (with big text, or on a narrow iPhone), **Commands…** is there too.
- **In the [Focus layout](/guide/presets#focus),** tap the conversation's name for **Go to Conversation…**.

Tap the search field to type, tap a row to choose it, and tap outside the palette to close it.
:::

Start typing to filter; matching is fuzzy, so `vl` finds `#vela`. Move with <kbd>↑</kbd> <kbd>↓</kbd> (or <kbd>⌃P</kbd> <kbd>⌃N</kbd>), press <kbd>Return</kbd> to choose and <kbd>Esc</kbd> to close. Pressing the same shortcut again also closes it.

<DeviceVideo name="command-palette" alt="Using the command palette: opening it, typing a few letters to find a command, choosing it, then going to another channel with Go to Conversation" />

## Go to a Conversation

<kbd>⌘P</kbd> (or, on a Mac, <kbd>⌘K</kbd>, if your fingers know [Slack](https://slack.com) and [Discord](https://discord.com)) lists every channel, private conversation and network console, with unread and mention badges. With nothing typed, the ones you visited most recently come first.

Add the network's name to narrow things down: `vela libera` finds `#vela` on Libera.Chat. Type `>` to switch to commands, and <kbd>Backspace</kbd> in the empty field to switch back.

## Run a Command

<Screenshot src="/screenshots/command-palette.webp" alt="The command palette in Vela Night over a conversation: a Type a command field above rows such as AI: Manage Providers…, AI: Set Default Model… with Automatic (Apple) on the right, and Appearance: App Icon: Vela, checked, each with a short line under its name saying what it does" alt-iphone="The command palette on iPhone, at the top of the screen over the dimmed conversation: a search field above commands, each with a short line under its name saying what it does" alt-ipad="The command palette on iPad, at the top of the screen over the dimmed conversation: a search field above commands, each with a short line under its name saying what it does, and its shortcut on the right" caption="The command palette (⇧⌘P)." caption-iphone="The command palette on iPhone." caption-ipad="The command palette on iPad." />

<kbd>⇧⌘P</kbd><Device touch> (or **Commands…**)</Device> lists everything you can do, named by category, such as **View: Toggle Member List** or **Layout: Focus**. Under each name, a short sentence says what it does; VoiceOver reads it after the name. Recently used commands come first, the current choice of a setting is checked, and shortcuts are shown on the right. Commands that don't apply right now are hidden.

| Category | Commands |
| --- | --- |
| **View** | Toggle Sidebar (with the sidebar), Toggle Member List, Show Channel Title Bar (with tabs), Toggle Full Screen |
| **Tabs** | Move to Bottom, Always Show Server Row (with tabs), Move Channel Left / Right (Up / Down with the sidebar, and Move Conversation for a conversation; not in Focus) |
| **Layout** | Sidebar, Tabs on Top, Tabs in Title Bar, Focus (the [window layouts](/guide/presets#window-layout)) |
| **Message Style** | Modern, Classic IRC, Columns |
| **Density** | Compact, Standard, Comfortable |
| **Chat** | Toggle Timestamps, Timestamps on the Left / on the Right / at the Top / at the Bottom (for the layout you're using), Toggle Monospace Font, Toggle Nick Colors, Toggle Nick Colors in Messages, Toggle Avatars, Toggle mIRC Formatting, Show / Collapse / Hide Join/Part Messages, Open Channels at Newest Messages, Show New Line, Save Message History, Delete Saved History…, Save Chat Logs, Show Chat Logs |
| **Media** | Load Previews Automatically, Toggle Link Previews, Minimal / Standard / Large Link Previews, Play Videos Inline, Compact Videos, Videos as Links, Full-Size Images, Image Thumbnails, Hide Adult Site Previews, Blur Images Until Clicked |
| **Text** | Bigger, Smaller, Actual Size |
| **Typing** | Check Spelling While Typing, Check Grammar, Correct Spelling Automatically, Use Text Replacements, Use Smart Quotes and Dashes, Use Writing Tools (Check Grammar and Use Text Replacements on a Mac only), Message Box Border: None / Subtle / Accent When Typing |
| **Message Box** | Emoji & GIFs… (Emoji… with [GIF search](/guide/emoji-and-gifs#turning-off) off) |
| **Theme** | Select Theme…, Switch Themes (Never, With Light and Dark Mode, At Sunrise and Sunset, At Set Times), High Contrast Theme (With Increase Contrast, Always, Never), Next Accent Color, Reset Accent Color, Open Theme Editor, Import Theme…, Reveal Themes Folder |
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
On iPhone and iPad, the palette leaves out what only the Mac has: **Toggle Full Screen**, **Open Theme Editor**, **Import Theme…** and **Reveal Themes Folder** (import themes in **Settings → Appearance** instead), **Open settings.json**, **Show Chat Logs**, the **App Icon** and **Integrations** commands, and **Updates**.
:::

**Activity**, **Mark All Activity as Read** and **Clear Activity** are there too: type "activity" to find them. See [Activity](/guide/activity).

Every other switch and choice in Settings is there too, under its Settings group: see [Change a Setting](#change-a-setting).

Commands also match words that aren't in their names: "nick list" finds Toggle Member List, "zen" or "distraction free" finds Layout: Focus, "spacing" finds the densities, "zoom in" finds Bigger, "nsfw" finds Hide Adult Site Previews, "alphabetical" finds Sort Channels A–Z, "summary" finds Catch Me Up, "report" finds Recap, "api key" or "ollama" finds Manage Providers and Settings: AI Providers, "consent" finds Settings: AI Privacy, "autocorrect" finds Correct Spelling Automatically, and "alfred", "raycast" or "spotlight" finds Settings: Integrations, and "onboarding" or "tour" finds Set Up Vela.

Typing also finds commands by their descriptions, listed after the ones whose names match: "people" finds Toggle Member List ("Shows or hides the people in the channel"). A description matches from the start of a word, once you've typed three letters.

## Change a Setting

Every setting that's a switch or a choice is in the palette, named by its group in Settings, such as **Messages: Large Emoji** or **Connection: Reconnect Automatically**. A switch is checked while it's on, and choosing it turns it on or off. A choice ends in **…**, such as **Messages: Clock Format…**, and shows what it's set to on the right; choosing it lists its values, with the one in effect checked and highlighted, and **Return** picks one. Settings that already have a command of their own, such as **Chat: Toggle Timestamps**, are listed once, under that command.

**Settings → Accessibility**'s switches and choices are under **Accessibility:**, such as **Accessibility: Reduce Motion…** and **Accessibility: Underline Links**. See [Accessibility](/guide/accessibility#settings).

Settings that only mean something on the Mac, such as the Dock's, aren't listed on iPhone and iPad, and those that only mean something on iPhone and iPad, such as **Layout: Sidebar on iPhone…**, aren't listed on the Mac. For text, numbers and lists, use **Settings: Search…** or [settings.json](/customize/settings-json).

## Choose a Model

**AI: Set Default Model…**, **Buffer: Catch Me Up With…** and **Buffer: Recap With…** open the palette's list of models: Apple's first (**Automatic (Apple)**, then **Apple Intelligence on this <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device>**), then each provider you've added, under its name, with its recommended model marked **recommended**. The model in use is checked, and the highlight starts on it. **Return** makes it the default, or catches up or writes the Recap with it; **Esc** leaves things as they were. Apple's models aren't listed while Apple Intelligence can't run. **AI: Manage Providers…** opens **Settings → AI Providers**, where you add them. See [AI providers](/guide/ai-models).

## Search Messages

**Go: Search Messages…** opens message search at the top of the window, where the palette was.<Device iphone> So does the magnifying glass at the top of the conversation.</Device> Type a few words to find messages in your [saved history](/guide/messages-and-layouts#scrollback-and-history) and in what your open channels and conversations hold, newest first. <kbd>↑</kbd> <kbd>↓</kbd> move, <kbd>Return</kbd> shows the message in its conversation and <kbd>Esc</kbd> closes it. See [Message search](/guide/automation#message-search).

## Select a Theme

<kbd>⌃⌘T</kbd> (or **Theme → Select Theme…**) lists every theme. As you move through the list, the whole app switches to the highlighted theme, so you can see it on your own conversations. **Return** keeps it; **Esc** goes back to the theme you had.

::: device touch
Without a keyboard, choose **Theme: Select Theme…** in the palette and tap a theme to use it. **Settings → Appearance** has every theme too, as a gallery.
:::

Your own themes are marked **custom**, and the theme in use is marked **current**. When themes switch between day and night, the theme you pick becomes the theme for now, by day or at night, and switching stays on. See [Choosing a theme](/customize/themes).
