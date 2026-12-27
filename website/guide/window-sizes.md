---
title: Window Sizes
description: How Vela fits its layouts to each window and tile, Narrow, Medium, Wide or Short, the card when Columns makes way for Modern, and how to choose for each size or turn it off.
covers: [messages, presets, tiles]
---

# Window Sizes

Vela fits its layouts to the room they have, as a website does on a phone and on a computer. Each window, and each conversation in it, is **Narrow**, **Medium** or **Wide**, and **Short** when it isn't very tall. At some sizes Vela makes a pick of its own so the conversation stays easy to read: Columns becomes Modern where it would squeeze the messages, and the sidebar makes room for the member list. Everything else stays as you set it. You can choose what each size shows yourself, or turn off **Fit layouts to the window** to keep your layout as you set it at every size ([Keep Your Layout at Every Size](#turn-it-off)).

<DeviceVideo name="window-sizes" devices="mac" alt="A Mac window in Vela Night with Columns chosen and the member list showing, its right edge dragged slowly in from wide to narrow: #vela's messages change from Columns to Modern, and the sidebar steps back to its rail of network icons, with their unread counts, beside the member list. Once it's let go, a card above the message box says “Messages are in Modern here: Columns needs a wider window.”, with Layout Settings…, Keep Columns and a close button. Dragged back out, the sidebar and Columns come back, and the card fades out with them" />

## The Sizes {#sizes}

| Size | Mac | iPhone and iPad | For example |
| --- | --- | --- | --- |
| **Narrow** | Under 520 pt wide | Under 640 pt wide | An iPhone held upright, an iPad window beside another app, a tile |
| **Medium** | 520 to 910 pt wide | 640 to 1,120 pt wide | An iPad held upright, an iPhone held sideways, half a Mac's screen, the conversation in a Mac window of the standard size |
| **Wide** | 910 pt wide and more | 1,120 pt wide and more | An iPad held sideways, a whole Mac screen |
| **Short** | Under 390 pt tall | Under 480 pt tall | An iPhone held sideways, a tile under another |

Short goes with any width: an iPhone held sideways is Medium and Short.

The sizes are measured in the chat text's size, as a website measures in ems: Narrow is under 40 times the text's size, Medium 40 to 70, and Wide 70 and more; Short is under 30 times it tall. The points above are at the standard text size, 13 points on the Mac and 16 on iPhone and iPad. Bigger chat text (**Size** in **Settings → Messages**<Device touch>, or a bigger text size in the Settings app</Device>) makes the same window count as smaller, so the messages always have room for the same number of words. **By Window Size** in Settings shows each size in points for your text size.<Device ipad> At the accessibility text sizes, an iPad held upright counts as Narrow, and from the third of them up, so does any iPad held sideways: with the Sidebar layout, the sidebar and the member list are panels there, as on iPhone.</Device>

Each line has a little give: a window that has just become Narrow stays Narrow until it's a little past the line (546 points on the Mac), so a window resized back and forth across a line doesn't switch on every move.

### What's Measured {#what-is-measured}

Like a website's container queries, each part goes by its own room:

- **The window layout** (the sidebar, the tabs and the member list) goes by the window's width<Device touch>, inside the screen's safe area</Device>.
- **The message style and the density** go by each conversation's own size: the room between the sidebar and the member list, or a [tile](/guide/tiles)'s room. So a tile, or a conversation beside both lists, can be Narrow or Medium in a Wide window, and its messages can change before the window's layout does, or without it.

<Device touch>The keyboard coming up never changes a size: Vela measures as if it were down.</Device>

## What Vela Picks {#what-vela-picks}

Out of the box, each size is **Automatic**, Vela's pick:

| Size | Message style | Window layout |
| --- | --- | --- |
| **Narrow** | **Columns** becomes **Modern**. | With the **Sidebar** layout, <Device mac>the sidebar steps back to its rail while the member list shows.</Device><Device iphone>the sidebar and the member list are panels over the conversation, as ever on iPhone.</Device><Device ipad>the sidebar and the member list become panels over the conversation, as on iPhone.</Device> |
| **Medium** | **Columns** stays while its messages get 25 em of room (325 points on the Mac, 400 on iPhone and iPad); otherwise, **Modern**. | With the **Sidebar** layout, the sidebar steps back to its rail while the member list shows<Device iphone> (on the biggest iPhones held sideways, which have the sidebar beside the conversation)</Device>. |
| **Wide** | Yours | Yours |
| **Short** | By the width | By the width |

In a Short window or tile, **Comfortable** density becomes **Standard**, so more messages fit. Spacing you set yourself in **Settings → Messages** stays as it is.

Why these:

- **Columns needs room.** Its time and name columns take room from every row, so in a Narrow conversation the messages would wrap a word or two to a line. Modern puts the name above the messages, and they get the whole width. Classic, Modern and Custom stay as they are at every size, and so do your font, text size and timestamps. Choose Columns for a size and it stays there, [making room for the messages](/guide/messages-and-layouts#small-screens-and-narrow-windows) a step at a time.
- **Both lists squeeze the conversation.** In a Medium window, the sidebar, the member list and the conversation don't all fit comfortably, so while you show the member list, the sidebar steps back under the conversation to its rail of icons, with your unread counts. Hide the member list, or <Device mac>click</Device><Device touch>tap</Device> the rail's sidebar button, which hides it for you, and the whole sidebar is back. See [When There's No Room for Both Lists](/guide/member-list#no-room).<Device touch> In a Narrow iPad window, there isn't room for the sidebar at all, so it works like iPhone: swipe right for the sidebar, and left for the members ([The Sidebar and Members on iPhone](/guide/getting-around#iphone-panels)).</Device>
- **With Tabs or Focus,** there's no sidebar to make room, so Vela leaves the window layout as it is at every size.

<Screenshot src="/screenshots/sidebar-step-back.webp" devices="mac ipad" alt="A Medium Mac window with the member list shown: the sidebar stepped back to its rail of network icons, with their unread counts, beside #vela's messages, and the member list on the right" alt-ipad="Vela on iPad in a Medium window with the member list shown: the sidebar stepped back to its rail of network icons, with their unread counts, beside #vela's messages, and the member list on the right" caption="A Medium window with the member list shown: the sidebar steps back to its rail." />

Make the window or the tile bigger again, and your own layout is back by itself.

::: device mac ipad
Once you've set **When There's No Room for Both Lists** yourself, in **Settings → Layout**, or with **Keep Both Lists Open** on the rail's menu, the sidebar does as you set it there at every size, rather than stepping back on its own at Medium. Until then, neither of its choices is selected, and the note under them says what Vela does. **Reset Setting**, in **Settings → Advanced**, hands the choice back to Vela.
:::

## While You Resize {#resizing}

- **Dragging changes it live.** <Device mac>As you drag the window's edge, or the edge of the member list or a divider between tiles,</Device><Device ipad>As you resize a Stage Manager window, or drag the edge of the member list or a divider between tiles,</Device><Device iphone>As you drag the line between two tiles,</Device> each part changes as its own room crosses a line, as on a website. Each conversation changes its message style at most once in a drag: if it would change back in the same drag, it waits, and when you let go, every conversation settles to what fits.
- **Turning<Device mac> into or out of full screen</Device><Device touch> your iPhone or iPad</Device>** lays the conversation out in the style it had, and the new style comes in once the turn is over.
- **Your place stays.** A conversation showing the newest messages goes on showing them. One you've scrolled up in keeps the message you were reading at the top.
- **A new text size** applies at once.

With VoiceOver on, a conversation keeps its message style until the drag is over, so VoiceOver's cursor stays on the message it was on.

## The Card {#the-card}

When Vela shows Modern in place of your Columns, a card of one line says so: "Messages are in Modern here: Columns needs a wider window." It comes a moment after the window settles: never during a resize or a turn, while you're typing<Device touch> or a panel is open</Device>, or over a sheet, Search or Commands or Activity. It sits in the corner above the message box, or just above the message box in a conversation under 560 points wide<Device iphone> and on iPhone</Device>. With [tiles](/guide/tiles), it's in the tile it's about when that's the one you're in. With **Fit layouts to the window** off, Columns stays Columns, so the card never comes.

<Screenshot src="/screenshots/size-card.webp" alt="A Narrow Mac window with Columns chosen and its messages shown as Modern: the sidebar at its rail, the member list on the right, and above the message box a card saying “Messages are in Modern here: Columns needs a wider window.”, with Layout Settings…, Keep Columns and a close button" alt-iphone="Vela on iPhone with Columns chosen and its messages shown as Modern: above the message box, a card saying “Messages are in Modern here: Columns needs a wider window.”, with Layout Settings…, Keep Columns and a close button" alt-ipad="Vela on iPad in a Narrow window with Columns chosen and its messages shown as Modern: above the message box, a card saying “Messages are in Modern here: Columns needs a wider window.” on one line, with Layout Settings…, Keep Columns and a close button" caption="The card, when Columns shows as Modern." />

- **Keep Columns** brings Columns back at once, in every window and tile this size, and remembers it: it chooses **Columns** for this size in **Settings → Messages → By Window Size**.
- **Layout Settings…** opens **Settings → Messages** at **By Window Size**, to choose for each size.
- **×** keeps Modern in windows this size. <kbd>Esc</kbd><Device mac>, with the keyboard in the card,</Device> does the same.

Whichever you choose, the card doesn't come again for that size on this <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device>. Each device asks once, for each size (Narrow and Medium), and answers aren't synced.

**Once there's room for Columns again,** the card fades out as Columns comes back, even in the middle of a resize, and so it does when you turn off **Fit layouts to the window**. That doesn't answer it: it can come again the next time Vela shows Modern there.

**If you don't answer,** it goes away by itself after about 8 seconds, and Vela keeps Modern. While the pointer is on it or the keyboard is in it, it stays, and it goes 3 seconds after they leave. It never goes by itself in the middle of a resize: if its time runs out then, it goes 3 seconds after you let go. A card that went by itself can come once more, in a later launch; if that one goes by itself too, Vela takes it as keeping Modern.

**With VoiceOver or Switch Control on,** the card never goes by itself: it stays until you choose, or until there's room for Columns again. With VoiceOver on, that's once you let go of a resize, when Columns comes back. VoiceOver says it as it comes ("Messages are in Modern here: Columns needs a wider window. An offer below the messages."), and the escape gesture<Device touch> (a two-finger scrub)</Device> is its ×.

::: device touch
At the accessibility text sizes, where a card wouldn't fit beside the messages, it's a sheet with **Keep Columns** and **Layout Settings…**. It doesn't go by itself, and swiping it down is its ×.
:::

The window layout's pick has no card: the rail's sidebar button, or hiding the member list, brings the sidebar back in one <Device mac>click</Device><Device touch>tap</Device>.

## Choose for Each Size {#by-window-size}

**By Window Size** is under the **Layout** cards at the top of **Settings → Messages**, and under the **Navigation** cards at the top of **Settings → Layout**. Its first row, **Fit layouts to the window**, is there whether the section is open or closed: on, as it is out of the box, Vela fits the layouts to each window's size, and off, it leaves them as you set them ([Keep Your Layout at Every Size](#turn-it-off)). It's one switch, the same in both panes. <Device mac>Click</Device><Device touch>Tap</Device> **By Window Size** to open it. Under the switch, it has a menu for each size, **Narrow**, **Medium**, **Wide** and **Short**, with the size in points and what Vela picks there.

<Screenshot src="/screenshots/settings-messages-by-size.webp" alt="By Window Size open in Settings → Messages, under the Layout cards with Columns chosen: Narrow reads Automatic (Modern), Medium Automatic (Columns If It Fits), Wide Automatic (Columns), Short Automatic (By Width) and Density in Short Windows Automatic (Standard), each beside its size in points and what Vela does there" alt-iphone="By Window Size open in Settings → Messages on iPhone, with Columns as the style: Narrow, Medium, Wide, Short and Density in Short Windows, each with its size in points and its menu below, Automatic (Modern), Automatic (Columns If It Fits), Automatic (Columns), Automatic (By Width) and Automatic (Standard)" alt-ipad="By Window Size open in Settings → Messages on iPad, with Columns as the style: Narrow, Medium, Wide, Short and Density in Short Windows, each with its size in points and its menu below, Automatic (Modern), Automatic (Columns If It Fits), Automatic (Columns), Automatic (By Width) and Automatic (Standard)" caption="By Window Size in Settings → Messages, with Columns as your style." />

<Screenshot src="/screenshots/settings-layout-by-size.webp" alt="By Window Size open in Settings → Layout, under the Navigation cards with Sidebar chosen: Narrow and Medium read Automatic (Sidebar, Rail with Members), Wide Automatic (Sidebar) and Short Automatic (By Width), each beside its size in points and what Vela does there" alt-iphone="By Window Size open in Settings → Layout on iPhone, with the Sidebar layout: Narrow reads Automatic (Sidebar as a Panel), Medium Automatic (Sidebar, Rail with Members), Wide Automatic (Sidebar) and Short Automatic (By Width), each with its size in points" alt-ipad="By Window Size open in Settings → Layout on iPad, with the Sidebar layout: Narrow reads Automatic (Sidebar as a Panel), Medium Automatic (Sidebar, Rail with Members), Wide Automatic (Sidebar) and Short Automatic (By Width), each with its size in points" caption="By Window Size in Settings → Layout, with the Sidebar layout." />

Each menu starts on **Automatic**, which names what Vela will show for your own layout, then lists the choices:

- **In Settings → Messages,** the message style: **Classic**, **Modern**, **Columns** or **Custom**. With Columns as your style, Narrow's Automatic reads **Automatic (Modern)** and Medium's **Automatic (Columns If It Fits)**. A fifth row, **Density in Short Windows**, chooses **Compact**, **Standard** or **Comfortable** there; with Comfortable as your density, its Automatic is **Automatic (Standard)**.
- **In Settings → Layout,** the window layout: **Sidebar**, **Tabs on Top**, **Tabs in Title Bar** or **Focus**. With the Sidebar layout, Medium's Automatic reads **Automatic (Sidebar, Rail with Members)**<Device mac>, and so does Narrow's</Device><Device touch>, and Narrow's **Automatic (Sidebar as a Panel)**</Device>. A layout you've set up by hand, not one of the four, reads **Automatic (Customized)**.
- **Short's Automatic** is **Automatic (By Width)**: the window's width decides. Choose something for Short and it applies in every short window or tile, whatever its width.

A choice for a size takes the place of yours there, and stays when you change your own: with Columns chosen for Narrow, Narrow windows show Columns even after you switch to Modern. Choose **Automatic** again to follow your own. A window layout chosen for a size is laid out as you set it up in **Settings → Layout**, with nothing stepping back on its own.

### Keep Your Layout at Every Size {#turn-it-off}

To have Vela leave your layout alone at every size, turn off **Fit layouts to the window**, the first row of **By Window Size** in **Settings → Messages** or **Settings → Layout**, or choose **Layout: Fit Layouts to the Window** in [Search or Commands](/guide/command-palette#change-a-setting). Off, Vela lays out as it did before 2.7, in every window and tile, whatever its size:

- **Your message style and density** stay as you set them: Columns stays Columns in a narrow window, and Comfortable stays Comfortable in a short one. Columns still [makes room for the messages](/guide/messages-and-layouts#small-screens-and-narrow-windows) a step at a time.
- **Your window layout** stays as you set it. With the Sidebar layout, **When There's No Room for Both Lists** in **Settings → Layout** decides what gives way, as it does in a Wide window, and the sidebar doesn't step back on its own.<Device iphone> The sidebar and the members are still panels on an iPhone held upright, as they always are.</Device><Device ipad> An iPad window too narrow for the panes side by side, beside another app or in a small window, still works like iPhone, as it always has, but the text size no longer makes a window count as narrower.</Device>
- **The card never comes,** and one on screen fades out as Columns comes back.
- **Your choices for each size** stay in the menus, dimmed, and apply again once you turn it back on.

The change comes at once, in every window, and each conversation keeps your place. Turn it on again, and each window and tile fits its size at once.

To keep fitting the layouts but leave yours alone at just some sizes, choose your own for the sizes where Vela picks:

- **Message style:** in **Settings → Messages → By Window Size**, choose your style (Columns, say) for **Narrow** and **Medium**. With Classic, Modern or Custom, there's nothing to choose: Vela never changes them.
- **Density:** choose your density for **Density in Short Windows**, if it's Comfortable.
- **Window layout:** in **Settings → Layout → By Window Size**, choose your layout (Sidebar, say) for **Narrow** and **Medium**.<Device mac ipad> At Medium, so does choosing **Keep Both Lists Open** on the rail's menu, which keeps both lists open at every size.</Device>

Wide always shows your own unless you choose something else for it.

## In settings.json {#settings}

One key turns the sizes off and on, and each size has a key of its own, `"automatic"` by default:

| Key | What it chooses |
| --- | --- |
| [`navigation.fitToWindowSize`](/reference/settings#navigation.fitToWindowSize) | **Fit layouts to the window**: `true` (the default) fits the layouts to each window's size, and `false` keeps yours at every size, keeping the keys below for when it's on again |
| [`chat.layoutBySize.narrow`](/reference/settings#chat.layoutBySize.narrow), [`.medium`](/reference/settings#chat.layoutBySize.medium), [`.wide`](/reference/settings#chat.layoutBySize.wide) and [`.short`](/reference/settings#chat.layoutBySize.short) | The message style: `"automatic"`, `"classic"`, `"grouped"` (Modern), `"columns"` or `"custom"` |
| [`chat.densityBySize.short`](/reference/settings#chat.densityBySize.short) | The density in a short window or tile: `"automatic"`, `"compact"`, `"standard"` or `"comfortable"` |
| [`navigation.layoutBySize.narrow`](/reference/settings#navigation.layoutBySize.narrow), [`.medium`](/reference/settings#navigation.layoutBySize.medium), [`.wide`](/reference/settings#navigation.layoutBySize.wide) and [`.short`](/reference/settings#navigation.layoutBySize.short) | The window layout: `"automatic"`, `"sidebar"`, `"tabsOnTop"`, `"tabsInTitleBar"` or `"focus"` |

They're in the [settings editor](/customize/settings-editor) too, as **Fit Layouts to the Window**, **Message Style in Narrow Windows**, **Density in Short Windows**, **Window Layout in Medium Windows** and the rest, and among the commands in [Search or Commands](/guide/command-palette#change-a-setting): **Layout: Fit Layouts to the Window** turns the switch off or on, and **Messages: Message Style in Narrow Windows…** and **Layout: Window Layout in Medium Windows…** choose for a size. With [iCloud Sync](/guide/icloud-sync#settings-that-sync), the `chat.` ones go with **Messages**, and the `navigation.` ones, the switch too, with **Layout**, which each device keeps for itself unless you sync it: so each <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device> can fit its windows or not. Earlier versions of Vela don't know these keys and leave them alone.
