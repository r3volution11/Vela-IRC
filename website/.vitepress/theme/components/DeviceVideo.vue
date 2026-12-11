<script setup lang="ts">
// A short silent clip of the app, in each device's version:
//
//   <DeviceVideo name="quick-connect" alt="…" caption="…" />
//   <DeviceVideo name="themes" devices="mac" alt="…" />
//
// `name` finds the clips, `/videos/mac-<name>.mp4`, `iphone-<name>.mp4`
// and `ipad-<name>.mp4`, each with its poster, the same name in `.webp`.
// Every device the page covers (and `devices`, when the clip is for some
// only) gets its own; one that isn't made yet is left out, and docs:check
// lists it. `alt-iphone`, `alt-ipad`, `caption-iphone` and `caption-ipad`
// describe a device's clip when the shared words don't fit, and `label`
// names it on its Play/Pause button (by default from `name`: "Quick
// Connect").
//
// As with <Screenshot>, every clip is in the page and CSS shows the
// device's (<html data-showing>); with no device known, every one shows,
// labeled. Only a clip on screen loads (VideoClip.vue).
import { computed } from 'vue'
import { useData } from 'vitepress'
import VideoClip from './VideoClip.vue'
import { imageSize } from '../imageSizes'
import { clipName, DEVICES, deviceLabel, devicePhrase, pageCoverage, parseDevices, videoVariants, type Device } from '../deviceRules'

const props = defineProps<{
  name: string
  alt: string
  caption?: string
  devices?: string
  label?: string
  altIphone?: string
  altIpad?: string
  captionIphone?: string
  captionIpad?: string
}>()

const { frontmatter, page } = useData()

const covered = computed<readonly Device[]>(() => {
  try {
    return pageCoverage(frontmatter.value).devices
  } catch {
    return DEVICES
  }
})
const only = computed(() => (props.devices ? parseDevices(props.devices, `${page.value.relativePath}: <DeviceVideo name="${props.name}" devices="${props.devices}">`) : undefined))
const clips = computed(() => videoVariants({ name: props.name, covered: covered.value, only: only.value, has: (path) => !!imageSize(path) }))
const several = computed(() => clips.value.variants.length > 1)

const scoped = (device: Device) => covered.value.includes(device) && covered.value.some((other) => other !== device)
const foreign = (device: Device) => !covered.value.includes(device)
const altFor = (device: Device) => (device === 'iphone' ? props.altIphone : device === 'ipad' ? props.altIpad : undefined) ?? props.alt
const captionFor = (device: Device) => (device === 'iphone' ? props.captionIphone : device === 'ipad' ? props.captionIpad : undefined) ?? props.caption
const buttonName = (device: Device) => `the ${props.label ?? clipName(props.name)} video${several.value ? ` on ${devicePhrase([device])}` : ''}`
const size = (src: string, poster?: string) => imageSize(src) ?? (poster ? imageSize(poster) : undefined)
</script>

<template>
  <div class="vela-shots device-videos" :class="{ 'vela-shots--several': several }" :data-video="name" :data-missing-media="clips.missing.join(' ') || undefined">
    <figure
      v-for="clip in clips.variants"
      :key="clip.device"
      class="vela-shot device-video"
      :class="[clip.device !== 'mac' && ['vela-shot--device', `vela-shot--${clip.device}`], { 'device-only': scoped(clip.device) }]"
      :data-devices="scoped(clip.device) ? clip.device : undefined"
    >
      <p v-if="several || scoped(clip.device) || foreign(clip.device)" class="device-label vela-shot__label" :class="{ 'vela-shot__label--always': foreign(clip.device) }">
        {{ deviceLabel([clip.device]) }}
      </p>
      <div class="device-video__frame">
        <VideoClip
          :src="clip.src"
          :poster="clip.poster"
          :width="size(clip.src, clip.poster)?.width"
          :height="size(clip.src, clip.poster)?.height"
          :alt="altFor(clip.device)"
          :name="buttonName(clip.device)"
        />
      </div>
      <figcaption v-if="captionFor(clip.device)">{{ captionFor(clip.device) }}</figcaption>
    </figure>
  </div>
</template>
