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
import { computed } from 'vue'
import { withBase } from 'vitepress'
import { imageSize } from '../imageSizes'
import type { Device } from '../deviceRules'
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
  link?: string
  linkText?: string
}>()

type Shot = { device: Device; src: string; light?: string; alt?: string; frame?: 'iphone' | 'ipad'; for?: string }

const shots = computed((): Shot[] => {
  if (!props.src) return []
  const mac: Shot = { device: 'mac', src: props.src, light: props.light, alt: props.alt, frame: props.device }
  const own: Shot[] = []
  if (props.ipad) own.push({ device: 'ipad', src: props.ipad, light: props.ipadLight, alt: props.altIpad ?? props.alt, frame: 'ipad', for: 'ipad' })
  if (props.iphone) own.push({ device: 'iphone', src: props.iphone, light: props.iphoneLight, alt: props.altIphone ?? props.alt, frame: 'iphone', for: 'iphone' })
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
        </figure>
      </div>
      <template v-else>
        <figure
          v-for="shot in shots"
          :key="shot.device"
          class="vela-shot vela-shot--showcase"
          :class="shot.frame && ['vela-shot--device', `vela-shot--${shot.frame}`]"
          :data-vela-for="shot.for"
        >
          <img
            :src="withBase(shot.src)"
            :alt="shot.alt"
            :width="imageSize(shot.src)?.width"
            :height="imageSize(shot.src)?.height"
            loading="lazy"
            decoding="async"
            :class="{ 'dark-only': shot.light }"
          />
          <img
            v-if="shot.light"
            :src="withBase(shot.light)"
            :alt="shot.alt"
            :width="imageSize(shot.light)?.width"
            :height="imageSize(shot.light)?.height"
            loading="lazy"
            decoding="async"
            class="light-only"
          />
        </figure>
      </template>
    </div>
  </section>
</template>
