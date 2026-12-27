---
title: First Launch
description: Bring your networks from iCloud, or choose a nickname, then Find Your People. Search channels by what you're into, join with Quick Connect, add a network or bouncer, and customize Vela's look.
covers: [finding-channels, networks, sync, themes, presets]
---

# First Launch

The first time you open Vela, it asks whether you already use it on another device, and if you do, brings your networks from iCloud. Otherwise it asks what people should call you, then says **Welcome to Vela** and helps you **find your people**: channels about what you're into, on networks across IRC. Or bring your own network or bouncer. Vela doesn't connect anywhere, or look anything up, until you ask it to.

:::: info From the App Store, the Community Terms come first
::: device mac
In Vela from the Mac App Store, the first thing Vela shows is its [Community Terms](/terms): what you agree not to post on IRC (harassment, threats, hate, anything illegal and spam) and what you can do about people who do. Click **Agree**, or press <kbd>Return</kbd>, to go on. If you open Settings first, it shows them there instead. Vela downloaded from this site doesn't show them.
:::

::: device touch
The first thing Vela shows is its [Community Terms](/terms): what you agree not to post on IRC (harassment, threats, hate, anything illegal and spam) and what you can do about people who do. Tap **Agree** to go on.
:::

**Read the Community Terms** opens them on this site. Vela doesn't connect to any network until you agree, and it asks once on each device. Later, **About Vela** links to them.
::::

## 1. Already Use Vela? {#already-use-vela}

Where this <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device> is signed in to iCloud with iCloud Drive on, Vela first asks whether you already use it on another Mac, iPhone or iPad.

<Screenshot src="/screenshots/already-use-vela.webp" alt="Already Use Vela? in Vela Night: the valley scene across the top behind the title, “Sync with iCloud brings your networks, nickname, themes and settings from your other Macs, iPhones and iPads.”, and at the bottom, Set Up This Mac beside Sync with iCloud" alt-iphone="Already Use Vela? on iPhone: the title over the valley scene, the line about what Sync with iCloud brings, and at the bottom, Set Up This iPhone above a wide Sync with iCloud button" alt-ipad="Already Use Vela? on iPad: the title over the valley scene, the line about what Sync with iCloud brings, and at the bottom, Set Up This iPad beside Sync with iCloud" caption="Already Use Vela?, on first launch." caption-iphone="Already Use Vela? on iPhone." caption-ipad="Already Use Vela? on iPad." />

- **Sync with iCloud** turns on [iCloud sync](/guide/icloud-sync) and brings your networks, passwords, nickname, themes and settings from your other devices. Vela skips Choose a Nickname: the page says "Bringing your networks from iCloud…" until they're here, then gives way to your first network, which opens its first channel once it's joined, and a capsule says "Your networks are here from iCloud."
- <Device mac>**Set Up This Mac**</Device><Device iphone>**Set Up This iPhone**</Device><Device ipad>**Set Up This iPad**</Device> goes on to [Choose a Nickname](#choose-a-nickname), as for someone new to Vela.

When another device has already shared its networks, the page says "Your networks are in iCloud from another device." <Device mac><kbd>Return</kbd> is **Sync with iCloud**, and <kbd>Esc</kbd> is **Set Up This Mac**.</Device><Device iphone>With a keyboard, <kbd>Return</kbd> is **Sync with iCloud**, and <kbd>Esc</kbd> is **Set Up This iPhone**.</Device><Device ipad>With a keyboard, <kbd>Return</kbd> is **Sync with iCloud**, and <kbd>Esc</kbd> is **Set Up This iPad**.</Device>

**However long iCloud takes.** On a new device, iCloud can take a few minutes to say what your other devices have shared. Vela waits for it, and never puts this device's defaults over what's in iCloud: see [The First Sync Waits for iCloud](/guide/icloud-sync#first-sync). After half a minute, the page says it can take a few minutes. You needn't wait: <Device mac>**Set Up This Mac**</Device><Device iphone>**Set Up This iPhone**</Device><Device ipad>**Set Up This iPad**</Device> goes on to Choose a Nickname with sync still on, and your networks come over as soon as they're here. iCloud's nickname and settings win then, as they do on any device's first sync.

**Nothing in iCloud yet.** When iCloud has nothing from Vela, the page says so, and <Device mac>**Set Up This Mac**</Device><Device iphone>**Set Up This iPhone**</Device><Device ipad>**Set Up This iPad**</Device> goes on. The networks you add then go to your other devices too.

**Without iCloud.** If the device isn't signed in to iCloud, or iCloud Drive is off, Vela doesn't ask, and Choose a Nickname comes first. If iCloud turns out not to be there once you choose **Sync with iCloud**, the page says to sign in to iCloud and turn on iCloud Drive, and your networks come over when you do; meanwhile, <Device mac>**Set Up This Mac**</Device><Device iphone>**Set Up This iPhone**</Device><Device ipad>**Set Up This iPad**</Device> goes on.

Vela asks once on each device. Quit before you answer, and it asks again the next time it opens. To sync later, use the welcome screen or **Settings → iCloud Sync**: see [Sync Later](#icloud).

## 2. Choose a Nickname {#choose-a-nickname}

Then Vela asks what people should call you: your nickname on IRC. Every network you add uses it, unless you give a network its own.

<Screenshot src="/screenshots/choose-a-nickname.webp" alt="Choose a Nickname in Vela Night: the valley scene across the top behind the title, “What people see you as on IRC. Every network uses it unless you give one its own.”, a Nickname field, two lines of chat showing the nickname in its color, Backups with a field for a second choice and Add Another, and Advanced; at the bottom, Skip, Set Up a Bouncer… and Add a Network… beside Continue" alt-iphone="Choose a Nickname on iPhone: the title over the valley scene, the Nickname field, two lines of chat showing it, Backups and Advanced; at the bottom, Skip, Set Up a Bouncer… and Add a Network… above a wide Continue button" caption="Choose a Nickname, on first launch." caption-iphone="Choose a Nickname on iPhone." caption-ipad="Choose a Nickname on iPad." />

- **Nickname:** what people see you as.<Device mac> Vela starts with your Mac's user name.</Device><Device touch> Type one: Vela doesn't guess.</Device> Two lines of chat under it show how it reads, in your own color. Vela says at once if networks wouldn't take it: no spaces or `, * ? ! @`, and not starting with a digit or `- # & : $`.
- **Backups:** up to three more, tried in order when your nickname is taken. **Add Another** adds a field. When they're all taken too, Vela [asks you for another](/help/troubleshooting#nickname-in-use) rather than make one up.
- **Advanced:** your username (the "ident" in `nick!username@host`, made from your nickname if you leave it empty) and your real name (shown when someone looks you up with `/whois`, so it needn't be your real one). Most people never change these.

**Continue** keeps them as [Your Nickname](/guide/adding-a-network#your-nickname), in **Settings → Networks**, and goes on to the welcome screen. <Device mac><kbd>Return</kbd> moves from field to field, and from the last one, continues.</Device><Device touch>The keyboard's **next** key moves from field to field, and from the last one, continues.</Device>

You don't have to choose one now. Beside **Continue**, in view at every text size and with the keyboard up:

- **Skip** goes straight to Vela: the welcome screen, and in the sidebar, a card to set up Vela, find channels, or add a network or bouncer.<Device mac> <kbd>Esc</kbd> does the same.</Device><Device touch> With a keyboard, <kbd>Esc</kbd> does the same.</Device>
- **Set Up a Bouncer…** opens the form for a [soju or ZNC bouncer](/guide/bouncers), which may set your nickname itself.<Device touch> **Back** there asks how to connect instead, as **Add Network** does.</Device>
- **Add a Network…** opens the [form for a network](/guide/adding-a-network) you know, with its own address and nickname.

Whichever you choose, Vela doesn't ask again when it opens. Choose a nickname later on the welcome screen, or in **Settings → Networks → Your Nickname**. Without one, the first nickname you give [Quick Connect](#quick-connect) or the network editor becomes Your Nickname.

::: device iphone
After **Skip**, the sidebar (swipe right, or tap its button) has the card: **No networks yet**, with **Set Up Vela**, **Find Channels** and **Add a Network or Bouncer…**.

<Screenshot device="iphone" src="/screenshots/ios/iphone-empty-sidebar.webp" alt="The sidebar on iPhone with no networks: a card saying No networks yet, “Set up Vela, find a channel, or add your own network.”, a Set Up Vela button, and the links Find Channels and Add a Network or Bouncer…" caption="The empty sidebar's card on iPhone." />
:::

## 3. Find Your People {#find-your-people}

<Screenshot src="/screenshots/welcome-night.webp" light="/screenshots/welcome-day.webp" alt="Vela's window on first launch: a river winding through a mountain valley, at night with a full moon, stars and a stargazer at a telescope in a dark theme, or by day with the sun and a kayaker in a light theme, above “Welcome to Vela” and “Find a channel to start, or bring your own network.”; then the buttons Choose a Nickname and Customize Appearance side by side, a big search field, topic buttons such as Programming, Linux and Unix and Music, Show Popular Channels, and Add a Network or Bouncer…; in the sidebar, a No networks yet card with Set Up Vela" alt-iphone="The welcome screen on iPhone: the picture of the river valley above “Welcome to Vela” and “Find a channel to start, or bring your own network.”, the buttons Choose a Nickname and Customize Appearance one above the other, “Have a network or bouncer? Add it…”, then the search field and the topic buttons" alt-ipad="The welcome screen on iPad: the picture of the river valley across the top, above “Welcome to Vela” and “Find a channel to start, or bring your own network.”, the buttons Choose a Nickname and Customize Appearance, then a big search field, topic buttons such as Programming, Linux and Unix and Music, Show Popular Channels, and Add a Network or Bouncer…; in the sidebar, a No networks yet card" caption="The welcome screen in Vela Night, or in Vela Day while this site is light." caption-iphone="The welcome screen on iPhone." caption-ipad="The welcome screen on iPad." />

At the top is a picture of a river winding through a mountain valley, drawn in your theme's colors. With a dark theme it's night, with a full moon, Vela's stars and a stargazer at a telescope. With a light theme it's day, with a kayaker paddling toward the sun. Later, when no conversation is open, the same picture says **Pick a Conversation**. In December, it snows there, and through Christmas Day Santa flies across its sky ([Holidays](/customize/themes#holidays)).

Under it are two buttons:

- **Choose a Nickname** ("What people see you as on IRC") opens the [same page](#choose-a-nickname), and brings you back. Once you have a nickname, the button shows it, with **Your nickname · Change**.
- **Customize Appearance** ("Theme, layout and text size") goes through Vela's look a page at a time. See [Customize Appearance](#make-it-yours).

Then [Discover](/guide/finding-channels#discover)'s search and topics:

- **Type what you're into** in the search field: a language, a distribution, a hobby, a band.
- **Or choose a topic,** such as Programming, Linux and Unix, Security or Music.
- **Or <Device mac>click</Device><Device touch>tap</Device> Show Popular Channels** for the busiest channels across IRC right now.

**The search takes the screen.** <Device mac>As you start typing, or choose a topic</Device><Device touch>As you tap the search field, or choose a topic</Device>, the picture and the title slide away, the search moves to the top with **Cancel** beside it, and the channels fill the screen. A topic shows in the search field as a token, with an **×** to clear it. **Cancel**<Device mac> (or <kbd>Esc</kbd>)</Device><Device touch> (or <kbd>Esc</kbd> on a keyboard)</Device> clears the search and brings the welcome back. With Reduce Motion, things fade in and out in place.

Channels show as cards, with their network, how many people are in them and their topic. **Show More** shows the rest. A card is a button: <Device mac>click</Device><Device touch>tap</Device> it to join that channel. Nothing is looked up until you do one of these: opening Vela contacts no one. The channels come from [erkstats.info](https://erkstats.info), which counts the channels of networks across IRC, and it gets only what you type or the topic's words (see [Privacy](/help/privacy)).

<Screenshot src="/screenshots/welcome-topic.webp" alt="The welcome screen with the Programming topic chosen: the picture gone, the search at the top with a Programming token and Cancel, then cards for ##programming, ##rust and #swift-lang on Libera.Chat, each with its people and topic, above Add a Network or Bouncer…" caption="A topic's channels on the welcome screen." />

## 4. Join With Quick Connect {#quick-connect}

<Device mac>Click</Device><Device touch>Tap</Device> a channel and **Quick Connect** asks how to join, before Vela connects to anything:

- **What the network is:** how many people are on it, its website, and how Vela connects: directly to the network, and securely, encrypted with TLS, on the port it names.
- **Nickname:** what people on that network see you as. Vela suggests [Your Nickname](/guide/adding-a-network#your-nickname), or without one, the one your other networks use, or for your first<Device mac> one from your Mac's user name</Device><Device touch> one like `vela4821`</Device>, and says at once if a network wouldn't take it (no spaces or `, * ? ! @`, and not starting with a digit or `- # & : $`). Without Your Nickname, the one you join with becomes it. You can change it later in **Settings → Networks**.
- **I Have an Account on *network*:** if you've registered there, open it to log in as Vela connects (SASL), with your **Account** (your nickname, until you change it) and **Password**. It's folded until you open it, except on hackint, where logging in works no other way, and Quick Connect says so on networks that expect registered users to log in, such as Libera.Chat and Ergo. Vela logs in only while it's open and has a password: close it again to join without logging in. It isn't offered on networks without logins as you connect, such as EFnet (no accounts) and OFTC (which logs you in through NickServ or a client certificate instead).
- **A tip** about registering your nickname, for the networks Vela knows: who to register with (usually NickServ), the command, a link to the network's own guide, and its help channel.

<Screenshot src="/screenshots/quick-connect.webp" alt="Quick Connect: “Join ##programming on Libera.Chat”, a line saying Libera.Chat is an IRC network and how many people are on it, that Vela connects to irc.libera.chat directly and securely on port 6697 with TLS, a link to its website, a Nickname field, “I Have an Account on Libera.Chat”, folded, with a line saying Libera.Chat expects registered users to log in as they connect, a tip about registering with NickServ with the command and a link to Libera.Chat's guide, and the buttons Use a Bouncer Instead…, Cancel and Connect and Join" alt-iphone="Quick Connect on iPhone: the channel it joins and its network, how Vela connects, a Nickname field, “I Have an Account”, folded, a tip about registering your nickname, and the Connect and Join button" caption="Quick Connect, before it connects." />

<Screenshot src="/screenshots/quick-connect-login.webp" alt="Quick Connect for ##programming on Libera.Chat with “I Have an Account on Libera.Chat” open: an Account field holding the nickname, a Password field, and a line saying Vela keeps the password in the Keychain and sends it only to Libera.Chat, encrypted" caption="Logging in to your account as Vela connects." />

<Device mac>Return in **Account**</Device><Device touch>The keyboard's **next** key in **Account**</Device> goes on to **Password** while it's empty, rather than joining without logging in. **Account** and **Password** work with Password AutoFill, so you can fill them in from the Passwords app on iPhone, iPad and Mac. With a login, Vela saves it as the network editor does: the account with the network, and the password in your Keychain, never in a file. It's sent only to that network, encrypted with TLS. On a network that doesn't offer encryption, Quick Connect warns that the password would be sent unencrypted. You can change the login later in **Settings → Networks**, under [Authentication](/guide/adding-a-network#authentication).

**Connect and Join** (or <Device mac><kbd>Return</kbd></Device><Device touch>the keyboard's **join** key</Device>) adds the network, shows **Connecting…** and then **Joining #channel…**, and opens the channel. **Cancel** (or <kbd>Esc</kbd><Device touch> on a keyboard</Device>) closes Quick Connect; while it's connecting, it stops, and the network isn't kept. **Use a Bouncer Instead…** opens the bouncer form instead (see [Connecting through a bouncer](/guide/bouncers)). With VoiceOver, each step and the outcome are read out.

<DeviceVideo name="quick-connect" alt="Joining a channel from the welcome screen: choosing a topic, choosing a channel's card, checking the nickname in Quick Connect, then Connect and Join, which says Connecting… and Joining… and opens the channel" />

When it doesn't work, Quick Connect says why, in plain words, and what to do:

| What happened | What to do |
| --- | --- |
| Someone on the network already uses your nickname, or the network doesn't allow it | Choose another nickname and **Try Again**. |
| The network didn't accept your account and password | Quick Connect shows your login, open: correct the account or password and **Try Again**. Vela stops connecting as soon as a login is turned down, so it never joins the channel as someone not logged in (as with [any network with a login](/guide/adding-a-network#login-turned-down)). |
| The network doesn't offer logging in as you connect | Clear the password (or close the login) to join without logging in, and **Try Again**; then log in the way the network's website says. |
| The channel lets in only registered nicknames | If you're registered, open **I have an account** and log in; otherwise register your nickname (the tip says how), log in, and **Try Again**. **Close** opens the network's console, where you can talk to NickServ. |
| You're banned, the channel is invite-only or needs a key, or it's full | The channel's operators decide; **Open Website** shows the network's. A channel with a key can be joined with **Join by Name…** in [Find Channels](/guide/finding-channels#find-channels). |
| Vela couldn't connect, or the secure connection didn't work | Check your connection and **Try Again**, or **Edit Network…** to check its address and security. |
| Vela couldn't make a secure connection for an `irc://` link | **Try Again**, or **Connect Without Encryption**, to the server and port the link gives. Quick Connect says first that messages and passwords are then sent unencrypted (your account's password too, if you've entered one). See [IRC Links](/guide/joining-channels#irc-links). |
| The network didn't answer in 20 seconds | **Try Again**, or **Edit Network…**. |

Either way, the network stays in your networks, to try again or to change in **Settings → Networks**. **Close** leaves it there.

Quick Connect connects only to the network you chose, and only when you <Device mac>click</Device><Device touch>tap</Device> **Connect and Join**. It also opens for a channel on a network you haven't added from [Discover](/guide/finding-channels#discover), [Find Channels](/guide/finding-channels#find-channels), a channel's menu, and [channel and IRC links](/guide/joining-channels#irc-links).

## 5. Or Add a Network or Bouncer {#add-a-network}

Already have a network, or a bouncer? <Device mac>Click</Device><Device touch>Tap</Device> **Add a Network or Bouncer…**, under the topics.

::: device mac
Or press <kbd>⇧⌘N</kbd>. Choose a well-known network such as Libera.Chat or OFTC from the **Presets** menu, check the nickname, and click **Add Network**. Vela connects right away.
:::

::: device iphone
**Have a network or bouncer? Add it…**, under the welcome's first line, does the same without scrolling down to it.
:::

::: device touch
Vela asks first how to connect: **Through a Bouncer**, recommended because Vela [can't stay in your channels while it's in the background](/guide/bouncers#why-a-bouncer), or **Directly to a Network**. Fill in the form and tap **Add Bouncer** or **Add Network**, and Vela connects right away. With a keyboard, <kbd>⇧⌘N</kbd> opens it too.
:::

[Adding a network](/guide/adding-a-network) explains every field, and [Connecting through a bouncer](/guide/bouncers) covers [ZNC](https://znc.in) and [soju](https://soju.im).

## 6. Or Sync Later {#icloud}

If you set up this <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device> yourself, the welcome screen still offers **Sync with iCloud** where iCloud is available: turn it on, and the networks, passwords, themes and settings from your other Macs, iPhones and iPads come over, and the welcome screen gives way to them. It says so when another device has already shared networks. Vela first waits for iCloud to say what's there, and the welcome screen says "Bringing your networks from iCloud…" meanwhile: see [The First Sync Waits for iCloud](/guide/icloud-sync#first-sync).

## 7. Join More Channels {#join-more}

::: device mac
Press <kbd>⌘J</kbd> (**File → Find Channels…**) for **Find Channels**.
:::

::: device iphone
Swipe right on the conversation for the sidebar (or tap the sidebar button at the top left), tap **+** at its bottom and choose **Find Channels…**.
:::

::: device ipad
Tap **+** at the bottom of the sidebar and choose **Find Channels…**, or with a keyboard, press <kbd>⌘J</kbd>.
:::

Type what you're into, or use **Join by Name…** with a channel such as `#libera` (Libera.Chat's help channel). **Discover**, the compass at the top of the sidebar, browses channels by topic. See [Finding channels](/guide/finding-channels). You can also type `/join #channel` in the message field. See [Joining channels](/guide/joining-channels).

## 8. Customize Appearance (Optional) {#make-it-yours}

Out of the box, Vela uses **Vela Night**, its own dark theme, uses a sidebar for navigation and groups messages under each sender's name. If that's not you, <Device mac>click</Device><Device touch>tap</Device> **Customize Appearance** on the welcome screen. It goes through Vela's look in four pages, with a preview at the top of each, and every choice changes Vela at once:

<Screenshot src="/screenshots/customize-appearance.webp" alt="Customize Appearance's first page, Choose a Theme, in Vela Night: the valley scene behind the title, a preview of a conversation, When It Changes with Stays as chosen, Matches the system and Sunrise and sunset, and Vela's themes as cards; at the bottom, the step dots, 1 of 4 and Next, with Not Now at the top" caption="Customize Appearance, at its first page." caption-iphone="Customize Appearance on iPhone." caption-ipad="Customize Appearance on iPad." />

1. **Choose a Theme:** one of Vela's themes, and whether it changes between day and night. See [Choosing a theme](/customize/themes).
2. **Choose a Layout:** a window layout (Sidebar, Tabs on Top, Tabs in Title Bar or Focus) and a message style (Modern, Classic IRC, Columns or [Custom](/guide/messages-and-layouts#custom)), as in [Presets](/guide/presets). Where a window is too narrow for Columns, Vela shows Modern instead, and offers to keep Columns: see [Window Sizes](/guide/window-sizes).
3. **Text and Spacing:** the size of messages, and a density.
4. **Sidebar and Panels:** how your networks and channels show on this <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device>:<Device mac> the full sidebar or its icon rail, and the member list shown or hidden</Device><Device iphone> a sidebar that slides in or a rail at the edge, and the sidebar and member buttons</Device><Device ipad> the tree or a rail and channels, and panels edge to edge or floating</Device>.

**Next** goes on, **Back** goes back, and **Done**, on the last page, brings you back where you were. Between them, dots and "2 of 4" say where you are<Device touch>; where they don't fit beside the buttons, as on a small iPhone at the larger text sizes, they go above them</Device>. **Not Now**, at the top, stops at any page and keeps what you chose; next time, Customize Appearance starts where you left off, on this device. <Device touch>With a keyboard, </Device><kbd>Return</kbd> is **Next**, <kbd>⌘[</kbd> is **Back** and <kbd>Esc</kbd> is **Not Now**.

**Set Up Vela…** goes through both, [Choose a Nickname](#choose-a-nickname) and then the four pages. On its nickname page, **Skip** goes on to the theme. It's here:

- **In the sidebar's card,** while you have no networks. Once you have a nickname, the card offers **Customize Appearance** instead.
- <Device mac>**At the top of Settings → Presets,** with **Customize Appearance…** under it. Each opens in the main window.</Device><Device touch>**At the top of Settings' list,** with **Customize Appearance…** under it. Settings closes as it opens.</Device>
- **In [Search or Commands](/guide/command-palette#run-a-command):** **Help: Set Up Vela…**, **Help: Customize Appearance…** and **Help: Choose a Nickname…**.

If you used Vela 1 on this device, Vela 2 offers it once, in a card in the corner of the main window (above the message box in a narrow window): **Make Vela 2 Yours**, with **Customize Appearance** and **Not Now**. Either one answers it for good.

Or change things in Settings yourself:

- **Pick a layout and a style.** Open **Settings** (<Device mac><kbd>⌘,</kbd></Device><Device touch>the gear at the bottom of the sidebar, or at the end of the title bar with tabs or in Focus</Device>) → **Presets** and choose a window layout (Sidebar, Tabs on Top, Tabs in Title Bar or Focus), a message style (Modern, Classic IRC, Columns or Custom) and a density (Compact, Standard or Comfortable), in any combination. Presets never change your theme. See [Presets](/guide/presets).
- **Pick a theme.** <Device mac>Press <kbd>⌃⌘T</kbd> and move through the list with the arrow keys. Each theme previews live; Return keeps it.</Device><Device touch>Tap one in the gallery in **Settings → Appearance**: it applies at once.</Device> Then try a different [accent color](/customize/themes#accent-color) or a quieter [message box border](/customize/themes#message-box-border) in **Settings → Appearance**. See [Choosing a theme](/customize/themes).
- **Fine-tune anything** in Settings. Every change applies immediately, and every option is also a key in [settings.json](/customize/settings-json). To find a setting fast, type in the **Search** field <Device mac>at the top of the Settings sidebar</Device><Device touch>in **Settings → Advanced**</Device>.

## A Quick Tour of Settings

::: device mac
Open Settings with **Vela → Settings…** (<kbd>⌘,</kbd>).
:::

::: device touch
Open Settings with the gear at the bottom of the sidebar, or at the end of the title bar with tabs or in Focus. Touching and holding the conversation's name at the top and choosing **Settings…** works too (with a keyboard, <kbd>⌘,</kbd>). Each pane opens from the list, under **Set Up Vela…** and **Customize Appearance…**, and **About Vela** is at the bottom. **Done** closes Settings (with a keyboard, <kbd>⌘W</kbd> too).
:::

Settings has these panes:

| Pane | What's there |
| --- | --- |
| **Presets** | A window layout, a message style and a density, each chosen on its own, with a live preview. On a Mac, **Set Up Vela…** and **Customize Appearance…** are at its top. |
| **Appearance** | The theme gallery, the theme's accent color, the message box border, light/dark matching, holiday touches and theme import; on a Mac, the theme editor too. |
| **Layout** | Sidebar, tabs or Focus, tab placement and roundness and what shows when tabs don't fit, sidebar and member list sizes, [tiles](/guide/tiles), and what gives way when there's no room for both lists. |
| **Messages** | Message layout, fonts, spacing, timestamps, join/part display, nick colors and avatars; typing: spelling, autocorrect, Writing Tools, typing indicators and the send button; whether message history is saved, and for how long; and chat logs. |
| **Media** | Link preview size, video players, images, the adult-site filter, blurring, site rules and GIF search. |
| **Accessibility** | High-contrast themes, differentiating without color, underlined links, color-blind-friendly nick colors, reduced motion, the chat text size and spoken mentions. See [Accessibility](/guide/accessibility#settings). |
| **Networks** | [Your Nickname](/guide/adding-a-network#your-nickname), which every network uses unless it has its own; add, edit, connect and remove networks and bouncers, whether to reconnect automatically, whether to ask before leaving or removing a channel, and moderation defaults. |
| **Notifications** | Highlights, private messages and sounds; the Dock icon's badge, offline mark and bouncing on a Mac, or the app icon's badge on iPhone and iPad; your highlight words; and whether replies to you count as mentions. |
| **Intelligence** | Catch Me Up and Recap summaries (and the model each uses), translation and Writing Tools. See [Apple Intelligence](/guide/apple-intelligence). |
| **AI Providers** | Where Catch Me Up and Recap's models come from: Apple Intelligence's status, the default model, OpenAI, Anthropic or Google Gemini with your own key, Ollama or LM Studio on a Mac, and other OpenAI-compatible servers. See [AI providers](/guide/ai-models). |
| **AI Privacy** | What's sent to AI models and where, and which providers may be sent messages. See [AI privacy](/guide/ai-privacy). |
| **Integrations** | On a Mac: Alfred, Raycast, Shortcuts and Siri, Spotlight, and AppleScript and `vela://` links, what's installed and how to set each up. On iPhone and iPad, this pane is **Siri & Spotlight**: Siri, Shortcuts and Spotlight. See [Integrations](/guide/integrations). |
| **iCloud Sync** | Whether to sync with iCloud, how it's going, and what this device shares with your other Macs, iPhones and iPads: networks, passwords, themes and groups of settings. See [iCloud Sync](/guide/icloud-sync). |
| **Updates** | Only in Vela downloaded from this site: whether Vela is up to date, **Check for Updates**, whether to check for and install new versions automatically, and whether to get betas too. See [Updates](/guide/updates). Vela from the Mac App Store, and on iPhone and iPad, has no Updates pane: the App Store updates it. |
| **Advanced** | The [settings editor](/customize/settings-editor): every setting in one searchable list and, on a Mac, settings.json itself. |

:::: device mac
::: tip Want to look around first?
Vela for Mac has a demo mode with sample networks and conversations that never connects anywhere. Quit Vela, then open Terminal and run:

```sh
open -a Vela --args --demo
```

Quit Vela to leave demo mode. Settings you change in the demo aren't saved, and the demo shows only the built-in themes: it never reads or changes your Themes folder.
:::
::::
