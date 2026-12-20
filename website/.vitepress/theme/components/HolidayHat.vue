<script setup lang="ts">
// A Santa hat on the Vela icon in the nav bar, in December (holidays.ts). Its
// drawing (santaHat.ts) loads only then: one layer goes under the icon and
// one over it, so the tip can flop back behind the icon (vela.css, Holidays).
// The home page's large icon wears its own (HolidayHeroImage.vue), so this one
// stays off there.
import { onMounted, ref } from 'vue'
import { useData } from 'vitepress'
import { holidayVisit } from '../holidayState'

const { frontmatter } = useData()

const hat = ref('')

onMounted(async () => {
  if (holidayVisit().holiday !== 'snow') return
  const { back, front } = (await import('../santaHat')).santaHat()
  hat.value = back + front
})
</script>

<template>
  <span v-if="hat && frontmatter.layout !== 'home'" class="holiday-hat" aria-hidden="true" v-html="hat" />
</template>
