<script setup lang="ts">
// Under the home page's hero text (the home-hero-actions-after slot): the
// ways to get Vela for the visitor's device (HomeDownloads), then what it
// needs there. Like the downloads, every line is in the page and CSS shows
// the visitor's (`data-vela-for`, vela.css); with no device, the line
// covers all three.
import { useData } from 'vitepress'
import HomeDownloads from './HomeDownloads.vue'

const { frontmatter } = useData()
</script>

<template>
  <template v-if="frontmatter.layout === 'home'">
    <HomeDownloads />
    <p class="home-requirements">
      <span data-vela-for="mac">macOS 26 or later</span>
      <span data-vela-for="mac" aria-hidden="true">·</span>
      <span data-vela-for="mac">Apple silicon &amp; Intel</span>
      <span data-vela-for="iphone">iOS 26 or later</span>
      <span data-vela-for="ipad">iPadOS 26 or later</span>
      <span data-vela-for="none">macOS, iOS and iPadOS 26 or later</span>
      <span aria-hidden="true">·</span>
      <span>Free and open source</span>
    </p>
  </template>
</template>
