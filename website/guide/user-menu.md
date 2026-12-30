---
title: User Menu & Moderation
description: Vela's user menu for a nick, in the member list and in messages, with Message, Mention, Whois, Ping, CTCP, Ignore, Report, and the op, voice, kick, ban and quiet your rank allows.
covers: [slash-commands]
---

# User Menu & Moderation

<Device mac>Right-click</Device><Device touch>Touch and hold</Device> someone's nick to see what you can do with them. The same menu opens from:

- the [member list](/guide/member-list);
- <Device mac>a nick in a message, in every layout: the name above a message in Modern (or its avatar), `<nick>` in Classic, the nick column in Columns, and the nick wherever a [Custom](/guide/messages-and-layouts#custom) format puts it. So does a nick mentioned in a message's text, when that person is in the channel, or is the person you're talking with in a private conversation (with **Color nicks in messages** on, those nicks are colored);</Device><Device touch>a nick in a message: the name above a message in Modern (or its avatar), the nick column in Columns, and the line above a message in a [Custom](/guide/messages-and-layouts#custom) format such as Name Above. In Classic, and in Custom formats where the nick is part of the message's line, use the message's own menu (below);</Device>
- a message's own menu (<Device mac>right-click elsewhere on the message, or click **…**</Device><Device touch>touch and hold the message</Device>), under a submenu named after the person who wrote it;
- <Device touch>with a keyboard, </Device><kbd>Space</kbd> or <kbd>⇧F10</kbd> in the [member list](/guide/member-list#with-the-keyboard), or <kbd>U</kbd> on a message you've selected with <kbd>⌥⌘2</kbd> (see [The messages](/reference/keyboard-shortcuts#the-messages))<Device touch>. There, the menu's items are listed in the palette</Device>.

<Device touch>

On iPhone and iPad, **Message**, **Mention** and **Whois** are buttons in a row at the top. **Copy Nick** and **Copy Host Mask** are under **Copy**, **Ping** is under **CTCP**, and what your rank allows is under **Moderate**, so a kick or ban is harder to tap by mistake.

</Device>

The menu only shows what you can actually do. If your rank in the channel doesn't allow something, it isn't there. Things that need a connection, such as **Whois**, are grayed out while you're offline.

## For Everyone

| Item | Does |
| --- | --- |
| **Message** | Opens a private conversation. |
| **Mention** | Puts their nick in the message box: `wren: ` at the start of a message, `wren ` after other text. It shows in bold, in their nick color, as a [completed nick](/guide/sending-messages#tab-completion) does, and goes out as plain text.<Device touch> The keyboard comes up there, and where the member list slides over the conversation (on iPhone, or in a narrow iPad window), it goes away.</Device> |
| **Whois** | Shows who they are: host, real name, channels and account. |
| **Ping** | Sends a CTCP PING. When they answer, Vela shows how long it took, such as "Ping reply from wren: 84 ms". |
| **CTCP** | **Version** (which client they use), **Time** (their clock) and **Client Info** (which CTCP requests their client answers). |
| **Invite to** | Your other channels on this network that they aren't in. |
| **Recap Conversations with wren…** | A [Recap](/guide/recap) of what they said, what was said to them and your private conversation, while Recap is on. |
| **Copy Nick** | Copies their nick. |
| **Copy Host Mask** | Copies `nick!user@host`, when Vela knows it. |
| **Ignore** / **Unignore** | Hides everything they say on this network, or stops hiding it. See [Ignore](/guide/report-and-hide#ignore). |
| **Report wren…** | Helps you reach the channel's operators and the network's staff, with what they said here lately in an email you send. See [Report](/guide/report-and-hide#report). |

**Ignore** and **Report** work offline too, as neither sends anything to the server.

CTCP replies show in the channel or conversation where you asked, as a line you can read: "wren is using HexChat 2.16.2", "wren's time is …". Some clients don't answer CTCP requests at all.

Your own nick has no **Message**, **Mention**, **Ping**, **CTCP**, **Invite**, **Ignore**, **Report** or moderation items. You can still see your **Whois**, copy your nick and host mask, and give up your own ranks.

## Moderation

If you're a half-op or higher in the channel, the menu also has rank changes and moderation<Device touch>, under **Moderate**</Device>:

| Item | Does |
| --- | --- |
| **Op** / **Deop** | Gives or takes operator status (`+o`). |
| **Halfop** / **Dehalfop** | Gives or takes half-op status (`+h`), on networks that have it. |
| **Voice** / **Devoice** | Gives or takes voice (`+v`). |
| **Make Admin**, **Make Owner** | Higher ranks, on networks that have them (`+a`, `+q`). |
| **Kick** | Removes them from the channel, with your default kick reason. |
| **Kick with Reason…** | Asks for a reason first. <Device mac><kbd>Return</kbd> kicks; <kbd>Esc</kbd> cancels.</Device><Device touch>**Kick** kicks; **Cancel** doesn't.</Device> |
| **Ban** | Bans their mask (see [Ban masks](#ban-masks)). |
| **Kick + Ban** | Bans them, then kicks them, with your default reason. |
| **Kick + Ban with Reason…** | The same, asking for a reason first. |
| **Quiet** / **Unquiet** | Lets them stay but not talk. Only on networks where Vela can tell how (see [Quiets](#quiets)). |

### What Your Rank Allows

Ranks come from the network, highest first. Most networks have owner (`~`), admin (`&`), operator (`@`), half-op (`%`) and voice (`+`); Libera.Chat and OFTC have only operator and voice.

- **Changing someone's rank:** an operator or higher can give or take any rank below their own, and operator itself. So an owner can make admins, but an admin can't. A half-op can only voice and devoice.
- **Who:** operators and higher act on people at or below their own rank. Half-ops act only on people below half-op. An operator can't deop or kick an owner or admin.
- **Kick, ban and quiet** need half-op or higher. Never on yourself.
- **Your own ranks** you can always give up.

Vela goes by the channel ranks it sees. IRC operator and services powers aren't taken into account, so if you have them, use [slash commands](/reference/slash-commands#moderation).

### Ban Masks

**Ban**, **Kick + Ban**, **Quiet** and `/ban` ban a mask built from the person's `nick!user@host`. Choose its shape in **Settings → Networks → Moderation → Ban mask** ([`moderation.banMask`](/reference/settings#moderation.banMask)):

| Ban mask | Bans | Example |
| --- | --- | --- |
| **Their host** (the default) | anyone from their host | `*!*@user/wren` |
| **Their user and host** | their user name at their host | `*!~wren@host.example` |
| **Their nick** | their nick, from anywhere | `wren!*@*` |

If Vela doesn't know someone's host yet, it asks the server first. If the server doesn't answer, or they aren't online, Vela bans `nick!*@*`.

### Kick Reasons

**Kick** and **Kick + Ban** use the reason in **Settings → Networks → Moderation → Kick reason** ([`moderation.kickReason`](/reference/settings#moderation.kickReason)). It's empty by default, which gives no reason; most servers then show your nick. `/kick` and `/kickban` use it too when you don't type a reason.

**Kick with Reason…** and **Kick + Ban with Reason…** open a small sheet, "Kick wren from #vela", with that reason filled in, so you can change it for this kick. Clearing it kicks with no reason.

### Quiets

A quiet keeps someone in the channel without letting them talk. Networks do it in different ways, and Vela uses the one the server announces:

- Libera.Chat, OFTC and other Solanum-style servers have a quiet list: `+q mask`.
- InspIRCd has a mute ban: `+b m:mask`.
- UnrealIRCd has a quiet ban: `+b ~q:mask`.

On other networks **Quiet** isn't shown. **Unquiet** removes a quiet with the same mask Vela would set, so a quiet someone set with another mask needs `/mode`.

## Several People at Once <Badge text="Mac" /> {#several-people-at-once}

On a Mac, in the member list, **⌘-click** to add or remove people, and **⇧-click** to select everyone between. Right-click anyone in the selection to act on all of them:

- **Copy Nicks**
- rank changes, such as **Op** or **Devoice**
- **Kick**, **Ban**, **Kick + Ban** (with or without a reason), **Quiet** and **Unquiet**

An item shows only if you can do it to everyone selected. Rank changes go out together, as many per line as the network allows (`+ooo wren ada theo`).

On iPhone and iPad, the member list selects one person at a time. To act on several, give the [slash commands](#slash-commands) several nicks: `/op wren ada theo` or `/ban wren ada`.

## Slash Commands

Everything in the menu has a slash command, and the menu sends the same thing:

`/query`, `/whois`, `/ping`, `/version`, `/time`, `/clientinfo`, `/invite`, `/ignore`, `/unignore`, `/op`, `/deop`, `/halfop`, `/dehalfop`, `/voice`, `/devoice`, `/kick`, `/ban`, `/kickban` (or `/kb`), `/quiet` and `/unquiet`.

See [Slash commands](/reference/slash-commands) for their arguments.
