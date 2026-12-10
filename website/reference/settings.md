---
title: Settings Keys
description: Every key in Vela's settings.json, with its type, default value, what it does and which devices it works on, generated from Vela's source code.
---

# Settings Keys

Every setting Vela knows, as it appears in [settings.json](/customize/settings-json). Most also have a control on one of the Settings panes, and all of them are in the [settings editor](/customize/settings-editor) in **Settings → Advanced**, where you can search them. Select a key to get a link to it.

::: info Always current
This list is generated from Vela's source code each time the site is built, so it matches the latest release.
:::

**Which devices.** Settings work the same on a Mac, iPhone and iPad, except the ones marked <span class="device-badge">Mac</span>, which do something only on a Mac, and <span class="device-badge">iPhone & iPad</span>, which do something only on iPhone and iPad. [`discover.showAdultChannels`](#discover.showAdultChannels) is marked Mac because only a Mac can turn it on; it applies on every device that [syncs](/guide/icloud-sync).

[`intelligence.privateCloudCompute`](#intelligence.privateCloudCompute) is for [Private Cloud Compute for long catch-ups](/guide/apple-intelligence#private-cloud-compute), which arrives in a later version. Until then only development builds know it: the released app doesn't show it in the settings editor, and lists it as an unknown key if it's in settings.json.

<!--@include: ../_generated/settings.md-->
