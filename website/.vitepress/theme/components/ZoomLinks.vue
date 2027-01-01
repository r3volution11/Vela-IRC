<script setup lang="ts">
// Pictures written as links to their own file (`<a class="zoom-link"
// data-zoom-src>`, as generate.mjs writes the built-in themes'): a plain
// click or Return opens the lightbox instead, stepping through the page's
// pictures (lightbox.ts, docsGallery). A click with a modifier, or a page
// without JavaScript, still opens the file. In the layout once, so a page
// needs nothing more; the lightbox loads the first time one opens.
import { onBeforeUnmount, onMounted, shallowRef } from 'vue'
import { LightboxDialog, docsGallery, type LightboxGallery } from '../lightbox'

const lightbox = shallowRef<LightboxGallery | null>(null)
let opening = false

async function onClick(event: MouseEvent) {
  if (event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return
  const link = (event.target as Element | null)?.closest?.<HTMLAnchorElement>('a.zoom-link[data-zoom-src]')
  if (!link) return
  event.preventDefault()
  if (opening) return
  opening = true
  try {
    lightbox.value = await docsGallery(link)
  } finally {
    opening = false
  }
}

onMounted(() => document.addEventListener('click', onClick))
onBeforeUnmount(() => document.removeEventListener('click', onClick))
</script>

<template>
  <LightboxDialog v-if="lightbox" :gallery="lightbox" @close="lightbox = null" />
</template>
