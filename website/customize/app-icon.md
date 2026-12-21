---
title: App Icon
description: Vela's icon, a V with a star in its notch, and how to choose one of its six versions, for the Dock on a Mac or the Home Screen on iPhone and iPad.
---

# App Icon

Vela's icon is a glass **V** on a navy background, with a small four-point star in its notch. *Vela* is Latin for "the sails", and it's also the name of a constellation in the southern sky; the star is a nod to it.

The icon comes in six versions.<Device mac> The standard one, **Vela**, is what macOS shows in Finder, Spotlight and the Apps list, and the other five are alternatives for the Dock.</Device><Device iphone> Any of the six can be Vela's icon on your iPhone's Home Screen.</Device><Device ipad> Any of the six can be Vela's icon on your iPad's Home Screen.</Device>

<Screenshot shared src="/screenshots/app-icons.webp" light="/screenshots/app-icons-light.webp" alt="Vela's six icons in a row: Vela (navy with a cyan V), Midnight (near-black with a pale ice V), Graphite (charcoal with a silver V), Sunrise (deep plum with a peach-to-coral V and a warm star), Paper (white with a deep blue V) and Vivid (bright blue with a white V)" caption="Vela, Midnight, Graphite, Sunrise, Paper and Vivid." />

## Choosing an Icon {#choosing}

::: device mac
Open **Settings** (<kbd>⌘,</kbd>), go to **Appearance → Dock Icon**, and click an icon. The Dock changes straight away, and Vela uses your choice each time it opens.
:::

::: device iphone
Open **Settings** from the gear at the bottom of the sidebar (swipe right for it), or at the end of the title bar with tabs or in Focus. Go to **Appearance → App Icon**, and tap an icon. iOS shows a message that the icon has changed; tap **OK**, and your Home Screen has the new icon.
:::

::: device ipad
Open **Settings** from the gear at the bottom of the sidebar, or at the end of the title bar with tabs or in Focus. Go to **Appearance → App Icon**, and tap an icon. iPadOS shows a message that the icon has changed; tap **OK**, and your Home Screen has the new icon.
:::

| Icon | Looks like |
|---|---|
| **Vela** (the default) | The standard icon: navy, with a cyan V and a white star. |
| **Midnight** | Near-black, with a pale ice V. |
| **Graphite** | Charcoal, with a silver V. |
| **Sunrise** | Deep plum, with a peach-to-coral V and a warm star. |
| **Paper** | White, with a deep blue V and star. |
| **Vivid** | Bright blue, with a white V. |

::: device mac
<Screenshot src="/screenshots/settings-app-icon.webp" devices="mac" alt="Settings → Appearance: the Dock Icon section, between Make Your Own and Details, with the App icon row showing six small icons and a ring around Sunrise, above the note about where the icon shows" caption="Dock icon, near the bottom of Settings → Appearance." />

Hover an icon for its name. A ring marks the one in use, and the row's description names it.

From [Search or Commands](/guide/command-palette#run-a-command): **Appearance: Next App Icon** steps through the six (after Vivid, it's back to Vela), and **Appearance: App Icon: Vela**, **Midnight**, **Graphite**, **Sunrise**, **Paper** or **Vivid** picks one.
:::

::: device iphone
<Screenshot src="/screenshots/ios/iphone-app-icon.webp" device="iphone" alt="Settings → Appearance on iPhone: the App Icon section, with a line naming the icon in use above the six icons, a ring around Sunrise, and the note about where the icon shows" caption="App Icon, near the bottom of Settings → Appearance." />

A ring marks the one in use, and the line above the icons names it.
:::

::: device ipad
<Screenshot src="/screenshots/ios/ipad-app-icon.webp" device="ipad" alt="Settings → Appearance on iPad: the App Icon section, with a line naming the icon in use above the six icons, a ring around Sunrise, and the note about where the icon shows" caption="App Icon, near the bottom of Settings → Appearance." />

A ring marks the one in use, and the line above the icons names it.
:::

With [iCloud sync](/guide/icloud-sync) on, each device keeps its own icon, unless you turn on **App Icon** under **Settings That Sync**.

## Where Your Choice Shows {#where-it-shows}

::: device mac
The icon you choose shows in the **Dock** and the **app switcher** (<kbd>⌘Tab</kbd>) while Vela is open. Everywhere else, macOS shows the standard icon:

- in **Finder**, **Spotlight**, the **Apps** list and **notifications**;
- in the **Dock while Vela is quit**, if you keep it there;
- for a moment as Vela opens, before it switches to your choice.

That's a limit of macOS, not a setting you've missed. Mac apps can't switch icons the way iPhone and iPad apps can. While an app is running it can change its Dock icon, but the icon Finder and Spotlight show is part of the app itself. Vela never changes its own app: it's sandboxed, and its files are signed and notarized by Apple, so they stay exactly as they were installed until an [update](/guide/updates) replaces the whole app with the next signed version.
:::

::: device iphone
The icon you choose is Vela's icon everywhere on your iPhone: on the **Home Screen**, in the **App Library**, in **Spotlight** and in the **Settings** app, whether or not Vela is running.
:::

::: device ipad
The icon you choose is Vela's icon everywhere on your iPad: on the **Home Screen** and in the Dock at the bottom of the screen, in the **App Library**, in **Spotlight** and in the **Settings** app, whether or not Vela is running.
:::

## Dark, Clear and Tinted Icons {#icon-and-widget-style}

::: device mac
macOS 26 lets you choose how every app icon looks, in **System Settings → Appearance → Icon & widget style**:

- **Default:** full color.
- **Dark:** a darker background.
- **Clear:** see-through glass, light, dark or automatic.
- **Tinted:** glass in one color of your choice.

The standard Vela icon is built for all four: its V and star are separate layers of Liquid Glass, so macOS can restyle them like the icons of Apple's own apps. You'll see the style you pick in Finder, Spotlight and the Apps list, and in the Dock when you've chosen **Vela**.

The other five icons are fixed pictures. They look the same whatever your Icon & widget style is. If you use Dark, Clear or Tinted and want the Dock to match the rest of your icons, choose **Vela**.

When a network goes offline, Vela draws a small amber [offline mark](/guide/notifications#offline) on whichever icon you chose. To draw it on the standard icon, Vela shows a picture of it in the Dock, so it may not follow Dark, Clear or Tinted until the network is back and the mark goes away.
:::

::: device touch
You choose how Home Screen icons look: touch and hold an empty part of the Home Screen, then tap **Edit → Customize** and pick **Default**, **Dark**, **Clear** or **Tinted**. All six of Vela's icons follow your choice.

There's no offline mark on the icon. Its [badge](/guide/notifications#dock-badge) counts your unread messages, as the Dock's does on a Mac.
:::

## In settings.json {#settings-json}

The choice is saved in [settings.json](/customize/settings-json) as [`appearance.appIcon`](/reference/settings#appearance.appIcon):

```jsonc
{
    // vela (the default), midnight, graphite, sunrise, paper or vivid
    "appearance.appIcon": "sunrise"
}
```

Vela picks up a change as soon as settings.json is saved. An unknown value is ignored, and Vela shows the standard icon.
