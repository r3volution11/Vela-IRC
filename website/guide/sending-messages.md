---
title: Sending Messages
description: Vela's message field, with the send button, emoji and GIF picker, Tab completion, history and drafts, replies, paste confirmation, slash commands, and IRC-safe spelling, autocorrect and Writing Tools.
covers: [slash-commands, reactions-replies-typing, apple-intelligence]
---

# Sending Messages

::: device mac
Type in the message field at the bottom of the window and press **Return** to send. Press <kbd>⌘L</kbd> to jump to the field from anywhere.
:::

::: device touch
Tap the message field at the bottom of the screen to bring up the keyboard, type, and tap the keyboard's **send** key to send. Drag the messages down to put the keyboard away. Switching conversations doesn't bring the keyboard up by itself, so it doesn't cover what you came to read; **Reply** and **Mention** do. With a keyboard attached, **Return** sends, <kbd>⌘L</kbd> goes to the field from anywhere, and the keys stay in the field as you go to another conversation, as on the Mac. While a sheet such as Settings or a Recap is open, the keys are the sheet's, so its own shortcuts work, and closing it gives them back to the field.
:::

At the right end of the field are two buttons:

- **Emoji & GIFs**, the smiley, opens a picker for emoji and GIFs. So does <kbd>⇧⌘E</kbd><Device touch> with a keyboard</Device>. A GIF you pick is sent as its link, after anything you type. See [Emoji & GIFs](/guide/emoji-and-gifs). If you don't use it, turn off **Show the emoji button** in **Settings → Messages → Typing**.
- **Send**, the arrow in a circle, sends, just like <kbd>Return</kbd>. With nothing typed, <Device mac>clicking</Device><Device touch>tapping</Device> it does nothing. If you only use <kbd>Return</kbd>, turn off **Show the send button** in **Settings → Messages → Typing**.

Both buttons are your theme's accent color while you're typing in the message field (or the picker is open), and muted otherwise.

| Key | Does |
| --- | --- |
| <kbd>Return</kbd> | Send |
| <kbd>⇧Return</kbd> or <kbd>⌥Return</kbd> | New line |
| <kbd>Tab</kbd> | Complete the word before the cursor; press again for the next match |
| <kbd>↑</kbd> / <kbd>↓</kbd> | Previous / next message you sent here |
| <kbd>Esc</kbd> | Cancel a reply or a pending paste; with nothing to cancel, jump to the newest message |
| <kbd>Page Up</kbd> / <kbd>Page Down</kbd> | Scroll the messages a page, keeping a line or two of the last page in view |
| <kbd>Home</kbd> / <kbd>End</kbd> | Scroll to the oldest message loaded / back to the newest |

So you can read back without leaving the field: what you've typed stays put, and so does the cursor. On a Mac laptop's keyboard, <kbd>fn↑</kbd> and <kbd>fn↓</kbd> are Page Up and Page Down, and <kbd>fn←</kbd> and <kbd>fn→</kbd> are Home and End. To pick a message and act on it, press <kbd>⌥⌘2</kbd>; see [The messages](/reference/keyboard-shortcuts#the-messages).

::: device touch
These keys work with a keyboard on iPhone and iPad too. On the on-screen keyboard, **send** sends, and there's no key for a new line: use a keyboard's <kbd>⇧Return</kbd>, or paste text with line breaks.
:::

The field grows as you type, up to eight lines, then scrolls. IRC limits how long a single message can be, so long or multi-line text is sent as several messages; a small "2 messages" label tells you before you send.

The field has a quiet border that stays the same while you type. To remove it, change its color, or have it turn the accent color while you type, see [Message box border](/customize/themes#message-box-border).

## Tab Completion

Press <kbd>Tab</kbd> after typing the start of a word:

- **Nicknames.** People who spoke most recently come first. At the start of a line Vela adds `: ` (`wren: `), the IRC way of addressing someone. A leading `@`, a habit from [Slack](https://slack.com) and [Discord](https://discord.com), is dropped.
- **Channels.** Words starting with `#` complete channels on this network, joined ones first.
- **Commands.** `/jo` at the start of a line completes to `/join `.
- **Emoji.** `:thu` completes to 👍. Typing a whole shortcode such as `:tada:` turns it into 🎉 as you type. Vela knows the common Slack, GitHub and Discord names. To browse them all, open the picker (see [Emoji & GIFs](/guide/emoji-and-gifs)).

Press <kbd>Tab</kbd> again to cycle through the other matches.

A nick you complete<Device touch> (with <kbd>Tab</kbd> or a suggestion)</Device>, or put in with **Mention** in someone's [menu](/guide/user-menu), shows in bold, in that person's nick color, until you edit it into something else (with **Colored nicknames** off, it's bold in the field's own color). It's only how it looks while you type: the message goes out as plain text, with no IRC formatting.

::: device touch
An on-screen keyboard has no <kbd>Tab</kbd>, so a row of suggestions appears over the message field as you type: commands after `/` at the start of a line, emoji after `:` and two letters, every channel after `#`, everyone after `@`, and otherwise nicks once you've typed two letters. People show in their nick colors, those who spoke here lately first. Tap one to complete the word, just as <kbd>Tab</kbd> would (`wren: ` at the start of a message). With a keyboard, <kbd>Tab</kbd> works too.
:::

## History and Drafts

<kbd>↑</kbd> on the first line<Device touch>, with a keyboard,</Device> brings back the messages you've sent in this channel, newest first, and <kbd>↓</kbd> walks forward again to what you were typing. History lasts until you quit Vela.

Unsent text is kept per channel, so you can switch away mid-sentence and pick up where you left off.

## Replies

<Device mac>Hover a message and click the **reply** arrow (or right-click it and choose **Reply**).</Device><Device touch>Touch and hold a message and choose **Reply**.</Device> From the keyboard, press <kbd>⌥⌘2</kbd>, pick the message with <kbd>↑</kbd> and <kbd>↓</kbd>, and press <kbd>R</kbd>. A bar above the field shows who you're replying to; press <kbd>Esc</kbd> or <Device mac>click</Device><Device touch>tap</Device> **×** to cancel.

Replies need server support (IRCv3 message tags). On servers without it, such as Libera.Chat or through most bouncers, **Reply** answers the usual IRC way instead: it puts the sender's nick in the field, as in `wren: `, with no bar, and your message goes out as a normal one. See [Reactions, replies & typing](/guide/reactions-replies-typing#replies).

## Pasting Several Lines

On IRC, every line is a separate message, and pasting a wall of text can flood a channel (or get you kicked). When you paste more than three lines, Vela asks first: **Send 12 lines to #channel?**

- **Send** (or <kbd>Return</kbd>) sends them all.
- **Edit** puts the text in the field so you can trim it.
- **Cancel** (or <kbd>Esc</kbd>) discards the paste.

Pasted text is always sent as-is, even if a line starts with `/`.

## Slash Commands

Messages that start with `/` are commands: `/me waves`, `/join #vela`, `/msg nick hi`, `/topic …` and many more. See the full list in [Slash commands](/reference/slash-commands). To send a message that starts with a slash, type two: `//shrug` sends `/shrug`.

Commands Vela doesn't know are sent to the server as typed, so commands like `/list`, `/motd` or `/names` work too.

## When You Can't Send

If you're offline, or you've left the channel, the field says so (**Offline — reconnect to send** or **Not in channel — /join to rejoin**) and shows a **Reconnect** or **Join** button in place of the send button; typing `/join` there does what **Join** does. A channel you left on a [bouncer](/guide/bouncers) says **Left here, still on your bouncer — join to catch up**, and **Join** reattaches it. While Vela is connecting, a spinner takes the button's place. Commands still go through, and so does the smiley: you can add emoji to a message before you're back. Offline, `/connect` connects, as **Reconnect** does, and a command that needs a connection says so: **Not connected. Use /connect to connect to Libera.Chat.** The [Connection](/reference/slash-commands#connection) commands list the ones that work offline. See [Leave or remove](/guide/joining-channels#leave-or-remove).

## Typing Options {#typing}

<Screenshot src="/screenshots/settings-typing.webp" alt="Settings → Messages → Typing: switches for spelling, grammar, autocorrect, text replacements, smart quotes and dashes, Writing Tools, the emoji button, the send button and typing indicators, some marked Same as macOS, then the Memory section" alt-iphone="Settings → Messages → Typing on iPhone: switches for spelling, autocorrect, smart quotes and dashes, Writing Tools, the emoji button, the send button and typing indicators, some marked Same as iOS" alt-ipad="Settings → Messages → Typing on iPad: switches for spelling, autocorrect, smart quotes and dashes, Writing Tools, the emoji button, the send button and typing indicators, some marked Same as iPadOS" caption="Settings → Messages → Typing." />

Your <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device> can check and correct what you type in the message field, as it does in Mail or Notes, and Vela makes sure it never breaks IRC. The switches are in **Settings → Messages → Typing**:

| Setting | What it does | Default |
| --- | --- | --- |
| **Check spelling while typing** | Underlines misspelled words. | On |
| **Check grammar** (Mac) | Underlines grammar mistakes too. It never changes anything for you. | Off |
| **Correct spelling automatically** | Fixes misspelled words as you type. | Same as <Device mac>macOS</Device><Device iphone>iOS</Device><Device ipad>iPadOS</Device> |
| **Use text replacements** (Mac) | Expands the text replacements you set up in macOS. **Edit Text Replacements…** opens them in System Settings → Keyboard. | Same as macOS |
| **Smart quotes and dashes** | Uses curly quotes, and turns double hyphens into dashes. | Same as <Device mac>macOS</Device><Device iphone>iOS</Device><Device ipad>iPadOS</Device> |
| **Writing Tools** | Lets Apple Intelligence proofread and rewrite your message. See [below](#writing-tools). | On |
| **Show the send button** | Shows the send button at the end of the field. <kbd>Return</kbd> sends either way. | On |
| **Send typing indicators** | Lets others see when you're typing, on servers that [support it](/guide/reactions-replies-typing#typing-indicators). | On |

::: device touch
iPhone and iPad have no **Check grammar** or **Use text replacements**: their keyboard has no grammar check, and it applies the text replacements you set up in **Settings → General → Keyboard** itself.
:::

### Following macOS and iOS {#following-macos}

Autocorrect and smart quotes and dashes (and, on a Mac, text replacements) start out following your system's own typing settings.

::: device mac
They follow your Mac's settings in **System Settings → Keyboard → Text Input**, and change as soon as you change them there. Under each of these switches, **Same as macOS** tells you it's following.

Change one in Vela and it stays the way you set it, whatever macOS does. A **Use macOS Setting** button appears under it to go back to following macOS.

While **Smart quotes and dashes** follows macOS, quotes and dashes each follow their own macOS switch. Once you set it in Vela, it turns both on or off.
:::

::: device touch
They follow the keyboard's switches in **Settings → General → Keyboard**. Under each of these switches, **Same as iOS** (**Same as iPadOS** on iPad) tells you it's following. iOS doesn't tell apps how its switches are set, so while they follow it, Vela shows them on and leaves the rest to the keyboard.

Turn one off in Vela and the message field doesn't do it, whatever the keyboard's settings say. A **Use iOS Setting** button (**Use iPadOS Setting** on iPad) appears under it to go back.
:::

### The Edit Menu <Badge text="Mac & iPad" /> {#edit-menu}

The same switches are in **Edit → Spelling and Grammar** (**Check Spelling While Typing**, **Check Grammar With Spelling**, **Correct Spelling Automatically**) and **Edit → Substitutions** (**Smart Quotes**, **Smart Dashes**, **Text Replacement**), on a Mac and in an iPad's menu bar with a keyboard, which leaves out **Check Grammar With Spelling** and **Text Replacement**. On iPhone, use **Settings → Messages → Typing** or Search or Commands. On a Mac, they're also in the **Spelling and Grammar** and **Substitutions** submenus when you right-click the message field. Whichever you use:

- **The change is saved to your settings,** so it applies in every channel and is still set the next time you open Vela.
- **It's always an explicit on or off.** To follow the system again, <Device mac>click **Use macOS Setting**</Device><Device touch>tap **Use iOS Setting**</Device> in **Settings → Messages → Typing**.
- **Smart Quotes and Smart Dashes share one setting,** so switching either one switches both.

On a Mac, the Edit menu also has **Show Spelling and Grammar** (<kbd>⌘:</kbd>), **Check Document Now** (<kbd>⌘;</kbd>) and **Show Substitutions**. In [Search or Commands](/guide/command-palette#run-a-command), type `>typing` for **Typing: Check Spelling While Typing**, **Check Grammar**, **Correct Spelling Automatically**, **Use Text Replacements**, **Use Smart Quotes and Dashes** and **Use Writing Tools** (**Check Grammar** and **Use Text Replacements** on a Mac only).

### What's Never Corrected {#irc-safe}

Autocorrect, text replacements, smart quotes and dashes, and Writing Tools leave the parts of a message that IRC depends on exactly as you typed them:

- **The command** at the start of a line, such as `/join`. A line that starts with `//` is ordinary text.
- **Who a message goes to** in `/msg`, `/notice` and `/query`, the channel you name in `/topic` and `/part`, and **everything after other commands**, such as `/join`, `/mode` and `/kick`.
- **Links, `#channels`, the nicks of people in the conversation**, and `nick:` at the start of a line.
- **`:emoji:` codes** and `` `code` ``.

What you write after `/me`, `/say`, `/msg`, `/notice`, `/away`, `/topic`, `/part` and `/quit` is a message, so it's checked like one.

::: device touch
iOS can't switch corrections off for part of a message, so Vela does it as you type: while the cursor is in or right after one of these, the keyboard offers no corrections there, and a correction it makes to one anyway is undone, putting back what you typed. Quotes and dashes typed into them go in straight.
:::

Nicks, commands, channel names, links and code aren't underlined as misspelled, either. And text Vela puts in the field for you, such as a message from history (<kbd>↑</kbd>), a Tab completion or a draft, is never autocorrected.

### Writing Tools {#writing-tools}

With [Apple Intelligence](/guide/apple-intelligence#requirements) turned on, Apple's **Writing Tools** can proofread or rewrite your message. It leaves commands, nicks, channel names, links and code as they are.

::: device mac
Right-click in the message field and choose **Writing Tools**. It opens in Apple's Writing Tools panel rather than rewriting the text in place. While it works:

- <kbd>Return</kbd> doesn't send and <kbd>Tab</kbd> doesn't complete.
- Typing indicators and `:emoji:` replacement pause.

Once it's done, or you close it, <kbd>Return</kbd> sends again. Switching to another app and back while Writing Tools is open doesn't change that.

Its changes are a single undo step, so <kbd>⌘Z</kbd> puts your message back the way it was.
:::

::: device touch
Select some of your message, then choose **Writing Tools** in the menu that appears.
:::

When Apple Intelligence isn't available, the **Writing Tools** setting says why.

### Good to Know

- **Grammar checking, on a Mac, only underlines.** Right-click an underlined word for suggestions.
- **Return sends exactly what you typed.** It doesn't autocorrect the last word first.
- **A word you're still composing goes with your message.** In Japanese, Chinese and other languages whose <Device mac>input sources</Device><Device touch>keyboards</Device> compose a word before you confirm it, **Send** takes the word as you typed it, sends it with the rest of the message, and leaves the field empty. <kbd>Return</kbd> works as it does in other apps: in Japanese and Chinese it confirms the word, and a second <kbd>Return</kbd> sends.
- **Perform on Connect** commands in the [network editor](/guide/adding-a-network#perform-on-connect) are never checked or corrected.
- All of these are keys in [settings.json](/reference/settings#input): [`input.spellCheck`](/reference/settings#input.spellCheck), [`input.grammarCheck`](/reference/settings#input.grammarCheck), [`input.autocorrect`](/reference/settings#input.autocorrect), [`input.textReplacements`](/reference/settings#input.textReplacements), [`input.smartPunctuation`](/reference/settings#input.smartPunctuation), [`input.writingTools`](/reference/settings#input.writingTools), [`input.showEmojiButton`](/reference/settings#input.showEmojiButton), [`input.showSendButton`](/reference/settings#input.showSendButton), [`input.sendTypingIndicators`](/reference/settings#input.sendTypingIndicators) and [`input.showTypingIndicators`](/reference/settings#input.showTypingIndicators). The three that can follow the system take `true`, `false`, or `"system"` to follow it (the same as leaving them out).
