<script setup lang="ts">
// A screenshot of the app, with rounded corners and a soft shadow, in each
// device's version.
//
//   <Screenshot src="/screenshots/settings-dock.webp" alt="…" caption="…" />
//   <Screenshot src="/screenshots/home-night.webp" light="/screenshots/home-day.webp" alt="…" />
//   <Screenshot src="/screenshots/theme-editor.webp" devices="mac" alt="…" />
//   <Screenshot src="/screenshots/ios/iphone-conversation.webp" device="iphone" alt="…" />
//
// `src` names the Mac's picture; its iPhone and iPad versions are found by
// name, `/screenshots/ios/iphone-<name>.webp` and `ipad-<name>.webp` (with
// `light`, the same for the light one), and shown, framed, to visitors on
// those devices (deviceRules.ts). `alt-iphone`, `alt-ipad`,
// `caption-iphone` and `caption-ipad` describe them when the Mac's words
// don't fit. `devices` marks a screen only some devices have; the page's
// own `devices:` frontmatter limits it too. A device whose picture isn't
// made yet gets the Mac's, labeled "On the Mac", and docs:check lists it.
//
// Every version is in the page, and CSS shows the device's (<html
// data-showing>): nothing depends on the device in rendering, so nothing
// changes after the page loads. Hidden ones are lazy and not displayed, so
// they never download. With no device known, every version shows, labeled.
//
// `device` (iphone or ipad) with a picture already in screenshots/ios/
// shows just that picture, framed, as before. `light` is shown instead of
// `src` while the site is in light mode. Width and height come from
// scripts/generate.mjs, so the page doesn't jump while images load.
//
// A picture the page shows smaller than a window could (lightbox.ts,
// opensLarge) opens large, in the lightbox, which steps through the page's
// pictures from it. The lightbox and its list of large copies load the
// first time one opens.
import { computed, onMounted, ref, shallowRef } from 'vue'
import { useData, withBase } from 'vitepress'
import { imageSize } from '../imageSizes'
import { DEVICES, deviceLabel, isTouchShot, pageCoverage, parseDevices, screenshotVariants, type Device, type ShotVariant } from '../deviceRules'
import ZoomTrigger from './ZoomTrigger.vue'
import { LightboxDialog, docsGallery, headingFor, opensLarge, type LightboxGallery, type ShotKind } from '../lightbox'
import { statusBarShare } from '../statusBars'

const props = defineProps<{
  src: string
  light?: string
  alt: string
  caption?: string
  eager?: boolean
  device?: 'iphone' | 'ipad'
  devices?: string
  altIphone?: string
  altIpad?: string
  captionIphone?: string
  captionIpad?: string
  /** Artwork, not a screen (the app icons): the same picture on every device, never labeled or flagged. */
  shared?: boolean
}>()

const { frontmatter, page } = useData()

const covered = computed<readonly Device[]>(() => {
  try {
    return pageCoverage(frontmatter.value).devices
  } catch {
    return DEVICES
  }
})
// A misspelled device fails the build, as in a device block.
const only = computed(() => (props.devices ? parseDevices(props.devices, `${page.value.relativePath}: <Screenshot src="${props.src}" devices="${props.devices}">`) : undefined))

const shots = computed((): { variants: ShotVariant[]; missing: string[] } => {
  if (props.shared) {
    return { variants: [{ device: 'mac', src: props.src, light: props.light, devices: [...DEVICES], fallbackFor: [] }], missing: [] }
  }
  if (props.device || isTouchShot(props.src)) {
    const device: Device = props.device ?? (/\/ipad-[^/]*$/.test(props.src) ? 'ipad' : /\/iphone-[^/]*$/.test(props.src) ? 'iphone' : 'mac')
    return { variants: [{ device, src: props.src, light: props.light, devices: only.value ?? [...DEVICES], fallbackFor: [] }], missing: [] }
  }
  return screenshotVariants({ src: props.src, light: props.light, covered: covered.value, only: only.value, has: (path) => !!imageSize(path) })
})
const several = computed(() => shots.value.variants.length > 1)

/** Shown for some of the page's devices only: hidden by CSS on the others. */
const scoped = (shot: ShotVariant) =>
  shot.devices.some((device) => covered.value.includes(device)) && !covered.value.every((device) => shot.devices.includes(device))
/** A picture for none of the page's devices (a Mac-only screen on a page about iPhone and iPad): always labeled. */
const foreign = (shot: ShotVariant) => !shot.devices.some((device) => covered.value.includes(device))
const labeled = (shot: ShotVariant) => several.value || scoped(shot) || foreign(shot) || shot.fallbackFor.length > 0

const altFor = (shot: ShotVariant) => (shot.device === 'iphone' ? props.altIphone : shot.device === 'ipad' ? props.altIpad : undefined) ?? props.alt
const captionFor = (shot: ShotVariant) => (shot.device === 'iphone' ? props.captionIphone : shot.device === 'ipad' ? props.captionIpad : undefined) ?? props.caption
// A picture that can be hidden is always lazy: an eager one would download while hidden.
const loading = (shot: ShotVariant) => (props.eager && !several.value && !scoped(shot) ? 'eager' : 'lazy')
/** The drawn iPhone or iPad frame: for those devices' own pictures (a picture already in screenshots/ios/ only with `device`). */
const frame = (shot: ShotVariant) => (props.device || isTouchShot(props.src) ? props.device : shot.device === 'mac' ? undefined : shot.device)

// ── Large (Lightbox.vue) ───────────────────────────────────────────────

const kind = (shot: ShotVariant): ShotKind => (props.shared ? 'artwork' : (frame(shot) ?? 'mac'))
const zooms = (shot: ShotVariant) => opensLarge(kind(shot), imageSize(shot.src))

// The button's name is the lightbox's: the section the picture is in.
const root = ref<HTMLElement>()
const name = ref('')
onMounted(() => {
  if (root.value && shots.value.variants.some(zooms)) name.value = headingFor(root.value)
})

const lightbox = shallowRef<LightboxGallery | null>(null)
let opening = false
async function open(opener: HTMLElement) {
  if (opening) return
  opening = true
  try {
    lightbox.value = await docsGallery(opener)
  } finally {
    opening = false
  }
}
</script>

<template>
  <div ref="root" class="vela-shots" :class="{ 'vela-shots--several': several }" :data-missing-media="shots.missing.join(' ') || undefined">
    <figure
      v-for="shot in shots.variants"
      :key="shot.device"
      class="vela-shot"
      :class="[
        frame(shot) && ['vela-shot--device', `vela-shot--${frame(shot)}`],
        { 'device-only': scoped(shot) },
      ]"
      :data-devices="scoped(shot) ? shot.devices.join(' ') : undefined"
      :data-fallback="shot.fallbackFor.join(' ') || undefined"
    >
      <p v-if="labeled(shot)" class="device-label vela-shot__label" :class="{ 'vela-shot__label--always': foreign(shot) }">
        {{ deviceLabel([shot.device]) }}
      </p>
      <div
        class="vela-shot__picture"
        :data-zoom-src="zooms(shot) ? shot.src : undefined"
        :data-zoom-light="zooms(shot) ? shot.light : undefined"
        :data-zoom-kind="zooms(shot) ? kind(shot) : undefined"
      >
        <img
          :src="withBase(shot.src)"
          :alt="altFor(shot)"
          :width="imageSize(shot.src)?.width"
          :height="imageSize(shot.src)?.height"
          :loading="loading(shot)"
          decoding="async"
          :class="{ 'dark-only': shot.light }"
        />
        <img
          v-if="shot.light"
          :src="withBase(shot.light)"
          :alt="altFor(shot)"
          :width="imageSize(shot.light)?.width"
          :height="imageSize(shot.light)?.height"
          :loading="loading(shot)"
          decoding="async"
          class="light-only"
        />
        <ZoomTrigger v-if="zooms(shot)" :label="name" :status-bar="statusBarShare(kind(shot), imageSize(shot.src))" @open="open" />
      </div>
      <figcaption v-if="captionFor(shot)">{{ captionFor(shot) }}</figcaption>
    </figure>
    <LightboxDialog v-if="lightbox" :gallery="lightbox" @close="lightbox = null" />
  </div>
</template>
