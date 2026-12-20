<script setup lang="ts">
// The home page's large icon, as VitePress draws it in the hero, wearing a
// Santa hat in December (holidays.ts). The hat's drawing (santaHat.ts), with
// all its detail, loads only then, in two layers: the crown, tip and pompom
// behind the icon and the brim in front of it, both over the hero's glow
// (vela.css, Holidays).
import { onMounted, ref } from 'vue'
import { useData } from 'vitepress'
import { VPImage } from 'vitepress/theme-without-fonts'
import { holidayVisit } from '../holidayState'

const { frontmatter } = useData()
const hat = ref<{ back: string; front: string }>()
// The big hat sits high and slouches to the right, its brim resting on the
// icon's top-left corner and low over its right (santaHat.ts, SLOUCH, whose
// brim and crown are drawn for these): raised this many of the icon's 128
// points, so the V and the icon's own star show below the brim, tipped this
// many degrees, with its tip swung back out beside the icon. It has no star
// of its own: the icon's shows.
const HERO = { lift: 20, slouch: 12, tipSwing: 8, starSize: 0 }

onMounted(async () => {
  if (holidayVisit().holiday !== 'snow') return
  hat.value = (await import('../santaHat')).santaHat({ detail: true, id: 'vela-hero-hat', ...HERO })
})
</script>

<template>
  <span v-if="hat" class="holiday-hero-hat" aria-hidden="true" v-html="hat.back" />
  <VPImage v-if="frontmatter.hero?.image" class="image-src" :image="frontmatter.hero.image" />
  <span v-if="hat" class="holiday-hero-hat" aria-hidden="true" v-html="hat.front" />
</template>
