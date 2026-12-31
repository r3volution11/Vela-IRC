---
title: Joining Channels
description: Join IRC channels with Find Channels (⌘J) or /join, share channel links, open irc:// links, use keys, auto-join, start private conversations, and leave, remove, detach, hide or reopen channels.
covers: [automation, bouncers]
---

# Joining Channels

## Join a Channel

- **Find Channels…** searches your networks and channels across IRC, and **Join by Name…** in it asks for a channel's name and an optional key. <Device mac>Open it with <kbd>⌘J</kbd> or **File → Find Channels…**, from the sidebar's **+** menu, or from a network's right-click menu.</Device><Device touch>Open it from the **+** menu at the bottom of the sidebar, or touch and hold a network; with a keyboard, <kbd>⌘J</kbd>.</Device> To browse by what you're into, use **Discover**, the compass at the top of the sidebar. See [Finding channels](/guide/finding-channels).
- **Type `/join #channel`** in the message field. You can join several at once with `/join #one,#two` and pass keys with `/join #secret hunter2`. In a channel you've left, `/join` on its own joins it again, with its saved key.

Vela selects the channel as soon as you join. Channel names start with `#` on almost every network; Vela adds it in Join by Name if you leave it out.

## Share a Channel {#share}

::: device mac
Right-click a channel in the sidebar, the tabs or the channel's title bar and choose **Copy Link**.
:::

::: device touch
Touch and hold a channel in the sidebar or the tabs, or the channel's name at the top of the conversation, and choose **Copy Link**, or **Share…** to send the link with Messages, Mail or any app that shares.
:::

Discover and Find Channels have the same in their channels' menus.

The link looks like this:

```text
https://velairc.app/join/?server=irc.libera.chat&channel=%23vela
```

- **With Vela,** the link opens it. On a network you've added, it shows the channel, or offers to join it with **Join by Name** filled in. On a network you haven't, it opens [Quick Connect](/guide/finding-channels#joining), which connects only when you <Device mac>click</Device><Device touch>tap</Device> **Connect and Join**.
- **Without Vela,** the page says what the channel is and how to get Vela, with an **Open in Vela** button.
- **A link in a message** opens in Vela too, not in your browser.

The link names the network's server, not its name: Vela works out which network it is. For a network Vela doesn't know, Quick Connect shows the server's address, so you can check it's the one you expect. Vela always connects with TLS.

A link never gives your bouncer's address: through soju, it's the network the bouncer connects to; through ZNC, which doesn't say, it's the network Vela knows by its name. Where there's no address to give (ZNC on a network Vela doesn't know, or a network you connect to without TLS that Vela doesn't know), there's no **Copy Link**. Private conversations and server consoles have no link either.

For the link format, see [Channel Links](/guide/automation#channel-links).

## IRC Links {#irc-links}

Web pages and channel lists such as [erkstats.info](https://erkstats.info) link to channels with `irc://` and `ircs://` links:

```text
ircs://irc.libera.chat:6697/#linux
irc://irc.oftc.net/#debian
```

Vela opens them, from a web page, another app or a message, the way it opens a [channel link](#share):

- **On a network you've added,** it shows the channel, or offers to join it with **Join by Name** filled in, with the channel's key when the link gives one (`?key=`).
- **On a network you haven't,** it opens [Quick Connect](/guide/finding-channels#joining), which connects only when you <Device mac>click</Device><Device touch>tap</Device> **Connect and Join**. For a server Vela doesn't know, Quick Connect shows its address, to check.
- **A link to a network,** without a channel, such as `ircs://irc.libera.chat:6697/`, opens the network's list of channels. For a network you haven't added, Quick Connect says **Connect** instead of **Connect and Join**, and the list opens once you're connected.
- **A link to a person,** such as `ircs://irc.libera.chat/alice,isuser`, opens your private conversation with them. Nothing is sent until you write.

**Vela connects with encryption first, always.** An `ircs://` link asks for TLS. An `irc://` link doesn't, but Vela uses TLS anyway: at the address it knows for that network, or on port 6697 of the server. If that doesn't work on a server Vela doesn't know to take TLS, Quick Connect says it couldn't make a secure connection and offers **Connect Without Encryption**, to the server and port the link gives (6667 without one). It says first that messages and passwords are then sent unencrypted, your account's password too if you've entered one: nothing goes out unencrypted unless you choose it. An `ircs://` link or a velairc.app link never offers it. Once you've chosen it, the network connects without encryption from then on, and Vela doesn't try the secure connection again, unless the server itself asks for TLS with a [Strict Transport Security](/guide/adding-a-network#server) policy. To go back to TLS, turn on **Use TLS** in **Edit Network…**.

::: device mac
**Settings → Integrations → IRC Links** says which app opens IRC links on your Mac. If it's another IRC app, remove it if you don't use it anymore (and empty the Trash), or see [Open IRC Links in Vela](/guide/integrations#open-irc-links-in-vela): macOS doesn't let Vela make itself the one.
:::

::: device touch
When another IRC app on your iPhone or iPad opens IRC links too, iOS chooses which one does, and there's no setting for it: remove the other app if you don't use it, and Vela opens them. IRC links in Vela's own messages always open in Vela.
:::

**Copy Link** still gives the velairc.app link, which works for anyone, with Vela or not; its page offers an `ircs://` link for other IRC apps. For the format Vela reads, see [IRC Links](/guide/automation#irc-links).

## Join Automatically

To join a channel every time you connect, add it to the network's **Channels** list: <Device mac>right-click</Device><Device touch>touch and hold</Device> the network, choose **Edit Network…** and add it under **Channels**, with its key if it has one. Keys are stored in your Keychain.

Vela also remembers channels you had open and rejoins them after a reconnect. Leaving a channel with `/part` (or **Leave Channel**) stops that: it also takes the channel off the network's **Channels** list, and joining it again puts it back where it was, with its key. **Remove Channel…** takes it off the list for good.

**Rejoining is quiet.** When Vela joins a channel again by itself, after a reconnect (a dropped connection, <Device mac>your Mac waking up</Device><Device touch>a connection that closed while Vela was in the background</Device>, a network change) or as Vela starts, the channel doesn't fill up with your own join and its topic each time. The topic shows only when it changed while you were away, or when Vela doesn't know it yet, as after it starts. The network's console still has the connection's messages, such as "Disconnected" and "Connected as…". A channel you join yourself, with `/join`, **Join Channel**, a link, Find Channels or Quick Connect, shows your join as before, and so does everyone else's.

**A note marks what may be missing.** Without a bouncer, and on a server without chat history, nothing said while Vela was disconnected can be fetched. So each channel Vela was in says so once it's back, with how long Vela was away: "Reconnected after 2 minutes; messages from then may be missing". It counts from when the connection closed<Device touch>, or, for one that closed while iOS had Vela suspended, from when Vela was suspended, since when the server let it go isn't known</Device>. A channel that wasn't back yet when the connection dropped again counts from the first drop. Through a [bouncer](/guide/bouncers), or on a server with chat history, Vela fetches what you missed instead, and the channel shows only that.

Through a bouncer, the bouncer rejoins your channels for you. ZNC forgets the channels that aren't saved in its config when it restarts, so Vela joins any ZNC comes back without; soju keeps them all, so one it comes back without was left on purpose and stays left. See [Rejoining Channels](/guide/bouncers#rejoining-channels).

## Private Conversations

To message someone privately:

- Type `/query nick` (or `/query nick hello!` to say something straight away), or `/msg nick hello!`.

::: device mac

- Double-click their name in the [member list](/guide/member-list), or right-click it and choose **Message**.
- Hover one of their messages, click **…** and choose **Message nick**.

:::

::: device touch

- Double-tap their name in the [member list](/guide/member-list), or touch and hold it and choose **Message**.
- Touch and hold one of their messages and choose **Message nick**.

:::

Conversations appear under the network in the sidebar, after its channels.

## Arrange Channels and Conversations

New channels and conversations go at the end of their network's list.

::: device mac
Drag them into any order in the sidebar, rail or tabs. To go back to alphabetical order, right-click the network and choose **Sort Channels A–Z**. See [Arranging networks and channels](/guide/the-window#arranging-networks-and-channels).
:::

::: device touch
To move one, touch and hold it and choose **Move Up** or **Move Down** (**Move Left** or **Move Right** with tabs). To go back to alphabetical order, touch and hold the network and choose **Sort Channels A–Z**.
:::

Channels stay above conversations, and each moves within its own group. Moving channels also reorders the network's auto-join list.

## Leave or Remove

<Device mac>Right-click</Device><Device touch>Touch and hold</Device> a channel in the sidebar or tabs:

- **Leave Channel** parts the channel but keeps it in the list, dimmed, with its history. It comes off the network's auto-join list too, so it stays left when you reconnect. **Join Channel** rejoins it and puts it back on the list where it was, with its key.
- **Remove Channel…** leaves the channel if you're in it and takes it out of the list. It also comes off the network's auto-join list, and its key comes out of your Keychain. If you [save message history](/guide/messages-and-layouts#scrollback-and-history), its messages stay in it on disk.

A tab's **×**<Device mac> (or a middle-click)</Device> leaves and removes a channel in one step, like **Remove Channel…**. For a private conversation, **×** and **Close Conversation** close it. <Device mac><kbd>⌘W</kbd> does the same for the selected channel or conversation, with tabs or the sidebar; the **File** menu item says what it will do.</Device><Device iphone>With a keyboard, <kbd>⌘W</kbd> does the same for the channel or conversation you're in, and with Settings or the image viewer open, it closes that.</Device><Device ipad>With a keyboard, <kbd>⌘W</kbd> (**File → Close Tab**) does the same for the selected channel or conversation, with tabs or the sidebar; the menu bar's item says what it will do. With Settings or the image viewer open, it closes that (the item says **Close Settings** or **Close Image**), and with another sheet open, it leaves the conversation behind it alone.</Device>

You can also type `/part` (or `/leave`, optionally with a reason) to leave, and `/close` (or `/wc`) to remove. [Search or Commands](/guide/command-palette#run-a-command) has **Leave**, **Join** and **Remove** for the selected channel.

Through a bouncer, leaving works differently: the bouncer stays in the channel. See [Through a bouncer](#through-a-bouncer) below.

### Asking First

<Screenshot src="/screenshots/settings-channels.webp" alt="Settings → Networks: the list of networks, the Connection section, then the Channels section with Ask before leaving a channel and Ask before removing a channel on, and Closing a channel removes it from the bouncer off" caption="The Channels section of Settings → Networks." />

Vela asks before you leave or remove a channel, including with a tab's **×**<Device mac>, and the sheet has a **Don't ask again** checkbox</Device>. To turn either question back on or off, use **Ask before leaving a channel** and **Ask before removing a channel** in **Settings → Networks → Channels**, or set `channels.confirmLeave` and `channels.confirmRemove` in [settings.json](/reference/settings#channels). `/part` and `/close` never ask, and closing a conversation or hiding a channel doesn't either.

### Changed Your Mind?

::: device mac

- **Edit → Undo** (<kbd>⌘Z</kbd>) right after leaving, removing, hiding or closing puts it back: a channel you left is joined again (and goes back on the auto-join list), and a removed or hidden channel or closed conversation returns where it was. **Redo** (<kbd>⇧⌘Z</kbd>) does it again. If you've typed since, <kbd>⌘Z</kbd> undoes the typing first.
- **File → Reopen Closed Channel** (<kbd>⇧⌘T</kbd>) brings back the channel you removed or hid, or the conversation you closed, last. When that's a conversation, the menu says **Reopen Closed Conversation**. Press it again to go further back.
- **File → Recently Closed** lists the last 20, newest first. Choose one to reopen it.

:::

::: device touch

- **Undo**, in the notice that shows for a few seconds after you leave, remove, hide or close one, puts it back: a channel you left is joined again (and goes back on the auto-join list), and a removed or hidden channel or closed conversation returns where it was. With the on-screen keyboard down, swiping left with three fingers, or shaking your <Device iphone>iPhone</Device><Device ipad>iPad</Device> (with **Shake to Undo** on, in **Settings → Accessibility → Touch**), does the same, and so does <kbd>⌘Z</kbd> with a keyboard (<kbd>⇧⌘Z</kbd> does it again). If you've typed in the message box since, <kbd>⌘Z</kbd> undoes the typing first.
- **Reopen Closed Channel**, in [Search or Commands](/guide/command-palette#run-a-command), brings back the channel you removed or hid, or the conversation you closed, last. Choose it again to go further back.
- The palette also has a command for each of the last 20, such as **Reopen #vela (Libera.Chat)**, or **Show** for a hidden channel.

:::

::: device ipad
With a keyboard, the menu bar's **File** menu has **Reopen Closed Channel** (<kbd>⇧⌘T</kbd>) and **Recently Closed** too.
:::

A reopened channel comes back in its old place, muted or not, with the **New** line where you left off. It goes back on the auto-join list with its key, and Vela joins it again. Offline, it's joined when you connect. A hidden channel comes back still detached. <Device mac>Search or Commands has **Reopen Closed Channel** and a **Reopen** (or **Show**) command for each one too. </Device>Vela forgets the list when it quits.

### Through a Bouncer

On a network that goes through a bouncer (ZNC or soju), the bouncer stays in your channels for you, so leaving a channel in Vela doesn't have to mean leaving it on IRC:

- **Leave Channel**<Device mac>, a tab's **×**, a middle-click and <kbd>⌘W</kbd></Device><Device touch>, a tab's **×** and <kbd>⌘W</kbd> with a keyboard</Device> **detach** the channel. The bouncer stays in it and keeps its history, but stops sending it to Vela, and Vela shows it dimmed, "detached". It stays detached when you quit and reopen Vela. Vela asks first while `channels.confirmLeave` is on: "Leave #vela? Your bouncer stays in the channel and keeps its history; join it again to catch up."
- **Join Channel** on a detached channel reattaches it, and the bouncer plays back what you missed.
- **Hide Channel** (or **×** or <kbd>⌘W</kbd> again) takes a detached channel out of the list, and the bouncer keeps it, detached. See [Hidden channels](#hidden-channels).
- **Remove Channel…** parts the channel, so the bouncer leaves it and forgets it too, and takes it out of the list.
- `/part` really parts, even through a bouncer, so the bouncer forgets the channel. To leave it only in Vela, use **Leave Channel**.

To make a tab's **×**<Device mac>, a middle-click</Device> and <kbd>⌘W</kbd> remove channels from the bouncer instead, turn on **Closing a channel removes it from the bouncer** in **Settings → Networks → Channels** (`channels.bouncerCloseRemoves` in [settings.json](/reference/settings#channels)). **Leave Channel** in the menu still detaches.

If the bouncer sends a message from a detached channel (soju passes on mentions, for example), it counts as unread or as a mention, and the channel stays detached. If the bouncer doesn't confirm a detach, Vela says so in the network's console and keeps you in the channel. It never parts instead.

If you're disconnected from the bouncer when you detach or remove a channel, Vela tells the bouncer after your next connection, even if you quit Vela in between. Joining a channel you left or detached sends a join to the bouncer.

### Hidden Channels

A hidden channel is out of the tabs, sidebar and rail, but still on your bouncer, detached, keeping its history. Messages the bouncer passes on from it never bring it back by themselves. If you [save message history](/guide/messages-and-layouts#scrollback-and-history), they're kept for when you show it; either way, joining it again catches up from the bouncer. It stays hidden when you quit and reopen Vela. To get it back:

- <Device mac>**Edit → Undo** (<kbd>⌘Z</kbd>) right after hiding it, or **File → Reopen Closed Channel** (<kbd>⇧⌘T</kbd>).</Device><Device touch>**Undo** in the notice right after hiding it (or <kbd>⌘Z</kbd> with a keyboard), or **Reopen Closed Channel** in Search or Commands.</Device>
- <Device mac>Right-click</Device><Device touch>Touch and hold</Device> the network, choose **Edit Network…**, and under **Hidden Channels** <Device mac>click</Device><Device touch>tap</Device> **Show** (back in the list, still detached) or **Join** (back, and joined).
- In [Search or Commands](/guide/command-palette#run-a-command)<Device mac> (<kbd>⇧⌘P</kbd>)</Device>, choose **Show #channel (Network)**.
- Type `/join #channel`.

## The Server Console

Each network has a console (<Device mac>click</Device><Device touch>tap</Device> the network's name in the sidebar) showing server messages, `/whois` replies and errors. You can type commands there, but not chat, because there's no channel to send to. Anything unrecognized is sent to the server as typed, so commands like `/list` and `/motd` work.
