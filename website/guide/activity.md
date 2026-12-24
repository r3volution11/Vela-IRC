---
title: Activity
description: Activity lists every time someone in a channel said your nick or a highlight word, or replied to you, so you can jump to the message behind a notification.
covers: [notifications, history-and-logs]
---

# Activity

**Activity** is a list of the times someone in a channel mentioned you while you weren't looking: they said your nick or one of your [highlight words](/guide/notifications#what-counts-as-a-highlight), or replied to one of your messages. It's behind the **bell** in the channel's title bar, which counts the ones you haven't read.

It's for finding the message behind a notification. <Device mac>Click</Device><Device touch>Tap</Device> an entry and Vela takes you to that message in its channel.

<Screenshot src="/screenshots/activity.webp" alt="Vela's window in Vela Night with Activity open under the bell, which shows 2: a timeline of mentions from #vela, #ergo and #debian, newest first, with unread dots, nicks in their colors, the matched nick or word emphasized, a reply marked Replied, the Unread and All filter at the top and Mark All Read and Clear All at the bottom" alt-iphone="Activity open under the bell on iPhone, over the conversation: a timeline of mentions, newest first, with unread dots, nicks in their colors and the matched nick or word emphasized, the Unread and All filter at the top and Mark All Read and Clear All at the bottom" alt-ipad="Activity open under the bell on iPad: a timeline of mentions, newest first, with unread dots, nicks in their colors and the matched nick or word emphasized, the Unread and All filter at the top and Mark All Read and Clear All at the bottom" caption="Activity, open from the bell in the channel header." />

## What's in It {#what-counts}

Activity records a message in a channel when you weren't looking at that channel and the message:

- says your nick;
- says one of your highlight words, from **Settings → Notifications → Highlight Words** or the network's own (see [Highlight words](/guide/adding-a-network#highlight-words-and-ignore-list));
- replies to one of your messages, on servers that support replies (see [Replies count as mentions](#replies)).

A mention that arrives while you're looking at its channel isn't recorded: you've seen it. With [tiles](/guide/tiles), every tile on screen counts.

These are recorded too:

- **Mentions a bouncer replays.** When a [bouncer](/guide/bouncers), or a server with chat history, replays what you missed, mentions newer than where you stopped reading go in Activity. Replayed messages still don't post banners or play sounds, so Activity is where you find them.<Device touch> On iPhone and iPad, that's how you find what was said while Vela was [away](/guide/notifications#iphone-and-ipad).</Device>
- **Mentions in muted channels.** Mentions already get through a [mute](/guide/notifications#muting-a-channel) to notify you, and they go in Activity too.
- **Mentions with banners turned off.** **Highlights** in **Settings → Notifications** ([`notifications.highlights`](/reference/settings#notifications.highlights)) only turns the banners on or off. Activity records mentions either way.

What isn't in Activity:

- **Private messages.** Each conversation has its own badge in the sidebar and tabs.
- **Kicks and other events.**

## The Bell {#bell}

The bell is in the channel's title bar, beside the member list button, with a count of the entries you haven't read. It's there in every layout: the sidebar or the rail, tabs on top, at the bottom or in the title bar, and [Focus](/guide/presets#focus). It's there with no channel selected, too.

To open Activity:

::: device mac
- click the bell;
- choose **Go → Activity** (<kbd>⇧⌘A</kbd>), which also closes it;
- or open [Search or Commands](/guide/command-palette#run-a-command) (<kbd>⇧⌘P</kbd>) and type "activity" for **Activity**, **Mark All Activity as Read** and **Clear Activity**.
:::

::: device iphone
- tap the bell: Activity opens under it, over the conversation;
- or open [Search or Commands](/guide/command-palette#run-a-command) (touch and hold the conversation's name and choose **Commands…**) and type "activity" for **Activity**, **Mark All Activity as Read** and **Clear Activity**.

When the title bar's buttons fold into a **More** menu (with big text, or a long channel name), **Activity** is in it, with its count, and a dot on the **More** button says there's something new. Activity then opens at the top of the screen.

With a keyboard, <kbd>⇧⌘A</kbd> opens and closes it.
:::

::: device ipad
- tap the bell: Activity opens under it;
- with a keyboard, choose **Go → Activity** in the menu bar, or press <kbd>⇧⌘A</kbd>, which also closes it;
- or open [Search or Commands](/guide/command-palette#run-a-command) (touch and hold the conversation's name and choose **Commands…**, or press <kbd>⇧⌘P</kbd>) and type "activity" for **Activity**, **Mark All Activity as Read** and **Clear Activity**.

In a window too narrow for the title bar's buttons, they fold into a **More** menu, as on iPhone: **Activity** is in it, with its count, and a dot on **More** says there's something new.
:::

<DeviceVideo name="activity" alt="The bell in the title bar shows 2. Tapping it opens Activity, a list of mentions newest first; tapping an entry switches to its channel, scrolls to the message and flashes it." />

The bell's count is drawn in your theme's `activity.badgeBackground` and `activity.badgeForeground` colors, which match the sidebar's mention badge unless your theme sets them. See [Theme tokens](/reference/theme-tokens).

## Go to a Message {#open}

Activity is a timeline, newest first. Each entry shows:

- a dot while it's unread;
- who said it, and where, as `#channel · Network`;
- when;
- two lines of the message, with your nick or the highlight word that matched emphasized.

A reply says **Replied:**, with a reply arrow.

<Device mac>**Click an entry**</Device><Device touch>**Tap an entry**</Device> to open it. Vela switches to its channel, scrolls to the message and flashes it, loading older history first if it needs to. Opening an entry marks it read.

## Unread or All {#filter}

The **Unread / All** filter shows just the entries you haven't read, or every entry.

## Read and Unread {#read}

- **Reading the channel marks its entries read.** That happens at the same moment the channel's mention badge clears, so catching up in the channel catches up Activity too.
- **Opening an entry** marks it read.
- <Device mac>**Right-click an entry**</Device><Device touch>**Touch and hold an entry**</Device> for **Mark as Read** (or **Mark as Unread**), **Copy Message** and **Remove**.
- **Mark All Read**, at the bottom, marks every entry read.
- **Recap…**, at the bottom too, opens a [Recap](/guide/recap) of every network since your first unread message: what was said around your mentions, and the rest. It's there while **Recap** is on in **Settings → Intelligence**.
- **Clear All**, beside it, empties Activity. It asks first, right there: the button becomes **Clear All?** for a few seconds, and <Device mac>clicking</Device><Device touch>tapping</Device> it again clears the list. **Clear Activity** in Search or Commands clears without asking.

::: device mac
- **Changed your mind?** **Edit → Undo** (<kbd>⌘Z</kbd>) puts back what **Clear All**, **Clear Activity** or **Remove** took out, read or unread as it was, and **Redo** (<kbd>⇧⌘Z</kbd>) takes it out again. It works with Activity open, too.
:::

::: device touch
- **Changed your mind?** Tap **Undo** in the notice that shows for a few seconds after **Clear All**, **Clear Activity** or **Remove**, in the list while it's open, to put back what they took out, read or unread as it was. With the on-screen keyboard down, you can also swipe left with three fingers, or shake your <Device iphone>iPhone</Device><Device ipad>iPad</Device> (with **Shake to Undo** on, in **Settings → Accessibility → Touch**), or press <kbd>⌘Z</kbd> with a keyboard; <kbd>⇧⌘Z</kbd> takes it out again. With VoiceOver, the notice stays while VoiceOver is on it.
:::

## How Long Mentions Stay {#expiry}

Activity is about what's recent, so mentions leave on their own:

- **A mention you've read** goes **3 days** after you read it: by opening it, reading its channel or marking it read. The clock starts when you read it, not when it was said, so an old mention you've only just seen doesn't vanish at once.
- **A mention you haven't read** goes **30 days** after it was said, so nothing stays forever.

Change either in **Settings → Notifications → Activity**, with **Keep read mentions** and **Keep unread mentions**: 1 hour, 1 day, 3 days, 1 week, 30 days or forever. A shorter time applies at once. In settings.json they're [`activity.keepRead`](/reference/settings#activity.keepRead) and [`activity.keepUnread`](/reference/settings#activity.keepUnread).

Marking a read mention unread stops its clock, until you read it again.

## From the Keyboard {#keyboard}

<Device touch>With a keyboard on iPhone or iPad, Activity's keys are the Mac's.</Device>

| Action | Shortcut |
| --- | --- |
| Open or close Activity<Device mac ipad> (**Go → Activity**)</Device> | <kbd>⇧⌘A</kbd> |
| Move through the entries | <kbd>↑</kbd> <kbd>↓</kbd> |
| Jump to the top or bottom | <kbd>Home</kbd> <kbd>End</kbd> |
| Move a page at a time | <kbd>Page Up</kbd> <kbd>Page Down</kbd> |
| Go to the message (the newest, if none is selected) | <kbd>Return</kbd> |
| Remove the entry | <kbd>Delete</kbd> |
| Undo removing or clearing<Device mac> (**Edit → Undo**)</Device> | <kbd>⌘Z</kbd> |
| Redo it | <kbd>⇧⌘Z</kbd> |
| Close Activity | <kbd>Esc</kbd> |

## Hide the Bell {#hide-the-bell}

<Device mac>Choose **View → Show Activity Button** to hide the bell, and again to bring it back, or turn off **Show Activity button** in **Settings → Notifications**.</Device><Device iphone>Turn off **Show Activity button** in **Settings → Notifications** to hide the bell, and on again to bring it back.</Device><Device ipad>Turn off **Show Activity button** in **Settings → Notifications** to hide the bell, and on again to bring it back. With a keyboard, **View → Show Activity Button** in the menu bar does it too.</Device> In settings.json it's [`activity.showButton`](/reference/settings#activity.showButton), on by default.

With the bell hidden, **Activity** in Search or Commands<Device mac>, or <kbd>⇧⌘A</kbd>,</Device><Device touch>, or <kbd>⇧⌘A</kbd> with a keyboard,</Device> still opens Activity, as a panel at the top of the <Device mac>window</Device><Device touch>screen</Device>.

## Replies Count as Mentions {#replies}

A reply to one of your messages counts as a mention, even when it doesn't say your nick. That's true everywhere, not just in Activity: it posts a notification, counts in the channel's mention badge and the <Device mac>Dock icon's</Device><Device touch>app icon's</Device> badge, and gets the mention highlight in the conversation.

It needs a server or bouncer that supports IRCv3 replies (`+draft/reply`) and message IDs. Vela recognizes a reply to you when your original message is still loaded in the channel.

To count only your nick and highlight words, turn off **Count replies to you as mentions** in **Settings → Notifications** ([`highlight.replies`](/reference/settings#highlight.replies)). See [Replies to you](/guide/notifications#replies).

## Saved With Your History {#saving}

Activity follows **Save message history**, in **Settings → Messages → History** ([`history.save`](/reference/settings#history.save)):

- **While it's on,** Activity is saved with your history, so it's still there after you quit and reopen Vela.
- **While it's off** (the default for new installs), Activity is kept in memory only while Vela runs.

Activity keeps the newest 500 entries, and [mentions leave on their own](#expiry) after a while. Saved Activity goes with your saved history:

- **Delete Saved History…** removes saved Activity too.
- **Keep messages** ([`history.retentionDays`](/reference/settings#history.retentionDays)) removes old entries along with old messages.

Entries also go when what they point to does:

- **Removing or hiding a channel**, or removing a network, removes its entries. Bringing the channel back with <Device mac>**Edit → Undo** or **File → Reopen Closed Channel** (<kbd>⇧⌘T</kbd>)</Device><Device touch>**Reopen Closed Channel**, in Search or Commands (or <kbd>⇧⌘T</kbd> with a keyboard),</Device> brings its entries back too. [Leaving a channel](/guide/joining-channels#leave-or-remove), or detaching it through a bouncer, keeps them: the channel stays in the list, dimmed, so its entries still open it.
- **A message its sender deletes** (on servers that support [message deletion](/guide/reactions-replies-typing#deleting-your-messages)) disappears from Activity.

See [Scrollback and history](/guide/messages-and-layouts#scrollback-and-history) and [Privacy](/help/privacy#what-s-stored-on-your-device).
