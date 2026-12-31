---
title: Apple Intelligence & Translation
description: Catch up on busy IRC channels with on-device Apple Intelligence summaries, translate messages from other languages, and proofread with Writing Tools in Vela.
covers: [ai-providers, ai-privacy]
---

# Apple Intelligence & Translation

Vela uses Apple's built-in intelligence to help with busy channels and other languages:

- **[Catch Me Up](#catch-me-up)** summarizes what you missed in a channel.
- **[Recap](/guide/recap)** writes a fuller report of a channel, a network or everything, for anyone or one person, over any span, <Device mac>in a window of its own</Device><Device touch>over the conversation</Device>.
- **[Translate](#translate-messages)** shows messages from other languages in yours.
- **[Writing Tools](#writing-tools)** proofreads and rewrites what you type.

Summaries, Recaps and translations are made on your device. Vela doesn't send your conversations to Apple, to a server of its own or anywhere else, unless you choose [a model of your own](/guide/ai-models) for Catch Me Up or Recap: <Device mac>a model on your Mac with Ollama or LM Studio, or OpenAI, Anthropic or Google Gemini</Device><Device touch>OpenAI, Anthropic or Google Gemini, or a model on a computer on your network</Device>. See [Privacy](#privacy) and [AI privacy](/guide/ai-privacy) for the details. ([Private Cloud Compute](#private-cloud-compute) for long catch-ups, which you'll be able to turn on, comes in a later version.)

## What You Need {#requirements}

Catch Me Up, Recap's summaries and Writing Tools use **Apple Intelligence**, so they need:

- <Device mac>a Mac with Apple silicon</Device><Device iphone>an iPhone 15 Pro or later</Device><Device ipad>an iPad with an M1 or A17 Pro chip or later</Device>;
- Apple Intelligence turned on in **<Device mac>System Settings</Device><Device touch>Settings</Device> → Apple Intelligence & Siri**, with its model downloaded (<Device mac>macOS</Device><Device iphone>iOS</Device><Device ipad>iPadOS</Device> downloads it after you turn Apple Intelligence on);
- a language Apple Intelligence supports.

**Translation doesn't need Apple Intelligence**, so it also works on a Mac, iPhone or iPad that can't run it. Neither do Catch Me Up and Recap when they use [a model of your own](/guide/ai-models).

## The Settings Pane {#settings}

<Screenshot src="/screenshots/settings-intelligence.webp" alt="Settings → Intelligence: the Catch Me Up section, with Offer Catch Me Up in busy channels on and Show the button after 25 new messages; the Recap section with Offer Recap on; Translation; Writing Tools; links to AI Providers and AI Privacy; and a link to Integrations for Siri, Shortcuts and Spotlight" alt-iphone="Settings → Intelligence on iPhone: the Catch Me Up section, with Offer Catch Me Up in busy channels on and Show the button after 25 new messages; the Recap section with Offer Recap on; Translation; Writing Tools; links to AI Providers and AI Privacy; and a link to Siri & Spotlight" alt-ipad="Settings → Intelligence on iPad: the Catch Me Up section, with Offer Catch Me Up in busy channels on and Show the button after 25 new messages; the Recap section with Offer Recap on; Translation; Writing Tools; links to AI Providers and AI Privacy; and a link to Siri & Spotlight" caption="Settings → Intelligence." />

Open it from Settings<Device mac> (<kbd>⌘,</kbd>)</Device><Device touch>, the gear at the bottom of the sidebar, or at the end of the title bar with tabs or in Focus</Device>. **Settings → Intelligence** is about what the features do: it has a section each for Catch Me Up, [Recap](/guide/recap), Translation and Writing Tools, then links to the two panes after it, and to [Siri, Shortcuts and Spotlight](/guide/siri-shortcuts) in <Device mac>**Settings → [Integrations](/guide/integrations)**</Device><Device touch>**Settings → [Siri & Spotlight](/guide/integrations)**</Device>. Its subtitle says where summaries are made.

The AI panes come next in <Device mac>the Settings sidebar</Device><Device touch>Settings' list</Device>:

- **Settings → [AI Providers](/guide/ai-models)**: where the models come from. Apple Intelligence's status, the default model, OpenAI, Anthropic or Google Gemini with your own key, and, on a Mac, Ollama or LM Studio, which Vela finds for you.
- **Settings → [AI Privacy](/guide/ai-privacy)**: what's sent where, plainly, with each provider's permission and policies.

At the top of **AI Providers**, a box says whether Apple Intelligence is ready. While it isn't, and Catch Me Up or Recap uses it, **Intelligence** shows the same box, with **AI Providers** to choose a model of your own instead:

| Status | What it means |
| --- | --- |
| **Apple Intelligence is on** | Everything's ready. |
| **Apple Intelligence is off** | <Device mac>Click **Open System Settings** and turn it on in **Apple Intelligence & Siri**.</Device><Device touch>Turn it on in **Settings → Apple Intelligence & Siri**.</Device> |
| **Not available on this <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device>** | Apple Intelligence needs a Mac with Apple silicon, an iPhone 15 Pro or later, or an iPad with an M1 or A17 Pro chip or later. Translation still works. |
| **Apple Intelligence is getting ready** | <Device mac>macOS</Device><Device iphone>iOS</Device><Device ipad>iPadOS</Device> is still downloading the model. Catch Me Up is ready, and this box says so, as soon as the download finishes. |
| **Language not supported yet** | Apple Intelligence doesn't support your <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device>'s language yet.<Device mac> **Open System Settings** takes you there.</Device> |

While Apple Intelligence isn't available, the Catch Me Up settings are dimmed, unless Catch Me Up uses [a model of your own](/guide/ai-models).

## Catch Me Up

<Screenshot src="/screenshots/ai-catch-up.webp" alt="A Catch Me Up card under the New marker in #swift: “While You Were Away · 4 messages”, a one-line overview, a topic with who took part, a note that it was summarized on this Mac, and an Open Full Recap button" alt-iphone="A Catch Me Up card under the New marker in #swift on iPhone: “While You Were Away · 4 messages”, a one-line overview, a topic with who took part, a note that it was summarized on this iPhone, and an Open Full Recap button" alt-ipad="A Catch Me Up card under the New marker in #swift on iPad: “While You Were Away · 4 messages”, a one-line overview, a topic with who took part, a note that it was summarized on this iPad, and an Open Full Recap button" caption="Catch Me Up in #swift." />

Come back to a busy channel and a **Catch Me Up** button appears at the end of the **New** marker, the line that shows where you stopped reading. <Device mac>Click</Device><Device touch>Tap</Device> it, and a card opens right there, under the marker:

- **An overview** of what happened, written as you watch.
- **Topics**, each with a title, who took part and a one-line summary. <Device mac>Click</Device><Device touch>Tap</Device> a topic to jump to its first message, which is briefly highlighted. A topic Apple Intelligence couldn't place in the conversation has no link.
- **You were mentioned**, when people said something to you.

<DeviceVideo name="catch-up" alt="In a busy channel, the Catch Me Up button at the end of the New line is chosen. A card opens under it and fills in as it's written: an overview, then topics with who took part. Choosing a topic jumps to its first message." />

The buttons at the top of the card copy the summary (**Copy Summary**), write a new one (**Regenerate**) and close the card (**Dismiss**). The card stays until you dismiss it. Go to another channel while it's being written and it keeps going: it's there, finished, when you come back.

**Open Full Recap**, under the card, opens a [Recap](/guide/recap) of the same messages: a fuller report <Device mac>in a window of its own</Device><Device touch>over the conversation</Device>, with what was decided, who said they'd do what, the links shared and **More detail** on anything. Use it when there's more than a card covers.

**Messages your bouncer replays count as new.** When Vela connects to ZNC, soju or a server with chat history, the messages it replays from while you were away count as unread once they're newer than where you stopped reading, so the New line and Catch Me Up cover them. See [Bouncers](/guide/bouncers).

### When the Button Appears

The **Catch Me Up** button shows when all of these are true:

- **Offer Catch Me Up in busy channels** is on in **Settings → Intelligence**. It's on by default.
- Apple Intelligence is ready, or Catch Me Up uses [a model of your own](/guide/ai-models).
- At least **25** messages are new. Change the number with **Show the button after**: 10, 25, 50 or 100 new messages.
- The **New** line is showing. The button sits on it, so with **Show the New line** turned off in **Settings → Messages → Unread Messages**, there's no button. See [Unread messages](/guide/messages-and-layouts#unread-messages).

You can also catch up whenever you like, however little is new, even with the button or the New line turned off:

- <Device mac>Right-click</Device><Device touch>Touch and hold</Device> a channel or conversation (in the sidebar, the rail or the tabs) and choose **Catch Me Up**.
- Run **Buffer: Catch Me Up** from [Search or Commands](/guide/command-palette#run-a-command)<Device touch> (touch and hold the conversation's name and choose **Commands…**)</Device>.
- Ask Siri, "Catch Me Up in Vela". See [Siri, Shortcuts & Spotlight](/guide/siri-shortcuts).

Without the New line, the card opens where the new messages start, just above the first one.

**With nothing new,** Catch Me Up shows the summary you made earlier in that channel, until you quit Vela, so a stretch you've since read is still there. If there's no earlier summary, a card at the end of the conversation says there's nothing new, and when the button will be back. In Search or Commands, the command says which you'll get: **earlier summary** or **nothing new**.

**Offer Catch Me Up in busy channels** turns Catch Me Up off everywhere: the button, the menu item and the palette command go, open cards close, and Siri says it's turned off in Vela's settings.

In settings.json, the switch is [`intelligence.catchUp`](/reference/settings#intelligence.catchUp) and the number is [`intelligence.catchUpThreshold`](/reference/settings#intelligence.catchUpThreshold), which takes any number.

### Another Model {#models}

Catch Me Up uses the **Default model** in **Settings → AI Providers**, which is **Automatic (Apple)** until you choose another, or the **Model** in its own section of **Settings → Intelligence** (there once you've added a provider). The card's footer says which model wrote the summary, such as "Summarized by Claude Opus 5.5 (Anthropic).", and once you've added a provider, **Change** writes it again with another. **Buffer: Catch Me Up With…** in Search or Commands picks the model first, and Siri uses Catch Me Up's model too.

The first time Catch Me Up would use a provider you haven't allowed, Vela shows what it would be sent and waits for your OK. OpenAI, Anthropic and Gemini usually read the whole stretch in one pass, so the parts and timings below are Apple Intelligence's. See [AI providers](/guide/ai-models).

### What It Reads, and How Long It Takes {#catch-up-limits}

- **The new messages, actions and notices** after the New marker (or where it would be, with the New line off). Joins, parts, other events, deleted messages, and anything the server, the network or a bouncer sent the channel itself (a server notice, say) are left out, and links are reduced to the site they point to.
- **At most the latest 600.** For a longer stretch, the card says "Covers the latest 600 messages." A [Recap](/guide/recap) reads up to 2,000.
- **It takes a while.** On a fast Mac, about 10 seconds for a few dozen messages and about a minute for 600, most of it spent reading the parts. A slower <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device>, or one on <Device mac>macOS</Device><Device iphone>iOS</Device><Device ipad>iPadOS</Device> 26.0–26.3 (whose model reads less at a time), can take a few minutes for a long stretch. You can go to another channel meanwhile.
- **Long stretches are read in parts.** The card counts them ("Reading… 3 of 8"), then says "Writing the summary…" until the first words appear. Before that, a short stretch says "Reading 40 messages…".
- **One summary at a time.** Ask in several channels and they're summarized in turn, in the order you asked, so your <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device> isn't running several at once. A card waiting its turn says so ("Waiting… 1 summary ahead"); dismiss it to take it out of line. A summary [Siri](/guide/siri-shortcuts#siri) is waiting for goes next.
- **Words never disappear.** If Apple Intelligence has to redo a pass (it ran out of room, say), what it wrote stays on the card, dimmed, with "Finishing…", until the new words arrive.
- **Heated channels are summarized too, neutrally.** Politics, arguments and name-calling are described as what was said and by whom, without taking sides or repeating the insults.
- **A part it won't summarize is skipped,** which is now rare. Apple Intelligence's safety checks can still decline part of a conversation. The rest is still summarized, and the card says how many messages it skipped. Only when it declines all of it does the card say it couldn't summarize the conversation.
- **A summary is kept until new messages arrive**, so opening the card again shows it straight away. **Regenerate** writes a fresh one.

### Private Cloud Compute for Long Catch-Ups {#private-cloud-compute}

::: info Private Cloud Compute is coming in a later version
In this version of Vela, every catch-up is summarized on your device, and there's no Private Cloud Compute switch. Apps need Apple's permission to use Private Cloud Compute, and Vela is waiting for it. Until then, it's only in development builds.
:::

*In a later version of Vela (see above).* On macOS 27 or iOS 27 and later, **Use Private Cloud Compute for long catch-ups** in **Settings → Intelligence** lets a long catch-up use Apple's [Private Cloud Compute](https://security.apple.com/blog/private-cloud-compute/): the larger Apple Intelligence model that runs on Apple's servers. It's **off by default**.

- **Only long catch-ups go.** A stretch the model on your device reads in one pass (on macOS 27, up to a couple of hundred messages of ordinary chat) is summarized on your device as always. One that would take several passes goes to Private Cloud Compute, which reads far more at once, so a few hundred messages are usually read in one go: quicker, and without the parts.
- **What's sent:** the messages in that stretch, with their nicks (links reduced to the site they point to, as always), and your nick, so the summary can say when you were mentioned. Not the channel's or the network's name.
- **Apple's guarantees:** the request is encrypted on its way to Private Cloud Compute, used only to write the summary, and not stored afterwards. Apple can't read it, and independent experts can check the software that runs it.
- **Everything else stays on your device:** short catch-ups, translation and the rest of Vela. Vela still sends nothing to its developers.
- **If it can't be used, your device does it.** When Private Cloud Compute isn't available, can't be reached, or you've reached its daily limit, the summary is made on your device instead, without asking. The card's footer says where each summary was made: "Summarized by Apple Intelligence with Private Cloud Compute", or "Summarized on this <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device> by Apple Intelligence" with the reason Private Cloud Compute wasn't used. After a failure, Vela waits about 10 minutes before trying it again.
- **Siri can answer long catch-ups itself** with it on. See [Siri, Shortcuts & Spotlight](/guide/siri-shortcuts#siri).

In settings.json, it's [`intelligence.privateCloudCompute`](/reference/settings#intelligence.privateCloudCompute), which only development builds know for now. It has no effect on macOS 26 or iOS 26.

If something goes wrong, the card says why and offers **Try Again**<Device mac>, or **Open System Settings** when Apple Intelligence needs attention</Device>. With a model of your own, see [When something goes wrong](/guide/ai-models#problems). When people are writing in a language Apple Intelligence can't summarize yet, the card says "This conversation's language isn't supported for summaries yet." That's about the conversation, not your <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device>'s language, so there's nothing to change in <Device mac>System Settings</Device><Device touch>Settings</Device>.

::: warning Summaries can contain mistakes
A summary can misread a conversation or leave out something that matters. Follow a topic's link to read the messages behind it before you act on it.
:::

## Translate Messages

<Screenshot src="/screenshots/ai-translate.webp" alt="#vela-offtopic with messages in Spanish, Japanese and German, each followed by its English translation and a “Translated from …” caption" caption="Automatic translation in #vela-offtopic." />

When someone writes in another language, <Device mac>right-click the message (or hover it and click **…**)</Device><Device touch>touch and hold the message</Device> and choose **Translate**. The translation appears under the original, in a quieter color, with a caption such as **Translated from Spanish**. <Device mac>Click</Device><Device touch>Tap</Device> the caption for **Translate Again** and **Hide Translation**. **Hide Translation** is in the message's menu too<Device mac>, which you also get by right-clicking the translation</Device>.

**Translate** is offered for other people's messages in a language other than the one you translate into, when your device can translate between the two. Your own messages are never translated.

With VoiceOver, use the message's **Translate** action. It's also offered on other people's messages whose language Vela hasn't checked yet; if such a message turns out to need no translation, VoiceOver says so.

While Vela works, the caption reads "Translating from Spanish…". If a translation fails, it reads "Couldn't translate from Spanish"; <Device mac>hover it for the reason, or click it</Device><Device touch>tap it</Device> and choose **Try Again**.

### Translate a Channel Automatically {#automatic}

<Device mac>Right-click</Device><Device touch>Touch and hold</Device> a channel or conversation in the sidebar or the tabs and choose **Options → Translate Messages Automatically**, or run **Buffer: Translate Messages Automatically** from Search or Commands. To cover every channel on a network, <Device mac>right-click</Device><Device touch>touch and hold</Device> the network and choose the same item.

- **Messages are translated as they scroll into view**, new ones included. Vela never translates a channel's whole history at once.
- **A translation you hide stays hidden.**
- **Languages your device can't translate**, or whose download you declined, are skipped quietly. A declined language comes back once you translate one of its messages by hand and download it.

**Settings → Intelligence → Translation** counts where it's on ("Translated automatically in 2 channels"), and **Clear** turns it off everywhere. In settings.json it's [`translation.autoTranslate`](/reference/settings#translation.autoTranslate).

### Languages and Downloads {#languages}

**Translate into** (in **Settings → Intelligence → Translation**) starts as **Same as <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device>**, your <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device>'s first preferred language. You can choose any language Apple supports, regional variants included. When you change it, translations on screen are redone in the new language, and the rest as they scroll back into view. In settings.json it's [`translation.language`](/reference/settings#translation.language).

The first time you translate from a language, **<Device mac>macOS</Device><Device iphone>iOS</Device><Device ipad>iPadOS</Device> asks to download it**. That's Apple's own prompt: each language downloads once, from Apple, and translation happens on your device from then on.

### What Can Be Translated {#translation-limits}

- **A message needs enough words** for its language to be clear: about a dozen letters, or a few Chinese, Japanese or Korean characters. Short replies, emoji and bare links aren't offered.
- **IRC bits are ignored** when Vela works out a message's language: nicks, links, channel names, `:emoji:` codes and code.

## Writing Tools

With Apple Intelligence on, Apple's **Writing Tools** can proofread or rewrite your message before you send it. <Device mac>Right-click in the message field and choose **Writing Tools**.</Device><Device touch>Select some of your message and choose **Writing Tools** in the menu that appears.</Device>

Writing Tools leaves commands, nicks, channel names, links and code alone<Device mac>, and its changes are one undo step</Device>. Turn it off with **Writing Tools** in **Settings → Messages → Typing**. See [Typing options](/guide/sending-messages#writing-tools).

## Privacy

- **With Apple Intelligence, Catch Me Up and Recap run on your device,** on the model that <Device mac>macOS</Device><Device iphone>iOS</Device><Device ipad>iPadOS</Device> keeps on it. The messages they read and the summaries they write stay on your device, and summaries are kept only in memory: a Recap only as long as its <Device mac>window</Device><Device touch>sheet</Device> is open.
- **Apple Intelligence reads the messages and your nick,** so the summary can say what was asked of "you". It isn't told the channel's, the network's or the server's name, or who a Recap is about, and what the server itself sent a channel isn't read at all.
- **Private Cloud Compute comes in a later version.** In it, you'll be able to send a catch-up too long for one pass on your device to Apple's Private Cloud Compute (macOS 27 or iOS 27 and later, off by default): encrypted, used only to write the summary, not stored, and not readable by Apple. See [Private Cloud Compute for long catch-ups](#private-cloud-compute).
- **Translation runs on your device,** with Apple's Translation framework, and so does working out a message's language. Only the language downloads come from Apple, and <Device mac>macOS</Device><Device iphone>iOS</Device><Device ipad>iPadOS</Device> asks before each one. Translations are kept only in memory.
- **Writing Tools is Apple's.** Vela hands it the text in the message field, and Apple Intelligence handles it as it does in any app.
- **Your own models get what Apple Intelligence gets,** and only once you've agreed: the messages you ask about, their nicks and your nick, never a channel's, network's or server's name. They go to the provider you chose, under its policy<Device mac>, or stay on your Mac with Ollama or LM Studio</Device><Device touch>, or to the server you added on your network</Device>. With no provider added, nothing goes to one. **Settings → AI Privacy** lists each one, and takes your OK back. See [AI privacy](/guide/ai-privacy).
- **There's no Vela server.** None of these features sends anything to Vela's developers.

See [Privacy](/help/privacy) for everything else Vela does and doesn't do.
