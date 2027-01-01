---
title: iCloud Sync
description: Share your networks, passwords, themes and settings between your Macs, iPhones and iPads with iCloud. Turning it on, what syncs, what stays on each device, and privacy.
---

# iCloud Sync

iCloud sync keeps Vela the same on your Macs, iPhones and iPads signed in to the same Apple Account. Add a network on your Mac and it's on your iPhone, with its password. Pick a theme on your iPad and your Mac follows.

It shares four things, and each device chooses which:

- **Networks:** their servers, identities and channels to join, and the order of your networks and of each network's channels and conversations.
- **Passwords:** server, SASL and NickServ passwords, channel keys, and the keys for your AI providers and GIF search, through iCloud Keychain.
- **Themes:** the themes in your Themes folder.
- **Settings:** your settings.json, in groups. Some groups, such as the layout, stay on each device unless you choose otherwise.

It's off until you turn it on, on each device. Nothing goes anywhere but your own iCloud: see [Privacy](#privacy).

## Turning It On {#turning-it-on}

On each device you want to share with, do one of these:

- On a new device, choose **Sync with iCloud** when Vela asks [Already Use Vela?](/guide/first-launch#already-use-vela) at first launch. Vela brings your networks over and opens them, and skips Choose a Nickname: your nickname comes from iCloud too.
- Open **Settings → iCloud Sync** and turn on **Sync with iCloud**. <Device mac>Settings is **Vela → Settings…** (<kbd>⌘,</kbd>).</Device><Device touch>Settings is the gear at the bottom of the sidebar, or at the end of the title bar with tabs or in Focus.</Device>
- On the welcome screen of a new install that you set up yourself, choose **Sync with iCloud**, under **Add a Network or Bouncer…**. When another device has already shared its networks, the welcome screen says "Your networks are in iCloud from another device.", and they come over as soon as you turn it on.
- In [Search or Commands](/guide/command-palette#run-a-command)<Device mac> (<kbd>⇧⌘P</kbd>)</Device>, choose **iCloud: Sync with iCloud**.

The device needs to be signed in to iCloud, with iCloud Drive on: see <Device mac>**System Settings → *your name* → iCloud**</Device><Device touch>**Settings → *your name* → iCloud**</Device>.

The first time a device syncs, iCloud's settings win where they differ from the device's, and the networks and themes in iCloud are added to the device's own. Its own networks and themes go to iCloud too, except that a network already in iCloud (the same server, port and nick) is joined to it rather than added twice. After that, each change goes everywhere.

### The First Sync Waits for iCloud {#first-sync}

Right after you install Vela, iCloud Drive can take a moment to tell it what your other devices have shared. So before a device's first sync, Vela waits until iCloud has listed what's in Vela's folder, and a few seconds more for what comes right after. Meanwhile **Settings → iCloud Sync** says **Syncing…**, and Already Use Vela? and the welcome screen say "Bringing your networks from iCloud…". Nothing goes from the device to iCloud until then, and a file iCloud has but hasn't downloaded yet is waited for, never taken as missing.

If iCloud hasn't answered within half a minute, offline say, Vela gives up for now without syncing anything and says **Downloading from iCloud…**. It asks again a minute later, when you come back to Vela, and when you <Device mac>click</Device><Device touch>tap</Device> **Sync Now**.

A device with nothing to share yet, such as a new install with no networks or themes of its own, adds nothing to iCloud: no empty list of networks, and no empty Themes folder.

::: tip Start with the device you like best
Since iCloud's settings win the first time each device syncs, turn sync on first on the device that's set up the way you want. The others then take its settings.
:::

## What Stays on Each Device {#what-stays}

Some things never sync:

- **Message history.** Each device keeps its own messages, [Activity](/guide/activity) and read positions. With a [bouncer](/guide/bouncers), each device gets your history from it, and with soju or Ergo, what you've read on one device is read on the others: see [What You've Read](/guide/bouncers#read-markers).
- **Client certificates.** Each device picks its own, in the network editor.
- **Channels waiting to be left on a bouncer.** When you leave or remove a channel while Vela isn't connected to the bouncer, the device you did it on tells the bouncer when it next connects.
- **The iCloud Sync and Updates settings.** Each device chooses for itself what it syncs, and how it updates.
- **Chat logs.** Each device writes its own, if you turn them on.
- **Tiles.** Each device reopens the [tiles](/guide/tiles#restore) it had. Their settings are in the **Layout** group below.
- **Where the setup guide got to.** Each device remembers for itself whether it asked [Already Use Vela?](/guide/first-launch#already-use-vela) and [Choose a Nickname](/guide/first-launch#choose-a-nickname) at first launch, and where [Customize Appearance](/guide/first-launch#make-it-yours) was left. The nickname and the choices you made in it are settings, and sync with their groups.

## Choosing What Syncs {#choosing}

Each device makes its own choices in **Settings → iCloud Sync**, and they don't change the other devices.

Under **What Syncs**:

| Switch | What it shares |
| --- | --- |
| **Networks** | Servers, identities, channels to join, and the order of your networks and their channels and conversations. Client certificates stay on each device. |
| **Passwords** | Server passwords, SASL and NickServ passwords, channel keys and AI keys, through iCloud Keychain. |
| **Themes** | The theme files in your Themes folder. |

All three are on when you turn on sync.

### Settings That Sync {#settings-that-sync}

**Settings That Sync** has a switch for each group of settings. Turned off, that group stays on this device:

| Group | What's in it | Unless you choose otherwise |
| --- | --- | --- |
| **Themes** | The theme, the day and night themes, when Vela switches between them, and color customizations | Syncs |
| **Messages** | How messages look and behave: text size, layout (and the layout for each [window size](/guide/window-sizes)), spacing, timestamps, nick colors, the message box | Syncs |
| **Media and GIFs** | Link previews, images, video and GIFs | Syncs |
| **Notifications and Activity** | Notifications, highlight words and Activity | Syncs |
| **Connections and Channels** | [Your Nickname](/guide/adding-a-network#your-nickname), reconnecting, channels and moderation | Syncs |
| **Intelligence and Translation** | Apple Intelligence, AI providers and translation | Syncs |
| **Layout** | Navigation (with **Fit layouts to the window**, and the window layout for each [window size](/guide/window-sizes)), the sidebar, tabs, tiles and the member list | Stays on each device |
| **Dock and Badge** | The Dock or Home Screen badge, bounces and the offline mark | Stays on each device |
| **Typing** | Autocorrect, spelling, the send button and typing indicators | Stays on each device |
| **App Icon** | The app icon in the Dock or on the Home Screen | Stays on each device |
| **History and Chat Logs** | Saving message history and chat logs | Stays on each device |
| **Accessibility** | Reduce Motion, Differentiate Without Color, underlined links, color-blind-friendly nick colors and spoken mentions, from [Settings → Accessibility](/guide/accessibility#settings) | Syncs |

Layout, Dock and Badge, Typing, App Icon and History stay on each device to begin with, since they're usually different on a Mac, an iPhone and an iPad.

For example, to share a theme between your Mac and iPad while your iPhone keeps its own, turn off **Themes** under **Settings That Sync** on the iPhone. The **Themes** switch under **What Syncs** is different: it shares the theme files themselves, so the iPhone can still use a theme you made on your Mac.

To keep a single setting on a device, list it in [`sync.deviceOnlyKeys`](/reference/settings#sync.deviceOnlyKeys). **Settings That Stay Here**, at the bottom of **Settings → iCloud Sync**, opens it in the [settings editor](/customize/settings-editor). See [In settings.json](#settings-json).

## How Changes Come Together {#merging}

Each device keeps its own settings, networks and themes, and works with them as usual. The shared copies live in Vela's folder in iCloud Drive. Each time a device syncs, it compares its own files and the shared copies with the copy from its last sync, to see what changed on each side. So changes made on different devices both survive, even when they happen while one of them is offline.

- **Settings** come together key by key: a text size changed on your Mac and a highlight word added on your iPhone both stay.
- **Networks** come together network by network, and field by field when two devices changed the same network: a new channel on one and a new nick on the other both stay.
- **When two devices change the same thing,** the newer change wins.
- **Themes** sync file by file. Removing a theme on one device removes it on the others. When two devices changed the same theme, the newer one keeps its name and the other is kept beside it, as "Name copy.json".

A change from another device to a network you're connected to reconnects it only when it changes the server, the port, TLS, the nick or the SASL account.

### Removing a Network {#removing-a-network}

::: warning Removing a network removes it everywhere
When you remove a network on one device, it's removed on your other devices too, with its saved history there.
:::

The shared networks.json remembers removed networks for 180 days (under `removedNetworks`), so a device that's been away for a while removes them too when it next syncs. If someone edited the network on another device after it was removed, the edit wins and the network stays.

Vela never removes a network just because it's missing from iCloud. That can happen when two devices write at the same moment, or when someone deletes the file. A missing network is shared again. In the same way, deleting the shared files in iCloud Drive doesn't remove anything: they're shared again.

### When iCloud Sets a Copy Aside {#copies-set-aside}

When two devices each make the same file in Vela's folder before either has seen the other's, iCloud keeps one under the name and renames the other, as "settings 2.json", "networks 2.json" or "Themes 2". Each shared copy names itself (see [The Files in iCloud Drive](#files)), so a device can tell when the copy in a file's place isn't the one it last synced. It then joins that copy to its own, as on a first sync: nothing missing from the copy is removed, and a network in both is joined rather than listed twice.

A copy that Vela 2.5 or earlier made anew has no name, say after the files were deleted in iCloud Drive, and it's joined the same way. So a setting reset, or a theme removed, on that device in the same sync comes back once: reset or remove it again. A network removed there is still removed everywhere.

Vela doesn't use the renamed copies. Once your devices have synced, you can remove them.

## The Files in iCloud Drive {#files}

The shared copies are in a folder named **Vela** in iCloud Drive (**Vela Dev** for the development build):

| File | Holds |
| --- | --- |
| `settings.json` | The settings your devices share |
| `networks.json` | Your networks, without passwords |
| `Themes/` | Your theme files |

You can open and edit them in any app.

Each copy also names itself, so Vela can tell one copy from another ([When iCloud Sets a Copy Aside](#copies-set-aside)): `"sync.sharedCopy"` in settings.json, `"sharedCopy"` in networks.json, and a hidden `.sharedCopy` file in Themes. Leave them as they are. Copies made before Vela 2.6 have none, and don't need one.

::: device mac
In Finder, they're under **iCloud Drive → Vela**. **Show in Finder**, in **Settings → iCloud Sync**, opens the folder.
:::

::: device touch
In the Files app, they're under **iCloud Drive → Vela**.
:::

A change you save there goes to each device the next time it syncs. The shared settings.json keeps your comments, as your own [settings.json](/customize/settings-json#comments) does. Passwords are never in these files: they're in iCloud Keychain.

If one of the files can't be read, say a settings.json with a missing comma, that part waits until it's fixed, and the rest keeps syncing. **Settings → iCloud Sync** says what's wrong under **Some things didn't sync**, for example "settings.json in iCloud isn't valid, so it waits until it's fixed."

## Sync Status {#status}

While sync is on, **Settings → iCloud Sync** shows how it's going, under **Sync with iCloud**:

| Status | What it means |
| --- | --- |
| **Up to date** | Everything here is in iCloud, and iCloud's changes are here. It says when it last synced. |
| **Synced, with problems** | Something couldn't sync, and Settings says what, under **Some things didn't sync**. |
| **Syncing…** | Syncing now. It shows as soon as you turn sync on, before the first sync starts, and while a device's [first sync](#first-sync) waits for iCloud to list what's in Vela's folder. |
| **Downloading from iCloud…** | iCloud is still bringing over what another device shared. It syncs once it's here. On a device's [first sync](#first-sync), it can also mean iCloud hasn't said yet what's in Vela's folder: Vela syncs nothing until it knows, and asks again a minute later. |
| **iCloud Drive is off** | Sign in to iCloud and turn on iCloud Drive, then Vela syncs. |
| **Not available in this build** | This copy of Vela isn't signed by Vela's team, so it can't use Vela's iCloud: a copy you built yourself, say. Get Vela from the [Install](/guide/install) page to sync. |

Vela syncs when it opens, when you come back to it, a couple of seconds after you change something, and when iCloud brings a change from another device. To sync right away, <Device mac>click</Device><Device touch>tap</Device> **Sync Now**, or choose **iCloud: Sync Now** in Search or Commands. **iCloud: Show Sync Settings** opens **Settings → iCloud Sync**.

## In settings.json {#settings-json}

| Setting | Key | Default |
| --- | --- | --- |
| **Sync with iCloud** | [`sync.enabled`](/reference/settings#sync.enabled) | Off |
| **Networks** | [`sync.networks`](/reference/settings#sync.networks) | On |
| **Passwords** | [`sync.passwords`](/reference/settings#sync.passwords) | On |
| **Themes** | [`sync.themes`](/reference/settings#sync.themes) | On |
| **Settings That Sync** | [`sync.deviceOnly`](/reference/settings#sync.deviceOnly): the groups that stay on this device | `["layout", "badge", "typing", "appIcon", "history"]` |
| Single settings that stay | [`sync.deviceOnlyKeys`](/reference/settings#sync.deviceOnlyKeys) | `[]` |

These settings never sync themselves, so each device keeps its own. For example, an iPhone that keeps its own theme and text size:

```jsonc
{
    "sync.enabled": true,
    // Everything that stays by default, plus the theme.
    "sync.deviceOnly": ["themes", "layout", "badge", "typing", "appIcon", "history"],
    "sync.deviceOnlyKeys": ["chat.fontSize"]
}
```

Each group in `sync.deviceOnly` covers these keys:

| Group | Keys |
| --- | --- |
| `themes` | `appearance.*`, except `appearance.appIcon` and `appearance.messageBoxBorder` |
| `messages` | `chat.*` and `appearance.messageBoxBorder` |
| `media` | `media.*` and `gifs.*` |
| `notifications` | `notifications.*`, `highlight.*` and `activity.*` |
| `connections` | `connection.*`, `channels.*` and `moderation.*` |
| `intelligence` | `intelligence.*` and `translation.*` |
| `layout` | `navigation.*`, `sidebar.*`, `tabs.*` and `memberList.*` |
| `badge` | `dock.*` |
| `typing` | `input.*` |
| `appIcon` | `appearance.appIcon` |
| `history` | `history.*` and `logging.*` |

`sync.*` and `updates.*` never sync. A key Vela doesn't know, such as one from a newer version, syncs.

## Turning It Off {#turning-it-off}

Turn off **Sync with iCloud** on a device to stop it syncing. It keeps its networks, themes and settings as they are, and your other devices carry on without it.

Its passwords are copied back to the device. They stay in iCloud Keychain too, so your other devices keep them. The shared files stay in iCloud Drive.

Turning off **Networks**, **Passwords** or **Themes** works the same way for that part alone.

When you turn sync back on, what you changed on the device meanwhile goes to your other devices. What you removed meanwhile comes back from iCloud instead of being removed everywhere: after **Reset All Settings** (which also turns sync off), turning sync on again brings your synced settings back rather than resetting them on every device.

## Another Apple Account {#another-account}

If you sign in to iCloud with another Apple Account, Vela joins that account's iCloud as it does the first time a device syncs: iCloud's settings win where they differ, and its networks and themes are added. Nothing is removed from the device.

## Privacy {#privacy}

- **There's no Vela server.** Everything goes only to your own iCloud, and Vela collects nothing.
- **Settings, networks and themes are files in iCloud Drive,** encrypted by Apple. With Advanced Data Protection on, they're end-to-end encrypted too.
- **Passwords are in iCloud Keychain,** which is always end-to-end encrypted.
- **Your messages aren't part of it.** Message history stays on each device.

See [Privacy](/help/privacy#icloud-sync) for everything Vela keeps and sends.

## Troubleshooting {#troubleshooting}

**Something from another device doesn't show up.** Check that **Sync with iCloud** is on for both devices, and that the part you're missing (**Networks**, **Passwords**, **Themes**, or its group under **Settings That Sync**) is on for both. Then <Device mac>click</Device><Device touch>tap</Device> **Sync Now**. **Downloading from iCloud…** means iCloud is still bringing it over; on a slow connection, that can take a while.

**Downloading from iCloud… doesn't go away on a new device.** iCloud hasn't told Vela what's in its folder yet, so Vela [waits](#first-sync) rather than start from nothing. Check that the device is online, signed in to iCloud and has iCloud Drive on, then <Device mac>click</Device><Device touch>tap</Device> **Sync Now**.

**There's a "settings 2.json" in Vela's folder in iCloud Drive.** iCloud set it aside when two devices made the file at the same moment: see [When iCloud Sets a Copy Aside](#copies-set-aside).

**Passwords don't come over.** They go through iCloud Keychain, so make sure it's on in iCloud's settings on both devices. Until a network's password arrives, the network doesn't connect, rather than connect without logging you in: it says "Waiting for Libera.Chat's password from iCloud", and connects by itself once the password is there. On a new device that's often within a minute. If you enter the password yourself meanwhile, it becomes the password on your other devices too, so make sure it's the right one. See [When Vela doesn't have your password](/guide/adding-a-network#password-missing).

**A network shows up twice.** When a device first syncs, a network you added on it yourself is joined to the same one in iCloud if the server, port and nick all match, so it isn't listed twice, and the device keeps its history for it. If one of those differs (a different port, say), sync can't tell they're the same network and keeps both. Remove the one you don't want. Remember that [removing a network](#removing-a-network) removes its saved history on every device: with a bouncer, history fills in again from it.

**"Some things didn't sync".** A file Vela syncs can't be read. The message says which one and where: on this device, or in iCloud. Fix the mistake in any editor for the [files in iCloud Drive](#files)<Device mac>, or in **Settings → Advanced** for your own settings.json</Device>, and sync carries on.

**Going back to Vela 1.x on a Mac.** The first time Vela 2.0 opens on a Mac, it moves your passwords, channel keys and API keys from your login keychain, where earlier versions kept them, to the keychain iCloud Keychain uses. macOS doesn't ask about it. It happens whether or not you turn on sync. Vela 1.x can't see them there, so if you open 1.x again, enter them again in it.
