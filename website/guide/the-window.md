---
title: The Window
description: A tour of Vela's main window on the Mac, the sidebar and its collapsible rail, tab stacks, arranging networks and channels, the conversation header, the member list and unread badges.
devices: [mac]
alternative:
  text: Getting Around on iPhone and iPad
  link: /guide/getting-around
covers: [tab-stacks, tiles, member-list, search-or-commands, presets, notifications, accessibility, window-sizes]
---

# The Window

<Screenshot src="/screenshots/preset-modern.webp" devices="mac" alt="Vela's main window: the sidebar on the left, the conversation in the middle and the member list on the right" caption="The sidebar, the conversation and the member list, in Vela Night." eager />

Vela's window has up to three panes: **navigation** on the left (or tabs along the top, or none in the Focus layout), the **conversation** in the middle (or up to six side by side, in [tiles](/guide/tiles)) and the **member list** on the right. Every part of it, down to the title bar, is drawn with your [theme](/customize/themes).

## Sidebar, Tabs or Focus {#sidebar-or-tabs}

Choose how you move between networks and channels with a [window layout](/guide/presets#window-layout) in **Settings → Presets** or **View → Layout**, or with the **Sidebar**, **Tabs** and **Focus** cards under **Navigation** in **Settings → Layout**:

- **Sidebar** (the default) suits many networks and channels.
- **Tabs on Top** and **Tabs in Title Bar** give you [Vivaldi](https://vivaldi.com)-style [tab stacks](/guide/tab-stacks), great for one network and a few channels.
- **Focus** shows neither, just the conversation. Switch channels with **Go to Conversation…** (<kbd>⌘P</kbd>) or <kbd>⌘1</kbd>–<kbd>⌘9</kbd>. See [Focus](/guide/presets#focus).

## The Sidebar

Each network has a header with a status dot (connected, connecting or offline) and its name. Click the header to open that network's server console, or click its chevron to fold its channels away; a folded network still shows a badge when something inside it needs you.

Under each network are its channels (`#`) and private conversations. A channel's name tells you what's waiting:

- **Brighter text** means unread messages; a **number** counts them.
- An **accent-colored badge** counts mentions of you and private messages.
- A **bell with a slash** means the channel is muted.
- **Dimmed** names are channels you've left (or left on a [bouncer](/guide/bouncers), detached) and networks that are offline.

When a name is too long for the sidebar, its **#**, or the picture before a private conversation, gives it the room, so more of the name shows. Widen the sidebar and it comes back. Channels on one network whose names differ only in their **#**s, like **#linux** and **##linux** on Libera.Chat, keep theirs, so you can tell them apart. To keep every **#**, turn off **Hide the # when a name doesn't fit** in **Settings → Layout → Sidebar and Tabs** ([`navigation.hidePrefixWhenCut`](/reference/settings#navigation.hidePrefixWhenCut)). It works the same on [tabs](/guide/tab-stacks#long-names).

Drag the sidebar's edge to resize it, and drag networks and channels to [rearrange them](#arranging-networks-and-channels). At the top, the compass beside the button that collapses the sidebar opens [Discover](/guide/finding-channels#discover). The **+** at the bottom adds a network or joins a channel, and **Vela → Settings…** (<kbd>⌘,</kbd>) opens Settings. Right-click anything for more: mark as read, mute, inline media, [automatic translation](/guide/apple-intelligence#automatic), [Catch Me Up](/guide/apple-intelligence#catch-me-up), leave, hide or remove a channel (see [Leave or remove](/guide/joining-channels#leave-or-remove)), close a conversation, and network actions. <kbd>⌘W</kbd> closes the selected channel or conversation as a tab's **×** would, and the **File** menu item says what it will do (**Remove Channel…**, for example). <kbd>⇧⌘W</kbd> closes the window.

## The Rail

<Screenshot src="/screenshots/sidebar-rail.webp" devices="mac" alt="The collapsed sidebar: a thin rail with the window buttons stacked vertically, the sidebar and Discover buttons under them, then network initials and channel tiles, and + at the bottom" caption="Collapsed to a rail. The window buttons stack vertically to fit." />

Collapse the sidebar with <kbd>⌃⌘S</kbd>, **View → Collapse Sidebar** or the sidebar button at its top, and it becomes a thin rail:

- Each network is a **circle with its initial** and a status dot.
- Each channel is a **tile with its initials** (`#swift-lang` becomes **SL**), and conversations show the person's initial.
- A short **pip** on the left edge marks unread activity, a tall **bar** marks the selected channel, and a badge counts mentions.
- The **sidebar button** stays at the top, under the window buttons, with **Discover** under it. **+** stays at the bottom.

**Hover the rail** for a moment and the full sidebar floats over the conversation without changing the layout. Move away and it tucks back in. Click the sidebar button at the top of the rail to expand it for good.

The red, yellow and green window buttons stack vertically when the rail is showing and sit side by side otherwise. Double-clicking an empty part of the title strip zooms or minimizes the window, following your setting in **System Settings → Desktop & Dock**.

## Arranging Networks and Channels

Drag a network, channel or conversation to put it where you want it. This works in the sidebar, the rail, the [tab bars](/guide/tab-stacks) and **Settings → Networks**, and the order is the same everywhere. The others slide aside to show where it will land; let go to drop it, or press <kbd>Esc</kbd> to put it back. From the keyboard, **Network → Move Channel Up** and **Move Channel Down** (<kbd>⌥⇧⌘[</kbd> and <kbd>⌥⇧⌘]</kbd>) move the selected channel or conversation, and **Move Network Up** and **Move Network Down** (<kbd>⌃⌥⌘[</kbd> and <kbd>⌃⌥⌘]</kbd>) move its network. With tabs they say Left and Right. In [Focus](/guide/presets#focus), with no sidebar or tabs to move them in, they're dimmed.

- **Networks** move among each other. Networks provided by a [soju bouncer](/guide/bouncers#soju) stay under their bouncer and move among themselves there; moving the bouncer takes them along.
- **Channels** always come before **private conversations**. A channel moves among its network's channels, and a conversation among its conversations.
- **New channels and conversations** go at the end of their group, like a new browser tab.
- **Auto-join follows.** Reordering a network's channels reorders its **Channels** list (the ones Vela joins when it connects) to match.

To put a network's channels and conversations back in alphabetical order, right-click the network and choose **Sort Channels A–Z** (it's also in the **Network** menu), or run **Network: Sort Channels A–Z** from [Search or Commands](/guide/command-palette#run-a-command) (<kbd>⇧⌘P</kbd>) for the network you're in.

With VoiceOver or Full Keyboard Access, use the **Move Up** and **Move Down** actions (**Move Left** and **Move Right** on tabs) instead of dragging.

## The Conversation

The header shows the channel name, how many people are in it and the topic. Click the topic to read all of it. When you may change it (you're a channel operator or half-operator, or the channel isn't set to `+t`, which lets only them), it opens as a field: edit it and press <kbd>Return</kbd>, <kbd>⌘Return</kbd> or **Set Topic**. Leave it empty to clear the topic.<Device mac> It stays open, with what you typed, while you're in another app; click elsewhere in the window or press <kbd>Esc</kbd> to close it.</Device> Colors and bold in a topic aren't shown there, so a topic you change loses them. On the right:

- **Search or Commands** is a field that searches your messages, or with <kbd>></kbd> typed first, lists every command and setting (<kbd>⇧⌘F</kbd>, <kbd>⇧⌘P</kbd>). In a narrow window, and with tabs in the title bar, it's a magnifying glass. See [Search or Commands](/guide/command-palette#search-or-commands).
- **Media** (picture icon) turns inline images and previews on or off for this channel. See [Inline media & privacy](/guide/inline-media).
- **Members** (people icon) shows or hides the member list (<kbd>⇧⌘M</kbd>).
- **Activity** (bell icon) counts your unread mentions in every channel, and opens [Activity](/guide/activity) to list them (<kbd>⇧⌘A</kbd>). Click one to go to its message.

The bell is beside the member list button in every layout, Focus and tabs in the title bar included, and with no channel selected. **View → Show Activity Button** hides it.

<kbd>⌘F</kbd> opens [Find in Conversation](/guide/command-palette#find-in-conversation)'s bar under the header (and the tabs), to find words in the conversation, as in Safari. <kbd>⌘G</kbd> goes to the next match, older, and <kbd>Esc</kbd> closes it.

With [tabs](/guide/tab-stacks) at the top or the bottom, you can hide the header. Right-click it and choose **Hide Channel Title Bar**, or use **View → Show Channel Title Bar**. The tabs move up into the title bar, and the topic moves behind the **ⓘ** button. See [Hide the channel title bar](/guide/tab-stacks#hide-the-channel-title-bar).

When the conversation's network is connecting, a bubble at the top of the messages says so, and when it's back, the bubble says **Connected** for a moment. When the network is offline, the bubble says so until it's back, with a **Reconnect** button; **×** puts it away until the next try. When it's offline because the network [didn't accept your login](/guide/adding-a-network#login-turned-down), the bubble says that ("Libera.Chat didn't accept your login"), with **Edit Network…** to correct it. The message field offers **Reconnect** too. If you've left a channel, it offers **Join** instead. Otherwise it ends with a smiley, which opens the [emoji and GIF picker](/guide/emoji-and-gifs), and a send button, unless you've hidden it. See [Sending messages](/guide/sending-messages).

Messages are separated by **day dividers**. A **New** marker shows where you stopped reading (in a busy channel, with a **Catch Me Up** button that [summarizes what you missed](/guide/apple-intelligence#catch-me-up)), and when you've scrolled up, a **Jump to Present** button takes you back to the newest messages. See [Messages & layouts](/guide/messages-and-layouts).

The messages work from the keyboard too. Press <kbd>⌥⌘2</kbd> to select one, move with <kbd>↑</kbd> and <kbd>↓</kbd>, and press <kbd>R</kbd> to reply, <kbd>E</kbd> to react or <kbd>Space</kbd> for all its actions; <kbd>Esc</kbd> goes back to the message field. See [The messages](/reference/keyboard-shortcuts#the-messages).

## Tiles

To see several conversations at once, split the conversation into **tiles**: **View → Tiles → Split Right** (<kbd>⌘D</kbd>) or **Split Down** (<kbd>⇧⌘D</kbd>), or right-click a channel and choose **Open in New Tile**. A window holds up to six, side by side, stacked or in a grid, each with its own header and message box. The one you type in is the active tile: the sidebar, the tabs and <kbd>⌘P</kbd> choose what it shows, and the member list follows it. <kbd>⌘[</kbd> and <kbd>⌘]</kbd> go from tile to tile, and **Close Tile** (<kbd>⌃⌘W</kbd>) closes one, keeping its conversation open. See [Tiles](/guide/tiles).

## The Member List

The list of people in the channel, grouped by rank. See [Member list](/guide/member-list). Drag its edge to resize it. In a window under 910 points wide, the sidebar steps back to its rail while the member list shows ([Window Sizes](/guide/window-sizes)), and **When There's No Room for Both Lists** in **Settings → Layout** chooses what gives way: see [When There's No Room for Both Lists](/guide/member-list#no-room).

## When the Window Gets Narrower {#narrow-windows}

Make the window narrower, beside another app or on a small screen, and Vela rearranges it so the conversation keeps room to be read. Each window, and each conversation in it, is Narrow, Medium or Wide, and Short when it isn't very tall, and Vela fits the layouts to each ([Window Sizes](/guide/window-sizes)):

- **Search or Commands** becomes a magnifying glass in the header.
- **Tabs shrink to fit**, the longest names first, then scroll, with every tab in the **»** menu. Tabs in the title bar move under it while fewer than three fit there, or wherever you choose. See [When Tabs Don't Fit](/guide/tab-stacks#when-tabs-dont-fit).
- **The sidebar steps back** to its rail while you show the member list, in a window under 910 points wide (Medium or Narrow) with the Sidebar layout. Hide the member list, or click the rail's sidebar button, and it's back. Once you set **When There's No Room for Both Lists** in **Settings → Layout** yourself (neither choice is selected until you do), the sidebar does as you set it there. See [When There's No Room for Both Lists](/guide/member-list#no-room).
- **Columns becomes Modern** in a conversation or tile too narrow for its columns, and a card says so, with **Keep Columns**. See [The Card](/guide/window-sizes#the-card).
- **In a short window or tile,** under 390 points tall, Comfortable density becomes Standard.
- **Tiles fold** to the one you're in, with "2 of 4" in its header, once there isn't room for each. See [When the Tiles Don't Fit](/guide/tiles#folding).

Make the window wider again, and everything is back as it was. Your text size stays as you set it at any size. To choose the message style, density or window layout for each size, use **By Window Size** in **Settings → Messages** and **Settings → Layout**: see [Choose for Each Size](/guide/window-sizes#by-window-size). To keep yours at every size, turn off its first row, **Fit layouts to the window** ([Keep Your Layout at Every Size](/guide/window-sizes#turn-it-off)).

<DeviceVideo name="narrow-window" devices="mac" alt="A window getting narrower on the Mac, with tabs in the title bar and the member list showing: its right edge is dragged slowly in. The tabs shrink, then move under the title bar, where Search or Commands shows as a field and then becomes a magnifying glass, and the tabs shrink again. Dragged back out, everything comes back as it was" />

## Moving Around

<DeviceVideo name="navigation" alt="Moving around Vela's window on a Mac: picking channels in the sidebar, collapsing it to the rail and floating it open by resting the pointer on it, then going to a conversation with Go to Conversation (⌘P)" />

| To | Press |
| --- | --- |
| Go to any channel or conversation | <kbd>⌘P</kbd> or <kbd>⌘K</kbd> |
| Previous / next tab of this network (wraps around) | <kbd>⇧⌘[</kbd> / <kbd>⇧⌘]</kbd> or <kbd>⌃⇧Tab</kbd> / <kbd>⌃Tab</kbd> |
| Previous / next network, back where you were on it | <kbd>⌃⌘[</kbd> / <kbd>⌃⌘]</kbd> |
| Previous / next conversation, across networks | <kbd>⌥⌘↑</kbd> / <kbd>⌥⌘↓</kbd> |
| Previous / next with unread messages | <kbd>⌥⇧⌘↑</kbd> / <kbd>⌥⇧⌘↓</kbd> |
| This network's channels and conversations 1–9 | <kbd>⌘1</kbd> … <kbd>⌘9</kbd> |
| Split Right / Split Down, into [tiles](/guide/tiles) | <kbd>⌘D</kbd> / <kbd>⇧⌘D</kbd> |
| Previous / next tile | <kbd>⌘[</kbd> / <kbd>⌘]</kbd> |
| Tile 1–6, while tiles are on screen | <kbd>⌘1</kbd> … <kbd>⌘6</kbd> |
| Focus the sidebar or tabs, the messages, the message box or the member list | <kbd>⌥⌘1</kbd>, <kbd>⌥⌘2</kbd>, <kbd>⌥⌘3</kbd> (or <kbd>⌘L</kbd>), <kbd>⌥⌘4</kbd> |
| Go round those four, forward / back | <kbd>F6</kbd> / <kbd>⇧F6</kbd> |
| Pick a message, to reply, react, copy… | <kbd>⌥⌘2</kbd>, then <kbd>↑</kbd> <kbd>↓</kbd> |
| Scroll the messages from the message box | <kbd>Page Up</kbd> <kbd>Page Down</kbd> <kbd>Home</kbd> <kbd>End</kbd> |

All of them are listed in [Keyboard shortcuts](/reference/keyboard-shortcuts).

### With the Keyboard Alone

Each part of the window can have the keyboard. **Go → Focus Sidebar** (or **Focus Tabs**), **Focus Messages**, **Focus Message Box** and **Focus Member List** go straight to one, and <kbd>F6</kbd> goes round them. With [tiles](/guide/tiles), <kbd>F6</kbd> goes through each tile's messages and message box in turn, and the others go to the active tile's. The row or tab the keyboard is on has a ring in your theme's focus color.

- **In the sidebar or the rail**, <kbd>↑</kbd> and <kbd>↓</kbd> select as they go, like Mail's mailbox list, and <kbd>Home</kbd> and <kbd>End</kbd> go to the first and the last. <kbd>←</kbd> goes from a channel to its network, and on a network folds its channels away. <kbd>→</kbd> shows them again. Type the first letters of a name to go to it. A sidebar that has [stepped back](/guide/member-list#no-room) for the member list comes forward, and the list hides.
- **In the tabs**, <kbd>←</kbd> and <kbd>→</kbd> select the tab beside, and <kbd>↑</kbd> and <kbd>↓</kbd> go between the network row and the channel row.
- **In the member list**, the keys move a highlight. See [Member list](/guide/member-list#with-the-keyboard).

<kbd>Return</kbd> or <kbd>Esc</kbd> goes back to the message box. Switching channels from the sidebar or the tabs leaves the keyboard there until you do.

When you come back to Vela with a shortcut, <kbd>⌘Tab</kbd> or the Dock, the keyboard goes to the message box, so you can type right away. It stays where it was when you were typing in another field, like Search or Commands or the palette, or moving through a list with the keyboard. A click that brings Vela forward goes where you clicked.

## The Dock Icon

Vela's Dock icon shows a badge with the number of mentions and private messages you haven't read yet, and a small amber mark when a network has gone offline. You can count every channel message instead, show a dot rather than a number, or have the icon bounce for mentions and private messages: see [The Dock icon](/guide/notifications#dock) in Notifications.
