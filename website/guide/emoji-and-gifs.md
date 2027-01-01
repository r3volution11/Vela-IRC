---
title: Emoji & GIFs
description: Vela's emoji and GIF picker for the message field, opened with the smiley or ⇧⌘E. Search emoji and GIFs from KLIPY or GIPHY, pick from the keyboard, and send a GIF as a link.
---

# Emoji & GIFs

<Device mac>Click the **smiley** at the right end of the message field, or press <kbd>⇧⌘E</kbd>, to open the picker.</Device><Device touch>Tap the **smiley** at the right end of the message field (or, with a keyboard, press <kbd>⇧⌘E</kbd>) to open the picker. It opens over the message field, as a popover, rather than covering the conversation, and its emoji grow with your text size.</Device> It has two tabs, **Emoji** and **GIFs**, and a search field that's ready for typing. It opens on the tab you used last.

With GIF search turned off (see [Turning GIFs Off](#turning-off)), the picker has emoji only, with no tabs.

### Hiding the Button {#hide-button}

If you don't use the smiley, or keep <Device mac>clicking</Device><Device touch>tapping</Device> it by mistake, turn off **Show the emoji button** in **Settings → Messages → Typing** ([`input.showEmojiButton`](/reference/settings#input.showEmojiButton)). The picker still opens <Device mac>with <kbd>⇧⌘E</kbd></Device><Device touch>when you touch and hold in the message field and choose **Emoji & GIFs…**, with <kbd>⇧⌘E</kbd> on a keyboard</Device>, and from [Search or Commands](/guide/command-palette#run-a-command).

## From the Keyboard {#keys}

::: device touch
With a keyboard attached to your iPhone or iPad, these keys work as on a Mac. Without one, tap an emoji or a GIF to pick it, tap **Emoji** or **GIFs** to switch, and tap outside the picker to close it.
:::

| Key | Does |
| --- | --- |
| Type | Search |
| <kbd>↑</kbd> <kbd>↓</kbd> <kbd>←</kbd> <kbd>→</kbd> | Move through the emoji or GIFs |
| <kbd>Return</kbd> | Pick the selected one; while searching emoji with nothing selected, the first emoji found. On the **GIFs** tab, it also searches straight away, without waiting for you to pause |
| <kbd>Tab</kbd> or <kbd>⌃Tab</kbd> | Switch between **Emoji** and **GIFs** |
| <kbd>Esc</kbd> | Close, back to the message field |
| <kbd>⇧⌘E</kbd> | Open or close the picker |

**Edit → Emoji & GIFs…** opens it too (in an iPad's menu bar, with a keyboard), and so does **Message Box: Emoji & GIFs…** in [Search or Commands](/guide/command-palette#run-a-command). With GIF search turned off, they're **Emoji…**. `:shortcode:` completion still works as you type (see [Tab completion](/guide/sending-messages#tab-completion)), and so does the system's own emoji: <Device mac>the **Emoji & Symbols** viewer is still <kbd>⌃⌘Space</kbd>.</Device><Device touch>the keyboard's emoji key.</Device>

## Emoji

Search by name or by a familiar word: "thumbs", "+1", "lol" or "tada". With nothing typed, your frequently used emoji come first, then every category; the icons across the top jump to one. The emoji you pick here and the ones you react with share the same **Frequently Used** list.

Picking one puts it in the message field where your cursor was, and you carry on typing.<Device mac> The keyboard button at the bottom right opens the system's Character Viewer.</Device>

## GIFs

The **GIFs** tab shows what's trending until you search. Type at least two letters: the search starts once you pause, or straight away when you press <kbd>Return</kbd>. Scroll down for more.

Picking a GIF adds it to the message field as a small **GIF** chip. Add some words if you like, then <Device mac>press <kbd>Return</kbd></Device><Device touch>send it</Device>. To take the GIF out, <Device mac>click</Device><Device touch>tap</Device> **×** on the chip, or press <kbd>Delete</kbd> at the start of the message.

**On IRC, a GIF is a link.** Your message goes out as your words followed by the GIF's address. People whose client shows images, Vela included, see the GIF play; everyone else sees the link. In Vela, KLIPY's GIFs have a small **KLIPY** watermark in the corner, and the **via KLIPY · klipy.com** line under a GIF you sent opens the GIF's own page on klipy.com until you quit; under anyone else's KLIPY GIF, it opens klipy.com.

GIF previews play while they're in view. To show still images instead, turn off **Play previews** in **Settings → Media → GIFs**. With **Reduce Motion** on (in your system's settings or [Settings → Accessibility](/guide/accessibility#motion)), they're always still.

### Where GIFs Come From {#services}

GIFs are powered by [KLIPY](https://klipy.com). KLIPY's **Powered by KLIPY** logo is under the results (white in a dark theme, gray in a light one), and **View on KLIPY** opens your search, or what's trending, on klipy.com. You can switch to [GIPHY](https://giphy.com) in **Settings → Media → GIFs**; it needs a key of your own (see below).

Vela never mixes services or changes their results: you see them in the order the service sends them, and the GIFs load straight from it.

### Turning GIFs Off {#turning-off}

**Search GIFs** in **Settings → Media → GIFs** shows or hides the **GIFs** tab. It's on to start with. Turn it off and the **GIFs** tab goes away, the picker has emoji only, and Vela never contacts a GIF service. In [settings.json](/customize/settings-json), that's `"gifs.enabled": false`.

Even with it on, nothing is sent until you open the **GIFs** tab: opening Vela, or the picker on **Emoji**, contacts nobody.

### Content Rating {#rating}

**Content rating** in **Settings → Media → GIFs** sets the most explicit GIFs search shows, like a film rating: **G** (for everyone), **PG**, **PG-13** or **R** (adults). It starts at **R**, the loosest. KLIPY never returns nudity, even at **R**.

### Your Own Key {#own-key}

Vela has a KLIPY key built in, which everyone using Vela shares, and you don't need anything else. A free key of your own is optional. Vela then searches with your key instead of its own, which keeps GIFs working if Vela's key ever stops, or if the GIFs tab says **GIF search is busy right now**:

1. Sign in at [partner.klipy.com](https://partner.klipy.com).
2. Choose **Add Platform**.
3. Copy the key it shows.
4. Paste it into **Your own KLIPY key** in **Settings → Media → GIFs**, and choose **Save**.

GIPHY always needs your own key: create an app on [GIPHY's developer dashboard](https://developers.giphy.com/dashboard/), choosing **API**, and paste its key the same way.

Keys are kept in your Keychain, never in settings.json. **Remove** forgets yours, and KLIPY goes back to Vela's key.

### When Something Goes Wrong {#problems}

| The GIFs tab says | What to do |
| --- | --- |
| **GIF search is busy right now** | Wait a few minutes, or use your own KLIPY key. |
| **Can't reach KLIPY** | Check your internet connection, then choose **Try Again**. |
| **KLIPY didn't accept your key** | Check the key in **Settings → Media → GIFs**. |
| **GIFs aren't set up in this build** | This copy of Vela has no KLIPY key built in. Use your own. |
| **GIPHY needs your own key** | Add a GIPHY key, or switch back to KLIPY. |

## Privacy {#privacy}

- **Only while the GIFs tab is open.** Vela contacts KLIPY (or GIPHY) when you open the **GIFs** tab, for what's trending, and when you search there. Opening Vela, or the picker on **Emoji**, contacts nobody, and with **Search GIFs** off nothing is ever sent.
- **A search sends what you type, and your IP address.** With it go the content rating and Vela's own app key (or your key, if you use one). No user ID, advertising ID or anything else about you or your conversations, and Vela leaves the services' optional tracking off. Loading the previews reveals your IP address to the service too.
- **Recipients load the GIF from the service** when their client shows it, as with any link. They learn nothing about you from that.
- **GIPHY's links carry a tracking token** (`cid`). Its terms don't allow removing it, so everyone who sees the GIF loads it with that token. Settings mentions this when you choose GIPHY.
- **Nothing is kept on disk.** Previews stay in memory while Vela is open, and so does the klipy.com page of each GIF you send, for the **via KLIPY** line under it.

See [Privacy](/help/privacy) for everything Vela connects to.

## Settings {#settings}

All of these are in **Settings → Media → GIFs**, and in [settings.json](/reference/settings#gifs):

| Setting | Key | Default |
| --- | --- | --- |
| **Search GIFs** | [`gifs.enabled`](/reference/settings#gifs.enabled) | On |
| **Service** | [`gifs.provider`](/reference/settings#gifs.provider) | KLIPY |
| **Content rating** | [`gifs.rating`](/reference/settings#gifs.rating) | R |
| **Play previews** | [`gifs.animatePreviews`](/reference/settings#gifs.animatePreviews) | On |
