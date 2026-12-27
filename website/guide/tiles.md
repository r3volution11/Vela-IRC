---
title: Tiles
description: Show several conversations at once in one window, side by side, stacked or in a grid, each with its own message box. Up to six tiles on a Mac, four on iPad and two on iPhone.
covers: [tab-stacks, window-sizes]
---

# Tiles

**Tiles** show several conversations at once in one window. Each tile has its own header, messages and message box, so you can keep an eye on a busy channel while you talk in another, or keep a private conversation beside the channel it started in. A window holds up to six tiles on a Mac, four on iPad and two on iPhone.

<Screenshot src="/screenshots/tiles-side-by-side.webp" alt="Vela's window in Vela Night with two tiles side by side: #vela on the left, the active tile, its message box outlined in the focus color, and #vela-offtopic on the right, with translated messages. In the sidebar, #vela and #vela-offtopic each have the tiles symbol with ⌘1 and ⌘2, and the member list shows #vela's members" alt-iphone="Vela on an iPhone held upright, in Vela Night, with two tiles one above the other: #vela at the top, the active tile, its message box outlined in the focus color, and #vela-offtopic below it, with messages translated from Japanese and German" caption="Two tiles side by side. #vela is the active one." caption-iphone="Two tiles, one above the other on iPhone. #vela is the active one." eager />

## Open a Tile {#open}

::: device mac
- **View → Tiles → Split Right** (<kbd>⌘D</kbd>) opens a new tile to the right of the one you're in, and **Split Down** (<kbd>⇧⌘D</kbd>) opens one below it. The new tile is [empty](#empty-tile), ready for you to choose what it shows.
- **Right-click** a channel or private conversation in the sidebar or the tabs and choose **Open in New Tile**. It opens to the right of the tile you're in.
- **Drag** a tab, or a row in the sidebar, out of its row and onto a tile. See [Drag a Conversation onto the Tiles](#drag).
:::

::: device ipad
- **Touch and hold** a channel or private conversation in the sidebar or the tabs and choose **Open in New Tile**. It opens to the right of the tile you're in.
- **Drag** it onto a tile: touch and hold it until it lifts, then move it. See [Drag a Conversation onto the Tiles](#drag).
- **With a keyboard,** **View → Tiles → Split Right** (<kbd>⌘D</kbd>) opens a new, [empty](#empty-tile) tile to the right of the one you're in, and **Split Down** (<kbd>⇧⌘D</kbd>) opens one below it. Once you have tiles, each tile's menu has them too.
:::

::: device iphone
- **Touch and hold** a channel or private conversation in the sidebar, the tabs or **All Conversations** and choose **Open in New Tile**. With your iPhone upright, it opens below the conversation you're in, and side by side with it when you turn your iPhone.
- **Or choose Split:** among the commands in [Search or Commands](/guide/command-palette#search-or-commands) (**Tiles: Split**), or with a keyboard, <kbd>⌘D</kbd>. It opens a new, [empty](#empty-tile) tile.
:::

The new tile becomes the active one, with the keyboard in it. A conversation is only ever in one tile: **Open in New Tile** isn't offered for one that's in a tile already.

<DeviceVideo name="tiles" devices="mac ipad" alt="Tiles on the Mac: Split Right (⌘D) opens an empty tile, where #swift is chosen, and Split Down (⇧⌘D) another, for #vela-offtopic. marisol's conversation is dragged from the sidebar onto the bottom of #vela's tile, which splits to take it, the divider between the columns is dragged to the left, and Tiles: Grid evens out the four tiles" alt-ipad="Tiles on iPad: #swift, touched and held in the sidebar, opens beside #vela with Open in New Tile. marisol's conversation is dragged from the sidebar onto the bottom of #swift's tile, which splits to take it, and a tap in #vela's tile makes it the active one" />

## Choose a Conversation {#empty-tile}

A new tile from **Split Right** or **Split Down**<Device iphone> (**Split** on iPhone)</Device> starts empty. It says **Choose a Conversation**, with a search field that has the keyboard and your recent conversations under it, leaving out the ones already in a tile.

<Device mac>Click</Device><Device touch>Tap</Device> one to show it in the tile, or type a few letters of its name to find it. <Device touch>With a keyboard, </Device><kbd>↑</kbd> and <kbd>↓</kbd> pick one and <kbd>Return</kbd> opens it. The **×** at the tile's top right closes it, and so does <kbd>Esc</kbd> with nothing typed.

## What a Tile Shows {#what-a-tile-shows}

With tiles on screen, the sidebar, the tabs and **Go to Conversation…** (<kbd>⌘P</kbd>) choose what the [active tile](#active-tile) shows: the conversation you pick takes the place of the one there. If it's in a tile already, that tile becomes the active one instead.

Each tile has a size of its own, by its own room, as a window does: in a narrow tile, Columns shows as Modern, and in a short one, Comfortable spacing shows as Standard, while the tile beside it keeps yours. With **Fit layouts to the window** off, every tile keeps yours at any size. See [Window Sizes](/guide/window-sizes#what-is-measured).

In the sidebar and in Go to Conversation, a conversation that's in a tile has the tiles symbol (a square split in four) beside its name, and while the tiles are on screen, the shortcut to its tile: **⌘2** for the second. VoiceOver reads it as "In tile 2, Command 2".

## The Active Tile {#active-tile}

One tile is the active one: the one you type in. <Device mac>Click</Device><Device touch>Tap</Device> anywhere in a tile to make it active; the <Device mac>click</Device><Device touch>tap</Device> still does what it would, so a <Device mac>click</Device><Device touch>tap</Device> on a link opens the link too.

Whatever acts on "this conversation" acts on the active tile's: **Close Tab** (<kbd>⌘W</kbd>), Catch Me Up, Recap, Siri's "reply to this" and AppleScript's `current conversation`. The member list shows the active tile's channel, and a tile's own members button makes that tile active first. Replies with no conversation of their own, such as WHOIS, go to the active tile when it's on that network, and otherwise to the tile on that network you were in last.

How the active tile stands out is up to you: **Active tile**, in **Settings → Layout → Tiles**, has three choices.

- **Message box** (the default): its message box keeps the outline it has while you type, in your theme's focus color, whatever you've chosen for the message box's border.
- **Border:** a frame in your theme's accent color around the tile.
- **Header:** its header in the selection color, with its name in bold; the other tiles' names are dimmed.

Whichever you choose, VoiceOver says which tile is selected. With Increase Contrast, the outline and the frame are a point thicker.

## Move Between Tiles {#switching}

- **<kbd>⌘[</kbd> and <kbd>⌘]</kbd>**<Device mac ipad> (**View → Tiles → Show Previous Tile** and **Show Next Tile**)</Device> go to the tile before or after the one you're in, in reading order, wrapping around at the ends. The keyboard goes with you, to the tile's message box. While [Set Up Vela](/guide/first-launch#make-it-yours) is open, where <kbd>⌘[</kbd> is **Back**, they wait.
- **<kbd>⌘1</kbd> to <kbd>⌘6</kbd>** go straight to tiles 1 to 6, in reading order, while the tiles are on screen; <kbd>⌘7</kbd> to <kbd>⌘9</kbd> do nothing then. When there are no tiles, or they're [parked](#tabs), <kbd>⌘1</kbd>–<kbd>⌘9</kbd> go to the network's channels and conversations, as always.
- **<kbd>F6</kbd>** goes through each tile's messages and message box. See [With the Keyboard and VoiceOver](#accessibility).
- **With tabs,** <Device mac>click</Device><Device touch>tap</Device> a tile's tab. See [Tiles and Tabs](#tabs).

With VoiceOver, going to another tile says which one: "#swift, tile 2 of 4".

## Drag a Conversation onto the Tiles {#drag}

::: device mac
Drag a tab, or a channel or conversation in the sidebar, out of its row and over the tiles. A label with its name follows the pointer. Press <kbd>Esc</kbd> to let go of it without dropping it.
:::

::: device touch
Touch and hold a tab, or a channel or conversation in the sidebar, until it lifts, then drag it over the tiles.
:::

Where it would go fills with your accent color, with a label saying what letting go does there:

- **Near a tile's edge,** the half of the tile it would take: <Device mac ipad>**Split Left**, **Split Right**, **Split Up** or **Split Down**</Device><Device iphone>**Split**</Device>. Letting go opens it in a new tile on that side. A conversation that's already in a tile moves its tile there.
- **In a tile's middle,** the whole tile: **Replace** shows it in that tile, in place of what's there, and **Swap**, for a conversation that's in another tile, swaps the two tiles' places.

With no tiles yet, drop a conversation on an edge of the one you're in to make the first split. While your tiles are [parked](#tabs), the conversation showing on its own has only its middle: **Replace** shows a conversation that isn't in a tile in its place. A split there would bring the tiles back, as **Split Right** does.

Every drag has a command too: **Open in New Tile**, and in a [tile's menu](#tile-menu), **Split**, **Swap With** and **Move Beside**.

## A Tile's Menu {#tile-menu}

::: device mac
Right-click a tile's header, or its tab when you use [tabs](#tabs), for its menu.
:::

::: device touch
Tap the **Tile** button (a square split in four) in a tile's header, or touch and hold the header, for its menu.
:::

- **Close Tile** takes the tile away and keeps its conversation open. See [Close Tiles](#close).
- **Split Right** and **Split Down**<Device iphone> (**Split** on iPhone)</Device> open a new, empty tile beside or below this one.
- **Swap With** lists the other tiles: choose one, and the two swap places.
- **Move Beside**<Device iphone> (not on iPhone)</Device> lists the other tiles, each with **Left of**, **Right of**, **Above** and **Below**: choose one to move this tile there.
- **Untile** closes every tile but the active one.

<Device ipad>On iPad, it has **Side by Side**, **Stacked** and **Grid** too, as there's often no menu bar at hand. </Device>The tile's menu is what dragging does, from the keyboard and with VoiceOver too.

## Arrange and Resize {#arrange}

**View → Tiles** has three arrangements, which give every tile the same size again:

- **Side by Side:** every tile in one row.
- **Stacked:** every tile in one column.
- **Grid:** rows and columns of equal size. With an odd number, the last row's tiles stretch to fill it.

<Screenshot src="/screenshots/tiles-grid.webp" light="/screenshots/tiles-grid-day.webp" devices="mac ipad" alt="Four tiles in a grid: #vela and #swift above, a private conversation with marisol and #ergo on Ergo Testnet below, each with its own header and message box. #vela is the active tile, its message box outlined. The sidebar marks the four conversations ⌘1 to ⌘4" caption="Four tiles in a grid, on two networks, in Vela Night, or in Vela Day while this site is light." />

**Drag the line between two tiles** to share the room between them differently. <Device mac>Over the line, the pointer turns into a two-way arrow, or a one-way arrow where a tile can't get any smaller.</Device><Device touch>It takes a finger a little to each side of the line.</Device> A divider stops where a tile would get too small, so dragging one never [folds the tiles](#folding).

As you drag, a tile whose room crosses into another [size](/guide/window-sizes#resizing) can change its message style there and then, at most once a drag, and every tile settles to what fits when you let go.

**While dragging a divider**, in **Settings → Layout → Tiles**, picks what a drag shows: **Move the tiles** (the default) moves them with it, and **Show a line** shows a line where it will go, and resizes the tiles when you let go, which is lighter work for a slower <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device>. If moving the tiles runs slowly, Vela offers once to show a line instead.

On iPhone, the tiles follow the shape of the screen instead: see [Tiles on iPhone](#iphone).

## Close Tiles {#close}

- **Close Tile** (<kbd>⌃⌘W</kbd>, in **View → Tiles** and a [tile's menu](#tile-menu)) takes the active tile away and keeps its conversation open, in the sidebar and the tabs. The tile you were in before takes over. In an empty tile, its **×** does the same. When the only other tile is an empty one, the empty tile closes instead, and the conversation stays on screen on its own.
- **Close Tab** (<kbd>⌘W</kbd>), or a tab's **×**, does what it always does to the active tile's conversation: it removes, leaves or hides the channel, or closes the private conversation. The tile goes with it. Undo right after (<Device mac><kbd>⌘Z</kbd></Device><Device touch>**Undo** in the notice, or <kbd>⌘Z</kbd></Device>) puts the conversation back in its tile. If you've untiled since, or it was one of two [parked](#tabs) tiles, or the only other tile was an empty one, it comes back on its own.
- **Untile**, in **View → Tiles** and a tile's menu, closes every tile but the active one, whose conversation stays on screen on its own. No conversation is closed.

Closing tiles down to one untiles the window too.

## Tiles and Tabs {#tabs}

With [tab stacks](/guide/tab-stacks), your tiles are a stack of their own. A **Tiles** tab, with the tiles symbol and how many there are (**Tiles · 3**), comes first in the network row, which shows whenever you have tiles. While it's selected, the row below has a tab for each tile, in reading order, the active tile's selected, each with its network when the tiles are on more than one:

- <Device mac>Click</Device><Device touch>Tap</Device> a tile's tab to make that tile the active one.
- Its **×** is **Close Tile**: the conversation stays open.
- <Device mac>Right-click</Device><Device touch>Touch and hold</Device> it for the [tile's menu](#tile-menu) and the conversation's.

<Screenshot src="/screenshots/tiles-tabs.webp" alt="Tiles with tabs at the top, in Vela Night: the network row starts with a selected Tiles · 3 tab, before Libera.Chat, OFTC and Ergo Testnet, and the row under it has a tab for each tile, #vela, #swift and #vela-offtopic. Below them, the three tiles side by side, #vela the active one" alt-iphone="Tiles with tabs at the top on an iPhone, in Vela Night: the network row starts with a selected Tiles · 2 tab, and the row under it has a tab for #vela and #swift. Below them, the two tiles one above the other, #vela the active one" caption="The Tiles tab, and a tab for each tile." />

<Device mac>Clicking</Device><Device touch>Tapping</Device> a network's tab **parks** the tiles: the window shows that network on its own, on the conversation you were last on there that isn't in a tile, with its tabs. The **Tiles** tab brings the tiles back as they were, and so does choosing a conversation that's in a tile. <Device mac>Right-click</Device><Device touch>Touch and hold</Device> the **Tiles** tab for **Show Tiles** and **Untile**.

**Tile Tab Stack**<Device mac ipad>, in **View → Tiles**,</Device><Device iphone>, among the commands (**Tiles: Tile Tab Stack**),</Device> shows the network you're on in tiles: its channels, then its private conversations, then its console, as many as fit, in place of any tiles you had. Four or more are in a grid, and fewer side by side.

In the Sidebar and [Focus](/guide/presets#focus) layouts there's no **Tiles** tab: the tiles show whenever you have them. [Discover](/guide/finding-channels#discover) parks them, and **Show Tiles**<Device mac ipad> (**View → Tiles**)</Device><Device iphone> (among the commands)</Device> brings them back, as does choosing a conversation that's in a tile. While they're parked, a conversation that isn't in a tile shows on its own.

## When the Tiles Don't Fit {#folding}

Each tile needs room for its header, a few lines and its message box: about 300 points wide and 220 tall at the standard text size, and more with bigger text. When the window is too small for every tile to have that, it **folds** them: it shows the active tile alone, and its header says which one it is, with the tiles symbol and "2 of 4".

<Device mac>Click</Device><Device touch>Tap</Device> that button for a menu of every tile, with its shortcut, and **Untile**. <Device touch>With a keyboard, </Device><kbd>⌘[</kbd>, <kbd>⌘]</kbd> and <kbd>⌘1</kbd>–<kbd>⌘6</kbd> still go from tile to tile. Make the window bigger, and the tiles are back as they were, with a tile you were reading further up still at the same messages.

::: device ipad
An iPad window too narrow for the sidebar and the conversation side by side, beside another app or in a small Stage Manager window, always shows one tile at a time.
:::

::: device iphone
On iPhone, the tiles fold to one at a time at the accessibility text sizes (and on an iPhone SE, from the second-largest standard size).
:::

While they're folded, only the active tile is on screen: what arrives in the others counts as unread, as in any conversation you're not in. See [What Counts as Read](#read).

## Tiles on iPhone <Badge text="iPhone" /> {#iphone}

iPhone shows two tiles: one above the other while you hold it upright, and side by side when you turn it. They follow the shape of the screen, so there's one **Split** (<kbd>⌘D</kbd> with a keyboard) rather than **Split Right** and **Split Down**, no arrangements to choose, and a tile's menu has **Swap With** but not **Move Beside**. A conversation dragged onto a tile's edge says **Split**, whichever edge it is.

**The sidebar and the member list** slide in over both tiles, and a touch in them stays in the panel, even where it's over the other tile. Each is for the tile whose header button opened it, or the active tile after a swipe: a conversation you pick in the sidebar opens in that tile, and **Mention**, in someone's menu in the member list, puts their nick in that tile's message box, as the panel goes and the keyboard comes up. With the tiles side by side, a drag on the line between them moves the line and leaves the panels where they are.

**When the keyboard comes up**, with your iPhone upright, the tile you're typing in grows and the other folds down to its header, which shows what's unread there. Tap the folded header to switch: that tile opens, the other folds in its place, and the keyboard stays up. An empty tile hides while the keyboard is up. Put the keyboard away and both tiles are back as they were. VoiceOver reads the folded header as one button: "#vela, folded, 2 unread".

A folded tile isn't on screen, so what arrives in it counts as unread until you go back to it.

## How Many Tiles {#limits}

| Device | Tiles in a window |
| --- | --- |
| Mac | 6 |
| iPad | 4 |
| iPhone | 2 |

With a window full, **Split Right**, **Split Down** and **Open in New Tile** are dimmed, and the commands say why: "Up to 6 tiles fit in a window".

## What Counts as Read {#read}

While Vela is in front, every tile on screen is being read, just as the one conversation is without tiles:

- its new messages aren't counted as unread, and its read marker keeps up, so through a [bouncer that keeps read markers](/guide/bouncers#read-markers), your other devices know you've read them;
- mentions in it don't go to [Activity](/guide/activity) and don't [notify](/guide/notifications) you;
- when a conversation comes into a tile, its **New** line shows where you stopped reading.

Switching between tiles on screen changes none of this. Tiles that are [folded](#folding) away or [parked](#tabs) aren't on screen: what arrives there counts as unread, as in any other conversation.

## Reopen Tiles at Launch {#restore}

When Vela starts, it opens the tiles you had when it last quit, as they were. They're kept on each device, and never sync: each Mac, iPhone and iPad has its own, even with [iCloud Sync](/guide/icloud-sync). A conversation that's gone since is left out, and with fewer than two left, Vela starts without tiles.

To start without tiles every time, turn off **Reopen tiles** in **Settings → Layout → Tiles**.

## Settings {#settings}

These are in **Settings → Layout → Tiles**, and in settings.json:

| Setting | What it does |
| --- | --- |
| **Active tile** | How the tile you're typing into stands out: **Message box** (the default), **Border** or **Header**. See [The Active Tile](#active-tile). ([`navigation.activeTile`](/reference/settings#navigation.activeTile): `"messageBox"`, `"border"` or `"header"`) |
| **Space between tiles** | From **Hairline** (the default) to **Wide**. With space, each tile is a rounded panel, and the space between them is your theme's `tile.gap` color. ([`navigation.tileGap`](/reference/settings#navigation.tileGap), 0 to 12 points) |
| **Reopen tiles** | On by default: Vela opens the tiles you had when it last quit on this device. ([`navigation.restoreTiles`](/reference/settings#navigation.restoreTiles)) |
| **While dragging a divider** | **Move the tiles** (the default) or **Show a line**. See [Arrange and Resize](#arrange). ([`navigation.tileDividerDrag`](/reference/settings#navigation.tileDividerDrag): `"moveTiles"` or `"showLine"`) |
| **Animate other tiles** | On by default. Off, what moves in the tiles you aren't typing into, such as the dots that show someone typing, holds still until you go to them. With Reduce Motion, they hold still either way. ([`navigation.animateOtherTiles`](/reference/settings#navigation.animateOtherTiles)) |
| **Play GIFs and videos in other tiles** | On by default. Off, GIFs in the tiles you aren't typing into show a still frame until you go to them, and a video that's playing pauses when you go to another tile. ([`navigation.playMediaInOtherTiles`](/reference/settings#navigation.playMediaInOtherTiles)) |

Among the commands in [Search or Commands](/guide/command-palette#change-a-setting), type "tile" for **Layout: Active Tile…** and the other switches and choices.

With [iCloud Sync](/guide/icloud-sync), these settings go with the **Layout** group, which each device keeps for itself unless you choose to sync it. The tiles themselves never sync.

For theme authors, the space between tiles is the `tile.gap` token. See [Theme Tokens](/reference/theme-tokens).

## With the Keyboard and VoiceOver {#accessibility}

- **<kbd>F6</kbd> and <kbd>⇧F6</kbd>** go through the sidebar or the tabs, then each tile's messages and message box in reading order (an empty tile's search field counts as its message box), then the member list. Going into a tile makes it the active one.
- **<kbd>⌥⌘2</kbd>** (Focus Messages) and **<kbd>⌘L</kbd>**<Device mac> (or <kbd>⌥⌘3</kbd>)</Device> go to the active tile's messages and message box.
- **Each tile is a group,** named for its conversation and network, with where it is: "#vela, Libera.Chat, Tile 2 of 4". The active tile is selected.
- **A divider is a slider,** "Divider between #vela and #swift", at how much of the room the tile before it has, in percent. With VoiceOver, swipe up or down to move it 5%.<Device mac> With keyboard navigation on (**System Settings → Keyboard → Keyboard navigation**), <kbd>Tab</kbd> reaches it, and <kbd>←</kbd> and <kbd>→</kbd> (<kbd>↑</kbd> and <kbd>↓</kbd> between stacked tiles) move it 5%.</Device>
- **Every drag has a command:** **Open in New Tile** for a conversation, and in a [tile's menu](#tile-menu), **Split**, **Swap With** and **Move Beside**<Device mac ipad>, and the arrangements in **View → Tiles**</Device>.
- **[Speak new mentions](/guide/accessibility#voiceover-messages)** speaks new mentions in every tile on screen, not only the active one. A mention in a tile you aren't in starts with its conversation's name: "#swift: alice: hey doug". A [folded](#folding) tile says nothing.
- **Bigger text needs bigger tiles,** so at large text sizes the tiles [fold](#folding) sooner, rather than squeezing each conversation.

All of the shortcuts are in [Keyboard Shortcuts](/reference/keyboard-shortcuts#tiles).
