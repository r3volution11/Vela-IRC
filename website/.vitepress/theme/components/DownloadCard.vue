<script setup lang="ts">
// The download boxes on the Install page.
//
//   <DownloadCard />               Vela for Mac: Vela.dmg, with the Mac App Store after it
//   <DownloadCard device="touch" /> Vela for iPhone and iPad: the App Store badge
//
// `only` shows a card to some devices alone ("iphone ipad", or "mac none"
// with "none" for a visitor whose device isn't known), with CSS
// (`data-vela-for`, vela.css), so the page can lead with the card for the
// visitor's device without repeating it.
import { withBase } from 'vitepress'
import { APP_STORE_URL, DOWNLOAD_URL, MAC_APP_STORE_READY, RELEASES_URL } from '../constants'
import AppStoreBadge from './AppStoreBadge.vue'

defineProps<{ device?: 'mac' | 'touch'; only?: string }>()
</script>

<template>
  <div v-if="device === 'touch'" class="download-card download-card--touch" :data-vela-for="only">
    <img class="download-card__icon" :src="withBase('/vela-icon.webp')" alt="" width="88" height="88" />
    <div class="download-card__body">
      <p class="download-card__title">Vela for iPhone and iPad</p>
      <p class="download-card__meta">iOS 26 or iPadOS 26 or later · One app for both · Free</p>
      <div class="download-card__actions">
        <AppStoreBadge />
      </div>
    </div>
  </div>
  <div v-else class="download-card" :data-vela-for="only">
    <img class="download-card__icon" :src="withBase('/vela-icon.webp')" alt="" width="88" height="88" />
    <div class="download-card__body">
      <p class="download-card__title">Vela for Mac</p>
      <p class="download-card__meta">Direct download · macOS 26 or later · Apple silicon &amp; Intel · Signed and notarized</p>
      <div class="download-card__actions">
        <a class="download-card__button no-icon" :href="DOWNLOAD_URL">Download Vela.dmg</a>
        <a class="download-card__link no-icon" :href="RELEASES_URL">All Releases</a>
      </div>
      <p v-if="MAC_APP_STORE_READY" class="download-card__alt">Or get it from the <a class="no-icon" :href="APP_STORE_URL">Mac App Store</a>.</p>
      <p v-else class="download-card__alt">Coming soon to the Mac App Store.</p>
    </div>
  </div>
</template>
