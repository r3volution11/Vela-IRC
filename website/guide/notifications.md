---
title: Notifications & Highlights
description: How Vela notifies you about mentions, replies and private messages, highlight words, muting channels, the badge on the Dock or app icon, and the Dock's offline mark and bouncing.
---

# Notifications & Highlights

::: device touch
On iPhone and iPad, Vela notifies you while it's open, and for about 25 seconds after you leave it: it has no push notifications. See [On iPhone and iPad](#iphone-and-ipad).
:::

## What Counts as a Highlight

A message **highlights** you when it contains your current nickname, or one of your **highlight words**, as a whole word. Matching ignores case and treats the characters IRC allows in nicks as part of a word, so `doug` matches "doug: hi" and "thanks Doug!" but not "dougie" or "doug_away".

Add highlight words in two places:

- **Settings → Notifications → Highlight Words** apply on every network. Type one in **Add a word or phrase** and <Device mac>press <kbd>Return</kbd> or click **+**</Device><Device touch>tap **+**</Device>. To take one out, <Device mac>click</Device><Device touch>tap</Device> it, then **−**.
- A network's own **Highlight Words** (<Device mac>right-click</Device><Device touch>touch and hold</Device> the network and choose **Edit Network…**) apply only there.

Changes to your highlight words apply right away, on networks you're already connected to as well.

Highlighted messages get a tinted background and an accent bar in the conversation, and the channel's name turns the accent color in the sidebar, with a badge counting mentions. Every mention in a channel also goes in [Activity](/guide/activity), unless you were looking at that channel when it came in.

### Replies to You {#replies}

A reply to one of your messages counts as a mention too, even when it doesn't say your nick. It posts a notification, counts in the channel's mention badge and the [<Device mac>Dock icon's</Device><Device touch>app icon's</Device> badge](#dock-badge), gets the mention highlight in the conversation and goes in [Activity](/guide/activity).

It needs a server or bouncer that supports IRCv3 replies (`+draft/reply`) and message IDs. Vela recognizes a reply to you when your original message is still loaded in the channel. See [Replies](/guide/reactions-replies-typing#replies).

To count only your nick and highlight words, turn off **Count replies to you as mentions** in **Settings → Notifications**. In settings.json it's [`highlight.replies`](/reference/settings#highlight.replies), on by default.

## Notifications

Vela posts a notification for:

- **Highlights**, when someone mentions you.
- **Private messages**, every message in a one-to-one conversation.

You don't get notified about the conversation you're looking at while Vela is in front, or with [tiles](/guide/tiles), any conversation in a tile on screen. <Device mac>Click</Device><Device touch>Tap</Device> a notification to jump straight to its message in the conversation.<Device mac> If you closed Vela's window, it opens again.</Device> The first time Vela has something to tell you, <Device mac>macOS</Device><Device iphone>iOS</Device><Device ipad>iPadOS</Device> asks whether to allow notifications.

Turn either kind off, or turn off **Play a sound**, in **Settings → Notifications**. Turning off **Highlights** stops the banners only: mentions still count in badges and go in [Activity](/guide/activity).

::: device mac
Banner style, lock screen previews and Focus filters are up to macOS: **Open Notification Settings…**, at the end of **Settings → Notifications**, opens them in System Settings.
:::

::: device touch
Banner style, lock screen previews and Focus filters are up to the system: **Open Notification Settings…**, at the end of Vela's **Settings → Notifications**, opens Vela's page in the Settings app.
:::

Missed a banner, or dismissed it too soon? The bell in the channel's title bar opens [Activity](/guide/activity)<Device mac> (<kbd>⇧⌘A</kbd>)</Device>, a list of your mentions in every channel. <Device mac>Click</Device><Device touch>Tap</Device> one to go to its message.

On <Device mac>macOS 27</Device><Device iphone>iOS 27</Device><Device ipad>iPadOS 27</Device> and later, you can ask Siri to "reply to this" while a notification from Vela is showing. See [Siri, Shortcuts & Spotlight](/guide/siri-shortcuts#macos-27).

## On iPhone and iPad <Badge text="iPhone & iPad" /> {#iphone-and-ipad}

Vela has no push notifications. It connects to IRC itself, from your iPhone or iPad, and no server of Vela's listens to your channels for it, so it can only notify you while it's connected:

- **The first mention or private message asks** whether Vela may send you notifications. If you said no, turn them on in **Settings → Apps → Vela → Notifications**, in <Device iphone>iOS</Device><Device ipad>iPadOS</Device>'s own Settings.
- **While Vela is open,** notifications work as on a Mac, except for the conversation in front of you.
- **For about 25 seconds after you leave it,** by switching apps or locking the screen, Vela keeps going and still notifies you. Then iOS suspends it until you come back. See [When You Leave Vela](/guide/getting-around#background).
- **What's said while it's suspended** comes in when you're back, if Vela's connection lasted (it usually does for a few minutes), and otherwise only through a [bouncer](/guide/bouncers#why-a-bouncer), or a server with chat history. Either way, Vela fills in what you missed: mentions go in [Activity](/guide/activity) and count in the app icon's [badge](#dock-badge), without banners or sounds for old messages.

## Muting a Channel

<Device mac>Right-click</Device><Device touch>Touch and hold</Device> a channel or conversation<Device touch> in the sidebar or the tabs</Device> and choose **Mute**. A muted channel:

- doesn't count toward unread totals, and shows a **bell with a slash** instead of an unread count;
- doesn't notify you, **except when someone mentions you**. Mentions always get through, and go in [Activity](/guide/activity);
- never counts toward the [<Device mac>Dock icon's</Device><Device touch>app icon's</Device> badge](#dock-badge)<Device mac> and never bounces the Dock icon</Device>, mentions included.

Choose **Unmute** to undo it.

## Unread Counts

- The sidebar and tabs show how many messages you haven't read in each channel, and a separate accent-colored badge for mentions and private messages.
- Messages a [bouncer](/guide/bouncers) replays when Vela connects count too, in these badges and the <Device mac>Dock icon's</Device><Device touch>app icon's</Device>, when they're newer than where you stopped reading. They're counted quietly: no banners, sounds<Device mac> or Dock bounces</Device> for old messages. Mentions among them go in [Activity](/guide/activity), so you can find them.
- The <Device mac>Dock icon</Device><Device touch>app icon on your Home Screen</Device> shows a badge too: see [The Badge](#dock-badge).
- **Mark as Read** (<Device mac>right-click</Device><Device touch>touch and hold</Device> a channel) clears one channel.
- **Mark All as Read** clears them all. <Device mac>It's in the **Go** menu and [Search or Commands](/guide/command-palette#run-a-command).</Device><Device iphone>It's in [Search or Commands](/guide/command-palette#run-a-command): touch and hold the conversation's name and choose **Commands…**.</Device><Device ipad>It's in [Search or Commands](/guide/command-palette#run-a-command) (touch and hold the conversation's name and choose **Commands…**), and with a keyboard, in the **Go** menu.</Device>
- Ask Siri "Check my Vela mentions" to hear where you're mentioned, or run **Check Mentions** in [Shortcuts](/guide/siri-shortcuts#shortcuts).
- <Device touch>With a keyboard, </Device><kbd>⌥⇧⌘↓</kbd> jumps to the next channel with unread messages, and <kbd>⌥⇧⌘↑</kbd> to the previous one.

Prefer a calmer sidebar? Turn off **Settings → Layout → Unread counts** and channels show a small dot instead of a number (accent-colored for mentions).

## The Dock and Home Screen Icon {#dock}

::: device mac
Vela's Dock icon can show a badge counting what you haven't read, a mark when a network goes offline, and bounce when someone wants you. Choose all of it in **Settings → Notifications → Dock**.
:::

::: device touch
Vela's app icon has a badge counting what you haven't read, on the Home Screen and in the App Library. Choose what it counts in **Settings → Notifications → App Icon Badge**. The Mac's offline mark and bouncing aren't on iPhone and iPad.
:::

<Screenshot src="/screenshots/settings-dock.webp" devices="mac" alt="Settings → Notifications: the Dock section, with the badge switch on, Count set to Mentions and highlight words and Private messages, Style set to 99+, the offline mark switch on beside a small Vela icon wearing the amber mark, and Bounce the Dock icon set to Off, then the Highlight words section" caption="The Dock section of Settings → Notifications." />

### The Badge {#dock-badge}

<Device mac>**Show a badge on the Dock icon**</Device><Device touch>**Show a badge on the app icon**</Device> is on by default. Choose any combination of what it counts:

- **Mentions and highlight words:** unread channel messages that say your nick or one of your [highlight words](#what-counts-as-a-highlight).
- **Private messages:** unread messages in your one-to-one conversations.
- **All channel messages:** every unread message in your channels.

The badge shows the total of what you check, counting each message once: a mention is one of its channel's messages, so with both **Mentions** and **All channel messages** checked it still counts once. Only messages count: actions (`/me`) and notices do, while joins, parts, nick changes and other events never do. [Muted](#muting-a-channel) channels and conversations never count, mentions included.

The default, **Mentions and highlight words** plus **Private messages**, is what Vela has always counted.

::: device mac
**Style** sets how the count reads:

- **99+** (the default): the number, up to 99, then "99+".
- **Exact:** the exact number, however large.
- **Dot:** a dot (•) instead of a number, so you know something's waiting without counting it.
:::

::: device touch
The app icon's badge is always the number. It shows once notifications are allowed for Vela, which Vela asks for with its first notification.
:::

Turn the badge off or on from [Search or Commands](/guide/command-palette#run-a-command) too, with **Notifications: Show Dock Badge**<Device touch> (on iPhone and iPad, it's the app icon's)</Device>.

::: tip Badge not showing?
<Device mac>macOS can hide app badges. If Vela's never appears, check that **Badge application icon** is on for Vela in **System Settings → Notifications**.</Device><Device touch>The badge needs notifications allowed for Vela. If it never appears, check that **Badges** is on for Vela in the Settings app's **Notifications**: **Open Notification Settings…**, in Vela's **Settings → Notifications**, takes you there.</Device>
:::

### When a Network Is Offline <Badge text="Mac" /> {#offline}

When a network drops and isn't back within about 10 seconds, Vela draws a small **amber mark** with an unplugged cable on the bottom-left corner of its Dock icon, opposite the badge. It goes away as soon as every network is connected again.

It's for networks Vela should be connected to: ones that connect automatically, or that you connected since Vela started. It shows while Vela waits to reconnect, too. Networks you disconnect yourself, and networks you remove, never count, and neither does quitting or putting your Mac to sleep. The 10-second wait means a quick reconnect never shows it. Networks on a [bouncer](/guide/bouncers) count by their own connection to the bouncer.

The mark works with any [Dock icon](/customize/app-icon) you choose. Turn it off with **Show when a network is offline**.

### Bouncing <Badge text="Mac" /> {#bounce}

Vela can bounce its Dock icon when a message comes in while it's in the background. It's off by default. Choose **Bounce the Dock icon**:

- **Off** (the default).
- **Once:** one bounce for each message.
- **Until you switch to Vela:** keeps bouncing until you come back.

**Bounce for** chooses which messages: **Mentions and highlight words**, **Private messages**, or both. Switching to Vela stops the bouncing, and muted channels and conversations never bounce the icon.

### In settings.json {#dock-settings-json}

The Dock settings are in [settings.json](/customize/settings-json) under `dock.`:

```jsonc
{
    // Show the badge, and what it counts: any of "mentions", "privateMessages", "channels"
    "dock.showBadge": true,
    "dock.badgeCounts": ["mentions", "privateMessages"],
    // "capped" (99+), "exact" or "dot"
    "dock.badgeStyle": "capped",
    // The amber mark while a network is offline
    "dock.showOffline": true,
    // "off", "once" or "untilActive", for any of "mentions", "privateMessages"
    "dock.bounce": "off",
    "dock.bounceFor": ["mentions", "privateMessages"]
}
```

See [`dock.showBadge`](/reference/settings#dock.showBadge) and the rest in the settings reference. On iPhone and iPad, only `dock.showBadge` and `dock.badgeCounts` apply, to the app icon.
