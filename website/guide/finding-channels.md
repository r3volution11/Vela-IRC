---
title: Finding Channels
description: Find IRC channels about what you're into with Discover, search with Find Channels (⌘J), see every channel on a network, and join, share, hide or report them, from public information only.
---

# Finding Channels

Vela helps you find channels to join in three ways: **Discover** for browsing, **Find Channels** (<kbd>⌘J</kbd>) for a quick search, and **All Channels** for everything a network lists. They use only public information: your networks' own channel lists, and [erkstats.info](https://erkstats.info), which counts the channels of networks across IRC. Vela keeps no list of its own and doesn't pick or promote channels.

<Screenshot src="/screenshots/discover.webp" alt="Discover in Vela Night: “What are you into?” above a big search field, topic buttons such as Programming, Linux and Unix, Security and Music, and cards for the largest channels on IRC, each with its network, people, topic and a Join button" caption="Discover, from the compass beside the sidebar button." />

## Discover {#discover}

**Discover** is the compass at the top of the sidebar, beside the button that collapses it (on the rail, it's under that button). It shows in place of the conversation, the compass stays highlighted while it does, and choosing any conversation leaves it. It's also in the **+** menu, **File → Discover** and the command palette.

- **What are you into?** Type anything: a language, a distribution, a hobby, a band. Vela searches the names and topics of your networks' channels on your device, and channels across IRC through erkstats.info.
- **Topics** such as Programming, Linux and Unix, Security, Music or Anime and Manga each search erkstats.info for their words, so what shows is what networks themselves say about their channels.
- **Largest on IRC** shows the busiest channels across the biggest networks right now, and **Busiest on Your Networks** the busiest on the networks you've added. **All Channels on** each of your networks opens its [whole list](#all-channels).

## Find Channels {#find-channels}

**Find Channels** (<kbd>⌘J</kbd>, **File → Find Channels…**, the sidebar's **+** menu, or a network's right-click menu) is a sheet for a quick search.

- Type to search channel names and topics. **On Your Networks** lists your networks' channels that match, searched on your device; **Other Networks** lists matches across IRC from erkstats.info.
- The buttons under the search field narrow it to **All**, one of your networks, or **Other Networks**.
- Before you type, it shows the busiest channels on your networks and the largest on IRC.
- **Join by Name…** joins a channel by its name, with an optional key, the way Join Channel did. A `vela://join` link opens it filled in.

<Screenshot src="/screenshots/find-channels.webp" alt="The Find Channels sheet: a search field, buttons for All, each network and Other Networks, and the busiest channels on your networks with Join buttons" caption="Find Channels (⌘J)." />

## All Channels on a Network {#all-channels}

Right-click a network and choose **All Channels on …** (or **Network → All Channels…**, or **Network: All Channels on …** in the palette) to see every channel it lists. On a Mac it opens in a window of its own, with columns you can sort by **Channel**, **People** or **Topic**, a filter for names and topics, and the selected channel's topic beside the list. On iPhone and iPad it's a sheet.

Vela asks the network for its list once and keeps it for 15 minutes; **Refresh** asks again. A big network such as Libera.Chat lists thousands of channels in a few seconds, and some networks make you wait a minute after you connect before they'll list them.

<Screenshot src="/screenshots/channel-list.webp" alt="Channels on Libera.Chat: a table of channels with their people and topics, sorted by people, a filter field and Refresh" caption="Every channel on a network, on a Mac." />

## Joining {#joining}

**Join** joins a channel on a network you've added and opens it. A channel on a network you haven't added says **Join…** (on a card) or **Add *network* and Join…**, and opens **Quick Connect** first:

- It says what the network is (how many people are on it, and its website) and how Vela connects: directly, and securely, with TLS on the port it names. For the networks Vela knows (Libera.Chat, OFTC, the Ergo testnet, Rizon, EFnet and hackint), the address, port and website are Vela's own, checked against the network's site; for others, they come from erkstats.info.
- It asks for your nickname, suggesting the one your networks use most (or one from your user name), and checks it as you type.
- **I Have an Account on *network*** logs you in to your account as Vela connects, with your account and password; the password goes in your Keychain and only to that network.
- It tips you off about registering your nickname, with the network's guide and help channel when Vela knows them.
- **Connect and Join** adds the network, connects, joins the channel and opens it, saying **Connecting…** and **Joining…** as it goes. **Use a Bouncer Instead…** opens the bouncer form.

A [channel link](/guide/joining-channels#share) to a network you haven't added opens Quick Connect too. For a server Vela doesn't know, Quick Connect names the network by the server's address and says Vela doesn't know it: anyone can make a link to any server, so check the address is the one you expect before you click **Connect and Join**.

If it can't join (your nickname is taken, the network didn't accept your account and password, the channel wants a registered nickname, you're banned, it's invite-only, the network can't be reached, or it doesn't answer in 20 seconds), it says why and what to do: choose another nickname and **Try Again**, **Edit Network…**, **Open Website** or **Close**. The network stays in your networks either way. See [Join with Quick Connect](/guide/first-launch#quick-connect), where the welcome screen uses it too.

You can change the network afterwards in **Settings → Networks**.

## Share, Hide and Report {#hide-and-report}

Right-click a channel (or touch and hold it) for **Copy Link**, **Show on erkstats.info**, **Hide This Channel** and **Report…**. On iPhone and iPad, **Share…** is beside **Copy Link**.

- **Copy Link** copies the channel's link, such as `https://velairc.app/join/?server=irc.libera.chat&channel=%23python`. With Vela, it opens the channel (or Quick Connect for it); without, the page says how to get Vela. See [Share a Channel](/guide/joining-channels#share).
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
- **When it's asked:** Discover and Find Channels ask erkstats.info for the largest channels as you open them. The welcome screen asks nothing until you search, choose a topic or click **Show Popular Channels**.
- **Quick Connect** connects only to the network you chose, and only when you click **Connect and Join**.

See also [Privacy](/help/privacy).
