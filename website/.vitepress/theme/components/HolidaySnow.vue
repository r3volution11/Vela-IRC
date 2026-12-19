<script setup lang="ts">
// Snow on the home page's hero in December (holidays.ts), behind the hero's
// text and the devices under it. Nothing is drawn or loaded on other dates:
// the canvas and the code that draws it (snow.ts) come only when it's on.
import { nextTick, onBeforeUnmount, onMounted, ref } from 'vue'
import { holidayVisit } from '../holidayState'

const on = ref(false)
const canvas = ref<HTMLCanvasElement>()
let stop: (() => void) | undefined
let gone = false

onMounted(async () => {
  const { holiday, look, reduced, flow } = holidayVisit()
  if (holiday !== 'snow') return
  if (reduced === 'off' && matchMedia('(prefers-reduced-motion: reduce)').matches) return
  on.value = true
  const [{ startSnow }] = await Promise.all([import('../snow'), nextTick()])
  if (gone || !canvas.value) return
  stop = startSnow(canvas.value, { style: look === 'a' ? 'flurry' : 'depth', whenReduced: reduced, flow })
})

onBeforeUnmount(() => {
  gone = true
  stop?.()
})
</script>

<template>
  <canvas v-if="on" ref="canvas" class="holiday-snow" aria-hidden="true" />
</template>
