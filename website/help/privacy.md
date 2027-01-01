---
title: Privacy
description: Vela has no analytics, tracking or accounts on Mac, iPhone or iPad. Who it talks to, AI, iCloud sync, permissions, what stays on your device, and this site.
covers: [inline-media, emoji-gifs, finding-channels, apple-intelligence, siri-shortcuts, ai-providers, sync, report-and-hide, themes, automation, integrations, updates, background, history-and-logs]
---

# Privacy

**The Vela app has no telemetry, no analytics, no crash reporting service and no accounts, on Mac, iPhone and iPad.** There is no Vela server, and nobody but you knows how you use it. The one thing Vela does on its own is check velairc.app for a new version once a day, and only in Vela for Mac downloaded from this site. It sends only Vela's version, and you can turn it off: see [Updates](#updates). On iPhone and iPad, and in Vela from the Mac App Store, the App Store updates Vela instead. Your messages go to an AI provider only if you add one and allow it: see [AI providers](#ai-providers). With iCloud sync on, your settings, networks, themes and passwords go to your own iCloud, and nowhere else: see [iCloud sync](#icloud-sync). (This website is a separate matter: see [This website](#this-website).)

## Who Vela Talks To

Vela only makes connections for things you've set up or turned on, on every device. The welcome screen of a first launch is no exception: it finds channels only once you search, choose a topic or ask for popular channels, and connects to a network only when you choose **Connect and Join**.

| Connection | When | What the other side learns |
| --- | --- | --- |
| **IRC servers and bouncers you add** | While connected, encrypted with TLS by default. On iPhone and iPad, Vela's connections stay open while iOS suspends it in the background, until a server lets them go (or, with **Keep connections open in the background** off, for about 25 seconds): see [In the background](#background) | What any IRC server sees: your IP address (or your bouncer's), nickname and messages. When you open [Report](#report), the server you're connected to is also asked who runs it (`ADMIN`), and nothing about what you're reporting. |
| **velairc.app** (hosted by GitHub Pages), from Vela for Mac downloaded from this site | Once a day, while **Check for updates automatically** is on (it's on by default), and when you choose **Check for Updates…**. Never on iPhone and iPad, or in Vela from the Mac App Store | Your IP address and Vela's version, as any download of a web page would. See [Updates](#updates). |
| **GitHub** | When you install an update in Vela for Mac downloaded from this site | Your IP address and which version you download. |
| **Your iCloud** (iCloud Drive and iCloud Keychain) | Only with **Sync with iCloud** on (it's off until you turn it on, on each device) | Your settings, networks and themes, as files in your iCloud Drive, and your passwords, in iCloud Keychain. Apple stores them for you; Vela's developers never see them. No messages. See [iCloud sync](#icloud-sync). |
| **Sites behind links people post** | When a [link preview](/guide/inline-media) loads, unless you turn previews off or limit them | Your IP address and that Vela fetched the page. No cookies are sent. |
| **Sites that only show their page to a browser** (IMDb, for example) | When a link preview finds a bot check instead of the page, unless you turn off **Load previews from sites that need a browser** | What a visit in Safari tells them: your IP address, and whatever the page's own check script collects. It runs in a private session that's thrown away afterwards, with images, other sites and your local network blocked. See [Sites that need a browser](/guide/inline-media#sites-that-need-a-browser). |
| **KLIPY, for GIF search** (or GIPHY, if you choose it and add your own key) | Only while the **GIFs** tab of the [emoji and GIF picker](/guide/emoji-and-gifs) is shown: when you open it (for what's trending) and when you search there. Never when Vela starts or the picker opens on **Emoji**, and never at all with **Search GIFs** off | What you search for, your IP address and Vela's app key (or your own key), with the content rating. No user ID, advertising ID or anything else about you or your conversations, and Vela leaves their optional tracking off. The previews load from them too. |
| **erkstats.info, for finding channels** | When you search in Discover, Find Channels or the welcome screen, choose a topic, click **Show Popular Channels** on the welcome screen, or open Discover or Find Channels (for the largest channels), unless you turn off **Search other networks through erkstats.info**. Never when Vela opens: the welcome screen asks nothing until you do | What you typed or the topic's words, and your IP address, as any website sees. No cookies, nick, networks or messages. Its privacy policy says it keeps searches without your IP address. See [Finding channels](/guide/finding-channels#privacy). |
| **An IRC network you join with Quick Connect** | Only when you click **Connect and Join** (or **Connect**) in [Quick Connect](/guide/first-launch#quick-connect) (from Discover, Find Channels, the welcome screen, or a [channel link or IRC link](#channel-links-in-vela)), and only that network: it's added to your networks and connected, encrypted with TLS where it offers it, like one you add yourself. An `irc://` link's network connects without encryption only if you click **Connect Without Encryption** | What any IRC server sees: your IP address, the nickname you chose, and what you say there. If you log in with **I have an account**, your account name and password go to that network as Vela connects, and to no one else; the password is kept in the Keychain (see [What's stored on your device](#what-s-stored-on-your-device)). |
| **Apple, for a place's sunrise and sunset** | Only when you search for a city in **Settings → Appearance → Day and Night → Place → Choose a Place…**, and only when you press **Search** | The name you typed. Never your location, and never anything else. See [Your location](#location). |
| **Video providers** (YouTube, Vimeo, Streamable, Twitch) | A video card fetches its title and thumbnail; the player itself loads only when you press play | Your IP address; once you press play, whatever the provider's player collects. YouTube plays from `youtube-nocookie.com`, and the player keeps nothing after it closes. |
| **AI providers you add** (OpenAI, Anthropic, Google Gemini, or a server such as Ollama) | Never, unless you add one in **Settings → AI Providers**. Then: messages only when Catch Me Up (in Vela or from Siri) or a Recap uses one of [your own models](/guide/ai-models), and only after you've agreed on the sheet that says what's sent. Its list of models, with your key and nothing else, when you test or save a key, click **Test**, or open **Settings → AI Providers** while its list is missing or more than a day old | The text and nicks of the messages you asked about and your nick, never channel, network or server names, who a Recap is about, or your account. Your IP address, your API key, and that the request comes from Vela, as any request to them does. Their data policy applies, and the usage is billed to your key. A server on your own Mac or network keeps it all there. See [AI providers](#ai-providers). |
| **Ollama and LM Studio on your Mac** (Mac only) | While **Settings → AI Providers** is open (when it opens, on **Look Again** and when you come back to Vela), never on a timer | Nothing leaves your Mac: Vela asks `127.0.0.1` on ports 11434 and 1234 for their list of models, to offer **Connect**. See [Models on your Mac](/guide/ai-models#on-this-mac). |
| **Apple's Private Cloud Compute** | Never in this version: Private Cloud Compute for long catch-ups comes in a later version. With it, only if you turn on **Use Private Cloud Compute for long catch-ups** (macOS 27 or iOS 27 or later; off by default), for a catch-up too long for one pass on your device | Nothing it keeps: the request is encrypted, used only to write the summary, and not stored or readable by Apple. See [Apple Intelligence, translation and Siri](#apple-intelligence). |

Vela never fetches previews from your local network (`localhost`, private IP addresses, `.local` names), so a link in a channel can't make your Mac, iPhone or iPad probe your router or other devices.

**You're in control of previews.** Turn them off, make them load only when you <Device mac>click</Device><Device touch>tap</Device> them, disable them per channel, hide adult sites, blur images until you <Device mac>click</Device><Device touch>tap</Device> them, or set rules for individual sites. See [Inline media & privacy](/guide/inline-media#controlling-media).

**GIFs are a link.** A GIF you send goes out as its address, and the clients of the people in the channel that show images load it from KLIPY or GIPHY, as with any link. GIPHY's links include a tracking token that its terms don't let Vela remove, so it goes to everyone who loads the GIF; KLIPY's don't. (A GIF link someone else posts is a link like any other: its preview loads from the GIF's site, under your [preview settings](/guide/inline-media#gifs).)

**You can turn GIF search off.** Turn off **Search GIFs** in **Settings → Media → GIFs** ([`gifs.enabled`](/reference/settings#gifs.enabled)): the **GIFs** tab goes away, and Vela never contacts a GIF service. See [Emoji & GIFs](/guide/emoji-and-gifs#privacy).

**Crash reports come only from Apple, and only if you allow them.** Vela has no crash reporter of its own. If you choose to share analytics with app developers, in **Privacy & Security → Analytics & Improvements** (<Device mac>in System Settings</Device><Device touch>in the Settings app</Device>), Apple may pass Vela's developers its anonymous crash reports for Vela from the App Store.

## Apple Intelligence, Translation and Siri {#apple-intelligence}

- **Catch Me Up, Recap and translation run on your device.** Summaries come from the Apple Intelligence model on your Mac, iPhone or iPad, and translations from Apple's Translation framework. Your conversations aren't sent to Apple, to Vela's developers or anyone else (unless you add [an AI provider](#ai-providers) of your own), and summaries and translations are kept only in memory. See [Apple Intelligence & translation](/guide/apple-intelligence#privacy).
- **Your own AI models, only if you add them.** Catch Me Up and Recap can use OpenAI, Anthropic, Google Gemini or a server such as Ollama. Translation always stays on your device. See [AI providers](#ai-providers).
- **Private Cloud Compute comes in a later version, and will be off unless you turn it on.** This version never uses it: every catch-up is summarized on your device. Vela is waiting for Apple's permission to use it, so for now it's only in development builds. There, on macOS 27 or iOS 27 or later, **Use Private Cloud Compute for long catch-ups** in **Settings → Intelligence** ([`intelligence.privateCloudCompute`](/reference/settings#intelligence.privateCloudCompute)) sends a catch-up that's too long for one pass on your device to Apple's [Private Cloud Compute](https://security.apple.com/blog/private-cloud-compute/): the messages in that stretch with their nicks, and your nick, but not the channel's or the network's name. Apple's guarantees apply: the request is encrypted on the way, used only to write the summary, not stored afterwards, and not readable by Apple. Short catch-ups, translation and everything else stay on your device, and Vela still sends nothing to its developers or anyone else.
- **Translation languages come from Apple.** The first time you translate from a language, your Mac, iPhone or iPad asks to download it, and downloads it from Apple once.
- **A Recap is kept only while it's open.** It reads messages Vela already has (and, with **Save message history** on, your saved history), tells Apple Intelligence (or your own model) the messages and your nick but no channel, network or person's name, and is forgotten when you close it. **Copy as Markdown** and **Save as Markdown…** are the only ways to keep one. A Recap's log uses no Apple Intelligence. See [Recap](/guide/recap#privacy).
- **Writing Tools is Apple's.** When you use it, Vela hands it the text in the message field, and Apple Intelligence handles it as it does in any app.
- **Spotlight gets names only, unless you turn on messages:** your channel names, the nicks of people you talk to in private, and their networks. Turn off **Show channels in Spotlight** (in <Device mac>**Settings → Integrations**</Device><Device touch>**Settings → Siri & Spotlight**</Device>) to remove them from Spotlight's results. Your messages reach Spotlight only if you turn on **Search messages in Spotlight** (off by default, and only while message history is saved); turning it off, or deleting saved history, removes them. Spotlight's index stays on your device. See [Messages in Spotlight](/guide/siri-shortcuts#messages-in-spotlight). On macOS 27 and iOS 27 or later, the same names are also kept for Siri, hidden from Spotlight's results, so Siri can find a channel or a nick when you ask it to send a message; the setting doesn't remove those. See [Spotlight](/guide/siri-shortcuts#spotlight).
- **Siri learns where you send messages.** When you send one, Vela tells Siri which channel it went to, so Siri can suggest it later; it never shares the text. What you say to Siri is handled by Siri, under Apple's privacy policy. See [Siri, Shortcuts & Spotlight](/guide/siri-shortcuts#privacy).

## AI Providers {#ai-providers}

**Nothing goes to an AI provider unless you add one.** Out of the box, Catch Me Up and Recap use Apple Intelligence on your device, and Vela never contacts OpenAI, Anthropic, Google or anyone else for them. If you add a provider in **Settings → AI Providers**:

- **What it's sent:** the text and nicks of the messages you ask Catch Me Up or a Recap about, and your own nick, with Vela's instructions for the summary. Links are shortened to the site they point to.
- **What it's never sent:** the names of channels, networks or servers, who a Recap is about, your account, or when the messages were written. Lines the server, the network or a bouncer sent a channel itself (a server notice, say) aren't sent at all: only what people said.
- **When:** only when you ask for a summary with one of its models (in Vela, or by asking Siri to catch you up), and only once you've agreed on the sheet that says all this. Never in the background, and Vela never switches to another provider on its own. Testing a key, or fetching a provider's list of models, sends your key and nothing else.
- **Where it goes:** OpenAI, Anthropic and Google handle it under their data policy, and the usage is billed to your key; on Gemini's free tier, Google may use it to improve its products. A server of your own, such as Ollama or LM Studio on your Mac, keeps it with you. A server someone else runs is under its owner's rules.
- **Your key** stays in the Keychain on your device, never in settings.json, and goes only to its own provider.
- **Nothing is kept:** Vela keeps no record of what it sends or gets back. Summaries stay in memory: a Catch Me Up summary until you quit, a Recap while it's open.
- **Taking it back:** **Withdraw** in **Settings → AI Privacy** stops Vela sending that provider anything until you allow it again. Removing a provider deletes its key. What a provider already received is kept under its own policy.

See [AI privacy](/guide/ai-privacy) for what **Settings → AI Privacy** shows.

## iCloud Sync {#icloud-sync}

[iCloud sync](/guide/icloud-sync) shares your networks, passwords, themes and settings between your Macs, iPhones and iPads, through your own iCloud.

- **It's off until you turn it on,** on each device, in **Settings → iCloud Sync** ([`sync.enabled`](/reference/settings#sync.enabled)), or with **Sync with iCloud** when a new device asks [Already Use Vela?](/guide/first-launch#already-use-vela). Each device also chooses what it shares. Before you turn it on, that question and the welcome screen only look in your iCloud Drive for networks another device shared, and send nothing.
- **There's no Vela server.** Everything goes only to your iCloud, under your Apple Account. Vela's developers never see it, and Vela collects nothing.
- **Settings, networks and themes** are files in Vela's folder in your iCloud Drive, encrypted by Apple. With Advanced Data Protection on, they're end-to-end encrypted.
- **Passwords,** channel keys and API keys go in iCloud Keychain, which is always end-to-end encrypted. They're never in the files.
- **Message history doesn't sync.** Your messages, Activity and read positions stay on each device. Client certificates stay on each device too.
- **Turning it off** stops sharing from that device. What's already in iCloud stays there, for your other devices: see [Turning it off](/guide/icloud-sync#turning-it-off).

## Report, Ignore and Hidden Words {#report}

- **Report sends nothing itself.** It helps you reach a channel's operators and a network's staff, and Vela doesn't collect reports or pass them on. See [Report](/guide/report-and-hide#report).
- **It asks the server only when you open it.** Opening Report asks the IRC server you're already connected to who runs it (the IRC `ADMIN` command), at most once while Vela is open, and never otherwise: not when you connect, and not in the background. It reads the network's welcome message (its MOTD), which is already on your device.
- **The email is yours to send.** **Email … Staff…** opens a draft in your own email app, to the address you choose, with the reported message, the person's nick and host, the channel, the network and the time filled in. Nothing is sent until you send it, and it goes from your email account, as any email you write.
- **Ignoring and hiding stay with you.** Your ignore lists, the messages you hide with **Hide This Message** and your **Hidden Words** stay on your device, and nobody is told. Ignore lists sync with your networks, and Hidden Words with your Messages settings, only through your own [iCloud sync](#icloud-sync), if you turn it on. Hidden messages, and messages from people you ignore, are never sent to Catch Me Up, a Recap or an AI provider.

## Your Location {#location}

Vela can switch between your day and night themes [at sunrise and sunset](/customize/themes#day-and-night). It works the times out itself, from a place that never leaves your device.

- **It starts from your time zone,** with no permission to ask: your time zone's main city is close enough.
- **Your location is used only if you choose Your Location** under **Place**. Your Mac, iPhone or iPad then asks you once. Vela asks for reduced accuracy (about a city), takes one fix, and refreshes it about once a day while themes switch at sunrise and sunset.
- **The place stays on your device,** in Vela's preferences. It isn't in settings.json, doesn't go to iCloud, and isn't sent anywhere.
- **Searching for a city** sends only what you type to Apple's geocoder, when you press **Search**.
- **To stop,** choose **Time Zone** or **Choose a Place…**, or turn off Vela in **Privacy & Security → Location Services** (<Device mac>in System Settings</Device><Device touch>in the Settings app</Device>).

## Links, Scripts, Alfred and Raycast {#automation}

- **`vela://` links only show things in Vela,** on every device. They never send a message, join a channel without asking or hand anything back. See [What links can't do](/guide/automation#link-safety).
- **Only apps you allow can script Vela (Mac only).** macOS asks you once for each app, such as Alfred, Raycast or Script Editor, and lists them in **System Settings → Privacy & Security → Automation**, where you can turn them off. See [AppleScript](/guide/automation#applescript). Vela on iPhone and iPad has no scripting: other apps reach it only through `vela://` links and Shortcuts.
- **Message search runs on your device.** It searches your saved history and what your open channels hold, and sends nothing anywhere. See [Message search](/guide/automation#message-search).
- **The Alfred workflow and the Raycast extension (Mac only) have no tracking.** They talk only to Vela, on your Mac. See [their privacy](/guide/alfred-and-raycast#privacy).
- **Settings → Integrations** (Mac only) only asks macOS which of these apps are installed, and which app opens IRC links. See [Integrations](/guide/integrations#privacy). On iPhone and iPad, Vela can't see which apps you have.

### Channel Links in Vela {#channel-links-in-vela}

- **Opening a channel link in Vela sends nothing anywhere.** Vela reads a `https://velairc.app/join/` or `vela://join?server=` link, or an `irc://` or `ircs://` link, on your device and shows the channel, **Join by Name**, a network's channels, a private conversation or Quick Connect.
- **Nothing connects until you click Connect and Join** (or **Connect**), and then only to the server Quick Connect shows, always with TLS first. For a server Vela doesn't know, Quick Connect says so, with its address. An `irc://` link connects without encryption only if the secure connection fails and you then click **Connect Without Encryption**, after Quick Connect says that messages and passwords would be sent unencrypted. See [IRC Links](/guide/joining-channels#irc-links).
- **Where Vela opens the link, the page doesn't load.** With Vela installed (and opened once), your Mac, iPhone or iPad hands the link straight to Vela. Opened anywhere else, the link loads velairc.app's page in your browser, as any web page does: see [Channel links on this website](#channel-links).
- **Copy Link and Share… make the link on your device** and send nothing. The link never has your bouncer's address. See [Share a Channel](/guide/joining-channels#share).

## Updates <Badge text="Mac" /> {#updates}

This is about Vela for Mac downloaded from this site. On iPhone and iPad, and in Vela from the Mac App Store, the App Store installs updates, and Vela never checks for them itself.

Vela for Mac checks for new versions with [Sparkle](https://sparkle-project.org), the open-source updater many Mac apps use. See [Updates](/guide/updates).

- **What a check sends:** a request for velairc.app's update feed (`https://velairc.app/appcast.xml`). Like any web request, it carries your IP address; its User-Agent says which version of Vela and of Sparkle you have (`Vela/1.1.0 Sparkle/2.10.1`). Nothing else: Sparkle's optional system profile (your Mac's model, macOS version, language and so on) is turned off in Vela, and there's no identifier, account or usage data.
- **Who gets it:** velairc.app is hosted by GitHub Pages, so GitHub receives the request and may log it as described in the [GitHub Privacy Statement](https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement). Vela's developers don't see it. This website's analytics (below) is never part of it: the feed is a plain file, and the app never runs the site's pages.
- **Downloads:** an update downloads `Vela.dmg` from Vela's releases on GitHub, which learns your IP address and the version, as with any download. The release notes come in the feed, so the update window loads nothing else.
- **Signed updates:** every update is signed, and Vela checks the signature before installing it, so a changed or substituted download is refused.
- **When:** once a day while **Check for updates automatically** is on (the default), and whenever you choose **Check for Updates…**. Development builds (Vela Dev) never check.
- **Turning it off:** turn off **Check for updates automatically** in **Settings → Updates** or the **About** window ([`updates.checkAutomatically`](/reference/settings#updates.checkAutomatically)). Vela then connects to velairc.app only when you choose **Check for Updates…**.
- **Betas:** choosing **Beta** in **Settings → Updates** ([`updates.channel`](/reference/settings#updates.channel)) sends nothing more. Every version reads the same feed, and Vela picks the betas out of it on your Mac.

## What Other IRC Users Can See

This is how IRC works in any client, but it's worth knowing:

- **Your host or IP address**, unless your network gives you a cloak or you connect through a bouncer.
- **CTCP replies.** Like most IRC clients, Vela answers `VERSION`, `TIME` (your local time) and `PING` requests automatically. Its `VERSION` reply names Vela's version and your device's system, without the system's version, and links Vela's source code: `Vela 2.0 on iPadOS — https://github.com/r3volution11/Vela-IRC` (`macOS`, `iOS` or `iPadOS`).
- **When iOS suspends Vela on iPhone or iPad,** about 25 seconds after you leave it, people in your channels see you as still there. If you're away for more than a few minutes, the server notices that Vela doesn't answer, and they see you leave with a ping timeout. With **Keep connections open in the background** off, Vela quits its networks instead, with the message "Vela went to the background", and joins again when you come back. Through a bouncer, only Vela's connection to the bouncer closes, and the bouncer stays in your channels. See [In the background](#background).
- **Typing indicators**, on servers that support them. Turn off **Send typing indicators** in **Settings → Messages → Typing** to keep your typing private.

## In the Background on iPhone and iPad {#background}

Vela has no server and no push service, so nothing keeps your connections open for it, and nothing about your channels passes through anyone else.

- **Vela keeps going for about 25 seconds** after you switch to another app or lock the screen, so a quick look elsewhere doesn't drop you. Then iOS suspends it. Its connections stay open, and when you come back Vela checks each one with a `PING`, which goes only to that network's server or your bouncer, and reconnects only one that doesn't answer. With **Keep connections open in the background** off (**Settings → Networks**), Vela disconnects from every network instead, politely, and reconnects when you come back.
- **Notifications come only while Vela is running:** while it's open, and in those 25 seconds. A mention after that doesn't notify you; you see it when you open Vela, if its connection lasted, or your network or [bouncer](/guide/bouncers) keeps history.
- **A bouncer keeps your place.** It stays in your channels while Vela is away and gives Vela what you missed when it reconnects. See [Why a bouncer](/guide/bouncers#why-a-bouncer).

On a Mac, Vela stays connected while it's open, in the background too.

## Permissions {#permissions}

Vela asks for a permission only when you use something that needs it, and everything else works without it:

- **Notifications,** the first time Vela has one to show you, such as a mention or a private message. Vela makes them on your device: there's no push service and no Vela server, so nothing about them goes anywhere. On iPhone and iPad, that means they come only while Vela is connected (see [In the background](#background)). See [Notifications](/guide/notifications).
- **Location,** only if you choose **Your Location** for switching themes at sunrise and sunset. See [Your location](#location).
- **Local network,** only to reach something you added on your own network, such as an AI server or a bouncer.
- **Adding to Photos** (iPhone and iPad), only when you save an image from the share sheet. Vela can't see your photo library.
- **Automation** (Mac), when an app such as Alfred, Raycast or Script Editor wants to script Vela. See [Links, scripts, Alfred and Raycast](#automation).
- **Files and folders you choose,** such as a theme you import or a folder for chat logs. Vela can't reach any others.

## What's Stored on Your Device

Everything stays on your Mac, iPhone or iPad, inside Vela's own container, apart from what you share with [iCloud sync](#icloud-sync):

- **Message history, only if you turn it on.** **Save message history** in **Settings → Messages → History** is off by default: messages, reactions and link previews are kept in memory while Vela is open, and gone when it quits. A bouncer or server that keeps history fills them in again when you connect. Turned on, they're saved in a local database, kept forever unless you set **Keep messages**. See [Scrollback and history](/guide/messages-and-layouts#scrollback-and-history).
  - If you used Vela before this setting existed, your history is still being saved, as before, and a card in the main window says so after the update. Turn it off whenever you like.
  - Turning it off asks whether to delete what's already saved. **Delete Saved History…**, under the setting, deletes it any time.
  - [Activity](/guide/activity), the list of your mentions behind the bell, follows the same setting: saved with your history while it's on, kept only in memory while it's off, and deleted with your saved history.
- **Your channels and where you stopped reading,** saved either way: each channel and conversation you have open, its read position, whether it's muted, its place in the sidebar and whether to rejoin it, and which channels you've left (on a [bouncer](/guide/bouncers), detached or hidden). That's how unread counts, the **New** line and Catch Me Up work after a restart. No messages are part of it.
- **Chat logs**, only if you turn them on (they're off by default). They're separate from message history: plain-text copies of your channels and conversations, unencrypted, in Vela's folder or one you choose, that Vela never loads back. <Device iphone>On iPhone, Vela's folder is **On My iPhone › Vela › Logs** in the Files app.</Device><Device ipad>On iPad, Vela's folder is **On My iPad › Vela › Logs** in the Files app.</Device> Vela never sends them anywhere, but a folder you choose may sync if it's in iCloud Drive or a similar service. See [Chat logs](/guide/chat-logs#privacy).
- **Link previews and images** you've loaded, while message history is saved: page previews in the database, refreshed after a week (cached previews older than 30 days are deleted when Vela starts), and images in Vela's cache folder. With history off, they're kept in memory and loaded again after a restart.
- **Drafts** you haven't sent, in memory while Vela is open.
- **Settings, networks and themes** as plain files. With iCloud sync on, a `Sync` folder beside them keeps the copies from the last sync, to tell what changed since.
- **Passwords, channel keys, client certificates, AI providers' API keys and GIF keys you enter** in the Keychain on your device, never in plain files. That includes the password of an account you log in to with Quick Connect's **I have an account**, which Vela sends only to that network. With iCloud sync and its **Passwords** switch on, all but the client certificates sync through iCloud Keychain.
- **Your AI providers' lists of models** (names and limits only), in Vela's cache folder, so the menus have them at the next launch. Which providers you've added, and whether you've allowed them, are in settings.json.
- **GIFs from links people post** (the small video copies Vela plays), in a temporary folder that Vela empties each time it starts.
- **The place for sunrise and sunset,** if themes switch with the sun: your time zone (the default), your location's last fix, or a city you chose. It's in Vela's preferences, never in settings.json or iCloud. See [Your location](#location).
- **The tiles you had open, the cards in the main window you've answered, and when Santa last flew,** in Vela's preferences, on that device only, never in settings.json or iCloud: so Vela can reopen your [tiles](/guide/tiles#restore), doesn't show a card twice, and keeps Santa to once an hour ([Holidays](/customize/themes#holidays)).
- **The messages you hid** with **Hide This Message** (the last 1,000, by their IDs, not their text), in Vela's preferences, never in settings.json or iCloud. Your **Hidden Words** are in settings.json, and your ignore lists in networks.json.
- **The last version Vela showed What's New for,** in Vela's preferences. What's New, clips and all, comes with Vela, so showing it loads nothing. Vela for Mac downloaded from this site also keeps when it last checked for updates, and a version it found while you were busy, so it can offer it when you next open Vela.
- **That you agreed to the [Community Terms](/terms),** in Vela from the App Store, on that device only. It doesn't sync with iCloud.

Outside Vela's container, your Mac, iPhone or iPad keeps your channel and conversation names in Spotlight's index (as search results unless you turn off **Show channels in Spotlight**, and on macOS 27 and iOS 27 or later also hidden from results, for Siri), your saved messages there too if you turn on **Search messages in Spotlight**, the translation languages you've downloaded, and the notifications you allow until you clear them from Notification Center.

Vela is sandboxed: it can only reach its own container and files you choose, such as a theme you import or a folder for chat logs.

::: device mac
On a Mac, see [where files live](/help/troubleshooting#where-files-live) and [how to remove everything](/guide/install#uninstalling).
:::

::: device touch
On iPhone and iPad, deleting Vela deletes its container, with your settings, history and the chat logs in its own folder.
:::

## This Website {#this-website}

velairc.app is a static site hosted on GitHub Pages. It uses **Google Analytics** and **Cloudflare Web Analytics** to learn which pages help people and how many download Vela. That's the website only: the Vela app never sends anything to either, or to anyone else.

- **Visitors in the EU, EEA, UK and Switzerland are asked first.** Until you choose **Allow**, neither one's code is loaded at all. The site judges where you are from your browser's time zone.
- **Elsewhere it's on unless you turn it off** below. If your browser sends [Global Privacy Control](https://globalprivacycontrol.org), that counts as a no, wherever you are.
- **What Google counts:** the pages you view, how far you scroll, Vela downloads (clicks on **Vela.dmg** and on the App Store links, with which of the two it was), links you follow to GitHub and other sites, which kind of code block you copy (its language, not the code), and the words you type into the site's search.
- **What Cloudflare counts:** the pages you view, where you came from, your kind of browser and device, your country, and how fast pages load. It uses no cookies and stores nothing in your browser. It never loads on a [channel link's](#channel-links) page.
- **Your device stays in your browser.** Which device the guide shows steps for, worked out from your browser or chosen with **Showing Steps For**, is kept in your browser's local storage and never sent, to Google or anyone else. A link can choose it too (`?device=ipad` at the end); the page takes that out of its address as it opens, so analytics never sees it, though like any address, the link reaches GitHub, which hosts the site.
- **What it doesn't do:** no ads, no advertising cookies, no Google signals and no cross-site tracking. Google Analytics doesn't keep your IP address.
- **Cookies:** two first-party cookies from Google Analytics, `_ga` and `_ga_5N9PPPQBPR`, which last up to two years. Turning analytics off deletes them and stops Google's at once; Cloudflare's stops when you next load a page. Your choice itself is kept in your browser's local storage, not in a cookie.
- **Google keeps the data for up to 14 months.** See [how Google uses data from sites that use its services](https://policies.google.com/technologies/partner-sites). For Cloudflare, see [Cloudflare Web Analytics](https://www.cloudflare.com/web-analytics/).

<AnalyticsSettings />

The site's search runs in your browser; only the words you search for are counted, as above. GitHub may log visits as described in the [GitHub Privacy Statement](https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement). The **Download** buttons for the Mac link to Vela's releases on GitHub, and the App Store badges to Vela's page on Apple's App Store, where [Apple's privacy policy](https://www.apple.com/legal/privacy/) applies.

### Short Links {#short-links}

Links in Vela's posts on social networks start with `https://go.velairc.app/` and send you on to this site, the App Store, TestFlight or GitHub.

- **Each click adds one to a total** for that link and that day. That's all that's kept: not your IP address, your browser, where you are or when you clicked. There are no cookies. Your browser's name is looked at once, to leave out bots, and isn't kept.
- **The link says where it was posted.** When it leads to this site, tags such as `utm_source=mastodon` are added to the address, and Google Analytics reads them if it's on for you.
- **Cloudflare runs these links,** so it handles your request, IP address included, as any web host does. See [Cloudflare's privacy policy](https://www.cloudflare.com/privacypolicy/).

### Channel Links {#channel-links}

A channel link, such as `https://velairc.app/join/?server=irc.libera.chat&channel=%23vela`, names a server and a channel. When it opens Vela directly, nothing loads from this site. Otherwise, without Vela or in a browser that opens it itself, it opens the [join page](/join/):

- **The page reads the link in your browser and sends it nowhere.** What it shows, the network's name included, is worked out on the page itself. Like any address, the link reaches GitHub, which hosts the site, when your browser loads the page.
- **Analytics gets only the bare page address,** `https://velairc.app/join/`, never the server or the channel, and only on the same terms as the rest of the site: where the site asks first, only after you choose **Allow**. A click on **Open in Vela** counts as a click, without the link.
- **The site learns nothing about who has Vela.** Your devices learn which links open Vela from a file on this site, `apple-app-site-association`, but Apple's servers fetch it and pass it on, so the site never sees your device ask for it.

## Open Source

You don't have to take our word for any of this: Vela's [source code](https://github.com/r3volution11/Vela-IRC) is public.

## Contact {#contact}

Questions about privacy go to [privacy@velairc.app](mailto:privacy@velairc.app). For anything else, see [Support](/support).
