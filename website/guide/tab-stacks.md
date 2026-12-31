---
title: Tab Stacks
description: Use Vivaldi-style two-level tab stacks instead of the sidebar, at the top, in the title bar or above the message field, with corners from square to pill, and every tab as a card on iPhone.
covers: [tiles, window-sizes]
---

# Tab Stacks

Instead of a sidebar, Vela can show your networks and channels as **two rows of tabs**, like [Vivaldi](https://vivaldi.com)'s tab stacks: one row for your networks, and below it the selected network's console, channels and private conversations.

<Screenshot src="/screenshots/preset-tabbed.webp" alt="Tab stacks at the top of the window: a row of networks above a row of channels, with the selected tab merging into the conversation" caption="Tabs at the top." eager />

Turn them on by choosing **Tabs** or **Compact Tabs** in **Settings → Presets**<Device mac> or **View → Layout**</Device> (see [Window Layout](/guide/presets#window-layout)), or the **Tabs** card under **Navigation** in **Settings → Layout**. The settings in its **Tabs** section apply while you use tabs.

## Placement

Put the tab stacks where they suit you, in **Settings → Layout → Placement**<Device mac> or **View → Layout**</Device>:

- **Top** (`top`), just below the channel header. The selected tab merges into the conversation, like a browser tab.
- **Title bar** (`titleBar`), <Device mac>next to the window buttons</Device><Device touch>at the top, in place of the channel's title</Device>. Your networks become a compact segmented group with the channel tabs beside them, and the topic [floats over the messages](#topic-over-messages). This saves the most room.
- **Bottom** (`bottom`), just above the message field, with tabs hanging from the conversation. It isn't one of the window layouts in **Settings → Presets**, which says **Customized** while the tabs are at the bottom.

Wherever the tabs are, the [Activity](/guide/activity) bell stays beside the member list button.

<Screenshot src="/screenshots/tabs-title-bar.webp" alt="Tab stacks in the title bar: networks in a segmented group beside the window buttons, followed by channel tabs, with the channel's topic in a strip over the messages" alt-iphone="Tabs in the title bar chosen on iPhone, where too few fit beside the networks: the channel title bar shows, with the network and channel tabs under it, as When Tabs Don't Fit's Tabs has them" alt-ipad="Tab stacks at the top of the screen on iPad, in place of the channel's title: networks in a segmented group, then channel tabs, with the buttons on the right and the channel's topic in a strip over the messages" caption="In the title bar." />

<Screenshot src="/screenshots/tabs-bottom.webp" alt="Tab stacks at the bottom of the window, just above the message field" caption="At the bottom, above the message field." />

### When Tabs Don't Fit {#when-tabs-dont-fit}

In the title bar, your networks and the title bar's buttons come first, so the channel tabs get what's left. <Device mac>In a narrow window</Device><Device iphone>On an iPhone held upright</Device><Device ipad>In a narrow window, or on an iPad mini held upright</Device>, with several networks or big text, that can be no room at all. **When Tabs Don't Fit**, under **Placement** in **Settings → Layout**, picks what shows instead while fewer than three channel tabs fit beside your networks:

- **Tabs** (`top`, the default): the tabs move under the channel title bar.
- **Tabs at the Bottom** (`bottom`): above the message box.
- **Sidebar** (`sidebar`): the sidebar takes the tabs' place.
- **Focus** (`focus`): just the conversation; <Device mac>⌘P</Device><Device touch>tap its name</Device> to go to another.
- **Keep Compact Tabs** (`none`): they stay, and the ones that don't fit are in the **»** menu<Device iphone> and **All Conversations**</Device>.

The tabs go back into the title bar once four fit, so a window resized across the edge doesn't flip back and forth. **Placement** stays **Title bar** the whole time. Each choice is a picture of the layout, as in **Settings → Presets**. In settings.json it's [`tabs.titleBarFallback`](/reference/settings#tabs.titleBarFallback), and like the rest of the layout, each device keeps its own.

With tabs, Vela keeps your window layout at every [window size](/guide/window-sizes): only **When Tabs Don't Fit** moves the tabs, and it goes by how many fit, not by the size. To choose a window layout for a size yourself, such as **Tabs** in Narrow windows and **Compact Tabs** in the rest, use **By Window Size**, under the **Navigation** cards in **Settings → Layout** ([Choose for Each Size](/guide/window-sizes#by-window-size)). Tabs in the title bar follow **When Tabs Don't Fit** at whichever size you choose them for.

### The Topic Over the Messages {#topic-over-messages}

With tabs in the title bar, a channel's topic floats over the top of the messages in your theme's colors, and the messages show through it, softly blurred. Scroll up to older messages and it slides away under the title bar, so nothing you're reading is behind it; come back to the newest and so does the topic. It also makes way for a message you select with the keyboard, and for [Find in Conversation](/guide/command-palette#find-in-conversation).

Its links work as they do in messages. <Device mac>Click</Device><Device touch>Tap</Device> the rest of it, or the **ⓘ** button, for the whole topic, who set it, and to change it where you may. A long topic shows its first three lines.

In **Settings → Layout → Tabs**:

- **Show the topic over the messages** turns it off, and leaves the topic behind the **ⓘ** button ([`tabs.showTopic`](/reference/settings#tabs.showTopic)).
- **Topic opacity** goes from **Clear** to **Solid**, 65% by default ([`tabs.topicOpacity`](/reference/settings#tabs.topicOpacity), `0` to `1`).
- **Topic blur** is how much the messages behind it are blurred, from **None** to **Full**, 50% by default ([`tabs.topicBlur`](/reference/settings#tabs.topicBlur), `0` to `1`).

With Reduce Transparency or Increase Contrast on, the topic is always solid. With Reduce Motion on, it comes and goes without sliding. Themes can color it with [`titleBar.topicBackground`, `titleBar.topicForeground` and `titleBar.topicLink`](/reference/theme-tokens#title-bar).

### Hide the Channel Title Bar

With tabs at the top or the bottom, the channel title bar shows the channel's name, how many people are in it and the topic. To give that room to the conversation, <Device mac>right-click</Device><Device touch>touch and hold</Device> the title bar and choose **Hide Channel Title Bar**. The tabs move up into the title bar<Device mac>, next to the window buttons</Device>, and the topic [floats over the messages](#topic-over-messages).

To bring it back, <Device mac>right-click</Device><Device touch>touch and hold</Device> an empty part of the title bar, before or after the tabs, and choose **Show Channel Title Bar**. The tabs go back where they were, at the top or the bottom. If they've been in the title bar since you opened Vela, they go to the top. A tab still has its own menu.

<Device mac>**View → Show Channel Title Bar** does the same. It has a checkmark while the title bar is showing. </Device>Hiding the title bar is the same as choosing **Title bar** for **Placement**, so **Settings → Layout** shows the change. With the sidebar or the [Focus layout](/guide/presets#focus), the title bar always shows.

With VoiceOver, the channel's name in the title bar has a **Hide Channel Title Bar** action, and the channel tabs in the title bar have **Show Channel Title Bar**.

## Roundness

**Roundness** goes from **Square** (0%) to **Pill** (100%), 35% by default, with a row of sample tabs under it that follows along. From 80% up, tabs become free-standing pills rather than tabs attached to the conversation. In settings.json it's a number from `0` to `1`.

<Screenshot src="/screenshots/tabs-square.webp" alt="Square tabs at the top of the window" caption="Roundness 0: square tabs." />

<Screenshot src="/screenshots/tabs-pill.webp" alt="Pill-shaped tabs at the top of the window" caption="Roundness 1: pills." />

## The Network Row

The row of network tabs shows each network's connection status and a badge when something there mentions you. With **Network row** set to **Auto** (the default), it's hidden while you're connected to just one network, and that network's name appears on its console tab instead. Choose **Always** to keep it<Device mac>, or turn on **View → Layout → Always Show Server Row** (dimmed with the sidebar and in Focus, which have no network row)</Device>. Choose **Hidden** to leave it out however many networks you have, and switch with <Device mac><kbd>⌃⌘[</kbd> and <kbd>⌃⌘]</kbd> or [Search or Commands](/guide/command-palette)</Device><Device touch>[Search or Commands](/guide/command-palette), or <kbd>⌃⌘[</kbd> and <kbd>⌃⌘]</kbd> on a keyboard</Device>; [Activity](/guide/activity) still tells you about mentions on the others. While you have [tiles](#tiles), it always shows, with the **Tiles** tab first.

A [soju](/guide/bouncers#soju) bouncer has no tab beside its networks', so with one network through soju, **Auto** hides the row. The bouncer's tab shows while you have its console open, which you can do from Search or Commands, and when the bouncer turns your login down.

## More Options

| Setting | What it does |
| --- | --- |
| **Tab height** | From 22 to 40 points (28 by default). Text and padding scale with it. |
| **Unread badges** | Unread and mention counts on tabs. |
| **Close buttons** | A **×** in place of a tab's **#** or avatar when you point at it. Turn it off to close tabs with a middle-click, <kbd>⌘W</kbd> or the tab's menu. |

## Using Tabs

<DeviceVideo name="tabs" alt="Using tab stacks: switching networks in the top row and channels in the row below, opening a tab's menu, and moving a tab to a new place" />

- <Device mac>**Click**</Device><Device touch>**Tap**</Device> a tab to switch to it; <Device mac>**right-click**</Device><Device touch>**touch and hold**</Device> it for the same actions as in the sidebar (mark as read, mute, inline media, translation, Catch Me Up, leave, hide, remove, close).
- **×** takes the place of a channel or conversation tab's **#** or avatar when you point at it. On a channel, it **leaves and removes** it: the tab goes. On a private conversation, it closes the conversation. Only that spot does this: a click anywhere else on the tab switches to it, and even the narrowest tab, or one with a short name like **#dn**, leaves more than half of itself for that. A **middle-click** anywhere on a tab does the same as its **×**.
- **Through a bouncer** (ZNC or soju), a channel's **×** leaves it only in Vela: the bouncer stays in it, **detached**, and keeps its history, and the tab stays, dimmed, so you can join again and catch up. On a detached channel, **×** **hides** the tab; the channel stays on the bouncer. To make **×** remove channels from the bouncer instead, turn on **Closing a channel removes it from the bouncer** in **Settings → Networks → Channels**. See [Through a bouncer](/guide/joining-channels#through-a-bouncer).
- The **×**'s tooltip, and the action VoiceOver offers among each tab's actions, say what it does: **Remove Channel**, **Leave Channel**, **Hide Channel** or **Close Conversation**.

  ::: device touch
  With no pointer, there's no **×**: touch and hold the tab and choose **Leave Channel**, **Remove Channel…** or **Close Conversation** from its menu. With a trackpad or mouse, iPad shows the **×** when you point at a tab.
  :::
- Vela asks before leaving or removing a channel; see [Leave or remove](/guide/joining-channels#leave-or-remove) to turn that off.

- **Closed a tab by mistake?** <Device mac><kbd>⌘Z</kbd> puts it back right away, and **File → Reopen Closed Channel** (<kbd>⇧⌘T</kbd>) reopens removed and hidden channels and closed conversations, newest first. **File → Recently Closed** lists the last 20.</Device><Device touch>Tap **Undo** in the notice that shows for a few seconds (or press <kbd>⌘Z</kbd> with a keyboard) to put it back right away. **Reopen Closed Channel**, in [Search or Commands](/guide/command-palette#run-a-command), reopens removed and hidden channels and closed conversations, newest first, and the palette has **Reopen #channel (network)** for each of the last 20. On iPad, the menu bar's **File** menu has them too (<kbd>⇧⌘T</kbd>).</Device> A reopened tab goes back where it was.
- **Move a tab** among its own kind: networks among networks, channels among the network's channels, and private conversations among its conversations.<Device mac> Drag it along its row: it passes a neighbor once its edge crosses that tab's middle, as in a browser, and <kbd>Esc</kbd> cancels.</Device><Device touch> Touch and hold it and choose **Move Left** or **Move Right** (**Move Network Left** or **Move Network Right** on a network): a drag scrolls the row instead.</Device> From the keyboard, <kbd>⌥⇧⌘[</kbd> and <kbd>⌥⇧⌘]</kbd> move the selected tab one place, and <kbd>⌃⌥⌘[</kbd> and <kbd>⌃⌥⌘]</kbd> move its network (also in the **Network** menu). The sidebar uses the same order. See [Arranging networks and channels](/guide/the-window#arranging-networks-and-channels).
- <kbd>⌘1</kbd> to <kbd>⌘9</kbd> jump to the selected network's first nine channels and conversations, in the order their tabs are in. The console tab has no number. While [tiles](#tiles) are on screen, <kbd>⌘1</kbd> to <kbd>⌘6</kbd> go to the tiles instead.
- <kbd>⇧⌘[</kbd> and <kbd>⇧⌘]</kbd> (or, on a Mac, <kbd>⌃⇧Tab</kbd> and <kbd>⌃Tab</kbd>) go to the previous and next tab, wrapping around at the ends. <kbd>⌃⌘[</kbd> and <kbd>⌃⌘]</kbd> go to the previous and next network, on the tab you were last on there.
- **With the keyboard alone**, <kbd>⌥⌘1</kbd> (**Go → Focus Tabs**) or <kbd>F6</kbd> puts the keyboard on the selected tab, with a ring in your theme's focus color. <kbd>←</kbd> and <kbd>→</kbd> select the tab beside it, <kbd>Home</kbd> and <kbd>End</kbd> the first and the last, and <kbd>↑</kbd> and <kbd>↓</kbd> go between the network row and the channel row. The keyboard stays on the tabs as you switch. <kbd>Return</kbd> or <kbd>Esc</kbd> goes back to the message box. See [Keyboard shortcuts](/reference/keyboard-shortcuts#tabs).
- The **+** at the end of a row joins a channel or adds a network.

::: device mac
**File → Close Tab** (<kbd>⌘W</kbd>) does what the selected tab's **×** does, asking first where that asks. The menu item says which: **Remove Channel…**, **Leave Channel…**, **Hide Channel** or **Close Conversation**. **File → Close Window** is <kbd>⇧⌘W</kbd>.
:::

::: device ipad
With a keyboard, **File → Close Tab** (<kbd>⌘W</kbd>) does what the selected tab's **×** does, asking first where that asks. The menu bar's item says which: **Remove Channel…**, **Leave Channel…**, **Hide Channel** or **Close Conversation**. With Settings in front, it closes Settings, as on the Mac, and the item says **Close Settings**. With another sheet or Activity in front, it leaves the tab behind alone, and on a network's console, which has no **×**, it does nothing. It never closes Vela's window: the window's controls do that.
:::

::: device iphone
With a keyboard, <kbd>⌘W</kbd> does what the selected tab's **×** does, asking first where that asks: it removes, leaves or hides the channel, or closes the conversation. With Settings open, it closes Settings.
:::

::: device touch
With tabs there's no sidebar for Settings' gear, so the gear is at the end of the title bar, after the bell, or at the end of the tabs when they're in the title bar. See [Settings](/guide/getting-around#settings).
:::

## Tiles {#tiles}

With [tiles](/guide/tiles), several conversations on screen at once, the tiles are a tab stack of their own. A **Tiles** tab (**Tiles · 3**) comes first in the network row, and while it's selected, the row below has a tab for each tile, in reading order, instead of the network's channels:

- <Device mac>Click</Device><Device touch>Tap</Device> a tile's tab to make that tile the active one, the one you type in. <kbd>⌘1</kbd> to <kbd>⌘6</kbd> go to them too.
- A tile's **×** is **Close Tile**: the tile goes, and its conversation stays open. Its tooltip says so.
- <Device mac>Right-click</Device><Device touch>Touch and hold</Device> a tile's tab for the tile's menu (**Close Tile**, **Split**, **Swap With**, **Untile**…) and the conversation's.
- <Device mac>Clicking</Device><Device touch>Tapping</Device> a network's tab **parks** the tiles and shows that network's tabs, on the conversation you were last on there that isn't in a tile. The **Tiles** tab brings them back as they were.

**Tile Tab Stack**<Device mac ipad> (**View → Tiles**)</Device><Device iphone> (among the commands)</Device> shows the network you're on in tiles, as many of its conversations as fit, and **Untile** goes back to one conversation. See [Tiles and Tabs](/guide/tiles#tabs).

<Device mac>Drag a tab out of its row to drop it onto the tiles, or onto the conversation to make the first split.</Device><Device touch>Touch and hold a tab until it lifts, then drag it onto the tiles, or onto the conversation to make the first split.</Device> See [Drag a Conversation onto the Tiles](/guide/tiles#drag).

## Tabs on iPhone <Badge text="iPhone" /> {#iphone}

On iPhone, a row shows only a few tabs: swipe along it for the others. A swipe on a row of tabs is always the tabs', never the member list's: swipe left on the conversation for that. In place of the **»** menu, the channel row ends with a grid button, **All Conversations**, which opens **Conversations**: every open channel and conversation as a card, grouped by network, with its unread or mention badge and the last thing said in it. The one you're in is outlined in your accent color.

<Screenshot device="iphone" src="/screenshots/ios/iphone-tab-overview.webp" alt="Conversations on iPhone: cards for each channel and private conversation under their network's name, each with its unread badge and the last message, the selected one outlined in the accent color, and Done at the top right" caption="All Conversations, from the grid button at the end of the tabs." />

Tap a card to open it, or touch and hold it for the tab's menu. **Done** closes the overview. At the largest text sizes, the cards are one to a row. An iPad window too narrow for the sidebar shows the same button. See [Getting Around on iPhone and iPad](/guide/getting-around#tabs).

## When a Row Runs Out of Room {#row-out-of-room}

A row shows every tab before it scrolls, like Vivaldi:

- **Tabs shrink to fit.** When a row's tabs are too wide for the window, the tabs you're not on get narrower, longest names first: short names like **#dn** stay whole, and the longer ones are all cut to the same width.
- **The selected tab is always whole.** Its neighbors make room for it, and they grow and shrink smoothly as you switch tabs.
- **Cut names fade out** on the right instead of ending in "…", and take the room of their **#** or avatar first ([Long Names](#long-names)). Any unread or mention badge stays in full, and the tab's tooltip and VoiceOver always give the whole name.
- **No tab gets narrower than about 58 points** at the default tab height (it grows with **Tab height** and rounder corners). When the tabs wouldn't fit even at that width, the row **scrolls** instead: every tab shows its whole name, the row fades at its edges, and a **»** menu lists every tab. Selecting a tab scrolls it into view.
- Going back from scrolling to shrinking takes a little more room than going the other way, so a row doesn't flick between the two as you resize the window.

The network row in the strip works the same way. In the title bar, networks keep their whole names in their compact group, and it scrolls when there are too many.

### Long Names

A tab cut to fit drops its **#**, or the picture before a private conversation, and its name starts in its place, so more of it shows. <Device mac>The **×** is still there when you point at the start of the tab. </Device>Once there's room again, the tab is whole and its **#** comes back. Channels on one network whose names differ only in their **#**s, like **#linux** and **##linux** on Libera.Chat, keep theirs, so you can tell them apart.

To keep every **#**, turn off **Hide the # when a name doesn't fit** in **Settings → Layout → Sidebar and Tabs**. It applies to the [sidebar](/guide/the-window#the-sidebar) too.

The settings on this page are also keys in [settings.json](/reference/settings#tabs): `tabs.placement`, `tabs.roundness`, `tabs.serverRow`, `tabs.height`, `tabs.showUnreadBadges` and `tabs.showCloseButtons`, and for long names, [`navigation.hidePrefixWhenCut`](/reference/settings#navigation.hidePrefixWhenCut).
