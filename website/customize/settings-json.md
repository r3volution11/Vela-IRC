---
title: settings.json
description: Configure Vela with a VS Code-style settings.json that keeps your comments and applies as soon as you save, and override theme colors and accents with appearance.colorCustomizations.
covers: [themes, networks]
---

# settings.json

Everything you can set in Vela's Settings, and a little more, lives in one plain-text file, `settings.json`, just like [VS Code](https://code.visualstudio.com)'s user settings. Each Mac, iPhone and iPad has its own, and [iCloud sync](/guide/icloud-sync) can share it between them.

On every device, the [settings editor](/customize/settings-editor) in **Settings → Advanced** lists every setting with a control for each. On a Mac, you can also edit the file itself, in any text editor or in the settings editor's **JSON** view, with suggestions and checks as you type, and Vela applies your changes the moment you save.

## Opening It {#opening-it}

::: device mac
To open settings.json in your default editor for JSON files:

- **Theme → Open settings.json**
- In [Search or Commands](/guide/command-palette#run-a-command): **Settings: Open settings.json**
- In **Settings → Advanced**: **⋯ → Open settings.json in External Editor**, or **Open in External Editor** in the JSON view's toolbar

The file is at:

```text
~/Library/Containers/io.github.r3volution11.Vela/Data/Library/Application Support/Vela/settings.json
```
:::

::: device touch
On iPhone and iPad, settings.json is inside Vela, where the Files app can't reach it, so change your settings in [Settings → Advanced](/customize/settings-editor): every setting is there, with a control for each. Open Settings from the gear at the bottom of the sidebar, or at the end of the title bar with tabs or in Focus.

With iCloud sync on, the settings your devices share are also in a settings.json in the Files app, under **iCloud Drive → Vela**. You can edit it in any app that edits text, and each device takes the change the next time it syncs. Settings each device keeps for itself aren't in it.
:::

## How It Works

- It's a flat JSON object of dotted keys, such as `"chat.fontSize": 14`. It's JSON with Comments: `//` and `/* */` comments and trailing commas are allowed.
- **Only the settings you change are stored.** A missing key uses its default, and a value of the wrong type, or one that isn't among a setting's choices, falls back to the default too.
- **Changes in either direction are live.** Saving the file updates Vela immediately, and changes you make in Settings are written back to the file, [keeping your comments](#comments).
- **Mistakes are safe.** If the file doesn't parse (say, a missing comma), Vela keeps your last good settings and shows where the problem is in **Settings → Advanced**, for example "settings.json is invalid; keeping previous values. Line 3, column 3: Expected a comma." Changes you make in Settings meanwhile work as usual, and are written to the file once it's fixed, so a half-typed edit is never overwritten.
- **Unknown keys are kept**, so a setting from a newer version of Vela survives a trip through an older one.
- **A key set twice uses the last one**, as in VS Code.
- **With [iCloud sync](/guide/icloud-sync) on,** your changes go to your other Macs, iPhones and iPads, and theirs come here, merged key by key. Settings this device keeps for itself stay as they are. A shared copy of the file, comments and all, is in Vela's folder in iCloud Drive.
- **Replaced settings are upgraded.** When a newer Vela replaces a setting (`media.blockedDomains` became `media.siteRules`, for example), it converts your value when it starts and removes the old key.

Every key is listed, with its description, type and default, in the [settings reference](/reference/settings), and in the [settings editor](/customize/settings-editor), where you can search them and see which ones you've changed.

## Comments and Formatting {#comments}

When you change a setting in Vela, in Settings, the settings editor, Settings → Presets or the accent color picker, Vela edits settings.json the way you would: it changes only that setting's text and leaves the rest of the file alone, comments, blank lines and all.

- **A changed value** is replaced where it is.
- **A setting reset to its default** is removed along with its line, including a comment at the end of that line. Comments on the lines above it stay.
- **A new setting** goes after the last one, before any comments at the end of the file. It follows the file's own style: tabs or spaces and how many, line endings, `"key": value` or `"key" : value`, and whether the last entry has a trailing comma.
- **Objects** such as `appearance.colorCustomizations` and `media.siteRules` are changed entry by entry, so comments inside them survive too.
- **Lists** (arrays) are rewritten whole when they change, so comments inside a list are lost. Comments around it are kept.
- **A missing or empty file** is created fresh, indented with four spaces. A file with nothing but comments keeps them.
- **While the file has a syntax error,** Vela doesn't write to it at all.

## An Example

```jsonc
{
  // Always Tokyo Night, whatever the time or your system is doing
  "appearance.theme": "Tokyo Night",
  "appearance.switching": "fixed",

  // Tabs in the title bar, as pills
  "navigation.style": "tabs",
  "tabs.placement": "titleBar",
  "tabs.roundness": 1,

  // Compact, quiet conversations
  "chat.layout": "columns",
  "chat.showJoinPart": "hide",
  "chat.clock": "24h",
  "chat.timestampSeconds": true,

  // Previews per site: "block" (nothing), "textOnly" or "allow" (everything)
  "media.siteRules": {
    "example.com": "block",
    "news.example": "textOnly"
  }
}
```

## Color Customizations {#color-customizations}

Like VS Code's `workbench.colorCustomizations`, `appearance.colorCustomizations` overrides theme colors without editing the theme:

```jsonc
"appearance.colorCustomizations": {
  // Every theme
  "chat.timestamp": "#7A7A7A",

  // Only Palenight
  "[Palenight]": {
    "accent": "#FFCB6B",
    "nickColors": ["#F07178", "#C3E88D", "#82AAFF", "#C792EA"]
  },

  // Several themes at once, and wildcards
  "[Nord][Dracula]": { "chat.selfNick": "#FFB86C" },
  "[Catppuccin *]": { "ircColors": { "4": "#FF5555" } },
  "[Solarized*]": { "vibrancy": "sidebar" }
}
```

- Keys are [token names](/reference/theme-tokens), plus `nickColors`, `ircColors` and `vibrancy` (`"none"`, `"sidebar"` or `"window"`; see [Translucency](/customize/creating-themes#translucency)).
- A `"[Theme Name]"` block applies only to themes whose name or id matches, ignoring case. List several in one key, and use `*` as a wildcard.
- Theme-specific values win over global ones.
- Unknown tokens and malformed colors are ignored and listed in **Settings → Appearance**, with the token you probably meant: "“sidebar.backgroud” is not a theme color token, so it's ignored. Did you mean “sidebar.background”?"
- Customizations apply to the theme in use and to the previews in the theme gallery and picker, but not inside the theme editor.

From lowest to highest priority, a color comes from: the token's default, the included theme(s), the theme's own `colors`, global `colorCustomizations`, then `"[Theme Name]"` customizations.

### Accent Colors {#accent-colors}

The [accent color](/customize/themes#accent-color) picker in **Settings → Appearance** saves its choice here too, in the theme's own scope. It sets `accent`, a readable `accentText` and `accentForeground`, and every other token the theme draws in its accent, then lists what it wrote under `"$accentPicker"`. Picking Cyan for Palenight writes:

```jsonc
"appearance.colorCustomizations": {
  "[Palenight]": {
    "accent": "#89DDFF",
    "accentForeground": "#08222B",
    "accentText": "#89DDFF",
    "button.background": "#89DDFF",
    "chat.highlightBorder": "#89DDFF",
    "sidebar.activeBackground": "#304153",
    // …and the other tokens Palenight draws in its accent
    "$accentPicker": ["accent", "accentForeground", "accentText", "button.background", "chat.highlightBorder", "sidebar.activeBackground", …]
  }
}
```

- **Your own overrides win.** The picker never replaces a token you set yourself, in the theme's scope, at the top level or in another scope that matches the theme. The exception is `accent` itself: picking a swatch always sets it.
- **Default (or Theme: Reset Accent Color) removes only what the picker wrote**, as listed in `"$accentPicker"`, and drops the theme's scope if nothing else is left in it. Your own entries stay.
- **Leave `"$accentPicker"` alone.** It isn't a color, and it's how Vela knows which entries are its own. If you edit one of those entries by hand, also take its name out of the list, or Default will remove it.
- **The picker writes to an existing scope** that names only this theme (such as `"[palenight]"`), or else adds `"[Theme Name]"`.
- **Settings → Appearance → Color overrides** counts only the entries you wrote yourself, not the accent or border pickers'.

### Message Box Border Color {#message-box-border-color}

The [message box border](/customize/themes#message-box-border) color in **Settings → Appearance → Message Box** is saved the same way, in the theme's own scope. It sets both `input.border` and `input.focusBorder` to the color, so it shows whether or not you're typing, and lists them under `"$borderPicker"`:

```jsonc
"appearance.colorCustomizations": {
  "[Palenight]": {
    "input.border": "#4E5579",
    "input.focusBorder": "#4E5579",
    "$borderPicker": ["input.border", "input.focusBorder"]
  }
}
```

- **It wins over the accent color picker.** Choosing a border color takes `input.focusBorder` over from the accent picker (out of `"$accentPicker"`, when the accent picker had set it), and picking or resetting an accent leaves the border's entries alone. Both pickers share the theme's scope.
- **Default removes only the picker's two entries and `"$borderPicker"`.** If you're using a picked accent, `input.focusBorder` goes back to it. The theme's scope is dropped if nothing else is left in it.
- **Leave `"$borderPicker"` alone**, as with `"$accentPicker"`. Changing one of its entries in the [settings editor](/customize/settings-editor#color-customizations) (**Settings → Advanced**) takes it out of the list for you; in the file, take its name out too.
- **`input.border` you set yourself** (at the top level or in a scope) shows as a custom color in Settings → Appearance, and Default doesn't remove it.

Whether there's a border at all is a separate setting, [`appearance.messageBoxBorder`](/reference/settings#appearance.messageBoxBorder): `"none"`, `"subtle"` (the default) or `"accent"` (the accent color while you type).

## networks.json

Your networks are kept in `networks.json` in the same folder.<Device mac> You can edit it by hand while Vela is quit, but the [network editor](/guide/adding-a-network) is easier.</Device><Device touch> Change your networks in the [network editor](/guide/adding-a-network): the file is inside Vela, where the Files app can't reach it.</Device> It never contains passwords: those are in the keychain, and with iCloud sync, in iCloud Keychain.

A network's `nick`, `alternateNicks`, `username` and `realname` can be empty: the network then uses [Your Nickname](/guide/adding-a-network#your-nickname), the [`identity.*`](/reference/settings#identity.nick) settings in settings.json.

A bouncer network can have `pendingParts` and `pendingDetaches`: channels you removed or [left](/guide/joining-channels#through-a-bouncer) while Vela wasn't connected to the bouncer. Vela parts or detaches each on the bouncer after it next connects, then takes it off the list.

With [iCloud sync](/guide/icloud-sync) on, your networks sync with your other devices, apart from three fields that stay on each one: `clientCertificateRef` (each device picks its own client certificate), `pendingParts` and `pendingDetaches`.

Once you reorder a network's channels or conversations, it also has `conversationOrder`: their names in the order you put them, so [iCloud sync](/guide/icloud-sync) lists them the same way on every device. Channels and conversations it doesn't name go after the others.
