<script setup lang="ts">
// One silent, looping clip for <DeviceVideo>, kind to slow connections,
// batteries and Reduce Motion:
//
// - Nothing loads until the clip is near the screen and shown: the poster
//   is a lazy <img>, and the video has no address until then. A clip for
//   another device is hidden by CSS, so it never comes near the screen and
//   never loads.
// - It plays while it's on screen, and pauses when it isn't, unless
//   prefers-reduced-motion asks for less motion: then it shows the poster
//   until Play is pressed.
// - A Play/Pause button is always there, for the keyboard and VoiceOver
//   too, named for the clip ("Pause the Quick Connect video").
//
// The poster's alt text describes the clip; the video itself is hidden
// from VoiceOver, as it shows the same thing.
import { onBeforeUnmount, onMounted, ref } from 'vue'
import { withBase } from 'vitepress'

const props = defineProps<{
  src: string
  poster?: string
  width?: number
  height?: number
  alt: string
  /** "the Quick Connect video", for the button. */
  name: string
}>()

const frame = ref<HTMLElement>()
const video = ref<HTMLVideoElement>()
const playing = ref(false)
const started = ref(false)

let loaded = false
let visible = false
let userPaused = false
let nearObserver: IntersectionObserver | undefined
let viewObserver: IntersectionObserver | undefined

const reduceMotion = () => matchMedia('(prefers-reduced-motion: reduce)').matches

function load(preload: 'auto' | 'metadata' = 'auto') {
  const element = video.value
  if (!element || loaded) return
  loaded = true
  element.muted = true
  element.preload = preload
  element.src = withBase(props.src)
}

function play() {
  const element = video.value
  if (!element) return
  load()
  element.muted = true
  element.play().catch(() => {
    // Autoplay refused (Low Power Mode, a data saver): Play still works.
  })
}

function update() {
  const element = video.value
  if (!element) return
  if (visible && !userPaused && !reduceMotion()) play()
  else if (!visible && !element.paused) element.pause()
}

function toggle() {
  const element = video.value
  if (!element) return
  if (playing.value) {
    userPaused = true
    element.pause()
  } else {
    userPaused = false
    play()
  }
}

onMounted(() => {
  const element = video.value
  if (!element || !frame.value) return
  element.addEventListener('playing', () => {
    playing.value = true
    started.value = true
  })
  element.addEventListener('pause', () => (playing.value = false))
  element.addEventListener('ended', () => (playing.value = false))
  if (!('IntersectionObserver' in window)) return
  // Near the screen: fetch it, so it's ready to play (or, without a poster, its first frame).
  nearObserver = new IntersectionObserver(
    ([entry]) => {
      if (!entry.isIntersecting) return
      if (!reduceMotion()) load()
      else if (!props.poster) load('metadata')
    },
    { rootMargin: '400px 0px' },
  )
  // On the screen (a quarter of it at least): play; off it, pause.
  viewObserver = new IntersectionObserver(
    ([entry]) => {
      visible = entry.isIntersecting && entry.intersectionRatio >= 0.25
      update()
    },
    { threshold: [0, 0.25, 0.5] },
  )
  nearObserver.observe(frame.value)
  viewObserver.observe(frame.value)
})

onBeforeUnmount(() => {
  nearObserver?.disconnect()
  viewObserver?.disconnect()
  video.value?.pause()
})
</script>

<template>
  <div ref="frame" class="device-video__screen" :class="{ 'device-video__screen--started': started }" :style="width && height ? { aspectRatio: `${width} / ${height}` } : undefined">
    <img
      v-if="poster"
      class="device-video__poster"
      :src="withBase(poster)"
      :alt="alt"
      :width="width"
      :height="height"
      loading="lazy"
      decoding="async"
    />
    <span v-else class="device-video__poster" role="img" :aria-label="alt" />
    <video
      ref="video"
      class="device-video__video"
      muted
      loop
      playsinline
      preload="none"
      disablepictureinpicture
      disableremoteplayback
      :width="width"
      :height="height"
      aria-hidden="true"
      tabindex="-1"
    />
    <button type="button" class="device-video__toggle" :aria-label="`${playing ? 'Pause' : 'Play'} ${name}`" @click="toggle">
      <svg v-if="playing" viewBox="0 0 16 16" width="12" height="12" aria-hidden="true"><path fill="currentColor" d="M4 2.5h3v11H4zM9 2.5h3v11H9z" /></svg>
      <svg v-else viewBox="0 0 16 16" width="12" height="12" aria-hidden="true"><path fill="currentColor" d="M4.5 2.2v11.6L13.6 8z" /></svg>
      <span aria-hidden="true">{{ playing ? 'Pause' : 'Play' }}</span>
    </button>
  </div>
</template>
