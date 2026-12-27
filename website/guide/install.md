---
title: Install
description: Get Vela for Mac as a download or from the Mac App Store, and for iPhone and iPad from the App Store, and keep it up to date. Vela needs macOS 26, iOS 26 or iPadOS 26 or later.
covers: [updates]
---

<script setup>
import { APP_STORE_URL, MAC_APP_STORE_READY } from '../.vitepress/theme/constants'
import AppStoreBadge from '../.vitepress/theme/components/AppStoreBadge.vue'
</script>

# Install Vela

<div v-if="MAC_APP_STORE_READY">

Vela is free on the Mac, iPhone and iPad. On a Mac, download it from this site or get it from the Mac App Store. On iPhone and iPad, it comes from the App Store.

</div>
<div v-if="!MAC_APP_STORE_READY">

Vela is free on the Mac, iPhone and iPad. On a Mac, download it from this site; it's coming soon to the Mac App Store. On iPhone and iPad, it comes from the App Store.

</div>

<DownloadCard device="touch" only="iphone ipad" />

## Mac {#mac}

<DownloadCard />

<div v-if="MAC_APP_STORE_READY">

Vela for Mac comes two ways: as a direct download, **Vela.dmg**, from this site, or from the Mac App Store. It's the same app either way; [what differs](#editions) is mostly how it updates.

</div>
<div v-if="!MAC_APP_STORE_READY">

Vela for Mac comes two ways: as a direct download, **Vela.dmg**, from this site, or, soon, from the Mac App Store. It's the same app either way; [what differs](#editions) is mostly how it updates.

</div>

### Install from the Disk Image

1. Download **[Vela.dmg](https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg)**. It's always the latest release.
2. Open the downloaded file. A window with the Vela icon and your Applications folder appears.
3. Drag **Vela** onto **Applications**.
4. Eject the disk image, then open Vela from the Applications folder or Spotlight.

Every release is signed with a Developer ID and notarized by Apple, so macOS opens it without a security warning. The first time, macOS may still ask you to confirm that you want to open an app downloaded from the internet. Click **Open**.

### From the Mac App Store {#mac-app-store}

<div v-if="MAC_APP_STORE_READY">

<div class="install-badge"><AppStoreBadge mac /></div>

Open Vela's page in the Mac App Store and click **Get**, or search the Mac App Store for **Vela IRC**. The first time you open it, Vela asks you to agree to the [Community Terms](/terms).

</div>
<div v-if="!MAC_APP_STORE_READY">

**Coming soon.** Vela 2.0 for the Mac App Store is waiting for Apple's review. Until it's out, get Vela for Mac as a direct download, above; you can [switch](#switching) any time.

</div>

::: tip Next
Continue with [First launch](/guide/first-launch) to add your first network.
:::

### Mac App Store or Direct Download {#editions}

It's the same app either way. What differs is how it updates, and a few things that come with that:

| | Direct download | Mac App Store |
| --- | --- | --- |
| **Get it from** | **Download Vela.dmg** on this page, or [GitHub](https://github.com/r3volution11/Vela-IRC/releases) | <span v-if="MAC_APP_STORE_READY"><a :href="APP_STORE_URL">Vela IRC</a> in the Mac App Store</span><span v-else>The Mac App Store, coming soon</span> |
| **Updates** | Vela updates itself. See [Updates](/guide/updates). | Through the App Store, like any app from it |
| **Beta versions** | Yes, if you choose them in **Settings → Updates**. See [Beta Versions](/guide/beta). | No |
| **Alfred workflow** | **Install Workflow…** in **Settings → Integrations** installs the copy that comes with Vela | **Download Workflow** in **Settings → Integrations** downloads it |
| **First launch** | Goes straight to [setting up](/guide/first-launch) | Asks you to agree to the [Community Terms](/terms) first, once |
| **Price** | Free | Free |

See [Alfred & Raycast](/guide/alfred-and-raycast#alfred-install) for the workflow.

### Switching Between Them {#switching}

To your Mac, both are the same app, so they share your settings, networks, themes, history and saved passwords. You can switch whenever you like:

1. Quit Vela (<kbd>⌘Q</kbd>).
2. Drag Vela from Applications to the Trash.
3. Install the other one.

Your data lives outside the app, so it's all there when you open the other one.

If you're on a beta of the direct download, the Mac App Store's version may be older than your beta. If the beta changed your message history, the older version leaves it alone until you update to one that can read it. See [Beta Versions](/guide/beta).

## iPhone and iPad {#iphone-and-ipad}

<DownloadCard device="touch" only="mac none" />

Vela for iPhone and iPad comes from the App Store: tap **Get** on <a :href="APP_STORE_URL">Vela's page</a>, or search the App Store for **Vela IRC**. It's one app for both, free, and the App Store keeps it up to date. The first time you open it, Vela asks you to agree to the [Community Terms](/terms).

Already use Vela on a Mac? Turn on [iCloud sync](/guide/icloud-sync) on both to bring your networks, passwords, themes and settings across. Then see [Getting Around on iPhone and iPad](/guide/getting-around).

## Requirements

| Device | Vela needs |
| --- | --- |
| **Mac** | macOS 26 Tahoe or later, on Apple silicon or Intel. Vela is a universal app, so the same download runs natively on both. |
| **iPhone** | iOS 26 or later |
| **iPad** | iPadOS 26 or later |

**For Catch Me Up and Writing Tools,** your device needs Apple Intelligence turned on: a Mac with Apple silicon, an iPhone 15 Pro or later, or an iPad with an M1 or A17 Pro chip or later. Everything else, translation included, works without it. See [Apple Intelligence & translation](/guide/apple-intelligence#requirements).

## Updating

::: device mac
Vela downloaded from this site updates itself, from version 1.1. It checks for a new version once a day and offers it when you open Vela, never in the middle of a conversation. **Vela → Check for Updates…** checks right away. See [Updates](/guide/updates) for the settings and what a check sends.

Vela from the Mac App Store updates through the App Store instead, like any app from it.
:::

::: device touch
The App Store keeps Vela up to date, like any app from it: by itself, with automatic app updates on, or when you tap **Update** on Vela's page in the App Store. Vela on iPhone and iPad has no update settings of its own and no beta versions.
:::

The first time a new version opens, **What's New in Vela** shows what changed in it, in short: its highlights and the fixes you'd notice, after anything you need to know first, such as a setting that works differently now. A release with headline features, such as 2.0, starts with short clips of them, each with a title and a line about it; they play muted, and wait for you to press **Play** with [Reduce Motion](/guide/accessibility#motion) on. **All Releases** opens the [changelog](/changelog), with the same short notes for every release. Every detail of every change is in the [full changelog](https://github.com/r3volution11/Vela-IRC/blob/main/CHANGELOG.md) on GitHub.

::: device mac
Press <kbd>Return</kbd> or <kbd>Esc</kbd> to close it, and choose **Help → What's New in Vela** (or **Help: What's New in Vela** in [Search or Commands](/guide/command-palette#run-a-command)) to see it again.
:::

::: device touch
Tap **Continue** to close it. To see it again, tap **What's New** in **Settings → About Vela**, or choose **Help: What's New in Vela** in [Search or Commands](/guide/command-palette#run-a-command).
:::

### From Vela 1.0 <Badge text="Mac" /> {#from-1-0}

Vela 1.0 for Mac has no updater, so it never offers a new version, and its **Vela** menu has no **Check for Updates…**. Update it by hand once, and from then on Vela updates itself:

1. Quit Vela (<kbd>⌘Q</kbd>).
2. Download the latest **[Vela.dmg](https://github.com/r3volution11/Vela-IRC/releases/latest/download/Vela.dmg)** and drag Vela into Applications again. Choose **Replace** when asked.

The same steps work from any version, whenever you'd rather update by hand.

Your networks, settings, themes and saved history are kept. They live outside the app, so replacing it doesn't touch them.

## Uninstalling

::: device mac
1. Quit Vela and drag it from Applications to the Trash.
2. To remove your data too, delete Vela's container folder:

   ```text
   ~/Library/Containers/io.github.r3volution11.Vela
   ```

   It holds your settings, networks, themes and message history, and your [chat logs](/guide/chat-logs) unless you chose another folder for them. In Finder, choose **Go → Go to Folder…** (<kbd>⇧⌘G</kbd>) and paste the path.
3. To remove saved passwords, channel keys and API keys too, open **Keychain Access** and delete the items named `io.github.r3volution11.Vela`. Client certificates you imported stay in your login keychain, under each certificate's own name, until you delete them there. If you sync passwords with [iCloud](/guide/icloud-sync), deleting them removes them from your other devices too.
:::

::: device touch
1. Touch and hold Vela on the Home Screen, tap **Remove App**, then tap **Delete App**.
2. That deletes everything Vela keeps on that iPhone or iPad: your settings, networks, themes, message history, and the [chat logs](/guide/chat-logs) in Vela's own folder. Logs in a folder you chose, such as one in iCloud Drive, stay there.
3. Passwords are kept by the system, which can hold on to them after the app is gone. To remove a network's passwords, remove the network in Vela before you delete it. With iCloud sync on, that removes the network from your other devices too.
:::

With [iCloud sync](/guide/icloud-sync) on, what you shared stays in your iCloud for your other devices: the **Vela** folder in iCloud Drive, and your passwords in iCloud Keychain. See [Turning it off](/guide/icloud-sync#turning-it-off).

## Building from Source

Vela is open source. If you'd rather build it yourself, you need a Mac with Xcode 27 or later.

::: device mac

```sh
git clone https://github.com/r3volution11/Vela-IRC.git
cd Vela-IRC
scripts/run.sh          # builds and launches build/Vela.app
```

See the [README](https://github.com/r3volution11/Vela-IRC#building-from-source) for details.
:::

::: device touch

```sh
git clone https://github.com/r3volution11/Vela-IRC.git
cd Vela-IRC
scripts/run-ios.sh --demo                 # the iPhone Simulator, with sample content
scripts/run-ios.sh --device "My iPhone"   # your own iPhone or iPad, by name
```

What you build is Vela Dev, a separate app from the App Store's Vela. Running it on your own iPhone or iPad needs Developer Mode on it and your Apple Account in Xcode: see [Running on iPhone and iPad](https://github.com/r3volution11/Vela-IRC/blob/main/CONTRIBUTING.md#running-on-iphone-and-ipad).
:::
