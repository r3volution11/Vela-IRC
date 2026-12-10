<script setup lang="ts">
// Under the home page hero: Vela on a Mac, an iPad and an iPhone together,
// the Mac's window behind and the iPad and iPhone in front of its corners,
// each in Palenight in dark mode and Lighter in light mode, like the app's
// own defaults. The iPad and iPhone are just their screens, with rounded corners and the Mac window's hairline and shadow (vela.css), not
// Apple's device artwork. At phone width the iPad steps aside, leaving the
// Mac and the iPhone.
//
// Only the picture for the site's mode loads: the others are lazy and
// hidden. The Mac's dark window loads first, as the page's largest image.
import { withBase } from 'vitepress'
import { imageSize } from '../imageSizes'

const mac = {
  dark: '/screenshots/home-palenight.webp',
  light: '/screenshots/home-lighter.webp',
  alt: 'Vela on a Mac with the Modern Chat preset: networks and channels in the sidebar, grouped messages with an inline GIF, reactions and a link card, and the member list',
}
const ipad = {
  dark: '/screenshots/ios/hero-ipad.webp',
  light: '/screenshots/ios/hero-ipad-light.webp',
  alt: 'Vela on an iPad, with the sidebar beside the conversation',
}
const iphone = {
  dark: '/screenshots/ios/hero-iphone.webp',
  light: '/screenshots/ios/hero-iphone-light.webp',
  alt: 'Vela on an iPhone, with the conversation filling the screen',
}
const size = (src: string) => imageSize(src) ?? { width: undefined, height: undefined }
</script>

<template>
  <div class="home-hero-shot">
    <div class="home-hero-shot__glow" aria-hidden="true" />
    <div class="home-hero-shot__stage">
      <img
        class="home-hero-shot__img home-hero-shot__mac dark-only"
        :src="withBase(mac.dark)"
        :alt="mac.alt"
        :width="size(mac.dark).width"
        :height="size(mac.dark).height"
        fetchpriority="high"
      />
      <img
        class="home-hero-shot__img home-hero-shot__mac light-only"
        :src="withBase(mac.light)"
        :alt="mac.alt"
        :width="size(mac.light).width"
        :height="size(mac.light).height"
        loading="lazy"
      />
      <div class="home-hero-shot__device home-hero-shot__ipad">
        <img class="dark-only" :src="withBase(ipad.dark)" :alt="ipad.alt" :width="size(ipad.dark).width" :height="size(ipad.dark).height" loading="lazy" decoding="async" />
        <img class="light-only" :src="withBase(ipad.light)" :alt="ipad.alt" :width="size(ipad.light).width" :height="size(ipad.light).height" loading="lazy" decoding="async" />
      </div>
      <div class="home-hero-shot__device home-hero-shot__iphone">
        <img class="dark-only" :src="withBase(iphone.dark)" :alt="iphone.alt" :width="size(iphone.dark).width" :height="size(iphone.dark).height" loading="lazy" decoding="async" />
        <img class="light-only" :src="withBase(iphone.light)" :alt="iphone.alt" :width="size(iphone.light).width" :height="size(iphone.light).height" loading="lazy" decoding="async" />
      </div>
    </div>
  </div>
</template>
