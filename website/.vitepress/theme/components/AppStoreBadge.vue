<script setup lang="ts">
// Apple's "Download on the App Store" badge, or "Download on the Mac App
// Store" with `mac`, linking to Vela's App Store page (one page for iPhone,
// iPad and the Mac App Store edition).
//
//   <AppStoreBadge />  <AppStoreBadge mac />
//
// The badges are Apple's own files from Apple Marketing Tools
// (public/badges), unchanged, as Apple's guidelines require: black on the
// light site, white on the dark one, never smaller than 40 pixels tall,
// with clear space of a quarter of their height around them (vela.css),
// and linking only to the App Store.
import { withBase } from 'vitepress'
import { APP_STORE_URL } from '../constants'

const props = defineProps<{ mac?: boolean }>()

const name = props.mac ? 'download-on-the-mac-app-store' : 'download-on-the-app-store'
const alt = props.mac ? 'Download on the Mac App Store' : 'Download on the App Store'
// The badges' own sizes, at 40 pixels tall.
const width = props.mac ? 156 : 120
</script>

<template>
  <a class="app-store-badge" :class="{ 'app-store-badge--mac': mac }" :href="APP_STORE_URL">
    <!-- Lazy, so only the one for the site's mode loads. -->
    <img class="light-only" :src="withBase(`/badges/${name}-black.svg`)" :alt="alt" :width="width" height="40" loading="lazy" />
    <img class="dark-only" :src="withBase(`/badges/${name}-white.svg`)" :alt="alt" :width="width" height="40" loading="lazy" />
  </a>
</template>
