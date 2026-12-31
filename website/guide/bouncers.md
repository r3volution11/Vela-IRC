---
title: Connecting Through a Bouncer
description: Connect Vela to a ZNC or soju IRC bouncer, including the ZNC password format, TLS and self-signed certificates, soju network discovery, chat history, and leaving channels on the bouncer, detached.
covers: [joining-channels, ircv3, background]
---

# Connecting Through a Bouncer

A bouncer stays connected to IRC for you, so you keep receiving messages while Vela isn't: while your Mac is asleep, or while Vela is in the background on your iPhone or iPad. Vela has first-class support for the two most popular ones, **[ZNC](https://znc.in)** and **[soju](https://soju.im)**.

::: device mac
Add the bouncer like any other network (<kbd>⇧⌘N</kbd>), with your bouncer's address and port, and set **Bouncer → Type** to ZNC or soju.
:::

::: device touch
Tap **+** at the bottom of the sidebar, choose **Add Network…**, then **Through a Bouncer**. See [Adding One on iPhone and iPad](#adding-one-on-iphone-and-ipad).
:::

## Why a Bouncer? {#why-a-bouncer}

Without a bouncer, you're in a channel only while Vela is connected to it. Whatever's said while you're away is missed, and people who message you get no answer.

That matters most on iPhone and iPad. iOS and iPadOS give an app only a short while in the background, and then suspend it: about 25 seconds after you switch to another app or lock the screen, Vela stops running until you come back. Its connections stay open meanwhile, but a suspended Vela can't answer the server, which lets it go after a few minutes, and nothing notifies you of what's said (see [When You Leave Vela](/guide/getting-around#background)). A bouncer is a small server that stays in your channels all the time and keeps what's said. When Vela comes back, it catches up from the bouncer: the conversations fill in, the New line marks where you stopped, and mentions go in [Activity](/guide/activity). With soju or Ergo, what you read on one device is read on the others too (see [What You've Read](#read-markers)).

On the Mac, a bouncer helps whenever your Mac sleeps or is off.

You can run your own bouncer on any server that's always on, such as a small rented one. [soju](https://soju.im) is the easiest to set up, and [ZNC](https://wiki.znc.in/ZNC) is the longest established.

Or let someone host one for you. These run soju, so Vela finds your networks on its own and fills in your history:

- **[IRC Today](https://irctoday.com)**: a free plan for Libera.Chat, and paid plans for every network with longer history.
- **[chat.sr.ht](https://man.sr.ht/chat.sr.ht/)**: comes with a paid [SourceHut](https://sourcehut.org/pricing/) account.
- **[pico.sh](https://pico.sh/bouncer)**: part of its pico+ plan.

Vela isn't connected to these services. Check their plans and terms for what they keep and for how long.

### Adding One on iPhone and iPad <Badge text="iPhone & iPad" /> {#adding-one-on-iphone-and-ipad}

Tap **+** at the bottom of the sidebar and choose **Add Network…**. Vela asks how it should connect. Choose **Through a Bouncer** for **Connect a Bouncer**, a short form: soju or ZNC, the bouncer's address and port, **Use TLS**, and your username and password on it (for ZNC, the username is `username/network`, such as `alice/libera`). **Add Bouncer** adds it and connects. **Show All Settings** opens the full form, with everything a network can set, and **Back** goes back to the choice. **Directly to a Network** opens the full form for a network without a bouncer. On the first launch, **Set Up a Bouncer…**, beside **Continue** on [Choose a Nickname](/guide/first-launch#choose-a-nickname), opens **Connect a Bouncer** straight away.

<Screenshot src="/screenshots/ios/iphone-add-bouncer.webp" device="iphone" alt="Connect a Bouncer on iPhone: the Bouncer section with soju and ZNC, Address, Port and Use TLS, then the Login section with Username and Password, Show All Settings, and the buttons Back, Cancel and Add Bouncer" caption="Connect a Bouncer, the short form for a bouncer." />

## ZNC

ZNC uses **one connection per IRC network**, so add one Vela network for each network on your ZNC (for example "Libera via ZNC" and "OFTC via ZNC").

### Logging In

Use either method. Both tell ZNC which user and which network you want.

- **Server password** (the classic way): set **Authentication → Method** to **Server password** and enter

  ```text
  username/network:password
  ```

  For example `alice/libera:hunter2`, where `libera` is the network's name in ZNC.
- **SASL PLAIN**: set **Account** to `username/network` (for example `alice/libera`) and **Password** to your ZNC password. If ZNC turns it down, Vela stops connecting and says so, rather than trying again and again: see [When the network turns your login down](/guide/adding-a-network#login-turned-down).

### TLS and Certificates

Match Vela's settings to your ZNC listener:

- **Your listener uses SSL/TLS** (`SSL = true` in ZNC): leave **Use TLS** on.
- **ZNC uses a self-signed certificate** (the default when ZNC generates its own `znc.pem`): also turn on **Allow invalid certificates**. Otherwise the connection fails certificate validation.
- **Your listener is plain text**: turn **Use TLS** off. Only do this on a network you trust, because your password is then sent unencrypted.

The port is whatever you configured for the listener in ZNC; it's often not 6697.

### What Vela Does with ZNC

- **Playback.** If ZNC's `playback` module is loaded, Vela asks for only the messages it hasn't seen yet each time it connects, so nothing is shown twice. After a restart with **Save message history** off (the default for new installs), that's everything ZNC has kept, since Vela keeps messages only in memory.
- **What you missed counts as unread.** Messages ZNC replays that are newer than where you stopped reading count in the unread and mention badges, put the **New** line above them, and can be summarized with [Catch Me Up](/guide/apple-intelligence#catch-me-up). They never pop up notifications or play sounds, but mentions among them go in [Activity](/guide/activity). A channel Vela has never had open starts counting from when it first joins it, so its older history stays read. The same goes for history from soju or any server with chat history.
- **Your own messages from other clients.** With `self-message`, messages you send from another client connected to the same ZNC appear in Vela too. Vela and your other clients can stay connected at the same time.
- **Accurate timestamps** with `server-time`.
- **Channels.** ZNC rejoins your channels itself, so Vela doesn't send its own joins. ZNC forgets a channel you joined from a client when it restarts, unless the channel is saved in ZNC's config: its `chansaver` module, loaded in new ZNC setups, saves the channels you join, and **Save to config** in its web admin saves one. Vela then joins it again itself. See [Rejoining Channels](#rejoining-channels). The **Channels** list in the network editor is only used for direct connections.
- **Leaving a channel detaches it.** **Leave Channel** and a tab's **×**<Device mac> (or a middle-click)</Device> send `/msg *status detach #channel`: ZNC stays in the channel and keeps buffering it, and Vela shows it dimmed. **Join Channel** reattaches it, and Vela asks the `playback` module for what you missed. See [Leaving channels through a bouncer](#leaving-channels-through-a-bouncer).
- **Talking to ZNC.** Send commands to ZNC's modules as usual, for example `/msg *status help`.

::: info Reactions, replies and typing
These need IRCv3 message tags. Some bouncers, including older ZNC versions, don't pass them through. Vela notices and hides the reaction and reply buttons on those connections.
:::

## soju

soju uses **one connection for all your networks**. Add it once:

1. Enter your soju server's address and port.
2. Set **Authentication → Method** to **SASL PLAIN**, with your soju username as the **Account** and your soju password.
3. Set **Bouncer → Type** to **soju** and <Device mac>click</Device><Device touch>tap</Device> **Add Network**.

::: device touch
**Through a Bouncer** asks for the same in its short form, with **soju** already chosen: see [Adding One on iPhone and iPad](#adding-one-on-iphone-and-ipad).
:::

Vela connects, asks soju for your networks, and adds each one under the bouncer in the sidebar, with its own channels and history. Networks you add or remove on soju (for example with `/msg BouncerServ network create`) appear and disappear in Vela automatically. The bouncer entry itself only shows its server console. With [tab stacks](/guide/tab-stacks#the-network-row), it has no tab beside its networks', and **Next Network** and **Previous Network** pass it by.

The bouncer's networks always stay under it.

::: device mac
Drag them to change their order there, or drag the bouncer to move it and its networks together. See [Arranging networks and channels](/guide/the-window#arranging-networks-and-channels).
:::

::: device touch
To change their order there, touch and hold one and choose **Move Network Up** or **Move Network Down**. Moving the bouncer the same way takes its networks with it.
:::

Each network provided by soju uses the bouncer's server, identity and login: if soju turns the login down, the bouncer and its networks stop connecting until you correct it in the bouncer's settings, and then connect again together (see [When the network turns your login down](/guide/adding-a-network#login-turned-down)). You can still rename it and give it its own perform commands, highlight words, ignore list and auto-connect setting; edit the bouncer to change everything else.

### Just One Network

To use soju the way ZNC works, with one entry for one network and none for the bouncer, log in straight to that network: set **Authentication → Method** to **SASL PLAIN**, with `username/network` as the **Account** (for example `alice/libera`, where `libera` is the network's name on soju), and leave **Bouncer → Type** on **None**. Vela still sees that it's soju, so history, read markers and leaving channels work as described here. Networks you add on soju later don't appear by themselves: add an entry for each.

### History

soju supports `chathistory`, so each time Vela connects it fetches what was said while it was away, in every channel and private conversation, from the newest message it has there. That includes what was said while a connection that dropped without warning (when Wi-Fi goes away, say) still looked connected. People who messaged you while you were away get a conversation, even if you had none with them: Vela asks soju who messaged you since the newest message it has on the network. A conversation you closed opens again only for something new.

Up to 1,000 messages come back for each conversation, or **Messages kept in memory**, if that's fewer. After a longer absence, the newest come first, and scrolling up fetches the rest from soju. With **Save message history** on, if Vela quits before then<Device touch>, or iOS closes it in the background</Device>, the messages in between stay on soju, but after a restart Vela doesn't know they're missing: scrolling up shows what Vela saved before them. Busy channels take turns, a page at a time, so what you type isn't held up behind them. Scrolling up past the oldest message Vela has loads older history from the bouncer.

With **Save message history** off (the default for new installs), Vela keeps messages only in memory, so after a restart it has no messages to go by. Each channel and private conversation then fetches what was said since you stopped reading it, the same way: up to 1,000 messages, the newest first, and the rest as you scroll up. A private conversation you've never read fetches its latest messages, and older ones as you scroll up. (A channel counts as read up to when Vela first joined it.) Vela asks who messaged you since the last time you read anything on that network. See [Scrollback and history](/guide/messages-and-layouts#scrollback-and-history).

### What You've Read {#read-markers}

soju keeps a read marker for each channel and conversation (the IRCv3 `draft/read-marker` extension), so every client you connect agrees on what's read. When you read a channel in Vela, soju hears how far, and your other clients stop counting it as unread. That includes Vela on another device and any other client that supports read markers. When you read it elsewhere, Vela clears its unread count and mentions up to that point, here and in [Activity](/guide/activity).

Vela tells soju when you switch to another channel, when you leave <Device mac>the window</Device><Device touch>Vela</Device>, and every few seconds while new messages arrive in the channel on screen. Ergo keeps read markers too, so the same works when you connect to Ergo directly. Servers without them just keep the unread counts on each device.

### Leaving a Channel Detaches It

**Leave Channel** and a tab's **×**<Device mac> (or a middle-click)</Device> send `/msg BouncerServ channel update #channel -detached true`: soju stays in the channel and keeps its history, and Vela shows it dimmed. **Join Channel** reattaches it, and Vela fetches what you missed. When soju detaches a channel itself (with `-detach-after`), Vela shows it detached too. By default soju passes on mentions from detached channels; they appear in the network's console.

## Rejoining Channels

A bouncer joins Vela into its channels as Vela connects, so Vela doesn't send its own joins. What Vela does about a channel in your list that the bouncer comes back without depends on the bouncer.

**ZNC** forgets a channel you joined from a client when it restarts, unless the channel is saved in its config. So when ZNC comes back without some of your channels, Vela joins those itself, once ZNC has sent its own joins. They rejoin [quietly](/guide/joining-channels#join-automatically), with their keys. Channels you left, detached or hid stay as they are.

- A channel you leave from another client connected to the same ZNC, while Vela is connected, stays left: Vela sees you leave, and doesn't join it again.
- One you leave or detach from another client while Vela isn't connected looks to Vela just like one ZNC forgot, so Vela joins it again when it connects, which reattaches a detached one. To leave it everywhere, leave it in Vela too.

**soju** saves every channel it's in and keeps it through a restart, so a channel it comes back without was left or detached on purpose: from another client, or by soju itself with `-detach-after`. Vela leaves it that way and doesn't join it. Its tab stays, and the message field says **Not in channel — /join to rejoin**: **Join** joins it again, or reattaches it if soju detached it.

## Leaving Channels Through a Bouncer

On a ZNC or soju network, Vela keeps your channels on the bouncer unless you ask it not to:

| You | Vela | The bouncer |
| --- | --- | --- |
| **Leave Channel**, a tab's **×**<Device mac>, a middle-click or <kbd>⌘W</kbd></Device> | Shows the channel dimmed, "detached" | Stays in it, keeps its history, stops sending it to Vela |
| **Join Channel** on a detached channel | Joins it and catches up | Reattaches it and plays back what you missed |
| **Hide Channel**, or **×**<Device mac> or <kbd>⌘W</kbd></Device> on a detached channel | Takes it out of the list | Stays in it, detached |
| **Remove Channel…**, `/close` or `/part` | Parts it (`/part` keeps it in the list, dimmed) | Leaves it and forgets it |

::: device touch
**Leave Channel**, **Join Channel**, **Hide Channel** and **Remove Channel…** are in the channel's menu: touch and hold it in the sidebar or its tab. A tab's **×** shows on iPad with a trackpad or mouse.
:::

- Leaving asks first, while **Ask before leaving a channel** is on: "Leave #vela? Your bouncer stays in the channel and keeps its history; join it again to catch up."
- A detached channel stays detached when you quit and reopen Vela, and so does a hidden one.
- To get a hidden channel back, <Device mac>right-click</Device><Device touch>touch and hold</Device> the network, choose **Edit Network…** and <Device mac>click</Device><Device touch>tap</Device> **Show** or **Join** under **Hidden Channels**, or choose **Show #channel (Network)** in [Search or Commands](/guide/command-palette#run-a-command)<Device mac> (<kbd>⇧⌘P</kbd>)</Device>. <Device mac><kbd>⌘Z</kbd> and **File → Reopen Closed Channel** (<kbd>⇧⌘T</kbd>) bring back one you just hid.</Device><Device touch>**Undo** in the notice that shows for a few seconds (or <kbd>⌘Z</kbd> with a keyboard), and **Reopen Closed Channel** in Search or Commands, bring back one you just hid.</Device>
- A message the bouncer passes on from a detached channel counts as unread, or as a mention, and leaves the channel detached. One from a hidden channel never brings it back; if you [save message history](/guide/messages-and-layouts#scrollback-and-history), it's kept for when you show it.
- If the bouncer doesn't confirm a detach within a few seconds, Vela says so in the network's console and keeps you in the channel. It never parts the channel instead.
- Detached or removed while you weren't connected to the bouncer? Vela tells the bouncer after your next connection, even if you quit Vela in between.
- To make a tab's **×**<Device mac>, a middle-click</Device> and <kbd>⌘W</kbd> remove channels from the bouncer instead, turn on **Settings → Networks → Channels → Closing a channel removes it from the bouncer** (`channels.bouncerCloseRemoves`).

Vela knows a network is a bouncer from **Bouncer → Type** in the network editor. For a network set up without one, it goes by what the server offers when you connect: soju's `soju.im/bouncer-networks`, or ZNC's `znc.in/…` capabilities.

See [Leave or remove](/guide/joining-channels#leave-or-remove) for networks without a bouncer.

## Troubleshooting

See [Can't connect](/help/troubleshooting#cant-connect) for the common causes: TLS on a plain-text port (or the other way around), a self-signed certificate, the ZNC password format, a home network's address used away from home, and firewalls.
