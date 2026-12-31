# Theming Vela

Everything in Vela's window is drawn from a theme: the sidebar, the conversation,
the composer, the member list, link previews, badges, even the nickname and [mIRC](https://www.mirc.com)
color palettes. Themes are plain JSON files of named color **tokens**, modeled on
[VS Code](https://code.visualstudio.com) color themes, so if you've ever tweaked `workbench.colorCustomizations`
you already know how this works.

**Themes are colors, and only colors.** A Vela theme sets colors (plus,
optionally, whether the window is see-through) and nothing else. Unlike themes
for some IRC clients or browsers, it can't change the layout, fonts, text size,
spacing or behavior: those are settings and presets, so every theme works with
every layout, and switching themes never loses your setup. Theme files have no
keys for anything else; Vela ignores any it doesn't know.

The step-by-step guide to making a theme is on the website:
[Creating themes](https://velairc.app/customize/creating-themes). This file is
the reference that lives with the source.

- [Quick start](#quick-start)
- [Where themes live](#where-themes-live)
- [The theme file](#the-theme-file)
- [How defaults and fallbacks work](#how-defaults-and-fallbacks-work)
- [Building on another theme with `include`](#building-on-another-theme-with-include)
- [Nick colors and IRC colors](#nick-colors-and-irc-colors)
- [Tweaking a theme without writing one](#tweaking-a-theme-without-writing-one)
- [Choosing themes, day and night](#choosing-themes-day-and-night)
- [Importing VS Code themes](#importing-vs-code-themes)
- [Checking your theme](#checking-your-theme)
- [Contrast and Themes as Designed](#contrast-and-themes-as-designed)
- [Limits](#limits)
- [Built-in themes](#built-in-themes)
- [Token reference](#token-reference)

## Quick start

1. Open the Themes folder (see below) and create `harbor.json`.
2. Paste this, save, and pick **Harbor** in Settings → Appearance:

   ```jsonc
   {
     "$schema": "https://raw.githubusercontent.com/r3volution11/Vela-IRC/main/schemas/vela-theme.schema.json",
     "name": "Harbor",
     "type": "dark",
     "colors": {
       "window.background": "#1D2733",
       "window.foreground": "#D3DCE6",
       "accent": "#F2A65A"
     }
   }
   ```

   Every other color is derived from these three (see
   [How defaults and fallbacks work](#how-defaults-and-fallbacks-work)).

3. Keep the file open in your editor. Every time you save, Vela reloads it
   instantly — no restart.

Because of `"$schema"`, editors such as VS Code, [Zed](https://zed.dev) and [Nova](https://nova.app) autocomplete
every token name, show its description and default, and flag typos and
malformed colors as you type. Vela checks too: see
[Typos and skipped values](#typos-and-skipped-values).

## Where themes live

On a Mac, Vela is sandboxed, so its Themes folder is inside its container.
**Theme → Reveal Themes Folder** opens it in Finder:

```text
~/Library/Containers/io.github.r3volution11.Vela/Data/Library/Application Support/Vela/Themes
```

On iPhone and iPad, the Themes folder is inside Vela, where the Files app
can't reach it, and there's no theme editor. Add a theme there with
**Settings → Appearance → Add Themes → Import Theme…**, which picks Vela or
VS Code themes (`.json`, `.jsonc`) or VS Code extensions (`.vsix`) in the
Files app and copies them into the folder. With iCloud sync on (and
**Themes** on under **What Syncs**), the themes in each device's Themes
folder reach the others, so a theme you make on a Mac shows up on your
iPhone and iPad by itself. The shared copies are in iCloud Drive's **Vela**
folder, in `Themes/`, where any app on any of your devices can open them.

Every `.json` or `.jsonc` file in that folder is a theme. Its **id** is the file
name without the extension (`my-theme`); its **name** is the `name` field.
Settings can refer to a theme by either, case-insensitively.

**Live reload.** Vela watches the folder. When a file is added, changed,
renamed or deleted, the theme list and the active theme update immediately. If
you save a file with a mistake in it (a missing comma, a bad color), Vela keeps
showing the **last version that worked** and reports the problem in Settings →
Appearance, so a half-finished edit never leaves you with a broken window.
A file with only typos still loads; see
[Typos and skipped values](#typos-and-skipped-values).

**Overriding a built-in.** A user theme whose file name matches a built-in id
(for example `nord.json`) replaces that built-in in the list. It can still
`"include": "Nord"` to start from the original.

## The theme file

Theme files are JSON with comments: `//` and `/* */` comments and trailing
commas are allowed.

| Field | Required | Meaning |
| --- | --- | --- |
| `$schema` | no | Schema URL, for editor autocompletion and validation. |
| `name` | yes | Display name. Must be unique among your themes. |
| `type` | yes | `"dark"` or `"light"`. Picks the token defaults and the appearance of system UI (see [Limits](#limits)). |
| `include` | no | Name or id of another theme to start from. |
| `author`, `description` | no | About the theme. Shown in the theme card's tooltip (Settings → Appearance), in Select Theme's tooltip and in the theme editor; a built-in theme's description also appears on the website's built-in themes page. |
| `colors` | no | Token → color. Anything you leave out is derived. |
| `nickColors` | no | Array of colors used for nicknames. |
| `ircColors` | no | mIRC color index (`"0"`–`"98"`) → color. |
| `vibrancy` | no | `"none"` (default), `"sidebar"` or `"window"`: whether the sidebar (or the tab bars) or the whole main window use macOS's translucent materials, tinted by the theme's colors. See [Translucency](#translucency). |
| `highContrast` | no | `true` for a theme made for low vision. Settings says so under its name, **Increase Contrast** can pick it, and `vela-theme-tool check` holds it to the higher level (see [Checking your theme](#checking-your-theme)): text at 7:1, and nick colors and their shades at 7:1 too. Only the file itself counts, not a theme it includes. |

Any other key is ignored and reported (see
[Typos and skipped values](#typos-and-skipped-values)).

Colors are hex strings: `#RGB`, `#RGBA`, `#RRGGBB` or `#RRGGBBAA`. Alpha is
honored everywhere, which is how hover and selection highlights stay subtle
on any background (`"chat.hoverBackground": "#FFFFFF0A"`).

## How defaults and fallbacks work

Each token has a default for dark themes and one for light themes, and most
defaults are *expressions over other tokens*. That means you can write a
convincing theme with three colors —

```jsonc
{ "name": "Three Colors", "type": "dark",
  "colors": { "window.background": "#20242C", "window.foreground": "#D8DEE9", "accent": "#E5A050" } }
```

— and everything else follows: the sidebar is a slightly darker tint of the
window, the member list matches the sidebar, links and your own nick use the
accent, badges use the accent with a readable text color, and so on. Set a
more specific token whenever you want to break the chain:

```text
memberList.background → sidebar.background → mix(window.background, #000000, 16%)
```

Setting `sidebar.background` moves the member list with it; setting
`memberList.background` changes only the member list.

Default expressions in the [token reference](#token-reference) use:

| Expression | Meaning |
| --- | --- |
| `#RRGGBB` | A fixed color. |
| `token.name` | The value of another token. |
| `mix(a, b, 30%)` | `a` blended 30% of the way toward `b`. |
| `transparent(a, 20%)` | `a` with its opacity multiplied by 20%. |
| `contrast(a)` | White, or a near-black tinted with `a`'s hue — whichever reads better on `a`. |

Resolution order, from lowest to highest priority:

1. the token's default for the theme's `type`
2. the included theme(s), deepest first
3. the theme's own `colors`
4. global `colorCustomizations` from settings
5. `"[Theme Name]"`-scoped `colorCustomizations`

Two tokens deserve a note:

- `accent` is the theme's signature color, used for fills (selection, badges,
  buttons, the rail indicator). `accentText` is the same accent used **as text**
  (links, your nick, mentions). They default to the same value in dark themes
  and a darker shade in light themes; set `accentText` when your accent is too
  light or too dark to read as text.
- `accentForeground` is text drawn **on** the accent. By default it's whichever
  of white or a dark tint reads better.

## Translucency

`vibrancy` puts parts of the main window on macOS's translucent materials
(`NSVisualEffectView`, blending with what's behind the window):

| Value | Sidebar and rail | Tab bars | Title strip, conversation, message bar, member list |
| --- | --- | --- | --- |
| `"none"` | opaque | opaque | opaque |
| `"sidebar"` | sidebar material | sidebar material | opaque |
| `"window"` | sidebar material | window material | window material |

The theme's surface colors tint the material: `sidebar.background`,
`rail.background`, `tab.barBackground`, `tab.serverBackground` (and
`titleBar.background` under title-bar tabs), and with `"window"`
`titleBar.background`, `chat.background`, `input.containerBackground` and
`memberList.background`. An **opaque color tints at 70%**; a color with its
own **alpha is used exactly as written** (`#RRGGBB00` shows the bare
material). With `"window"`, the full-width rows on the conversation
(`chat.highlightBackground`, and `chat.selfMessageBackground` when it differs
from `chat.background`) are tinted the same way. Everything drawn on those
surfaces (text, selection, badges, fields, cards) keeps its color.

The materials follow the window's active state, like the system's sidebars:
they're solid while the window is inactive. With **Reduce Transparency** on
(System Settings → Accessibility → Display), every theme is drawn as
`"none"`. The Settings and Theme Editor windows are always opaque.

On iPhone and iPad, nothing outside Vela can show through, so the same
surfaces use SwiftUI's nearest materials instead (`.regularMaterial` for the
sidebar material, `.thinMaterial` for the window's), tinted the same way.
Reduce Transparency (Settings → Accessibility → Display & Text Size) turns
them off there too.

The contrast checks stay meaningful: a surface on a material is measured as
its tint over a stand-in for the least favorable desktop, the material modeled
as 75% black over white (dark themes) or 75% white over black (light themes).
The rules live in `ThemeVibrancy` (VelaTheme), shared by the app, the theme
previews and `ThemeAudit`.

## Typos and skipped values

Problems that don't stop a theme from loading are reported in Settings →
Appearance ("Parts of my-theme.json were ignored"), at the top of the theme
editor and by `vela-theme-tool check`. Only the named key or value is left
out:

| Problem | Example message |
| --- | --- |
| Unknown token in `colors` | “colors.sidebar.backgroud” isn't a theme color token, so it's ignored. Did you mean “sidebar.background”? |
| Unknown top-level key that looks like layout or type | “fontSize” isn't a theme key, so it's ignored. Themes only contain colors: fonts, sizes and layout are settings (Settings → Messages and Layout, or settings.json). |
| Misspelled top-level key | “autor” isn't a theme key, so it's ignored. Did you mean “author”? |
| A token outside `colors` | “accent” isn't a theme key, so it's ignored. Color tokens go inside "colors": { "accent": … }. |
| Bad `vibrancy` (an error) | “vibrancy”: “glass” isn't a vibrancy value, so it's ignored. Use "none", "sidebar" or "window". |

Suggestions come from edit distance (as for unknown settings in settings.json),
kept tight for token names, which share long endings like `.background`.
Malformed colors, a missing `name` or `type`, and broken includes are still
errors that keep the last working version, as described above. The same
"Did you mean" suggestions appear for unknown tokens in
`appearance.colorCustomizations`.

## Building on another theme with `include`

```jsonc
{
  "name": "Palenight Midnight",
  "type": "dark",
  "include": "Palenight",
  "colors": {
    "window.background": "#1B1E2B",
    "titleBar.background": "#1B1E2B",
    "chat.background": "#1B1E2B",
    "input.containerBackground": "#1B1E2B",
    "settings.background": "#1B1E2B"
  }
}
```

The included theme's colors and IRC colors are merged key by key under yours;
its `nickColors` and `vibrancy` are used unless you set your own. Includes can
chain (up to 8 levels); loops are reported as errors. The value is a theme name
or id; a value ending in `.json` or `.jsonc` is read as a path relative to the
Themes folder.

Included colors count as explicitly set, so they don't follow your base
colors. Built-in themes set most tokens themselves (Palenight sets the title
bar, chat, input bar and Settings backgrounds to its background color one by
one), which is why the example above sets all five.

One exception keeps older themes working. Since Vela 2.5 most built-in themes
set `tab.inactiveForeground` themselves, a shade stronger than the
`sidebar.disconnectedForeground` it followed before. When a theme that
includes one sets `sidebar.disconnectedForeground` and not
`tab.inactiveForeground`, offline, muted and parted tabs follow it, as they
did (`ThemeResolver.builtInValuesThatFollow`).

## Nick colors and IRC colors

**`nickColors`** is the palette nicknames are drawn from. Each nick gets
the entry its name hashes to (case-insensitively, using IRC's RFC 1459 case
mapping, so `Nick[a]` and `nick{a}` match), so it has the same color in every
channel, in the member list and Activity, across launches and on every device
with the same theme. The more clearly different entries a palette has, the
less often two people share one; with **Settings → Messages → Nick colors**
set to **Plus shades** (`chat.nickColorSource`), Vela tells such people apart
with lighter or darker shades of their entry. Aim for 8–12 clearly different hues with at least 3:1
contrast — ideally 4.5:1 — against `chat.background` (7:1 in a
`highContrast` theme). Entries that would read as plain text (a grey close to
`chat.foreground`) or fall under 3:1 (7:1) aren't used.

With **Settings → Accessibility → Color-Blind-Friendly Nick Colors**
(`accessibility.colorBlindNickColors`), Vela uses its own palette in place of
`nickColors`, with every theme: Okabe and Ito's seven hues (orange, sky blue,
bluish green, yellow, blue, vermillion, reddish purple), made lighter or
darker for `chat.background` so each reads at the theme's nick contrast and
every pair stays apart with protanopia, deuteranopia and tritanopia. Your
theme's `nickColors` are still what the theme editor and `check` show.

When the theme loads, palette colors that look alike (an OKLab distance under
0.11, about the gap between a blue and a lavender) are moved a little apart:
the hue turns slightly first, then the color gets a touch lighter or darker,
then a touch less vivid. No color moves more than an OKLab distance of 0.06
or 25° of hue from what you wrote, loses more than a third of its chroma,
drops under 3:1 or comes near the text color; colors that look like no other
are used exactly as written. Colors
that look like `chat.selfNick` are kept for your own nick, as before, unless
a small change makes one clearly different from yours and from the rest. So
a palette with near twins still works, but the clearer your colors are as
written, the less Vela changes them.

**`ircColors`** are the colors behind mIRC formatting codes. 0–15 are the
classic colors (white, black, blue, green, red, brown, magenta, orange, yellow,
light green, cyan, light cyan, light blue, pink, grey, light grey) and are worth
tuning for your background; 16–98 are the standard extended palette and rarely
need changing. List only the indexes you change:

```jsonc
"ircColors": { "1": "#1B1E2B", "2": "#6C8EEF", "4": "#FF5370" }
```

## Tweaking a theme without writing one

Like VS Code's `workbench.colorCustomizations`, settings.json can override
colors on top of whatever theme is active:

```jsonc
"appearance.colorCustomizations": {
  // Applies to every theme.
  "chat.timestamp": "#7A7A7A",

  // Applies only to Palenight.
  "[Palenight]": {
    "accent": "#FFCB6B",
    "nickColors": ["#F07178", "#C3E88D", "#82AAFF", "#C792EA"]
  },

  // Several themes at once, and wildcards.
  "[Nord][Dracula]": { "chat.selfNick": "#FFB86C" },
  "[Catppuccin *]": { "ircColors": { "4": "#FF5555" } },
  "[Solarized*]": { "vibrancy": "sidebar" }
}
```

Scopes match a theme's name or id, case-insensitively. Scoped values win over
global ones. Entries with unknown token names or malformed colors are ignored
and listed in Settings → Appearance. Customizations apply to the active theme
and to the previews in the theme picker, but not to the theme editor's draft,
so the editor always shows the theme exactly as written. As with `include`,
`sidebar.disconnectedForeground` customized for a built-in theme colors its
offline tabs too, unless `tab.inactiveForeground` is customized as well.

The **Accent color** picker in Settings → Appearance writes here too. It
offers a theme's own `nickColors` and `ircColors` 0–15 that work as an accent
(not grey, clear of the text color, 3:1 against the window and sidebar, and
distinct from each other; at most ten), and switching to one recolors every
token the theme draws in its accent, keeping text readable. Text on accent
fills (`accentForeground`) becomes white in a light theme whenever white reads
at 4.5:1 on the new accent, and otherwise a dark shade of it; a dark theme
keeps its own `accentForeground` (re-tinted to the new hue) while that still
reads, then white, then a dark shade. It writes into the
theme's own scope and lists the keys it wrote under `"$accentPicker"`, so
choosing Default removes exactly those; entries written by hand always win
(except `accent` itself). See
[settings.json → Accent colors](https://velairc.app/customize/settings-json#accent-colors).

## Choosing themes, day and night

Vela can stay on one theme, or switch between a day theme and a night theme:
with the system's Light and Dark Mode, at sunrise and sunset (each moved by an
offset), or at set times:

```jsonc
"appearance.theme": "Vela Night",        // with "switching": "fixed"
"appearance.switching": "sun",           // fixed, system, sun or times
"appearance.dayTheme": "Vela Day",
"appearance.nightTheme": "Vela Night",
"appearance.sunsetOffset": 60,           // minutes; night waits an hour past sunset
"appearance.increaseContrast": "system"  // high-contrast stand-ins: system, always, never
```

The defaults are **Vela Night**, all the time, with **Vela Day** and
**Vela Night** ready as the day and night themes. If a named theme can't be
found or fails to load, Vela falls back to Vela Night for a dark theme and
Vela Day for a light one. Sunrise and sunset are worked out on the device from
the time zone, the device's location, or a chosen place, which is kept on the
device and never synced (see
[Day and Night](https://velairc.app/customize/themes#day-and-night)).

## Importing VS Code themes

Settings → Appearance → **Import Theme…** (on a Mac, also **Theme → Import
Theme…**; on iPhone and iPad, under **Add Themes**, from the Files app)
accepts:

- a VS Code color theme file (`*-color-theme.json`, comments allowed), or
- a whole `.vsix` extension — every JSON color theme it contributes is imported,
  with names taken from the extension (including localized names), and `include`d
  base files followed.

Vela files are recognized and saved in Vela's own format (comments and
formatting aren't kept; copy the file into the Themes folder yourself to keep
them). Imports are written into your
Themes folder as ordinary Vela themes, so you can edit them afterwards; a name
that clashes with an existing theme gets an “(Imported)” suffix.

How the mapping works:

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

The **accent** is the first saturated, visible color among the activity bar
badge, the active activity bar border, the primary button and the focus
border. `type` comes from the file, the extension's `uiTheme`, or the editor
background's brightness. Terminal colors map to mIRC colors the way terminal
IRC clients do (bright white → 0, black → 1, blue → 2, green → 3, bright red → 4,
red → 5, magenta → 6, yellow → 7, bright yellow → 8, bright green → 9, cyan → 10,
bright cyan → 11, bright blue → 12, bright magenta → 13, bright black → 14,
white → 15). The nick palette uses the theme's colored ANSI entries, topped up
from its syntax colors when there aren't enough (or built entirely from syntax
colors when the theme has no terminal palette).

Imported text colors that would be hard to read in Vela (VS Code line numbers,
for instance, are often deliberately faint) are dropped so Vela derives a
readable value instead, and accent-colored text is lightened or darkened to
reach 4.5:1.

## Checking your theme

If you build Vela from source, `vela-theme-tool` helps when designing themes:

```sh
cd Packages/VelaKit
swift run vela-theme-tool check path/to/my-theme.json   # typos and contrast; exits 1 on failures
swift run vela-theme-tool check --verbose palenight     # every check, passing or not
swift run vela-theme-tool preview my-theme.json out.png # render a mock Vela window
swift run vela-theme-tool import some-color-theme.json  # VS Code → Vela JSON on stdout
swift run vela-theme-tool schema                        # regenerate schemas/vela-theme.schema.json
swift run vela-theme-tool tokens                        # regenerate the token table below
swift run vela-theme-tool changes v2.0                  # built-in colors moved past a subtle fix since v2.0
```

`check` measures every token that carries text against what it's drawn on
(a tab's name on the tab strip, the server row and the title bar; your nick
on your own messages; a form's error in Settings…), and the graphics that
carry meaning, with WCAG contrast ratios:

| What | Standard | `highContrast` theme |
| --- | --- | --- |
| Message text and other text people read | 4.5:1 | 7:1 |
| Secondary text, events, headers, badge counts | 3:1 | 4.5:1 |
| Timestamps, placeholders, away members, offline networks and muted tabs | 2.5:1 | 4.5:1 |
| Focus rings, the mention bar, selected-item indicators, status dots, the composer's icons | 3:1 | 3:1 |
| The message field's border | not checked | 3:1 |
| Nick colors | 3:1 | 7:1 |

Lines between panes, tabs and days, outlines of cards, pills and popovers,
the bars beside previews and quotes, hover and selection washes and
scrollbars aren't checked: they carry nothing you need to read or find.
Links are checked against the text around them by color instead (an OKLab
distance of at least 0.08): WCAG's 3:1 between a link and its text can't
be had with both readable on most backgrounds, and **Settings →
Accessibility** can underline links for anyone who needs more than color.
Every built-in theme passes all of it, apart from the few pairs kept as
their authors designed them, which `check` lists as warnings (⚠; see
[Contrast and Themes as Designed](#contrast-and-themes-as-designed)).
`check` also lists the file's [typos and skipped values](#typos-and-skipped-values):
⚠ for unknown keys and tokens, ✗ for a value it can't use (which counts as a
failure). Themes with `vibrancy` are measured as described under
[Translucency](#translucency).

## Contrast and Themes as Designed

Built-in themes look as their authors made them. Many people choose a
theme for how it looks, and some themes are simply not made for people with
low vision. So Vela fixes their contrast only where the fix doesn't change
the look:

- **Subtle fixes go in.** A color that falls a little short of a check is
  moved just enough to pass: by at most **0.035 in OKLab lightness**
  (3.5%), with its hue and chroma kept.
- **Bigger gaps stay as designed.** Where passing would take more, the
  color stays as the author made it, and the pair is listed in
  `ThemeAudit.asDesigned` (in
  [`ThemeAudit.swift`](../Packages/VelaKit/Sources/VelaTheme/ThemeAudit.swift))
  with the theme's id and a reason, such as "Dracula as designed: …".
  `vela-theme-tool check`, `BuiltInThemeTests` and the audit report it as a
  warning, not a failure, and fail an entry that's no longer needed. Today
  that's Dracula's offline networks on the tabs' network row and in the
  title bar's network group, which keep the sidebar's dim `#555E85`.
- **High-contrast themes always pass.** Vela Night High Contrast and Vela
  Day High Contrast exist for people who need contrast, so they can never be
  listed: the check and the tests fail if one is, and the audit ignores
  such an entry.
- **More contrast comes from a high-contrast theme,** never a recolored
  one. Vela's answer for someone who needs more is Increase Contrast, which
  by default puts a high-contrast theme in place of theirs and strengthens
  dimmed text and borders ([`appearance.increaseContrast`](https://velairc.app/reference/settings#appearance.increaseContrast)),
  or a theme's high-contrast partner. Vela doesn't bring up a notice about
  a theme's contrast: themes show as designed, as in VS Code. The theme
  editor reads the list to mark those pairs **as designed** in a theme
  started from a built-in one, while their colors are still the built-in's.

To spot a change that moves a built-in theme more than a subtle fix may,
compare the themes with the last release. `changes` takes a git ref or a
folder of theme files, and exits 1 when a color moved more than 0.035:

```sh
cd Packages/VelaKit
swift run vela-theme-tool changes v2.0             # colors that moved more than 0.035
swift run vela-theme-tool changes v2.0 --verbose   # every color that changed, and by how much
```

## Limits

- **System UI follows only light/dark.** The menu bar, context menus,
  sheets, alerts, file pickers, the font panel and the system color
  picker are drawn by macOS (or iOS and iPadOS). They follow the theme's
  `type`, not its colors.
- Standard system controls in Settings (switches, pop-up buttons, steppers)
  take the theme's `accent` where the system allows tinting, and otherwise
  look native.
- With `vibrancy` `"none"` (the default) every surface is exactly the color
  you set. With `"sidebar"` or `"window"`, the surfaces on a material are a
  tint over a blur of whatever is behind the window, so their final color
  depends on the desktop (see [Translucency](#translucency)).
- `chat.findMatchBackground` is reserved, for a VS Code theme's
  `editor.findMatchBackground`, and isn't drawn: Find in Conversation draws
  `chat.findHighlightBackground` and `chat.findCurrentMatchBackground`.
- Layout, fonts, sizes and spacing aren't part of themes; they're regular
  settings and presets.

## Built-in themes

| Theme | Type | File | Notes |
| --- | --- | --- | --- |
| Vela Night | dark | `vela-night.json` | **Default.** Vela original: Palenight's depth, turned partway to blue (hue 226°), with a cyan accent and periwinkle highlights. |
| Vela Day | light | `vela-day.json` | **Default day theme.** Vela original, Vela Night's light partner. |
| Vela Midnight | dark | `vela-midnight.json` | Vela original. Vela Night made deeper (70% of its lightness, a little more saturated), with green for your own name. |
| Vela Noon | light | `vela-noon.json` | Vela original. Vela Midnight's light partner. |
| Vela Twilight | dark | `vela-twilight.json` | Vela original. Dusky blue, with lavender for mentions and your own name. |
| Vela Dawn | light | `vela-dawn.json` | Vela original. Vela Twilight's light partner. |
| Vela Night High Contrast | dark | `vela-night-high-contrast.json` | Vela original. For low vision: 7:1 text and nick colors, borders on everything. |
| Vela Day High Contrast | light | `vela-day-high-contrast.json` | Vela original. For low vision: 7:1 text and nick colors, borders on everything. |
| Vela Graphite | dark | `vela-graphite.json` | Vela original. |
| Vela Paper | light | `vela-paper.json` | Vela original. |
| Vela Mist | light | `vela-mist.json` | Vela original. |
| Palenight | dark | `palenight.json` | Inspired by Material Theme Palenight. The default before 2.0. |
| Lighter | light | `lighter.json` | Inspired by Material Theme Lighter. The default light theme before 2.0. |
| Oceanic | dark | `oceanic.json` | Inspired by Material Theme Oceanic. |
| Darker | dark | `darker.json` | Inspired by Material Theme Darker. |
| Ocean | dark | `ocean.json` | Inspired by Material Theme Ocean. |
| Deepforest | dark | `deepforest.json` | Inspired by Material Theme Deepforest. |
| Volcano | dark | `volcano.json` | Inspired by Material Theme Volcano. |
| Sandy Beach | light | `sandy-beach.json` | Inspired by Material Theme Sandy Beach. |
| Dracula | dark | `dracula.json` | Port of Dracula for VS Code. |
| Nord | dark | `nord.json` | Port of Nord for VS Code. |
| Catppuccin Latte | light | `catppuccin-latte.json` | Port of Catppuccin for VS Code. |
| Catppuccin Mocha | dark | `catppuccin-mocha.json` | Port of Catppuccin for VS Code. |
| Tokyo Night | dark | `tokyo-night.json` | Port of Tokyo Night for VS Code. |
| One Dark | dark | `one-dark.json` | Port of One Dark Pro for VS Code. |
| Gruvbox Dark | dark | `gruvbox-dark.json` | Port of Gruvbox for VS Code. |
| Solarized Dark | dark | `solarized-dark.json` | Port of VS Code's Solarized Dark. |
| Solarized Light | light | `solarized-light.json` | Port of VS Code's Solarized Light. |
| Rosé Pine | dark | `rose-pine.json` | Port of Rosé Pine for VS Code. |

Sources, licenses and attributions are in [THEME-CREDITS.md](THEME-CREDITS.md).

## Token reference

Generated from the token registry by `vela-theme-tool tokens`; don't edit the
section between the markers by hand.

<!-- BEGIN TOKEN TABLE -->

### Window

Base colors most other tokens derive from.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `window.background` | Base background of the window. Most surfaces derive from it. | `#292D3E` | `#FAFAFA` |
| `window.foreground` | Base text color. Most text colors derive from it. | `#BFC7D5` | `#3E525C` |
| `window.border` | Outline just inside the edges of Vela's windows (the main window, Settings and the Theme Editor). | `pane.divider` | `pane.divider` |
| `pane.divider` | Dividers between the sidebar, conversation and member list. | `mix(window.background, #000000, 30%)` | `mix(window.background, window.foreground, 12%)` |

### Title Bar

The toolbar area above the conversation.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `titleBar.background` | Background of the title bar / toolbar above the conversation. | `chat.background` | `chat.background` |
| `titleBar.foreground` | Channel name and toolbar icons. | `chat.foreground` | `chat.foreground` |
| `titleBar.secondaryForeground` | Topic and other secondary title bar text. | `mix(titleBar.foreground, titleBar.background, 40%)` | `mix(titleBar.foreground, titleBar.background, 33%)` |
| `titleBar.border` | Line under the title bar. | `pane.divider` | `pane.divider` |
| `titleBar.topicBackground` | The topic floating over the messages with tabs in the title bar. Drawn at the opacity set in Settings, over a blur. | `titleBar.background` | `titleBar.background` |
| `titleBar.topicForeground` | The floating topic's text. | `titleBar.secondaryForeground` | `titleBar.secondaryForeground` |
| `titleBar.topicLink` | Links in the floating topic. | `chat.link` | `chat.link` |
| `titleBar.searchBackground` | The Search or Commands field in the title bar. | `input.background` | `input.background` |
| `titleBar.searchBorder` | Border of the Search or Commands field, and of its ⇧⌘F key. | `input.border` | `input.border` |
| `titleBar.searchForeground` | Text typed in the Search or Commands field. | `input.foreground` | `input.foreground` |
| `titleBar.searchPlaceholder` | The Search or Commands field's placeholder, magnifying glass and ⇧⌘F key. | `input.placeholder` | `input.placeholder` |

### Sidebar

The network and channel list.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `sidebar.background` | Sidebar background. Usually a slight tint of window.background. With vibrancy on, it tints the sidebar material. | `mix(window.background, #000000, 16%)` | `mix(window.background, window.foreground, 4.5%)` |
| `sidebar.foreground` | Names of channels and queries with no unread activity, and general sidebar text. | `mix(window.foreground, sidebar.background, 20%)` | `mix(window.foreground, sidebar.background, 15%)` |
| `sidebar.secondaryForeground` | Secondary sidebar text: server names, counts, parted channels. | `mix(sidebar.foreground, sidebar.background, 40%)` | `mix(sidebar.foreground, sidebar.background, 20%)` |
| `sidebar.headerForeground` | Section and network headers. | `mix(sidebar.foreground, sidebar.background, 30%)` | `mix(sidebar.foreground, sidebar.background, 22%)` |
| `sidebar.hoverBackground` | Row under the pointer. | `transparent(sidebar.foreground, 7.0%)` | `transparent(sidebar.foreground, 7.0%)` |
| `sidebar.activeBackground` | The selected channel or query. | `mix(sidebar.background, accent, 22%)` | `mix(sidebar.background, accent, 18%)` |
| `sidebar.activeForeground` | Text of the selected channel or query. | `sidebar.unreadForeground` | `sidebar.unreadForeground` |
| `sidebar.unreadForeground` | Names of channels and queries with unread messages. | `window.foreground` | `window.foreground` |
| `sidebar.highlightForeground` | Names of channels and queries with unread mentions of you. | `accentText` | `accentText` |
| `sidebar.badgeBackground` | Unread-count badge. | `mix(sidebar.background, sidebar.foreground, 20%)` | `mix(sidebar.background, sidebar.foreground, 20%)` |
| `sidebar.badgeForeground` | Text of the unread-count badge. | `sidebar.unreadForeground` | `sidebar.unreadForeground` |
| `sidebar.highlightBadgeBackground` | Badge counting unread mentions of you. | `accent` | `accent` |
| `sidebar.highlightBadgeForeground` | Text of the mention badge. | `accentForeground` | `accentForeground` |
| `sidebar.disconnectedForeground` | Networks and channels while disconnected. Dim, but keep at least 2.5:1 on sidebar.background and titleBar.background (tabs use it too). | `mix(sidebar.foreground, sidebar.background, 40%)` | `mix(sidebar.foreground, sidebar.background, 35%)` |
| `sidebar.border` | Edge between the sidebar and the conversation. | `pane.divider` | `pane.divider` |
| `sidebar.stepBackShadow` | Shadow the conversation casts on a sidebar that has stepped back under it to a strip, to make room for the member list: soft and light, as from just above the strip. Increase Contrast draws it half again as strong. | `transparent(#000000, 36%)` | `transparent(#0F1726, 14.0%)` |

### Rail

The collapsed, icon-only sidebar.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `rail.background` | Background of the collapsed sidebar. With vibrancy on, it tints the sidebar material. | `sidebar.background` | `sidebar.background` |
| `rail.foreground` | Icons and initials in the collapsed sidebar. | `sidebar.foreground` | `sidebar.foreground` |
| `rail.inactiveForeground` | Icons of disconnected or idle networks in the collapsed sidebar. | `sidebar.secondaryForeground` | `sidebar.secondaryForeground` |
| `rail.activeBackground` | Selected item in the collapsed sidebar. | `sidebar.activeBackground` | `sidebar.activeBackground` |
| `rail.activeIndicator` | Indicator bar next to the selected item. | `accent` | `accent` |
| `rail.badgeBackground` | Activity badge in the collapsed sidebar. | `sidebar.highlightBadgeBackground` | `sidebar.highlightBadgeBackground` |
| `rail.badgeForeground` | Text of the activity badge. | `sidebar.highlightBadgeForeground` | `sidebar.highlightBadgeForeground` |
| `rail.border` | Edge of the collapsed sidebar. | `sidebar.border` | `sidebar.border` |

### Tabs

Vivaldi-style tab stacks used when navigation is set to tabs.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `tab.barBackground` | Strip behind the tabs. | `sidebar.background` | `sidebar.background` |
| `tab.border` | Strip border and the outline of an attached tab. | `titleBar.border` | `titleBar.border` |
| `tab.foreground` | Text of read tabs. | `sidebar.foreground` | `sidebar.foreground` |
| `tab.unreadForeground` | Text of tabs with unread messages. | `sidebar.unreadForeground` | `sidebar.unreadForeground` |
| `tab.highlightForeground` | Text of tabs with mentions. | `sidebar.highlightForeground` | `sidebar.highlightForeground` |
| `tab.inactiveForeground` | Muted, parted or offline tabs. Dim, but keep at least 2.5:1 on tab.barBackground, tab.serverBackground, titleBar.background and tab.groupBackground. | `sidebar.disconnectedForeground` | `sidebar.disconnectedForeground` |
| `tab.hoverBackground` | Hovered tab. | `sidebar.hoverBackground` | `sidebar.hoverBackground` |
| `tab.activeBackground` | Selected tab that opens into the conversation. | `chat.background` | `chat.background` |
| `tab.activeForeground` | Text of the selected attached tab. | `chat.foreground` | `chat.foreground` |
| `tab.activeIndicator` | Accent line on the selected tab. | `accent` | `accent` |
| `tab.pillBackground` | Selected floating tab (title bar and pill shapes). | `sidebar.activeBackground` | `sidebar.activeBackground` |
| `tab.pillForeground` | Text of a selected floating tab. | `sidebar.activeForeground` | `sidebar.activeForeground` |
| `tab.separator` | Rule between tabs. | `pane.divider` | `pane.divider` |
| `tab.serverBackground` | Background of the server (network) row. | `rail.background` | `rail.background` |
| `tab.serverActiveBackground` | Selected network in the server row. | `rail.activeBackground` | `rail.activeBackground` |
| `tab.groupBackground` | Segmented network group in the title bar. | `transparent(sidebar.foreground, 7.0%)` | `transparent(sidebar.foreground, 7.0%)` |

### Chat

The conversation view.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `chat.background` | Conversation background. | `window.background` | `window.background` |
| `chat.foreground` | Message text. Keep at least 4.5:1 contrast with chat.background. | `window.foreground` | `window.foreground` |
| `chat.secondaryForeground` | Secondary conversation text such as hostnames and metadata. | `mix(chat.foreground, chat.background, 35%)` | `mix(chat.foreground, chat.background, 35%)` |
| `chat.timestamp` | Message timestamps. | `mix(chat.foreground, chat.background, 45%)` | `mix(chat.foreground, chat.background, 45%)` |
| `chat.link` | Links in messages. | `accentText` | `accentText` |
| `chat.selfNick` | Your own nickname on your messages. | `accentText` | `accentText` |
| `chat.selfMessageBackground` | Background behind your own messages. | `chat.background` | `chat.background` |
| `chat.highlightBackground` | Background of messages that mention you. | `mix(chat.background, chat.highlightBorder, 12%)` | `mix(chat.background, chat.highlightBorder, 10%)` |
| `chat.highlightBorder` | Bar along the edge of messages that mention you. | `chat.mention` | `chat.mention` |
| `chat.mention` | Your nickname where it's mentioned in message text. Like your nickname on your own messages, unless a theme sets it. | `chat.selfNick` | `chat.selfNick` |
| `chat.notice` | NOTICE messages. | `mix(chat.foreground, status.warning, 55.0%)` | `mix(chat.foreground, status.warning, 55.0%)` |
| `chat.action` | /me action messages. | `mix(chat.foreground, accentText, 35%)` | `mix(chat.foreground, accentText, 35%)` |
| `chat.event` | Membership and state events (joins, parts, modes…) unless a more specific token is set. | `chat.secondaryForeground` | `chat.secondaryForeground` |
| `chat.event.join` | Join events. | `mix(chat.event, status.success, 40%)` | `mix(chat.event, status.success, 40%)` |
| `chat.event.part` | Part events. | `mix(chat.event, status.error, 35%)` | `mix(chat.event, status.error, 35%)` |
| `chat.event.quit` | Quit events. | `chat.event.part` | `chat.event.part` |
| `chat.event.nick` | Nickname changes. | `chat.event` | `chat.event` |
| `chat.event.mode` | Mode changes. | `chat.event` | `chat.event` |
| `chat.event.topic` | Topic changes. | `chat.event` | `chat.event` |
| `chat.error` | Errors shown in the conversation. | `status.error` | `status.error` |
| `chat.serverMessage` | Server messages: MOTD, numerics, connection progress. | `chat.secondaryForeground` | `chat.secondaryForeground` |
| `chat.dayDivider` | Line separating days. | `mix(chat.background, chat.foreground, 12%)` | `mix(chat.background, chat.foreground, 12%)` |
| `chat.dayDividerForeground` | Date label on the day divider. | `chat.secondaryForeground` | `chat.secondaryForeground` |
| `chat.unreadMarker` | Line and label marking the first unread message. | `accent` | `accent` |
| `chat.hoverBackground` | Message under the pointer. Usually translucent. | `transparent(chat.foreground, 4%)` | `transparent(chat.foreground, 4%)` |
| `chat.selectionBackground` | Selected text and selected messages. Usually translucent. | `transparent(accent, 30%)` | `transparent(accent, 25%)` |
| `chat.findMatchBackground` | Reserved, from VS Code's editor.findMatchBackground: not drawn. Finding in the conversation draws chat.findHighlightBackground and chat.findCurrentMatchBackground. | `transparent(status.warning, 35%)` | `transparent(status.warning, 35%)` |
| `chat.findHighlightBackground` | Behind each match while finding in the conversation (⌘F). Usually translucent; message text on it keeps 4.5:1. | `transparent(accent, 25%)` | `transparent(accent, 20%)` |
| `chat.findCurrentMatchBackground` | Behind the match Find Next and Find Previous are on. Its text is bold too, so it's told by more than its color. | `accent` | `accent` |
| `chat.findCurrentMatchForeground` | Text of the match Find Next and Find Previous are on. | `accentForeground` | `accentForeground` |
| `chat.findBarBackground` | The find bar under the title bar (⌘F, on the Mac). | `titleBar.background` | `titleBar.background` |
| `chat.findBarBorder` | Line under the find bar. | `titleBar.border` | `titleBar.border` |
| `chat.codeBackground` | Background of inline code and preformatted text. | `mix(chat.background, chat.foreground, 7.0%)` | `mix(chat.background, chat.foreground, 5%)` |
| `chat.codeForeground` | Inline code and preformatted text. | `chat.foreground` | `chat.foreground` |

### Input

The message composer.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `input.containerBackground` | The bar around the message field. | `chat.background` | `chat.background` |
| `input.background` | The message field. | `mix(input.containerBackground, chat.foreground, 6%)` | `mix(input.containerBackground, #FFFFFF, 70%)` |
| `input.foreground` | Text typed in the message field. | `chat.foreground` | `chat.foreground` |
| `input.placeholder` | Placeholder text in the empty message field. | `mix(input.foreground, input.background, 50%)` | `mix(input.foreground, input.background, 42%)` |
| `input.border` | Border of the message field (with the Subtle border style, also while it has focus). | `mix(input.background, input.foreground, 12%)` | `mix(input.background, input.foreground, 15%)` |
| `input.focusBorder` | Border of the message field while it has focus, with the Accent when typing border style. | `focusBorder` | `focusBorder` |
| `input.iconForeground` | Buttons and icons inside the composer. | `mix(input.foreground, input.background, 35%)` | `mix(input.foreground, input.background, 35%)` |

### Member List

The channel member list.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `memberList.background` | Member list background. | `sidebar.background` | `sidebar.background` |
| `memberList.foreground` | Member nicknames (when nick colors are off). | `sidebar.foreground` | `sidebar.foreground` |
| `memberList.headerForeground` | Group headers such as “Operators” and member counts. | `sidebar.headerForeground` | `sidebar.headerForeground` |
| `memberList.prefixForeground` | Mode prefixes (~ & @ % +) before nicknames. | `memberList.headerForeground` | `memberList.headerForeground` |
| `memberList.awayForeground` | Members who are away. | `mix(memberList.foreground, memberList.background, 45%)` | `mix(memberList.foreground, memberList.background, 36%)` |
| `memberList.hoverBackground` | Row under the pointer. | `sidebar.hoverBackground` | `sidebar.hoverBackground` |
| `memberList.border` | Edge between the member list and the conversation. | `pane.divider` | `pane.divider` |

### Embeds

Link previews and inline media cards.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `embed.background` | Link preview card background. | `mix(chat.background, chat.foreground, 4%)` | `mix(chat.background, chat.foreground, 3%)` |
| `embed.border` | Link preview card border. | `mix(chat.background, chat.foreground, 12%)` | `mix(chat.background, chat.foreground, 12%)` |
| `embed.accent` | Bar along the edge of a link preview. | `accent` | `accent` |
| `embed.title` | Link preview title. | `chat.link` | `chat.link` |
| `embed.description` | Link preview description. | `mix(chat.foreground, embed.background, 15%)` | `mix(chat.foreground, embed.background, 15%)` |
| `embed.siteName` | Site name above the link preview title. | `chat.secondaryForeground` | `chat.secondaryForeground` |
| `embed.placeholderBackground` | Placeholder shown while an image or video loads. | `mix(embed.background, chat.foreground, 6%)` | `mix(embed.background, chat.foreground, 6%)` |

### Reactions, Replies & Typing

IRCv3 message reactions, reply quotes and typing indicators.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `reaction.background` | Reaction pill. | `mix(chat.background, chat.foreground, 6%)` | `mix(chat.background, chat.foreground, 6%)` |
| `reaction.foreground` | Reaction count. | `chat.foreground` | `chat.foreground` |
| `reaction.border` | Reaction pill border. | `mix(chat.background, chat.foreground, 12%)` | `mix(chat.background, chat.foreground, 12%)` |
| `reaction.selfBackground` | Reaction pill you've added. | `mix(chat.background, accent, 18%)` | `mix(chat.background, accent, 14.0%)` |
| `reaction.selfBorder` | Border of a reaction pill you've added. | `mix(chat.background, accent, 60%)` | `mix(chat.background, accent, 60%)` |
| `reply.quoteBar` | Bar beside the quoted message a reply refers to. | `mix(chat.background, chat.foreground, 25%)` | `mix(chat.background, chat.foreground, 25%)` |
| `reply.foreground` | Quoted message text in a reply. | `chat.secondaryForeground` | `chat.secondaryForeground` |
| `reply.background` | Background of the quoted message in a reply. | `transparent(chat.background, 0%)` | `transparent(chat.background, 0%)` |
| `typing.foreground` | “… is typing” indicator. | `chat.secondaryForeground` | `chat.secondaryForeground` |

### Controls

Accent, buttons, scrollbars and popovers.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `accent` | The theme's accent: selection, badges, buttons, focus rings. | `#C792EA` | `#2A7F85` |
| `accentText` | The accent when used as text or thin lines on chat.background (links, your nick, mentions). Set it when accent is too light or dark to read. | `accent` | `mix(accent, #000000, 36%)` |
| `accentForeground` | Text and icons drawn on accent-colored fills. | `contrast(accent)` | `contrast(accent)` |
| `focusBorder` | Focus ring of focused controls. | `accent` | `accent` |
| `button.background` | Primary button. | `accent` | `accent` |
| `button.foreground` | Primary button text. | `accentForeground` | `accentForeground` |
| `button.hoverBackground` | Primary button (such as Save or Add Network…) under the pointer. | `mix(button.background, #FFFFFF, 12%)` | `mix(button.background, #000000, 10%)` |
| `button.secondaryBackground` | Secondary button. | `mix(window.background, window.foreground, 12%)` | `mix(window.background, window.foreground, 8%)` |
| `button.secondaryForeground` | Secondary button text. | `window.foreground` | `window.foreground` |
| `scrollbar.thumb` | Scroll bar thumb in the conversation, member list and sidebar. | `transparent(window.foreground, 20%)` | `transparent(window.foreground, 20%)` |
| `scrollbar.thumbHover` | Scroll bar thumb under the pointer or being dragged. | `transparent(window.foreground, 35%)` | `transparent(window.foreground, 35%)` |
| `popover.background` | Popovers, autocomplete lists and tooltips drawn by Vela. | `mix(window.background, #FFFFFF, 5%)` | `mix(window.background, #FFFFFF, 80%)` |
| `popover.foreground` | Text in popovers. | `window.foreground` | `window.foreground` |
| `popover.border` | Popover border. | `mix(popover.background, popover.foreground, 12%)` | `mix(popover.background, popover.foreground, 12%)` |
| `activity.badgeBackground` | Badge on the Activity bell counting unread mentions, highlight words and replies. | `sidebar.highlightBadgeBackground` | `sidebar.highlightBadgeBackground` |
| `activity.badgeForeground` | Text of the Activity bell's badge. | `sidebar.highlightBadgeForeground` | `sidebar.highlightBadgeForeground` |

### Status

Semantic colors for connection state and feedback.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `status.success` | Connected state and success messages. | `#C3E88D` | `#3D7D1E` |
| `status.warning` | Connecting/away state and warnings. | `#FFCB6B` | `#A86400` |
| `status.error` | Disconnected state and errors. | `#FF6B81` | `#D32F2F` |

### Settings Window

The Settings window.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `settings.background` | Settings window content background. | `window.background` | `window.background` |
| `settings.sidebarBackground` | Settings window sidebar. | `sidebar.background` | `sidebar.background` |
| `settings.foreground` | Settings labels and text. | `window.foreground` | `window.foreground` |
| `settings.secondaryForeground` | Settings help text and captions. | `mix(settings.foreground, settings.background, 40%)` | `mix(settings.foreground, settings.background, 33%)` |
| `settings.border` | Settings section separators. | `pane.divider` | `pane.divider` |
| `settings.controlBackground` | Text fields and grouped rows in Settings. | `input.background` | `input.background` |

### What's New

The headline clips at the top of a release's notes in What's New.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `whatsNew.bandBackground` | The band the headlines sit in, from edge to edge, tinted with the accent. | `mix(settings.background, accent, 7.0%)` | `mix(settings.background, accent, 5%)` |
| `whatsNew.border` | The rules above and below the headlines' band. | `mix(settings.background, settings.foreground, 14.0%)` | `mix(settings.background, settings.foreground, 12%)` |
| `whatsNew.title` | A headline's title. | `settings.foreground` | `settings.foreground` |
| `whatsNew.text` | The line under a headline's title. | `settings.foreground` | `settings.foreground` |
| `whatsNew.mediaBorder` | The outline around a clip, so the Vela in it stands apart from Vela around it. | `mix(settings.background, settings.foreground, 22%)` | `mix(settings.background, settings.foreground, 16%)` |

### Tiles

Several conversations side by side in one window.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `tile.gap` | Between tiles when there's space between them, and around them. | `mix(chat.background, #000000, 18%)` | `mix(chat.background, window.foreground, 7.0%)` |

### Welcome Scene

Holiday touches on the welcome scene's picture, the valley behind Pick a Conversation and Find Your People.

| Token | Description | Dark default | Light default |
| --- | --- | --- | --- |
| `welcome.snow` | Snowflakes falling on the welcome scene in December, and the snow settled on its hills. | `mix(#FFFFFF, accent, 6%)` | `#FFFFFF` |
| `welcome.snowShade` | The soft edge of each snowflake: a glow at night, a cool shade by day, so flakes show against a pale sky. | `mix(welcome.snow, accent, 30%)` | `mix(chat.secondaryForeground, accent, 25%)` |

### Nick Colors

`nickColors` is an array of colors. Each nickname gets the entry its name hashes to (case-insensitively, RFC 1459 case mapping), so a nick has the same color in every channel, across launches and on every device with the same theme. With `chat.nickColorSource` set to `themeAndShades`, two people in a channel whose names land on the same entry are told apart: the one later in alphabetical order gets a lighter or darker shade of it, at most 24° of hue away, readable and clearly unlike every entry, your own nick's color and the other shades. Entries that would read as plain text (close to `chat.foreground`) or fall under 3:1 against `chat.background` aren't used. When the theme loads, entries that look alike (an OKLab distance under 0.11) are moved a little apart, by an OKLab distance of at most 0.06 and at most 25° of hue, losing at most a third of their chroma, staying at 3:1 and clear of the text; entries that look like no other are used as written. Entries that look like `chat.selfNick` are kept for your own nick, unless a small change makes one clearly different from it and from the rest.

- Dark default: `#F07178` `#F78C6C` `#FFCB6B` `#C3E88D` `#7FDBCA` `#89DDFF` `#82AAFF` `#B4A5FF` `#C792EA` `#FF9CAC` `#E6B07E` `#A8D8A0`
- Light default: `#C62828` `#BF4A12` `#8C6200` `#4E7A12` `#1B7D4F` `#00727C` `#1565C0` `#3949AB` `#6A3FB5` `#9C27B0` `#AD1457` `#7D5A3C`

### IRC Colors

`ircColors` maps mIRC color indexes to colors. 0–15 default to mIRC's classic values; 16–98 to the standard extended palette.

| Index | Name | Default |
| --- | --- | --- |
| 0 | White | `#FFFFFF` |
| 1 | Black | `#000000` |
| 2 | Blue | `#00007F` |
| 3 | Green | `#009300` |
| 4 | Red | `#FF0000` |
| 5 | Brown | `#7F0000` |
| 6 | Magenta | `#9C009C` |
| 7 | Orange | `#FC7F00` |
| 8 | Yellow | `#FFFF00` |
| 9 | Light Green | `#00FC00` |
| 10 | Cyan | `#009393` |
| 11 | Light Cyan | `#00FFFF` |
| 12 | Light Blue | `#0000FC` |
| 13 | Pink | `#FF00FF` |
| 14 | Grey | `#7F7F7F` |
| 15 | Light Grey | `#D2D2D2` |
| 16–98 | Extended palette | see [modern.ircdocs.horse](https://modern.ircdocs.horse/formatting.html#colors-16-98) |

<!-- END TOKEN TABLE -->
