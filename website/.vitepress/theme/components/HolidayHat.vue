<script setup lang="ts">
// A Santa hat on the Vela icon in the nav bar, in December (holidays.ts). Its
// drawing (santaHat.ts) loads only then: one layer goes under the icon and
// one over it, so the tip can flop back behind the icon (vela.css, Holidays).
import { onMounted, ref } from 'vue'
import { holidayVisit } from '../holidayState'

const hat = ref('')

onMounted(async () => {
  const { holiday, hat: flop } = holidayVisit()
  if (holiday !== 'snow') return
  const { back, front } = (await import('../santaHat')).santaHat(flop)
  hat.value = back + front
})
</script>

<template>
  <span v-if="hat" class="holiday-hat" aria-hidden="true" v-html="hat" />
</template>
