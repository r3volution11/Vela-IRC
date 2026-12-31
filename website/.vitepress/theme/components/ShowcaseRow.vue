<script setup lang="ts">
// One feature row on the home page: copy on one side, a screenshot (or a
// mosaic of theme screenshots) on the other.
//
//   <ShowcaseRow eyebrow="Themes" title="…" src="/screenshots/…" alt="…" link="/customize/themes">
//   Markdown body…
//   </ShowcaseRow>
//
// `device` (iphone or ipad) frames an iPhone or iPad screenshot, as
// <Screenshot device="…"> does.
//
// `ipad` and `iphone` (each with its `-light` and `alt-`) are those
// devices' own pictures, from screenshots/ios/, framed. A visitor on an
// iPad or an iPhone sees theirs, and everyone else `src`: one picture per
// visitor, never labeled, picked by CSS from <html data-device> as the
// downloads are (`data-vela-for`, vela.css), so nothing changes after the
// page loads. The hidden ones are lazy and not displayed, so they never
// download.
//
// `video` names a clip, as <DeviceVideo name="…"> does
// (`/videos/mac-<name>.mp4`, `ipad-<name>.mp4`, each with its poster), played
// in place of the picture on each device that has one, by VideoClip.vue: so
// it loads only near the screen, and with Reduce Motion it shows its poster
// until Play is pressed. `alt`, `alt-ipad` and `alt-iphone` then describe the
// clip on those devices; a device without a clip shows its picture.
//
// Pictures open large (Lightbox.vue), and a theme in the mosaic opens with
// the others a step away. Clips don't: they play in place.
import { computed, shallowRef } from 'vue'
import { withBase } from 'vitepress'
import VideoClip from './VideoClip.vue'
import ZoomTrigger from './ZoomTrigger.vue'
import { statusBarShare } from '../statusBars'
import { LightboxDialog, type LightboxGallery } from '../lightbox'
import { imageSize } from '../imageSizes'
import { clipFiles, clipName, type Device } from '../deviceRules'
import themeNames from '../../../_generated/theme-names.json'

const props = defineProps<{
  eyebrow?: string
  title: string
  src?: string
  light?: string
  alt?: string
  /** Built-in theme ids, shown as a grid of small screenshots instead of `src`. */
  themes?: string
  reverse?: boolean
  /** An iPhone or iPad screenshot, shown in a simple drawn frame. */
  device?: 'iphone' | 'ipad'
  /** The iPad's own picture (and its light one), for visitors on an iPad. */
  ipad?: string
  ipadLight?: string
  altIpad?: string
  /** The iPhone's own picture (and its light one), for visitors on an iPhone. */
  iphone?: string
  iphoneLight?: string
  altIphone?: string
  /** A clip's name (`/videos/<device>-<name>.mp4`), played in place of the picture where there's one. */
  video?: string
  link?: string
  linkText?: string
}>()

type Clip = { src: string; poster?: string; width?: number; height?: number }
type Shot = { device: Device; src?: string; light?: string; alt?: string; frame?: 'iphone' | 'ipad'; for?: string; clip?: Clip }

/** The device's clip, when there's one in public/videos. */
function clipFor(device: Device): Clip | undefined {
  if (!props.video) return undefined
  const { src, poster } = clipFiles(props.video, device)
  if (!imageSize(src)) return undefined
  const size = imageSize(src) ?? imageSize(poster)
  return { src, poster: imageSize(poster) ? poster : undefined, width: size?.width, height: size?.height }
}
const clipButtonName = computed(() => `the ${clipName(props.video ?? '')} video`)

const shots = computed((): Shot[] => {
  const macClip = clipFor('mac')
  if (!props.src && !macClip) return []
  const mac: Shot = { device: 'mac', src: props.src, light: props.light, alt: props.alt, frame: props.device, clip: macClip }
  const own: Shot[] = []
  const ipadClip = clipFor('ipad')
  const iphoneClip = clipFor('iphone')
  if (props.ipad || ipadClip) own.push({ device: 'ipad', src: props.ipad, light: props.ipadLight, alt: props.altIpad ?? props.alt, frame: 'ipad', for: 'ipad', clip: ipadClip })
  if (props.iphone || iphoneClip) own.push({ device: 'iphone', src: props.iphone, light: props.iphoneLight, alt: props.altIphone ?? props.alt, frame: 'iphone', for: 'iphone', clip: iphoneClip })
  if (own.length === 0) return [mac]
  // The Mac's picture: for Macs, visitors whose device isn't known, and a device without its own.
  const without = (['ipad', 'iphone'] as const).filter((device) => !own.some((shot) => shot.device === device))
  return [{ ...mac, for: ['mac', 'none', ...without].join(' ') }, ...own]
})

const mosaic = computed(() =>
  (props.themes ?? '')
    .split(',')
    .map((id) => id.trim())
    .filter(Boolean)
    .map((id) => ({ id, src: `/screenshots/theme-${id}.webp` })),
)
const themeName = (id: string) => (themeNames as Record<string, string>)[id] ?? id

// ── Large (Lightbox.vue) ───────────────────────────────────────────────

const lightbox = shallowRef<LightboxGallery | null>(null)
const lightboxTitle = computed(() => props.eyebrow ?? props.title)

function openShot(shot: Shot, opener: HTMLElement) {
  const src = shot.src!
  const size = imageSize(src)
  lightbox.value = {
    title: lightboxTitle.value,
    groups: [],
    get: () => ({}),
    set: () => {},
    picture: () => ({ src, light: shot.light, alt: shot.alt ?? '', width: size?.width ?? 1600, height: size?.height ?? 1000 }),
    opener,
  }
}

const mosaicPick = shallowRef('')
function openMosaic(id: string, opener: HTMLElement) {
  mosaicPick.value = id
  lightbox.value = {
    title: lightboxTitle.value,
    groups: [{ id: 'theme', title: 'Theme', options: mosaic.value.map((item) => ({ id: item.id, label: themeName(item.id) })) }],
    get: () => ({ theme: mosaicPick.value }),
    set: (_, option) => (mosaicPick.value = option),
    picture: (v) => {
      const src = `/screenshots/theme-${v.theme}.webp`
      const size = imageSize(src)
      return { src, alt: `Vela in the ${themeName(v.theme)} theme`, width: size?.width ?? 1200, height: size?.height ?? 750 }
    },
    opener,
  }
}
</script>

<template>
  <section class="showcase-row" :class="{ 'showcase-row--reverse': reverse }">
    <div class="showcase-row__copy">
      <p v-if="eyebrow" class="showcase-row__eyebrow">{{ eyebrow }}</p>
      <h2 class="showcase-row__title">{{ title }}</h2>
      <div class="showcase-row__body"><slot /></div>
      <a v-if="link" class="showcase-row__link" :href="withBase(link)">{{ linkText || 'Learn more' }} <span aria-hidden="true">→</span></a>
    </div>
    <div class="showcase-row__media">
      <div v-if="mosaic.length" class="theme-mosaic">
        <figure v-for="item in mosaic" :key="item.id" class="theme-mosaic__item">
          <img
            :src="withBase(item.src)"
            :alt="`Vela in the ${themeName(item.id)} theme`"
            :width="imageSize(item.src)?.width"
            :height="imageSize(item.src)?.height"
            loading="lazy"
            decoding="async"
          />
          <figcaption>{{ themeName(item.id) }}</figcaption>
          <ZoomTrigger :label="`${themeName(item.id)} Theme`" @open="(opener) => openMosaic(item.id, opener)" />
        </figure>
      </div>
      <template v-else>
        <figure
          v-for="shot in shots"
          :key="shot.device"
          class="vela-shot vela-shot--showcase"
          :class="[shot.frame && ['vela-shot--device', `vela-shot--${shot.frame}`], { 'device-video': shot.clip }]"
          :data-vela-for="shot.for"
        >
          <div v-if="shot.clip" class="device-video__frame">
            <VideoClip
              :src="shot.clip.src"
              :poster="shot.clip.poster"
              :width="shot.clip.width"
              :height="shot.clip.height"
              :alt="shot.alt ?? ''"
              :name="clipButtonName"
            />
          </div>
          <img
            v-else-if="shot.src"
            :src="withBase(shot.src)"
            :alt="shot.alt"
            :width="imageSize(shot.src)?.width"
            :height="imageSize(shot.src)?.height"
            loading="lazy"
            decoding="async"
            :class="{ 'dark-only': shot.light }"
          />
          <img
            v-if="!shot.clip && shot.light"
            :src="withBase(shot.light)"
            :alt="shot.alt"
            :width="imageSize(shot.light)?.width"
            :height="imageSize(shot.light)?.height"
            loading="lazy"
            decoding="async"
            class="light-only"
          />
          <ZoomTrigger
            v-if="!shot.clip && shot.src"
            :label="lightboxTitle"
            :status-bar="shot.frame && statusBarShare(shot.frame, imageSize(shot.src))"
            @open="(opener) => openShot(shot, opener)"
          />
        </figure>
      </template>
    </div>
    <LightboxDialog v-if="lightbox" :gallery="lightbox" @close="lightbox = null" />
  </section>
</template>
