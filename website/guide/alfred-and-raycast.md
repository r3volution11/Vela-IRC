---
title: Alfred & Raycast
description: Jump to an IRC channel or private conversation, send a message, and open Catch Me Up or a Recap from Alfred or Raycast, with Vela's workflow and extension.
devices: [mac]
alternative:
  text: Siri, Shortcuts & Spotlight
  link: /guide/siri-shortcuts
---

# Alfred & Raycast

Vela has an **Alfred workflow** and a **Raycast extension**, both called **Vela IRC** in Alfred and Raycast. From either one, jump to a channel or private conversation, see where you're mentioned and what's unread, send a message, and open [Catch Me Up](/guide/apple-intelligence#catch-me-up) or a [Recap](/guide/recap), without switching to Vela first.

Both need Vela 1.5 or later. They talk to Vela through its [AppleScript dictionary](/guide/automation#applescript) and its [`vela://` links](/guide/automation#links), on your Mac. Neither ever opens Vela just to list things: if Vela isn't running, they say so and offer to open it.

**Settings → Integrations** has both, with whether Alfred and Raycast are installed and a button to set each one up. See [Integrations](/guide/integrations).

## Alfred {#alfred}

### Install the Workflow {#alfred-install}

You need **Alfred 5 or later** with the Powerpack, which workflows need. The workflow comes with Vela, except in Vela from the Mac App Store, which downloads it instead: see [From the Mac App Store](#alfred-app-store).

1. Open **Settings → Integrations** (<kbd>⌘,</kbd>) and click **Install Workflow…** under **Alfred**. (Or run **Integrations: Install Alfred Workflow…** from [Search or Commands](/guide/command-palette#run-a-command).)
2. Alfred shows the workflow, **Vela IRC**, and its settings. The defaults are fine: the keywords `vela` and `vsearch`. Click **Import**.
3. Type `vela` in Alfred. The first time, macOS asks whether Alfred may control Vela: click **Allow** (see [Permissions](#permissions)).

To change a keyword later, open **Alfred Preferences → Workflows**, select **Vela IRC** and click **Configure Workflow…**.

You can also download **Vela.alfredworkflow** from the workflow's [latest release](https://github.com/r3volution11/vela-alfred-workflow/releases/latest) and double-click it. Its releases can be newer than the copy that comes with Vela. Installing either one again updates the workflow and keeps your settings.

### From the Mac App Store {#alfred-app-store}

Vela from the Mac App Store doesn't come with the workflow. Under **Alfred** in **Settings → Integrations**, it has **Download Workflow** in place of **Install Workflow…**:

1. Click **Download Workflow** (or run **Integrations: Download Alfred Workflow** from Search or Commands). Your browser downloads **Vela.alfredworkflow** from the workflow's [latest release](https://github.com/r3volution11/vela-alfred-workflow/releases/latest).
2. Open the downloaded file. Alfred shows the workflow, **Vela IRC**, and its settings: click **Import**.
3. Type `vela` in Alfred, and click **Allow** when macOS asks whether Alfred may control Vela (see [Permissions](#permissions)).

To update the workflow later, download and open it again. It keeps your settings.

### Keywords {#alfred-keywords}

| Type | To |
| --- | --- |
| `vela` | List your channels and private conversations: mentions first, then what's unread, then the rest. Type to filter by name or network (`vela libera`). |
| `vela unread` | Only the ones with something unread (`vela mentions` for mentions, `vela dm` for private conversations). |
| `vela catch` | **Catch Me Up**: open Catch Me Up for the unmuted conversation with the most unread messages. |
| `vela recap` | **Open Recap**: a Recap of every network since you last read. |
| `vela mark` | **Mark All Read**: mark every channel and conversation read. |
| `vsearch` *words* | Open [message search](/guide/automation#message-search) in Vela on the words. |

**Catch Me Up**, **Open Recap** and **Mark All Read** are also at the end of the `vela` list. Catch Me Up and Mark All Read say so when there's nothing unread.

Select text anywhere, open Alfred's Universal Actions, and choose **Search in Vela** to search your messages for it. `vsearch` and **Search in Vela** use a [`vela://` link](/guide/automation#links), so they open Vela if it isn't running.

Each result shows the channel's or person's name, its network, and how many mentions and unread messages it has, and says when it's muted or a channel you've left. A channel has a **#** icon and a private conversation a person; a red dot means it mentions you, and a channel you've left is dimmed.

### Modifiers {#alfred-modifiers}

| Press | On a conversation |
| --- | --- |
| <kbd>↩</kbd> | Shows it in Vela. |
| <kbd>⌘↩</kbd> | Opens it with its Catch Me Up card. |
| <kbd>⌥↩</kbd> | Opens a Recap of it, since your first unread message. |
| <kbd>⌃↩</kbd> | Writes a message to it: type the message, then <kbd>↩</kbd> sends it, or <kbd>⌘↩</kbd> puts it in Vela's message box instead, without sending it. Not for a channel you've left. |
| <kbd>⇧↩</kbd> | Marks it read, when something's unread. |
| <kbd>⌘C</kbd> | Copies its `vela://` link. |
| <kbd>⌘L</kbd> | Shows its name and network in Large Type. |

Hold a modifier to see what it will do in the result's subtitle. Messages are sent as the message box sends them: as plain text (a message starting with `/` is sent as it is, never run as a command), split and paced like everything you send. A message longer than 3 lines isn't sent from Alfred: put it in the message box with <kbd>⌘↩</kbd> and send it from there. Alfred posts a notification saying what was sent or marked read, or what went wrong.

## Raycast {#raycast}

### Install the Extension {#raycast-install}

The extension is coming to the Raycast Store as **Vela IRC**, and **Settings → Integrations** will open it there. Until then, you can add it from [its source code](https://github.com/r3volution11/vela-raycast-extension), with [Node.js](https://nodejs.org) 22.22 or later:

```sh
git clone https://github.com/r3volution11/vela-raycast-extension.git
cd vela-raycast-extension
npm install
npm run dev
```

Raycast adds the extension as a development extension, and keeps it after you stop `npm run dev` (with <kbd>⌃C</kbd>).

### Commands {#raycast-commands}

| Command | What it does |
| --- | --- |
| **Search Conversations** | Every channel and private conversation, in three sections: **Mentions**, **Unread** and **All**. Each row shows its network, the unread count, mentions as a red `@` tag, and whether it's muted or a channel you've left. Type to filter by name or network. |
| **Send Message** | Pick a channel you're in or a private conversation (mentions and unread ones first), and send a message. Raycast keeps what you've typed if you close it before sending. |
| **Catch Me Up** | Opens Catch Me Up for the unmuted conversation with the most unread messages, or says you're all caught up. |
| **Unread Conversations** | A menu bar command, off until you turn it on in **Raycast Settings → Extensions → Vela IRC**. It shows how many mentions you have, and its menu lists the conversations with mentions or something unread (choose one to open it), then **Catch Me Up**, **Mark All Read**, **Search Conversations…** and **Open Vela**. It reads Vela every 5 minutes and when you open its menu, and never while Vela isn't running. |

### Actions in Search Conversations {#raycast-actions}

| Action | Shortcut | What it does |
| --- | --- | --- |
| **Open in Vela** | <kbd>↩</kbd> | Shows the conversation in Vela. |
| **Write Message** | <kbd>⌘↩</kbd> | A form to write a message and send it. Not for a channel you've left. |
| **Catch Me Up** | <kbd>⌘U</kbd> | Opens it with its Catch Me Up card. |
| **Open Recap** | <kbd>⇧⌘R</kbd> | Opens a Recap of it, since your first unread message. |
| **Draft in Vela** | <kbd>⇧⌘D</kbd> | A form whose text goes into Vela's message box; you press <kbd>Return</kbd> in Vela to send it. |
| **Mark Read** | <kbd>⇧⌘U</kbd> | Marks it read, when something's unread. |
| **Mark All Read** | <kbd>⌥⇧⌘U</kbd> | Marks every channel and conversation read. |
| **Copy Link** | <kbd>⇧⌘C</kbd> | Copies its `vela://` link, for your notes or a Raycast quicklink. |
| **Reload** | <kbd>⌘R</kbd> | Reads your conversations again. |

In the message forms, <kbd>⌘↩</kbd> sends and <kbd>⇧⌘↩</kbd> puts the text in Vela's message box instead (the other way round in **Draft in Vela**). More than 3 lines asks first: tick **Send all *N* lines**. Vela sends at most 50 IRC messages at once.

## Permissions {#permissions}

The first time Alfred or Raycast asks Vela for something, macOS asks: "“Alfred” wants access to control “Vela”." Click **Allow**. That's once for each app.

If you clicked **Don't Allow**, the workflow and the extension say so and offer to open the settings: in **System Settings → Privacy & Security → Automation**, turn on **Vela** under **Alfred** or **Raycast**.

Showing a conversation from Raycast, copying a link, and searching from Alfred use `vela://` links, which need no permission. Listing conversations, sending, drafting, Catch Me Up, Recap and marking read need it. See [What links can't do](/guide/automation#link-safety) for why.

## Vela Dev {#vela-dev}

If you work on Vela, both can talk to **Vela Dev**, the development build, instead of the Vela you use every day. There's no setting for it: they offer Vela Dev only once it's installed on your Mac and they've seen it running.

- **Alfred:** the `vela` list ends with **Use Vela Dev**. While the workflow talks to Vela Dev, the subtitles start with "Vela Dev ·", and **Use Vela** at the end of the list switches back.
- **Raycast:** **Search Conversations** has a **Vela** / **Vela Dev** menu in its search bar, and **Send Message** has an **App** field. **Catch Me Up** and the menu bar command follow the one you chose.

If you delete Vela Dev, both go back to Vela.

On Vela Dev, they use its bundle id (`io.github.r3volution11.Vela.dev`) and its `vela-dev://` links. macOS asks for permission again, since Vela Dev is a separate app.

## Troubleshooting {#troubleshooting}

- **"Vela isn't running."** Neither opens Vela just to list your conversations. Press <kbd>↩</kbd> (Alfred) or choose **Open Vela** (Raycast), then try again.
- **"Alfred isn't allowed to control Vela"** (or Raycast). See [Permissions](#permissions).
- **"Vela didn't answer."** macOS may be waiting for you to answer its permission question, sometimes behind other windows. Click **Allow**, then try again.
- **"Vela is still starting."** Vela was just opened and is restoring your networks. Alfred asks again every second; in Raycast, press <kbd>⌘R</kbd> in a moment.
- **"This workflow needs Vela 1.5 or later"** (or **"This extension needs Vela 1.5 or later"** in Raycast). The workflow and the extension need Vela 1.5 or later. Choose **Vela → Check for Updates…**, or, in Vela from the Mac App Store, update it in the App Store.
- **"You're not in #vela" or "You're not connected."** Messages go only to channels you're in and networks you're connected to. Join or reconnect in Vela, or put the text in the message box instead (<kbd>⌘↩</kbd> in Alfred, **Draft in Vela** in Raycast).
- **Catch Me Up or Recap says it's turned off, or that Apple Intelligence isn't available.** Turn it on in **Settings → Intelligence**. Without Apple Intelligence, set it to [one of your own AI models](/guide/ai-models) there, and it works from Alfred and Raycast too; see [Apple Intelligence](/guide/apple-intelligence#requirements).
- **Counts look out of date.** Alfred shows the list it saw last at once, then reads it again if it's more than 5 seconds old. In Raycast, press <kbd>⌘R</kbd>.
- **No notification from Alfred.** Check that Alfred may post notifications in **System Settings → Notifications**.
- **The wrong Vela answers.** In Alfred, look at the end of the `vela` list: **Use Vela** there means the workflow is talking to Vela Dev. In Raycast, check the menu in **Search Conversations**' search bar. See [Vela Dev](#vela-dev).

## Privacy {#privacy}

The workflow and the extension have no analytics or tracking of any kind. They run on your Mac and talk only to Vela: they read your conversations' names, networks and counts (never your messages), and the only thing that leaves your Mac is a message you send, which Vela sends to your IRC network. Their source code is open: [vela-alfred-workflow](https://github.com/r3volution11/vela-alfred-workflow) and [vela-raycast-extension](https://github.com/r3volution11/vela-raycast-extension).
