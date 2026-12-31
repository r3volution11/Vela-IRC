---
title: Recap
description: A report of what was said in an IRC channel, on a network or everywhere, by anyone or one person, over any span, written by Apple Intelligence on your device or shown as a log.
covers: [ai-providers, ai-privacy]
---

# Recap

A **Recap** is a report of what was said while you were away, in a window of its own on a Mac, or over the conversation on iPhone and iPad. It covers a channel, a whole network or every network, for anyone or one person, since your first unread message or over a span you pick. Apple Intelligence writes it on your device (or [a model of your own](/guide/ai-models)), as short as it can be: an overview, the topics, what was for you, what was decided and who said they'd do what, and the links people shared. Each item links to its message, and **More Detail** looks closer at any of them.

[Catch Me Up](/guide/apple-intelligence#catch-me-up) is the quick version: a small card for one channel's unread messages. A Recap is for when there's more to catch up on, or you want to look back on purpose.

<Screenshot src="/screenshots/recap-night.webp" alt="A Recap window in the Vela Night theme: “Recap of Libera.Chat”, a bar with Who, Where and When and a Summary or Log switch, then an Overview of short bullets and Topics, each with who took part, a link to where it starts and More Detail" alt-iphone="A Recap over the conversation on iPhone, in the Vela Night theme: “Recap of Libera.Chat” with Done at the top, Who, Where and When in a row with Summary and Log under them, then an Overview of short bullets and Topics, each with who took part, a link to where it starts and More Detail" alt-ipad="A Recap over the conversation on iPad, in the Vela Night theme: “Recap of Libera.Chat” with Done at the top, a bar with Who, Where and When and a Summary or Log switch, then an Overview of short bullets and Topics, each with who took part, a link to where it starts and More Detail" caption="A Recap of a network, in Vela Night." />

## Open a Recap {#open}

- <Device mac>**Go → Recap…** (<kbd>⇧⌘R</kbd>)</Device><Device iphone>With a keyboard, <kbd>⇧⌘R</kbd></Device><Device ipad>With a keyboard, **Go → Recap…** in the menu bar (<kbd>⇧⌘R</kbd>)</Device> recaps the channel or conversation you're in. From a network's console, it recaps the whole network.
- <Device mac>**Click the topic**</Device><Device touch>**Tap the conversation's name**</Device> at the top<Device mac> (with tabs in the title bar, the topic over the messages or the **ⓘ** button)</Device> and choose **Recap…** under the topic: a Recap of that channel.
- **In [Activity](/guide/activity)**, under the bell, **Recap…** at the bottom recaps every network since your first unread message.
- <Device mac>**Right-click**</Device><Device touch>**Touch and hold**</Device> a channel or conversation in the sidebar, the rail or the tabs and choose **Recap…**, or a network and choose **Recap Network…**.
- <Device mac>**Right-click a person**</Device><Device touch>**Touch and hold a person**</Device> in the member list, or <Device mac>a nick in a message</Device><Device touch>the name above their message</Device>, and choose **Recap Conversations with alice…**.
- In [Search or Commands](/guide/command-palette#run-a-command) (<Device mac><kbd>⇧⌘P</kbd></Device><Device touch>touch and hold the conversation's name and choose **Commands…**</Device>): **Buffer: Recap…**, **Buffer: Recap Conversations with…** (it asks who), **Network: Recap Libera.Chat…** and **Network: Recap All Networks…**.
- On a [Catch Me Up card](/guide/apple-intelligence#catch-me-up), choose **Open Full Recap**.
- Ask Siri: "Recap #vela in Vela", "Recap today in Vela" or "Open a recap in Vela". See [Siri, Shortcuts & Spotlight](/guide/siri-shortcuts).

::: device mac
You can have several Recaps open at once. Opening the same Recap again brings its window to the front.
:::

::: device iphone
A Recap opens as a sheet over the conversation. One Recap shows at a time: opening another takes its place. **Done**, at the top right, closes it, and **Share** sends it as Markdown to Files, Notes, Mail or anywhere else. **Who**, **Where** and **When** scroll sideways when they don't fit, with **Summary** and **Log** under them. Opening the same Recap again while it's kept for **Back to Recap** (see [Go to the messages](#jump)) shows it as it was.
:::

::: device ipad
A Recap opens as a sheet over the conversation. One Recap shows at a time: opening another takes its place. **Done**, at the top right, closes it (<kbd>Esc</kbd> with a keyboard), and **Share** sends it as Markdown to Files, Notes, Mail or anywhere else. Opening the same Recap again while it's kept for **Back to Recap** (see [Go to the messages](#jump)) shows it as it was.
:::

<DeviceVideo name="recap" alt="A Recap of a network opens. Its overview and topics fill in as they're written, and More Detail opens a few more points under one topic." />

## What It Covers {#scope}

The bar under the title says what the Recap covers. Change any of it and the Recap reads the messages again.

- **Who:** **Anyone**, or one person. A person's Recap has their messages, messages that name them or reply to them, and your private conversation with them. Pick from the people who spoke or are in the channel, or type a nick.
- **Where:** the channel or conversation you opened it for, one network, or **All Networks**. Choosing a person in a channel widens it to the network, so your private conversation with them is included; choose the channel again to narrow it.
- **When:** **Since Your First Unread** to start with: each channel from its own **New** line, so you see what you missed and nothing you've read. Or pick a span: the last 30 minutes, hour, 4 hours, **Today**, the last day, 3 days or week, or **Custom…** for any number of minutes, hours or days.

**With nothing unread, the Recap asks how far back to go**, with the same spans as buttons.

**A Recap covers what people said:** their messages, actions and notices. Joins, parts and other events, deleted messages, and anything the server, the network or a bouncer sent a channel itself (a server notice, say) are left out of both the summary and the log.

**A Recap reads what Vela has.** With **Save message history** off (the default for new installs), that's what arrived while Vela was open, plus what your [bouncer](/guide/bouncers) or server replayed. With it on, a Recap also reads your saved history for the span. When the span reaches back before Vela was open (or before the oldest messages it kept in memory) and nothing saved covers it, the Recap says how far back it goes, such as "Vela has #vela back to 2:14 PM." See [Scrollback and history](/guide/messages-and-layouts#scrollback-and-history).

## Summary or Log {#output}

The switch at the right of the bar shows the Recap two ways.

**Summary** is the written report, by Apple Intelligence or [a model of your own](#models), in sections:

- **Overview:** a few short bullets on the whole stretch, the most important first.
- **Topics:** each subject people talked about, with a sentence or two on what was said or decided, who took part, and a link to where it starts.
- **For You:** messages that named you, and private messages, with what they asked of you. **No reply yet** marks a question or request you haven't answered: you didn't reply to it, name them afterwards, write back in the private conversation, or say anything in that channel within half an hour of it.
- **Decisions and Follow-Ups:** what was **Decided**, **Open Questions** left unanswered, and **Follow-Ups**: who said they'd do what.
- **Links Shared:** videos, images, sites with several links, and other pages, with who shared each one and when. Titles come from link previews Vela has already loaded; nothing is fetched for a Recap.

**For You** and **Links Shared** are found on your device, so they show at once. The rest fills in as it's written: "Reading 340 of 1,200 messages", then "Writing the Recap…". A long stretch is read in parts, and each part's topics show as **Topics so far** until they're combined.

**Log** shows every matching message as it was written, by conversation and day, in nick colors. It uses no AI model, so it works on any Mac, iPhone or iPad, and right away. While Apple Intelligence is off or not available, and Recap doesn't use a model of your own, a Recap opens on **Log**, and **Summary** is dimmed and says why.

## Go to the Messages {#jump}

Every topic, note and link has a time link, such as **2:14 PM in #vela ↗**. <Device mac>Click it and the main window shows that channel</Device><Device touch>Tap it and Vela shows that channel</Device>, scrolls to the message and highlights it, loading older saved history first if it needs to. In a log, <Device mac>hover a message and click its arrow, or double-click it</Device><Device iphone>double-tap a message</Device><Device ipad>double-tap a message (or, with a trackpad or mouse, click the arrow beside it)</Device>.

::: device mac
The Recap stays open in its window, behind the main one, so you can go back to it and follow the next link.
:::

::: device touch
The Recap moves out of the way to show the message, and Vela keeps it: **Back to Recap**, at the top of the screen, shows it again just as you left it, scrolled to where you were, without writing it again. Tap its **×** to let the Recap go. Opening another Recap takes its place.
:::

## More Detail {#more-detail}

Choose **More Detail** under a topic, a decision, an open question or a follow-up. The model that wrote the Recap reads just the messages behind it and writes a few more points, in order: what was said, by whom, and what was decided or left open. It's one short pass, so it's quick. **Less detail** hides them again.

**More Detail** is ready once the Recap is written.

## Copy and Save {#copy-and-save}

The buttons at the top of the Recap:

| Button | Shortcut | What it does |
| --- | --- | --- |
| **Stop** | <kbd>⌘.</kbd> | Stops writing. What's written stays. |
| **Regenerate** | <kbd>⌘R</kbd> | Reads the messages again, new ones included, and writes a new Recap. |
| **Copy as Markdown** | | Copies the Recap (or the log) as Markdown, with any **More Detail** you opened. |
| <Device mac>**Save as Markdown…**</Device><Device touch>**Share as Markdown**</Device> | <Device mac><kbd>⌘S</kbd></Device> | <Device mac>Saves the same as a `.md` file, wherever you choose.</Device><Device touch>Sends the same to Files, Notes, Mail or any other app, from the share sheet.</Device> |

<Device mac>The shortcuts work with a keyboard on iPhone and iPad too.</Device><Device touch>With a keyboard, the shortcuts work as on a Mac. **Share** has none.</Device>

## How Long It Takes {#limits}

- **Up to the latest 2,000 messages are summarized.** That's a few minutes of work for Apple Intelligence on a base M1; OpenAI, Anthropic and Gemini usually read them in one pass. For a bigger stretch, the Recap says how many it left out; narrow it to a channel, a person or a shorter span to cover the rest.
- **Up to 10,000 messages are gathered,** the newest, for the log and for **For You** and **Links Shared**.
- **A long Recap asks first,** such as "About 2 minutes on this <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device>." or "About 2 minutes with Ollama.", and says which model reads how many messages ("llama3 (Ollama) reads 2,000 messages in one pass."). Choose **Start**, or **Show Log** to read the messages instead. The estimate gets better as Vela learns how fast your <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device> is.
- **You can keep using Vela meanwhile.** A Recap runs at low priority, and you can **Stop** it any time.
- **One summary at a time.** Recaps, More Detail and Catch Me Up take turns with Apple Intelligence, so your <Device mac>Mac</Device><Device iphone>iPhone</Device><Device ipad>iPad</Device> never runs two at once. A Recap waiting its turn says "Waiting for another summary to finish…". A Recap with a model of your own doesn't wait.
- **Long lines are cut,** and links are reduced to the site they point to, as for Catch Me Up.
- **A part the model won't summarize is skipped,** and the Recap says how many messages it left out, instead of failing.
- **[Private Cloud Compute](/guide/apple-intelligence#private-cloud-compute) comes in a later version.** When it does, a long Recap will be able to use it, as a long catch-up will.

::: warning Recaps can contain mistakes
A summary can misread a conversation or leave out something that matters. Follow the links to the messages before you act on something.
:::

## Another Model {#models}

Recap uses the **Default model** in **Settings → AI Providers**, or the **Model** in its own section of **Settings → Intelligence** (there once you've added a provider). The footer of a finished Recap says which model wrote it, such as "Summarized by Claude Opus 5.5 (Anthropic).", and once you've added a provider, **Change Model** writes it again with another; **More Detail** asks the model that wrote it. **Buffer: Recap With…** in Search or Commands picks the model first. A hosted model reads far more at once than the one on your device, so a long Recap usually takes one pass. See [AI providers](/guide/ai-models).

The first time a Recap would use a provider you haven't allowed, Vela shows what it would be sent and waits for your OK. Until you give it, the Recap says so, with **Review…**, **Use Apple Intelligence** (where it can run) and **Show Log**. If the provider fails, the Recap says why, with **Try Again**, **Try with Apple Intelligence** (where it can run), **Open Settings** when Settings can fix it, and **Show Log**: Vela never switches to another provider on its own. See [When something goes wrong](/guide/ai-models#problems).

## What's Sent, and What's Kept {#privacy}

- **Apple Intelligence reads the messages and your nick,** so it can say what was asked of "you". It isn't told any channel's, network's or server's name, or who the Recap is about. Several conversations are told apart by number only, and what the server itself sent a channel isn't read at all.
- **It runs on your device,** on the Apple Intelligence model the system keeps there.
- **A model of your own gets the same,** and only once you've agreed: the messages and their nicks, and your nick, never a channel's, network's or server's name, or who the Recap is about. See [AI privacy](/guide/ai-privacy).
- **Nothing is saved.** A Recap lives in its <Device mac>window</Device><Device touch>sheet</Device>: closing it<Device touch> (**Done**, or **×** on **Back to Recap**)</Device> stops it and forgets it. Copy and <Device mac>Save</Device><Device touch>Share</Device> as Markdown are the only ways to keep one.
- **A log uses no AI model at all.**

See [Privacy](/help/privacy) for everything else.

## Turn It Off {#settings}

**Offer Recap** in **Settings → Intelligence → Recap** turns Recap off everywhere: the Go menu item, the channel and network menus' items, the palette commands, the card's **Open Full Recap** and Siri. In settings.json it's [`intelligence.recap`](/reference/settings#intelligence.recap).

<Screenshot src="/screenshots/recap-day.webp" alt="A Recap of #vela in the Vela Day theme: Topics, with More Detail open on the first one, then For You, where wren asked you to review the sidebar rail PR" caption="A Recap of #vela in Vela Day, with More Detail on a topic." />
