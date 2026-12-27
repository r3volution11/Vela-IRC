---
layout: home
title: Vela — A modern, deeply themable IRC client for Mac, iPhone and iPad
titleTemplate: false
description: Vela is a free, open-source IRC client for Mac, iPhone and iPad with tiles, 29 built-in themes, VS Code theme import, inline images and video, iCloud sync, IRCv3 and ZNC and soju bouncer support.

# The ways to get Vela, for the visitor's device, follow the tagline
# (HomeRequirements.vue, in the hero's actions slot), so there are no
# `actions` here.
hero:
  name: Vela
  text: A modern, deeply themable IRC client for Mac, iPhone and iPad
  tagline: Native on all three, with tiles, IRCv3, inline media, on-device Apple Intelligence, iCloud sync and VS Code-style themes. Make IRC look and work the way you want.
  image:
    src: /vela-icon.webp
    alt: The Vela app icon, a glowing V with a small star in its notch

features:
  - title: Themes Everywhere
    details: Every surface is drawn from VS Code-style color tokens. 29 built-in themes, a live theme editor, and any VS Code theme imports in one step.
    link: /customize/themes
    linkText: Choosing a Theme
  - title: Your Layout, Your Rules
    details: A sidebar, tab stacks or nothing but the conversation, and tiles for several at once. Modern, Classic IRC or Columns messages, or a format of your own, at the density you like. Mix them freely, fitted to each window's size; your theme never changes.
    link: /guide/presets
    linkText: Presets
  - title: Modern IRC
    details: IRCv3 reactions, replies, typing and history, SASL and client certificates, and first-class ZNC and soju support.
    link: /reference/ircv3
    linkText: IRCv3 Support
covers: [tiles, themes, touch-layout, presets, window-sizes, messages, inline-media, ircv3, bouncers, apple-intelligence, integrations, privacy]
---

<script setup>
import HomeDownloads from './.vitepress/theme/components/HomeDownloads.vue'
</script>

<ShowcaseRow
  eyebrow="Tiles"
  title="Several Conversations at Once"
  video="tiles"
  alt="Tiles on the Mac: Split Right (⌘D) opens an empty tile, where #swift is chosen, and Split Down (⇧⌘D) another, for #vela-offtopic. marisol's conversation is dragged from the sidebar onto the bottom of #vela's tile, which splits to take it, the divider between the columns is dragged to the left, and Tiles: Grid evens out the four tiles"
  alt-ipad="Tiles on iPad: #swift, touched and held in the sidebar, opens beside #vela with Open in New Tile. marisol's conversation is dragged from the sidebar onto the bottom of #swift's tile, which splits to take it, and a tap in #vela's tile makes it the active one"
  iphone="/screenshots/ios/iphone-tiles-side-by-side.webp"
  alt-iphone="Vela on an iPhone held upright, in Vela Night, with two tiles one above the other: #vela at the top, the active tile, its message box outlined in the focus color, and #vela-offtopic below it, with messages translated from Japanese and German"
  link="/guide/tiles"
  linkText="Tiles"
>

Keep an eye on a busy channel while you talk in another, or keep a private conversation beside the channel it started in.

- **Up to six tiles** on a Mac, four on iPad and two on iPhone, each with its own header, messages and message box.
- <Device mac>**Split Right** (<kbd>⌘D</kbd>) and **Split Down** (<kbd>⇧⌘D</kbd>) open a new tile, or drag a conversation from the sidebar or the tabs onto one.</Device><Device touch>**Touch and hold** a conversation in the sidebar or the tabs for **Open in New Tile**, or drag it onto a tile.</Device>
- <Device mac ipad>**Side by Side, Stacked or Grid**, with dividers you drag to share the room.</Device><Device iphone>**One above the other**, or side by side when you turn your iPhone.</Device> Vela opens your tiles again at launch, as you left them.
- **What's on screen counts as read:** new messages in the tiles you can see aren't counted as unread, and mentions there don't notify you.
- **VoiceOver and the keyboard** reach every tile, with <kbd>⌘[</kbd> and <kbd>⌘]</kbd> to go from one to the next, and a command for every drag.

</ShowcaseRow>

<ShowcaseRow
  eyebrow="Themes Everywhere"
  title="Every Pixel Is Yours to Color"
  themes="dracula,nord,catppuccin-latte,tokyo-night,vela-paper,gruvbox-dark"
  link="/customize/themes"
  linkText="Browse the Themes"
  reverse
>

The title bar, sidebar, tabs, chat, input, member list, link previews and even nick colors all come from a theme.

- **29 built-in themes**, from Vela's own Vela Night, Midnight and Twilight to Palenight, Lighter, Dracula, Nord, Catppuccin and Tokyo Night.
- **Select Theme** (<kbd>⌃⌘T</kbd>) previews each one live as you arrow through the list.
- **Import any [VS Code](https://code.visualstudio.com) theme** from a `.json` file or a whole `.vsix` extension.
- A **theme editor** with contrast warnings, and `settings.json` overrides for any color.

</ShowcaseRow>

<ShowcaseRow
  eyebrow="iPhone & iPad"
  title="The Same Vela, Made for Touch"
  src="/screenshots/ios/ipad-wide.webp"
  device="ipad"
  alt="Vela on an iPad on its side: the sidebar, a conversation and the member list side by side"
  link="/guide/getting-around"
  linkText="Getting Around on iPhone and iPad"
>

Your themes, layouts and channels, laid out for the screen in your hand.

- **Touch layouts.** On iPhone, swipe for the sidebar and the member list, and [keep Vela upright or sideways](/guide/getting-around#rotate) however you hold it. On iPad, they sit beside the conversation as in a Mac window, or as a Discord-style rail, with the Mac's menus and keyboard shortcuts.
- **[Discover](/guide/finding-channels) and [Quick Connect](/guide/first-launch#quick-connect).** Find channels about what you're into across IRC, and join one even on a network you haven't added yet.
- **[iCloud sync](/guide/icloud-sync)** brings your networks, passwords, themes and settings from your Mac, through your own iCloud. A new iPhone or iPad [asks first](/guide/first-launch#already-use-vela), then sets itself up in one tap. Your messages stay on each device.
- **[Siri and Shortcuts](/guide/siri-shortcuts)** catch you up, check your mentions or send a message.

</ShowcaseRow>

<LayoutShowcase
  eyebrow="Layouts & Presets"
  title="Classic, Modern or Somewhere in Between"
  link="/guide/presets"
  linkText="Mix Your Own"
>

**Settings → Presets** sets up Vela in three picks that combine freely. Try them below:

- **A window layout.** A sidebar for lots of networks, **[Vivaldi](https://vivaldi.com)-style [tab stacks](/guide/tab-stacks)** for a few (networks in one row, that network's channels in the next), or **[Focus](/guide/presets#focus)**: nothing but the conversation, and <kbd>⌘P</kbd> takes you anywhere.
- **A message style.** Classic IRC `[12:01] <nick> text` like [irssi](https://irssi.org), Modern like [Slack](https://slack.com) or [Discord](https://discord.com), Columns like [WeeChat](https://weechat.org), which [makes room for the messages](/guide/messages-and-layouts#small-screens-and-narrow-windows) on small screens, or [Custom](/guide/messages-and-layouts#custom): a format you pick or write, like `<nick> [12:01]` above the message.
- **A density**, from Compact to Comfortable.

Presets never change your theme, and the same picks work on iPhone and iPad, [fitted to the screen](/guide/getting-around) and to [each window's size](/guide/window-sizes).

</LayoutShowcase>

<ShowcaseRow
  eyebrow="Window Sizes"
  title="Fits Every Window"
  video="window-sizes"
  alt="A Mac window with Columns chosen, its right edge dragged in from wide to narrow: #vela's messages change from Columns to Modern, the sidebar steps back to its rail of icons beside the member list, and a card says “Messages are in Modern here: Columns needs a wider window.”, with Layout Settings… and Keep Columns. Dragged back out, the sidebar and Columns come back"
  iphone="/screenshots/ios/iphone-size-card.webp"
  alt-iphone="Vela on an iPhone held upright with Columns chosen and its messages shown as Modern: above the message box, a card saying “Messages are in Modern here: Columns needs a wider window.”, with Layout Settings…, Keep Columns and a close button"
  ipad="/screenshots/ios/ipad-sidebar-step-back.webp"
  alt-ipad="Vela on iPad in a Medium window with the member list shown: the sidebar stepped back to its rail of network icons, with their unread counts, beside #vela's messages, and the member list on the right"
  link="/guide/window-sizes"
  linkText="Window Sizes"
>

Vela fits its layout to the room it has, <Device mac ipad>in every window and tile</Device><Device iphone>upright or sideways, and in every tile</Device>, as a website does. When there's room again, your own layout is back. And it's your choice: use it, or [keep your own layout at every size](/guide/window-sizes#turn-it-off).

- **Columns makes way for Modern** <Device mac ipad>in a narrow window or tile</Device><Device iphone>on an iPhone held upright, or in a narrow tile</Device>, where its columns would squeeze the messages.
- **The sidebar steps back** to its rail, unread counts and all, while the member list shows <Device mac ipad>in a window too narrow for both</Device><Device iphone>on the biggest iPhones held sideways</Device>.<Device ipad> Narrower still, both become panels, as on iPhone.</Device>
- <Device mac ipad>**In a short window or tile,**</Device><Device iphone>**Held sideways, or in a short tile,**</Device> Comfortable density becomes Standard, so more messages fit.
- **A card says so** when your Columns shows as Modern. **Keep Columns** brings it back at that size, and remembers.
- **Your choice.** Turn off **Fit layouts to the window**, at the top of **By Window Size** in **Settings → Messages** or **Settings → Layout**, and your layout stays as you set it at every size. Or leave it on, and choose what Narrow, Medium, Wide and Short show.

</ShowcaseRow>

<ShowcaseRow
  eyebrow="Inline Media"
  title="Links That Show What's Behind Them"
  src="/screenshots/home-night.webp"
  light="/screenshots/home-day.webp"
  alt="An animated GIF and a link card with the page's title, description and image, shown inline in a conversation"
  link="/guide/inline-media"
  linkText="Inline Media & Privacy"
  reverse
>

Images and animated GIFs appear right in the conversation. Links become cards with the page's title, description and image. YouTube, Vimeo, Twitch and Streamable videos play inline, and their players load only when you press play.

Prefer less? Switch to **compact** previews, turn media off for a channel, or allow it only from domains you trust.

</ShowcaseRow>

<ShowcaseRow
  eyebrow="IRCv3 & Bouncers"
  title="IRC, Done Properly"
  src="/screenshots/preset-focus.webp"
  alt="Pill tabs in the title bar and the Columns layout: time, nick and message in aligned columns"
  link="/guide/bouncers"
  linkText="Connecting Through a Bouncer"
>

- **Reactions, replies, typing indicators** and message deletion where the server supports them.
- **`server-time`, `chathistory`, `echo-message`** and the rest of the modern basics, plus STS upgrades.
- **SASL PLAIN and EXTERNAL**, client certificates and TLS, with secrets in your Keychain.
- **[ZNC](https://znc.in) and [soju](https://soju.im)**: playback and self-message for ZNC, automatic network discovery and history for soju, and channels you leave stay on the bouncer.

</ShowcaseRow>

<ShowcaseRow
  eyebrow="Apple Intelligence"
  title="See What You Missed"
  src="/screenshots/ai-catch-up.webp"
  alt="A Catch Me Up card in #swift: an overview of four new messages, a topic with who took part, a note that it was summarized on this Mac, and an Open Full Recap button"
  link="/guide/apple-intelligence"
  linkText="Apple Intelligence & Translation"
  reverse
>

Back to a busy channel? **Catch Me Up** summarizes what you missed, topic by topic, with Apple Intelligence on your Mac, iPhone or iPad.

- **Translate** messages from other languages, one at a time or a whole channel as they arrive.
- **Writing Tools** proofreads your message without touching commands, nicks or links.
- **[Your own models](/guide/ai-models)**, if you like: OpenAI, Anthropic or Google Gemini with your own key, or Ollama or LM Studio on your Mac. Nothing goes to a provider until you add one and say yes.

</ShowcaseRow>

<ShowcaseRow
  eyebrow="Integrations"
  title="Vela from Anywhere on Your Mac"
  src="/screenshots/settings-integrations.webp"
  alt="Settings → Integrations: cards for Alfred and Raycast, each with what it does, whether it's installed and buttons to set it up"
  link="/guide/integrations"
  linkText="Integrations"
>

Jump to a channel, send a message or catch up without switching to Vela.

- **[Alfred](/guide/alfred-and-raycast#alfred) and [Raycast](/guide/alfred-and-raycast#raycast)** list your channels and conversations, mentions first. The Alfred workflow comes with Vela.
- **Siri and Shortcuts** can catch you up, check your mentions, send a message or set you away.
- **Spotlight** finds your channels and the people you talk to, and can search your saved messages if you turn that on.
- **[Message search](/guide/automation#message-search)** finds what was said, newest first, and shows it in its conversation.
- **[`vela://` links and AppleScript](/guide/automation)** for your own scripts. Links only ever show things; they never send.

On iPhone and iPad, Siri, Shortcuts and Spotlight find your channels and conversations too, from **Settings → Siri & Spotlight**.

</ShowcaseRow>

<ShowcaseRow
  eyebrow="Private by Design"
  title="Your Chats Stay Between You and Your Servers"
  src="/screenshots/media-compact.webp"
  alt="Compact link previews: one-line titles with small thumbnails"
  link="/help/privacy"
  linkText="How Vela Handles Your Data"
  reverse
>

Vela has no telemetry, analytics or accounts, on any device. It talks to the IRC servers you add and, if you let it, to the sites behind the links people post. Vela for Mac from this site also checks velairc.app once a day for updates, sending only its version (you can turn that off); the App Store updates the others. Summaries and translations are made on your device unless you choose an AI provider of your own, iCloud sync goes only to your own iCloud, and saving your message history is up to you.

Link previews tell those sites your IP address, so you decide: automatic, click-to-load, per channel, or only from an allow list. Vela never fetches previews from addresses on your local network.

</ShowcaseRow>

<div class="home-cta">
  <img src="/vela-icon.webp" alt="" width="96" height="96">
  <h2>Free and Open Source</h2>
  <p>Vela is written in Swift and SwiftUI for Mac, iPhone and iPad, with web views only for video players, previews of sites that need a browser and an update's release notes, and built <a href="https://github.com/r3volution11/Vela-IRC">in the open</a> under the Mozilla Public License 2.0. <a href="/help/license">See the credits</a>, or <a href="/guide/install">read the guide</a>.</p>
  <HomeDownloads center />
</div>
