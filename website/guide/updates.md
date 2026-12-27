---
title: Updates
description: Vela for Mac from velairc.app updates itself. How it checks, when it offers a new version, installing automatically, getting stable versions or betas, and what a check sends.
devices: [mac]
alternative:
  text: Updating on iPhone and iPad
  link: /guide/install#updating
---

# Updates

Vela updates itself. Once a day it checks for a new version, and when there's one, it offers it at a moment that suits you: when you open Vela, or when you come back to your Mac after a while. It never interrupts you in the middle of a conversation.

Every update is signed, and Vela checks the signature before it installs anything. Your networks, settings, themes and saved history stay as they are.

::: info From the App Store
This page is about Vela for Mac downloaded from this site. Vela from the Mac App Store, and Vela on iPhone and iPad, updates through the App Store, like any app from it. It has no **Settings → Updates**, no **Check for Updates…** and no Beta channel, and it never checks velairc.app for updates. See [Mac App Store or Direct Download](/guide/install#editions).
:::

::: tip Still on Vela 1.0?
Vela updates itself from version 1.1. Version 1.0 has no updater, so it never offers a new version: download the latest version once, as [Install → From Vela 1.0](/guide/install#from-1-0) explains, and from then on updates come to you.
:::

## Checking for Updates

Choose **Vela → Check for Updates…**. If there's a new version, a window shows what's new in it, with three choices:

- **Install Update** downloads it, quits Vela, installs it and opens Vela again.
- **Remind Me Later** closes the window. Vela offers the update again later.
- **Skip This Version** doesn't offer this version again. **Check for Updates…** still shows it, if you change your mind.

If Vela is up to date, the window says so.

You can also check from:

- **Vela → About Vela**, which shows your version, whether you're up to date and when Vela last checked, with a **Check for Updates** button.
- **Settings → Updates** (<kbd>⌘,</kbd>).
- [Search or Commands](/guide/command-palette#run-a-command): **Help: Check for Updates…**.

The first time a new version opens, **What's New in Vela** shows its highlights and the fixes you'd notice, starting with short clips of its headline features when it has them. See [Install](/guide/install#updating).

## When Vela Offers an Update

With **Check for updates automatically** on, Vela checks once a day, in the background. When it finds a new version:

- **Right after you open Vela,** or when your Mac has been idle for a while, it shows the update window.
- **While you're using Vela,** it waits, so the window never takes over while you're typing. The **About** window and **Settings → Updates** say "Version 1.2.0 is available.", and **Check for Updates…** shows it. The next time you open Vela, it offers it.

## Settings

<Screenshot src="/screenshots/settings-updates.webp" devices="mac" alt="Settings → Updates: Vela 1.5.0 with “Vela is up to date. Last checked 2 hours ago.” and a Check for Updates button, then the Automatic Updates section with Check for updates automatically on and Install updates automatically off, and a What an Update Check Sends link" caption="Settings → Updates." />

Open **Settings → Updates**.

| Setting | What it does |
| --- | --- |
| **Check for updates automatically** | On by default. Checks once a day. Off, Vela only checks when you choose **Check for Updates…**. |
| **Install updates automatically** | Off by default. Downloads new versions in the background and installs them the next time you quit Vela, without asking. It needs **Check for updates automatically**. |
| **Get updates** | Under **Update Channel**. **Stable** by default: finished versions only. **Beta** also offers betas of the next version. See [Stable and Beta Versions](#channels). |

**Check for updates automatically** is also in the **About** window. In settings.json, they're [`updates.checkAutomatically`](/reference/settings#updates.checkAutomatically), [`updates.installAutomatically`](/reference/settings#updates.installAutomatically) and [`updates.channel`](/reference/settings#updates.channel). The update window's **Automatically download and install updates in the future** box is the same setting as **Install updates automatically**.

With **Install updates automatically** on, Vela doesn't interrupt you to install. Settings and the About window say "Version 1.2.0 will be installed when you quit Vela." If Vela stays open for more than a week, it offers to install the update then, the same way it offers a new version.

## Stable and Beta Versions {#channels}

Vela has two kinds of version:

- **Stable** versions are finished, for everyday use. Unless you choose otherwise, Vela offers only these.
- **Betas** are the next version early, before it's finished, so you can try what's coming and help find problems. A beta has a label after its version, such as **1.6.1 Beta 2**, and it can have bugs.

To get betas too, open **Settings → Updates** and set **Get updates**, under **Update Channel**, to **Beta**. Or choose **Updates: Switch to Beta** in [Search or Commands](/guide/command-palette#run-a-command), which asks first. It counts from the next check, without restarting Vela: choose **Check for Updates…**, or, with **Check for updates automatically** on, Vela checks again shortly after you switch. A beta updates itself like any version, to the next beta and then to the final release, and you keep your networks, settings and history.

The **About** window shows the channel while you get betas or use one, as in "Version 1.6.1 Beta 2 (7) · Beta channel". For more about betas, and the newest one, see [Beta Versions](/guide/beta).

::: warning A beta can change your data
A beta can change your data, such as your message history, in ways an older stable version can't read. If you go back to an older stable version, it doesn't touch that history: it says so, offers **Switch to Beta** or **Quit**, and works without saved messages until you're on a version that can read them. See [Troubleshooting](#troubleshooting).
:::

### Going Back to Stable

Set **Get updates** back to **Stable**, or choose **Updates: Switch to Stable** in Search or Commands. Vela never installs an older version, so it keeps the beta you have until a stable version newer than it comes out, usually the final release of that same version, and then updates to it as usual. While you're on a beta, **Settings → Updates** says so.

To leave the beta right away, choose **Download Stable Version** in **Settings → Updates**, or download the latest **[Vela.dmg](https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg)**, then drag Vela into **Applications** and choose **Replace**. If the beta changed your message history, the stable version leaves it alone, as the warning above says.

## What an Update Check Sends {#privacy}

An update check asks **velairc.app** for its list of releases (the update feed). The request carries what any web request does, such as your IP address, and a User-Agent with Vela's version and the updater's (Sparkle's). Nothing about you, your Mac or how you use Vela is sent: no system profile, no identifier and no usage data.

An update downloads from **GitHub**, where Vela's releases are published. The release notes come with the feed, so the update window loads nothing else.

velairc.app is hosted by GitHub Pages, so GitHub handles both. See [Privacy](/help/privacy#updates). To stop the checks, turn off **Check for updates automatically**.

## Development Builds

Vela Dev, the development build you get from building Vela yourself with `scripts/run.sh --dev` or in Xcode, never checks for updates or installs them, stable or beta. Its About window and **Settings → Updates** say "Updates are turned off in development builds.", with the controls turned off.

## Troubleshooting

**The update fails to install.** Make sure Vela is in your **Applications** folder, not running from the disk image or from **Downloads**: macOS doesn't let an app replace itself there. Drag it to Applications, open it from there and check again.

**The check fails.** The status line in **Settings → Updates** shows what went wrong, such as no internet connection. Vela tries again the next day, or choose **Check for Updates** to try now. You can always download the latest **Vela.dmg** from the [Install](/guide/install) page instead.

**Vela says "A beta changed your message history".** A beta used your history, and the version you opened is older than it, such as a stable version from **Vela.dmg**. To keep the history safe, this version doesn't open it: saved messages don't show and new ones aren't saved, and nothing is deleted. Choose **Switch to Beta** to get the newest beta, which can read it, or **Quit**. Once a stable version newer than the beta comes out, it reads your history again. **Settings → Advanced** shows the same explanation under **Startup problem**.

**A beta installed after I switched to Stable.** With **Install updates automatically** on, a beta that had already downloaded before you switched can still install when you quit Vela. Vela then keeps it until a stable version passes it, as [Going Back to Stable](#going-back-to-stable) explains.
