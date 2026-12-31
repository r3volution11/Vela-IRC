---
title: Getting Around on iPhone and iPad
description: How Vela fits iPhone and iPad, from the sidebar and member panels to tabs, the iPad's wide layout and rail, touch and hold, and a keyboard.
devices: [iphone, ipad]
alternative:
  text: The Window
  link: /guide/the-window
covers: [member-list, tab-stacks, tiles, presets, app-icon, keyboard-shortcuts, window-sizes]
---

# Getting Around on iPhone and iPad {#getting-around}

Vela on iPhone and iPad has the same networks, channels and conversations as on the Mac, laid out for touch.

::: device iphone
On iPhone, the conversation fills the screen, and the sidebar and the member list are panels that slide over it: swipe right for the sidebar, and left for the people in the channel.

<Screenshot device="iphone" src="/screenshots/ios/iphone-conversation.webp" light="/screenshots/ios/iphone-conversation-light.webp" alt="Vela on iPhone: a channel filling the screen, with the sidebar button and the channel's name and topic at the top, the search, Activity and members buttons on the right, and the message box at the bottom" eager />
:::

::: device ipad
On iPad, the sidebar, the conversation and the member list sit side by side, as in a Mac window. In a narrow window, such as beside another app, it works like iPhone ([Window Sizes](/guide/window-sizes)).

<Screenshot device="ipad" src="/screenshots/ios/ipad-wide.webp" light="/screenshots/ios/ipad-wide-light.webp" alt="Vela on iPad: the sidebar with networks and channels on the left, the conversation in the middle and the member list on the right" caption="The sidebar, the conversation and the member list on iPad." eager />
:::

<DeviceVideo name="navigation" alt="Getting around Vela: opening the sidebar, picking a channel, showing the people in it and putting them away again" />

Wherever a guide says to right-click something on a Mac, touch and hold it on iPhone and iPad. Settings opens from the gear at the bottom of the sidebar, or with tabs or in Focus, from the gear at the end of the title bar. Touching and holding the conversation's name offers **Settings…** too.

## The Sidebar and Members on iPhone <Badge text="iPhone" /> {#iphone-panels}

On iPhone, the conversation has the whole screen. Your networks and channels, and the people in the channel, are a swipe away:

- **Swipe right** on the conversation for the sidebar, and **swipe left** for the member list (in a channel). The panel follows your finger, and a quick flick is enough. A drag that's mostly up or down scrolls the messages instead, and a swipe along a row of tabs, or along the suggestions over the message box when there are more than fit, scrolls that and leaves the panels where they are. So does a drag in the message box, which moves the cursor or the selection, one on a YouTube, Vimeo, Twitch or Streamable video that's playing, which is the video's, and one on the line between two [tiles](/guide/tiles#iphone) side by side, which moves the line: swipe on the messages around them for a panel.
- **Or tap a button.** The sidebar button is at the left of the conversation's title bar, and the **people** button at its right.
- **Pick a channel or conversation** in the sidebar and the panel goes, showing it. In the member list, double-tap someone to open a private conversation with them, or touch and hold them and choose **Mention**: the panel goes, and their nick is in the message box with the keyboard up.
- **To put a panel away,** swipe it back, tap the dimmed conversation, or tap the button at its top (**Hide Networks and Channels** or **Hide Members**). With a keyboard, press <kbd>Esc</kbd>.

<Screenshot device="iphone" src="/screenshots/ios/iphone-sidebar.webp" alt="The sidebar panel over the conversation on iPhone: networks with their channels and private conversations, unread counts and mention badges, Discover at the top, and + and the Settings gear at the bottom" caption="The sidebar, swiped in from the left." />

The sidebar panel is the Mac's sidebar: networks with their channels and private conversations, unread counts and mention badges. [Discover](/guide/finding-channels#discover) is beside the button at its top, and **+** (add a network, join a channel) and the gear for Settings are at the bottom.

When a name is too long for its row, as can happen at the largest text sizes, its **#**, or the picture before a private conversation, gives it the room. Channels whose names differ only in their **#**s, like **#linux** and **##linux**, keep theirs. Turn this off with **Hide the # when a name doesn't fit** in **Settings → Layout → Sidebar and Tabs**. The iPad's sidebar and [tabs](/guide/tab-stacks#long-names) do the same.

<Screenshot device="iphone" src="/screenshots/ios/iphone-members.webp" alt="The member list panel over the conversation on iPhone: Hide Members at the top left, a Filter field, and people grouped by rank, Operators then Members" caption="The member list, swiped in from the right." />

Choose how the sidebar shows in **Settings → Layout → iPhone and Narrow Windows**:

- **Sidebar: Hidden** (the default) keeps it out of sight until you swipe right or tap its button.
- **Sidebar: Rail** keeps your networks' icons in a thin rail at the left edge, each with a dot or a count for what's unread there. Tap a network for its channels, which slide out beside the rail, and tap it again to put them away. **Discover**, **+** and the gear are at the bottom of the rail.
- **Sidebar and member buttons** off takes the two buttons out of the title bar, for more room: swipe right for the sidebar and left for the members.

In settings.json these are [`sidebar.compactStyle`](/reference/settings#sidebar.compactStyle) (`"drawer"` or `"rail"`) and [`navigation.panelButtons`](/reference/settings#navigation.panelButtons).

An iPad window too narrow for the panes side by side (under 640 points wide, a [Narrow](/guide/window-sizes) one), beside another app or in a small window, works the same way, with the same settings.

## The Title Bar {#title-bar}

At the top of the conversation are its name, how many people are in it and its topic:

- **Tap the name or the topic** to read the whole topic, or to change it when you may. See [The Conversation](/guide/the-window#the-conversation).
- **Touch and hold the name** for **Commands…**, **Go to Conversation…** and **Find in Conversation…** (see [Search or Commands](/guide/command-palette)), **Settings…** and, with tabs, **Hide Channel Title Bar**. The buttons at the top are the conversation's own: **Mark as Read**, **Mute** and **Catch Me Up**. The rest of its menu, such as **Copy Link**, **Share…** and **Leave Channel**, is under its name.

::: device iphone
The buttons on the right are the magnifying glass for [Search or Commands](/guide/command-palette#search-or-commands) (search your messages, or type <kbd>></kbd> first for commands and settings), [Activity](/guide/activity)'s bell and the **people** button, and with [tabs](#tabs) or in [Focus](#focus), the **Settings** gear. When there isn't room for them, with big text or a long name, they fold into one **More** menu, with **Settings…** first, and **Commands…**, **Search Messages**, **Find in Conversation…** and **Turn Off Inline Media** too.
:::

::: device ipad
The title bar's buttons start with the [Search or Commands](/guide/command-palette#search-or-commands) field, as on the Mac: tap it and type to search your messages, or type <kbd>></kbd> first for commands and settings. Then come the Mac's buttons: **Inline Media**, the **people** button that shows or hides the member list, and [Activity](/guide/activity)'s bell, and with [tabs](#tabs) or in [Focus](#focus), the **Settings** gear. At the largest text sizes, where the title bar is short of room, and with tabs in the title bar, a magnifying glass takes the field's place. In a window too narrow for the panes, the buttons are iPhone's: the magnifying glass, the bell, the **people** button and the gear.
:::

## Tabs and the Tab Overview {#tabs}

Choose **Tabs** under **Navigation** in **Settings → Layout**, or a tabs layout in **Settings → Presets**, and your networks and channels are [tab stacks](/guide/tab-stacks) instead of a sidebar. Tap a tab to switch to it, and touch and hold it for its menu. With **Tabs in Title Bar**, where too few tabs fit beside your networks, as on an iPhone held upright, the tabs show on top instead, or wherever [When Tabs Don't Fit](/guide/tab-stacks#when-tabs-dont-fit) says.

::: device iphone
A row shows only a few tabs: swipe along it for the others. A swipe on the tabs never brings in the member list, so swipe left on the conversation for that. The grid button at the end of the channel row, **All Conversations**, opens **Conversations**: every open channel and conversation as a card, by network, with what's unread and the last thing said. Tap a card to open it, touch and hold it for its menu, or tap **Done**.

<Screenshot device="iphone" src="/screenshots/ios/iphone-tab-overview.webp" alt="Conversations on iPhone: cards for each channel and private conversation under their network's name, each with its unread badge and the last message, the selected one outlined in the accent color, and Done at the top right" caption="All Conversations, from the grid button at the end of the tabs." />
:::

::: device ipad
When a row runs out of room, it scrolls, and a **»** menu at its end lists every tab, as on a Mac. In a window too narrow for the sidebar, the row ends in iPhone's **All Conversations** button instead, which shows every open channel and conversation as a card.
:::

## Focus {#focus}

The [Focus](/guide/presets#focus) layout has no sidebar and no tabs. Tap the conversation's name at the top to go to another one: it opens **Go to Conversation**, where you type a few letters or pick from the list. A count beside the name says how many mentions are waiting in other conversations. With a keyboard, <kbd>⌘P</kbd> and <kbd>⌘1</kbd>–<kbd>⌘9</kbd> work too.

## Tiles {#tiles}

[Tiles](/guide/tiles) show several conversations at once, each with its own header and message box. Touch and hold a channel or private conversation in the sidebar or the tabs and choose **Open in New Tile**.

::: device iphone
iPhone shows two: one above the other upright, side by side in landscape. When the keyboard comes up, the tile you're typing in grows and the other folds to its header, with what's unread there; tap it to switch, and the keyboard stays up.
:::

::: device ipad
iPad shows up to four, side by side, stacked or in a grid. Each tile's header has a **Tile** button (a square split in four) with its menu: **Close Tile**, **Split Right**, **Split Down**, **Swap With**, **Move Beside**, the arrangements and **Untile**. You can also drag a sidebar row or a tab onto a tile: touch and hold it until it lifts, then move it. In a narrow window, one tile shows at a time.
:::

Tap anywhere in a tile to make it the one you type in. With a keyboard, <kbd>⌘[</kbd> and <kbd>⌘]</kbd> go from tile to tile, and <kbd>⌘1</kbd>–<kbd>⌘6</kbd> go straight to one.

## The Wide Layout on iPad <Badge text="iPad" /> {#ipad}

On iPad, the sidebar, the conversation and the member list sit side by side, as on the Mac (and so they do on the biggest iPhones held sideways). The **people** button in the title bar shows or hides the member list, and dragging its edge makes it wider or narrower. In a window under 1,120 points wide, such as an iPad held upright, showing the member list steps the sidebar back to its rail under the conversation, so the conversation keeps its room ([Window Sizes](/guide/window-sizes)): tap the rail's sidebar button to bring the sidebar back, which hides the member list. Where there's no room for the member list even beside the rail, as at the largest [text sizes](/guide/accessibility#text-size), it starts hidden. See [When There's No Room for Both Lists](/guide/member-list#no-room).

**Settings → Layout → iPad** has two choices:

- **Sidebar:** **Tree**, the Mac's sidebar, which collapses to a rail, or **Rail and Channels**.
- **Panes:** **Edge to Edge** runs the sidebar and the member list from the top of the screen to the bottom, as on the Mac. **Floating** makes them rounded panels a little in from the edges.

In settings.json these are [`sidebar.wideStyle`](/reference/settings#sidebar.wideStyle) (`"tree"` or `"railAndChannels"`) and [`navigation.panes`](/reference/settings#navigation.panes) (`"edgeToEdge"` or `"floating"`).

**Row height**, under **Sidebar** in **Settings → Layout**, sets how tall the rows of the sidebar and the member list are on iPhone and iPad, from 32 to 60 points. They're 32 points by default, which fits the most on the screen. If they're hard to tap, make them taller: 44 points is Apple's guideline for something you tap, as the note under the setting says. Each network's name is three quarters of a row tall, and the space between networks shrinks and grows with the rows. At the larger text sizes, rows still grow with the text. In settings.json it's [`sidebar.touchRowHeight`](/reference/settings#sidebar.touchRowHeight), kept apart from the Mac's [`sidebar.rowHeight`](/reference/settings#sidebar.rowHeight), so a Mac and an iPad that [sync their layout](/guide/icloud-sync) each keep their own.

### The Rail {#rail}

Tap the sidebar button at the top of the sidebar and it collapses to [the rail](/guide/the-window#the-rail): a circle for each network and a tile for each channel, with **+** and the gear at the bottom. **Swipe right on the rail** and the whole sidebar floats over the conversation without changing the layout. Pick a conversation, tap outside it or swipe it back to the left, and it tucks away again. With a trackpad or mouse, resting the pointer on the rail floats it too, as on a Mac.

<Screenshot device="ipad" src="/screenshots/ios/ipad-rail.webp" alt="Vela on iPad with the sidebar collapsed to a thin rail of network circles and channel tiles beside the conversation" caption="The sidebar collapsed to a rail." />

### Rail and Channels {#rail-and-channels}

**Rail and Channels** keeps your networks' icons in a rail, with one network's channels and private conversations beside it. They're the channels of the network you're in, until you tap another network to see its own. Drag the channels' edge to make them wider or narrower.

<Screenshot device="ipad" src="/screenshots/ios/ipad-rail-and-channels.webp" alt="Vela on iPad with Rail and Channels: a rail of network icons, the selected network's channels beside it, then the conversation and the member list" caption="Rail and Channels." />

### Floating Panes {#floating}

<Screenshot device="ipad" src="/screenshots/ios/ipad-floating.webp" alt="Vela on iPad with Floating panes: the sidebar and the member list as rounded panels a little in from the screen's edges, over the window's color" caption="Floating panes." />

## When the Screen Changes Shape {#narrow-windows}

Vela arranges itself for the room it has, and rearranges as you turn your iPhone or iPad, or resize a window beside another app:

- **iPhone** uses the iPhone layout upright: the conversation fills the screen, and the sidebar and members are panels. Most iPhones keep it when held sideways. The biggest ones, such as the Pro Max models, switch to the [wide layout](#ipad) sideways, with the sidebar, the conversation and the member list side by side, and switch back when upright. To keep Vela one way round, see [Keep Vela Upright or Sideways](#rotate).
- **iPad** uses the wide layout. In a window under 640 points wide, beside another app or in a small Stage Manager window, it uses the iPhone layout, with the same settings ([The Sidebar and Members on iPhone](#iphone-panels)). So it does with the Sidebar layout at the accessibility text sizes, where the same window counts as narrower: held upright, and at the larger sizes sideways too ([Window Sizes](/guide/window-sizes#sizes)).
- **Showing the member list** steps the sidebar back to its rail in a window under 1,120 points wide (an iPad held upright, or the biggest iPhones held sideways), and the list starts hidden where there's no room for it even then. See [When There's No Room for Both Lists](/guide/member-list#no-room).
- **Columns becomes Modern** where its columns would squeeze the messages: on an iPhone held upright, in a narrow iPad window, or in a narrow tile. A card says so, with **Keep Columns**. See [The Card](/guide/window-sizes#the-card).
- **On an iPhone held sideways,** which is short as well as wide, Comfortable density becomes Standard, so more messages fit.
- **Tabs in the title bar** move under it, or wherever you choose, while fewer than three fit there, as on an iPhone held upright. See [When Tabs Don't Fit](/guide/tab-stacks#when-tabs-dont-fit).
- **Tiles** stack upright and sit side by side sideways on iPhone. When there isn't room for each, they fold to the one you're in, with "2 of 2" in its header. That happens at the accessibility text sizes, in a narrow iPad window, and can happen beside both lists on a big iPhone held sideways. See [When the Tiles Don't Fit](/guide/tiles#folding).

Through all of it, each conversation keeps your place. One following the newest messages goes on following them. One you've scrolled up in keeps the message at the top where it is, with **Jump to Present** there to take you back down, and so does a tile folded away when it comes back.

Turn back, or make the window wider, and the layout is back as it was. A turn lays the conversation out in the style it had, and a new message style comes in once the turn is over. Your text size stays as you set it at any size. To choose the message style, density or window layout for each size, use **By Window Size** in **Settings → Messages** and **Settings → Layout**: see [Window Sizes](/guide/window-sizes). To keep yours at every size, turn off its first row, **Fit layouts to the window** ([Keep Your Layout at Every Size](/guide/window-sizes#turn-it-off)).

### Keep Vela Upright or Sideways <Badge text="iPhone" /> {#rotate}

Some layouts suit a small iPhone better one way round. **Rotate**, first under **Settings → Layout → iPhone and Narrow Windows**, chooses whether Vela turns when your iPhone does:

- **With the iPhone** (the default) turns Vela as you turn your iPhone: upright, or on either side.
- **Upright Only** keeps Vela upright however you hold your iPhone.
- **Sideways Only** keeps it on its side, either way round, however you hold your iPhone.

Choose **Upright Only** or **Sideways Only** while Vela is the other way round and it turns at once. Choose **With the iPhone** again and it turns to the way you're holding your iPhone. Each iPhone keeps its own choice, as it keeps the rest of its layout unless you [sync the layout](/guide/icloud-sync#settings-that-sync). iPad has no **Rotate**, since an iPad window can't lock its rotation; to keep your whole iPhone or iPad one way round, use **Rotation Lock** in Control Center.

In settings.json it's [`navigation.rotation`](/reference/settings#navigation.rotation) (`"withDevice"`, `"upright"` or `"sideways"`). In [Search or Commands](/guide/command-palette#change-a-setting), it's **Layout: Rotate on iPhone…**.

## Touch and Hold {#touch-and-hold}

Touching and holding opens the menu a right-click opens on a Mac.

The actions people use most are buttons in a row at the top of each menu, near your finger. At the accessibility text sizes they're the first items of the list instead.

**A message** offers your five most-used reactions, with **More Reactions** for the whole picker, then **Reply**, **Copy Text** and **Select Text** as buttons, and **Translate** for a message in another language. A message with a link adds **Open Link**, **Copy Link** and **Share Link…** (with several links, **Open Link** and **Copy Link** list them). The sender's items are in a menu named after them, such as **wren**, with everything in the [user menu](/guide/user-menu). Someone else's message also has **Report Message…**, **Hide Messages Like This…** and **Ignore wren** (see [Report, Ignore & Hide](/guide/report-and-hide)), and one of your own can have **Delete Message**, where the server allows it.

<Screenshot device="iphone" src="/screenshots/ios/iphone-message-menu.webp" alt="A message lifted over the dimmed conversation on iPhone, with a row of five reaction emoji above a menu: Reply, Copy Text and Select Text as buttons in a row, then the sender's name, Hide Messages Like This, Ignore and Report" caption="Touch and hold a message." />

**Select Text** opens the message on its own, with who sent it and when at the top. Select any part of it there, then copy it, look it up, translate it or share it from the menu that appears.

**A channel, conversation or network,** in the sidebar, the rail, the tabs or the tab overview, has the menu the Mac's sidebar has. For a channel or conversation, **Mark as Read**, **Mute** and [Catch Me Up](/guide/apple-intelligence#catch-me-up) are the buttons at the top, then [Recap](/guide/recap), **Open in New Tile** (see [Tiles](#tiles)) and the channel's link. Inline media and translation are under **Options**, its place in the list is under **Move**, and leaving, removing or closing it comes last. A network's buttons are **Disconnect**, **Reconnect** and **Channels…**, and **Edit Network…** is near the end. **A person** in the member list has their [user menu](/guide/user-menu), with **Message**, **Mention** and **Whois** at the top. Link previews, images and GIFs have menus of their own: see [Inline Media](/guide/inline-media).

## Scrolling, Typing and Rearranging {#scrolling}

- **Drag the messages down** to put the keyboard away.
- **The keyboard comes up** when you tap the message box, or choose **Reply** or **Mention**. Switching conversations doesn't bring it up, so it doesn't cover the messages you came to read.
- **A row of suggestions** over the message box completes nicks, `#channels`, `/commands` and `:emoji:` as you type, in place of the Mac's <kbd>Tab</kbd>. A nick you pick shows in bold, in that person's nick color. When there are more than fit, swipe along it for the rest. See [Tab Completion](/guide/sending-messages#tab-completion).
- **To move a channel or a network,** touch and hold it and choose **Move → Move Up** or **Move Down** (**Move Left** and **Move Right** with tabs), or **Move Network Up** and **Move Network Down**. A drag on the list scrolls it rather than moving what's under your finger. To arrange several networks at once, go to **Settings → Networks**, touch and hold a network and drag it up or down; the others make room as you go. The order is the same everywhere: see [Arranging networks and channels](/guide/the-window#arranging-networks-and-channels).

## Settings {#settings}

Tap the gear at the bottom of the sidebar or the rail, or with [tabs](#tabs) or in [Focus](#focus), the gear at the end of the [title bar](#title-bar) (and of Discover's header). Settings opens over the conversation, with a list of the same panes as the Mac's, except **Updates**: the App Store updates Vela. The Mac's **Integrations** is **Siri & Spotlight**. **About Vela**, at the end, has Vela's version and credits, and **What's New** there opens over Settings. **Done** closes it, or <kbd>⌘W</kbd> with a keyboard.

<Screenshot device="iphone" src="/screenshots/ios/iphone-settings.webp" alt="Settings on iPhone: Set Up Vela… and Customize Appearance… at the top, then a list of panes, Presets, Appearance, Layout, Messages, Media, Accessibility, Networks, Notifications and the rest, with Done at the top right" caption="Settings, from the gear." />

You can also touch and hold the conversation's name and choose **Settings…**. When the title bar's buttons have folded into **More**, **Settings…** is the first thing in it. With a keyboard, it's <kbd>⌘,</kbd>.

## When You Leave Vela {#background}

iOS gives an app only a short while in the background. When you switch to another app or lock the screen, Vela keeps going for about 25 seconds, so a quick look at something else doesn't drop you from every channel. Then iOS suspends it, and nothing in Vela runs until you come back.

With **Keep connections open in the background** on, as it is by default, Vela's connections stay open while it's suspended. When you come back, it checks each one at once, with a `PING`. If the server answers, you carry on where you were: no reconnecting, no rejoining, and what was said meanwhile comes in. If it doesn't answer within about 10 seconds, or the connection closed while Vela was away, Vela connects again. A suspended Vela can't answer the server's own checks, so after a few minutes the server lets it go: people in your channels see you as still there until then, and then see you leave with a ping timeout. Through a [bouncer](/guide/bouncers#why-a-bouncer), only Vela's connection to the bouncer closes.

With the setting off, in **Settings → Networks → Connection** ([`connection.keepOpenInBackground`](/reference/settings#connection.keepOpenInBackground)), Vela leaves IRC politely after those 25 seconds instead, saying goodbye to each network ("Vela went to the background"), and connects again as soon as you come back.

What's said after a connection closes reaches Vela only if a bouncer, or a server with chat history, keeps it. With one, Vela catches up as it reconnects, and the New line shows where you stopped. Without one, each channel says how long Vela was away ("Reconnected after 2 minutes; messages from then may be missing"). Either way, Vela rejoins your channels [quietly](/guide/joining-channels#join-automatically). Vela has no push notifications, so it notifies you only while it's open or in those seconds after you leave: what came in while it was suspended counts as unread and goes in [Activity](/guide/activity), without banners. See [Notifications](/guide/notifications#iphone-and-ipad).

## Files {#files}

Where the Mac uses Finder, iPhone and iPad use the Files app:

- **Themes:** **Settings → Appearance → Add Themes → Import Theme…** picks Vela or VS Code themes (`.json`) or a VS Code extension (`.vsix`). See [Your Own Themes](/customize/themes#your-own-themes).
- **Client certificates:** **Import .p12…** in a network's **Authentication**, for **SASL EXTERNAL**. See [Authentication](/guide/adding-a-network#authentication).
- **Chat logs:** in **On My iPhone** (or **On My iPad**) **› Vela › Logs**. **Show in Files**, in **Settings → Messages → Chat Logs**, opens the folder. See [Chat Logs](/guide/chat-logs).
- **Recaps:** **Share** sends one as Markdown to Files, Notes, Mail or anywhere else. See [Recap](/guide/recap).

## The Home Screen Icon {#app-icon}

Choose Vela's icon in **Settings → Appearance → App Icon**: the same six as the Mac's Dock icons, each following your Home Screen's Dark, Clear and Tinted styles. See [App Icon](/customize/app-icon). Its badge counts what you haven't read, as the Dock's does: see [The Badge](/guide/notifications#dock-badge).

## iPad with a Keyboard <Badge text="iPad" /> {#keyboard}

With a keyboard, iPad has Vela's menus in its menu bar (**File**, **Edit**, **View**, **Theme**, **Go**, **Network** and the rest) and the same keyboard shortcuts as the Mac: hold <kbd>⌘</kbd> to see them. <kbd>⌘P</kbd> goes to any conversation, <kbd>⇧⌘P</kbd> opens the commands in [Search or Commands](/guide/command-palette#search-or-commands) (after a command, the keys go back to the message box), <kbd>⌘,</kbd> opens Settings, and <kbd>F6</kbd> moves between the sidebar, the messages, the message box and the member list.

In the message box, <kbd>Return</kbd> sends, <kbd>⇧Return</kbd> starts a new line, <kbd>Tab</kbd> completes and <kbd>↑</kbd> brings back what you sent, as on the Mac. The keys stay there as you go to another conversation, with <kbd>⌥⌘↓</kbd> or <kbd>⌘1</kbd>–<kbd>⌘9</kbd>, say. While a sheet such as Settings, a Recap or Find Channels is open, the keys are the sheet's, so its own shortcuts work (<kbd>Esc</kbd> closes a Recap, say), and closing it gives them back to where they were, such as the message box or the messages. Meanwhile the menu's commands for the conversation behind the sheet, such as <kbd>⌘P</kbd>, <kbd>⇧⌘]</kbd> and <kbd>⌥⌘2</kbd>, wait for it to close. See [Keyboard Shortcuts](/reference/keyboard-shortcuts#iphone-and-ipad) for the ones that differ.
