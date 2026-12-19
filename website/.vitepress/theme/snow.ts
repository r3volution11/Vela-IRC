// Snow on the home page's hero, in December only: HolidaySnow.vue loads this
// file then, and never otherwise. Flakes are drawn the way the app's welcome
// scene draws its stars: a round, bright core in a soft glow, here of varying
// size and depth. On a light page, where a white glow would vanish, each is a
// soft white disc set apart by a faint, wide shadow instead. Near flakes are
// out of focus, so larger and softer. Their colors and size are CSS custom
// properties per site theme (vela.css, Holidays).
//
// Light by design, for the slowest supported Macs:
// - one canvas behind the hero, drawn at most 30 times a second, with each
//   flake a small sprite drawn ahead of time (no gradients per frame);
// - about 50 to 90 flakes, fewer on smaller screens;
// - quieter behind the hero's text and buttons, so they stay easy to read;
// - it stops while the hero is off screen or the tab is hidden;
// - with Reduce Motion, one still frame.
//
// With `flow`, flakes at the devices' depth flow around the pictures under
// the hero, and a few rest on their top edges a moment before melting. The
// pictures' places are read with the rest of the layout, never per frame.

type Range = readonly [number, number]

/** A depth of flakes: nearer ones are larger, faster and sway more. */
type Layer = {
  /** Its share of the flakes. */
  share: number
  /** The core's radius, in CSS pixels, before the theme's --vela-snow-size. */
  radius: Range
  /** How fast it falls, in CSS pixels a second. */
  speed: Range
  /** How far it sways from side to side, in CSS pixels. */
  sway: Range
  alpha: Range
  /** Out of focus: larger and softer, with no crisp edge. */
  soft: boolean
  /** At the devices' depth: with `flow`, it goes around them. */
  flows?: boolean
}

/** Far, middle and near flakes, out of this many on a full-size hero. */
const COUNT = 88
const LAYERS: readonly Layer[] = [
  { share: 0.45, radius: [0.8, 1.3], speed: [10, 18], sway: [3, 8], alpha: [0.45, 0.75], soft: false },
  { share: 0.4, radius: [1.7, 3], speed: [22, 36], sway: [8, 16], alpha: [0.75, 1], soft: false, flows: true },
  { share: 0.15, radius: [4.5, 8], speed: [42, 60], sway: [14, 26], alpha: [0.6, 0.85], soft: true },
]

const FRAME_MS = 1000 / 30
/** The screen area the full count is for (a 1440-wide hero); smaller ones get fewer flakes, down to 40%. */
const FULL_AREA = 1440 * 1000
/**
 * A point flake's glow reaches this many core radii out, and a soft one's
 * edge this many. On a light page, every flake's shadow reaches GLOW.
 */
const GLOW = 3.2
const SOFT = 1.5
/** On a light page, how dark a flake's shadow is under its middle: point and soft (near) flakes. */
const SHADE = { point: 0.4, soft: 0.26 }
/** Behind the hero's text and buttons, flakes dim to this much (near ones more), and back over this many pixels. */
const CALM = { point: 0.7, soft: 0.3, edge: 36 }
/**
 * Flowing around the pictures: flakes this close to a side ease outward over
 * the last `approach` pixels above its top; the rest land on the top edge,
 * up to `resting` at once, for `rest` seconds, melting over the last `melt`.
 */
const FLOW = { approach: 110, side: 90, resting: 10, rest: [3, 7] as Range, melt: 1.2 }
/** The same snow on every visit, so pictures of it can be compared. */
const SEED = 20261225

type Flake = {
  x: number
  y: number
  /** Its core's radius, in CSS pixels, before the theme's size. */
  radius: number
  /** Its sprite's radius, in CSS pixels. */
  reach: number
  speed: number
  drift: number
  sway: number
  swayRate: number
  phase: number
  alpha: number
  soft: boolean
  flows: boolean
  /** Seconds left resting on an edge; 0 while falling. */
  rest: number
  /** The picture it's going around, and on which side (-1 left, 1 right). */
  around?: Box
  side: number
  sprite?: HTMLCanvasElement
}

type Box = { left: number; top: number; right: number; bottom: number }

type Colors = { core: number[]; edge: number[]; glow: number[]; shade?: number[]; opacity: number; size: number }

export function startSnow(canvas: HTMLCanvasElement, { flow = false }: { flow?: boolean } = {}): () => void {
  const ctx = canvas.getContext('2d')
  if (!ctx) return () => {}
  const random = mulberry32(SEED)
  const motion = matchMedia('(prefers-reduced-motion: reduce)')

  let width = 0
  let height = 0
  let fadeFrom = 0
  let calm: Box = { left: 0, top: 0, right: 0, bottom: 0 }
  let devices: Box[] = []
  let places = ''
  let resting = 0
  let scale = 1
  let flakes: Flake[] = []
  let colors = readColors(canvas)
  let sprites = new Map<string, HTMLCanvasElement>()
  let raf = 0
  let last = 0
  let time = 0
  let onScreen = false
  let shown = false

  // Where the canvas goes: from the hero's top down through the top of the
  // devices under it, fading out over the devices so no flake is cut off.
  function layout() {
    const hero = document.querySelector<HTMLElement>('.VPHero')
    const shot = document.querySelector<HTMLElement>('.home-hero-shot')
    if (!hero) return
    const heroBox = hero.getBoundingClientRect()
    const shotBox = shot?.getBoundingClientRect()
    const top = heroBox.top
    const shotTop = shotBox ? shotBox.top - top : heroBox.height
    const newWidth = Math.round(document.documentElement.clientWidth)
    const newHeight = Math.round(shotTop + (shotBox ? shotBox.height * 0.45 : 120))
    // Place it in the page, whatever it's positioned against.
    canvas.style.top = '0px'
    canvas.style.left = '0px'
    const origin = canvas.getBoundingClientRect()
    canvas.style.top = `${Math.round(top - origin.top)}px`
    canvas.style.left = `${Math.round(-origin.left)}px`
    fadeFrom = Math.max(0, shotTop - 40)
    // Where the hero's text and buttons are, so flakes stay quiet behind them.
    const text = hero.querySelector('.main')?.getBoundingClientRect()
    const placed = canvas.getBoundingClientRect()
    calm = text
      ? { left: text.left - placed.left, top: text.top - placed.top, right: text.right - placed.left, bottom: text.bottom - placed.top }
      : { left: 0, top: 0, right: 0, bottom: 0 }
    // The pictures under the hero that flakes flow around (only those showing).
    devices = flow
      ? [...document.querySelectorAll('.home-hero-shot__mac, .home-hero-shot__device')]
          .map((el) => el.getBoundingClientRect())
          .filter((box) => box.width > 0)
          .map((box) => ({ left: box.left - placed.left, top: box.top - placed.top, right: box.right - placed.left, bottom: box.bottom - placed.top }))
          .sort((a, b) => a.top - b.top)
      : []
    const placesNow = devices.map((d) => [d.left, d.top, d.right, d.bottom].map(Math.round).join()).join(';')
    if (placesNow !== places) {
      places = placesNow
      for (const flake of flakes) Object.assign(flake, { rest: 0, around: undefined })
      resting = 0
    }

    const newScale = Math.min(window.devicePixelRatio || 1, 2)
    if (newWidth === width && newHeight === height && newScale === scale) {
      if (!raf) draw()
      return
    }
    const oldWidth = width
    width = newWidth
    height = newHeight
    canvas.style.width = `${width}px`
    canvas.style.height = `${height}px`
    canvas.width = Math.round(width * newScale)
    canvas.height = Math.round(height * newScale)
    if (newScale !== scale) sprites = new Map()
    scale = newScale

    const count = Math.round(COUNT * clamp((width * height) / FULL_AREA, 0.4, 1))
    if (flakes.length !== count) {
      flakes = []
      for (const layer of LAYERS) {
        const n = Math.round(count * layer.share)
        for (let i = 0; i < n; i++) flakes.push(newFlake(layer))
      }
    } else if (oldWidth) {
      for (const flake of flakes) flake.x *= width / oldWidth
    }
    for (const flake of flakes) dress(flake)
    draw()
  }

  function newFlake(layer: Layer): Flake {
    const depth = random()
    const speed = lerp(layer.speed, depth)
    return {
      x: random() * width,
      y: random() * height,
      radius: lerp(layer.radius, depth),
      reach: 0,
      speed,
      drift: speed * 0.12,
      sway: lerp(layer.sway, random()),
      swayRate: (Math.PI * 2) / lerp([4, 9], random()),
      phase: random() * Math.PI * 2,
      alpha: lerp(layer.alpha, random()),
      soft: layer.soft,
      flows: !!layer.flows,
      rest: 0,
      side: 0,
    }
  }

  // A flake's size and look in the site's theme.
  function dress(flake: Flake) {
    flake.reach = flake.radius * colors.size * (flake.soft && !colors.shade ? SOFT : GLOW)
    flake.sprite = spriteFor(flake)
  }

  // A flake's look, drawn once for its size and the site's theme.
  function spriteFor(flake: Flake): HTMLCanvasElement {
    const size = Math.ceil(flake.reach * 2 * scale) + 2
    const key = `${flake.soft ? 's' : 'p'}${size}`
    let sprite = sprites.get(key)
    if (sprite) return sprite
    sprite = document.createElement('canvas')
    sprite.width = sprite.height = size
    const g = sprite.getContext('2d')!
    const c = size / 2
    const r = c - 1
    const { core, edge, glow, shade } = colors
    const fill = (x: number, y: number, radius: number, stops: [number, number[], number][]) => {
      const gradient = g.createRadialGradient(x, y, 0, x, y, radius)
      for (const [at, color, alpha] of stops) gradient.addColorStop(at, rgba(color, alpha))
      g.fillStyle = gradient
      g.fillRect(0, 0, size, size)
    }
    if (shade) {
      // On a light page: a soft white disc with no edge of its own, set apart
      // from the page by a faint, wide shadow all round it, a little below,
      // so it reads as snow catching the light. Near flakes are softer still.
      const body = r / GLOW
      const dark = flake.soft ? SHADE.soft : SHADE.point
      fill(c, c + body * 0.2, r - body * 0.2, [[0, shade, dark], [0.3, shade, dark * 0.8], [0.55, shade, dark * 0.42], [0.78, shade, dark * 0.14], [1, shade, 0]])
      fill(c, c, body * 1.15, flake.soft ? [[0, core, 0.95], [0.35, core, 0.85], [1, core, 0]] : [[0, core, 1], [0.55, core, 1], [1, core, 0]])
    } else if (flake.soft) {
      fill(c, c, r, [[0, core, 1], [0.3, core, 0.92], [0.55, edge, 0.6], [0.8, glow, 0.18], [1, glow, 0]])
    } else {
      // The core, white to its edge color, then a soft glow (WelcomeSky.drawStar).
      const k = 1 / GLOW
      fill(c, c, r, [[0, core, 1], [k * 0.9, edge, 1], [k * 1.15, glow, 0.45], [k * 1.9, glow, 0.14], [1, glow, 0]])
    }
    sprites.set(key, sprite)
    return sprite
  }

  function step(seconds: number) {
    time += seconds
    for (const flake of flakes) {
      if (flake.rest > 0) {
        flake.rest -= seconds
        if (flake.rest > 0) continue
        flake.rest = 0
        resting--
        flake.y = height + flake.reach + 1
      }
      flake.y += flake.speed * seconds
      flake.x += flake.drift * seconds
      if (flake.flows && devices.length) flowAround(flake, seconds)
      if (flake.y - flake.reach > height) {
        flake.y = -flake.reach - random() * 30
        flake.x = random() * width
        flake.around = undefined
      }
      if (flake.x > width + 40) flake.x -= width + 80
    }
  }

  const swayOf = (flake: Flake) => (flake.rest > 0 ? 0 : Math.sin(flake.phase + time * flake.swayRate) * flake.sway)

  // Near a side, a flake eases outward so it clears the picture by its top,
  // then stays clear beside it. Elsewhere it lands on the top edge if there's
  // room, or passes behind the picture.
  function flowAround(flake: Flake, seconds: number) {
    const core = flake.radius * colors.size
    const x = flake.x + swayOf(flake)
    const box = flake.around ?? devices.find((d) => x > d.left - core * 2 && x < d.right + core * 2 && flake.y < d.bottom)
    if (!box) return
    const gap = box.top - core - flake.y
    if (flake.y > box.bottom) {
      flake.around = undefined
    } else if (flake.around) {
      const clear = flake.side < 0 ? box.left - core * 2 : box.right + core * 2
      if (gap > 0) flake.x += (clear - x) * Math.min(1, (flake.speed * seconds) / gap)
      else if (flake.side * (x - clear) < 0) flake.x += clear - x
    } else if (gap <= FLOW.approach && gap > 0 && Math.min(x - box.left, box.right - x) < FLOW.side) {
      flake.around = box
      flake.side = x - box.left < box.right - x ? -1 : 1
    } else if (gap <= 0 && gap > -flake.speed * seconds - 1 && resting < FLOW.resting) {
      flake.x = x
      flake.y = box.top - core
      flake.rest = lerp(FLOW.rest, random())
      resting++
    }
  }

  function draw() {
    ctx!.setTransform(scale, 0, 0, scale, 0, 0)
    ctx!.clearRect(0, 0, width, height)
    const fadeSpan = Math.max(1, height - fadeFrom)
    for (const flake of flakes) {
      const fade = flake.y > fadeFrom ? 1 - (flake.y - fadeFrom) / fadeSpan : 1
      if (fade <= 0 || !flake.sprite) continue
      const x = flake.x + swayOf(flake)
      // Behind the text: dimmer, easing back to full over CALM.edge pixels.
      const outside = Math.max(calm.left - x, x - calm.right, calm.top - flake.y, flake.y - calm.bottom, 0)
      const quiet = flake.soft ? CALM.soft : CALM.point
      const calmed = outside >= CALM.edge ? 1 : quiet + (1 - quiet) * (outside / CALM.edge)
      const melt = flake.rest > 0 ? Math.min(1, flake.rest / FLOW.melt) : 1
      ctx!.globalAlpha = flake.alpha * fade * calmed * melt * colors.opacity
      ctx!.drawImage(flake.sprite, x - flake.reach, flake.y - flake.reach, flake.reach * 2, flake.reach * 2)
    }
    ctx!.globalAlpha = 1
    if (!shown) {
      shown = true
      canvas.classList.add('holiday-snow--on')
    }
  }

  function frame(now: number) {
    raf = requestAnimationFrame(frame)
    if (now - last < FRAME_MS - 4) return
    const seconds = Math.min((now - last) / 1000, 0.1)
    last = now
    step(seconds)
    draw()
  }

  function update() {
    const run = onScreen && document.visibilityState !== 'hidden' && !motion.matches
    if (run && !raf) {
      last = performance.now()
      raf = requestAnimationFrame(frame)
    } else if (!run && raf) {
      cancelAnimationFrame(raf)
      raf = 0
    }
  }

  function onMotionChange() {
    update()
    draw()
  }

  function onTheme() {
    colors = readColors(canvas)
    sprites = new Map()
    for (const flake of flakes) dress(flake)
    draw()
  }

  layout()

  const sizes = new ResizeObserver(() => layout())
  for (const el of document.querySelectorAll('.VPHero, .home-hero-shot')) sizes.observe(el)
  window.addEventListener('resize', layout)
  const seen = new IntersectionObserver(([entry]) => {
    onScreen = entry.isIntersecting
    update()
  })
  seen.observe(canvas)
  document.addEventListener('visibilitychange', update)
  motion.addEventListener('change', onMotionChange)
  // The site's light and dark modes are a class on <html>.
  const theme = new MutationObserver(onTheme)
  theme.observe(document.documentElement, { attributes: true, attributeFilter: ['class'] })

  return () => {
    if (raf) cancelAnimationFrame(raf)
    raf = 0
    sizes.disconnect()
    seen.disconnect()
    theme.disconnect()
    window.removeEventListener('resize', layout)
    document.removeEventListener('visibilitychange', update)
    motion.removeEventListener('change', onMotionChange)
  }
}

function readColors(el: HTMLElement): Colors {
  const style = getComputedStyle(el)
  const value = (name: string) => style.getPropertyValue(name).trim()
  const opacity = Number.parseFloat(value('--vela-snow-opacity'))
  const size = Number.parseFloat(value('--vela-snow-size'))
  const shade = value('--vela-snow-shade')
  return {
    core: parseColor(value('--vela-snow-core') || '#fff'),
    edge: parseColor(value('--vela-snow-edge') || '#fff'),
    glow: parseColor(value('--vela-snow-glow') || '#fff'),
    shade: shade && shade !== 'none' ? parseColor(shade) : undefined,
    opacity: Number.isFinite(opacity) ? opacity : 1,
    size: size > 0 ? size : 1,
  }
}

let probe: CanvasRenderingContext2D | null = null

// Any CSS color as red, green and blue, by letting a canvas read it.
function parseColor(color: string): number[] {
  probe ??= document.createElement('canvas').getContext('2d')
  if (!probe) return [255, 255, 255]
  probe.fillStyle = '#fff'
  probe.fillStyle = color
  const value = String(probe.fillStyle)
  if (value.startsWith('#')) return [1, 3, 5].map((i) => Number.parseInt(value.slice(i, i + 2), 16))
  return (value.match(/[\d.]+/g) ?? ['255', '255', '255']).slice(0, 3).map(Number)
}

const rgba = ([r, g, b]: number[], a: number) => `rgba(${r}, ${g}, ${b}, ${a})`
const lerp = ([from, to]: Range, t: number) => from + (to - from) * t
const clamp = (value: number, min: number, max: number) => Math.min(max, Math.max(min, value))

// A small seeded random number generator (mulberry32).
function mulberry32(seed: number): () => number {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) >>> 0
    let t = a
    t = Math.imul(t ^ (t >>> 15), t | 1)
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61)
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}
