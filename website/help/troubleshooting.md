---
title: Troubleshooting & FAQ
description: Fix common Vela problems on Mac, iPhone and iPad, such as connecting, TLS errors, ZNC logins, link previews, notifications, Catch Me Up, AI providers, Siri and links, and find or reset Vela's files.
covers: [networks, background, inline-media, reactions-replies-typing, notifications, window, tiles, message-box, apple-intelligence, ai-providers, siri-shortcuts, automation, theme-files, settings-file, history-and-logs, keyboard-shortcuts, install, updates, search-or-commands, sync, window-sizes]
---

# Troubleshooting & FAQ

::: tip Need a hand?
Ask in **#vela** on **Libera.Chat**, Vela's own channel. See [Where can I get help?](#get-help)
:::

## Can't Connect {#cant-connect}

Start with the network's **server console**, where Vela writes connection errors:

::: device mac
Click the network's name in the sidebar, or its first tab. In the [Focus layout](/guide/presets#focus), press <kbd>⌘P</kbd> and choose the network's console.
:::

::: device iphone
Swipe right for the sidebar and tap the network's name, or tap the network's first tab. In the [Focus layout](/guide/presets#focus), tap the conversation's name at the top and choose the network's console.
:::

::: device ipad
Tap the network's name in the sidebar, or its first tab. In the [Focus layout](/guide/presets#focus), tap the conversation's name at the top and choose the network's console.
:::

**TLS turned on for a plain-text port, or off for a TLS port.** This is the most common cause. Most networks use **6697 with TLS** and **6667 without**. Bouncers use whatever port their listener was configured with, and some listeners have TLS turned off. If the connection hangs and times out, try toggling **Use TLS** in the network's settings (<Device mac>right-click</Device><Device touch>touch and hold</Device> it → **Edit Network…**).

**"The server's TLS certificate was rejected".** The server's certificate couldn't be verified. Check the address for typos first: certificates only match the right host name. If it's your own bouncer with a self-signed certificate ([ZNC](https://znc.in) makes one by default), turn on **Allow invalid certificates** for that network only.

**ZNC rejects your password.** ZNC needs to know which user and which network you mean. As a server password, use `username/network:password`, for example `alice/libera:hunter2`; with SASL PLAIN, use `username/network` as the account. See [Connecting through a bouncer](/guide/bouncers#znc).

**"Libera.Chat didn't accept your login" ("SASL authentication failed").** Vela stops connecting rather than join your channels without logging you in, and doesn't try again by itself. <Device mac>Click</Device><Device touch>Tap</Device> **Edit Network…** (in the bubble over the conversation, or <Device mac>right-click</Device><Device touch>touch and hold</Device> the network) and check the account name and password under **Authentication**: the account defaults to your nickname, which isn't always your account name, and it has to be registered on that network. Save it, and Vela connects again. With a client certificate (SASL EXTERNAL), make sure its fingerprint is on your account. If the network has no logins to offer, set **Method** to **None**. See [When the network turns your login down](/guide/adding-a-network#login-turned-down).

**"Libera.Chat needs your password", or "Waiting for Libera.Chat's password from iCloud".** The network logs in with a password (an account and password, or a server password such as a bouncer's) that isn't in this device's keychain, so Vela didn't connect rather than connect without logging you in. <Device mac>Click</Device><Device touch>Tap</Device> **Edit Network…**, enter the password and save it. If you added the network on another device with [iCloud sync](/guide/icloud-sync), the password may still be on its way through iCloud Keychain: give it a minute, and Vela connects by itself once it's there. If it doesn't come, check that iCloud Keychain is on for both devices. See [When Vela doesn't have your password](/guide/adding-a-network#password-missing).

**Your nickname is taken.** Vela tries your backups, then asks you for another, in the network's console. See [Nickname in Use](#nickname-in-use).

**"Network is down".** Vela found no way to the server's address from the network you're on. Check that Wi-Fi or cellular data is on<Device touch>, and that cellular data is on for Vela in Settings</Device>. A bouncer at home with an address on your home network, such as `192.168.1.10` or `10.0.0.5`, can only be reached from that network: away from home, use the address or host name it has on the internet, or a VPN to your home network. Before Vela 2.6, a server added by its IPv4 address, such as `203.0.113.10`, couldn't be reached on networks with only IPv6, as many cellular networks are (T-Mobile's in the US among them), and said "Network is down" at once: update Vela, or use the server's host name.

**A firewall or VPN is in the way.** Some workplace and public networks block IRC ports, and some IRC networks block VPN and Tor addresses (they usually explain how to connect anyway on their website).<Device mac> If you use an outgoing firewall such as Little Snitch or LuLu, allow Vela to connect.</Device>

::: device mac
**It disconnects when my Mac sleeps.** That's deliberate: Vela says goodbye with "Computer going to sleep" and reconnects when your Mac wakes, as long as **Reconnect automatically** is on in **Settings → Networks** (it is by default). To stay online around the clock, use a [bouncer](/guide/bouncers).
:::

::: device touch
**It reconnects when I come back to Vela.** iOS suspends Vela 25 seconds after you switch away or lock the screen. Its connections stay open meanwhile, but a server lets one go after a few minutes without an answer, and then Vela connects again when you come back. See [Vela in the Background](#background).
:::

## Vela in the Background <Badge text="iPhone & iPad" /> {#background}

iPhone and iPad give an app only a short while in the background. When you switch to another app or lock the screen, Vela keeps going for 25 seconds, then iOS suspends it. With **Keep connections open in the background** on, in **Settings → Networks → Connection** (it's on by default), its connections stay open while it's suspended. When you come back, Vela checks each one with a `PING`: one the server answers carries on, with what was said meanwhile, and one it doesn't answer within about 10 seconds connects again and rejoins your channels.

A connection usually lasts a few minutes. A suspended Vela can't answer the server's own checks, so the server lets it go, and people in your channels see you leave with a ping timeout. With the setting off, Vela says goodbye with "Vela went to the background" after the 25 seconds and leaves every network, and when you come back it connects again by itself and rejoins your channels.

While it's suspended, Vela can't notify you, and once its connection closes it isn't in your channels: it misses what's said there, and people who message you get no answer. To stay in your channels around the clock, use a [bouncer](/guide/bouncers#why-a-bouncer): when Vela comes back, it catches up from the bouncer, and mentions you missed go in [Activity](/guide/activity).

## Nickname in Use {#nickname-in-use}

As Vela connects, it tries your nickname, then your **Backups**, in order. It never makes one up: no `doug_` or `doug2` you didn't choose. When every one is taken, or the network doesn't allow one, Vela asks you, in the network's own conversations, and the rest of Vela carries on:

- **In the network's console,** a sheet drops over the console, **Choose Another Nickname**, saying which ones were taken, with your nickname and "_" ready in a field. <Device mac>Press <kbd>Return</kbd> or click **Connect**</Device><Device touch>Tap **Connect**, or the keyboard's **go** key,</Device> to use it, or type another first: Vela says at once if a network wouldn't take it. **Edit Network…** changes the network's nicknames for good, and **Disconnect** stops connecting. <Device mac>The sheet covers only the console: the sidebar, your other networks and the member list keep working. With [tiles](/guide/tiles), it takes the keyboard only once you go to the console's tile, so what you're typing in another tile stays there; and if you're typing in the console as it comes, it waits until you pause.</Device><Device ipad>On a full-screen iPad the sheet covers only the console, and the sidebar and your other networks keep working; in a narrow window it's a sheet from the bottom.</Device><Device iphone>On iPhone it's a sheet from the bottom.</Device>
- **Not Now** puts it off<Device mac> (so do <kbd>Esc</kbd> and <kbd>⌘.</kbd>)</Device><Device touch> (so does swiping the sheet down)</Device>: the network keeps waiting, and the question comes back when you go back to the console.
- **In its other conversations,** a bubble at the top says "Libera.Chat needs another nickname", with **Choose…**, which opens the console and asks again.
- **In the sidebar,** the network's row has a badge of a person with a question mark. VoiceOver reads it as "needs another nickname", and says what happened once, when Vela first asks.

<Screenshot src="/screenshots/nick-taken.webp" alt="Libera.Chat's console, dimmed: the welcome lines, then a red line saying doug and dougie are taken on Libera.Chat; over the top of the console a sheet, Choose Another Nickname, “doug and dougie are taken on Libera.Chat. Choose another to finish connecting.”, a field holding doug_, Connect, Edit Network…, Disconnect and Not Now; in the sidebar, a badge on Libera.Chat's row" caption="Libera.Chat asking for another nickname." caption-iphone="Asking for another nickname on iPhone." caption-ipad="Asking for another nickname on iPad." />

The connection waits for your answer, for up to 10 minutes. If the network disconnects meanwhile, or you don't answer in time, the question stays: choose a nickname, and Vela connects again with it. Vela doesn't reconnect by itself while it's waiting.<Device touch> If you leave Vela while it's asking, it tries your nicknames again when you come back, and asks again if it has to.</Device>

To make it rarer, add a few **Backups** in [Your Nickname](/guide/adding-a-network#your-nickname) (**Settings → Networks**) or in the network's own settings, or register your nickname with the network (usually with NickServ) so it stays yours. [Quick Connect](/guide/first-launch#quick-connect) asks in its own sheet instead: choose another nickname and **Try Again**.

## Link Previews Aren't Showing

Check these, roughly in order:

- **Is media off for this channel?** <Device mac>Look at the picture icon in the channel header, or right-click the channel.</Device><Device ipad>Look at the picture icon in the channel header, or touch and hold the channel.</Device><Device iphone>Touch and hold the channel in the sidebar: its menu says **Enable Inline Media** while media is off.</Device> See [Inline media & privacy](/guide/inline-media#per-channel).
- **Settings → Media.** Is **Load previews automatically** on? If it's off, <Device mac>click</Device><Device touch>tap</Device> a link's **Load Preview** button instead. **Show link previews** can also be off on its own, and with **Videos** set to **Off** there's no player.
- **A blocked preview.** A small chip such as "Adult site · preview blocked" or "Blocked site" says why; <Device mac>click</Device><Device touch>tap</Device> **Show Once** or **Always Allow**. See [Blocked previews](/guide/inline-media#blocked-previews).
- **Site rules.** Does **Settings → Media → Site Rules** set the site to **Nothing** or **Text only**, or is **Only load previews from sites listed here** on? See [Site rules](/guide/inline-media#site-rules).
- **Image size.** Images larger than the limit (10 MB by default) show a placeholder you can <Device mac>click</Device><Device touch>tap</Device>.
- **Local addresses.** Vela never previews links to `localhost`, private IP addresses or `.local` names.
- **The site itself.** Some sites block automated requests or need a login, so there's nothing to show. A failed preview is retried after a while.

### A Link Shows No Preview, or Only the Site's Name {#bot-check}

Some sites, such as IMDb, only show their page to a browser and answer apps with a bot check. Vela gets past most of these by loading the page in a private Safari engine session ([Sites that need a browser](/guide/inline-media#sites-that-need-a-browser)):

- **Is Load previews from sites that need a browser on?** It's in **Settings → Media → Loading**, and on by default. With it off, those sites show only their name.
- **Wait a moment.** These previews take a second or two longer than others, and Vela loads one such page at a time.
- **Some checks want a person.** A site that asks you to solve a puzzle, or blocks apps outright, can't be previewed. Vela doesn't try that link again until it restarts.
- **A site rule, the adult-site filter or Load Preview** comes first: Vela never opens a blocked site or your local network in the engine, and loads nothing until you <Device mac>click</Device><Device touch>tap</Device> **Load Preview** when previews don't load automatically.

A video card that won't play may be a video its owner doesn't allow to be embedded. <Device mac>Right-click</Device><Device touch>Touch and hold</Device> it and choose **Open in Browser**.

## Reactions, Replies or Typing Indicators Are Missing

They need the server, and any bouncer in between, to support IRCv3 message tags. Older ZNC versions don't pass them through. See [Reactions, replies & typing](/guide/reactions-replies-typing#when-do-these-work).

## Notifications Don't Appear

- Check <Device mac>**System Settings → Notifications → Vela**</Device><Device touch>**Notifications → Vela** in the Settings app</Device> and any Focus that might be filtering it.
- Check **Settings → Notifications** in Vela.
- Vela doesn't notify you about the conversation you're looking at while Vela is in front.
- Muted channels only notify you when someone mentions you.
- Messages a [bouncer](/guide/bouncers) replays when Vela connects never notify you. Mentions among them are in [Activity](/guide/activity)<Device mac> (<kbd>⇧⌘A</kbd>)</Device><Device touch> (the bell at the top of the conversation)</Device>, which lists every mention in your channels, banner or not.

::: device touch
On iPhone and iPad, Vela notifies you only while it's running: while it's open, and for 25 seconds after you switch to another app. It has no push notifications, so nothing comes while it's been in the background for longer, or after it's closed. See [Vela in the Background](#background).
:::

## A Reply to Me Doesn't Count as a Mention {#replies}

- **Is Count replies to you as mentions on?** It's in **Settings → Notifications**, and on by default ([`highlight.replies`](/reference/settings#highlight.replies)).
- **Does the server support replies?** It takes IRCv3 replies (`+draft/reply`) and message IDs, from the server and any bouncer in between. See [When do these work?](/guide/reactions-replies-typing#when-do-these-work)
- **Is your message still loaded?** Vela recognizes a reply to you when your original message is still loaded in the channel.

See [Replies to you](/guide/notifications#replies).

## The Sidebar and Tabs Are Gone {#focus}

You're probably using the **Focus** layout, which shows only the conversation.

::: device mac
Switch channels with <kbd>⌘P</kbd> or <kbd>⌘1</kbd>–<kbd>⌘9</kbd>, or bring the sidebar or tabs back with **View → Layout → Sidebar** (or **Tabs on Top**, or **Tabs in Title Bar**).
:::

::: device iphone
Tap the conversation's name at the top to go to another conversation, or bring the sidebar or tabs back in **Settings → Presets**: choose **Sidebar**, **Tabs on Top** or **Tabs in Title Bar**. To open Settings in Focus, tap the gear at the end of the title bar, or touch and hold the conversation's name and choose **Settings…**.

With the Sidebar layout, the sidebar stays out of sight until you want it: swipe right on the conversation, or tap the sidebar button at the top left. If that button is gone, turn on **Sidebar and member buttons** in **Settings → Layout → iPhone and Narrow Windows**.
:::

::: device ipad
Tap the conversation's name at the top to go to another conversation, or bring the sidebar or tabs back in **Settings → Presets**: choose **Sidebar**, **Tabs on Top** or **Tabs in Title Bar**. To open Settings in Focus, tap the gear at the end of the title bar, or touch and hold the conversation's name and choose **Settings…**.

If the sidebar is a thin rail of icons, it's collapsed: tap the sidebar button at its top to bring it back. If the conversation's edge casts a shadow on the rail and the member list is open, the sidebar has stepped back to make room for both: tap the sidebar button at its top, which hides the member list, or touch and hold it and choose **Keep Both Lists Open** (see [When There's No Room for Both Lists](/guide/member-list#no-room)). In a window too narrow for the panes side by side, the sidebar is a panel over the conversation, as on iPhone: swipe right for it.
:::

::: device mac
If the sidebar is a thin rail of icons beside an open member list, under the conversation's edge, it has stepped back to make room for both, as it does in a window under 910 points wide ([Window Sizes](/guide/window-sizes)): click the sidebar button at its top, which hides the member list, or right-click it and choose **Keep Both Lists Open** (see [When There's No Room for Both Lists](/guide/member-list#no-room)). To have it never step back on its own, turn off **Fit layouts to the window** ([Keep Your Layout at Every Size](/guide/window-sizes#turn-it-off)).
:::

See [Focus](/guide/presets#focus).

## Only One Tile Shows {#one-tile}

When the window is too small for every [tile](/guide/tiles) to have room for a few lines and its message box, Vela shows the active tile alone, and its header says "2 of 4". Make the window bigger<Device touch>, use a smaller text size</Device>, or <Device mac>click</Device><Device touch>tap</Device> "2 of 4" to go to another tile or **Untile**.<Device ipad> An iPad window too narrow for the sidebar beside the conversation always shows one tile at a time.</Device><Device iphone> With your iPhone upright and the keyboard up, the other tile folds to its header; tap it to switch.</Device> See [When the Tiles Don't Fit](/guide/tiles#folding).

## Spelling or Autocorrect Doesn't Behave as Expected {#typing}

::: device mac
**Check Settings → Messages → Typing.** Autocorrect, text replacements, and smart quotes and dashes follow your Mac's keyboard settings until you change them in Vela (or in the **Edit** menu, or by right-clicking the message field). After that, they stay the way you set them. Click **Use macOS Setting** to follow macOS again.
:::

::: device iphone
**Check Settings → Messages → Typing.** Autocorrect, and smart quotes and dashes, follow **Settings → General → Keyboard** in the Settings app until you change them in Vela. After that, they stay the way you set them. Tap **Use iOS Setting** to follow iOS again. Text replacements are the keyboard's own: set them up in **Settings → General → Keyboard → Text Replacement**.
:::

::: device ipad
**Check Settings → Messages → Typing.** Autocorrect, and smart quotes and dashes, follow **Settings → General → Keyboard** in the Settings app until you change them in Vela. After that, they stay the way you set them. Tap **Use iPadOS Setting** to follow iPadOS again. Text replacements are the keyboard's own: set them up in **Settings → General → Keyboard → Text Replacement**.
:::

**Some words are never corrected on purpose:** commands, nicks of people in the conversation, `#channels`, links, `:emoji:` codes and `` `code` ``. See [What's never corrected](/guide/sending-messages#irc-safe).

**Fields in Settings keep what you type.** The ones for nicknames, servers, logins, channels, highlight words, commands and the like never <Device touch>add capitals, </Device>autocorrect<Device touch> or curl quotes</Device>, whatever your typing settings, so `r3v` stays `r3v`. A field for a sentence, such as the kick reason, <Device mac>follows macOS</Device><Device touch>starts with a capital, as your keyboard does</Device>.

## Catch Me Up Doesn't Appear {#catch-me-up}

- **Is Apple Intelligence ready?** The box at the top of **Settings → AI Providers** says. Catch Me Up needs <Device mac>a Mac with Apple silicon, Apple Intelligence turned on in System Settings</Device><Device iphone>an iPhone that supports Apple Intelligence, with it turned on in the Settings app</Device><Device ipad>an iPad that supports Apple Intelligence, with it turned on in the Settings app</Device>, its model downloaded, and a supported language. See [What you need](/guide/apple-intelligence#requirements).
- **Are enough messages new?** The button waits for 25 new messages by default (**Show the button after**). To catch up on fewer, <Device mac>right-click</Device><Device touch>touch and hold</Device> the channel and choose **Catch Me Up**.
- **Is Offer Catch Me Up in busy channels on?** Turned off, it removes Catch Me Up everywhere: the button, the channel's menu, Search or Commands and Siri.
- **Is anything new?** The button sits on the **New** marker, so it only appears in a channel with messages you haven't read. **Catch Me Up** in the channel's menu or Search or Commands works either way: with nothing new, it shows the summary you made there earlier, or says there's nothing new and when the button will be back.
- **Using a bouncer?** Messages ZNC, soju or a server with chat history replays when Vela connects count as new once they're newer than where you stopped reading. A channel Vela has never had open starts counting when it first joins, so its older history stays read. See [Bouncers](/guide/bouncers).
- **Did you go to another channel?** A summary keeps going while you're elsewhere, and its card is there when you come back. After you've read the channel, choose **Catch Me Up** again to see it.
- **Does the card say "Waiting…"?** Summaries are written one at a time, in the order you asked for them, so a card waits while another channel's summary is written. It starts on its own when its turn comes; dismiss it to take it out of line.
- **Is the New line turned off?** With **Show the New line** off (Settings → Messages → Unread Messages) there's no button. <Device mac>Right-click</Device><Device touch>Touch and hold</Device> the channel and choose **Catch Me Up**, or use Search or Commands.

If a summary looks wrong, <Device mac>click</Device><Device touch>tap</Device> a topic to read the messages behind it, or <Device mac>click</Device><Device touch>tap</Device> **Regenerate**. Summaries can contain mistakes.

If the card says it skipped some messages, Apple Intelligence's safety checks declined that part of the conversation; the rest is summarized. "This conversation's language isn't supported for summaries yet" means people are writing in a language Apple Intelligence can't summarize; changing your settings won't help.

## Translate Isn't Offered {#translate}

- **It's for other people's messages** in a language other than the one in **Settings → Intelligence → Translate into**.
- **The message needs enough words** for its language to be clear. Short replies, emoji and bare links aren't offered.
- **The system must be able to translate between the two languages.**
- **A declined download** stops automatic translation from that language. Choose **Translate** on one of its messages to be asked again.

## Ollama or LM Studio Isn't Found {#local-models}

::: device mac

- **Is it running?** Ollama's server starts when you open Ollama (its icon is in the menu bar). LM Studio's server has to be turned on, in its **Developer** tab. Then click **Look Again** in **Settings → AI Providers → On This Mac**.
- **Is it on its usual port?** Vela looks on `127.0.0.1`, at port 11434 for Ollama and 1234 for LM Studio. For another port, or a server on another Mac, add it by hand: **Add Provider → Other OpenAI-Compatible Server**. See [Other servers](/guide/ai-models#local-servers).
- **No models yet?** Vela still finds it, and says it has no models. Download one in Ollama or LM Studio, then **Test** it in **Settings → AI Providers**.

:::

::: device touch
On iPhone and iPad, Vela doesn't look for Ollama or LM Studio, and **Settings → AI Providers** has no **On This Mac**: they run on a Mac. A server elsewhere on your network can be added by hand, with **Add Provider → Other OpenAI-Compatible Server**. See [Other servers](/guide/ai-models#local-servers).
:::

## A Key Doesn't Pass Test Connection {#api-key}

- **"Didn't accept this key":** copy the whole key again from the provider's page (**Get a Key** opens it), or make a new one. Each provider's keys start the same way: `sk-` for OpenAI, `sk-ant-` for Anthropic and `AIza` for Google Gemini, and the sheet says when a key looks like another provider's.
- **"Out of credit or over its limit":** OpenAI and Anthropic need credit on your account; Gemini's free tier has limits. Check billing with the provider.
- **"Couldn't reach":** check your internet connection. It also appears when the provider is busy or slow to answer. **Continue Anyway** adds the provider, and Vela tries the key when it's first used.

## Catch Me Up or a Recap Fails with Your Own Model {#ai-provider-errors}

The card or the Recap says what went wrong, with **Try Again**, **Try with Apple Intelligence** where it can run, and **Open Settings** when a key, an address or a model needs fixing. Vela never switches to another provider on its own.

- **"Vela needs your OK before it sends messages to …":** choose **Review…**, then **Allow and Continue**, or **Allow…** in **Settings → AI Privacy**. Siri can't ask for your OK, so catch up in Vela once first.
- **"… didn't accept your API key" or "There's no API key for …":** on the provider's row in **Settings → AI Providers**, choose **Remove Key** and paste a new one.
- **"Your … account is out of credit or over its usage limit":** add credit, or check your plan, on the provider's website.
- **"Couldn't connect to …":** the server isn't running, or its address is wrong. Open Ollama, or turn on LM Studio's server in its **Developer** tab.
- **"… doesn't offer the model …":** choose **Test** on the provider's row to refresh its list, then choose another model.
- **"… is turned off in Settings → AI Providers" or "The model chosen for this isn't set up any more":** turn the provider back on, or choose another model.
- **A model on your Mac seems to miss part of the conversation:** set the server's **Context** to what it loads models with.

See [When something goes wrong](/guide/ai-models#problems) for every message.

## Siri or Shortcuts Doesn't Find Vela {#siri}

::: device mac
Open Vela once, so macOS registers its actions. If Vela's actions still don't appear, check that there's **only one copy of Vela.app** on your Mac (an old copy in Downloads, or one you built yourself, confuses macOS about which to use), delete the others, and open Vela from Applications.
:::

::: device touch
Open Vela once, so <Device iphone>iOS</Device><Device ipad>iPadOS</Device> registers its actions.
:::

See [Siri, Shortcuts & Spotlight](/guide/siri-shortcuts#troubleshooting).

**Siri doesn't understand "Catch Me Up in Vela" and the other phrases.** They're in English, so they work when Siri's language is English (<Device mac>**System Settings → Apple Intelligence & Siri → Language**</Device><Device touch>**Language**, in **Settings → Apple Intelligence & Siri**, or **Settings → Siri**</Device>). In other languages, use Vela's actions in the **Shortcuts** app instead.

## A vela:// Link or a Script Doesn't Work {#links-and-scripts}

- **A link brings Vela forward with a note instead.** The note says why: a channel you're not in, a name on more than one network (add `network=` to the link), or a part of the link Vela doesn't know. See [What links can't do](/guide/automation#link-safety).

::: device mac

- **Alfred, Raycast or a script isn't allowed to control Vela.** Turn on **Vela** under that app in **System Settings → Privacy & Security → Automation**. See [Alfred & Raycast](/guide/alfred-and-raycast#troubleshooting).
- **A script's error** has a number and says what's wrong. See [Errors](/guide/automation#errors).

:::

## A Channel Link Opens the Browser Instead of Vela {#channel-links-open-the-browser}

A [channel link](/guide/joining-channels#share) (`https://velairc.app/join/?server=…&channel=…`) opens Vela when Vela is installed, and velairc.app's page otherwise. If it opens the page anyway, its **Open in Vela** button still works. To have links open Vela straight away:

- **Open Vela once** after installing it. Your Mac, iPhone or iPad learns which links Vela opens from velairc.app as Vela is installed and first opened, which can take a minute or two, and needs an internet connection.

::: device mac

- **Keep one copy of Vela.** Only one app opens these links: with Vela from this site and from the Mac App Store, an old copy in Downloads, or one you built yourself, macOS picks one, maybe not the one you use. Delete the others and open Vela from Applications. A build you make yourself without a developer team never opens them; `vela://` links still work there.

:::

::: device touch

- **Touch and hold the link** and choose **Open in “Vela”**. If you once chose **Open in Safari**, iOS keeps opening those links in Safari until you do.

:::

- **A link on velairc.app itself,** or typed in the address bar, opens the page: browsers open links to the site you're on as pages. Use **Open in Vela**.
- **Some apps open links in a browser of their own.** Use **Open in Vela** on the page, or open the link in Safari.

## macOS Asks About the Keychain <Badge text="Mac" /> {#macos-asks-about-the-keychain}

Vela keeps passwords, channel keys and API keys in the keychain iCloud Keychain uses, where only Vela can read them, and client certificates in your login keychain, where macOS lets only the copy of Vela that saved them read them. Every release is signed by the same developer, so updating Vela never asks.

Versions before 2.0 kept everything in the login keychain. The first time Vela 2.0 opens, it moves your passwords and keys out of it, without asking about the ones Vela saved. Vela 1.x can't see them after that: see [Going back to Vela 1.x](/guide/icloud-sync#troubleshooting).

macOS does ask, once for each item, when a differently signed copy of Vela saved it in the login keychain: for example, if you built Vela yourself and then installed a release. Enter your Mac password and click **Always Allow**, and it won't ask about that item again. If you click **Deny** for a password Vela is moving, Vela leaves it in the login keychain and doesn't ask again, so enter that password in Vela again. For a client certificate, logging in fails until you allow it.

## A Theme or settings.json Has a Mistake

Vela never leaves you with a broken window. If a theme file can't be read, Vela keeps the last version that worked and explains the problem in **Settings → Appearance**. [Creating themes → Troubleshooting](/customize/creating-themes#troubleshooting) explains each message.

If `settings.json` can't be read, Vela keeps your last good settings and says where the problem is in **Settings → Advanced** ("settings.json is invalid; keeping previous values. Line 3, column 3: Expected a comma."). It won't write to the file until you fix it, so nothing you typed is lost.

::: device mac
Click **Open JSON View** to fix it right there: the [JSON view](/customize/settings-editor#problems) underlines the mistake and lists every problem, and the bottom bar says how many are left.

Saved settings.json in another editor while you had unsaved changes in the JSON view? The view says **settings.json changed on disk.** Choose **Reload** to take the other version, or **Keep My Changes** to keep yours and save over it. See [Unsaved changes](/customize/settings-editor#unsaved).
:::

::: device touch
On iPhone and iPad, only Vela writes its own settings.json, so a mistake usually comes from the shared copy in iCloud Drive. **Settings → iCloud Sync** then says "settings.json in iCloud isn't valid, so it waits until it's fixed.", and your settings stay as they are until then. Fix the file in the Files app, under **iCloud Drive → Vela**, or on a Mac.
:::

## Where Vela Keeps Your Files {#where-files-live}

::: device mac
Vela is sandboxed, so everything lives in its container:

```text
~/Library/Containers/io.github.r3volution11.Vela/Data/Library/Application Support/Vela/
```

:::

::: device touch
On iPhone and iPad, these are inside Vela, where only Vela can open them:
:::

| File or folder | Holds |
| --- | --- |
| `settings.json` | Your [settings](/customize/settings-json) |
| `networks.json` | Your networks (never passwords) |
| `Themes/` | Your own themes |
| `vela.sqlite` | Your channels and read positions, plus message history, [Activity](/guide/activity) and cached link previews if [Save message history](/guide/messages-and-layouts#scrollback-and-history) is on |
| `Logs/` | On a Mac, [chat logs](/guide/chat-logs), if you turned them on and didn't choose another folder |
| `Sync/` | The copies from the last [iCloud sync](/guide/icloud-sync), if you turned it on, which tell Vela what changed since |

::: device mac
**Settings → Advanced → ⋯ → Reveal Data Folder** opens it in Finder. Passwords, channel keys and API keys are in your keychain (in iCloud Keychain, if you sync them), and client certificates in your login keychain, all under `io.github.r3volution11.Vela`.
:::

::: device iphone
Chat logs are the exception: unless you chose another folder, they're in the Files app, under **On My iPhone → Vela → Logs**. **Show in Files**, under **Chat Logs** in **Settings → Messages**, opens them. Passwords, channel keys and API keys are in Vela's keychain (in iCloud Keychain, if you sync them), and client certificates stay on the iPhone.
:::

::: device ipad
Chat logs are the exception: unless you chose another folder, they're in the Files app, under **On My iPad → Vela → Logs**. **Show in Files**, under **Chat Logs** in **Settings → Messages**, opens them. Passwords, channel keys and API keys are in Vela's keychain (in iCloud Keychain, if you sync them), and client certificates stay on the iPad.
:::

## Resetting Vela {#reset}

::: device mac

- **Reset one setting**: in **Settings → Advanced**, hover it and choose **⚙ → Reset Setting**, or delete its line from `settings.json`.
- **Reset all settings** to their defaults: choose **Settings → Advanced → ⋯ → [Reset All Settings…](/customize/settings-editor#reset-all)**. Your networks, themes and history stay, and so do keys Vela doesn't know. Or quit Vela and delete `settings.json` (or move it somewhere as a backup).
- **Start completely fresh**: quit Vela, then delete the whole `Vela` folder above. This removes your networks, themes and message history. To remove saved passwords too, open **Keychain Access** and delete the items named `io.github.r3volution11.Vela`. If you sync passwords with [iCloud](/guide/icloud-sync), that removes them from your other devices too.

:::

::: device touch

- **Reset one setting**: in **Settings → Advanced**, tap the **⚙** beside it (or touch and hold its name) and choose **Reset Setting**.
- **Reset all settings** to their defaults: choose **Settings → Advanced → ⋯ → [Reset All Settings…](/customize/settings-editor#reset-all)**. Your networks, themes and history stay, and so do keys Vela doesn't know.
- **Start completely fresh**: delete Vela (touch and hold its icon on the Home Screen, then choose **Remove App** and **Delete App**), and install it again from the App Store. That removes its networks, themes, settings, message history and chat logs kept in Vela's folder. If you sync with [iCloud](/guide/icloud-sync), turning sync on again brings back what's in iCloud.

:::

## FAQ

### I Can't Find a Setting

<Device mac>Type what you're looking for in the **Search** field at the top of the Settings sidebar.</Device><Device touch>Open **Settings → Advanced** and type what you're looking for in its **Search** field, or choose **Settings: Search…** in Search or Commands.</Device> Vela searches every setting, by name, key, description and value, and shows the matches in **Settings → Advanced**. See [Settings editor](/customize/settings-editor#search).

Two settings have moved: **Reconnect automatically** is in **Settings → Networks**, and **Keep messages** is in **Settings → Messages → History**.

### Columns Turned Into Modern {#columns-became-modern}

In a narrow window or tile, Columns' time and name columns would leave the messages a word or two a line, so Vela shows Modern there instead, and Columns again once there's room. A card says so the first time, with **Keep Columns**. To keep Columns at every size, turn off **Fit layouts to the window**, the first row of **By Window Size** in **Settings → Messages**, which keeps your whole layout at every size, or choose **Columns** for **Narrow** and **Medium** there, which keeps just Columns. The sidebar stepping back to its rail while the member list shows, and Comfortable spacing showing as Standard in a short window, work the same way. See [Window Sizes](/guide/window-sizes).

### My Messages Are Gone After I Restart Vela {#history-gone}

**Save message history** is off unless you turn it on (in **Settings → Messages → History**), so messages are kept only while Vela is open. A bouncer or a server with chat history fills your channels in again when you reconnect. Your channels and where you stopped reading are saved either way. To keep messages on this device, turn on **Save message history**. See [Scrollback and history](/guide/messages-and-layouts#scrollback-and-history).

If you used Vela before this setting existed, nothing changed for you: your history is still saved. After the update, a card in the corner of the main window says so once the window settles, with **Open History Settings** and **OK**; it comes back each time you open Vela until you answer it.

### ⌘W Closed a Channel Instead of the Window <Badge text="Mac" /> {#command-w}

<kbd>⌘W</kbd> closes the tab, as in a browser: it does what the selected tab's **×** does, and asks first where that asks. <kbd>⇧⌘W</kbd> closes the window. With [tiles](/guide/tiles), <kbd>⌃⌘W</kbd> closes just the tile and keeps its conversation open. Closed something by mistake? <kbd>⌘Z</kbd> right away, or **File → Reopen Closed Channel** (<kbd>⇧⌘T</kbd>), brings it back. See [Leave or remove](/guide/joining-channels#leave-or-remove).

### Which macOS Versions Does Vela Support? <Badge text="Mac" /> {#which-macos-versions-does-vela-support}

macOS 26 Tahoe or later, on Apple silicon and Intel Macs. Catch Me Up and Writing Tools need Apple Intelligence, which needs Apple silicon (Catch Me Up and Recap also work with [a model of your own](/guide/ai-models), on any Mac); [translation](/guide/apple-intelligence#translate-messages) doesn't. On macOS 27, [Siri can do more](/guide/siri-shortcuts#macos-27) with Vela.

### Which iPhones and iPads Does Vela Support? <Badge text="iPhone & iPad" /> {#iphone-and-ipad-versions}

iOS 26 or iPadOS 26 or later. Catch Me Up and Writing Tools need Apple Intelligence, on an iPhone or iPad that supports it (Catch Me Up and Recap also work with [a model of your own](/guide/ai-models)); [translation](/guide/apple-intelligence#translate-messages) doesn't. Vela for iPhone and iPad comes from the App Store: see [Install](/guide/install#iphone-and-ipad).

### Does Vela Send My Messages to an AI Service?

Not unless you set one up. You can choose [a model of your own](/guide/ai-models) (OpenAI, Anthropic, Google Gemini, or Ollama or LM Studio on your Mac) for Catch Me Up and Recap; Vela then asks first, and sends it the messages you ask about, their nicks and your nick, never channel or network names. **Settings → AI Privacy** says what each one gets, and takes your OK back. See [AI privacy](/guide/ai-privacy). Otherwise, [Catch Me Up](/guide/apple-intelligence#catch-me-up) summaries and [translations](/guide/apple-intelligence#translate-messages) are made on your device by Apple's on-device models, and Vela has no server of its own. A later version will let you send long catch-ups to Apple's [Private Cloud Compute](/guide/apple-intelligence#private-cloud-compute) (macOS 27 or later, off by default), where requests are encrypted and not stored, and Apple can't read them. This version never does. [Writing Tools](/guide/sending-messages#writing-tools), which you start yourself, is Apple's feature, and Apple Intelligence handles it as it does in any app. See [Privacy](/help/privacy#apple-intelligence).

### Is Vela Free?

Yes. Vela is free and open source under the [Mozilla Public License 2.0](/help/license), with no ads, accounts or in-app purchases.

### Does Vela Update Itself?

::: device mac
It depends on where it came from. Vela from the Mac App Store has no updater of its own: the App Store updates it, and it has no **Settings → Updates** or Beta channel. See [Mac App Store or Direct Download](/guide/install#editions).

Vela for Mac downloaded from velairc.app updates itself, from version 1.1. It checks once a day and offers a new version when you open Vela; **Vela → Check for Updates…** checks right away, and **Settings → Updates** turns the checks off, installs updates automatically or gets betas too. Vela 1.0 has no updater, so it never offers 1.1: download the new version from the [Install](/guide/install#from-1-0) page and replace the old one, once. After that, updates come to you. See [Updates](/guide/updates).
:::

::: device touch
The App Store updates it, as it does your other apps. Vela for iPhone and iPad has no updater of its own, and no **Settings → Updates** or Beta channel.
:::

### An Update Won't Install <Badge text="Mac" /> {#an-update-won-t-install}

Make sure Vela is in your **Applications** folder and you opened it from there. An app running from the disk image or from **Downloads** can't replace itself. See [Updates](/guide/updates#troubleshooting).

### Vela Says a Beta Changed My Message History <Badge text="Mac" /> {#beta-history}

A beta used your message history, and the version you opened is older than it. To keep the history safe, Vela doesn't open it: saved messages don't show and new ones aren't saved, and nothing is deleted. Choose **Switch to Beta** to get the newest beta, which can read it, or wait for a stable version newer than the beta. See [Stable and Beta Versions](/guide/updates#channels).

Vela from the Mac App Store has no betas, so it says "A newer Vela changed your message history", with **OK**: this can happen after you used a beta of the direct download on the same Mac. Update Vela from the App Store once a version newer than that beta is out, or use the direct download until then.

### Can I Search My Messages?

Yes. <Device mac>Click the **Search or Commands** field in the title bar, or press <kbd>⇧⌘F</kbd>, and type</Device><Device iphone>Tap the magnifying glass at the top of the conversation and type</Device><Device ipad>Tap the **Search or Commands** field in the title bar (or the magnifying glass in its place), and type</Device> to search your saved history and what your open channels hold. See [Search or Commands](/guide/command-palette#search-or-commands) and [Message search](/guide/automation#message-search). With **Save message history** on, you can also let [Spotlight](/guide/siri-shortcuts#messages-in-spotlight) search them.

### Can I Sync Vela Between My Devices? {#sync}

Yes. Turn on [iCloud sync](/guide/icloud-sync) to keep your networks, passwords, themes and settings the same on your Macs, iPhones and iPads. Message history stays on each device; with a [bouncer](/guide/bouncers), each one gets it from there.

### Can I Upload Images?

Not yet. Image uploads and DCC are on the [roadmap](https://github.com/r3volution11/Vela-IRC/blob/main/ROADMAP.md). To script Vela, see [Links & AppleScript](/guide/automation).

### How Do I Register My Nickname?

Registration is handled by each network's services, usually NickServ. On Libera.Chat, for example, `/msg NickServ REGISTER yourpassword you@example.com`. Check your network's documentation. Once registered, set **Authentication** to **SASL PLAIN** in the network's settings so Vela logs you in automatically.

### Where Can I Get Help? {#get-help}

Join **#vela** on **Libera.Chat**, Vela's own channel, and ask there.

- **In Vela:** if you don't have Libera.Chat yet, add it as a network: server `irc.libera.chat`, port `6697`, **Use TLS** on. Then type `/join #vela`.
- **In a browser:** [web.libera.chat/#vela](https://web.libera.chat/#vela).

IRC is live chat, so stay a while if nobody answers right away.

### How Do I Report a Bug or Ask for a Feature?

Open an issue on [GitHub](https://github.com/r3volution11/Vela-IRC/issues/new/choose). Include your device, its system version and Vela's version and, if it's a connection problem, which network or bouncer you use. **Never paste passwords or private logs.**
