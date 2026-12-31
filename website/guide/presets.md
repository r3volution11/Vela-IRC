---
title: Presets
description: Pick Vela's window layout, message style (Modern, Classic IRC, Columns or Custom) and density, each on its own. Presets never change your theme.
covers: [window, tab-stacks, messages, window-sizes]
---

# Presets

**Settings → Presets** sets up Vela's <Device mac>window</Device><Device touch>screen</Device> in three choices that combine freely. <Device mac>Open Settings with **Vela → Settings…** (<kbd>⌘,</kbd>).</Device><Device touch>Open Settings with the gear at the bottom of the sidebar, or at the end of the title bar with tabs or in Focus.</Device> You choose:

- a **window layout**: where your networks and channels live;
- a **message style**: how each message is laid out;
- a **density**: how much room messages get.

To go through these with the theme and text size, a page at a time, use [Customize Appearance](/guide/first-launch#make-it-yours): <Device mac>**Customize Appearance…** is at the top of Settings → Presets, with **Set Up Vela…**</Device><Device touch>**Customize Appearance…** is at the top of Settings' list</Device>.

Pick any layout with any style and any density. Each row changes only its own settings, in one go, so choosing a layout never touches your message style, your font, your media settings or anything else you've set. **Presets never change your theme.**

Your picks show at every size of window, but where they'd squeeze the conversation: Columns shows as Modern in a narrow window or tile, the Sidebar layout's sidebar steps back to its rail while the member list shows in a window under <Device mac>910</Device><Device touch>1,120</Device> points wide, and Comfortable shows as Standard in a short one. To choose for each size yourself, or keep your picks at every size with **Fit layouts to the window** off, see [Window Sizes](/guide/window-sizes).

<Screenshot src="/screenshots/settings-presets.webp" alt="Settings → Presets: Set Up Vela… and Customize Appearance… at the top, then four window layout cards, four message style cards and three density cards, each with a little 8-bit picture in the theme's colors, and a preview of messages" alt-iphone="Settings → Presets: four window layout cards, four message style cards and three density cards, each with a little 8-bit picture in the theme's colors, and a preview of messages" alt-ipad="Settings → Presets: four window layout cards, four message style cards and three density cards, each with a little 8-bit picture in the theme's colors, and a preview of messages" />

Each card has a little 8-bit picture of what it changes, in your theme's colors: the whole window for a layout, a few messages for a style or a density. The **Preview** under them is your chat as it looks now, with your theme, font and other message settings. **Make It Yours**, at the bottom, links to **Layout**, **Messages**, **Media** and **Themes** for everything else.

The cards work from the keyboard: <kbd>Tab</kbd> goes from row to row, <kbd>←</kbd> and <kbd>→</kbd> move between the cards in a row (<kbd>Home</kbd> and <kbd>End</kbd> go to the first and the last), and <kbd>Space</kbd> or <kbd>Return</kbd> picks one. VoiceOver reads each card as a button, says which one is selected, and says when a row is customized.

You can also choose from:

- [Search or Commands](/guide/command-palette#run-a-command)<Device mac> (<kbd>⇧⌘P</kbd>)</Device>: **Layout: Tabs on Top**, **Message Style: Columns**, **Density: Compact** and the rest. Type `>layout`, `>message style` or `>density` to list them.
- the **Presets** section at the top of **Settings → Appearance**: a row each for **Window Layout**, **Message Style** and **Density**, with the same pictures, smaller, and **Customized** beside a row when no choice matches.<Device touch> Above the default text size, a name under its picture takes two lines where one doesn't fit, and at the accessibility text sizes each row's choices are a list, every picture with its name beside it, so no name is cut off.</Device> They work from the keyboard like the cards. **All Presets** brings you here.

::: device mac ipad
The **View** menu<Device ipad>, in the menu bar with a keyboard,</Device> has them too: **View → Layout**, **View → Message Style** and **View → Density**, with a checkmark next to the choice your settings match. **View → Layout** also has **Tabs at Bottom** and **Always Show Server Row** (with tabs only), and **View → Message Style** has **Show**, **Collapse** and **Hide Join/Part Messages**.
:::

<Screenshot src="/screenshots/settings-appearance-presets.webp" alt="The Presets section at the top of Settings → Appearance: rows of little 8-bit pictures for the window layouts, message styles and densities, with Sidebar, Modern and Standard selected" />

## Window Layout

| Layout | What you get |
| --- | --- |
| **Sidebar** | Networks and channels in a list on the left, which can fold down to an icon rail (<kbd>⌃⌘S</kbd>). Vela's default. |
| **Tabs on Top** | Browser-style [tab stacks](/guide/tab-stacks) under the channel title bar: a row of networks over a row of channels. |
| **Tabs in Title Bar** | Compact tabs in the title bar<Device mac>, beside the window buttons</Device>. The topic [floats over the messages](/guide/tab-stacks#topic-over-messages). The most room for the conversation with tabs. |
| **Focus** | No sidebar and no tabs: just the conversation, with the channel's name and topic above it. |

::: device iphone
On iPhone, the conversation fills the screen whichever you choose. **Sidebar** is a panel you swipe in from the left, or a rail of your networks with **Sidebar: Rail** in **Settings → Layout**. With tabs, a row shows a few at a time, and **All Conversations** at its end shows them all. See [Getting Around on iPhone and iPad](/guide/getting-around).
:::

::: device ipad
On iPad, **Settings → Layout** has two more choices: **Rail and Channels**, a rail of your networks with one network's channels beside it, and **Floating** panes, a little in from the screen's edges. See [The Wide Layout on iPad](/guide/getting-around#ipad).
:::

### Focus

<Screenshot src="/screenshots/layout-focus.webp" alt="The Focus layout: no sidebar and no tabs, only the channel's name, member count and topic above the conversation, with the member list on the right" caption="Focus, with the member list showing." />

Focus takes away everything you use to move between channels, so the conversation has the whole window, with the channel's name, how many people are in it and its topic above it. Pick its card here, <Device mac>choose **View → Layout → Focus**, </Device>or use the **Focus** card under **Navigation** in **Settings → Layout**. To switch channels:

::: device touch
Tap the conversation's name at the top. It opens **Go to Conversation…**, and a count beside the name says how many mentions are waiting in other conversations. With a keyboard, these work too:
:::

- press <kbd>⌘P</kbd> (or <kbd>⌘K</kbd> on a Mac) for **Go to Conversation…** and type a few letters of the channel (network consoles are there too);
- press <kbd>⌘1</kbd>–<kbd>⌘9</kbd> for the network's first nine channels and conversations, in the order the tabs would show them;
- use **Go → Next Unread** (<kbd>⌥⇧⌘↓</kbd>), **Next Conversation** (<kbd>⌥⌘↓</kbd>), **Next Network** (<kbd>⌃⌘]</kbd>) and the rest of the **Go** menu.

With no sidebar or tabs to show unread counts, **Go to Conversation…** shows them instead, with a badge for mentions, and the [<Device mac>Dock icon's</Device><Device touch>app icon's</Device> badge](/guide/notifications#dock-badge) and notifications tell you about new messages. The [Activity](/guide/activity) bell above the conversation lists your mentions in every channel, and takes you to each one (<kbd>⇧⌘A</kbd>). With no **+** button, add a network or find channels from the<Device mac> **File** menu (<kbd>⇧⌘N</kbd> and <kbd>⌘J</kbd>) or the</Device> command palette (**Network: Add Network…** and **Channel: Find Channels…**). What a channel's <Device mac>right-click </Device>menu does is in [Search or Commands](/guide/command-palette#run-a-command) too, such as **Buffer: Mute** and **Channel: Leave #channel**.

::: device mac ipad
**Go → Focus Sidebar** (<kbd>⌥⌘1</kbd>) has nothing to go to in Focus, so <kbd>F6</kbd> goes round the messages, the message box and the member list. **View → Collapse Sidebar**, **Show Channel Title Bar**, **View → Layout → Always Show Server Row**, **Network → Move Channel** and **Move Network** are for the other layouts, so they're dimmed, and Search or Commands leaves them out.
:::

Earlier versions of Vela don't know Focus: if one of them reads your settings.json, it shows the sidebar.

### Tabs at the Bottom

Tabs can also sit at the bottom, above the message box (<Device mac>**View → Layout → Tabs at Bottom**, or </Device>**Settings → Layout → Placement**). It isn't one of the four cards, so the Window Layout row says **Customized** while they're there.

## Message Style

| Style | What you get |
| --- | --- |
| **Modern** | The name and time on one line, the message below, and one name for a run of messages from the same person, like Slack or Discord. Vela's default. |
| **Classic IRC** | `[time] <nick> message` on one line, in a monospaced font, like [Textual](https://www.textualapp.com) or [irssi](https://irssi.org). |
| **Columns** | The time, a right-aligned column of names, then the message, like [WeeChat](https://weechat.org). |
| **Custom** | Each message in a format you pick or write, such as `<nick> [time]` above the message. See [Custom](/guide/messages-and-layouts#custom). |

A style sets the [message layout](/guide/messages-and-layouts) and whether chat uses the monospaced font. Classic IRC turns the monospaced font on; Modern, Columns and Custom turn it off. Custom keeps the format you chose in **Settings → Messages**. Everything else about messages, like timestamps, avatars, nick colors and join and part messages, stays as you have it.

The **Layout** cards in **Settings → Messages** change only the layout, not the font. So the Classic layout without the monospaced font, or Modern with it, shows as a customized message style.

## Density

**Compact**, **Standard** and **Comfortable** set the space between the lines of a message and the space between messages together:

| Density | Between lines | Between messages |
| --- | --- | --- |
| **Compact** | 2 points | 4 points |
| **Standard** | 3 points | 10 points |
| **Comfortable** | 6 points | 18 points |

Standard is Vela's default. Compact fits the most messages on screen while keeping Modern's groups apart; Comfortable is for easy reading. For tighter spacing still, set it in **Settings → Messages** (the row then shows **Customized**).

**In a short window or tile,** under <Device mac>390</Device><Device touch>480</Device> points tall<Device iphone>, as on an iPhone held sideways</Device>, Comfortable shows as Standard, so more messages fit. Compact, Standard and spacing you set yourself stay as they are, and this row still shows your choice. To choose the density there, use **Density in Short Windows**, under **By Window Size** in **Settings → Messages** ([Choose for Each Size](/guide/window-sizes#by-window-size)), or turn off **Fit layouts to the window**, its first row, to keep yours at every size.

**Density never changes your font size**, so it never undoes a size you chose yourself. Change that <Device mac>with **View → Bigger** (<kbd>⌘+</kbd>) and **Smaller** (<kbd>⌘−</kbd>), or </Device>in **Settings → Messages**<Device touch>, or with your text size in the Settings app</Device>.

## Customized

Each row shows which choice your settings match. If you've changed one of a row's settings yourself, say the message spacing in **Settings → Messages**, no card is selected and the row says **Customized**. Under it, a line says what's different ("Customized: 2 pt between lines and 6 pt between messages", say), with **Fine-tune in Layout** or **Fine-tune in Messages** to go where you can change it.

Picking a card again resets just that row's settings and leaves the other rows alone. Your own changes elsewhere, like your font size, media and unread settings, are never touched.

## What Each Choice Sets

Every choice writes only the settings in its row. A dash means it leaves that setting alone. Each setting links to what it does.

<!--@include: ../_generated/presets.md-->

A choice that matches Vela's default is removed from [settings.json](/customize/settings-json) rather than written, so it keeps following the default. Choosing **Sidebar**, **Modern** and **Standard** on a new install leaves settings.json as it was.

## Coming from an Earlier Version

Vela 1.5 replaced the four one-click presets (Classic IRC, Modern Chat, Tabbed and Focus) with these three rows. Updating changes nothing on screen: your settings stay exactly as they were, and each row shows the choice they match.

| If you used | Window Layout | Message Style | Density |
| --- | --- | --- | --- |
| **Classic IRC** | Sidebar | Classic IRC | Customized (1 and 2 points) |
| **Modern Chat** | Sidebar | Modern | Standard |
| **Tabbed** | Tabs on Top | Modern | Customized (2 and 8 points) |
| **Focus** | Tabs in Title Bar | Columns | Customized (2 and 3 points) |

The old presets also set things like the font size, media sizes and how unread messages show. Those stay as they were; change them in **Settings → Messages** and **Settings → Media**. If you used the old **Focus** preset, the new **Focus** layout goes further: no tabs at all.

## Making Your Own

There's no "save as preset", but every value is a key in [settings.json](/customize/settings-json), so you can keep your favorite setup in a file and paste it back whenever you like.
