<script setup lang="ts">
// A screenshot that changes without flashing: a new picture is loaded and
// decoded first, then faded in over the old one. With `light`, the site's
// light mode shows that picture instead of `src` (CSS picks, so the page
// is right before any script runs). Its default slot goes over the
// pictures, for a button that opens them large (ZoomTrigger.vue).
//
//   <FadeImage :src="…" :light="…" alt="…" :width="1600" :height="1040" />
import { ref, watch } from 'vue'
import { withBase } from 'vitepress'

const props = defineProps<{
  src: string
  light?: string
  alt: string
  lightAlt?: string
  width: number
  height: number
}>()

type Shown = { src: string; light?: string; alt: string; lightAlt?: string }
const shown = ref<Shown>({ ...props })
const loading = ref(false)
let request = 0

/** The picture a visitor sees: `light` in light mode, when there is one. */
function visible(src: string, light?: string): string {
  return light && !document.documentElement.classList.contains('dark') ? light : src
}

watch(
  () => ({ src: props.src, light: props.light, alt: props.alt, lightAlt: props.lightAlt }),
  async (next) => {
    const mine = ++request
    const src = visible(next.src, next.light)
    if (src !== visible(shown.value.src, shown.value.light)) {
      // Only a slow load shows the loading bar.
      const timer = setTimeout(() => mine === request && (loading.value = true), 150)
      const image = new Image()
      image.src = withBase(src)
      await image.decode().catch(() => {}) // a missing picture still swaps, to its alt text
      clearTimeout(timer)
      if (mine !== request) return
    }
    loading.value = false
    shown.value = next
  },
)
</script>

<template>
  <div class="fade-image" :class="{ 'fade-image--loading': loading }" :style="{ aspectRatio: `${width} / ${height}` }">
    <Transition name="fade-image">
      <div :key="`${shown.src} ${shown.light}`" class="fade-image__layer">
        <img
          :src="withBase(shown.src)"
          :alt="shown.alt"
          :width="width"
          :height="height"
          :class="{ 'dark-only': shown.light }"
          loading="lazy"
          decoding="async"
        />
        <img
          v-if="shown.light"
          :src="withBase(shown.light)"
          :alt="shown.lightAlt ?? shown.alt"
          :width="width"
          :height="height"
          class="light-only"
          loading="lazy"
          decoding="async"
        />
      </div>
    </Transition>
    <slot />
  </div>
</template>
