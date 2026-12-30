---
title: Messages & Layouts
description: Vela's message layouts (Classic, Modern, Columns and Custom formats), fonts and spacing, timestamps, join/part display, nick colors, mIRC formatting, hidden messages, unread messages and scrollback.
covers: [history-and-logs, window-sizes]
---

# Messages & Layouts

Vela can lay out a conversation four ways. Switch with the **Layout** cards at the top of **Settings → Messages**, or pick a [message style](/guide/presets#message-style) in **Settings → Presets**, <Device mac>**View → Message Style**</Device><Device ipad>the menu bar's **View → Message Style**</Device> or [Search or Commands](/guide/command-palette#run-a-command) (type `>message style`). The change applies instantly.

A message style also sets the monospaced font: **Classic IRC** turns it on, **Modern**, **Columns** and **Custom** turn it off. The cards in **Settings → Messages** change only the layout. In settings.json it's [`chat.layout`](/reference/settings#chat.layout): `"classic"`, `"grouped"` (Modern, the default), `"columns"` or `"custom"`.

Your layout shows at every size of window, but for Columns: in a narrow window or tile, where its columns would squeeze the messages, Vela shows Modern in its place. **By Window Size**, under the **Layout** cards, chooses a layout for each size, and for short windows a density, and its first row, **Fit layouts to the window**, turned off, keeps your layout at every size. See [Window Sizes](/guide/window-sizes).

## Classic

<Screenshot src="/screenshots/layout-classic.webp" alt="The Classic layout: each message on one line, with the time and the nick in angle brackets before the text" />

One line per message, `[12:01] <nick> text`, like [Textual](https://www.textualapp.com) or [irssi](https://irssi.org). Long messages wrap and hang under the text, clear of the timestamp column. Actions read `* nick waves`.

Pair it with **Use a monospace font** (below) for a terminal feel; the **Classic IRC** [message style](/guide/presets#message-style) does exactly that.

## Modern {#modern-grouped}

<Screenshot src="/screenshots/preset-modern.webp" alt="The Modern layout: a name and time header over consecutive messages from the same person" />

Like [Slack](https://slack.com) or [Discord](https://discord.com): consecutive messages from one person share a single header with their name and the time. Hover a follow-up message to see its time: at the right edge, or in the margin with the time on the **Left** or avatars on. You can [move the time](#timestamp-position) too.

::: device touch
With no pointer to hover, follow-up messages show no time, and on iPhone they keep no room for one, so messages use the whole width of the screen. To see when one was sent, touch and hold it and choose **Select Text**: the time is at the top, under the sender's name. With a trackpad or mouse, iPad shows it on hover.
:::

Messages are grouped when they arrive within **5 minutes** of each other (**Group messages within** in Settings, `chat.groupingInterval` in settings.json), with no space between them unless you set [**Grouped message spacing**](#text-and-spacing). Turn on **Avatars** to show initials next to each group; they're off by default.

## Columns {#compact-columns}

<Screenshot src="/screenshots/layout-columns.webp" alt="The Columns layout: time, a right-aligned nick column and the message text in aligned columns" />

Like [WeeChat](https://weechat.org): time, a right-aligned nick, then the text, in tidy columns divided by a thin rule. Adjust the **Name column width** to fit the nicks you see most: it's the widest the name column gets ([`chat.columnsNickWidth`](/reference/settings#chat.columnsNickWidth)).

### Small Screens and Narrow Windows

Out of the box, where the messages would get less than 25 em of room, in a Narrow window or tile and a Medium one too tight for the columns, Vela shows Modern in place of Columns, with a card that offers **Keep Columns** ([Window Sizes](/guide/window-sizes#the-card)). With Columns chosen for that size, in **Settings → Messages → By Window Size** or with **Keep Columns**, Columns stays and makes room for the messages instead, and so it does at every size with **Fit layouts to the window** off ([Keep Your Layout at Every Size](/guide/window-sizes#turn-it-off)).

When the messages would get less than 25 em of room (25 times the chat text size: 400 points with 16-point text), Columns makes room for them, a step at a time. Each step comes only if the messages still need room after the one before:

1. The name column gives up its empty room, down to 9 characters. Longer nicks end in "…".
2. The time drops its seconds, then its AM or PM: `9:37:12 PM` becomes `9:37 PM`, then `9:37`. The clock never switches between 12 and 24 hours. A [custom format](#timestamps) loses only its seconds and its AM or PM, and only when what's left still has the hour and the minutes; otherwise it stays as you wrote it.
3. The space after the time and on either side of the rule gets narrower.
4. The name column goes down to 6 characters, its shortest: `oskar_away` shows as "oskar…".
5. If the messages would still get less than 15 em, the time leaves its column, on the left or at the right edge, and goes under the name, small. An event's time goes under its symbol.
6. If they'd still get less than 8 em, the columns stack: the name and the time go on a line above each message, which then gets the whole width. That's what you see on a small iPhone at the largest text sizes.

<Device mac>On the Mac, that's in a narrow window or tile, or with big chat text.</Device><Device touch>On iPhone held upright, with Columns chosen for Narrow windows, Columns makes some room at every text size: on a 375-point iPhone (12 mini, 13 mini, SE) at the standard size, the time is under the name. On iPad, it's in a narrow window or tile, or at the larger text sizes.</Device> As the conversation gets wider again, each step goes back. Changing the window's size moves the name column a character at a time, without animation.

With the time on the **Right**, it gets shorter in its column at the right edge the same way, and on the smallest screens it goes under the name too, as a time on the left does. On the **Top** or **Bottom** it keeps its line and its whole format. Only the drawing changes: VoiceOver reads the whole nick and the whole time, a nick cut short still opens [the person's menu](/guide/user-menu), and copying a message or selecting its text works as before.

## Custom

<Screenshot src="/screenshots/layout-custom.webp" alt="The Custom layout in its Name Above format: each message has the nick in angle brackets and the time in square brackets on a line of its own, with the message on the line below" />

Custom draws each message in a format: one of Vela's, or one you write. Choose **Custom** among the **Layout** cards, then a **Format** under them:

| Format | How a message reads |
| --- | --- |
| **Name Above** (the default) | `<alice> [9:41]` on a line of its own, the message on the line below |
| **Instant Message** | `(9:41) alice: message`, the nick in bold |
| **Time After the Text** | `<alice> message`, then the time, small, after the last word |
| **Log File** | `[2026-12-20 09:41:07] <alice> message`, with the date on every message, for reading back through days of history |
| **Write Your Own…** | Your own format, in the [format editor](#write-your-own) |

<DeviceVideo name="custom-formats" devices="mac" alt="Custom formats on the Mac: in Settings → Messages, Custom is chosen and the preview shows its Name Above format, then Instant Message and Time After the Text from the Format menu. Write Your Own… opens the format editor, where a format of the time in brackets, the nick in angle brackets and the message is typed, the line under the field saying what's missing until it's whole. Done shows it in the pane's preview, and Modern is chosen again" />

Actions read `* alice waves` and notices `-NickServ- message`, in the same format. Each format draws the time in your [timestamp](#timestamps) settings (Log File has a date pattern of its own), and leaves it out, with its brackets, when **Show timestamps** is off. Messages are never grouped: each has its own nick and time, and with **Avatars** on, its own avatar. Joins, parts and other events stay one compact line, with their time after the text.

What people send is never part of a format: their message and their nick show as they sent them, with [mIRC formatting](#colors-and-formatting), links, mentions, [inline media](/guide/inline-media), [replies](/guide/reactions-replies-typing) and [translations](/guide/apple-intelligence#translate-messages) as in the other layouts. A mention of you is highlighted, the nick opens the [person's menu](/guide/user-menu), selecting text and the message's menu work as everywhere else, and VoiceOver reads each message as it reads them in Modern, with a sender's [status and account](#template-syntax) when the format shows them.

In settings.json, the format is [`chat.customFormat`](/reference/settings#chat.customFormat): `"nameAbove"`, `"instantMessage"`, `"timeAfter"`, `"logFile"` or `"custom"`. **Custom** is a [message style](/guide/presets#message-style) in **Settings → Presets** too, and on **Choose a Layout** in [Set Up Vela and Customize Appearance](/guide/first-launch#make-it-yours).

### Write Your Own

<Screenshot src="/screenshots/message-format-editor.webp" alt="The Message Format editor: Message, Action and Notice above the template field, buttons that insert each field and style, a Color menu, and a preview of a message, an action, a notice, a mention and a long nick in the format" />

Choose **Write Your Own…** in the **Format** menu and the format editor opens. The first time, its templates are the format you were using, to change as you like. **Edit…** beside the menu opens it again later. It has:

- **Message**, **Action** and **Notice**, to pick which template you're writing. Leave **Action** or **Notice** empty and they use the message's template.
- the template's field, with buttons that insert each field and style where the cursor is (or around what you've selected): **Bold** (<kbd>⌘B</kbd>), **Italic** (<kbd>⌘I</kbd>), **Code**, **Underline** (<kbd>⌘U</kbd>), **Small**, **Line Break** (<kbd>⇧⌘Return</kbd>) and a **Color** menu. <Device touch>On iPhone and iPad the buttons sit above the keyboard.</Device>
- a line under the field that says, in words, what's wrong with a template, such as "Add {text}, where the message goes." VoiceOver says it once you stop typing.
- **Nick width**, under the field: the template's [nick width](#nick-width), **Off** or 1 to 40 characters, with a stepper that writes it in the template for you.
- a **Preview** of a message, an action, a notice, a mention of you and a long nick with a message that wraps, in your theme, font and timestamp settings.
- **Reset to**, which puts one of Vela's formats back in all three templates.

Your templates are saved as you type, in [`chat.messageTemplate`](/reference/settings#chat.messageTemplate), [`chat.actionTemplate`](/reference/settings#chat.actionTemplate) and [`chat.noticeTemplate`](/reference/settings#chat.noticeTemplate). A template with a problem draws Name Above until it's fixed, and **Settings → Messages** says which one has a problem, as the [settings editor's JSON view](/customize/settings-editor#json-view) does.

### Template Syntax

A template is text with **fields** in braces, and a little Markdown and HTML to style it. Name Above's message template is `<{nick}> [{time}]<br>{text}`.

| Field | What it shows |
| --- | --- |
| `{nick}` | Who sent it, in their [nick color](#colors-and-formatting) |
| `{nick:10}` | Who sent it, in a column 10 characters wide, from 1 to 40, so the messages after it line up: see [Nick Width](#nick-width) |
| `{mode}` | Their status in the channel when they wrote, the highest they had, as the network writes it: `@` for an operator, `+` for voiced and the like, in their nick color. It's empty for someone who had none, and in private conversations. Each message keeps the status it came with, as in irssi, WeeChat and HexChat, so it stays when their status changes or they leave. A few show their status now, from the member list, or nothing for someone who has left: messages a bouncer fetched or replayed, messages saved before Vela 2.6, and any that came as you joined, before the member list. |
| `{account}` | The account they're logged in to, from the message itself (with the IRCv3 `account-tag`) or what Vela knows of them: the server's `account-notify` and `extended-join`, your own account, and in a private conversation a channel you share. It's empty when no one knows. |
| `{time}` | When, as your **Clock**, **Show seconds** and **Custom format** settings write it |
| `{time:HH:mm:ss}` | When, in a [Unicode date pattern](https://www.unicode.org/reports/tr35/tr35-dates.html#Date_Field_Symbol_Table) of its own, such as `{time:yyyy-MM-dd HH:mm}` |
| `{text}` | The message. Every template has it exactly once. |

- **Markdown:** `**bold**` (or `__bold__`), `*italic*` (or `_italic_`) and `` `code` ``, in the monospace font. A `*` or `_` that isn't closed is just a character, so `* {nick} {text}` starts with a star.
- **HTML:** `<br>` starts a new line, and `<b>`, `<i>`, `<u>` (underline) and `<small>` style what's between them. `<span class="nick">…</span>` colors what's in it with one of your theme's colors: `foreground`, `secondary`, `timestamp`, `nick` (the sender's), `accent`, `link`, `highlight`, `action`, `notice` or `event`.
- **Everything else is text,** so `<{nick}>` is the nick in angle brackets. There are no other tags, colors or CSS, so a format follows every theme, and Increase Contrast. A backslash makes a character text: `\*`, `\{`, `\<`.
- **Fields are lowercase,** and styling around `{text}` is left out: a message keeps its own formatting.
- **An empty field takes its brackets with it.** With no account, `<{mode}{nick}> ({account}) {text}` reads `<alice> hello`, and with **Show timestamps** off, `[{time}]` goes too.
- **VoiceOver says a status in words,** after the name ("alice, operator, hello"), rather than reading `@` as "at", as the member list does. An account comes last, before the time: "logged in as alice".

#### Nick Width {#nick-width}

Write a width after the nick, such as `<{nick:10}> {text}`, and the nick gets a column that many characters wide, so every message's text starts in the same place, as in irssi and WeeChat. It's how to line messages up on a small iPhone, such as an iPhone 12 mini or SE.

The easy way is **Nick width**, under the template's field: its stepper writes the width in the template for you. Up from **Off** starts at 10 characters and goes one at a time to 40, and down from 1 turns it off, back to `{nick}`. It changes the template you're on (**Message**, **Action** or **Notice**) and nothing else in it, and **Undo** takes a step back. VoiceOver reads it as one control, "Nick width, 10 characters": <Device mac>press <kbd>VO</kbd>-<kbd>↑</kbd> or <kbd>VO</kbd>-<kbd>↓</kbd></Device><Device touch>swipe up or down on it</Device> to change it. In a template with no `{nick}` it's dimmed, and VoiceOver says to add one.

<DeviceVideo name="nick-width" devices="mac" alt="Nick width on the Mac: in Settings → Messages, Custom is chosen with a format of one's own, the time in brackets and the nick in angle brackets, and in the preview each message starts wherever its nick ends. Edit… opens the format editor, and Nick width's stepper goes up from Off to 10 characters: the nicks move into a column at its right edge, every message starts in the same place, and a_rather_long_nickname ends in “…”. Three more steps widen the column to 13 characters, and Done shows the format in the pane's preview" />

- **The nick sits at the column's right edge,** next to the text, with what's touching it: `<{mode}{nick:10}>` keeps its brackets and status around the nick, as `<@alice>`. A nick too long for the column ends in "…", as in `<a_rather…>`.
- **What comes before it on its line lines up too.** `[{time}] <{nick:10}> {text}` gives the time the room of its widest, so `[9:41]` and `[10:41]` put their nicks in the same place.
- **A long message wraps under where its text starts,** not under the nick.
- **A character is the width of a "0" in the chat font,** so the column grows with **Size**<Device touch> and your text size in the Settings app</Device>. Where it would leave too little room for the text, as at the largest text sizes on an iPhone, the nick goes on a line of its own, with the text under it.
- **One `{nick}` in a template can have a width,** on the line with `{text}`, before it. The **Action** and **Notice** templates can each have one of their own. **Nick width** sets the first `{nick}`, or the one that already has a width. The line under the field says when a width can't work, such as "Give {nick:} a width from 1 to 40, such as {nick:10}."
- **The nick is cut only on the screen.** VoiceOver reads the whole nick, and it opens the [person's menu](/guide/user-menu), and **Copy Nick** in the message's menu copies all of it. As in Columns, selecting a message's text selects the message, not the nick.

## Text and Spacing

In **Settings → Messages**:

- **Font** is the system font by default; choose any font installed on your <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device>.
- **Use a monospace font** renders all chat text in the monospace font, like irssi or WeeChat. **Monospace font** (SF Mono by default) is also used for code and for the Columns layout's fixed-width parts.
- **Size** sets the font size, from 9 to 28 points (13 by default). <Device mac>**View → Bigger** (<kbd>⌘+</kbd>), **Smaller** (<kbd>⌘−</kbd>) and **Actual Size** (<kbd>⌘0</kbd>) change it from anywhere.</Device><Device touch>With a keyboard, <kbd>⌘+</kbd>, <kbd>⌘−</kbd> and <kbd>⌘0</kbd> change it from anywhere. iPhone and iPad draw text a little bigger than the number (16 points for 13), and it grows and shrinks with your text size in the Settings app.</Device>

The **Spacing** section sets the three spaces in a conversation, the same in every layout:

- **Line spacing** is the extra space between the lines of one message when it wraps: 0 to 10 points, 3 by default.
- **Message spacing** is the space above a message from someone else, or from the same person after a pause: 0 to 24 points, 10 by default.
- **Grouped message spacing** is the space between the messages one person sends close together: 0 to 12 points. At 0, the default, a group reads as one message.
- **Group messages within** sets how close together that is: 5 minutes by default.

A mention's highlight, the hover color and a selection cover the message itself, evenly above and below it, and not the space around it. The preview at the top of **Settings → Messages** is spaced just like the conversation. In settings.json they're [`chat.lineSpacing`](/reference/settings#chat.lineSpacing), [`chat.messageSpacing`](/reference/settings#chat.messageSpacing), [`chat.groupedMessageSpacing`](/reference/settings#chat.groupedMessageSpacing) and [`chat.groupingInterval`](/reference/settings#chat.groupingInterval). The [density](/guide/presets#density) in **Settings → Presets**<Device mac> (or **View → Density**)</Device> sets line and message spacing at once: **Compact** (2 and 4 points), **Standard** (3 and 10) or **Comfortable** (6 and 18). It never changes the font size or the grouped message spacing. In a short window or tile, such as an iPhone held sideways, Comfortable shows as Standard; spacing you set yourself here stays as it is. To choose the density there, use **Density in Short Windows**, under **By Window Size**, below the **Layout** cards at the top of **Settings → Messages** ([Choose for Each Size](/guide/window-sizes#by-window-size)). In settings.json it's [`chat.densityBySize.short`](/reference/settings#chat.densityBySize.short).

## Timestamps

<Screenshot src="/screenshots/settings-timestamps.webp" alt="Settings → Messages → Timestamps: Show timestamps, Position (Left, Right, Top or Bottom) for the current layout, Other layouts, Clock, Show seconds and Custom format, then the first rows of Conversation" />

Turn timestamps on or off, move them (see [Timestamp position](#timestamp-position)), and choose how they read:

- **Clock**: **System** (the default) follows the <Device mac>**24-hour time** setting in System Settings → General → Date & Time</Device><Device touch>**24-Hour Time** setting in Settings → General → Date & Time</Device>, and updates as soon as you change it. **12-hour** (`2:47 PM`) and **24-hour** (`14:47`) override it for Vela.
- **Show seconds** adds seconds (`2:47:09 PM`, `14:47:09`).
- **Custom format** lets you write any [Unicode date pattern](https://www.unicode.org/reports/tr35/tr35-dates.html#Date_Field_Symbol_Table), such as `HH.mm` or `EEE HH:mm`. It starts from the format you had; turn it off to go back to the clock settings. A format with brackets of its own, such as `[HH:mm:ss]`, isn't bracketed twice: Classic, and a custom format's `[{time}]`, leave theirs out.

Below the settings, a sample shows what your timestamps look like.

### Timestamp Position

**Position** puts the time on the **Left**, **Right**, **Top** or **Bottom** of each message. Each layout keeps its own position, so you can have times on the right in Modern and in a column on the left in Classic. The control sets the layout you're using; **Other layouts** shows the others' and lets you change them too. The preview at the top of **Settings → Messages** follows along.

<Screenshot src="/screenshots/timestamps-right.webp" alt="The Modern layout with timestamps on the right: each group's time sits at the right edge, level with the name" />

| Position | Classic | Modern | Columns |
| --- | --- | --- | --- |
| **Left** | Before the nick, `[12:01] <nick> text` (the default) | In the margin, level with the name (under the avatar, with avatars on) | The time column before the nicks (the default; under the name, on the smallest screens) |
| **Right** | At the right edge, level with the first line | At the right edge, level with the name | A time column at the right edge (under the name, on the smallest screens) |
| **Top** | On a small line above each message | Beside the name (the default) | On a small line above the text |
| **Bottom** | On a small line below each message | Below the group's first message | On a small line below the text |

In **Modern**, only a group's first message shows its time. Hover the others to see theirs: in the margin with **Left** (or with avatars on), and otherwise at the right edge. **Bottom** goes under the first message, the one it dates, rather than under the whole group.

A few details:

- Times on the right line up in one column, and the hover toolbar moves to their left so it never covers them.
- A time at the bottom comes right after the message and its [translation](/guide/apple-intelligence#translate-messages), above link previews, images and reactions.
- Joins, parts and other events stay one compact line. With **Right**, and with **Left** in Classic and Columns, their time is in the same column as the messages'. Otherwise it follows the event's text, as Modern has always shown it, rather than taking a line of its own.
- In a narrow conversation, Columns shortens its times and can move them under the names or above the messages ([Small Screens and Narrow Windows](#small-screens-and-narrow-windows)).
- Turning **Show timestamps** off hides them in every position. Copying a message never includes its time, and VoiceOver reads the time with the message wherever it's drawn.

In settings.json these are [`chat.timestampPosition.classic`](/reference/settings#chat.timestampPosition.classic), [`chat.timestampPosition.grouped`](/reference/settings#chat.timestampPosition.grouped) and [`chat.timestampPosition.columns`](/reference/settings#chat.timestampPosition.columns), each `"left"`, `"right"`, `"top"` or `"bottom"`. In [Search or Commands](/guide/command-palette#run-a-command), **Chat: Timestamps on the Left**, **on the Right**, **at the Top** and **at the Bottom** set the layout you're using, and turn timestamps on if they're off.

## Joins, Parts and Other Noise

**Joins and parts** controls join, part, quit and nick-change messages:

- **Show** each one on its own line.
- **Collapse** a run of them into one summary, such as "alice, bob and 3 others joined · carol left", which you can expand. This is the default.
- **Hide** them completely.

The same choices are in<Device mac> **View → Message Style** and</Device> Search or Commands (**Chat: Show Join/Part Messages**, **Collapse** and **Hide**). In settings.json it's [`chat.showJoinPart`](/reference/settings#chat.showJoinPart): `"show"`, `"collapse"` or `"hide"`.

Whichever you choose, your own rejoins stay out of the way. When Vela joins a channel again by itself, after a reconnect or as it starts, there's no line for your join, and the topic shows only if it changed. See [Join Automatically](/guide/joining-channels#join-automatically).

## Colors and Formatting

- **Colored nicknames** gives everyone a color from your theme's nick palette, worked out from their nick: a nick has the same color in every channel, in the member list and Activity, and on every device using the same theme. Nobody else is given a color that looks like your own nick's. A nick you complete in the message box, or put there with **Mention**, takes its color too, in bold (see [Tab Completion](/guide/sending-messages#tab-completion)).
- **Nick colors** chooses what happens when two people in a channel land on the same color. **Theme's colors** (the default) keeps to your theme's own colors, so they share it. **Plus shades** tells them apart: the one later in alphabetical order gets a lighter or darker shade of that color, made from your theme's colors ([`chat.nickColorSource`](/reference/settings#chat.nickColorSource)). It depends only on who's in the channel, so it's the same on every device, though someone can have a shade in one channel and not in another. A color with no clearly different shade to offer is shared, as with **Theme's colors**. Palette colors that would read as plain text are skipped, and colors in a theme's palette that look alike are nudged a little apart when the theme loads, so more of them read as different.
- **Color-blind-friendly nick colors**, in **Settings → Accessibility**, colors nicks from a palette made for color blindness in place of your theme's. See [Color-Blind-Friendly Nick Colors](/guide/accessibility#color-blind-nick-colors).
- **Your own nick** always has your theme's own color for it, in your messages, avatar, the member list and reply quotes alike, and nobody else is given that color or one that looks like it.
- **Color nicks in messages** colors the nick of anyone in the channel (or the person you're talking with, in a conversation) where a message mentions them, in the same color as everywhere else. <Device mac>Right-clicking a colored nick opens that person's menu. </Device>It's on by default and needs **Colored nicknames**. Only whole nicks of two or more characters are colored, never inside a link or a channel name, and never over colors the sender chose. A mention of you keeps its own highlight. In settings.json it's [`chat.colorNicksInText`](/reference/settings#chat.colorNicksInText); Search or Commands has **Chat: Toggle Nick Colors in Messages**.
- **[mIRC](https://www.mirc.com) formatting** shows bold, italic, underline, strikethrough, monospace, colors (including hex colors) and reverse text sent by other clients. Turn it off to see plain text.
- **Large emoji** shows messages that are only emoji at a bigger size.
- Messages that **mention you** get a tinted background and an accent bar, and so do [replies to your messages](/guide/notifications#replies). See [Notifications & highlights](/guide/notifications).

## Reading a Conversation

- **Day dividers** ("Today", "Yesterday", "Monday, November 10") separate days.
- A **New** line shows where you stopped reading. In a busy channel, it offers **Catch Me Up**, a summary of what you missed, written by Apple Intelligence or [a model of your own](/guide/ai-models). See [Catch Me Up](/guide/apple-intelligence#catch-me-up). You can turn the line off; see [Unread messages](#unread-messages).
- When you scroll up, **Jump to Present** brings you back to the newest messages, with a count of what arrived meanwhile. So does <kbd>Esc</kbd> in the message field, when there's no reply or paste to cancel.
- **From the keyboard,**<Device touch> with one attached,</Device> <kbd>Page Up</kbd>, <kbd>Page Down</kbd>, <kbd>Home</kbd> and <kbd>End</kbd> in the message field scroll the conversation. Press <kbd>⌥⌘2</kbd> to pick a message instead: <kbd>↑</kbd> and <kbd>↓</kbd> move through the messages, skipping joins and parts, and the selected one has a highlight in your theme's selection color. Then <kbd>R</kbd> replies, <kbd>E</kbd> reacts, <kbd>C</kbd> copies, <kbd>Return</kbd> opens its link, <kbd>U</kbd> opens the sender's menu, <kbd>T</kbd> translates and <kbd>Space</kbd> shows every action. <kbd>Esc</kbd> goes back to the message field. VoiceOver reads each message as you select it. See [The messages](/reference/keyboard-shortcuts#the-messages).
- While you scroll, messages passing under the pointer<Device touch> (with a trackpad or mouse on iPad)</Device> don't light up or show their toolbar. The one under the pointer does as soon as you stop.
- **A message's menu** lets you copy its text, its link or the sender's nick, message or `/whois` the sender, [translate it](/guide/apple-intelligence#translate-messages), and [react and reply](/guide/reactions-replies-typing). Someone else's message also has **Report Message…**, **Hide Messages Like This…** and **Ignore** for its sender: see [Report, Ignore & Hide](/guide/report-and-hide).

  ::: device mac
  Right-click a message anywhere, its text included, or Control-click it (or hover it and click **…**). Right-click a link to copy that link.
  :::

  ::: device touch
  Touch and hold a message. Your five most-used reactions are in a row at the top, and a message with links has **Open Link**, **Copy Link** and **Share Link…**. See [Touch and Hold](/guide/getting-around#touch-and-hold).
  :::
- **Hidden messages** show as one line, "Hidden message from wren · Show": a message that says one of your [hidden words](/guide/report-and-hide#hidden-words) (**Settings → Messages → Hidden Words**), or one you hid. <Device mac>Click</Device><Device touch>Tap</Device> it, or press <kbd>Return</kbd> or <kbd>Space</kbd> with it selected, to read it. Messages from someone you [ignore](/guide/report-and-hide#ignore) aren't shown at all.
- **Select text** in a message to copy part of it, links included.

  ::: device mac
  Drag across it, double-click a word or triple-click the line, then press <kbd>⌘C</kbd>, or right-click it for **Copy**, **Look Up** and **Share…** along with the message's own items. A click on a link opens it right away; a drag that starts on a link selects text instead. [Link previews](/guide/inline-media#link-previews) work the same way.
  :::

  ::: device touch
  Touch and hold the message and choose **Select Text**. The message opens on its own, in your theme's colors, with who sent it and when at the top: select any part of it, then copy, look it up, translate or share it from the menu that appears. **Done** closes it. A tap on a link in the conversation opens it.
  :::

## Unread Messages

**Settings → Messages → Unread Messages** sets where channels open and whether new messages are marked.

**When you open a channel**:

- **Jump to first unread** (the default) opens a channel with unread messages at the New line, so you pick up where you stopped. **Jump to Present** takes you down to the newest messages.
- **Show newest** opens every channel at the bottom, with the newest messages in view: no **Jump to Present** button, nothing to scroll down to. Coming back to Vela from another app also shows the newest messages, and the conversation stays at the bottom as messages arrive. If you scroll up yourself, Vela leaves you there, and **Jump to Present** counts what's arriving below, like irssi's `-- more --`.

**Show the New line** is on by default. Turn it off and messages appear just as they came in, with nothing marking which are new. With **Jump to first unread**, channels still open at the first message you haven't read; it just isn't marked.

Messages a [bouncer](/guide/bouncers) or a server with chat history replays when Vela connects count as unread too, once they're newer than where you stopped reading, so the New line covers what you missed while Vela was closed. Replayed messages never pop up notifications or play sounds, but mentions among them go in [Activity](/guide/activity).

With **Jump to first unread**, the same goes for the channel in front of you when the history arrives: after Vela reconnects (back from the background on iPhone or iPad, after your Mac wakes, or when the network changes), a conversation that was showing the newest messages moves to the New line, above what came in. If everything new fits on screen, it stays at the bottom. If you'd scrolled up, or are scrolling, it stays where you are. This works with servers and bouncers that support chat history, such as soju and Ergo.

Either way, unread counts in the sidebar, the rail and on tabs work as usual. Without the New line, the **Catch Me Up** button isn't offered, because it sits on the line; <Device mac>right-click</Device><Device touch>touch and hold</Device> the channel and choose **Catch Me Up**, or use [Search or Commands](/guide/command-palette#run-a-command), instead. See [Catch Me Up](/guide/apple-intelligence#catch-me-up).

For a classic IRC feel, where everything is simply there as it came in, choose **Show newest** and turn off the New line.

In settings.json these are [`chat.openAt`](/reference/settings#chat.openAt) (`"firstUnread"` or `"newest"`) and [`chat.showUnreadMarker`](/reference/settings#chat.showUnreadMarker). In Search or Commands, they're **Chat: Open Channels at Newest Messages** and **Chat: Show New Line**.

## Scrollback and History

Each channel keeps the most recent **1,000** messages in memory (**Messages kept in memory**). Scroll up and older messages load from disk, if you save history, then from the server if it supports [`chathistory`](/reference/ircv3). After a long absence, what a [bouncer](/guide/bouncers) kept that Vela hasn't fetched yet comes from the bouncer first, while Vela stays open.

<Screenshot src="/screenshots/settings-history.webp" alt="Settings → Messages, from the last rows of the Typing section: the Memory section, with Messages kept in memory set to 1,000, then the History section with Save message history off, Keep messages dimmed at Forever, and Saved history reading Nothing is saved on this Mac beside a dimmed Delete Saved History… button" alt-iphone="Settings → Messages on iPhone: the Memory section, with Messages kept in memory set to 1,000, then the History section with Save message history off, Keep messages dimmed at Forever, and Saved history reading Nothing is saved on this iPhone beside a dimmed Delete Saved History… button" alt-ipad="Settings → Messages on iPad: the Memory section, with Messages kept in memory set to 1,000, then the History section with Save message history off, Keep messages dimmed at Forever, and Saved history reading Nothing is saved on this iPad beside a dimmed Delete Saved History… button" caption="Memory and History in Settings → Messages, as a new install has them." />

**Save message history**, in **Settings → Messages → History**, decides whether messages are kept on your device:

- **Off** (the default for new installs): messages, reactions, link previews and [Activity](/guide/activity) live in memory while Vela is open. When you connect again after a restart, a [bouncer](/guide/bouncers) or a server with `chathistory` sends what was said in each conversation since you stopped reading it, up to 1,000 messages (the latest, in a private conversation you've never read), and older ones as you scroll up. Without one, a channel starts empty after a restart.
- **On:** they're saved in a local database on your device, as Vela always did before this setting existed. If you used Vela then, it's on for you, so nothing changed, and a card in the corner of the main window, **Your Chat History Is Still Saved**, says so, with **Open History Settings** and **OK**, until you answer it. Activity is saved too, so it's still there after a restart.

Either way, Vela saves your channels and conversations, where you stopped reading, and whether each is muted, so unread counts, the **New** line and [Catch Me Up](/guide/apple-intelligence#catch-me-up) still work with what a bouncer replays. In settings.json it's [`history.save`](/reference/settings#history.save); in [Search or Commands](/guide/command-palette#run-a-command), **Chat: Save Message History**.

**Turning it off** asks what to do with the history already saved: **Delete Saved History** removes it from your device, and **Keep What's Saved** leaves it, so it still shows in your channels while nothing new is added. **Delete Saved History…**, under the setting (or **Chat: Delete Saved History…** in Search or Commands), removes saved messages, reactions, link previews and Activity whenever you like, after asking. Your channels, read positions, settings and chat logs stay, and the messages on screen stay until you quit.

To limit how much saved history is kept, set **Keep messages** (from a week to two years). Older messages are removed when Vela starts, and older Activity entries with them. By default saved history is kept forever. In settings.json it's [`history.retentionDays`](/reference/settings#history.retentionDays), which takes any number of days. It applies while history is saved, and to history you kept when you turned saving off.

While history is saved, [Search or Commands](/guide/command-palette#search-or-commands) (<kbd>⇧⌘F</kbd>) finds messages in it, and you can let Spotlight search it too: see [Messages in Spotlight](/guide/siri-shortcuts#messages-in-spotlight).

For a copy you can keep, search or open in other apps, turn on [chat logs](/guide/chat-logs): plain-text files, one folder per network. They're separate from message history: a log is a copy for you, which Vela never loads back, and it's written whether or not history is saved.
