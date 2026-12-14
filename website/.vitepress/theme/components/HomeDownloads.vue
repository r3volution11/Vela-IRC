<script setup lang="ts">
// The home page's ways to get Vela, in its hero and at the end of the page,
// for the visitor's device (devices.mts sets <html data-device>):
//
//   Mac:            Download for Mac (Vela.dmg), the Mac App Store, then
//                   "Also on iPhone and iPad"
//   iPhone or iPad: the App Store, then "Also on Mac"
//   no device:      all three, the Mac first
//
// Every link is in the page for everyone (search engines and
// scripts/check-site.mjs see the download); CSS shows the ones for the
// device (`data-vela-for`, vela.css), so nothing changes after the page
// loads and nothing is lost before it does. With `center`, the row is
// centered, as in the call to action at the end of the page.
import { withBase } from 'vitepress'
import { DOWNLOAD_URL, MAC_APP_STORE_READY } from '../constants'
import AppStoreBadge from './AppStoreBadge.vue'

defineProps<{ center?: boolean }>()
</script>

<template>
  <div class="home-downloads" :class="{ 'home-downloads--center': center }">
    <a class="vela-button vela-button--brand home-downloads__dmg no-icon" data-vela-for="mac none" :href="DOWNLOAD_URL">Download for Mac</a>
    <AppStoreBadge v-if="MAC_APP_STORE_READY" mac data-vela-for="mac none" />
    <span v-else class="home-downloads__soon" data-vela-for="mac none">Mac App Store: coming soon</span>
    <AppStoreBadge data-vela-for="iphone ipad none" />
    <a class="home-downloads__also" data-vela-for="mac" :href="withBase('/guide/install#iphone-and-ipad')">Also on iPhone and iPad <span aria-hidden="true">→</span></a>
    <a class="home-downloads__also" data-vela-for="iphone ipad" :href="withBase('/guide/install#mac')">Also on Mac <span aria-hidden="true">→</span></a>
  </div>
</template>
