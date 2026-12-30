---
title: Accessibility
description: Use Vela with VoiceOver, the keyboard, larger text, Reduce Motion, Increase Contrast and Differentiate Without Color on Mac, iPhone and iPad, and the choices in Settings → Accessibility.
covers: [themes, messages, tiles, inline-media, keyboard-shortcuts, window-sizes]
---

# Accessibility

Vela works with VoiceOver, with the keyboard alone, at large text sizes, and with your system's motion, contrast and color settings, on Mac, iPhone and iPad. It follows your system's accessibility settings, and **Settings → Accessibility** has a few choices of its own, for Vela alone.

This page is organized by need. The settings it names are also among the commands in [Search or Commands](/guide/command-palette#change-a-setting) and in [settings.json](/customize/settings-json); see [Settings → Accessibility](#settings).

## VoiceOver {#voiceover}

### Messages {#voiceover-messages}

**Each message is one item.** VoiceOver reads who said it ("You" for your own), what they said, then what goes with it: that it mentions you, the message it replies to, its translation and its reactions. Last comes the time, while times are shown. For example:

- "alice, the build is green, mentions you, 10:42 AM"
- "bob, it is now, replying to alice: did the build pass?"
- "wren, ship it, 2 reactions: 👍 from you and bob"

**Events say what happened first,** without the user@host: "dee joined #vela, 10:42 AM". Link previews are items of their own, after the message.

**[Custom](/guide/messages-and-layouts#custom) formats are read the same way,** whatever the format draws. Where it shows a sender's status or account, VoiceOver says the status in words after the name, and the account last, before the time: "alice, operator, hello, logged in as alice". See [Template Syntax](/guide/messages-and-layouts#template-syntax).

**A message's actions are what its menu has:**

- **Reply**.
- **React with** each reaction already on the message and your most used ones, **Remove** for a reaction of yours, and **Add Reaction** for any other emoji.
- **Show Original Message**, on a reply: the conversation goes to the message it replies to, VoiceOver reads it, and you stay on the reply.
- **Translate**, **Translate Again** and **Hide Translation**. See [Translate Messages](/guide/apple-intelligence#translate-messages).
- **Copy Text**, and on iPhone and iPad, **Select Text**.
- **Open** each link, and **Copy Link** for each web link (**Share Link…** too on iPhone and iPad).
- **Copy Nick**, **Message**, **Whois** and **Actions for** the sender, which opens their [user menu](/guide/user-menu), with **Ignore** and **Report** (on iPhone and iPad, its items are listed in the palette).
- **Report Message…** and **Hide Messages Like This…**, on someone else's message. See [Report, Ignore & Hide](/guide/report-and-hide).
- **Delete Message**, on your own messages, where the network lets you delete them.

**A hidden message** (one that says a [hidden word](/guide/report-and-hide#hidden-words), or that you hid) is read as "Hidden message from wren", never its text, with **Show Message**, **Report Message…** and **Ignore** as actions. The **Messages** rotor names it the same way, and the **Mentions** and **Links** rotors skip it.

::: device mac
<kbd>VO-Shift-M</kbd> opens a message's menu, as a right-click does.
:::

**Rotors.** The **Messages** and **Mentions** rotors go from one message, or one mention of you, to the next, and VoiceOver's own **Links** rotor goes to messages with links. They work while you read the conversation, and with the keyboard in the messages (<kbd>⌥⌘2</kbd>), where they move the selection.

**Hear new mentions.** Turn on **Speak new mentions** in **Settings → Accessibility → VoiceOver**, and while VoiceOver runs it says each new message that mentions you in the conversation you're reading, as it arrives: "alice: hey doug, the build is green". Only new messages from other people are spoken, not history a bouncer plays back, and not mentions in other conversations. With [tiles](/guide/tiles), it speaks for every tile on screen: the active tile's mentions as they are, and another tile's with its conversation first, "#swift: alice: hey doug". A tile folded out of sight says nothing. It's off by default. ([`accessibility.announceMentions`](/reference/settings#accessibility.announceMentions))

### Around the Window {#voiceover-window}

- **The conversation's title is one item:** "#vela, 42 members, Offline". On iPhone and iPad, its actions include **Commands…** and **Go to Conversation…**, and on iPhone (or in a narrow iPad window) **Show Networks and Channels** and **Show Members**, for when a swipe is hard to make.
- **The sidebar's buttons** are at its top and bottom, open or collapsed: **Collapse Sidebar** (**Expand Sidebar** on the rail) with **Discover** beside it, or under it on the rail, and **Add** at the bottom, with **Settings** on iPhone and iPad. **Discover** says it's selected while Discover is showing. With nothing open on iPhone, the title bar still has **Show Networks and Channels**.
- **A sidebar that has stepped back** for the member list ([When There's No Room for Both Lists](/guide/member-list#no-room)) is out of VoiceOver's reach under the conversation. Its strip reads like the rail, "#swift, 4 unread", and its first button is **Show Sidebar**, with the hint "Shows your networks and channels, and hides the member list." That button's actions include **Keep Both Lists Open**.
- **The topic is a button** that shows the whole topic, and lets you change it when you may.
- **Each [tile](/guide/tiles) is a group** named for its conversation and network, with where it is: <Device mac>"#vela, Libera.Chat, Tile 2 of 4, selected" for the active one</Device><Device touch>"#vela, Libera.Chat", then "Tile 2 of 4", and selected for the active one</Device>. Switching tiles says the one you're in: "#swift, tile 2 of 4". The dividers between tiles can be adjusted like a slider ("Divider between #vela and #swift, 50 percent")<Device mac>, and with keyboard navigation on, the arrow keys move one</Device>. <Device touch>Each tile's **Tile** button has its menu. </Device>While the tiles don't fit, the button that lists them reads "Tiles, 2 of 4".<Device iphone> With the keyboard up, the folded tile is one button, "#swift, folded", with its unread count, and it switches to that tile.</Device>
- **The Inline Media and Member List buttons** say whether they're on.
- **The edges of the sidebar and the member list can be adjusted** like a slider, to make the pane wider or narrower. With keyboard navigation on, <kbd>←</kbd> and <kbd>→</kbd> do the same.
- **Search or Commands** is a search field VoiceOver calls **Search or Commands**, with a hint that typing a greater-than sign first shows commands and settings (on iPhone, and wherever the title bar has a magnifying glass for it, the button has the same name). As you type, VoiceOver says which list is showing when it changes ("Commands and settings", "Messages") and, once you pause, how many there are. While it's open, VoiceOver stays in it, its field, its **Close** button and its results, and the window behind is out of reach. **Close** closes it, and so does a two-finger scrub on iPhone and iPad, and <kbd>Esc</kbd> on a Mac.
- **The commands** show a one-line description under each one, and VoiceOver reads it after the name, then whether a switch is on and its shortcut. On iPhone and at the largest text sizes, names and descriptions wrap rather than being cut off. VoiceOver stays in the palette (Go to Conversation, Select Theme) while it's open, too.
- **Lists have names on a Mac.** VoiceOver calls the conversation **Messages**, the member list **Members**, the lists in Search or Commands and the palette **Results**, the emoji picker's grid **Emoji**, and the list in **Settings → Advanced** **Settings**.
- **iPhone's tab overview** reads each card as one item, with an action named for what closing it does: **Remove Channel**, **Leave Channel**, **Hide Channel** or **Close Conversation**.
- **A channel in Discover, Find Channels and the welcome screen is one button,** read with its network, how many people are in it and its topic, and whether you're in it. Its hint says what it does (joins it, opens it, or opens Quick Connect for a network you haven't added), and its actions are **Copy Link**, **Hide This Channel** and **Report…**. On a Mac with keyboard navigation on, <kbd>Tab</kbd> reaches each one, and <kbd>Space</kbd> or <kbd>Return</kbd> joins it; in a network's channel list, <kbd>Return</kbd> joins the selected channel.
- **The setup guide** ([Already Use Vela?, Choose a Nickname and Customize Appearance](/guide/first-launch#already-use-vela)) reads each page's title, with where it is in Customize Appearance and Set Up Vela, "Choose a Theme, step 2 of 5", and moves there as the page changes. A nickname that can't be one says why, in words and with a symbol, and VoiceOver reads it with the field. On the first launch's Choose a Nickname, **Skip**, **Set Up a Bouncer…** and **Add a Network…** come after the fields and **Continue**, and stay in view at every text size and with the keyboard up.
- **A network asking for another nickname** has a badge on its sidebar row, read as "needs another nickname". Its sheet over the console takes VoiceOver to its title and keeps the focus inside it; the escape gesture<Device mac>, <kbd>Esc</kbd> and <kbd>⌘.</kbd></Device> put it off. Other conversations' bubble is read in order with its button. See [Nickname in Use](/help/troubleshooting#nickname-in-use).
- **Cards in the main window** (your history still being saved, Customize Appearance for Vela 1 upgraders, Modern shown in place of Columns in a narrow window) are announced when they come, and read after the messages with their buttons. At the largest text sizes on iPhone and iPad they come as sheets instead, their words scrolling above their buttons.
- **The window size's card** ("Messages are in Modern here: Columns needs a wider window.") goes by itself after a few seconds for most people, but never while VoiceOver or Switch Control is on: it stays until you choose **Keep Columns**, **Layout Settings…** or its **×**, or until there's room for Columns again, and the escape gesture is its ×. With VoiceOver on, a conversation keeps its message style while you resize the window or drag a divider, and changes once you let go, so VoiceOver stays on the message it was on; the card goes then, if Columns is back. With **Fit layouts to the window** off, the card never comes. See [Window Sizes](/guide/window-sizes#the-card).
- **Settings → Networks** has **Move Up** and **Move Down** on each network, besides dragging it. On iPhone and iPad, its menu in the sidebar or the tabs (touch and hold) has them too, under **Move**, as **Move Network Up** and **Move Network Down**.
- **In Settings,** the theme cards' menu items, the theme editor's **Remove Color** and **Reset to Default**, and the settings editor's **⚙** menu items are actions. In lists such as highlight words and the ignore list, each entry has a **Remove** action. The picture cards in **Layout**, **Messages** and **Media** can be pressed with VoiceOver and Voice Control, and the menus in **Advanced** read their name once. Menus are read by what they do: the network editor's **Presets** as "Network presets", and the message format editor's **Color** as "Insert a theme color".
- **In Settings,** the theme cards' menu items, the theme editor's **Remove Color** and **Reset to Default**, and the settings editor's **⚙** menu items are actions. In lists such as highlight words and the ignore list, each entry has a **Remove** action. The picture cards in **Layout**, **Messages** and **Media** can be pressed with VoiceOver and Voice Control, and the menus in **Advanced** read their name once.
- **[Recap](/guide/recap)'s Who, Where and When are one item each,** read with what's chosen: "Where: #vela". A translation's caption, such as **Translated from Spanish**, is one menu too, for Voice Control and Switch Control. VoiceOver reads the translation with its message, whose actions have the caption's **Translate Again** and **Hide Translation**.

### What VoiceOver Tells You {#announcements}

Some things change on screen away from where VoiceOver is. While VoiceOver runs, and only then, Vela says:

- when the open conversation's network goes offline, and when it's back online;
- when a [Recap](/guide/recap) is ready, or couldn't be written;
- when a network asks for another nickname, once: "doug and dougie are taken on Libera.Chat. Choose another nickname." When **Continue** finds something wrong on Choose a Nickname, what it is;
- on [Already Use Vela?](/guide/first-launch#already-use-vela), how bringing your networks from iCloud is going: "Bringing your networks from iCloud…", that iCloud can take a few minutes, that there's nothing in iCloud yet or that iCloud isn't available, and "Your networks are here from iCloud." when they come;
- how many messages a [message search](/guide/automation#message-search) found, and in [Search or Commands](/guide/command-palette#search-or-commands), how many commands and settings match, and which list shows when typing <kbd>></kbd> changes it;
- how many matches [Find in Conversation](/guide/command-palette#find-in-conversation) found, and at each step, where you are and the line: "Match 3 of 12, nadia: reads the release notes";
- which nick <kbd>Tab</kbd> put in, and where it is among the matches: "wren, 2 of 5";
- the suggestions over the message box on iPhone and iPad: "3 suggestions, first wren";
- which tile you're in when you switch tiles: "#swift, tile 2 of 4";
- on iPhone and iPad, the **Undo** notice after leaving or closing something, or removing it from Activity: "Left #vela. Undo available." The notice is one button, and it stays while VoiceOver is on it;
- the suggestions in [settings.json](/customize/settings-json)'s completion list.

### Images {#images}

**VoiceOver reads what an image shows,** when the page it came from says: its description (the page's `og:image:alt` or `twitter:image:alt`), else the preview's title, else the image's file name or its site. For example, "Image: a cat asleep on a keyboard", or "Animated image: earth.gif".

- **GIFs** use the page's description first, then the GIF's title: "GIF, a cat dancing, via Tenor".
- **Link previews** add "with image: …" when the description says something the title doesn't, or "image blurred" while a [blurred image](/guide/inline-media) is hidden, with a **Show Image** action.
- **The image viewer** reads the image the same way.
- **Video files** read their name on their ▶ ("Play video: flower.mp4"), then the line under it: their name and site.

::: device touch
**The image viewer works without gestures.** With VoiceOver, swipe up or down on the image to zoom in or out, or use its **Zoom In**, **Zoom Out** and **Actual Size** actions; a two-finger scrub closes it. Its buttons stay on screen while VoiceOver or Switch Control is on. With a keyboard, <kbd>Esc</kbd> or <kbd>⌘W</kbd> closes it and <kbd>⌘+</kbd>, <kbd>⌘−</kbd> and <kbd>⌘0</kbd> zoom.
:::

## Keyboard {#keyboard}

Every part of the window can be reached from the keyboard. [Keyboard Shortcuts](/reference/keyboard-shortcuts) lists every key.

::: device mac
<kbd>⌥⌘1</kbd> goes to the sidebar or the tabs (bringing forward a sidebar that has [stepped back](/guide/member-list#no-room), which hides the member list), <kbd>⌥⌘2</kbd> to the messages, <kbd>⌥⌘3</kbd> to the message box and <kbd>⌥⌘4</kbd> to the member list, and <kbd>F6</kbd> and <kbd>⇧F6</kbd> go from one to the next. With [tiles](/guide/tiles), <kbd>⌥⌘2</kbd> and <kbd>⌥⌘3</kbd> go to the active tile's, <kbd>F6</kbd> stops at each tile's messages and message box in turn, and <kbd>⌘[</kbd>, <kbd>⌘]</kbd> and <kbd>⌘1</kbd>–<kbd>⌘6</kbd> switch tiles. In the messages, the arrows pick a message and single keys act on it: <kbd>R</kbd> replies, <kbd>E</kbd> reacts, <kbd>C</kbd> copies, <kbd>T</kbd> translates and <kbd>Space</kbd> opens every action. On a hidden message, <kbd>Return</kbd> or <kbd>Space</kbd> opens it. See [The Messages](/reference/keyboard-shortcuts#the-messages).

**With keyboard navigation on** (**System Settings → Keyboard → Keyboard navigation**), <kbd>Tab</kbd> also reaches the tabs, the edges of the panes, the dividers between tiles and the rows of lists in Settings. In a list such as highlight words or the ignore list, <kbd>Space</kbd> selects an entry and <kbd>Delete</kbd> removes it.
:::

::: device ipad
With a keyboard, the Mac's keys work:

- <kbd>⌥⌘1</kbd> moves into the sidebar (**Rail and Channels** too) or the tabs, bringing forward a sidebar that has [stepped back](/guide/member-list#no-room), which hides the member list, <kbd>⌥⌘2</kbd> into the messages, <kbd>⌥⌘4</kbd> into the member list, and <kbd>⌘L</kbd> to the message box (<kbd>⌥⌘3</kbd> is the Mac's). <kbd>F6</kbd> goes from area to area.
- In them, the arrows move, typing a name jumps to it (in the member list, it filters the list), and <kbd>←</kbd> and <kbd>→</kbd> fold a network's channels away and show them again.
- In the messages, single keys act on the selected message, as on a Mac: <kbd>R</kbd> replies, <kbd>E</kbd> reacts, <kbd>C</kbd> copies, <kbd>T</kbd> translates and <kbd>Space</kbd> lists every action in the palette. See [The Messages](/reference/keyboard-shortcuts#the-messages).
- In the member list, <kbd>Space</kbd> (or <kbd>⇧F10</kbd>) lists the person's actions in the palette.
- <kbd>Return</kbd> or <kbd>Esc</kbd> goes back to the message box, and <kbd>⌘.</kbd> works as <kbd>Esc</kbd> everywhere.
- With [tiles](/guide/tiles), <kbd>F6</kbd> stops at each tile in turn, and <kbd>⌘[</kbd>, <kbd>⌘]</kbd> and <kbd>⌘1</kbd>–<kbd>⌘4</kbd> switch tiles.

In a window too narrow for the panes side by side, the sidebar and the members are panels over the conversation, as on iPhone. With the Sidebar layout at the accessibility text sizes, an iPad counts as narrower, so they're panels when it's upright, and at the larger of those sizes when it's sideways too ([Text Size](#text-size)). <kbd>⌃⌘S</kbd> shows or hides the sidebar's panel and <kbd>⇧⌘M</kbd> the members', with the keyboard in them. <kbd>⌥⌘1</kbd>, <kbd>⌥⌘4</kbd> and <kbd>F6</kbd> open them too, and <kbd>Esc</kbd> puts them away.
:::

::: device iphone
The sidebar and the members are panels over the conversation. With a keyboard, <kbd>⌃⌘S</kbd> shows or hides the sidebar's panel and <kbd>⇧⌘M</kbd> the members', with the keyboard in them. <kbd>⌥⌘1</kbd>, <kbd>⌥⌘4</kbd> and <kbd>F6</kbd> open them too, <kbd>⌘L</kbd> goes to the message box, and <kbd>Esc</kbd> puts them away. In them, the arrows move and typing a name jumps to it. <kbd>⌘.</kbd> works as <kbd>Esc</kbd> everywhere.
:::

::: device touch
With VoiceOver, a two-finger scrub closes a panel. While one is open, VoiceOver reads only the panel, and the dimmed conversation beside it as one **Close** button. At the top of the sidebar's panel, **Discover** is beside **Hide Networks and Channels**; **Settings** is at the bottom.
:::

## Text Size {#text-size}

::: device touch
Vela follows your text size (**Settings → Display & Brightness → Text Size**, or **Settings → Accessibility → Display & Text Size → Larger Text** for bigger sizes), up to the largest accessibility sizes. That includes the conversation, the welcome screen and the setup guide, Search or Commands and the palette, Activity, Discover, Recap, the tab overview, Settings, What's New, the emoji picker and the rail's channels. Small buttons that keep their size, like those in the title bar (the **Settings** gear and **More** too), the sidebar's (the sidebar button, **Discover**, **+** and **Settings**, open or on the rail) and the tab rows' (**+**, **All Conversations** and **»**), show their name large when you touch and hold them (the Large Content Viewer). The tab rows' buttons take a full-size touch, a little beyond where they're drawn. When the title bar runs short of room, its buttons fold into one **More** menu. Small controls, such as the links between Settings panes, **Advanced**'s **⚙** menus, list fields and the conversation's topic, take a full-size touch, and **Find Channels** follows a text size change while it's open. Where a word is wider than its column at the largest sizes, as in the sidebar's card with no networks on iPad, it's drawn a little smaller rather than broken in two. The little pictures of the layouts, message styles and densities, in Customize Appearance and in the Presets section of **Settings → Appearance**, become a list with each name beside its picture, and above the default size a name under its picture takes two lines where one doesn't fit. Where the **Size** row doesn't fit on one line, its value goes beside **Size**, with the slider and the stepper under them. The **Font** and **Monospace font** menus grow to show their font on one line, and where even that doesn't fit, it takes two, broken between words. The bubbles about connecting or a nickname put their words above their buttons, the member list's title, headings, counts, marks and **Filter** all show whole, and the initials on the collapsed sidebar's rail stop growing at the edge of their tile. In the Columns layout, the names and the time make room for the messages as the text grows, and at the largest sizes on iPhone they go on a line above each message, which keeps the whole width ([Small Screens and Narrow Windows](/guide/messages-and-layouts#small-screens-and-narrow-windows)). Chat text keeps the size set in **Settings → Messages → Size**, and grows and shrinks with your text size from there.
:::

::: device ipad
On iPad, at the accessibility sizes, the window counts as smaller ([Window Sizes](/guide/window-sizes#sizes)): held upright, and at the larger sizes held sideways too, it's Narrow, and with the Sidebar layout, the sidebar and the member list are panels over the conversation, as on iPhone. Swipe right for the sidebar and left for the members, or tap their buttons in the title bar ([The Sidebar and Members on iPhone](/guide/getting-around#iphone-panels)). Where they're beside the conversation even so (a big iPad held sideways at the first accessibility sizes, or a window layout you chose for Narrow in **By Window Size**), a conversation you can read leaves no room for both lists, so the [member list](/guide/member-list#no-room) starts hidden and the sidebar takes its room, up to 40% of the window, so the names of your networks and channels show whole. Show the member list with the **people** button in the title bar, and the sidebar steps back to a strip of icons under the conversation; touch and hold an icon to see its name large. The strip's sidebar button, **Show Sidebar**, brings the sidebar back and hides the list, and touching and holding it offers **Keep Both Lists Open**. Vela remembers what you choose. A sidebar you've dragged keeps its width.
:::

::: device mac
Chat text has its own size: **View → Bigger** (<kbd>⌘+</kbd>), **Smaller** (<kbd>⌘−</kbd>) and **Actual Size** (<kbd>⌘0</kbd>), or **Settings → Accessibility → Text → Size**, from 9 to 28 points ([`chat.fontSize`](/reference/settings#chat.fontSize)). The sidebar's text size is in **Settings → Layout**.
:::

[Window sizes](/guide/window-sizes) are measured in the chat text's size, so with bigger text the same window counts as smaller, and the conversation keeps room for as many words: Columns gives way to Modern, and the sidebar steps back for the member list, in wider windows than at the standard size. To keep your layout at every size, whatever the text size, turn off **Fit layouts to the window**, the first row of **By Window Size** in **Settings → Messages** or **Settings → Layout** ([Keep Your Layout at Every Size](/guide/window-sizes#turn-it-off)).

## Motion and Transparency {#motion}

**Reduce Motion** follows your system's setting. To calm Vela without changing other apps, or the other way around, set **Settings → Accessibility → Motion → Reduce motion** ([`accessibility.reduceMotion`](/reference/settings#accessibility.reduceMotion)). With it on:

- the member list appears without sliding, and on iPhone the panels fade in;
- a sidebar [stepping back](/guide/member-list#no-room) for the member list, or coming forward, fades between itself and its strip instead of sliding;
- the rail's tiles don't change shape;
- sections in Settings and the theme editor open in place;
- counts change without rolling;
- themes switch at once, without fading;
- GIFs and animated images show their first frame and wait for you to play them;
- [Find in Conversation](/guide/command-palette#find-in-conversation) goes to each match without gliding;
- the [tiles](/guide/tiles) you aren't typing in hold still, such as the dots that show someone typing;
- in December, the welcome scene's snow is a still picture, and Santa rests, small, in front of the moon or the sun, with no flash or sparkle ([Holidays](/customize/themes#holidays));
- the clips at the top of **What's New** show a still and wait for you to press **Play**;
- a connecting network's dot is half filled instead of pulsing.

**Reduce Transparency** (in your system's settings) turns off a theme's [translucency](/customize/themes#translucency), and makes the image viewers, the expanded video, Recap's filter bar and the **GIF** label in the message box solid. The conversation's edge over a sidebar that has [stepped back](/guide/member-list#no-room) is a solid line instead of a shadow.

## Contrast and Color {#contrast-and-color}

### High Contrast {#high-contrast}

**Vela Night High Contrast** and **Vela Day High Contrast** hold all their text, and every nick color, at 7:1 or more against what it's drawn on. By default, while **Increase Contrast** is on in your system's settings, Vela uses them in place of your dark and light themes. **Settings → Accessibility → High Contrast → Use a high-contrast theme** (also in **Settings → Appearance**) can make that **Always** or **Never** ([`appearance.increaseContrast`](/reference/settings#appearance.increaseContrast)). See [High Contrast](/customize/themes#high-contrast).

**Increase Contrast also strengthens the interface,** whether it's on in your system's settings or you're using a high-contrast theme:

- dimmed text and states, like placeholders, secondary lines, away people and offline tabs, are dimmed half as much;
- soft borders draw at full strength;
- focus rings and the edges between panes are a point thicker;
- the conversation's edge over a sidebar that has [stepped back](/guide/member-list#no-room) gets a solid line, and its shadow is a little stronger;
- notes in Settings are at full brightness (on a Mac, so are each pane's description, the notes under its sections and the explanation under each setting), and the selected row in Search or Commands and the palette is outlined.

**Vela checks every built-in theme's contrast.** Every color that carries text or meaning is checked against what it's drawn on: text at 4.5:1, secondary text at 3:1, text that's dim on purpose (timestamps, offline networks) at 2.5:1, and focus rings, status dots and other marks at 3:1. High-contrast themes are held to 7:1 for text and nick colors, and always pass. The other themes look as their authors made them: Vela nudges a color only where a change too small to notice is enough, and leaves bigger gaps as designed, such as Dracula's dim offline networks on its tabs. For more contrast, use a high-contrast theme, which Increase Contrast picks for you. The [theme editor](/customize/theme-editor) shows the same warnings for your own themes. Apple's accessibility audit also checks Vela with every change: on iPhone at the standard and largest text sizes, and on the Mac.

### Not by Color Alone {#differentiate-without-color}

**Differentiate without color** follows your system's setting, or **Settings → Accessibility → Color → Differentiate without color** ([`accessibility.differentiateWithoutColor`](/reference/settings#accessibility.differentiateWithoutColor)). With it on, what color alone used to tell gets a shape or a symbol too:

- **Mention badges** read "@3", beside unread counts that are just "3".
- **With unread counts hidden,** a mention is an "@" instead of a dot of another color. Tabs with badges off show an "@" for a mention.
- **A connecting network's dot is half filled,** between the filled dot of a connected network and the ring of an offline one.
- **Tabs for channels you've left and networks that are offline** are italic, as they always are in the sidebar.
- **Links are underlined.**
- **[Find in Conversation](/guide/command-palette#find-in-conversation)'s matches are underlined,** beside their tint. The match you're on is bold whatever the setting.

Some marks are there whatever the setting: a nick you complete in the message box, or put there with **Mention**, is bold as well as in its color, **Settings → Networks** shows a warning sign beside a network that dropped on an error, and in the theme editor, a nick color with too little contrast has a warning sign and an mIRC color the theme sets has a pencil.

### Underlined Links {#underline-links}

**Settings → Accessibility → Color → Underline links** ([`accessibility.underlineLinks`](/reference/settings#accessibility.underlineLinks)), or **Differentiate without color**, underlines links and channel names in messages, the titles of link previews and videos, GIF captions, the links in a Recap, and the links in **Select Text** on iPhone and iPad.

### Color-Blind-Friendly Nick Colors {#color-blind-nick-colors}

**Settings → Accessibility → Color → Color-blind-friendly nick colors** ([`accessibility.colorBlindNickColors`](/reference/settings#accessibility.colorBlindNickColors)) colors nicks from a palette made for color blindness, in place of your theme's:

- **Seven hues** from Okabe and Ito's palette: orange, sky blue, bluish green, yellow, blue, vermillion and reddish purple.
- **Tuned for each theme,** so every color reads on its background (at 7:1 in a high-contrast theme), and kept apart from each other and from the message text with protanopia, deuteranopia and tritanopia, as Vela simulates them.
- **Your own nick keeps its color,** and nobody else gets one like it.
- **Turning it on changes everyone's colors,** since they come from a different palette. With seven colors rather than a theme's usual twelve, more people share one; **Settings → Messages → Nick colors → Plus shades** tells them apart ([`chat.nickColorSource`](/reference/settings#chat.nickColorSource)). See [Colors and Formatting](/guide/messages-and-layouts#colors-and-formatting).

## Settings → Accessibility {#settings}

<Screenshot src="/screenshots/settings-accessibility.webp" alt="Settings → Accessibility in Vela Night: High Contrast with Use a high-contrast theme set to With Increase Contrast; Color with switches for Differentiate without color (marked Same as macOS), Underline links and Color-blind-friendly nick colors; Motion with Reduce motion (Same as macOS); Text with the chat text size at 13 pt; and VoiceOver with Speak new mentions" alt-iphone="Settings → Accessibility on iPhone: High Contrast with Use a high-contrast theme; Color with switches for Differentiate without color (marked Same as iOS), Underline links and Color-blind-friendly nick colors; Motion with Reduce motion (Same as iOS); Text, saying Vela follows your text size; and VoiceOver with Speak new mentions" alt-ipad="Settings → Accessibility on iPad: High Contrast with Use a high-contrast theme; Color with switches for Differentiate without color (marked Same as iPadOS), Underline links and Color-blind-friendly nick colors; Motion with Reduce motion (Same as iPadOS); Text, saying Vela follows your text size; and VoiceOver with Speak new mentions" caption="Settings → Accessibility on a Mac." caption-iphone="Settings → Accessibility on iPhone." caption-ipad="Settings → Accessibility on iPad." />

| Setting | What it does |
| --- | --- |
| **Use a high-contrast theme** | **With Increase Contrast** (the default), **Always** or **Never**. See [High Contrast](#high-contrast). ([`appearance.increaseContrast`](/reference/settings#appearance.increaseContrast)) |
| **Differentiate without color** | Shapes and symbols as well as color, and underlined links. Follows your system to start. ([`accessibility.differentiateWithoutColor`](/reference/settings#accessibility.differentiateWithoutColor)) |
| **Underline links** | Off by default. ([`accessibility.underlineLinks`](/reference/settings#accessibility.underlineLinks)) |
| **Color-blind-friendly nick colors** | Off by default. ([`accessibility.colorBlindNickColors`](/reference/settings#accessibility.colorBlindNickColors)) |
| **Reduce motion** | Calmer motion, and GIFs that wait to be played. Follows your system to start. ([`accessibility.reduceMotion`](/reference/settings#accessibility.reduceMotion)) |
| **Text → Size** | On a Mac, the size of chat text. iPhone and iPad follow your text size. ([`chat.fontSize`](/reference/settings#chat.fontSize)) |
| **Speak new mentions** | Off by default. Only while VoiceOver runs. ([`accessibility.announceMentions`](/reference/settings#accessibility.announceMentions)) |

**Same as macOS** under a switch (or **Same as iOS** or **Same as iPadOS**) means it follows your system's setting. Change it, and **Use macOS Setting** (**Use iOS Setting** or **Use iPadOS Setting** on iPhone and iPad) appears, to follow the system again. In settings.json, **Differentiate without color** and **Reduce motion** take `true`, `false` or `"system"`.

**In Search or Commands,** type `>accessibility`: **Accessibility: Differentiate Without Color…** and **Accessibility: Reduce Motion…** list **Same as macOS** (**Same as iOS** on iPhone and iPad), **On** and **Off**, and **Accessibility: Underline Links**, **Accessibility: Color-Blind-Friendly Nick Colors** and **Accessibility: Speak New Mentions** turn on and off. The high-contrast choice is **Theme: High Contrast Theme**.

**With [iCloud Sync](/guide/icloud-sync),** the `accessibility` settings sync as their own group, **Accessibility**, under **Settings That Sync**; turn it off to keep a device's choices to itself. The high-contrast choice syncs with **Themes**, and the chat text size with **Messages**.

## Reporting a Problem {#reporting-a-problem}

If something in Vela doesn't work with VoiceOver, the keyboard, your text size or another accessibility setting, it's a bug. Please [open an issue on GitHub](https://github.com/r3volution11/Vela-IRC/issues/new/choose) or email [support@velairc.app](mailto:support@velairc.app). Say which device and system version you use, Vela's version, which assistive technology or setting is on, and what you expected to happen. See [Support](/support#report-a-bug).
