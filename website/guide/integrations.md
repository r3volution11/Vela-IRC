---
title: Integrations
description: Settings → Integrations lists what works with Vela, from Alfred and Raycast to Siri, Spotlight, AppleScript, vela:// links and the app for IRC links. On iPhone and iPad, it's Siri & Spotlight.
covers: [siri-shortcuts, automation]
---

# Integrations

::: device mac
**Settings → Integrations** (<kbd>⌘,</kbd>) lists the tools that work with Vela: Alfred, Raycast, Shortcuts and Siri, Spotlight, AppleScript and `vela://` links, and [IRC links](#irc-links). Each one shows its icon, what it does, buttons to set it up, and **Learn More**, which opens its guide here. Alfred and Raycast also say whether they're installed on your Mac.

Everything on this pane runs on your Mac. Vela checks which apps are installed, and which one opens IRC links, when you open the pane and when you come back to Vela, and only asks macOS, so it never sends anything anywhere.

You can also open the pane from [Search or Commands](/guide/command-palette#run-a-command): **Settings: Integrations**, or from **Settings → Intelligence**, which links here. (Siri, Shortcuts and the Spotlight settings were in **Settings → Intelligence** before Vela 1.5.)
:::

::: device touch
On iPhone and iPad, this pane is **Settings → Siri & Spotlight**: tap the gear at the bottom of the sidebar, or at the end of the title bar with tabs or in Focus, then **Siri & Spotlight**. **Settings → Intelligence** links to it too. It has two sections, [Siri and Shortcuts](#shortcuts-and-siri) and [Spotlight](#spotlight), with the same settings as on a Mac.

Alfred, Raycast and AppleScript are the Mac's. [`vela://` links, channel links and IRC links](#links-on-iphone-and-ipad) work on iPhone and iPad too.
:::

<Screenshot src="/screenshots/settings-integrations.webp" devices="mac" alt="Settings → Integrations: the Alfred card with Install Workflow…, Source Code and Learn More; the Raycast card with View on GitHub and Get Raycast; and the Shortcuts and Siri card with Open Shortcuts, things to ask Siri and every action in Shortcuts" caption="The top of Settings → Integrations." />

## Alfred <Badge text="Mac" /> {#alfred}

Vela's [Alfred workflow](/guide/alfred-and-raycast#alfred), **Vela IRC** in Alfred, comes with the app. Type `vela` in Alfred to jump to a channel or private conversation, send a message, or open Catch Me Up or a Recap. It needs **Alfred 5 or later** with the Powerpack.

- **Install Workflow…**, there when Alfred 5 or later is installed, opens the workflow in Alfred. Alfred shows its own sheet with the workflow's settings: click **Import**. If you already have it, Alfred offers to update it. Search or Commands' **Integrations: Install Alfred Workflow…** does the same, or opens this pane when you don't have Alfred 5 or later.
- The status line says which Alfred you have ("Alfred 5 is installed") and which version of the workflow comes with this Vela ("Workflow 1.0.0 included"). With two versions of Alfred installed, Vela uses the one that's running.
- **Get Alfred** opens [alfredapp.com](https://www.alfredapp.com) when Alfred isn't installed, or is older than Alfred 5 (the status line then says the workflow needs Alfred 5 or later). Vela can't tell whether you have the Powerpack.
- **Source Code** opens the workflow's repository, [vela-alfred-workflow](https://github.com/r3volution11/vela-alfred-workflow), where every release of it is published too.
- **From the Mac App Store,** Vela doesn't come with the workflow. The card has **Download Workflow** instead, which downloads the newest release in your browser; open the download, and Alfred asks to import it. The status line says "Download the workflow from GitHub", and the palette's command is **Integrations: Download Alfred Workflow**. See [From the Mac App Store](/guide/alfred-and-raycast#alfred-app-store).

## Raycast <Badge text="Mac" /> {#raycast}

Vela's [Raycast extension](/guide/alfred-and-raycast#raycast), **Vela IRC** in Raycast, searches your conversations, sends messages, catches you up and can show your mentions in the menu bar. Raycast installs extensions only from the Raycast Store.

- **It's coming to the Raycast Store.** Until it's there, the status line says "Coming to the Raycast Store", and **View on GitHub** opens the extension's [source code](https://github.com/r3volution11/vela-raycast-extension), which says how to add it with Node.js. See [Install the Extension](/guide/alfred-and-raycast#raycast-install).
- Once it's in the Store, **Open in Raycast Store** shows it in Raycast, where you install it with one click, or opens its Store page in your browser if you don't have Raycast. **Source Code** then opens its repository, and the palette has **Integrations: Open in Raycast Store** too.
- **Get Raycast** opens [raycast.com](https://www.raycast.com) when Raycast isn't installed.

## Shortcuts and Siri {#shortcuts-and-siri}

Siri and the Shortcuts app work with Vela without any setup. <Device mac>The card</Device><Device touch>The **Siri and Shortcuts** section</Device> lists a few things to ask Siri (under **Ask Siri**) and every action Vela adds to Shortcuts (under **Actions in Shortcuts**), and **Open Shortcuts** opens the Shortcuts app, where Vela's actions are under **Apps**. <Device mac>**Learn More** opens its guide here.</Device><Device touch>**About Siri and Shortcuts** opens its guide here.</Device> On <Device mac>macOS 27</Device><Device iphone>iOS 27</Device><Device ipad>iPadOS 27</Device> and later, Siri can also [send and draft messages](/guide/siri-shortcuts#macos-27) and knows which channel is open. See [Siri, Shortcuts & Spotlight](/guide/siri-shortcuts).

## Spotlight {#spotlight}

Spotlight finds your channels and the people you talk to in private, runs Vela's actions, and offers **Search in Vela** to search your messages. <Device mac>The card</Device><Device touch>The **Spotlight** section</Device> has Vela's two Spotlight settings:

- **Show channels in Spotlight** ([`intelligence.spotlightChannels`](/reference/settings#intelligence.spotlightChannels)), on by default: channel names and the people you talk to in Spotlight's results. Names only, never messages.
- **Search messages in Spotlight** ([`intelligence.spotlightMessages`](/reference/settings#intelligence.spotlightMessages)), off by default: lets Spotlight search your saved messages, the newest 5,000 of each network and then each new one. It needs **Save message history** ([`history.save`](/reference/settings#history.save)), so it's dimmed, and shows as off, until that's on in **Settings → Messages → History**.

See [Spotlight](/guide/siri-shortcuts#spotlight) and [Messages in Spotlight](/guide/siri-shortcuts#messages-in-spotlight).<Device touch> **About Spotlight**, under the section, opens that guide.</Device>

## Links on iPhone and iPad <Badge text="iPhone & iPad" /> {#links-on-iphone-and-ipad}

iPhone and iPad have no Integrations card for links, but they open them all the same:

- **`vela://` links** open things in Vela from Safari, Notes, the Shortcuts app's **Open URLs** action or any other app: a channel, a private conversation, Catch Me Up, a Recap, message search, or text for the message box. See [`vela://` Links](/guide/automation#links).
- **Channel links**, such as `https://velairc.app/join/?server=irc.libera.chat&channel=%23vela`, open Vela rather than the web page. **Copy Link** and **Share…** in a channel's menu give one. See [Channel Links](/guide/automation#channel-links).
- **IRC links** (`irc://` and `ircs://`) open Vela too. With another IRC app on your iPhone or iPad, iOS chooses which one opens them, and has no setting to change it. IRC links in Vela's own messages always open in Vela. See [IRC Links](/guide/joining-channels#irc-links).

## AppleScript and vela:// Links <Badge text="Mac" /> {#applescript-and-links}

Scripts can read your networks and conversations and act on them, and `vela://` links open things in Vela. Links only show things; a script can send messages once you allow its app. See [Links & AppleScript](/guide/automation).

Channel links open Vela too: `vela://join?server=irc.libera.chat&channel=%23vela`, or the web link **Copy Link** gives, `https://velairc.app/join/?server=irc.libera.chat&channel=%23vela`. On a network you've added, they show the channel or offer to join it; on one you haven't, they open Quick Connect. See [Channel Links](/guide/automation#channel-links).

- **Open Dictionary** opens Vela's AppleScript dictionary in Script Editor, where you can browse every term. It's dimmed if Script Editor isn't on your Mac.
- The status line, such as "Scripting version 1", is the dictionary's version, which scripts can read as `scripting version`. It only goes up when a change could break scripts, the Alfred workflow or the Raycast extension.
- **Links to Try** shows a few `vela://` links, with a button to copy each: show #vela on Libera.Chat, put text in its message box, open a Recap of today and search your messages. Paste one in your browser's address bar, or run `open` with it in Terminal. [Vela Dev](/guide/automation#links) shows its own `vela-dev://` links.

## IRC Links <Badge text="Mac" /> {#irc-links}

Web pages, [erkstats.info](https://erkstats.info) and other apps link to channels with `irc://` and `ircs://` links, which open in one app on your Mac. The card says which, with its icon: "Vela opens IRC links", or another app's name. When the two kinds go to different apps, it names both.

- **When another app opens them,** the card says so. macOS has no setting for which app opens a kind of link, and doesn't let an app make itself the one, so Vela can't do it for you. If Vela is the only IRC app on your Mac, it opens them. See [Open IRC Links in Vela](#open-irc-links-in-vela).
- **The card looks again** when you come back to Vela, in case you chose another app elsewhere.
- **Vela Dev,** a development build, opens IRC links too, so one Mac can have both: the card says which one macOS uses.

IRC links in Vela's own messages always open in Vela, whichever app opens them elsewhere. See [IRC Links](/guide/joining-channels#irc-links) for what they do.

### Open IRC Links in Vela {#open-irc-links-in-vela}

When another IRC app, such as Textual or LimeChat, opens IRC links on your Mac, there are two ways to have Vela open them:

- **Remove the other app,** if you don't use it anymore: move it to the Trash, and empty the Trash. Until it's emptied, the app still opens them. Then Vela does, without asking.
- **Keep it, and run a command in Terminal** (in Applications → Utilities). Paste this line, and press Return:

  ```sh
  osascript -l JavaScript -e 'ObjC.import("CoreServices"); ["irc", "ircs"].forEach(s => $.LSSetDefaultHandlerForURLScheme($(s), $("io.github.r3volution11.Vela")))'
  ```

  It tells macOS that Vela opens `irc://` and `ircs://` links, with macOS's own scripting (JavaScript for Automation); nothing is installed. It works for Vela from velairc.app and from the Mac App Store. To give them to another app again, run it with that app's bundle ID in place of `io.github.r3volution11.Vela`: `osascript -e 'id of app "Textual"'` shows Textual's.

Settings → Integrations → IRC Links shows the change when you come back to Vela.

## Privacy {#privacy}

Nothing on this pane sends anything anywhere. On a Mac, checking whether Alfred, Raycast or Script Editor is installed, or which app opens IRC links, only asks macOS. **Learn More**, **Get Alfred**, **Get Raycast**, **Source Code** and **View on GitHub** open web pages in your browser. The Alfred workflow and the Raycast extension have no tracking of any kind; see [their privacy](/guide/alfred-and-raycast#privacy).
