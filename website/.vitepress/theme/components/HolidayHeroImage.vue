<script setup lang="ts">
// The home page's large icon, as VitePress draws it in the hero, wearing a
// Santa hat in December (holidays.ts). The hat's drawing (santaHat.ts), with
// all its detail, loads only then, in two layers: the tip and pompom behind
// the icon and the crown and brim in front of it, both over the hero's glow
// (vela.css, Holidays).
import { onMounted, ref } from 'vue'
import { useData } from 'vitepress'
import { VPImage } from 'vitepress/theme-without-fonts'
import { holidayVisit } from '../holidayState'

const { frontmatter } = useData()
const hat = ref<{ back: string; front: string }>()
// How far up the icon the hat sits, in the icon's 128 points: high enough
// that the V and the icon's own star show below the brim.
const HERO_LIFT = 18

onMounted(async () => {
  if (holidayVisit().holiday !== 'snow') return
  hat.value = (await import('../santaHat')).santaHat({ detail: true, id: 'vela-hero-hat', lift: HERO_LIFT, starSize: 10 })
})
</script>

<template>
  <span v-if="hat" class="holiday-hero-hat" aria-hidden="true" v-html="hat.back" />
  <VPImage v-if="frontmatter.hero?.image" class="image-src" :image="frontmatter.hero.image" />
  <span v-if="hat" class="holiday-hero-hat" aria-hidden="true" v-html="hat.front" />
</template>
