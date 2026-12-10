<script setup lang="ts">
// A compact button at the end of the navigation bar (960 pixels and wider),
// for the visitor's device (devices.mts): Vela.dmg on a Mac, the App Store
// on an iPhone or iPad (an iPad on its side is that wide), and the Install
// page when the device isn't known, since a Windows or Android visitor, or
// a search engine, can't use either download as it is. All three are in
// the page; CSS shows one (`data-vela-for`, vela.css).
import { withBase } from 'vitepress'
import { APP_STORE_URL, DOWNLOAD_URL } from '../constants'
</script>

<template>
  <a class="nav-download" data-vela-for="mac" :href="DOWNLOAD_URL">Download</a>
  <a class="nav-download" data-vela-for="iphone ipad" :href="APP_STORE_URL">Get the App</a>
  <a class="nav-download" data-vela-for="none" :href="withBase('/guide/install')">Get Vela</a>
</template>
