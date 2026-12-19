<script setup lang="ts">
// A Santa hat on the Vela icon in the nav bar, in December, with look C
// (holidays.ts). The hat's drawing (santaHat.ts) loads only then.
import { onMounted, ref } from 'vue'
import { holidayVisit } from '../holidayState'

const hat = ref('')

onMounted(async () => {
  const { holiday, look } = holidayVisit()
  if (holiday !== 'snow' || look !== 'c') return
  hat.value = (await import('../santaHat')).SANTA_HAT
})
</script>

<template>
  <span v-if="hat" class="holiday-hat" aria-hidden="true" v-html="hat" />
</template>
