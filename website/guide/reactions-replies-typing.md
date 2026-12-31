---
title: Reactions, Replies & Typing
description: React to messages with emoji, reply to a specific message, see who's typing and delete your own messages in Vela, on IRC servers that support IRCv3 message tags.
covers: [ircv3]
---

# Reactions, Replies & Typing

Modern IRC servers support a few things chat apps have made familiar. Vela supports them all, and quietly hides them on servers that don't. **Reply** works everywhere: without server support, it answers the usual IRC way.

## Reactions

::: device mac
Hover a message: the toolbar at its top-right offers your three most-used emoji and a **smiley** button that opens the emoji picker, with search, your frequently used emoji and every category. Right-click the message for **Add Reaction**, with your eight most-used emoji.
:::

::: device iphone
Touch and hold a message: your five most-used emoji are in a row at the top of its menu. Tap one to react. **More Reactions**, the smiley at the end of the row, opens the emoji picker, with search, your frequently used emoji and every category.
:::

::: device ipad
Touch and hold a message: your five most-used emoji are in a row at the top of its menu. Tap one to react. **More Reactions**, the smiley at the end of the row, opens the emoji picker, with search, your frequently used emoji and every category.

With a trackpad or mouse, pointing at a message shows the Mac's toolbar at its top right too: your three most-used emoji, **Add Reaction**, **Reply** and **…**.
:::

With a keyboard, press <kbd>⌥⌘2</kbd> to pick a message (<kbd>↑</kbd> and <kbd>↓</kbd> move to another), then <kbd>E</kbd> to open the emoji picker. Type to search, move with the arrow keys, and press <kbd>Return</kbd> to add the selected emoji (or the first match). The same emoji are in the message field's [emoji picker](/guide/emoji-and-gifs) (<kbd>⇧⌘E</kbd>). See [The messages](/reference/keyboard-shortcuts#the-messages) for everything else you can do from there.

Reactions appear as chips under the message, each with a count; yours are highlighted.

::: device mac
Click a chip to add or remove your reaction. While the pointer is over the message, a **+** chip at the end picks another emoji.
:::

::: device touch
Tap a chip to add or remove your reaction. To add a different one, touch and hold the message again.
:::

## Replies

::: device mac
Hover a message and click the **reply** arrow, or right-click the message and choose **Reply**.
:::

::: device iphone
Touch and hold a message and choose **Reply**. The keyboard comes up, ready for your answer.
:::

::: device ipad
Touch and hold a message and choose **Reply**. The keyboard comes up, ready for your answer. With a trackpad or mouse, the **reply** arrow in the message's toolbar does it too.
:::

With a keyboard, pick the message (<kbd>⌥⌘2</kbd>, then <kbd>↑</kbd> and <kbd>↓</kbd>) and press <kbd>R</kbd>. A bar above the message field shows who you're replying to: its **×**, or <kbd>Esc</kbd>, cancels. Your reply appears with a small quote of the original above it; <Device mac>click</Device><Device touch>tap</Device> the quote to jump to the original message.

When someone replies to one of your messages, it counts as a mention, even if it doesn't say your nick: you're notified, it counts in the mention badges, and it goes in [Activity](/guide/activity). See [Replies to you](/guide/notifications#replies).

**On servers without reply support** (Libera.Chat, and most bouncers), **Reply** answers the usual IRC way instead: it puts the sender's nick in the message field, as in `marisol: `, in bold, in their nick color, as **Mention** does, and your message goes out as a normal one, in plain text. That works on any message, in channels and private conversations alike.

## Typing Indicators

When someone is typing in the current channel or conversation, you'll see "**wren is typing…**" just above the message field ("Several people are typing…" when it's busy). Vela keeps room for the line under the newest message, so nothing moves as people start and stop typing. Where typing can't arrive, because the network or your bouncer doesn't pass it on ([When Do These Work?](#when-do-these-work)), there's no extra room. To hide the line, and close its room, turn off **Show typing indicators** in **Settings → Messages → Typing**.

Vela tells others when you're typing, too. It doesn't when you're typing a command, or while [Writing Tools](/guide/sending-messages#writing-tools) is working on your message, and you can turn it off with **Send typing indicators**, in the same place. The two are separate: you can see others without being seen, or the other way around.

You see someone typing only if their app tells others. Many IRC apps don't, so a channel can stay quiet even where the network allows it, as Libera.Chat does.

## Deleting Your Messages

On servers that support message deletion:

::: device mac
Hover one of your own messages, click **…** and choose **Delete Message**. Right-clicking the message offers it too.
:::

::: device touch
Touch and hold one of your own messages and choose **Delete Message**, at the end of its menu.
:::

Vela asks first: "Delete this message?" Choose **Delete Message**, and it shows as **Message deleted** for everyone whose client supports it.

## When Do These Work?

They need the server to support **IRCv3 message tags** (and, for deletion, `draft/message-redaction`), and to allow the specific tags involved. Vela checks what the server offers each time it connects:

| Feature | Needs | If it's missing |
| --- | --- | --- |
| Reactions | `message-tags`, `+draft/react` allowed | No reaction <Device mac>buttons</Device><Device touch>row</Device>; others' reactions can't arrive |
| Replies | `message-tags`, `+draft/reply` allowed | **Reply** puts `nick: ` in the message field, and your message is sent as a normal one |
| Typing | `message-tags`, `+typing` allowed | No typing line, and no room kept for it |
| Delete | `draft/message-redaction` | No **Delete Message** item |

Support varies by network and server software: [Ergo](https://ergo.chat) supports all of them, and many older networks don't yet.

::: info Bouncers
A bouncer sits between you and the network, so it must support message tags too. **[soju](https://soju.im)** does. **Older [ZNC](https://znc.in) versions don't pass them through**, so on those connections reactions, replies and typing indicators are unavailable even if the network supports them.
:::

See the full [IRCv3 support](/reference/ircv3) list for everything else Vela speaks.
