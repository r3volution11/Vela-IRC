---
title: Member List
description: Vela's channel member list, grouped by rank, with filtering, away status, selecting several people, and the user menu for messages, whois and moderation.
---

# Member List

The member list shows everyone in the current channel.

::: device mac
It's on the right of the window. Show or hide it with <kbd>⇧⌘M</kbd>, **View → Show Member List**, or the **people** icon in the channel header. Drag its edge to make it wider or narrower.
:::

::: device iphone
On iPhone, it slides over the conversation: tap the **people** icon at the right of the title bar, or swipe left on the conversation, and it follows your finger. To put it away, tap **Hide Members** at its top left, swipe it back to the right, or tap the dimmed conversation. See [Getting Around](/guide/getting-around#iphone-panels).

<Screenshot device="iphone" src="/screenshots/ios/iphone-members.webp" alt="The member list panel over the conversation on iPhone: Hide Members at the top left, a Filter field, and people grouped by rank, Operators then Members" caption="The member list on iPhone." />
:::

::: device ipad
On iPad, it sits on the right, beside the conversation, as on a Mac. Show or hide it with the **people** icon in the channel's title bar, and drag its edge to make it wider or narrower. With a keyboard, <kbd>⇧⌘M</kbd> and **View → Show Member List** do it too.

At the largest text sizes (Larger Accessibility Sizes), it starts hidden, so the sidebar has room for your channels' names. Show it with the **people** icon, and Vela remembers.

In a window too narrow for it, beside another app, it slides over the conversation instead, as on iPhone: tap the **people** icon or swipe left on the conversation, and tap **Hide Members** or the dimmed conversation to put it away.
:::

## Reading the List

- People are grouped by rank, using the prefixes your server defines: **Owners** (`~`), **Admins** (`&`), **Operators** (`@`), **Half-ops** (`%`), **Voiced** (`+`) and **Members**. Each group's header shows how many people are in it and stays pinned while you scroll.
- Each nick has its color from your theme (if **Colored nicknames** is on in **Settings → Messages**), the same one their messages show, so you can match people to their messages at a glance. Yours is in your own nick's color, as on your messages.
- People who are **away** are dimmed, with a small moon.
- <Device mac>Hover a name to see the full `nick!user@host`.</Device><Device touch>For someone's full `nick!user@host`, choose **Copy Host Mask** in their user menu, or **Whois**.</Device>
- Type in **Filter** at the top to find someone in a big channel. <Device touch>With a keyboard, </Device><kbd>Esc</kbd> clears it, and pressed again goes back to the message box.

## Doing Things with People

::: device mac
- **Double-click** someone to open a private conversation.
- **Click** someone to select them. **⌘-click** adds or removes people, and **⇧-click** selects everyone between.
- **Right-click** someone for the [user menu](/guide/user-menu): **Message**, **Mention**, **Whois**, **Ping**, **CTCP**, **Invite to**, **Copy Nick**, **Copy Host Mask**, **Ignore** and **Report wren…**.
:::

::: device touch
- **Double-tap** someone to open a private conversation.
- **Tap** someone to select them, one at a time.
- **Touch and hold** someone for the [user menu](/guide/user-menu): **Message**, **Mention**, **Whois**, **Ping**, **CTCP**, **Invite to**, **Copy Nick**, **Copy Host Mask**, **Ignore** and **Report wren…**.
:::

If you're a half-op or higher in the channel, the menu also has the rank changes and moderation your rank allows: **Op**, **Voice** and the others, **Kick**, **Ban**, **Kick + Ban** (each with or without a reason) and, on networks that support it, **Quiet**. Anything you can't do isn't shown. See [Moderation](/guide/user-menu#moderation) for the rules.

::: device mac
Right-click anyone in a selection of several people to act on all of them: **Copy Nicks**, rank changes, kick, ban and quiet. An item shows only if you can do it to everyone selected. See [Several People at Once](/guide/user-menu#several-people-at-once).

The same menu opens when you right-click a nick in a message.
:::

::: device touch
The same menu is in a message's own menu: touch and hold the message, and it's under the sender's name. Touching and holding the name above a message (or its avatar) opens it too. Acting on several people at once is on the Mac; on iPhone and iPad, use [slash commands](/reference/slash-commands#moderation), such as `/op wren ada`.
:::

The same [slash commands](/reference/slash-commands) work in the message field.

## With the Keyboard

Press <kbd>⌥⌘4</kbd> (**Go → Focus Member List**<Device touch>, with a keyboard</Device>) to move the keyboard to the list. It shows the list first if it's hidden. <kbd>F6</kbd> gets there too.

- A ring in your theme's focus color **highlights** one person: the first, or whoever you had last.
- <kbd>↑</kbd> and <kbd>↓</kbd> move the highlight, <kbd>Page Up</kbd> and <kbd>Page Down</kbd> a page at a time, and <kbd>Home</kbd> and <kbd>End</kbd> to the first and the last.
- <kbd>Return</kbd> opens a private conversation with them, as a <Device mac>double-click</Device><Device touch>double-tap</Device> does.
- <kbd>Space</kbd> or <kbd>⇧F10</kbd> opens their user menu<Device mac>, the same one right-clicking opens. In a selection of several, it's the menu for everyone selected</Device><Device touch>, listed in the command palette</Device>.
- **Typing** goes to **Filter**. <kbd>↓</kbd> takes you back to the list.
- <kbd>Esc</kbd> clears the filter, then goes back to the message box.

With VoiceOver on, Vela says who you've moved to.

## Ignoring Someone

**Ignore** hides that person on this network, matching their nickname with any user and host: their messages, the ones already there too, their private messages, typing and invitations, and their mentions in Activity and badges. When someone is already ignored, the menu says **Unignore** instead, which removes the entries that match them and brings back what Vela still has of theirs. Manage the list (and add masks like `*!*@spammy.example`) in the network's settings under **Ignore list**, or with `/ignore` and `/unignore`.

To tell the channel's operators or the network's staff about them, choose **Report wren…**. See [Report, Ignore & Hide](/guide/report-and-hide).
