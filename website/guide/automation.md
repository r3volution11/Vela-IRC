---
title: Links & AppleScript
description: Open channels, drafts, Catch Me Up, Recap and search with vela:// links, share channel links, open irc:// links, and script Vela from Alfred, Raycast or the terminal with AppleScript.
---

# Links & AppleScript

Vela can be driven from outside the app in two ways:

- **`vela://` links** open things in Vela: a channel, a private conversation, Catch Me Up, a Recap, message search, or a message box with text filled in. A link only ever *shows* things, so it's safe to put one anywhere: on a web page, in your notes, in an Alfred or Raycast quicklink.
- **The AppleScript dictionary**, on a Mac, lets a script read your networks and conversations and act: send a message, join a channel, mark things read, set yourself away. macOS asks you first, once for each app that wants to script Vela.

For Siri, the Shortcuts app and Spotlight, see [Siri, Shortcuts & Spotlight](/guide/siri-shortcuts). Vela's own Alfred workflow and Raycast extension, built on both, are in [Alfred & Raycast](/guide/alfred-and-raycast). **Settings → [Integrations](/guide/integrations)** has all of them, with a few links to try.

Links work in Vela on the Mac, iPhone and iPad. AppleScript is the Mac's; on iPhone and iPad, the [Shortcuts app](/guide/siri-shortcuts#shortcuts) is the way to act on Vela.

<Screenshot src="/screenshots/settings-automation.webp" devices="mac" alt="The end of Settings → Integrations: the Spotlight card, then the AppleScript and vela:// Links card with Scripting version 1, Open Dictionary, and four links to try, each with a copy button" />

## vela:// Links {#links}

::: device mac
Open one from the terminal with `open`, from a browser, or from any app that opens links:

```sh
open "vela://open?network=Libera.Chat&channel=%23vela"
```

**Settings → Integrations → AppleScript and vela:// Links** has a few to try, each with a button to copy it.
:::

::: device touch
Open one from Safari, Notes, the Shortcuts app's **Open URLs** action, or any other app that opens links. Tap a link in a note or a message, or type one in Safari's address bar; Safari asks before it opens Vela.
:::

A link that opens Vela waits until your networks and conversations are back, then does what it says.

| Link | What it does |
| --- | --- |
| `vela://` or `vela://show` | Brings Vela to the front. |
| `vela://open?network=Libera.Chat&channel=%23vela` | Shows a channel. |
| `vela://open?network=Libera.Chat&nick=marisol` | Shows your private conversation with someone, starting one if there isn't one yet (as `/query` does: nothing is sent). |
| `vela://open?id=…` | Shows a conversation by its id (the `id` AppleScript gives it). |
| `vela://join?network=Libera.Chat&channel=%23vela` | Shows the channel if you're in it. Otherwise it opens **Find Channels** on **Join by Name**, with the channel filled in, and you choose **Join**. |
| `vela://join/%23vela` | The same, on the network you're looking at. Channel names in messages are links like this. |
| `vela://join?server=irc.libera.chat&channel=%23vela` | A [channel link](#channel-links): on a network you've added, the same as `join` above; on one you haven't, [Quick Connect](/guide/finding-channels#joining) for the channel. |
| `https://velairc.app/join/?server=irc.libera.chat&channel=%23vela` | The same, as a web link: the one **Copy Link** gives, to share. |
| `vela://catchup?network=Libera.Chat&channel=%23vela` | Opens the conversation with its [Catch Me Up](/guide/apple-intelligence#catch-me-up) card. Without a conversation, the unmuted one with the most unread messages; with nothing unread, Vela says you're all caught up. If Catch Me Up is turned off or can't run, it shows the conversation with a note saying why. |
| `vela://recap?network=Libera.Chat&channel=%23vela&span=today` | Opens a [Recap](/guide/recap). Every parameter is optional: `vela://recap` is every network since your first unread message. |
| `vela://draft?network=Libera.Chat&channel=%23vela&text=Hello%20all` | Puts the text in the conversation's message box. You <Device mac>press <kbd>Return</kbd></Device><Device touch>tap send</Device> to send it. |
| `vela://search?q=release%20notes` | Opens [message search](#message-search) with the words. |

### Parameters

- **`network`**: the network's name as Vela shows it (`Libera.Chat`; capitals don't matter) or its id. Leave it out and Vela looks on the network you're looking at first, then on the others. If the name is on more than one of the others, the link says so and does nothing.
- **`channel`**: `#vela`. Written without its `#`, Vela adds one.
- **`server`** (channel links): a server's address, as a host name (`irc.libera.chat`) or an IPv4 address, with its port after a colon when it isn't 6697 (`irc.example.org:7000`). A channel link has `server` and `channel` and nothing else.
- **`nick`**: someone's nick, for a private conversation. `open` and `draft` start one if there isn't one yet; the others need one that's open.
- **`id`**: a conversation's id, `<network id>/<name in lowercase>`, as AppleScript's `id of conversation` gives it.
- **`span`** (Recap): `unread` (the default), `30m`, `1h`, `4h`, `today`, `1d`, `3d` or `1w`.
- **`person`** (Recap): one person's nick: their messages, messages that name them, and your private conversation with them. With a `channel`, the Recap covers that channel's whole network, so it can include your private conversation.
- **`text`** (draft): up to 4,000 characters. Lines are kept.
- **`q`** (search): the words to find, up to 500 characters. Add `network`, or a `channel` or `nick`, to search only there.

Give each conversation one way only: `channel`, `nick` or `id`. Names, nicks and networks can be up to 200 characters.

Encode what a URL can't hold as it is: `#` as `%23`, a space as `%20`, `&` as `%26`. A `+` is a plus sign, not a space. If you type `#` as it is (`vela://join/#vela`), Vela understands that too.

### Channel Links {#channel-links}

A channel link names a channel and the server it's on, for anyone, whatever networks they've added:

```text
https://velairc.app/join/?server=irc.libera.chat&channel=%23vela
vela://join?server=irc.libera.chat&channel=%23vela
```

The first is the one to share: **Copy Link** and **Share…** give it (see [Share a Channel](/guide/joining-channels#share)). With Vela on the Mac, iPhone or iPad, opening it opens Vela; without, velairc.app's page says what the channel is and how to get Vela, and its **Open in Vela** button opens the second.

- **The network's name is never in the link.** Vela works out which network it is from the server: on one you've added (the same server, or the same network Vela knows at another of its addresses, such as `irc.eu.libera.chat` for Libera.Chat), it does what `vela://join` does. On one you haven't, it opens Quick Connect, with Vela's own address for a network it knows, or the link's server for one it doesn't.
- **Always TLS.** Vela connects with TLS, on port 6697 unless the link gives another. A channel link never makes an unencrypted connection.
- **`channel=vela` works.** A name without `#`, `&`, `+` or `!` gets a `#`. Vela writes `##programming` as `%23%23programming`.
- **Only `velairc.app/join/`.** Other pages on velairc.app, other sites and `http://` links aren't channel links, and a server written with a user (`velairc.app@…`), spaces or anything but letters, digits, `-` and `.` makes the link mean nothing. So does `server=` or `channel=` given twice.
- **Anything else in the link is left alone,** such as the `fbclid` or `utm_` tags sites add to links you follow from them, so the link still opens. It changes nothing: not the network's name, not TLS, and no channel key.
- **Links in messages** open in Vela, not your browser.

### IRC Links {#irc-links}

Vela also opens `irc://` and `ircs://` links, as web pages and erkstats.info write them, much as it opens channel links. See [IRC Links](/guide/joining-channels#irc-links) for what you see.

| Link | What it does |
| --- | --- |
| `ircs://irc.libera.chat:6697/#linux` | A channel: on a network you've added, the same as `vela://join`; on one you haven't, Quick Connect for it. |
| `ircs://irc.libera.chat/%23secret?key=hunter2` | The same, with the channel's key filled in. |
| `ircs://irc.libera.chat:6697/` | The network's list of channels. On a network you haven't added, Quick Connect first, with **Connect**. |
| `ircs://irc.libera.chat/alice,isuser` | Your private conversation with alice, as `vela://open?nick=` shows it. On a network you haven't added, Quick Connect first. |
| `irc://irc.example.org/#chat` | Any of these with `irc://`: the same, with TLS first (below). |

Vela reads them as the [IRC URL draft](https://datatracker.ietf.org/doc/html/draft-butcher-irc-url-04) writes them, where that makes sense:

- **The server** is a host name or an IPv4 address, maybe with a port. As with channel links, Vela works out which network it is, and never takes a name from the link. A user or password (`user:pass@server`), an IPv6 address or an `irc6://` link makes the link mean nothing.
- **The channel** comes after the `/`. `#linux`, `%23linux` and `linux` are all `#linux`; `##linux` and `%23%23linux` are `##linux`. `&` channels work too.
- **Flags** come after a comma. `isuser` (or `isnick`) makes the name a person's. `isnetwork` makes the server a network's name, one Vela knows (`irc://libera.chat/#linux,isnetwork`); for one it doesn't, the link means nothing. `ischannel`, `needkey`, `needpass` and `isserver`, and flags Vela doesn't know, change nothing.
- **`key=`,** after a `?`, is the channel's key. Given twice, it makes the link mean nothing. Other options are left alone.
- **Encryption first.** `ircs://` connects with TLS, on port 6697 unless the link gives another. `irc://` connects with TLS too, at Vela's own address for a network it knows, or on port 6697. Only when that fails on a server Vela doesn't know to take TLS, and you choose **Connect Without Encryption** in Quick Connect, does it connect without: to the link's server and port, 6667 without one. On a network you've added, Vela connects as you set it up.
- **Names are checked** as a `vela://` link's are: one that's too long, or has spaces, commas, control characters or direction overrides, makes the link mean nothing.

### What Links Can't Do {#link-safety}

Any web page can open a `vela://` or `irc://` link, so links are limited to showing things:

- **A link never sends a message.** `draft` only fills the message box. It goes after anything you'd already typed there (it never replaces it), and text that starts with `/` is put in as `//…`, so sending it sends it as text rather than running a command. If you're in the middle of typing a command, the text isn't added at all.
- **A link never joins a channel by itself.** `join` opens **Join by Name**, filled in, for you to confirm. (A channel name you <Device mac>click</Device><Device touch>tap</Device> in a message, inside Vela, still joins straight away.)
- **A link never connects by itself.** A channel link or an IRC link to a network you haven't added opens Quick Connect, which connects only when you choose **Connect and Join** (or **Connect**), and always with TLS first. Only an `irc://` link can connect without encryption, and only once the secure connection failed and you choose **Connect Without Encryption**. For a server Vela doesn't know, Quick Connect names the network by the server's address and says Vela doesn't know it, so a link can't pass one server off as a network you trust.
- **A link never hands anything back** to the page or app that opened it.
- **A link Vela can't follow does nothing** but bring Vela forward with a short note saying why: an unknown channel, a name on several networks, a parameter it doesn't know (such as a tracking tag a site added) or one given twice, or a value that's too long or has control characters in it.
- **The same link opened again within a second is ignored,** so a page can't pile up windows by opening it over and over.

Text from a link loses anything that could hide what you'd be sending: IRC formatting codes, other control characters and direction overrides.

::: tip Vela Dev
Development builds of Vela answer `vela-dev://` links instead, so a `vela://` link always opens the Vela you use every day. On a Mac, only one app opens `https://velairc.app/join/` links; see [Troubleshooting](/help/troubleshooting#channel-links-open-the-browser).
:::

::: device mac
You can try a link as Vela starts with `--open-url`, the way every link goes (for tests and screenshots): `open -a Vela --args --demo --open-url "https://velairc.app/join/?server=irc.libera.chat&channel=%23vela"`.
:::

## AppleScript <Badge text="Mac" /> {#applescript}

AppleScript is the Mac's. On iPhone and iPad, use [Vela's actions in Shortcuts](/guide/siri-shortcuts#shortcuts) instead.

Vela has an AppleScript dictionary: click **Open Dictionary** in **Settings → Integrations**, or open **Script Editor**, choose **File → Open Dictionary…** and pick Vela, to browse it. Scripts can run from Script Editor, the terminal (`osascript`), the Shortcuts app's **Run AppleScript** action, Alfred workflows and Raycast script commands.

The first time an app sends Vela a command, macOS asks: "“Raycast” wants access to control “Vela”." Click **Allow**. You can change your mind in **System Settings → Privacy & Security → Automation**. Because you're asked, scripts can do things links can't, like sending messages.

### Networks and Conversations

```sh
osascript -e 'tell application "Vela" to get name of every network'
# Libera.Chat, OFTC

osascript -e 'tell application "Vela" to get name of every conversation of network "Libera.Chat"'
# #vela, #swift, marisol
```

The **application** has:

| Term | What it is |
| --- | --- |
| `networks` | Your networks, in sidebar order. |
| `conversations` | Every channel and private conversation, in sidebar order. |
| `unread conversations` | The ones with something unread (muted ones only when they mention you). |
| `current conversation` | The channel or private conversation you're looking at, or `missing value` (a network console, or nothing). |
| `scripting version` | The dictionary's version, an integer (now 1). It goes up only when a change could break scripts, the Alfred workflow or the Raycast extension; new terms never change it. |
| `version` | Vela's own version, such as `"1.5.0"`. |

A **network** has `id` (its UUID, which never changes), `name`, `connected` (true or false), `nickname` (your nick there) and its `conversations`.

A **conversation** has:

| Property | What it is |
| --- | --- |
| `id` | Its id, `<network id>/<name in lowercase>`. It never changes, and `vela://open?id=` takes it. |
| `name` | `#vela`, or the other person's nick. |
| `network name`, `network` | Its network, by name and as an object. |
| `kind` | `channel` or `private conversation`. |
| `unread count`, `mention count` | What you haven't read, counted from where you last read, as Siri counts it. In a private conversation every new message is a mention. |
| `joined` | Whether you're in the channel (private conversations always are). |
| `muted`, `topic` | Whether it's muted, and the channel's topic. |

Name a conversation by its name, with or without its `#` (`conversation "#vela"`), by its name on a network (`conversation "#vela" of network "Libera.Chat"`) or by its id (`conversation id "…"`). A name alone means the one on the network you're looking at, or else on the first network in the sidebar that has it, so name the network when you're in channels with the same name on several. AppleScript's own filters work too:

```applescript
tell application "Vela"
    -- What's waiting, as "name (network): count" lines.
    set report to {}
    repeat with c in (get unread conversations)
        set end of report to (name of c) & " (" & (network name of c) & "): " & (unread count of c)
    end repeat
    return report
end tell
```

```sh
osascript -e 'tell application "Vela" to get name of conversations whose mention count > 0'
osascript -e 'tell application "Vela" to get {id, name} of current conversation'
```

### Commands

| Command | What it does |
| --- | --- |
| `show` *conversation* | Brings Vela to the front, showing the conversation. |
| `send message` *text* `to` *conversation* | Sends the text. [More below](#sending). |
| `draft message` *text* `to` *conversation* | Shows the conversation with the text added to its message box, after anything already there, as a [`draft` link](#link-safety) does: up to 4,000 characters, and text that starts with `/` goes in as `//…`. Nothing is sent. |
| `join` *text* [`on` *network*] [`key` *text*] | Joins a channel (adding `#` if you leave it out) without switching to it, and returns it once the server says you're in, or after a few seconds. Without a network: the one you're looking at, or the only one you're connected to. |
| `catch up` [*conversation*] | Brings Vela to the front with the conversation's Catch Me Up card. Without one, the unmuted conversation with the most unread messages; with nothing unread, it does nothing. |
| `open recap` [*conversation or network*] [`person` *text*] [`span` *span*] | Opens a Recap: the conversation, else the network, else every network. With a `person`, a conversation's Recap covers its whole network. Spans: `since unread` (the default), `last half hour`, `last hour`, `last four hours`, `today`, `last day`, `last three days`, `last week`. |
| `mark read` *conversation* | Marks everything in it read. |
| `mark all read` | Marks every channel and conversation read, and returns how many had something unread. |
| `search` *text* [`on` *conversation or network*] | Brings Vela to the front with message search open on the words. |
| `set away` [*text*] | Marks you away on every network you're connected to, like `/away`, and returns their names. Without text, your away message is "Away". |
| `set back` | Marks you back, like `/back`, and returns the networks' names. |

```sh
osascript -e 'tell application "Vela" to show conversation "#vela" of network "Libera.Chat"'
osascript -e 'tell application "Vela" to draft message "Back in 5" to conversation "#vela"'
osascript -e 'tell application "Vela" to join "#swift" on network "Libera.Chat"'
osascript -e 'tell application "Vela" to catch up conversation "#vela"'
osascript -e 'tell application "Vela" to open recap network "Libera.Chat" person "marisol" span today'
osascript -e 'tell application "Vela" to mark read conversation "#vela"'
osascript -e 'tell application "Vela" to mark all read'
osascript -e 'tell application "Vela" to search "release notes" on network "Libera.Chat"'
osascript -e 'tell application "Vela" to set away "In a meeting"'
osascript -e 'tell application "Vela" to set back'
```

### Sending Messages {#sending}

```sh
osascript -e 'tell application "Vela" to send message "Deploy finished ✅" to conversation "#ops" of network "Libera.Chat"'
```

`send message` follows the message box's rules:

- **Plain text only.** Text that starts with `/` is sent as it is; it's never run as a command.
- **Only to a channel you're in, or a private conversation you have open.** It never joins a channel or starts a conversation by itself.
- **Long text is split** into IRC messages the way the message box splits it, and goes out at the network's pace, like everything you send.
- **More than 3 lines needs saying so**, as the message box asks before sending a paste that long: add `allowing multiple lines true`. Blank lines don't count. One command sends at most 50 IRC messages.
- If the network is still connecting (the script just opened Vela, say), Vela waits up to 10 seconds for it.

### Errors

When a command can't do what it's asked, the script gets an error with a message saying why and one of these numbers:

| Number | Meaning |
| --- | --- |
| -1728 | There's no such network or conversation. |
| 1001 | More than one network has that name, you have several networks and didn't say which, or the command was given more than one conversation. |
| 1002 | You're not connected to the network (or to any). |
| 1003 | You're not in that channel. |
| 1004 | There's nothing to send (or search for). |
| 1005 | Too many lines without `allowing multiple lines true`, more than 50 IRC messages, a draft over 4,000 characters, or a search over 500. |
| 1006 | A network console takes commands, not messages. |
| 1007 | Catch Me Up or Recap is turned off in Settings. |
| 1008 | The model Catch Me Up uses can't run: Apple Intelligence isn't available, and Catch Me Up isn't set to [a model of your own](/guide/ai-models). |
| 1009 | That isn't a channel name. |
| 1010 | Vela isn't ready yet. Try again in a moment. |

Anything else comes back with AppleScript's usual numbers. A command sent while Vela is still opening waits until your networks and conversations are back, then runs. A script that opens Vela and reads its networks or conversations straight away gets them all; their unread counts may still be catching up for a moment.

```applescript
tell application "Vela"
    try
        send message "hi" to conversation "#vela"
    on error message number code
        if code is 1003 then join "#vela"
    end try
end tell
```

### For Alfred and Raycast {#alfred-raycast}

Vela has its own [Alfred workflow and Raycast extension](/guide/alfred-and-raycast). If you're writing your own, or a script command:

- **Keep ids, not names.** A conversation's `id` never changes, works in `conversation id "…"` and in `vela://open?id=`, and can't be ambiguous.
- **Use links to show, AppleScript to act.** A quicklink like `vela://open?network=Libera.Chat&channel=%23{query}` needs no permission. Sending, joining and reading lists need AppleScript.
- **Asking is cheap.** Reading networks, conversations and their counts goes through what Vela has open, never its database, so a script filter can ask on every keystroke.
- **Check `scripting version`** if you share your script. It's 1 today, and it only goes up when a term your script uses might be renamed, removed or behave differently, so a script can say "Update Vela" or "Update this script" instead of failing halfway.

## Message Search {#message-search}

Vela can search your messages, in [Search or Commands](/guide/command-palette#search-or-commands): the field in the <Device mac ipad>title bar (or a magnifying glass, where the title bar is short of room or has tabs in it)</Device><Device iphone>magnifying glass at the top of the conversation</Device>, where typing searches messages and <kbd>></kbd> first lists commands instead. These all open it on your messages:

::: device mac
- the **Search or Commands** field itself: click it, or press <kbd>⌘F</kbd> (**Edit → Search Messages…**);
- **Go: Search Messages…** among the [commands](/guide/command-palette#run-a-command);
- `vela://search`, AppleScript's `search` and Alfred's [`vsearch`](/guide/alfred-and-raycast#alfred-keywords);
- the [Search Messages](/guide/siri-shortcuts#shortcuts) action, and Spotlight's [Search in Vela](/guide/siri-shortcuts#spotlight-actions).
:::

::: device iphone
- the **magnifying glass** in the conversation's title bar (**Search Messages** in its **More** menu, when the buttons fold into one);
- with a keyboard, <kbd>⇧⌘P</kbd>, which opens it on commands: one <kbd>Backspace</kbd> takes it to your messages (<kbd>⌘F</kbd> is the Mac's: on iPhone and iPad it's the system's Find);
- **Go: Search Messages…** among the [commands](/guide/command-palette#run-a-command): touch and hold the conversation's name and choose **Commands…**;
- `vela://search`, the [Search Messages](/guide/siri-shortcuts#shortcuts) action, and Spotlight's [Search in Vela](/guide/siri-shortcuts#spotlight-actions).
:::

::: device ipad
- the **Search or Commands** field in the title bar. At the largest text sizes, where the title bar is short of room, and with tabs in the title bar, a **magnifying glass** takes the field's place; in a window too narrow for the panes side by side, the title bar is iPhone's, with the magnifying glass (and **Search Messages** in its **More** menu);
- with a keyboard, <kbd>⇧⌘P</kbd>, which opens it on commands: one <kbd>Backspace</kbd> takes it to your messages (<kbd>⌘F</kbd> is the Mac's: on iPhone and iPad it's the system's Find);
- **Go: Search Messages…** among the [commands](/guide/command-palette#run-a-command): touch and hold the conversation's name and choose **Commands…**;
- `vela://search`, the [Search Messages](/guide/siri-shortcuts#shortcuts) action, and Spotlight's [Search in Vela](/guide/siri-shortcuts#spotlight-actions).
:::

- **Type some words.** It finds messages that have all of them (capitals and accents don't matter), in your [saved history](/guide/messages-and-layouts#scrollback-and-history) and in what your open channels and conversations have in memory, newest first, up to 100. Without saved history, it searches what's in memory. The results drop down from the field<Device touch> (or, from the magnifying glass, show under the field at the top of the panel)</Device>, after a short pause in your typing.
- **Each result** shows who said it and what, then the channel or conversation, the network and when.
- <Device mac>**Move** with <kbd>↑</kbd> <kbd>↓</kbd> (or <kbd>Page Up</kbd> <kbd>Page Down</kbd>), and press <kbd>Return</kbd> or click a result</Device><Device touch>**Tap a result** (or, with a keyboard, move with <kbd>↑</kbd> <kbd>↓</kbd> and press <kbd>Return</kbd>)</Device> to show the message in its conversation, loading older history to reach it. <Device mac><kbd>Esc</kbd>, or a click outside the list, closes the search.</Device><Device touch>A tap outside the list, or <kbd>Esc</kbd>, closes it.</Device>
- **A link or a script can search one network or conversation.** The line at the top of the results then says where, such as "Messages in #vela".

Network consoles and deleted messages aren't searched. A message whose conversation you've since closed or removed can't be shown; Vela says so.

## Privacy

- Links and scripts run inside Vela, on your device. Nothing goes anywhere but the IRC networks you send messages to.
- Links can't send, join, run commands or read anything back. On a Mac, only apps you've allowed in **Privacy & Security → Automation** can script Vela.
- Opening a channel link or an IRC link sends nothing anywhere: Vela reads it on your device. Nothing connects until you choose **Connect and Join** (or **Connect**) in Quick Connect, and then only to the server it shows, with TLS unless you choose **Connect Without Encryption** for an `irc://` link. (Opening one from a browser loads velairc.app's page first; see [Privacy](/help/privacy#channel-links).)
