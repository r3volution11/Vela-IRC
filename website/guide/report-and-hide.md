---
title: Report, Ignore & Hide
description: Report a message or a person to the IRC network's staff and the channel's operators, ignore someone, hide one message, and hide messages that say words you choose, on Mac, iPhone and iPad.
---

# Report, Ignore & Hide

Vela works like a web browser here. It doesn't run IRC networks, so it can't remove anyone from one: each network's staff, and each channel's operators, decide who can take part. What Vela can do is help you reach them, and keep what you don't want to see out of sight on your device.

- **[Report](#report)** a message, or a person, to the people who run the network or the channel.
- **[Ignore](#ignore)** someone, so nothing they say reaches you on that network.
- **[Hide This Message](#hide-this-message)**, for one message.
- **[Hidden Words](#hidden-words)**, for every message that says a word or phrase you choose.

## Report {#report}

### Where to Find It

**Report Message…** is on every message from someone else, and **Report wren…** on every person:

::: device mac
- **With the pointer:** right-click a message (or hover it and click **…**) for **Report Message…**. Right-click a nick, in a message or the [member list](/guide/member-list), for **Report wren…** in the [user menu](/guide/user-menu).
- **From the keyboard:** with a message selected (<kbd>⌥⌘2</kbd>), <kbd>Space</kbd> shows the message's actions and <kbd>U</kbd> the sender's. See [The Messages](/reference/keyboard-shortcuts#the-messages).
:::

::: device touch
- **By touch:** touch and hold a message for **Report Message…**, near the end of its menu. Touch and hold a person in the [member list](/guide/member-list), or the name above their message, for **Report wren…** in the [user menu](/guide/user-menu); it's also in the message's menu, under the sender's name.
- **With a keyboard:** with a message selected (<kbd>⌥⌘2</kbd>), <kbd>Space</kbd> lists the message's actions in the palette, and <kbd>U</kbd> the sender's. See [The Messages](/reference/keyboard-shortcuts#the-messages).
:::

- **With VoiceOver:** a message's actions include **Report Message…**, and **Actions for wren…** has **Report wren…**.

Reporting a person quotes their last few messages in the conversation you're in, up to five. Report works offline too, since it sends nothing by itself.

### Who It Helps You Reach

Report opens a sheet, **Report to Libera.Chat's Staff**, that says who decides there, then lists what Vela finds, in this order:

1. **The channel's operators,** for a message in a channel: the people in it now with **@** or a higher rank (**~**, **&**). **Message** opens a private conversation with one. A private conversation has none.
2. **The network's staff, by email.** As the sheet opens, Vela asks the server you're connected to who runs it (IRC's `ADMIN` command), and reads the network's welcome message (its MOTD), which Vela already has. Addresses on lines about abuse, staff, support or opers come first. **Email Libera.Chat Staff…** writes to the best one, and other addresses found have an **Email…** of their own. While the server answers, the sheet says it's asking.
3. **The network's website,** with **Open Website**: for the networks Vela offers when you add one, their own; otherwise one Discover learned from [erkstats.info](/guide/finding-channels), or a link in the server's answer or its MOTD.
4. **A help channel,** with **Join #libera**: Libera.Chat's `#libera`, OFTC's `#oftc` and hackint's `#hackint`, or a channel the MOTD names next to "help" or "support".

What isn't found isn't shown, and Vela never makes up a contact. When it finds nothing, the sheet says so: look for the network's website, or ask in the channel.

### The Email

<Device mac>**Email … Staff…** opens a new email in your own email app (Mail's own window, when Mail is your email app), to that address, filled in with:</Device><Device touch>**Email … Staff…** opens a new email over the Report sheet, when Mail has an account set up, or else in your own email app, to that address, filled in with:</Device>

- a line at the top for you to say what's wrong;
- the message (for a person, their latest messages there), without formatting codes;
- their nick, their `user@host` if Vela knows it, and their account if the server said;
- the channel, or that it was a private conversation;
- the network's name and the server's address;
- when it was said and when you reported it, in UTC.

Nothing is sent until you send it<Device mac>, from your email app,</Device> to the address you chose. Change or delete anything first.<Device touch> **Cancel** in the email puts it away without sending it.</Device>

With no email app set up, the sheet says so (**No Email App**) and offers **Copy Report**, which copies the address, subject and text, and **Copy Address**, to send it from wherever you write email.

### Vela's Own Support Isn't for Reports

At the bottom, **Problem with Vela itself?** [support@velairc.app](mailto:support@velairc.app) is for Vela's bugs and questions, with **Copy**. Vela never collects reports and never passes them on: only a network's staff and a channel's operators can act on them. See [Support](/support#abuse).

Channels in Discover and Find Channels have a **Report…** of their own, which sends you to the network's website. See [Finding Channels](/guide/finding-channels).

## Ignore {#ignore}

**Ignore** is Vela's block. It's in the same places as Report:

- **Ignore wren** in a message's menu, and **Ignore** in the [user menu](/guide/user-menu): from a nick, the member list, <kbd>U</kbd> on a selected message, or VoiceOver's **Actions for wren…**;
- **Ignore wren** in the Report sheet;
- `/ignore wren` in the message box.

It works on that network, by nick, whatever their user and host. To ignore by host as well, add a mask like `*!*@spammy.example` to the network's **Ignore List**. See [Highlight Words and Ignore List](/guide/adding-a-network#highlight-words-and-ignore-list).

**At once,** someone you ignore is out of sight on that network:

- **Their messages in channels,** the ones already there and any new ones. A reply to one of them quotes nothing ("Replying to an earlier message").
- **Their private messages.** A new private message from them doesn't open a conversation.
- **Their notifications,** their mentions of you in [Activity](/guide/activity), and the unread messages they sent, which stop counting in badges.
- **Their typing, reactions and invitations.**
- **Catch Me Up and Recap** leave them out.

**Unignore** (in the same menus, or `/unignore`) brings back what Vela still has of theirs from before. What they said while ignored never reached Vela, and mentions taken out of Activity stay out.

## Hide This Message {#hide-this-message}

**Hide This Message,** in the Report sheet, hides one message without ignoring its sender. It shows as a [collapsed line](#hidden-messages), and stays hidden whenever it's loaded again on this device, even when a bouncer replays it. Vela remembers the last 1,000 messages you hid.

To see it as it was, choose **Unhide Message** in the collapsed line's menu, or **Show This Message** in the Report sheet.

## Hidden Words {#hidden-words}

Hide every message that says a word or phrase you choose. The list is in **Settings → Messages → Hidden Words**:

::: device mac
Type a word and press <kbd>Return</kbd> (a comma adds it too). To take one out, click its **×**.
:::

::: device touch
Type a word or phrase in **Add a word or phrase**, and tap **+** (or press <kbd>Return</kbd>). To take one out, tap it, then tap **−**.
:::

It's on, and empty: nothing is hidden until you add something. In settings.json it's [`chat.hiddenWords`](/reference/settings#chat.hiddenWords), and **Messages: Hidden Words…** in [Search or Commands](/guide/command-palette#run-a-command) opens the list.

- **Whole words and phrases:** `cat` hides "my cat." but not "category". A phrase matches across any spaces between its words.
- **Case and accents don't matter:** `cafe` hides "Café" and "CAFE".
- **Formatting doesn't get around it:** colors and bold inside a word are ignored.
- **Channels and private conversations,** on every network. Never your own messages, and never a network's console.

Adding a word hides the messages already there that say it, at once.

### Hide Messages Like This… {#hide-messages-like-this}

A message's menu (<Device mac>right-click it</Device><Device touch>touch and hold it</Device>) has **Hide Messages Like This…**, to add to the list from the conversation. It lists the message's words to pick from, or you type your own.<Device mac> Select a word or phrase in the message first, then right-click it, and the sheet starts with what you selected.</Device>

**Hide** (or <kbd>Return</kbd>) hides; **Cancel** (or <kbd>Esc</kbd>) doesn't. Change the list later in **Settings → Messages → Hidden Words**.

## Hidden Messages {#hidden-messages}

A message hidden by a word, or by hand, is one short line, with an eye symbol:

> Hidden message from wren · **Show**

Open it with a <Device mac>click</Device><Device touch>tap</Device> on the line, <kbd>Return</kbd> or <kbd>Space</kbd> when it's selected with <Device mac>the</Device><Device touch>a</Device> keyboard, or VoiceOver's **Show Message**. **Show** opens just that message, for now: it isn't unhidden, and it still loads no link previews. <Device mac>Right-click</Device><Device touch>Touch and hold</Device> it for **Show Message**, **Unhide Message** (for one you hid by hand), **Report Message…** and **Ignore wren**.

Hidden messages stay in your history, but they never:

- post a notification, <Device mac>bounce the Dock icon </Device>or play a sound;
- count as unread or as a mention;
- go in [Activity](/guide/activity), or get spoken by **Speak new mentions**;
- load link previews, or translate by themselves;
- go to [Catch Me Up](/guide/apple-intelligence#catch-me-up), a [Recap](/guide/recap) or any [AI provider](/guide/ai-models);
- turn up in [Find in Conversation](/guide/command-palette#find-in-conversation).

## Accessibility {#accessibility}

- **VoiceOver** reads a collapsed message as "Hidden message from wren", a button that shows it, with **Show Message**, **Report Message…** and **Ignore wren** as actions. It never reads the hidden text, in the **Messages** rotor either, and the **Mentions** and **Links** rotors skip it.
- **A message's actions** include **Report Message…** and **Hide Messages Like This…**, as its menu does.
- **The keyboard:** on a collapsed message, <kbd>Return</kbd> and <kbd>Space</kbd> open it and <kbd>U</kbd> shows its sender's actions. The Report and Hide Messages Like This sheets work from the keyboard, and <kbd>Esc</kbd> closes them.
- **Not by color alone:** a collapsed message has its eye symbol, and **Show** is a word, not just a color.
- **Large text:** on iPhone and iPad the sheets follow your text size and scroll, and a contact's button moves under its name when the two don't fit side by side.

## Privacy {#privacy}

Report sends nothing by itself. Opening it asks the IRC server you're already connected to who runs it (`ADMIN`), at most once while Vela is open, and never otherwise; the MOTD it reads is already on your device. The email goes from your own email app, to the address you choose, when you send it. The messages you hid one at a time are remembered on this device only. Your ignore lists (part of each network's settings) and your hidden words stay on your devices, and sync with [iCloud sync](/guide/icloud-sync) if you use it, with your networks and your Messages settings. See [Privacy](/help/privacy#report).
