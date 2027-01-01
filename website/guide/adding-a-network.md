---
title: Adding a Network
description: Add an IRC network to Vela, with presets for Libera.Chat, OFTC and others, TLS, SASL or client-certificate login, auto-join channels and perform commands.
covers: [bouncers, background, notifications, report-and-hide]
---

# Adding a Network

::: device mac
Choose **File → Add Network…** (<kbd>⇧⌘N</kbd>), click **+** at the bottom of the sidebar, or go to **Settings → Networks**. The **Add Network** sheet opens.
:::

::: device iphone
Swipe right on the conversation for the sidebar (or tap the sidebar button at the top left), then tap **+** at its bottom and choose **Add Network…**.
:::

::: device ipad
Tap **+** at the bottom of the sidebar and choose **Add Network…**, or with a keyboard, press <kbd>⇧⌘N</kbd>.
:::

::: device touch
With tabs, the **+** at the end of the tab row has it too. Vela asks first how to connect:

- **Through a Bouncer** (recommended) opens a short form for a soju or ZNC bouncer. See [Connecting through a bouncer](/guide/bouncers#adding-one-on-iphone-and-ipad).
- **Directly to a Network** opens the **Add Network** form this page describes.

Each form has **Back**, to choose again. **Add Network…** in **Settings → Networks** opens the **Add Network** form straight away.

<Screenshot src="/screenshots/ios/iphone-add-network.webp" device="iphone" alt="Add a Network on iPhone: “How should Vela connect?” above two cards, Through a Bouncer, marked Recommended, which says a bouncer stays in your channels while Vela is closed, and Directly to a Network, then a What's a bouncer? link and Cancel" caption="On iPhone and iPad, Vela asks how to connect first." />
:::

On the first launch, **Choose a Nickname** has the same two ways in, beside **Continue**: **Set Up a Bouncer…** opens the bouncer form<Device touch> (with **Back** to the choice)</Device>, and **Add a Network…** the **Add Network** form<Device touch>, without asking first</Device>. See [Choose a Nickname](/guide/first-launch#choose-a-nickname).

::: tip The quick way
<Device mac>Click</Device><Device touch>Tap</Device> **Presets** in the top-right corner and choose a network. Vela fills in its address, port 6697 and TLS. With [Your Nickname](#your-nickname) set, leave **Nickname** empty and the network uses it; without it, <Device mac>check the one Vela suggests from your Mac user name</Device><Device touch>type one</Device>. Then <Device mac>click</Device><Device touch>tap</Device> **Add Network**.
:::

Presets are included for **Libera.Chat**, **OFTC**, **Ergo Testnet**, **Rizon**, **EFnet** and **hackint**, with the addresses and ports each network gives on its own website. EFnet's servers use self-signed certificates, so its preset accepts them (**Allow invalid certificates** is on): the connection is still encrypted, but Vela can't verify it's really EFnet. For anything else, fill in the fields yourself. To join a channel you've found on a network you haven't added, [Quick Connect](/guide/first-launch#quick-connect) fills all this in for you.

## Server

| Field | What to enter |
| --- | --- |
| **Name** | What the network is called in the sidebar and tabs. Leave it empty to use the address. |
| **Address** | The server's host name, such as `irc.libera.chat`, or its IP address, such as `203.0.113.10`. An IPv4 address connects on networks with only IPv6 too, as many cellular networks are. |
| **Port** | Usually **6697** for TLS and **6667** without it. Vela switches between the two when you toggle TLS and the port is still a default. |
| **Use TLS** | Encrypts the connection. Leave it on; almost every network supports it. |
| **Allow invalid certificates** | Accepts self-signed or expired certificates. Only turn this on for a server you trust, such as your own bouncer. Anyone between you and the server could otherwise read your messages and passwords. |

If a server advertises a [Strict Transport Security](https://ircv3.net/specs/extensions/sts) policy while you're connected without TLS, Vela switches the network to TLS on the port the server names and reconnects.

## Identity

| Field | What to enter |
| --- | --- |
| **Nickname** | The name people see. It can't contain spaces or `, * ? ! @`, or start with a digit or `- # & : $`. |
| **Backups** | Nicknames to try, in order, if yours is taken. Separate them with commas. When they're all taken too, Vela [asks you for another](/help/troubleshooting#nickname-in-use). |
| **Username** | The "ident" part of your hostmask (`nick!username@host`). Defaults to your nickname. |
| **Real name** | Shown when people look you up with `/whois`. Defaults to your nickname. |

**Leave a field empty to use [Your Nickname](#your-nickname)'s.** Its values show in the empty fields, and the nickname says **From Your Nickname in Settings → Networks**. A network you add this way follows Your Nickname when you change it; fill a field in to give that network its own. Networks you added before 2.0 keep their own values.

Without Your Nickname, the nickname you give your first network becomes it, for the networks after it.

## Your Nickname {#your-nickname}

**Settings → Networks → Your Nickname**, at the top of the pane, is the nickname every network uses unless it has its own: the one you chose on [first launch](/guide/first-launch#choose-a-nickname), or with **Choose a Nickname** on the welcome screen.

| Field | What it is |
| --- | --- |
| **Nickname** | What people see you as. Vela says at once if networks wouldn't take it. |
| **Backups** | More nicknames, tried in order when yours is taken as Vela connects. When they're all taken too, Vela [asks you for another](/help/troubleshooting#nickname-in-use), offering your nickname with "_" added. |
| **Advanced → Username** | The "ident" networks see. Empty, it's made from your nickname. |
| **Advanced → Real name** | Shown when someone looks you up with `/whois`. Empty, it's your nickname. |

Changes apply the next time each network connects. With [iCloud sync](/guide/icloud-sync), Your Nickname syncs with the **Connections and Channels** settings, so your other devices use it too. In settings.json, they're [`identity.nick`](/reference/settings#identity.nick), [`identity.alternateNicks`](/reference/settings#identity.alternateNicks), [`identity.username`](/reference/settings#identity.username) and [`identity.realName`](/reference/settings#identity.realName).

## Authentication

Pick a **Method**:

- **None.** Connect without logging in.
- **SASL PLAIN (account and password).** Log in to your services account (NickServ) while connecting. Recommended for most networks. **Account** defaults to your nickname. A network you added with [Quick Connect](/guide/first-launch#quick-connect) and its **I have an account** login is saved this way, so you change that login here.
- **SASL EXTERNAL (client certificate).** Log in with a TLS client certificate, also called CertFP. <Device mac>Choose a certificate from your Keychain, or click **Import .p12…** and enter the file's password.</Device><Device touch>Tap **Import .p12…**, choose the file in the Files app, enter its password and tap **Import**. After that, it's in the **Certificate** menu.</Device> Add the certificate's fingerprint to your services account first, and keep TLS on.
- **Server password.** Sends a password with `PASS` when connecting. Used by [ZNC](https://znc.in) and some private servers.

Passwords and channel keys are kept in your keychain (and in iCloud Keychain, if you [sync passwords](/guide/icloud-sync)). Client certificates stay in the keychain on this device: they never sync. Everything else is saved to `networks.json`.

### When the Network Turns Your Login Down {#login-turned-down}

With SASL PLAIN or EXTERNAL, Vela logs in before anything else, and never goes on without it. If the network doesn't accept your account and password (or your certificate), or has no logins to offer, Vela stops connecting right there: it doesn't join your channels as someone not logged in, and it doesn't keep trying, not after a while, not after a network change, and not when your Mac wakes or Vela comes back from the background. It says so:

- **Over the network's conversations,** the connection bubble says "Libera.Chat didn't accept your login", with **Edit Network…** to correct it.
- **In the network's console,** after the server's own words, Vela says what happened and how to fix it.
- **In Settings → Networks,** the network shows **Disconnected**, with the reason.

Correct the login with **Edit Network…** and save it: Vela connects again by itself. **Reconnect** (the message field's button, or in the network's menu) tries the same login once more, for when the network's login service was having trouble. On a network that doesn't offer logins as you connect, set **Method** to **None** to connect without logging in. The same goes for a [bouncer](/guide/bouncers) with a SASL login, and for the networks a soju bouncer provides, which log in with it.

### When Vela Doesn't Have Your Password {#password-missing}

A login needs its password on this device. If it isn't in the keychain (it was never entered, or you added the network on another device and iCloud Keychain hasn't brought the password yet), Vela doesn't connect at all, rather than connect without logging you in. The same goes for a server password, such as a bouncer's. The bubble over the network's conversations says "Libera.Chat needs your password", or with [iCloud sync](/guide/icloud-sync) on for passwords, "Waiting for Libera.Chat's password from iCloud", with **Edit Network…**, and the console says why.

Enter the password with **Edit Network…** and save it: Vela connects. If the password is on its way from another device, Vela keeps looking for it and connects by itself once it's there. A password you enter while passwords sync replaces the one on your other devices too.

## Bouncer

Set **Type** to **soju** or **ZNC** if this entry is a bouncer rather than an IRC server. Vela then adjusts how it logs in, rejoins channels and fetches history. See [Connecting through a bouncer](/guide/bouncers).

## Channels

Channels to join after connecting, each with an optional key (password). Vela adds the `#` if you leave it out. When you connect through a bouncer, the bouncer rejoins channels itself, so this list only matters for direct connections.

When you [put the network's channels](/guide/joining-channels#arrange-channels-and-conversations) in a new order, or sort them A–Z, this list follows. Leaving or removing a channel takes it off the list, and joining it again puts it back where it was, with its key. See [Leave or remove](/guide/joining-channels#leave-or-remove).

Channels you join later are remembered too: Vela rejoins the channels you had open unless you left them (with **Leave Channel** or `/part`) or removed them.

Through a bouncer, channels you've hidden are listed under **Hidden Channels**, with **Show** and **Join** for each. See [Hidden channels](/guide/joining-channels#hidden-channels).

## Perform on Connect

Commands to run after connecting, one per line, exactly as you'd type them in the message field. The box never checks spelling, autocorrects or substitutes anything, so what you type is what's sent. For example:

```text
/mode doug +x
/msg ChanServ invite #private-channel
```

::: warning
Perform commands are saved in `networks.json` as plain text. Don't put passwords here; use SASL instead.
:::

## Highlight Words and Ignore List

- **Highlight Words** count as mentions on this network only, in addition to your nickname and the words in **Settings → Notifications**. Like your nick, they notify you, count in mention badges and go in [Activity](/guide/activity). See [Notifications & highlights](/guide/notifications).
- **Ignore List** hides matching people on this network: their messages (the ones already there too), private messages, typing and invitations. Masks use `nick!user@host` with `*` wildcards; a bare nick like `troll` matches any user and host. You can also use `/ignore` and `/unignore`, or **Ignore** in someone's menu. See [Ignore](/guide/report-and-hide#ignore).

## Connection

**Connect automatically** connects this network when Vela opens. It's on by default.

Whether Vela reconnects after a dropped connection<Device mac>, and after your Mac wakes,</Device> is one setting for all networks: **Reconnect automatically** in **Settings → Networks → Connection** ([`connection.autoReconnect`](/reference/settings#connection.autoReconnect)). It's on by default.

::: device touch
On iPhone and iPad, iOS suspends Vela 25 seconds after you switch to another app. With **Keep connections open in the background**, in the same section ([`connection.keepOpenInBackground`](/reference/settings#connection.keepOpenInBackground)), Vela's connections stay open meanwhile, and coming back checks them rather than reconnecting. It's on by default; off, Vela leaves IRC after those 25 seconds and connects again when you come back. See [When You Leave Vela](/guide/getting-around#background) and [Why a Bouncer?](/guide/bouncers#why-a-bouncer)
:::

**Settings → Networks → Channels** decides whether Vela asks before you leave or remove a channel, and whether a tab's **×** removes a channel from a bouncer. See [Leave or remove](/guide/joining-channels#leave-or-remove).

**Settings → Networks → Moderation** sets the ban mask and the default kick reason that bans and kicks use on every network. See [Ban masks](/guide/user-menu#ban-masks) and [Kick reasons](/guide/user-menu#kick-reasons).

## Editing and Removing Networks

::: device mac
Right-click a network in the sidebar, or use the **Network** menu, to **Connect**, **Disconnect**, **Reconnect**, **Edit Network…** or **Remove Network…**. **Settings → Networks** lists them all: double-click one to edit it, right-click it for **Edit Network…**, **Connect** or **Disconnect**, **Reconnect** and **Remove Network…**, or drag it to change the order your networks appear in. See [Arranging networks and channels](/guide/the-window#arranging-networks-and-channels).
:::

::: device touch
Touch and hold a network in the sidebar (or its tab) to **Connect**, **Disconnect**, **Reconnect**, **Edit Network…** or **Remove Network…**, or to move it with **Move Network Up** and **Move Network Down** (**Move Network Left** and **Move Network Right** with tabs). **Settings → Networks** lists them all: double-tap one to edit it, or touch and hold it for **Edit Network…**, **Connect** or **Disconnect**, **Reconnect**, **Move Network Up** and **Move Network Down**, and **Remove Network…**. To change the order your networks appear in, touch and hold a network there, then drag it up or down: the others make room as you go, and it stays where you let go (let go off the list, and nothing moves). A bouncer's networks move with it, and among themselves under it. VoiceOver has **Move Up** and **Move Down** on each network.
:::

If you change the address, port, TLS, nickname or SASL login while connected, Vela reconnects for you. For other changes, such as a new password, choose **Reconnect** in the network's menu. A network that stopped because it [turned your login down](#login-turned-down) connects again as soon as you save a new login, a new password included.

Removing a network deletes its settings, saved passwords and message history from this device. With [iCloud sync](/guide/icloud-sync#removing-a-network), it's removed from your other devices too.
