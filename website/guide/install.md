---
title: Install
description: Get Vela for Mac from the Mac App Store or as a download, or for iPhone and iPad from the App Store, and keep it up to date. Vela needs macOS 26 or iOS 26 or later.
---

# Install Vela

<DownloadCard />

## Requirements

- **macOS 26 Tahoe or later.**
- **Apple silicon or Intel.** Vela is a universal app, so the same download runs natively on both.
- **For Catch Me Up and Writing Tools,** a Mac with Apple silicon and Apple Intelligence turned on. Everything else, translation included, works without it. See [Apple Intelligence & translation](/guide/apple-intelligence#requirements).

## Mac App Store or Direct Download {#editions}

Vela for Mac comes two ways: from the Mac App Store, or as a direct download, **Vela.dmg**, from this site. It's the same app either way. What differs is how it updates, and a few things that come with that:

| | Mac App Store | Direct download |
| --- | --- | --- |
| **Get it from** | The Mac App Store: search for **Vela IRC** | The **Download** button on this site, or [GitHub](https://github.com/r3volution11/Vela-IRC/releases) |
| **Updates** | Through the App Store, like any app from it | Vela updates itself. See [Updates](/guide/updates). |
| **Beta versions** | No | Yes, if you choose them in **Settings → Updates**. See [Beta Versions](/guide/beta). |
| **Alfred workflow** | **Download Workflow** in **Settings → Integrations** downloads it | **Install Workflow…** in **Settings → Integrations** installs the copy that comes with Vela |
| **First launch** | Asks you to agree to the [Community Terms](/terms), once | Goes straight to the welcome |

<!-- TODO: App Store link once Vela is listed -->

See [Alfred & Raycast](/guide/alfred-and-raycast#alfred-install) for the workflow.

### Switching Between Them {#switching}

To your Mac, both are the same app, so they share your settings, networks, themes, history and saved passwords. You can switch whenever you like:

1. Quit Vela (<kbd>⌘Q</kbd>).
2. Drag Vela from Applications to the Trash.
3. Install the other one.

Your data lives outside the app, so it's all there when you open the other one.

If you're on a beta of the direct download, the Mac App Store's version may be older than your beta. If the beta changed your message history, the older version leaves it alone until you update to one that can read it. See [Beta Versions](/guide/beta).

## iPhone and iPad {#iphone-and-ipad}

Vela for iPhone and iPad comes from the App Store: search for **Vela IRC**. It needs iOS 26 or iPadOS 26 or later, and the App Store keeps it up to date. The first time you open it, Vela asks you to agree to the [Community Terms](/terms).

<!-- TODO: App Store link once Vela is listed -->

## Install from the Disk Image

1. Download **[Vela.dmg](https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg)**. It's always the latest release.
2. Open the downloaded file. A window with the Vela icon and your Applications folder appears.
3. Drag **Vela** onto **Applications**.
4. Eject the disk image, then open Vela from the Applications folder or Spotlight.

Every release is signed with a Developer ID and notarized by Apple, so macOS opens it without a security warning. The first time, macOS may still ask you to confirm that you want to open an app downloaded from the internet. Click **Open**.

::: tip Next
Continue with [First launch](/guide/first-launch) to add your first network.
:::

## Updating

From version 1.1, Vela updates itself. It checks for a new version once a day and offers it when you open Vela, never in the middle of a conversation; **Vela → Check for Updates…** checks right away. See [Updates](/guide/updates) for the settings and what a check sends.

That's the direct download. Vela from the Mac App Store, and on iPhone and iPad, updates through the App Store instead, like any app from it.

The first time a new version opens, **What's New in Vela** shows what changed in it, with anything you need to know first, such as a setting that works differently now. Press <kbd>Return</kbd> or <kbd>Esc</kbd> to close it, and choose **Help → What's New in Vela** (or **Help: What's New in Vela** in the [command palette](/guide/command-palette)) to see it again. The [changelog](/changelog) lists what changed in every release.

### From Vela 1.0 {#from-1-0}

Vela 1.0 has no updater, so it never offers a new version, and its **Vela** menu has no **Check for Updates…**. Update it by hand once, and from then on Vela updates itself:

1. Quit Vela (<kbd>⌘Q</kbd>).
2. Download the latest **[Vela.dmg](https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg)** and drag Vela into Applications again. Choose **Replace** when asked.

The same steps work from any version, whenever you'd rather update by hand.

Your networks, settings, themes and saved history are kept. They live outside the app, so replacing it doesn't touch them.

## Uninstalling

1. Quit Vela and drag it from Applications to the Trash.
2. To remove your data too, delete Vela's container folder:

   ```text
   ~/Library/Containers/io.github.r3volution11.Vela
   ```

   It holds your settings, networks, themes and message history, and your [chat logs](/guide/chat-logs) unless you chose another folder for them. In Finder, choose **Go → Go to Folder…** (<kbd>⇧⌘G</kbd>) and paste the path.
3. Saved passwords, channel keys and client certificates are in your login keychain. Open **Keychain Access** and search for `io.github.r3volution11.Vela` to remove them.

## Building from Source

Vela is open source. If you'd rather build it yourself, you need Xcode 27 or later:

```sh
git clone https://github.com/r3volution11/Vela-IRC.git
cd Vela-IRC
scripts/run.sh          # builds and launches build/Vela.app
```

See the [README](https://github.com/r3volution11/Vela-IRC#building-from-source) for details.
