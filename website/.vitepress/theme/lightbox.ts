// The home page's lightbox (components/Lightbox.vue): what a picture that
// opens large shows, and the large copies it shows.
//
// A gallery is one picture and the options it can step through: the layout
// explorer's layout, style, density and theme, a Make It Yours card's
// options, the theme mosaic's themes. `get` and `set` are the page's own
// picks, so the page shows what the lightbox showed last. A plain picture
// is a gallery with no groups.
//
// scripts/screenshots.sh keeps a large copy of each of the home page's
// shots in public/screenshots/large/, listed by scripts/generate.mjs in
// _generated/large-images.json. That list is a chunk of its own, loaded
// when a lightbox first opens; a picture with no large copy yet shows at
// its normal size.
import { defineAsyncComponent } from 'vue'

export type LightboxOption = { id: string; label: string; colors?: string[] }
export type LightboxGroup = { id: string; title: string; options: LightboxOption[] }
/**
 * `width` and `height` are the picture's own size in CSS pixels: the
 * window's, in points, for a Mac screenshot. They give its shape, and the
 * lightbox shows it at most half as big again, so it never goes soft.
 */
export type LightboxPicture = { src: string; light?: string; alt: string; lightAlt?: string; width: number; height: number }

export type LightboxGallery = {
  /** The dialog's title, as the page names the picture ("Tab Corners"). */
  title: string
  groups: LightboxGroup[]
  /** The option each group shows now. */
  get: () => Record<string, string>
  set: (group: string, option: string) => void
  /** The picture for a set of options, as the page would show it. */
  picture: (values: Record<string, string>) => LightboxPicture
  /** Where the focus goes back to when the lightbox closes. */
  opener?: HTMLElement | null
}

type Large = { src: string; width: number; height: number }
let large: Promise<Record<string, Large>> | undefined

/** The large copies, keyed by the normal picture's path; loaded once, on first use. */
export function largeImages(): Promise<Record<string, Large>> {
  large ??= import('../../_generated/large-images.json')
    .then((module) => module.default as Record<string, Large>)
    .catch(() => ({}))
  return large
}

/** The large copy of `src` ("/screenshots/x.webp"), when there's one. */
export function largeFor(list: Record<string, Large>, src: string): Large | undefined {
  return list[src.replace(/^\//, '')]
}

/** The picture a visitor sees: `light` in the site's light mode, when there is one. */
export function visibleSrc(src: string, light?: string): string {
  return light && !document.documentElement.classList.contains('dark') ? light : src
}

/** Which look the lightbox has: the scrim, or the panel with `?lightbox=panel` (for the review). */
export function lightboxLook(): 'scrim' | 'panel' {
  return new URLSearchParams(location.search).get('lightbox') === 'panel' ? 'panel' : 'scrim'
}

/** The lightbox itself, loaded the first time one opens. */
export const LightboxDialog = defineAsyncComponent(() => import('./components/Lightbox.vue'))
