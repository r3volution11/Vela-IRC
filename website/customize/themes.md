---
title: Choosing a Theme
description: Pick one of Vela's 29 built-in themes or your own on a Mac, iPhone or iPad, preview them live, switch between day and night themes at sunrise and sunset or set times, and change accents.
covers: [accessibility]
---

# Choosing a Theme

Everything in Vela is drawn from a theme: the title bar, sidebar, tabs, conversation, message field, member list, link previews, badges and even the colors of nicknames. Vela comes with [29 built-in themes](/reference/built-in-themes), the same on a Mac, iPhone and iPad. You can [import](/customize/vs-code-themes) your own on any of them<Device mac>, and [edit](/customize/theme-editor) or [write](/customize/creating-themes) them too</Device><Device touch>. To make one, use the [theme editor](/customize/theme-editor) on a Mac: what you make there reaches your iPhone and iPad (see [Your Own Themes](#your-own-themes))</Device>.

**A theme is only colors.** It never changes your layout, fonts, sizes or spacing, so any theme works with any layout and preset, and switching themes keeps your setup. See [Colors only, by design](/customize/creating-themes#colors-only).

**Where Vela's colors come from.** Vela's look began with the Material Theme by [Mattia Astorino](https://github.com/equinusocio), Palenight above all: Vela Night is Palenight's depth turned toward blue, and Palenight, Lighter, Oceanic, Darker, Ocean, Deepforest, Volcano and Sandy Beach are inspired by his classic variants. Material Theme lives on as [Vira Theme](https://www.vira.build), for your code editor and terminal. See [License & Credits](/help/license#theme-credits).

<Screenshot src="/screenshots/theme-tokyo-night.webp" alt="Vela in the Tokyo Night theme" caption="Tokyo Night, one of the 29 built-in themes." />

## Day and Night {#day-and-night}

<DeviceVideo name="themes" alt="Vela changing themes: the whole app takes on a new theme at once, from the sidebar and the conversation to the message box" />

Out of the box, Vela uses **Vela Night**, its own dark theme, all the time. To switch between a day theme and a night theme instead, choose how in **Settings → Appearance → Day and Night → Switch themes**:

| Switch themes | What happens |
| --- | --- |
| **Never** | One theme, whatever the time or your device's appearance. The default. |
| **With Light and Dark Mode** | The day theme in Light Mode and the night theme in Dark Mode, as <Device mac>macOS</Device><Device iphone>iOS</Device><Device ipad>iPadOS</Device> switches. |
| **At sunrise and sunset** | The day theme from sunrise to sunset where you are, the night theme after. |
| **At set times** | The day theme from one time to another (7:00 to 19:00 to start with), the night theme the rest of the day. The day can run through midnight. |

You choose the **Day theme** and **Night theme** yourself; Vela assumes nothing. They start as **Vela Day** and **Vela Night**, and any theme can go in either: the pickers list light themes first for the day and dark ones first for the night. The same choices are in [Search or Commands](/guide/command-palette#run-a-command) (**Switch Themes: At Sunrise and Sunset**, and so on)<Device mac>, and in the **Theme → Switch Themes** menu</Device><Device ipad>, and in **Theme → Switch Themes** in the iPad's menu bar</Device>.

**Moving the switch earlier or later.** With **At sunrise and sunset**, **Switch to the day theme** and **Switch to the night theme** each move their switch up to 3 hours before or after, in quarter hours. "An hour after sunset" waits until it's truly dark. The times follow the seasons by themselves.

**Where sunrise and sunset come from.** Vela works the times out on your device, with the standard solar formula; nothing is looked up online. Choose the place under **Place**:

- **Time Zone** (the default): your time zone's main city, with no permission to ask. In a wide time zone the times can be off by up to half an hour, which the offsets can make up.
- **Your Location**: your device's location at reduced accuracy (about a city), asked for once when you choose it and refreshed now and then.
- **Choose a Place…**: search for a city, or type coordinates such as `39.77, -86.16`. Searching sends only what you type to Apple, and only when you search.

The place stays on your device: it isn't in settings.json and never goes to iCloud. Settings shows today's times under **Place**. In the far north and south, Vela keeps the day theme through the midnight sun and the night theme through the polar night.

**When it switches.** The change fades in over a moment, or happens at once with **Reduce Motion** on. Vela also checks after your device wakes, when you change time zones, and when you come back to it.

**On every device, or just this one.** Your themes and how they switch sync with [iCloud](/guide/icloud-sync) like the rest of your appearance settings. Turn off **Themes** under **Settings That Sync** in **Settings → iCloud Sync** to give one device a look of its own: the Mac and iPad can share a theme while the iPhone switches between two others.

**If you used Vela before 2.0,** your theme stays as it was: Palenight and Lighter, matching your Mac's appearance, unless you chose others.

## High Contrast {#high-contrast}

**Vela Night High Contrast** and **Vela Day High Contrast** are made for low vision. All their text, and every nick color, stands at least 7:1 against what it's drawn on. Every surface and control has a border, nothing is translucent, and the nick colors stay distinct with the common kinds of color blindness. Under each theme's name, Settings says **Dark · High contrast** or **Light · High contrast**, and the gallery's **High Contrast** filter shows just these two.

**Using them automatically.** **Settings → Appearance → High Contrast → Use a high-contrast theme** puts Vela Night High Contrast in place of a dark theme, and Vela Day High Contrast in place of a light one:

- **With Increase Contrast** (the default): while **Increase Contrast** is on in <Device mac>**System Settings → Accessibility → Display**</Device><Device touch>**Settings → Accessibility → Display & Text Size**</Device>.
- **Always**.
- **Never**: your themes as they are.

Your chosen themes stay chosen: Settings says which one the high-contrast theme is standing in for, and turning Increase Contrast off brings it back. Search or Commands has the same choices<Device mac>, and so does **Theme → High Contrast Theme**</Device><Device ipad>, and so does **Theme → High Contrast Theme** in the iPad's menu bar</Device>. **Settings → Accessibility** has the same setting.

With Increase Contrast on, or a high-contrast theme in use, Vela also draws its interface more strongly: dimmed text dims less, and borders, focus rings and the edges between panes are stronger. See [Contrast and Color](/guide/accessibility#contrast-and-color), which also covers Differentiate Without Color and color-blind-friendly nick colors.

## Select Theme: The Quickest Way {#select-theme-the-quickest-way}

::: device mac
Press <kbd>⌃⌘T</kbd> (or choose **Theme → Select Theme…**) and move through the list with the arrow keys. The whole app takes on each theme as you go, so you can judge it on your own conversations. Press **Return** to keep it, or **Esc** to go back.
:::

::: device iphone
Touch and hold the conversation's name at the top, choose **Commands…**, and pick **Theme: Select Theme…**. Tap a theme to use it.

With a keyboard, press <kbd>⌃⌘T</kbd> and move through the list with the arrow keys instead. The whole app takes on each theme as you go, so you can judge it on your own conversations. Press **Return** to keep it, or **Esc** to go back.
:::

::: device ipad
Touch and hold the conversation's name at the top, choose **Commands…**, and pick **Theme: Select Theme…**. Tap a theme to use it.

With a keyboard, press <kbd>⌃⌘T</kbd> (or choose **Theme → Select Theme…** in the menu bar) and move through the list with the arrow keys instead. The whole app takes on each theme as you go, so you can judge it on your own conversations. Press **Return** to keep it, or **Esc** to go back.
:::

Each theme in the list has a tiny picture of a window in its colors: the sidebar with its selected channel and a mention badge, and the conversation with nick colors, a link and a message that mentions you.<Device mac> Hover a theme's name for its author and description.</Device>

When themes switch, the theme you pick becomes the theme for now, the day theme by day or the night theme at night, and the other keeps its own. With **Switch themes** set to **Never**, the theme you pick is used all the time.<Device touch> You can also pick a theme in the [theme gallery](#the-theme-gallery), in Settings.</Device>

## The Theme Gallery {#the-theme-gallery}

<Device mac>Open Settings with <kbd>⌘,</kbd>.</Device><Device touch>To open Settings, tap the gear at the bottom of the sidebar, or at the end of the title bar with tabs or in Focus.</Device> **Settings → Appearance** shows every theme as a small preview of Vela in your own layout, with its selected channel, badges, tabs, links, mentions and the New line in the theme's colors, and translucency if the theme has it. The filter beside **Theme** shows **All** of them, only the **Dark** or **Light** ones, or only the **High Contrast** ones, which also show under Dark or Light.<Device touch> Where it doesn't fit beside **Theme**, as on a small iPhone at the larger text sizes, it goes under it, every choice whole.</Device><Device mac> Hover a card for the theme's author and description.</Device> See [Previews are drawn for you](/customize/creating-themes#previews).

::: device mac
- **Click** a theme to use it. It follows the same rule as Select Theme: when themes switch, it becomes the theme for now, by day or at night.
- **Right-click** a theme for more: **Use by Day** and **Use at Night** (or **Use for Light Mode** and **Use for Dark Mode**), **Customize in Theme Editor…**, and, for your own themes, **Show in Finder** and **Delete Theme…**.
:::

::: device touch
- **Tap** a theme to use it. It follows the same rule as Select Theme: when themes switch, it becomes the theme for now, by day or at night.
- **Touch and hold** a theme for more: **Use by Day** and **Use at Night** (or **Use for Light Mode** and **Use for Dark Mode**), and, for your own themes, **Delete Theme…**.
:::

Cards show **Day** and **Night** on the themes in those roles.

## Accent Color {#accent-color}

<Screenshot src="/screenshots/settings-accent.webp" alt="Settings → Appearance: the Presets rows of little pictures, the Message Box section with its Border and Border color rows, then the Accent color row above the theme gallery, with round swatches from Vela Night's colors and a ring around its own cyan, the default, and the first row of theme cards" alt-iphone="Settings → Appearance on iPhone: the Accent color row, with round swatches from Vela Night's colors and a ring around its own cyan, the default, above the first theme cards" alt-ipad="Settings → Appearance on iPad: the Accent color row, with round swatches from Vela Night's colors and a ring around its own cyan, the default, above the theme gallery" caption="Accent color, at the top of the theme gallery." />

Every theme has an **accent color**, used for buttons, the selected channel, links, mention highlights, focus rings and more. To use a different one, pick it from **Accent color** at the top of **Settings → Appearance → Theme**.

- **The choices come from the theme itself:** its nick colors and its [mIRC](https://www.mirc.com) colors 0–15, keeping up to ten that work as an accent. A color makes the list if it isn't grey or too close to the text color, stands out against the window and sidebar, and looks different from the others. **Default**, the theme's own accent, always comes first.
- **Each swatch has a name,** such as "Purple" or "Default (Cyan)"<Device mac>: hover it to see it</Device>. A ring marks the one in use.
- **Everything the theme draws in its accent switches over:** buttons, selection, links, mention highlights, the sidebar selection, focus rings, the welcome screen's picture and so on. Text in the new accent is lightened or darkened as needed to stay readable (4.5:1).
- **Text on the accent stays readable too.** On buttons, badges and the selected item in Settings, a light theme uses white whenever it reads on the new accent (4.5:1), and a dark shade of the accent when it doesn't, as on a yellow. A dark theme keeps its own text color while it reads.
- **Colors with a meaning never change.** Errors, warnings, success, and joins, parts and quits keep their colors, even if they matched the old accent.
- **Each theme keeps its own choice.** When themes switch and the day and night themes differ, there are two rows: **Day accent** and **Night accent** (or **Light Mode accent** and **Dark Mode accent**).

<Screenshot src="/screenshots/accent-purple.webp" alt="Vela in Vela Night with a purple accent: the selected channel, the badges for mentions and private messages, the mention highlight, your own nick and the message box's emoji and send buttons are purple instead of cyan" alt-iphone="Vela on iPhone in Vela Night with a purple accent: the Activity badge, the mention highlight, your own nick and the message box's emoji and send buttons are purple instead of cyan" caption="Vela Night with its Purple accent." />

From [Search or Commands](/guide/command-palette#run-a-command): **Theme: Next Accent Color** steps through the swatches (after the last, it's back to Default), and **Theme: Reset Accent Color** goes back to the theme's own accent.

If a theme has no other colors that work as an accent, the row says so. If you've set the theme's accent yourself in settings.json, the row says that instead, and picking a swatch replaces it. The picker saves its choice in [settings.json](/customize/settings-json#accent-colors), so it survives updates and travels with your settings.

## Message Box Border {#message-box-border}

The message box has a quiet border that doesn't change while you type; the blinking cursor shows where you're typing. To change it, go to **Settings → Appearance → Message Box**:

- **Border** sets the style:
  - **None:** no border, just the field's own background color.
  - **Subtle** (the default): a quiet 1-point line in the theme's border color, the same whether or not you're typing.
  - **Accent when typing:** the quiet line turns into a thicker line in the accent color while the field has focus.
- **Border color** sets its color, from the theme's own colors:
  - **Default** first: the theme's own border (and, with **Accent when typing**, its accent while you type).
  - Then the theme's quiet grays, from quietest to strongest: its **Divider**, **Window Border**, **Link Preview Border**, **Placeholder** and **Secondary Text** colors, leaving out any that look like another swatch.
  - Then its **Accent** and a few of its other colors.<Device mac> Hover a swatch for its name.</Device>
  - **Custom…** opens the color picker for any color, transparency included.

A color you choose shows whether or not you're typing, with either style, and it's grayed out with **None**. Each theme keeps its own color; when themes switch and the day and night themes differ, there are two rows, **Day border color** and **Night border color** (or **Light Mode** and **Dark Mode**).

- **The border color beats the accent color.** Picking or resetting an [accent](#accent-color) never changes a border color you chose. Choose **Default** for the border, and it follows the accent again.
- **The same color is used nearby:** the line under the reply bar, the outline of the paste confirmation, the palette's outline and the emoji picker's search field use the same two theme colors, `input.border` and `input.focusBorder`.
- **None on light themes:** with no border, the field stands apart from the bar around it only by its background. In Lighter, Vela Paper, Vela Mist and Sandy Beach (and the dark Ocean theme), the field is only slightly lighter than the bar, so it's hard to see. **Subtle** with a quiet color, such as **Divider**, is a gentler choice there.

From [Search or Commands](/guide/command-palette#run-a-command): **Typing: Message Box Border: None**, **Subtle** and **Accent When Typing**. The style is [`appearance.messageBoxBorder`](/reference/settings#appearance.messageBoxBorder) in settings.json, and the color is saved in [`appearance.colorCustomizations`](/customize/settings-json#message-box-border-color).

## Menu Icons {#menu-icons}

<Device mac>Right-click</Device><Device touch>Touch and hold</Device> a channel, a network, a message or a person for its menu. **Settings → Appearance → Menus → Icons** chooses which items have an icon:

- **None:** only words.
- **Main actions** (the default): the most used items, such as **Mark as Read** and **Reply**, and the ones to be sure of, such as **Remove Channel…**.
- **All:** every item that has an icon.

Every item keeps its words, whichever you choose.<Device mac> macOS 27 leaves icons out of menus unless an app asks for them. Vela asks for the ones you choose.</Device>

From [Search or Commands](/guide/command-palette#run-a-command): **Appearance: Menu Icons: None**, **Main Actions** and **All**. The setting is [`appearance.menuIcons`](/reference/settings#appearance.menuIcons).

## Holidays {#holidays}

In December, the welcome scene, the valley behind **Pick a Conversation**, on the welcome screen and in **Set Up Vela**, celebrates:

- **Snow.** All month, snow lies on the scene's peaks, hills and trees, and snow falls on it for about a minute each time it appears. The flakes are soft, round points like the scene's stars, in the theme's own colors: glowing by night, softly shaded by day.
- **Santa.** Through Christmas Day, a few seconds after the scene appears, Santa's sleigh and reindeer cross its sky, past the moon or the sun, and leave in a flash: the stars around them stretch out (by day, streaks of sunlight), they're gone, and at night the stars sparkle for a moment after. He comes at most once an hour, even if you open Vela again.

A few things to know:

- **They cost next to nothing.** They move only while the scene is on screen and Vela is the app you're using, and stop while you're in another app, while the window is in the background and in Low Power Mode. With **Reduce Motion** on, the snow is a still picture and Santa rests, small, in front of the moon or the sun, with no flash or sparkle. VoiceOver skips them, and they never get in the way of a <Device mac>click</Device><Device touch>tap</Device>.
- **Vela works the date out on your device,** from its own clock and time zone, and its region for holidays that are only marked in some countries. Nothing is looked up online. All Vela keeps is when Santa last flew, on that device only, so he comes at most once an hour.
- **To turn them off,** turn off **Celebrate holidays** in **Settings → Appearance → Holidays**, or use **Theme: Toggle Holiday Touches** in [Search or Commands](/guide/command-palette#run-a-command). In settings.json it's [`appearance.celebrateHolidays`](/reference/settings#appearance.celebrateHolidays), on by default.

For theme authors, the flakes are `welcome.snow`, with `welcome.snowShade` for their soft edge: a glow on a dark theme, a cool shade on a light one, so they show on a pale sky.

## Your Own Themes {#your-own-themes}

Themes you import, save from the theme editor or write yourself live in Vela's **Themes folder**, and show in the gallery with the built-in ones.

::: device mac
Open the folder with **Theme → Reveal Themes Folder**, or **Reveal Themes Folder** in **Settings → Appearance → Make Your Own**. Drop a theme file in, and it appears in the list right away; edit one in your text editor, and Vela reloads it the moment you save. **Import Theme…**, in the same two places, brings in Vela and VS Code themes from anywhere on your Mac.
:::

::: device touch
To add a theme, go to **Settings → Appearance → Add Themes** and tap **Import Theme…**. The Files app opens: pick Vela or VS Code themes (`.json` or `.jsonc`), or a VS Code extension (`.vsix`). Vela copies them into its Themes folder, which the Files app can't reach, and offers to use the first one.

Themes you make on a Mac come over by themselves with [iCloud sync](/guide/icloud-sync), as long as **Themes** is on under **What Syncs** on both devices. The copies your devices share are in the Files app under **iCloud Drive → Vela → Themes**, and a theme file you put there reaches each device the next time it syncs.
:::

If a theme file has a mistake, Vela keeps showing the last version that worked and explains the problem in **Settings → Appearance**. If it only has a typo, such as a misspelled token name or a key themes don't have, the theme loads and **Settings → Appearance** lists what was ignored, with the name you probably meant. See [Typos and skipped values](/customize/creating-themes#problems).

A theme of your own with the same file name as a built-in one (for example `nord.json`) replaces the built-in in the list.

## Adjusting a Theme Without Editing It

To change just a color or two, add `appearance.colorCustomizations` to [settings.json](/customize/settings-json#color-customizations), or use its own editor in [Settings → Advanced](/customize/settings-editor#color-customizations), on any device. (The [accent color](#accent-color) and [message box border color](#message-box-border) pickers save their choices there too.) Overrides can apply to every theme or only to one:

```jsonc
"appearance.colorCustomizations": {
  "chat.timestamp": "#7A7A7A",
  "[Palenight]": { "accent": "#FFCB6B" }
}
```

## Translucency

Every built-in theme is opaque, so every color is exactly as designed. A theme can set `"vibrancy"` to put parts of the window on translucent materials:

- **`"sidebar"`:** the sidebar and the collapsed rail (or, with tab stacks, the tab bars) use the sidebar material.
- **`"window"`:** the whole main window is translucent.

::: device mac
On a Mac, these are macOS's own materials, so your desktop shows through, blurred.
:::

::: device touch
On iPhone and iPad, nothing outside Vela shows through: these parts use the system's frosted materials instead.
:::

The theme's colors tint the material, so it still looks like the theme. **Settings → Appearance → Details → Translucency** shows what the current theme uses. To try it on any theme, add `"vibrancy"` for the theme in [`appearance.colorCustomizations`](/customize/settings-json#color-customizations)<Device touch>: in [Settings → Advanced](/customize/settings-editor#color-customizations), choose **Add Override**, then `vibrancy`, and pick from its menu</Device><Device mac>, or choose **Translucency** in the [theme editor](/customize/theme-editor)</Device>. With **Reduce Transparency** on in <Device mac>**System Settings → Accessibility → Display**</Device><Device touch>**Settings → Accessibility → Display & Text Size**</Device>, every theme is drawn opaque. See [Translucency](/customize/creating-themes#translucency).

## What Themes Don't Change

- **Layout, fonts, sizes and spacing** aren't part of themes. Set them in **Settings → Layout** and **Settings → Messages**, or pick a layout, message style and density in [Settings → Presets](/guide/presets).
- **Menus, context menus, alerts and file pickers** are drawn by <Device mac>macOS</Device><Device iphone>iOS</Device><Device ipad>iPadOS</Device>. They follow the theme's light or dark type, not its colors.
