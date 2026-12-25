---
title: Finding Channels
description: Find IRC channels about what you're into with Discover, search with Find Channels (⌘J), see every channel on a network, and join, share, hide or report them, from public information only.
covers: [joining-channels, report-and-hide]
---

# Finding Channels

Vela helps you find channels to join in three ways: **Discover** for browsing, **Find Channels**<Device mac> (<kbd>⌘J</kbd>)</Device> for a quick search, and **All Channels** for everything a network lists. They use only public information: your networks' own channel lists, and [erkstats.info](https://erkstats.info), which counts the channels of networks across IRC. Vela keeps no list of its own and doesn't pick or promote channels.

Searching other networks is thanks to erkstats.info, which shares what it tracks through a free API that needs no key. Thank you, erkstats; see [Credits](/help/license#erkstats).

<Screenshot src="/screenshots/discover.webp" alt="Discover in Vela Night: “What are you into?” above a big search field, topic buttons such as Programming, Linux and Unix, Security and Music, and cards for the largest channels on IRC, each with its network, people and topic" alt-iphone="Discover on iPhone: “What are you into?” above the search field, topic buttons such as Programming, Linux and Unix and Security, and cards for the largest channels on IRC, one above another, each with its network, people and topic" caption="Discover, from the compass beside the sidebar button." caption-iphone="Discover on iPhone." caption-ipad="Discover on iPad." />

## Discover {#discover}

**Discover** shows channels in place of the conversation. The compass stays highlighted while it does, and choosing any conversation leaves it.

::: device mac
Click the compass at the top of the sidebar, beside the button that collapses it (on the rail, it's under that button). It's also in the sidebar's **+** menu, in **File → Discover** and in [Search or Commands](/guide/command-palette#run-a-command).
:::

::: device iphone
Swipe right on the conversation for the sidebar (or tap the sidebar button at the top left), and tap the compass at its top. With **Sidebar: Rail**, in **Settings → Layout**, the compass is at the bottom of the rail, with **+** and the gear. It's also in the **+** menu and [Search or Commands](/guide/command-palette#run-a-command).
:::

::: device ipad
Tap the compass at the top of the sidebar, beside the button that collapses it. On the collapsed rail it's under that button, and with **Rail and Channels**, in **Settings → Layout**, it's at the bottom of the rail, with **+** and the gear. It's also in the **+** menu, [Search or Commands](/guide/command-palette#run-a-command) and, with a keyboard, the menu bar's **File → Discover**.
:::

::: device touch
With tabs, the **+** at the end of the tab row has it too.
:::

<DeviceVideo name="discover" alt="Browsing Discover: opening it from the compass, choosing the Programming topic, scrolling through its channels' cards, then searching for a word and joining a channel from the results" />

- **What are you into?** Type anything: a language, a distribution, a hobby, a band. Vela searches the names and topics of your networks' channels on your device, and channels across IRC through erkstats.info.
- **Topics** such as Programming, Linux and Unix, Security, Music or Anime and Manga each search erkstats.info for their words, so what shows is what networks themselves say about their channels.
- **Largest on IRC** shows the busiest channels across the biggest networks right now, and **Busiest on Your Networks** the busiest on the networks you've added. **All Channels on** each of your networks opens its [whole list](#all-channels).
- **Each channel is a card:** <Device mac>click</Device><Device touch>tap</Device> one to [join it](#joining).
- **To go back,** <Device mac>click</Device><Device touch>tap</Device> a conversation: in the sidebar, or with tabs, in the tabs, which stay with Discover. In Focus, which has neither, Discover's header starts with **‹** and the conversation you came from<Device touch> (just **‹** at the largest text sizes)</Device>.

**On the welcome screen,** before you've added a network, the same search and topics sit under the valley picture ([Find Your People](/guide/first-launch#find-your-people)). There, the search takes the screen: <Device mac>as you start typing, or choose a topic</Device><Device touch>as you tap the search field, or choose a topic</Device>, the picture and the title slide away, the search moves to the top with **Cancel** beside it, and the channels fill the screen. A topic you chose shows in the search field as a token, with an **×** to clear it; typing replaces it. **Cancel** (or <kbd>Esc</kbd><Device touch> on a keyboard</Device>) clears the search and brings the welcome back. With Reduce Motion, things fade in place rather than slide.

## Find Channels {#find-channels}

::: device mac
**Find Channels** (<kbd>⌘J</kbd>, **File → Find Channels…**, the sidebar's **+** menu, or a network's right-click menu) is a sheet for a quick search.
:::

::: device touch
**Find Channels** is a sheet for a quick search. Open it from the **+** menu at the bottom of the sidebar, or touch and hold a network and choose **Find Channels…** (with a keyboard, <kbd>⌘J</kbd>).
:::

- Type to search channel names and topics. **On Your Networks** lists your networks' channels that match, searched on your device; **Other Networks** lists matches across IRC from erkstats.info.
- The buttons under the search field narrow it to **All**, one of your networks, or **Other Networks**.
- Before you type, it shows the busiest channels on your networks and the largest on IRC.
- <Device mac>Click</Device><Device touch>Tap</Device> a channel to [join it](#joining); Find Channels closes and the channel opens.
- **Join by Name…** joins a channel by its name, with an optional key, the way Join Channel did. A `vela://join` link opens it filled in.

<Screenshot src="/screenshots/find-channels.webp" alt="The Find Channels sheet: a search field, buttons for All, each network and Other Networks, and the busiest channels on your networks, each with its people and topic" caption="Find Channels (⌘J)." caption-iphone="Find Channels on iPhone." caption-ipad="Find Channels on iPad." />

## All Channels on a Network {#all-channels}

::: device mac
Right-click a network and choose **All Channels on …** (or **Network → All Channels…**, or **Network: All Channels on …** in the palette) to see every channel it lists. It opens in a window of its own, with columns you can sort by **Channel**, **People** or **Topic**, a filter for names and topics, and the selected channel's topic beside the list. Click a channel to select it and see its topic, with **Join**; double-click it, or press <kbd>Return</kbd>, to join it.
:::

::: device touch
Touch and hold a network and choose **All Channels on …** (or **Network: All Channels on …** in [Search or Commands](/guide/command-palette#run-a-command)) to see every channel it lists. It opens in a sheet, busiest first, with a filter for names and topics. Tap a channel to join it, and the sheet closes on it; **Done** closes it otherwise.
:::

Vela asks the network for its list once and keeps it for 15 minutes; **Refresh** asks again. A big network such as Libera.Chat lists thousands of channels in a few seconds, and some networks make you wait a minute after you connect before they'll list them.

<Screenshot src="/screenshots/channel-list.webp" alt="Channels on Libera.Chat: a table of channels with their people and topics, sorted by people, a filter field and Refresh" alt-iphone="Channels on Libera.Chat in a sheet on iPhone: a filter field, Refresh and Done at the top, then channels busiest first, each with its people and topic" alt-ipad="Channels on Libera.Chat in a sheet on iPad: a filter field, Refresh and Done at the top, then channels busiest first, each with its people and topic" caption="Every channel on a network, on a Mac." caption-iphone="Every channel on a network, on iPhone." caption-ipad="Every channel on a network, on iPad." />

## Joining {#joining}

<Device mac>Click</Device><Device touch>Tap</Device> a channel in Discover, Find Channels, the welcome screen<Device touch> or a network's list</Device> to join it: each channel is one button, with no **Join** of its own.<Device mac> In a network's list, a click selects a channel instead: double-click it, press <kbd>Return</kbd>, or click **Join** beside the list.</Device> On a network you've added, Vela joins the channel and opens it; one you're in already says **Joined**, and opens. <Device mac>Its tooltip says which.</Device> With VoiceOver, each channel reads as one button, with its network and how many people are in it, and its hint says what it does. <Device mac>Right-click</Device><Device touch>Touch and hold</Device> it for **Join** and [the rest](#hide-and-report).

A channel on a network you haven't added opens **Quick Connect** first:

- It says what the network is (how many people are on it, and its website) and how Vela connects: directly, and securely, with TLS on the port it names. For the networks Vela knows (Libera.Chat, OFTC, the Ergo testnet, Rizon, EFnet and hackint), the address, port and website are Vela's own, checked against the network's site; for others, they come from erkstats.info.
- It asks for your nickname, suggesting [Your Nickname](/guide/adding-a-network#your-nickname), or without one, the one your networks use most (or for your first,<Device mac> one from your Mac's user name</Device><Device touch> one like `vela4821`</Device>), and checks it as you type. Without Your Nickname, the one you join with becomes it.
- **I Have an Account on *network*** logs you in to your account as Vela connects, with your account and password; the password goes in your Keychain and only to that network.
- It tips you off about registering your nickname, with the network's guide and help channel when Vela knows them.
- **Connect and Join** adds the network, connects, joins the channel and opens it, saying **Connecting…** and **Joining…** as it goes. **Use a Bouncer Instead…** opens the bouncer form.

A [channel link](/guide/joining-channels#share) to a network you haven't added opens Quick Connect too, and so does an [`irc://` or `ircs://` link](/guide/joining-channels#irc-links): one without a channel says **Connect**, and shows the network's channels once you're connected. For a server Vela doesn't know, Quick Connect names the network by the server's address and says Vela doesn't know it: anyone can make a link to any server, so check the address is the one you expect before you <Device mac>click</Device><Device touch>tap</Device> **Connect and Join**.

If it can't join (your nickname is taken, the network didn't accept your account and password, the channel wants a registered nickname, you're banned, it's invite-only, the network can't be reached, or it doesn't answer in 20 seconds), it says why and what to do: choose another nickname and **Try Again**, **Edit Network…**, **Open Website** or **Close**. The network stays in your networks either way. See [Join with Quick Connect](/guide/first-launch#quick-connect), where the welcome screen uses it too.

You can change the network afterwards in **Settings → Networks**.

## Share, Hide and Report {#hide-and-report}

<Device mac>Right-click</Device><Device touch>Touch and hold</Device> a channel in Discover, Find Channels or a network's list for **Copy Link**<Device touch>, **Share…**</Device>, **Show on erkstats.info**, **Hide This Channel** and **Report…**.

- **Copy Link** copies the channel's link, such as `https://velairc.app/join/?server=irc.libera.chat&channel=%23python`. With Vela, it opens the channel (or Quick Connect for it); without, the page says how to get Vela. <Device touch>**Share…** sends the link with Messages, Mail or any app that shares.</Device> See [Share a Channel](/guide/joining-channels#share).
- **Hide This Channel** takes it out of Discover and Find Channels on every device that [syncs](/guide/icloud-sync). **Settings → Networks → Finding Channels** lists what you've hidden, with **Show Again**.
- **Report…** hides the channel and offers the network's website. Vela doesn't run IRC networks: each network's staff look after its channels, and its website or help channel says how to reach them.

## What's Left Out {#filter}

Discover and Find Channels hide channels for adults (by the words in their names and topics) and channels with fewer than 3 people. Networks don't label channels, so the filter goes by what channels say about themselves; Hide and Report cover what it misses. In **Settings → Networks → Finding Channels**:

| Setting | What it does |
| --- | --- |
| **Search other networks through erkstats.info** | On by default. Off, Discover and Find Channels search only your networks. ([`discover.otherNetworks`](/reference/settings#discover.otherNetworks)) |
| **Show channels for adults** | Off by default, and only a Mac can turn it on. It applies to every device that syncs. ([`discover.showAdultChannels`](/reference/settings#discover.showAdultChannels)) |
| **Leave out small channels** | Fewer than 3 people by default; **Show them all** keeps every channel. ([`discover.minimumPeople`](/reference/settings#discover.minimumPeople)) |
| **Hidden channels** | The channels you've hidden. ([`discover.hiddenChannels`](/reference/settings#discover.hiddenChannels)) |

## Privacy {#privacy}

- **Your networks' lists** come from the networks you're connected to, as `/list` would. Nothing goes anywhere else.
- **erkstats.info** gets only what you type in the search field (and the words of a topic you choose), with no cookies: never your nick, your networks or your messages. Like any website, it sees your IP address; its [privacy policy](https://erkstats.info/privacy) says it keeps searches without it. Turn **Search other networks through erkstats.info** off to stop using it.
- **When it's asked:** Discover and Find Channels ask erkstats.info for the largest channels as you open them. The welcome screen asks nothing until you search, choose a topic or <Device mac>click</Device><Device touch>tap</Device> **Show Popular Channels**.
- **Quick Connect** connects only to the network you chose, and only when you <Device mac>click</Device><Device touch>tap</Device> **Connect and Join**.

See also [Privacy](/help/privacy).
