// The lightbox (components/Lightbox.vue) for the home page's pictures and
// the documentation's (<Screenshot>): what a picture that opens large
// shows, and the large copies it shows.
//
// A gallery is one picture and the options it can step through: the layout
// explorer's layout, style, density and theme, a Make It Yours card's
// options, the theme mosaic's themes. `get` and `set` are the page's own
// picks, so the page shows what the lightbox showed last. A plain picture
// is a gallery with no groups. A documentation page's pictures are a
// sequence (`docsGallery`): one group, counted rather than listed, each
// picture with a name and a caption of its own.
//
// scripts/screenshots.sh and screenshots-ios.sh keep a large copy of each
// picture that opens large in public/screenshots/large/, listed by
// scripts/generate.mjs in _generated/large-images.json. That list is a
// chunk of its own, loaded when a lightbox first opens; a picture with no
// large copy yet shows at its normal size.
import { defineAsyncComponent, ref } from 'vue'
import { imageSize } from './imageSizes'

export type LightboxOption = { id: string; label: string; colors?: string[] }
/** `sequence`: the gallery's pictures in order, counted ("3 of 7") rather than shown as options. */
export type LightboxGroup = { id: string; title: string; options: LightboxOption[]; sequence?: boolean }
/**
 * `width` and `height` are the picture's own size in CSS pixels: the
 * window's, in points, for a Mac screenshot. They give its shape, and the
 * lightbox shows it at most half as big again, so it never goes soft.
 * `title` names the dialog for this picture (the gallery's title
 * otherwise), and `caption` is the text under it (its `alt` otherwise).
 */
export type LightboxPicture = {
  src: string
  light?: string
  alt: string
  lightAlt?: string
  width: number
  height: number
  title?: string
  caption?: string
}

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

/** The lightbox itself, loaded the first time one opens. */
const loadDialog = () => import('./components/Lightbox.vue')
export const LightboxDialog = defineAsyncComponent(loadDialog)

// ── The documentation's pictures (<Screenshot>) ────────────────────────

export type ShotKind = 'mac' | 'iphone' | 'ipad' | 'artwork'

/**
 * Whether a documentation picture opens large: when a 1440 × 900 window
 * shows it clearly bigger than the page does. The page shows a Mac picture
 * across its column (about 688 points), an iPhone's 300 points wide and an
 * iPad's 560, so every iPhone and iPad picture does, and a Mac picture at
 * least 1.15 times as wide as it's tall: a window. A Settings pane or a
 * sheet taller than that is already shown across the column at about its
 * own size, and a window's height can't show it bigger. Artwork (the app
 * icons) never does. screenshots.sh makes large copies by the same rule.
 */
export function opensLarge(kind: ShotKind, size?: { width: number; height: number }): boolean {
  if (kind === 'artwork') return false
  if (kind !== 'mac') return true
  return !!size && size.width >= size.height * 1.15
}

/** The heading a picture comes under, for its name: the section's, or the page's. */
export function headingFor(figure: Element): string {
  const headings = [...document.querySelectorAll('.vp-doc h1, .vp-doc h2, .vp-doc h3')]
  const before = headings.filter((heading) => heading.compareDocumentPosition(figure) & Node.DOCUMENT_POSITION_FOLLOWING)
  const heading = before.at(-1)
  if (!heading) return document.title.split('|')[0].trim()
  const copy = heading.cloneNode(true) as Element
  copy.querySelectorAll('.header-anchor, .VPBadge, .visually-hidden').forEach((node) => node.remove())
  return (copy.textContent ?? '').replace(/[\u200b\s]+/g, ' ').trim()
}

/**
 * The page's pictures that open large, in order, as the visitor sees them
 * (their device's, in the page's mode), starting at `opener`'s. Each
 * <Screenshot> picture marks its box with data-zoom-src, -light and
 * -kind; the large list is loaded first, with the lightbox, so each
 * picture's size is the largest copy's from the start.
 */
export async function docsGallery(opener: HTMLElement): Promise<LightboxGallery> {
  const [list] = await Promise.all([largeImages(), loadDialog()])
  const boxes = [...document.querySelectorAll<HTMLElement>('[data-zoom-src]')].filter((box) => box.getClientRects().length > 0)
  const pictures = boxes.map((box): LightboxPicture => {
    const figure = box.closest('figure') ?? box
    const src = box.dataset.zoomSrc!
    // In points: an iPhone's pictures are at 3x, a Mac's and an iPad's at 2x.
    const scale = box.dataset.zoomKind === 'iphone' ? 3 : 2
    const size = largeFor(list, src) ?? imageSize(src) ?? { width: 2400, height: 1560 }
    return {
      src,
      light: box.dataset.zoomLight || undefined,
      alt: box.querySelector('img')?.alt ?? '',
      width: size.width / scale,
      height: size.height / scale,
      title: headingFor(figure),
      caption: figure.querySelector('figcaption')?.textContent?.trim() || undefined,
    }
  })
  const start = Math.max(0, boxes.findIndex((box) => box.contains(opener)))
  const shown = ref(String(start))
  return {
    title: pictures[start]?.title ?? document.title,
    groups:
      pictures.length > 1
        ? [{ id: 'picture', title: 'Picture', sequence: true, options: pictures.map((picture, index) => ({ id: String(index), label: picture.title ?? '' })) }]
        : [],
    get: () => ({ picture: shown.value }),
    set: (_, option) => (shown.value = option),
    picture: (values) => pictures[Number(values.picture ?? start)] ?? pictures[start],
    opener,
  }
}
