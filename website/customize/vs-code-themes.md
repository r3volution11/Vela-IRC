---
title: Importing VS Code Themes
description: Import any VS Code color theme into Vela on a Mac, iPhone or iPad, from a .json theme file or a whole .vsix extension, and how VS Code colors map onto Vela's tokens.
---

# Importing VS Code Themes

Vela's themes are modeled on [VS Code](https://code.visualstudio.com)'s, so almost any VS Code color theme makes a good Vela theme. To import one:

::: device mac
Choose **Theme → Import Theme…**, pick the file, and Vela switches to it right away. Or click **Import Theme…** in **Settings → Appearance → Make Your Own**, then **Use** on the theme it imported.
:::

::: device touch
Go to **Settings → Appearance → Add Themes** and tap **Import Theme…**. Pick the file in the Files app, then tap **Use** on the theme Vela imported.
:::

## What You Can Import

- **A VS Code color theme file**: `something-color-theme.json`. Comments are fine.
- **A whole extension**: a `.vsix` file. Every color theme in it is imported, named the way the extension names them, and themes that build on a base file are followed.
- **A Vela theme** (`.json` or `.jsonc`), which is added to your Themes folder. Import saves it in Vela's own format, so its comments and formatting aren't kept; to keep them, put the file in the Themes folder yourself, on a Mac.

Imported themes are written into your Themes folder as ordinary Vela themes, so you can edit them afterwards on a Mac, in the [theme editor](/customize/theme-editor) or a text editor. With [iCloud sync](/guide/icloud-sync) on, a theme you import on one device reaches your others. If a name clashes with a theme you already have, the import gets " (Imported)" added.

## Where to Find Theme Files

- **The Visual Studio Marketplace.** On a theme's page, **Download Extension** saves its `.vsix`.
- **[Open VSX](https://open-vsx.org).** Each extension has a download link for its `.vsix`.
- **Your own VS Code.** Installed extensions are in `~/.vscode/extensions/`; a theme's `.json` files are usually in its `themes` folder.
- **GitHub.** Most themes publish their source, often with ready-made `.json` theme files.

On iPhone and iPad, save the file to the Files app first: download it in Safari, or put it in iCloud Drive from your Mac.

## How Colors Are Mapped

Vela reads the theme's workbench colors and maps them onto its own tokens. Anything it can't map is derived, like any Vela theme.

| VS Code | Vela |
| --- | --- |
| `editor.background` / `editor.foreground` | `chat.*` and `window.*` |
| `sideBar.background` / `foreground` / `border` | `sidebar.*` |
| `sideBarSectionHeader.foreground` | `sidebar.headerForeground` |
| `list.activeSelectionBackground` / `Foreground` | `sidebar.activeBackground` / `Foreground` |
| `list.hoverBackground` | `sidebar.hoverBackground` |
| `activityBar.*`, `activityBarBadge.*` | `rail.*` |
| `titleBar.activeBackground` / `activeForeground` / `border` | `titleBar.*` |
| `input.*`, `button.*`, `focusBorder`, `scrollbarSlider.*` | `input.*`, `button.*`, `focusBorder`, `scrollbar.*` |
| `badge.*` | sidebar unread badges |
| `editorWidget.*`, `quickInput.*` | `popover.*` |
| `textLink.foreground` | `chat.link` |
| `editorLineNumber.foreground` | `chat.timestamp` |
| `editor.findMatchHighlightBackground` (or `wordHighlightBackground`) | `chat.highlightBackground` |
| `editor.selectionBackground` | `chat.selectionBackground` |
| `textCodeBlock.background` | `chat.codeBackground` |
| `terminal.ansi*` | `ircColors` 0–15 and the nick palette |

A few details:

- **The accent** is the first saturated, visible color among the activity bar badge, the active activity bar border, the primary button and the focus border.
- **Light or dark** comes from the file, the extension's `uiTheme`, or the brightness of the editor background.
- **Terminal colors become [mIRC](https://www.mirc.com) colors** the way terminal IRC clients map them, and the **nick palette** uses the theme's colored terminal entries, topped up from its syntax colors when there aren't enough.
- **Readability comes first.** Imported text colors that would be hard to read in Vela (VS Code line numbers are often deliberately faint) are dropped so Vela derives a readable one, and accent-colored text is lightened or darkened to reach a 4.5:1 contrast ratio.

After importing, open it in the [theme editor](/customize/theme-editor) on a Mac and check the **Contrast Issues** filter for anything worth a tweak.
