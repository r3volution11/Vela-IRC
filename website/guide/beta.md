---
title: Beta Versions
description: Try the next version of Vela for Mac early. What a beta is, the risk to your saved data, how to get betas in Settings → Updates, going back to stable, and where to get the newest beta.
devices: [mac]
deviceAlternative:
  text: Install on iPhone and iPad
  link: /guide/install#iphone-and-ipad
---

# Beta Versions

Before a new version of Vela is released, it comes out as betas: early builds of that version, so you can try what's new and help find problems before everyone gets it. Betas are for people who don't mind the odd bug. Everyone else is best on the stable version, which is what Vela gets unless you choose otherwise.

Betas are only for Vela for Mac downloaded from this site. Vela from the Mac App Store, and Vela on iPhone and iPad, updates through the App Store and has no Beta channel. Switching from a beta to the Mac App Store edition is like going back to a stable version: the App Store's version can be older than your beta, so the warning below applies. See [Switching Between Them](/guide/install#switching).

A beta reads like "1.7.0 Beta 2" in **Vela → About Vela**, which also says "Beta channel" while you get betas or use one. It's signed, notarized and checked like any release, and it updates itself the same way, as [Updates](/guide/updates) explains. **What's New in Vela** opens the first time each beta does, with everything that changed since the last stable version, and again when the finished version replaces the beta.

::: warning A beta can change your saved data
A beta uses your real networks, settings and saved history. It can change how they're stored in a way the current stable version can't read yet. If you go back to an older version, that version leaves your saved history alone rather than risk damaging it: it says so, offers **Switch to Beta** or **Quit**, and works without saved messages until you're on a version that can read them. Before you switch, back up anything you can't lose: Vela keeps it all in `~/Library/Containers/io.github.r3volution11.Vela`.
:::

## Getting Betas

Open **Settings → Updates** (<kbd>⌘,</kbd>) and set **Get updates**, under **Update Channel**, to **Beta**. Or choose **Updates: Switch to Beta** in the [command palette](/guide/command-palette).

The next time Vela checks, it offers the newest beta. Choose **Vela → Check for Updates…** to get it now. From then on, Vela offers each new beta, and each stable version too, whichever is newer, at the same moments it offers any update.

**Stable**, the default, only ever offers stable versions.

## Going Back to Stable {#going-back-to-stable}

Set **Get updates** back to **Stable**, or choose **Updates: Switch to Stable** in the command palette. Vela never updates to an older version, so it stays on the beta you have until a stable version newer than it comes out, usually the final release of that same version. Then Vela offers it as usual. You don't get any more betas in the meantime.

To go back sooner, install the stable version by hand: choose **Download Stable Version** in **Settings → Updates** (or get **Vela.dmg** from the [Install](/guide/install) page), quit Vela and drag the new one into **Applications**, replacing the beta. Keep in mind the warning above: if the beta changed how your saved data is stored, the older version may not be able to use it.

## Where to Get the Newest Beta

Every beta is published on GitHub as a pre-release: see [Vela's releases](https://github.com/r3volution11/Vela-IRC/releases). The newest beta is the most recent one marked **Pre-release**. Download its **Vela.dmg** and drag Vela into **Applications**, then set **Get updates** to **Beta** to keep getting betas.

The **Download** button on this website always gives the newest stable version, never a beta.

## Found a Problem?

Open an issue on [GitHub](https://github.com/r3volution11/Vela-IRC/issues/new/choose). Say which beta you're on (**Vela → About Vela**) and what you were doing. **Never paste passwords or private logs.**

Checking for betas sends nothing more than any update check; see [What an Update Check Sends](/guide/updates#privacy).
