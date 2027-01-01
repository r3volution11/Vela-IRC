---
title: Settings Editor
description: Search, filter and change every Vela setting in Settings → Advanced on a Mac, iPhone or iPad, and on a Mac, edit settings.json in its JSON view with suggestions and inline problems.
---

# Settings Editor

**Settings → Advanced** is Vela's settings editor, modeled on [VS Code](https://code.visualstudio.com)'s. It lists every setting Vela has, including the ones that don't have a control on another pane, each with the right control for its type.<Device mac> Switch to the **JSON** view to edit [settings.json](/customize/settings-json) itself, with suggestions, inline problems and docs on hover.</Device>

<Screenshot src="/screenshots/settings-editor.webp" alt="Settings → Advanced in the UI view: a search field with a Modified button, category chips, then the Appearance settings, each titled like “Appearance: Theme” with its description and a control" alt-iphone="Settings → Advanced on iPhone: a search field with a Modified button, category chips, then the Appearance settings, each titled like “Appearance: Theme” with its description, and its control under it unless it's a switch" alt-ipad="Settings → Advanced on iPad: a search field with a Modified button, category chips, then the Appearance settings, each titled like “Appearance: Theme” with its description and a control" caption="The settings editor's UI view." caption-iphone="The settings editor on iPhone." caption-ipad="The settings editor on iPad." />

::: device mac
Both views work on the same file. A change in the UI view, or anywhere else in Settings, shows up in the JSON view, and a change you save in the JSON view applies everywhere.
:::

::: device touch
On iPhone and iPad, the settings editor is this list; the JSON view is on the Mac. Every setting is in the list, so you never need the file itself.
:::

## Opening It {#opening}

::: device mac
- **Settings → Advanced** (<kbd>⌘,</kbd>, then **Advanced**).
- **Type in the Search field** at the top of the Settings sidebar. The results show in Advanced as you type, and <kbd>Return</kbd> moves you into the editor's own search field.
:::

::: device iphone
- **Settings → Advanced**: swipe right for the sidebar, tap the gear at its bottom, then **Advanced**. With tabs or in Focus, the gear is at the end of the title bar. With a keyboard, <kbd>⌘,</kbd> opens Settings.
:::

::: device ipad
- **Settings → Advanced**: tap the gear at the bottom of the sidebar, then **Advanced**. With tabs or in Focus, the gear is at the end of the title bar. With a keyboard, <kbd>⌘,</kbd> opens Settings.
:::

- **Show in Settings Editor**, beside the title of the Appearance, Layout, Messages, Media, Accessibility, Networks, Notifications, Intelligence, AI Providers, iCloud Sync<Device mac> and Updates</Device> panes, shows just that pane's settings. Where there's less room beside the title, as on iPhone and in a narrow iPad window, it reads **Settings Editor**; where even that doesn't fit, and at the largest text sizes, it's under the title. The Spotlight settings on <Device mac>**Integrations**</Device><Device touch>**Siri & Spotlight**</Device> are `intelligence` settings, so they're listed with Intelligence's. **AI Privacy** has no settings of its own: whether a provider may be sent messages is its `consent` in `intelligence.providers`, on AI Providers. Each pane's [By Window Size](/guide/window-sizes#by-window-size) settings are listed with it. Messages has a message style for each size, **Message Style in Narrow Windows** and the rest ([`chat.layoutBySize.narrow`](/reference/settings#chat.layoutBySize.narrow), [`chat.layoutBySize.medium`](/reference/settings#chat.layoutBySize.medium), [`chat.layoutBySize.wide`](/reference/settings#chat.layoutBySize.wide) and [`chat.layoutBySize.short`](/reference/settings#chat.layoutBySize.short)), and **Density in Short Windows** ([`chat.densityBySize.short`](/reference/settings#chat.densityBySize.short)). Layout has a window layout for each size, **Window Layout in Narrow Windows** and the rest ([`navigation.layoutBySize.narrow`](/reference/settings#navigation.layoutBySize.narrow), [`navigation.layoutBySize.medium`](/reference/settings#navigation.layoutBySize.medium), [`navigation.layoutBySize.wide`](/reference/settings#navigation.layoutBySize.wide) and [`navigation.layoutBySize.short`](/reference/settings#navigation.layoutBySize.short)).
- **Settings: Search…** in [Search or Commands](/guide/command-palette#run-a-command)<Device mac>, or **Vela → Search Settings…**,</Device><Device ipad>, or **Vela → Search Settings…** in the iPad's menu bar,</Device> opens Advanced with the search field ready, keeping your last search.<Device touch> With a keyboard, what you type goes straight in; without one, tap the field for the on-screen keyboard.</Device>

::: device mac
At the top right, the **UI** | **JSON** switch changes views, and the **⋯** menu has **Open settings.json in External Editor**, **Reveal Data Folder** and [Reset All Settings…](#reset-all).
:::

::: device touch
At the top right, the **⋯** menu has [Reset All Settings…](#reset-all).
:::

## Finding a Setting {#search}

Type in **Search settings, or type @ for filters**. Words match a setting's title, key, description and current value, so `font`, `chat.clock` and `columns` all find something. The field counts the matches ("12 settings").<Device touch> With a keyboard,</Device> <kbd>⌘F</kbd> jumps to it and <kbd>Esc</kbd> clears it.

Type `@` for filters, which you can combine with words and with each other:

| Filter | Shows |
| --- | --- |
| `@modified` | Settings set in settings.json. The **Modified** button beside the field, with its count, turns this on and off. |
| `@unknown` | Keys in settings.json that Vela doesn't know. |
| `@category:chat` | One category, by its id or its name: `appearance`, `layout`, `chat` (or `messages`), `typing`, `history`, `media`, `gifs`, `accessibility`, `notifications`, `identity` (or `yournickname`), `connection`, `moderation`, `intelligence`, `aiProviders`, `updates` and `sync`. |
| `@pane:messages` | The settings on one pane: `appearance`, `layout`, `messages`, `media`, `accessibility`, `networks`, `notifications`, `intelligence`, `aiProviders`, `sync` or `updates`. This is what **Show in Settings Editor** uses. |

The chips under the field do the same for categories: **All**, **Appearance**, **Layout**, **Messages**, **Typing**, **History**, **Media**, **GIFs**, **Accessibility**, **Notifications**, **Your Nickname**, **Connection**, **Moderation**, **Intelligence**, **AI Providers**<Device mac>, **Updates**</Device> and **iCloud Sync**. An **Unknown** chip, with a warning sign, appears when settings.json has keys Vela doesn't know.

::: device mac
Vela from the Mac App Store has no **Updates** pane, and the settings editor leaves out the `updates` settings too: the App Store updates Vela. settings.json keeps them as they are, for the [direct download](/guide/install#editions) on the same Mac.
:::

::: device touch
There's no **Updates** category: the App Store updates Vela on iPhone and iPad, so the settings editor leaves out the `updates` settings. If settings.json has them (from a Mac, through [iCloud sync](/guide/icloud-sync)), they stay as they are.
:::

<Screenshot src="/screenshots/settings-editor-modified.webp" alt="The settings editor filtered with @modified: the Modified button is on, with a count of 22, and the list shows only the Appearance and Layout settings that are set in settings.json, each with an accent bar on its left" caption="@modified: only what's set in settings.json." />

## The List {#list}

Settings are grouped by category. Each group's header counts its settings and links to the pane where they usually live ("Messages pane").

Each row shows the setting's name ("Chat: **Layout**") and what it does.<Device mac> Hover the name to see its key, such as `chat.layout`.</Device> A bar on the left means the setting is in settings.json: in the accent color for a setting you've changed, in amber for a key Vela doesn't know.

::: device mac
Hover a row and click its **⚙** button, or right-click its name, for:
:::

::: device touch
Tap the **⚙** beside a setting's name, or touch and hold the name, for:
:::

- **Reset Setting**, which removes it from settings.json so it goes back to its default (**Remove Setting** for an unknown key);
- **Copy Setting ID**, such as `chat.layout`;
- **Copy Setting as JSON**, a line ready to paste into settings.json;
- **Edit in settings.json**, on a Mac, which opens the [JSON view](#json-view) with the value selected, adding the setting with its default value if it isn't in the file yet.

Changes apply immediately. Setting something back to its default removes it from settings.json, as in VS Code, so the file only ever holds what you've changed.

## Controls {#controls}

| Setting | Control |
| --- | --- |
| **On or off** | A switch. |
| **On, off or Same as the system** (autocorrect, text replacements, smart quotes and dashes) | A switch with **Same as <Device mac>macOS</Device><Device iphone>iOS</Device><Device ipad>iPadOS</Device>** under it while it follows your device's setting. Once you change it, **Use <Device mac>macOS</Device><Device iphone>iOS</Device><Device ipad>iPadOS</Device> Setting** goes back to following it. See [Following macOS](/guide/sending-messages#following-macos). |
| **A choice** | A pop-up menu with readable names, such as **Grouped**, **Text only** or **12-hour**.<Device mac> Hover it to see the value as it's written in settings.json.</Device> |
| **A number** | A field and a stepper.<Device mac> Hover the field for the allowed range.</Device> Type a number and press <kbd>Return</kbd><Device touch> (leaving the field saves it too)</Device>; a number out of range says "Must be between 9 and 28." and isn't saved, and <kbd>Esc</kbd> puts the old one back. |
| **Text with suggestions** (fonts, themes, the timestamp format and the translation language) | A field holding one chip. Pick a suggestion or type your own. Fonts are shown in their own typeface, and timestamp formats with a sample time. Remove the chip (**×**) to go back to the default. |
| **A list** (highlight words, and the channels with media turned off, blurred images or automatic translation) | A field of chips. See [below](#chips). |
| **A list of choices** (what the Dock or app icon badge counts, and which messages bounce the Dock icon) | A field of chips offering only the setting's choices, with readable names such as **Private messages**. Anything else is refused. |
| **Site Rules** | The same editor as **Settings → Media → Site Rules**, with **Everything**, **Text only** or **Nothing** for each site. New sites are suggested from your rules and from links in your conversations. See [Site rules](/guide/inline-media#site-rules). |
| **Color customizations** | Override groups. See [below](#color-customizations). |

### Lists of Chips {#chips}

- **<Device mac>Click</Device><Device touch>Tap</Device> in the field** to see suggestions, and <Device mac>click</Device><Device touch>tap</Device> one to pick it. With a keyboard, move with <kbd>↑</kbd> <kbd>↓</kbd> and pick one with <kbd>Return</kbd> or <kbd>Tab</kbd>.
- **Type your own** and press <kbd>Return</kbd> or type a comma to add it. Leaving the field adds what's typed, too<Device touch>, as does closing Settings</Device>. A word that's already there isn't added twice.
- **Remove a chip** with its **×**, or press <kbd>⌫</kbd> in the empty field to remove the last one.
- **Channels read like this:** `#vela · Libera.Chat` for one channel, and `All of Libera.Chat` for a whole network.

### Color Customizations {#color-customizations}

[`appearance.colorCustomizations`](/customize/settings-json#color-customizations) gets an editor of its own:

- **All Themes** comes first, then a group for each theme scope, such as `[Palenight]` or `[Catppuccin *]`, saying which themes it covers. The theme you're using is marked **In use**. <Device mac>Click</Device><Device touch>Tap</Device> a group's chevron to fold it.
- **Each override** has its token, a color well, a hex field (`#RGB`, `#RRGGBB` or `#RRGGBBAA`) and a remove button.<Device mac> Hover a token to read what it colors.</Device> Tokens set by the [accent color](/customize/themes#accent-color) picker are labeled **Accent picker**; change one here and it becomes yours, so picking **Default** in Settings → Appearance leaves it alone.
- **Add Override** suggests [theme tokens](/reference/theme-tokens) and starts from the theme's current color.
- **Add Overrides for a Theme…** adds a group for a theme name or a pattern such as `Catppuccin *`.
- **Nick colors and [mIRC](https://www.mirc.com) colors** (`nickColors`, `ircColors`) show as swatches; on a Mac, an **Edit** link changes them in settings.json. **Vibrancy** is a pop-up menu.
- **Edit in settings.json**, on a Mac, opens the JSON view at the whole setting.

### Unknown Settings {#unknown}

A key Vela doesn't know, perhaps a typo or a setting from a newer version, is listed under **Unknown** with "Unknown setting. Vela keeps it but doesn't use it." Its value is shown as JSON you can edit (Vela checks it as you type), and **Remove** deletes it. On a Mac, the [JSON view](#problems) suggests what you might have meant.

### Reset All Settings {#reset-all}

**⋯ → Reset All Settings…** asks "Reset all settings to their defaults?" and says how many settings it will remove. **Reset All Settings** removes them from settings.json; **Cancel** keeps everything. Unknown keys are kept, and your networks, themes and saved message history aren't affected. **Save message history** goes back to its default, off, so new messages aren't saved until you turn it on again; the confirmation says so when it's on.

## The JSON View <Badge text="Mac" /> {#json-view}

::: device touch
The JSON view is on the Mac. On iPhone and iPad, change settings in the list above, or, with [iCloud sync](/guide/icloud-sync) on, edit the shared settings.json in the Files app (see [Opening it](/customize/settings-json#opening-it)).
:::

On a Mac, click **JSON** to edit settings.json right in Settings. It's **JSON with Comments**, like VS Code's settings: `//` and `/* */` comments and trailing commas are fine.

<Screenshot src="/screenshots/settings-json.webp" devices="mac" alt="The JSON view with Defaults on: the read-only Default Settings on the left, each setting under a comment describing it, and settings.json on the right with comments, a squiggle under a misspelled key and another under a bad value, and “2 problems” in the bottom bar" caption="The JSON view, with the default settings alongside." />

**Changes apply when you save** (<kbd>⌘S</kbd>), not as you type. Text uses your chat's monospace font, a point smaller than your chat text (between 11 and 16 points), with line numbers, and long lines wrap.

### The Toolbar {#toolbar}

From left to right:

| Item | What it does |
| --- | --- |
| **The file's path** | Hover it for the full path, or select it to copy it. **● Edited** follows it while you have unsaved changes, and the **JSON** switch shows a dot. |
| **Defaults** | Shows the read-only [default settings](#defaults) on the left. Vela remembers whether it's on. |
| **Find** (magnifying glass) | Opens the find bar (<kbd>⌘F</kbd>). |
| **Revert** (curved arrow) | Throws away your changes and goes back to the file on disk. |
| **Open in External Editor** | Opens settings.json in your default editor for JSON files. |
| **Save** | Saves the file exactly as you typed it, even if it has errors (<kbd>⌘S</kbd>). |

### Keyboard {#json-keyboard}

| Press | To |
| --- | --- |
| <kbd>⌘S</kbd> | Save |
| <kbd>⌘F</kbd> | Find; <kbd>⌥⌘F</kbd> finds and replaces |
| <kbd>⌘G</kbd> / <kbd>⇧⌘G</kbd> | Next / previous match |
| <kbd>⌘E</kbd> | Find the selected text |
| <kbd>⌃Space</kbd>, <kbd>⌥Esc</kbd> or <kbd>F5</kbd> | Show suggestions |
| <kbd>Tab</kbd> / <kbd>⇧Tab</kbd> | Indent (with the file's own tabs or spaces) / outdent |
| <kbd>Return</kbd> | New line, keeping the indentation, and one level deeper after `{` or `[` |
| <kbd>"</kbd> | Adds the closing quote too, or steps over one that's already there |
| <kbd>⌘Z</kbd> / <kbd>⇧⌘Z</kbd> | Undo / redo |

::: tip ⌃Space does nothing?
macOS uses <kbd>⌃Space</kbd> to switch input sources when you have more than one keyboard language. Use <kbd>⌥Esc</kbd> or <kbd>F5</kbd> instead.
:::

### Suggestions {#suggestions}

<Screenshot src="/screenshots/settings-json-complete.webp" devices="mac" alt="Suggestions after typing “media.” on a new line: media.autoLoad, media.showLinkCards, media.linkPreviewSize and other media settings, each with its title, and below the list the highlighted setting's description and default" caption="Suggestions for a setting name." />

Suggestions appear as you type: after a `"` where a setting name goes, after a `:`, inside a string, and after `[` in a list. Use <kbd>↑</kbd> <kbd>↓</kbd> (or <kbd>Page Up</kbd> <kbd>Page Down</kbd>) to move, <kbd>Return</kbd> or <kbd>Tab</kbd> to insert, or click one. <kbd>Esc</kbd> closes the list.

- **Setting names** come with their title, and the highlighted one's description and default show underneath. A dot marks settings already in the file.
- **Choosing a setting** inserts it with its default value selected, ready to type over, and offers the other values when there's a choice.
- **Values** include `true` and `false`, each setting's choices (inside the list, for lists of choices like `dock.badgeCounts`), your themes and fonts, timestamp formats, translation languages and your channels (`#vela · Libera.Chat`).
- **Inside `appearance.colorCustomizations`**, you get theme tokens, `"[Theme Name]"` scopes, `nickColors`, `ircColors` and `vibrancy`, and for a token's value, the color it has in your current theme.
- **Inside `media.siteRules`**, you get sites from your rules and from links in your conversations, then `"allow"`, `"textOnly"` or `"block"`.

### Problems {#problems}

<Screenshot src="/screenshots/settings-json-problems.webp" devices="mac" alt="A card under the misspelled key “chat.fontSzie” reading “Unknown setting. Did you mean “chat.fontSize”?” with a Change to “chat.fontSize” button, and the problems list open at the bottom with a warning and an error, each with its line and column" caption="Hover a problem for a fix, or open the problems list." />

Vela checks the file as you type. Each problem gets a squiggle under it and a dot beside its line number: red for errors, amber for warnings and gray for notes. Hover a squiggle to read it; for an unknown key with a likely match, click **Change to “…”** to fix it.

The bar at the bottom counts the problems ("2 problems", with errors and warnings), and shows where the cursor is ("Ln 10, Col 5"). Click the count to list them, and click one to jump to it.

| Message | Means |
| --- | --- |
| "Expected a comma." and other syntax errors | The file can't be read. Vela keeps using the last valid settings until it's fixed. |
| "Unknown setting. Did you mean “chat.fontSize”?" | Vela doesn't know the key. It's kept in the file but not used. |
| "“chat.layout” is set again below; only the last one is used." | The same key appears twice. The last one wins, as in VS Code. |
| "Expected true or false.", "Expected a number." and the like | The value has the wrong type, so the setting uses its default. |
| "Expected true, false or `"system"`." | For the three typing settings that can [follow macOS](/guide/sending-messages#following-macos). |
| "Value is not accepted. Valid values: “system”, “12h”, “24h”." | Not one of the setting's choices, so it uses its default. |
| "Value must be between 9 and 28." | A number outside the setting's range. |
| "Replaced by media.siteRules. Vela converts this setting when it starts." | A setting from an older version, which Vela upgrades for you. |

Unknown tokens and malformed colors inside `appearance.colorCustomizations` are flagged too.

### Docs on Hover {#hover}

<Screenshot src="/screenshots/settings-json-hover.webp" devices="mac" alt="A card under “history.retentionDays”: History: Keep Messages (Days), marked Modified, with the key, a description, Default 0 and Type “Whole number from 0 to 3650”" caption="Hover a setting to read about it." />

Hover a setting's name for its title and key, what it does, its default, and its type or allowed values. **Modified** means it's set in your settings.json. Hovering a theme token in `appearance.colorCustomizations` says what it colors.

### Default Settings {#defaults}

Click **Defaults** to see **Default Settings**, a read-only list of every setting with its description and default value, beside your file. Hover a setting there and click **✎** to copy it into settings.json with its default value, or to jump to it if it's already there.

### Unsaved Changes {#unsaved}

| Banner | When | Buttons |
| --- | --- | --- |
| **Save changes to settings.json?** | You switch to the UI view, or close Settings while the JSON view is showing, with unsaved changes. | **Save**, **Discard**, **Cancel** |
| **settings.json changed on disk.** | The file changed (in another editor, say) while you have unsaved changes. | **Reload** takes the version on disk; **Keep My Changes** keeps yours, to save over it. |
| **settings.json has errors.** | You saved a file Vela can't read. Vela keeps using the last valid settings until you fix it. | |
| **settings.json wasn't saved.** | Writing the file failed, with the reason. | |

With no unsaved changes, a change on disk just reloads, keeping your place in the file.

Unsaved changes survive switching panes and closing Settings, but not quitting Vela. There's no Format Document command yet.

## How settings.json Is Kept Tidy {#comments}

Whichever way you change a setting, in the editor, on another pane, in Settings → Presets or with the accent color picker, Vela changes only that setting's text in settings.json, so your **comments and formatting stay as they are**. See [Comments and formatting](/customize/settings-json#comments) for the details.
