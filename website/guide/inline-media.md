---
title: Inline Media & Privacy
description: How Vela shows images, GIFs, link previews and videos inline, what it fetches and from where, and how to limit it with site rules, the adult-site filter and blur.
---

# Inline Media & Privacy

When someone posts a link, Vela can show what's behind it right in the conversation: images and GIFs, a preview with the page's title and description, or a video you can play in place. Up to four links per message get a preview.

## What You'll See

- **Images** (JPEG, PNG, WebP and others) appear inline. Animated **GIF, APNG and WebP** play inline; with **Reduce Motion** on (in your system's settings or [Settings → Accessibility](/guide/accessibility#motion)), they show the first frame and a play button. <Device mac>Click an image to open it full size (<kbd>Esc</kbd> closes it). Right-click it to open it in your browser or copy it.</Device><Device touch>Tap an image to see it [full screen](#image-viewer). Touch and hold it for **Open in Browser** and **Copy Image**.</Device>
- **Link previews** show a page's site name and icon, title, description and image, in [three sizes](#link-previews).
- **GIFs from Tenor, GIPHY, Imgur and KLIPY** play inline too, on Tenor and GIPHY even when the link is to the GIF's page rather than the GIF itself. See [GIFs](#gifs).
- **YouTube, Vimeo, Twitch, Streamable and Reddit** video links show the video's title, and (except on [Reddit](#reddit)) its thumbnail. Press **▶** to [play it right there](#videos).
- **Video files** (`.mp4`, `.mov`) show a still frame. They never play until you <Device mac>click</Device><Device touch>tap</Device>.

[Supported media sites](/reference/media-sites) lists every site Vela knows, the links it recognizes on each, and what it fetches from them.

::: device mac
To hide a message's previews, hover them and click the chevron at their top right, or right-click a preview and choose **Hide Previews**.
:::

::: device touch
To hide a message's previews, touch and hold one and choose **Hide Previews**. On iPad with a trackpad or mouse, a chevron at the previews' top right does it too, as on a Mac.
:::

They fold into one line, **Preview hidden**: <Device mac>click</Device><Device touch>tap</Device> it to show them again.

The settings below are in **Settings → Media**<Device touch> (Settings is the gear at the bottom of the sidebar, or at the end of the title bar with tabs or in Focus; see [Settings](/guide/getting-around#settings))</Device>, and most are in [Search or Commands](/guide/command-palette#run-a-command) too (type `>media`). GIF search has its own page: [Emoji & GIFs](/guide/emoji-and-gifs).

## Link Previews

<Screenshot src="/screenshots/media-link-standard.webp" alt="A Standard link preview: the site, the title and two lines of description beside a thumbnail" caption="Standard link previews, the default." />

Pick how much a link preview shows in **Settings → Media → Link Previews**:

| Size | What it shows |
| --- | --- |
| **Minimal** | One line: the site, the title and a tiny thumbnail. |
| **Standard** (default) | The title and two lines of description beside a thumbnail. Where there's little room, the thumbnail drops out rather than squeezing the text. |
| **Large** | A full card with a longer description and a large image underneath, like [Discord](https://discord.com) or [Slack](https://slack.com). |

<Screenshot src="/screenshots/media-link-large.webp" alt="A Large link preview: a full card with the page's image underneath" caption="Large link previews." />

<Screenshot src="/screenshots/media-compact.webp" alt="Minimal link previews: one line per link, with a small thumbnail" caption="Minimal link previews: one line per link." />

::: device mac
**Click anywhere on a preview** to open the page in your browser. To copy part of it instead, select its text as you would in a message: drag across the title, the description or the site name, double-click a word or triple-click a line, then press <kbd>⌘C</kbd> or right-click the selection and choose **Copy**. Dragging never opens the page. Right-click anywhere else on the preview to open or copy the link, or for its [site rules](#from-a-preview).
:::

::: device touch
**Tap a preview** to open the page in your browser. Touch and hold it for **Open Link** and **Copy Link**, its [site rules](#from-a-preview) and **Hide Previews**.
:::

Turn off **Show link previews** to show web pages as plain links. Images and videos have settings of their own.

From Search or Commands: **Media: Minimal Link Previews**, **Standard Link Previews**, **Large Link Previews** and **Toggle Link Previews**.

### Sites That Need a Browser {#sites-that-need-a-browser}

Some sites, such as [IMDb](/reference/media-sites#link-previews-behind-bot-checks), answer apps with a bot check instead of the page: a "Just a moment…" page, or an empty one that only fills in with JavaScript. A plain request finds nothing to preview there. So for those sites, and only those, Vela loads the page once more in a private Safari engine (WebKit) session, out of sight, and builds the preview from what it finds:

- **The site's own check runs**, as it would in Safari, and then Vela reads the page's title, description and image address. The session is thrown away right after: no cookies, cache or storage are kept, and none are shared with Safari or anything else.
- **Only what the check needs loads:** the page, its scripts and the check's own servers. Images, video, fonts, style sheets and requests to other sites (ads and analytics, for example) are blocked, and so is your local network. Vela stops the page as soon as its title and description are in. The preview's image then loads like any other, under your image settings and [site rules](#site-rules).
- **Nothing appears or opens.** The page is never shown, and it can't open windows, start downloads, play sound or ask for your camera or microphone. Nothing is handed to your browser.
- **Honest.** The site sees WebKit, Safari's engine, because that's what loads the page. Vela never pretends to be another app and never answers a check itself.
- **A second or two, once.** It happens only for sites that need it, one page at a time, and the preview is [kept like any other](#what-vela-fetches-and-what-that-means-for-privacy), so the page isn't loaded again. On IMDb it takes a second or so and moves about 0.7 MB, mostly the check's own script and the page itself; without the blocking it would be nearly 2 MB.
- **When it doesn't work.** If a check doesn't let the engine through, the link keeps a plain preview with just the site's name (or none), and Vela doesn't try that link again until it restarts.
- **Never where your settings say no:** blocked sites, adult sites, your local network, or a link waiting for you to choose **Load Preview**. Sites set to **Text only** work as usual, since only text is read.

Turn it off with **Load previews from sites that need a browser** in **Settings → Media → Loading** ([`media.browserFallback`](/reference/settings#media.browserFallback)). Those sites then show just their name. <Device mac>Right-click</Device><Device touch>Touch and hold</Device> a preview that was loaded this way to see **Preview Loaded with Safari's Engine** at the bottom of the menu.

## Videos

Choose how YouTube, Vimeo, Twitch, Streamable and Reddit links and video files show in **Settings → Media → Videos**:

| Style | What it shows |
| --- | --- |
| **Player** (default) | The title and a large thumbnail with **▶**. Press it and the video plays in its place. |
| **Compact** | One line with **▶**. The player opens underneath when you press it, or <Device mac>click</Device><Device touch>tap</Device> anywhere on the line. |
| **Off** | No player: the link gets an ordinary link preview, or stays a plain link if link previews are off. |

<Screenshot src="/screenshots/media-videos-compact.webp" alt="Compact videos: one line per video with a play button" caption="Compact videos: the player opens underneath when you press ▶." />

<Device mac>Click</Device><Device touch>Tap</Device> a video's title, or the line above it, to open the video on its site.<Device mac> You can select and copy that text like a link preview's: dragging across it never opens or plays anything.</Device>

The video site's player loads only when you press **▶**. See [what Vela fetches](#what-vela-fetches-and-what-that-means-for-privacy) for what happens before that.

From Search or Commands: **Media: Play Videos Inline**, **Compact Videos** and **Videos as Links**.

### Watching a Video

::: device mac
- **Expand** a playing video with the button in its top-right corner, or right-click it and choose **Expand Video**. It fills Vela's window and keeps playing. Press <kbd>Esc</kbd>, click outside the video or choose **Return** to put it back in the conversation.
- **Full screen** still works: the player's own full-screen button uses macOS full screen.
- **×** (or **Stop Video** in its right-click menu) closes the player and brings the thumbnail back.
:::

::: device touch
- **Expand** a playing video with the button in its top-right corner, or touch and hold it and choose **Expand Video**. It fills Vela's screen and keeps playing. Tap outside the video, or **Return**, to put it back in the conversation.
- **Full screen** still works: the player's own full-screen button fills the screen, and its **×** puts the video back in the conversation, as it was.
- **Drag along its timeline** to skip through it. A drag that starts on a playing YouTube, Vimeo, Twitch or Streamable video is the video's, so on iPhone it never brings in the sidebar or the member list: swipe on the messages around it for those.
- **×** (or **Stop Video** when you touch and hold it) closes the player and brings the thumbnail back.
- **Sound, even on silent.** A video you play has sound even with the Ring/Silent switch set to silent, as in other video apps, and music playing in another app pauses for it, and can carry on once the video stops. A GIF, which has no sound, changes nothing.
:::

- **One at a time.** Starting a video pauses any other one that's playing. A Reddit "GIF" isn't counted: it keeps looping, like any GIF.
- **Out of sight, paused.** A video pauses when you scroll it out of view or switch to another conversation. It stays right where it was: come back and it's as you left it, with its controls out of the way until you <Device mac>point at it</Device><Device touch>tap it</Device>. Press play to carry on.<Device mac> Closing the window stops every video.</Device>

Vela keeps up to three players loaded. Starting a fourth closes the one you used least recently. When you press **▶** on a video Vela closed, this way or because the window closed, it picks up where you left off. A Twitch clip or a Streamable video starts over, since those players can't start part way in, and so does a video you closed with **×**.

### Reddit

- **Reddit videos** (`v.redd.it` links) play in Vela's own player, with sound, in the same **Player**, **Compact** and **Off** styles as other videos. A Reddit "GIF", which is a video without sound, loops silently once you press **▶** and shows a **GIF** badge. Then it behaves like any other GIF: it pauses while it's out of view and plays again when it's back. To pause it, choose **Pause Animation** in its menu (<Device mac>right-click</Device><Device touch>touch and hold</Device> it); it stays paused, as you left it, until you choose **Play Animation**.
- **No picture until you press ▶.** Vela can't tell from Reddit's public information whether a post is NSFW, so Reddit videos show no thumbnail or still frame, and never start by themselves. Where Reddit says which post a video is from, the card shows the post's title, subreddit and author, and a video Reddit sends to its age check instead of the post is blocked like any [page marked adult](#adult-sites). Since December 2026 Reddit refuses to tell apps, so a Reddit video's card has the player with no title, subreddit or author, and the age check doesn't come up.
- **Links to Reddit posts** show a link preview with the post's title, subreddit and author. Reddit only lets apps see what a post holds with an account, so a post's video doesn't play from a link to the post; share the video's own `v.redd.it` link for that. Images on `i.redd.it` and `preview.redd.it` show inline like any other image.
- **When Reddit is busy** and asks apps to slow down, the preview shows the title from the link itself, and Vela asks again later.

## Images

In **Settings → Media → Images**:

- **Size.** **Full size** shows images inline, up to the **Maximum image height** (320 points by default); taller ones are scaled down. **Thumbnail** keeps them small; <Device mac>click one to see it full size</Device><Device touch>tap one to see it full screen</Device>.
- **Largest image to load automatically** (10 MB by default). Bigger images show a placeholder you can <Device mac>click</Device><Device touch>tap</Device> to load.

Animated images play at the size they're shown, decoded in the background so scrolling stays smooth. One larger than 16 megapixels, however small its file, shows a chip that opens it in your browser instead.

GIFs follow these settings too.

From Search or Commands: **Media: Full-Size Images** and **Image Thumbnails**.

### Full Screen on iPhone and iPad <Badge text="iPhone & iPad" /> {#image-viewer}

On iPhone and iPad, tapping an image or a GIF shows it full screen, over everything, on your theme's window color. **Open Image Viewer**, when you touch and hold it, does the same.

<DeviceVideo name="image-viewer" alt="An image in a channel is tapped and opens full screen. A pinch zooms in, a double-tap fits it again, a tap shows Copy Image, Open in Browser and Share, and a swipe down closes it." />

<Screenshot device="iphone" src="/screenshots/ios/iphone-image-viewer.webp" alt="An image full screen on iPhone: Close at the top left, and at the bottom a panel with the image's name and size, and Copy Image, Open in Browser and Share" caption="The image viewer on iPhone." />

- **Zoom** by pinching, or double-tap (double-tap again to fit). Drag to look around a zoomed image.
- **Close** it by swiping up or down, or with **Close** at the top left.
- **Tap the image** to show or hide its buttons: **Play** or **Pause** for an animation, **Copy Image** (**Copy Link** for a GIF from a GIF site), **Open in Browser**, and **Share**, whose sheet can save the image to Photos.
- **With a keyboard,** <kbd>⌘+</kbd> and <kbd>⌘−</kbd> zoom, <kbd>⌘0</kbd> shows the actual size and <kbd>Esc</kbd> or <kbd>⌘W</kbd> closes it. The viewer has the keys while it's open, even when they were in the message box, so nothing you type goes in behind it, and closing it gives them back. Another command, such as <kbd>⌘P</kbd> or <kbd>⇧⌘]</kbd>, closes the viewer first, so you see what it does.<Device ipad> In the menu bar, <kbd>⌘W</kbd> is **File → Close Image** while it's open.</Device>
- **With VoiceOver,** the image is read as the conversation reads it. Swipe up or down on it to zoom, or use its **Zoom In**, **Zoom Out** and **Actual Size** actions; the escape gesture closes it. With VoiceOver or Switch Control on, the buttons stay.

On a Mac, clicking an image opens it full size over Vela's window; <kbd>Esc</kbd>, or a click outside it, closes it.

## GIFs

<Screenshot src="/screenshots/media-gifs.webp" alt="Two GIFs in #macdev: a launch from a river valley at night, under bright stars, and the whole Earth seen from space, each with a GIF badge in the corner" caption="GIFs play right in the conversation." />

Links to GIFs on these sites play inline. On Tenor and GIPHY, so do links to the site's page rather than to the GIF itself:

| Site | Links |
| --- | --- |
| **Tenor** | Pages (`tenor.com/view/…`), short links such as `tenor.com/RaDD.gif`, and GIF files on `media.tenor.com` |
| **GIPHY** | Pages (`giphy.com/gifs/…`, `giphy.com/stickers/…`), `gph.is` short links, and files on `media.giphy.com` and `i.giphy.com` |
| **Imgur** | `.gifv` links |
| **KLIPY** | GIF files on `static.klipy.com` (`.gif`, `.webp` and `.mp4`). A link to a GIF's page on `klipy.com` gets an ordinary [link preview](#link-previews). |

Any other link to a `.gif`, `.webp` or `.apng` file plays inline as an [image](#images). For every link form, see [Supported media sites](/reference/media-sites#gifs).

- **Small and smooth.** These sites keep a video copy of every GIF, usually a tenth of its size or less, and Vela plays that copy: silent, looping and without controls, just like a GIF. Stickers, which have see-through backgrounds, play from the GIF itself. If the video copy can't be loaded, Vela plays the GIF instead. A KLIPY link leads only to the file it names, so a KLIPY GIF plays as it was linked: the GIF or WebP itself, or the video copy when the link is to the `.mp4`.
- **Sized like images.** GIFs follow the [Images](#images) settings: **Full size**, up to the **Maximum image height**, or **Thumbnail**, which plays while the pointer is over it. <Device touch>Without a pointer, touch and hold a thumbnail and choose **Play Animation**, or tap it to watch it full screen. </Device>A GIF bigger than **Largest image to load automatically** shows a chip that opens it in your browser.
- **Pause and play** with the **GIF** badge in the corner of a full-size GIF, or with **Pause Animation** and **Play Animation** in the GIF's menu (<Device mac>right-click</Device><Device touch>touch and hold</Device> it). A GIF you pause stays paused, and one you play keeps playing, when you go to another conversation or tab and come back, scroll far away and back, or close the window and open it again, until Vela quits. It opens full size as you left it, and **Play** or **Pause** there counts the same. A GIF starts a moment after it scrolls into view, showing its first frame until then, so scrolling quickly past GIFs stays smooth. GIFs pause while they're scrolled out of view. With **Reduce Motion** turned on (in your system's settings or [Settings → Accessibility](/guide/accessibility#motion)), they show their first frame and a play button.
- <Device mac>**Click a GIF** to see it larger (<kbd>Esc</kbd> closes it).</Device><Device touch>**Tap a GIF** to see it [full screen](#image-viewer).</Device> The line underneath, such as **via GIPHY · giphy.com**, says where it's from; <Device mac>click</Device><Device touch>tap</Device> it to open the GIF's page in your browser<Device mac>, or drag across it to select it</Device>. Under a KLIPY GIF it reads **via KLIPY · klipy.com**: it opens the GIF's own page on klipy.com when you sent the GIF with [GIF search](/guide/emoji-and-gifs#gifs) since you opened Vela, and klipy.com otherwise, since a KLIPY link doesn't say which page is the GIF's.
- **KLIPY's watermark.** KLIPY's GIFs show a small, see-through **KLIPY** in the bottom-left corner, as KLIPY asks, with the **GIF** badge beside it. <Device mac>Clicking</Device><Device touch>Tapping</Device> it does the same as the rest of the GIF.
- **Your other settings apply** as they do to images: [blur](#blur), [site rules](#site-rules), the [adult-site filter](#adult-sites), **Load previews automatically** (a **Load GIF** button until you choose it) and turning media off for a channel. On a site set to **Text only**, a GIF link gets a link preview with the GIF's title and no animation.

To find the GIF behind a page or a short link, Vela fetches the page, as it does for any [link preview](#what-vela-fetches-and-what-that-means-for-privacy). A link that already says which GIF it is, such as a GIPHY page or a file on Tenor's, GIPHY's or KLIPY's servers, needs no page: Vela loads only the GIF.

## What Vela Fetches, and What That Means for Privacy

To build a preview, Vela downloads the linked page or image **from your device**. That's how every chat app with link previews works, and it means:

- **The site learns your IP address**, and that someone opened the link at about that time.
- **Vela sends no cookies** and identifies itself honestly as Vela's link previewer. It doesn't run the page's scripts; it reads only the page's title, description and image.
- **Except for sites that need a browser.** When a site answers with a bot check instead of the page, Vela loads it in a private Safari engine session where the page's scripts run, as they would in Safari, then throws the session away. Images, other sites and your local network are blocked there. See [Sites that need a browser](#sites-that-need-a-browser), and turn it off with **Load previews from sites that need a browser**.
- **Video links contact the video site before you press play.** When previews load automatically, Vela fetches the video's title and thumbnail from the video site (from YouTube's, Vimeo's, Streamable's or Reddit's oEmbed service, or from the Twitch page), so that site sees your IP address like any other preview. For a Reddit video, Vela also follows the link to find its post and reads the video's playlist, to learn its shape and whether it has sound. The player itself, with its scripts and cookies, loads only when you press **▶**. YouTube plays from `youtube-nocookie.com`, and nothing the player stores is kept after it closes.
- **GIF links contact the GIF site.** Vela fetches a Tenor page or short link (or a `gph.is` link) to find its GIF, then downloads the GIF's video copy from Tenor, GIPHY or Imgur (from KLIPY, the file the link names), with the same size limit and [site rules](#site-rules) as images. Downloaded GIFs are kept in a temporary folder that Vela empties each time it starts.
- **Your local network is off-limits.** Vela never fetches previews from `localhost`, private and link-local IP addresses, or names like `router.local`, so a link in a channel can't make Vela probe devices on your network.
- **Previews are kept,** so scrolling back doesn't fetch them again. With **Save message history** off (the default for new installs), page previews and images are kept in memory while Vela is open, and fetched again after a restart. With it on, they're cached on your device: page previews are refreshed after a week, and cached previews older than 30 days are deleted when Vela starts. See [Scrollback and history](/guide/messages-and-layouts#scrollback-and-history).

If that's more than you want, the rest of this page shows how to turn previews off, limit them per channel or per site, hide previews of adult sites and blur images.

## Turning Previews Off {#controlling-media}

### Everywhere

- **Load previews automatically.** Turn this off and Vela fetches nothing until you <Device mac>click</Device><Device touch>tap</Device> a link's **Load Preview** button. Also in Search or Commands: **Media: Load Previews Automatically**.
- **Load previews from sites that need a browser** off keeps Vela from ever running a page's scripts: sites behind a bot check show just their name. See [Sites that need a browser](#sites-that-need-a-browser).
- **Show link previews** off shows web pages as plain links. With **Videos** set to **Off** as well, video links stay plain links too.

### Per Channel

::: device mac
Click the **picture icon** in a channel's header, or right-click the channel and choose **Disable Inline Media**.
:::

::: device iphone
Touch and hold the channel in the sidebar (or its tab) and choose **Disable Inline Media**. When the title bar's buttons fold into a **More** menu (with big text, or a long channel name), it has **Turn Off Inline Media** for the channel you're in.
:::

::: device ipad
Tap the **picture icon** in the channel's header, or touch and hold the channel in the sidebar (or its tab) and choose **Disable Inline Media**. In a window too narrow for the icon, when the title bar's buttons fold into a **More** menu, it has **Turn Off Inline Media**.
:::

That channel shows plain links from then on. **Settings → Media** counts the channels you've turned off and can turn them all back on.

To turn media off for a whole network, <Device mac>right-click</Device><Device touch>touch and hold</Device> the network in the sidebar (or its tab) and choose **Disable Inline Media on This Network**. Behind the scenes this adds `"<network id>/*"` to [`media.disabledBuffers`](/reference/settings#media.disabledBuffers) in settings.json.

## Hiding Adult Sites {#adult-sites}

**Hide previews of adult sites** (in **Settings → Media → Restrictions**) is on by default. Links to adult sites stay <Device mac>clickable</Device><Device touch>tappable</Device>, but Vela doesn't preview them: it fetches no page, image, thumbnail or player from the site. A quiet chip says why instead.

<Screenshot src="/screenshots/media-restrictions.webp" alt="Blocked previews: chips reading “Adult site · preview blocked” and “Blocked site”, each with Show Once and a second button, above a link preview whose thumbnail is blurred" caption="Blocked previews show a chip saying why." />

### How It Works

- **A list that comes with Vela.** Vela checks each link's site, and any site the link redirects to, against a list of about 42,000 adult domains bundled with the app, plus the adult-only `.xxx`, `.porn`, `.adult` and `.sex` domains. A listed domain covers its subdomains too.
- **Checked on your device, never online.** Your links aren't sent anywhere to be checked, and Vela never downloads the list. It's refreshed with each new version of Vela.
- **Pages that label themselves adult.** Many adult sites mark their pages with the RTA ("Restricted to Adults") label or a `rating` meta tag. When a page that isn't on the list says so, Vela shows the chip instead of its preview and loads none of its images. (Vela only finds the label by fetching the page, so the site itself is contacted.)
- **Where the list comes from.** It's built from the open-source [Sinfonietta/hostfiles](https://github.com/Sinfonietta/hostfiles) list (MIT license). General platforms such as Reddit, X, Imgur and Tumblr are left out as a whole, although an individual adult blog on one of them may be listed. The filter can't tell which Reddit videos are NSFW, since Reddit doesn't say, so a Reddit video never shows a picture before you press **▶** and never starts by itself; see [Reddit](#reddit).

Turn the filter off with the switch, or run **Media: Hide Adult Site Previews** from Search or Commands.

### When It Gets It Wrong

- **A site you trust is blocked.** Choose **Always Allow** on its chip. That gives the site an **Everything** [site rule](#site-rules), and your rules always beat the list. **Show Once** shows just that preview without changing your settings.
- **An adult site gets through.** No list is complete. <Device mac>Right-click</Device><Device touch>Touch and hold</Device> its preview and choose **Block Previews from ‹site›**, or [blur images](#blur) where that matters.
- **The list is wrong for everyone?** [Open an issue on GitHub](https://github.com/r3volution11/Vela-IRC/issues/new/choose) with the domain.

### Blocked Previews

| Chip | Why | Buttons |
| --- | --- | --- |
| **Adult site · preview blocked** | The site is on the adult list. | Show Once, Always Allow |
| **Page marked adult · preview blocked** | The page labels itself adult. | Show Once, Always Allow |
| **Blocked site** | You set the site to **Nothing**. | Show Once, Unblock |
| **Not on your allowed sites** | [Only listed sites](#only-load-previews-from-listed-sites) get previews, and this one isn't listed. | Show Once, Always Allow |

- **Show Once** shows that one preview and changes nothing else.
- **Always Allow** sets the site to **Everything**.
- **Unblock** removes your rule for the site.

<Device mac>Right-click</Device><Device touch>Touch and hold</Device> a chip for the same actions, or to open or copy the link.<Device mac> You can also select a chip's text, such as the site's name, and copy it.</Device>

## Site Rules

Site rules decide what each site may show. Add them in **Settings → Media → Site Rules**: type a domain such as `example.com` (or paste a link; Vela keeps just the domain), choose what it may show, and choose **Add**.

| Rule | What it means |
| --- | --- |
| **Everything** | Previews, images and players. This also lets the site past the adult-site filter. |
| **Text only** | Titles and descriptions, without any image, thumbnail, site icon or player. Vela fetches the page's text but never loads an image from the site. A video shows as a text-only link preview. |
| **Nothing** | No preview at all. Vela never contacts the site. |

Sites without a rule follow your other settings.

### Which Rule Applies

- **A rule covers subdomains.** A rule for `example.com` also covers `img.example.com`, but not `badexample.com`.
- **The most specific rule wins.** A rule for `i.example.com` beats one for `example.com`, so you can block a site but allow its image host, or the other way round.
- **Your rules beat the adult list.**
- **Video and GIF sites follow their main domain.** A rule for `youtube.com` also covers `youtu.be` links and YouTube's thumbnails. The same goes for `vimeo.com`, `twitch.tv` and `streamable.com`, and for `reddit.com`, whose rule also covers `redd.it` links, Reddit videos (`v.redd.it`), its images (`i.redd.it`, `preview.redd.it`) and its other media servers. Likewise `tenor.com` covers `media.tenor.com`, `giphy.com` covers `gph.is` links and GIPHY's media servers, and `klipy.com` covers KLIPY's GIF servers (`static.klipy.com`). [Supported media sites](/reference/media-sites) lists the domains each site's rule covers.
- **Rules apply wherever a site turns up:** a link to it, a redirect to it, or an image from it in another site's preview.

### From a Preview

<Device mac>Right-click</Device><Device touch>Touch and hold</Device> any preview for:

- **Block Previews from ‹site›**, which sets the site to **Nothing**.
- **Previews from ‹site›**, a submenu with **Default**, **Everything**, **Text Only** and **Nothing**. **Default** removes your rule.

The menu offers the site without `www.`, and a video or GIF site's main domain for its links and media. If a rule for a broader domain already covers the link, the menu changes that rule. A new rule applies straight away to every preview from the site, including the ones on screen.

### Only Load Previews from Listed Sites

Turn on **Only load previews from sites listed here** to make your rules an allow list: only sites set to **Everything** or **Text only** get previews, and every other link shows a **Not on your allowed sites** chip. If no site is set to either yet, no previews load at all.

### In settings.json

Rules are stored in [`media.siteRules`](/reference/settings#media.siteRules), with `"allow"` for Everything, `"textOnly"` for Text only and `"block"` for Nothing:

```jsonc
"media.siteRules": {
  "example.com": "block",
  "news.example": "textOnly",
  "i.imgur.com": "allow"
}
```

**Only load previews from sites listed here** is [`media.restrictToAllowed`](/reference/settings#media.restrictToAllowed).

## Blur Images Until Clicked {#blur}

::: device mac
Turn on **Blur images until clicked** (in **Settings → Media → Restrictions**) and images, GIFs, link preview images, video thumbnails and video stills stay blurred, with **Click to show**, until you click them. The first click only reveals: it doesn't open the viewer or start the video. To hide something again, right-click it and choose **Blur Again**.
:::

::: device touch
Turn on **Blur images until tapped** (in **Settings → Media → Restrictions**) and images, GIFs, link preview images, video thumbnails and video stills stay blurred, with **Tap to show**, until you tap them. The first tap only reveals: it doesn't open the viewer or start the video. Touching and holding a blurred image offers **Show Image** too. To hide something again, touch and hold it and choose **Blur Again**.
:::

<Screenshot src="/screenshots/media-blur.webp" alt="A photo of the northern lights shown blurred in the chat, with a Click to show label over it" alt-iphone="A photo of the northern lights shown blurred in the chat, with a Tap to show label over it" alt-ipad="A photo of the northern lights shown blurred in the chat, with a Tap to show label over it" caption="A blurred image waits for a click." caption-iphone="A blurred image waits for a tap." caption-ipad="A blurred image waits for a tap." />

To blur only some places, <Device mac>right-click</Device><Device touch>touch and hold</Device> a channel or conversation and choose **Blur Images**, or a network and choose **Blur Images on This Network**. **Settings → Media** counts them ("Blurred in 2 channels") and can clear them all.

From Search or Commands: **Media: Blur Images Until <Device mac>Clicked</Device><Device touch>Tapped</Device>** (everywhere) and **Buffer: Blur Images** (the conversation you're in).

Blurring hides images on screen, but they're still downloaded: Vela makes the blurred copy from them. To keep a site's images from loading at all, set it to **Text only** or **Nothing** with a [site rule](#site-rules).

The matching settings.json keys are listed under [Media](/reference/settings#media) in the settings reference.
