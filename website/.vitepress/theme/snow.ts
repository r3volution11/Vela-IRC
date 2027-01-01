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
// - the snowbanks on the pictures' edges, kept in a small canvas of their
//   own that's drawn again 10 times a second and copied onto the snow each
//   frame;
// - about 50 to 90 flakes, fewer on smaller screens;
// - quieter behind the hero's text and buttons, so they stay easy to read;
// - it stops while the hero is off screen or the tab is hidden;
// - with Reduce Motion, one still frame.
//
// Flakes at the devices' depth flow around the pictures under the hero, and
// the snow that lands on their top edges builds a snowbank along each: one
// uneven drift, higher in some places than others, that each flake that
// lands on it adds a clump to, where it lands. The bank keeps melting and
// settling, slowly, so it never piles up past a low height. With Reduce
// Motion, the still frame shows the bank as it is once it has built. The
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
  /** At the devices' depth: it goes around them. */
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
 * the last `approach` pixels above its top; the rest land on the top edge.
 */
const FLOW = { approach: 110, side: 90 }
/**
 * The snowbank on each picture's top edge, a height in CSS pixels for every
 * `slot` pixels across, along the flat part of the edge and partway down its
 * rounded corners, and clear of the pictures in front of it by `clear`
 * pixels.
 * - It's at most `height` pixels high: from the first value on a small
 *   picture to the second on a wide one. On a corner, less, down to nothing
 *   where the corner has curved `ends` of the way down.
 * - It builds to about `full` of that, from fine snow, too small to see
 *   falling, that settles in bumps `dust` (half-width and height, in pixels)
 *   all along it, more thickly in some places (`drift`), so it's higher
 *   there, and never less than `dip` as thickly as on average; and from
 *   the flakes that land on it, each a clump `clump` times its core's
 *   radius wide and high, where it lands, that sinks into the bank over
 *   `settle` seconds.
 * - It melts by `melt` of its height a second, plus `thaw` pixels, settles
 *   by spreading `smooth` square pixels a second, and is never steeper than
 *   `slope`, so its clumps round off and slump over time.
 * - Its ends overhang a little, by up to `lip` pixels.
 * - It's drawn rounded: its surface is evened out over about `round`
 *   pixels, so every clump is a soft mound.
 */
const BANK = {
  slot: 2,
  height: [4, 9] as Range,
  ends: 0.5,
  full: 0.6,
  dust: [[3, 7], [0.4, 1.2]] as readonly [Range, Range],
  drift: 0.85,
  dip: 0.55,
  clump: [2, 1] as Range,
  settle: 0.6,
  melt: 0.08,
  thaw: 0.02,
  smooth: 1.2,
  slope: 0.55,
  lip: 1.6,
  round: 10,
  clear: 6,
  /** How often the banks' own canvas is drawn again, in seconds. */
  redraw: 0.1,
}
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
  /** The picture it's going around, and on which side (-1 left, 1 right). */
  around?: Picture
  side: number
  sprite?: HTMLCanvasElement
}

type Box = { left: number; top: number; right: number; bottom: number }

/** A picture under the hero: flakes flow around it, and snow builds up on its top edge. */
type Picture = Box & {
  /** The snowbanks on its top edge: one, or more where pictures in front of it break the edge up. */
  banks: Bank[]
}

/** A snowbank along part of a picture's top edge. */
type Bank = {
  top: number
  /** Where its first slot is, and how far apart its slots are, in CSS pixels. */
  from: number
  step: number
  /** The snow's height above the edge at each slot, and the most it can be there. */
  height: Float32Array
  most: Float32Array
  /** How far the edge has curved down at each slot, on a rounded corner. */
  drop: Float32Array
  /** The most snow it can hold anywhere, and how far down its ends are. */
  highest: number
  lowest: number
  /** Fixed small unevenness of its surface at each slot, so it isn't smooth. */
  grain: Float32Array
  /** Where fine snow falls: the running total of each slot's share, so drifts build where it falls most. */
  shares: Float32Array
  /** Whether each end is on a rounded corner (and overhangs it), rather than against a picture in front. */
  corners: readonly [boolean, boolean]
  /** Fine snow it's owed, in bumps, and how many a second it gets. */
  due: number
  rate: number
  /** Its surface as drawn, rounded (BANK.round), and room to work in, a slot each. */
  view: Float32Array
  scratch: Float32Array
}

/** A flake that has just landed on a bank, sinking into it. */
type Grain = {
  bank: Bank
  x: number
  radius: number
  reach: number
  soft: false
  sprite?: HTMLCanvasElement
  alpha: number
  age: number
  /** The clump it leaves: its half-width, the snow it brings (square pixels), and how much it has given so far. */
  half: number
  snow: number
  given: number
}

type Colors = { core: number[]; edge: number[]; glow: number[]; shade?: number[]; opacity: number; size: number }

export function startSnow(canvas: HTMLCanvasElement): () => void {
  const ctx = canvas.getContext('2d')
  if (!ctx) return () => {}
  const random = mulberry32(SEED)
  const motion = matchMedia('(prefers-reduced-motion: reduce)')

  let width = 0
  let height = 0
  let fadeFrom = 0
  let calm: Box = { left: 0, top: 0, right: 0, bottom: 0 }
  let devices: Picture[] = []
  let places = ''
  let grains: Grain[] = []
  // The banks' own canvas: a band across the snow's canvas, around the
  // pictures' top edges, from bandTop down bandHeight CSS pixels.
  const band = document.createElement('canvas')
  let bandTop = 0
  let bandHeight = 0
  let bandAt = 0
  let bandDirty = true
  let bandShows = false
  let scale = 1
  let flakes: Flake[] = []
  let colors = readColors(canvas)
  let sprites = new Map<string, HTMLCanvasElement>()
  let raf = 0
  let last = 0
  let time = 0
  let onScreen = false
  let shown = false

  // The box around the boxes of these elements (only those showing).
  function union(els: Element[]) {
    const boxes = els.map((el) => el.getBoundingClientRect()).filter((box) => box.width > 0)
    if (!boxes.length) return undefined
    const top = Math.min(...boxes.map((b) => b.top))
    const left = Math.min(...boxes.map((b) => b.left))
    const right = Math.max(...boxes.map((b) => b.right))
    const bottom = Math.max(...boxes.map((b) => b.bottom))
    return { top, left, right, bottom, height: bottom - top }
  }

  // Where the canvas goes: from the hero's top (HomeHero.vue) down through
  // the top of the app's pictures, fading out over them so no flake is cut
  // off, from the pictures' top edge down, so the snow on that edge stays
  // bright. The pictures and the lines are placed one by one on wide
  // windows, so their boxes come from them, not from their containers.
  function layout() {
    const hero = document.querySelector<HTMLElement>('.vela-hero')
    if (!hero) return
    const heroBox = hero.getBoundingClientRect()
    const shotBox = union([...hero.querySelectorAll('.vela-hero__mac, .vela-hero__iphone')])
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
    fadeFrom = Math.max(0, shotTop)
    // Where the hero's text and buttons are, so flakes stay quiet behind them.
    const text = union([...hero.querySelectorAll('.vela-hero__text > *, .vela-hero__text .home-downloads, .vela-hero__text .home-requirements')])
    const placed = canvas.getBoundingClientRect()
    calm = text
      ? { left: text.left - placed.left, top: text.top - placed.top, right: text.right - placed.left, bottom: text.bottom - placed.top }
      : { left: 0, top: 0, right: 0, bottom: 0 }
    // The pictures under the hero that flakes flow around (only those showing).
    const pictures = [...hero.querySelectorAll('.vela-hero__mac, .vela-hero__iphone')]
      .map((el) => ({ el, box: el.getBoundingClientRect() }))
      .filter(({ box }) => box.width > 0)
      .map(({ el, box }) => ({
        left: box.left - placed.left,
        top: box.top - placed.top,
        right: box.right - placed.left,
        bottom: box.bottom - placed.top,
        corner: cornerOf(el, box),
      }))
      .sort((a, b) => a.top - b.top)
    const placesNow = pictures.map((d) => [d.left, d.top, d.right, d.bottom, ...d.corner].map(Math.round).join()).join(';')
    const moved = placesNow !== places
    if (moved) {
      places = placesNow
      // Snow lies on a top edge only inside the canvas, along its flat part
      // and partway down its corners, and not where another picture covers
      // the space just above it. Snow that was there already moves with it.
      const before = devices
      devices = pictures.map((d, i) => {
        const covers = pictures.filter((o) => o !== d && o.top < d.top && o.bottom > d.top)
        const flat: Range = [d.left + d.corner[0], d.right - d.corner[0]]
        const spans = d.top < newHeight - 2 ? spansOf([flat], covers) : []
        const banks = spans.map((span, j) => newBank(d, span, flat, before[i]?.banks[j]))
        return { left: d.left, top: d.top, right: d.right, bottom: d.bottom, banks }
      })
      for (const flake of flakes) flake.around = undefined
      grains = []
    }

    const newScale = Math.min(window.devicePixelRatio || 1, 2)
    const resized = newWidth !== width || newHeight !== height || newScale !== scale
    if (resized) {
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
    }
    if (moved || resized) sizeBand()
    // With Reduce Motion, the still frame has the banks as they are once built.
    if (moved && motion.matches) settleAll()
    if (resized || !raf) draw()
  }

  // A snowbank along a span of a picture's top edge. Where the span reaches
  // the end of the edge's flat part, the bank goes on down the rounded
  // corner, thinning, until the corner has curved BANK.ends of the way down.
  // The snow on the edge before it moved, if any, is carried over.
  function newBank(d: Box & { corner: readonly [number, number] }, [from, to]: Range, flat: Range, old?: Bank): Bank {
    const [rx, ry] = d.corner
    const reach = rx * Math.sqrt(1 - (1 - BANK.ends) ** 2)
    const corners = [from <= flat[0] + 0.5 && rx > 0, to >= flat[1] - 0.5 && rx > 0] as const
    const start = corners[0] ? flat[0] - reach : from
    const end = corners[1] ? flat[1] + reach : to
    const n = Math.max(2, Math.round((end - start) / BANK.slot) + 1)
    const step = (end - start) / (n - 1)
    const most = Math.min(BANK.height[1], Math.max(BANK.height[0], 3.5 + (d.right - d.left) * 0.0055))
    const bank: Bank = {
      top: d.top,
      from: start,
      step,
      height: new Float32Array(n),
      most: new Float32Array(n),
      drop: new Float32Array(n),
      highest: most,
      lowest: 0,
      grain: new Float32Array(n),
      shares: new Float32Array(n),
      corners,
      due: 0,
      rate: 0,
      view: new Float32Array(n),
      scratch: new Float32Array(n),
    }
    // Drifts: fine snow falls more thickly in some places, a few wide swells
    // along the bank, so it's higher there.
    const waves = [0, 1, 2].map(() => [lerp([80, 400], random()), random() * Math.PI * 2, lerp([0.5, 1], random())])
    let total = 0
    for (let i = 0; i < n; i++) {
      const x = start + i * step
      const past = Math.max(flat[0] - x, x - flat[1], 0)
      const drop = rx > 0 && past > 0 ? ry * (1 - Math.sqrt(Math.max(0, 1 - (past / rx) ** 2))) : 0
      bank.drop[i] = drop
      bank.lowest = Math.max(bank.lowest, drop)
      bank.most[i] = most * Math.max(0, 1 - drop / (1.3 * BANK.ends * ry || 1)) ** 0.6
      bank.grain[i] = random()
      let swell = 0
      let sum = 0
      for (const [length, phase, weight] of waves) {
        swell += Math.sin((x / length) * Math.PI * 2 + phase) * weight
        sum += weight
      }
      total += Math.max(BANK.dip, 1 + BANK.drift * (swell / sum)) * (bank.most[i] / most)
      bank.shares[i] = total
    }
    for (let i = 0; i < n; i++) bank.shares[i] /= total
    // Its surface's unevenness: soft lumps several pixels wide, up to about a pixel high.
    for (let pass = 0; pass < 2; pass++) {
      for (let i = 1; i < n - 1; i++) bank.scratch[i] = (bank.grain[i - 1] + bank.grain[i] + bank.grain[i + 1]) / 3
      for (let i = 1; i < n - 1; i++) bank.grain[i] = bank.scratch[i]
    }
    for (let i = 0; i < n; i++) bank.grain[i] = Math.max(0, bank.grain[i] - 0.35) * 1.4
    // Enough fine snow to hold the bank near BANK.full of its height as it melts.
    const [[w0, w1], [h0, h1]] = BANK.dust
    const bump = ((w0 + w1) / 2) * ((h0 + h1) / 2)
    bank.rate = ((BANK.melt * BANK.full * most + BANK.thaw) * (end - start)) / bump
    if (old) {
      const k = most / Math.max(0.01, old.highest)
      for (let i = 0; i < n; i++) {
        const at = (i / (n - 1)) * (old.height.length - 1)
        const j = Math.floor(at)
        const t = at - j
        const value = old.height[j] * (1 - t) + (old.height[Math.min(j + 1, old.height.length - 1)] ?? 0) * t
        bank.height[i] = Math.min(bank.most[i], value * k)
      }
    }
    return bank
  }

  // The banks' canvas: as wide as the snow's, and as tall as the banks, their
  // soft edges and their overhangs need.
  function sizeBand() {
    const banks = devices.flatMap((d) => d.banks)
    const above = Math.ceil(BANK.height[1] + 8)
    const below = Math.ceil(Math.max(4, ...banks.map((bank) => bank.lowest + 4)))
    bandTop = banks.length ? Math.floor(Math.min(...banks.map((bank) => bank.top))) - above : 0
    bandHeight = banks.length ? Math.ceil(Math.max(...banks.map((bank) => bank.top))) + below - bandTop : 0
    band.width = Math.max(1, Math.round(width * scale))
    band.height = Math.max(1, Math.round(bandHeight * scale))
    bandDirty = true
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
      side: 0,
    }
  }

  // A flake's size and look in the site's theme.
  function dress(flake: Flake | Grain) {
    flake.reach = flake.radius * colors.size * (flake.soft && !colors.shade ? SOFT : GLOW)
    flake.sprite = spriteFor(flake)
  }

  // A flake's look, drawn once for its size and the site's theme.
  function spriteFor(flake: Flake | Grain): HTMLCanvasElement {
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
    settleFor(seconds)
  }

  // The banks over `seconds`: what has just landed sinks in, fine snow
  // settles, and the snow melts and settles.
  function settleFor(seconds: number) {
    for (let i = grains.length - 1; i >= 0; i--) {
      const grain = grains[i]
      grain.age += seconds
      const given = Math.min(1, grain.age / BANK.settle)
      heap(grain.bank, grain.x, grain.half, grain.snow * (given - grain.given))
      grain.given = given
      if (given < 1) continue
      grains[i] = grains[grains.length - 1]
      grains.pop()
    }
    const [widths, heights] = BANK.dust
    for (const picture of devices) {
      for (const bank of picture.banks) {
        bank.due += bank.rate * seconds
        for (; bank.due >= 1; bank.due--) {
          const half = lerp(widths, random())
          heap(bank, bank.from + slotFor(bank, random()) * bank.step, half, half * lerp(heights, random()))
        }
        weather(bank, seconds)
      }
    }
  }

  // Where a share `at` of a bank's fine snow has fallen: the slot it lands in.
  function slotFor(bank: Bank, at: number): number {
    let lo = 0
    let hi = bank.shares.length - 1
    while (lo < hi) {
      const mid = (lo + hi) >> 1
      if (bank.shares[mid] < at) lo = mid + 1
      else hi = mid
    }
    return lo
  }

  // Snow added to a bank at x: a rounded heap `half` pixels either side,
  // holding `snow` square pixels in all.
  function heap(bank: Bank, x: number, half: number, snow: number) {
    if (snow <= 0) return
    const n = bank.height.length
    const from = Math.max(0, Math.ceil((x - half - bank.from) / bank.step))
    const to = Math.min(n - 1, Math.floor((x + half - bank.from) / bank.step))
    let sum = 0
    for (let i = from; i <= to; i++) sum += 1 + Math.cos((Math.PI * (bank.from + i * bank.step - x)) / half)
    if (sum <= 0) return
    const k = snow / (sum * bank.step)
    for (let i = from; i <= to; i++) {
      bank.height[i] = Math.min(bank.most[i] * 1.15, bank.height[i] + k * (1 + Math.cos((Math.PI * (bank.from + i * bank.step - x)) / half)))
    }
  }

  // A bank melts, a share of its height and a little more, and settles: it
  // spreads out a little and slumps wherever it's steeper than BANK.slope,
  // so its clumps round off. It's never higher than it can be.
  function weather(bank: Bank, seconds: number) {
    const h = bank.height
    const s = bank.scratch
    const n = h.length
    const spread = Math.min(0.45, (BANK.smooth * seconds) / (bank.step * bank.step))
    for (let i = 0; i < n; i++) {
      const left = i > 0 ? h[i - 1] : h[i]
      const right = i < n - 1 ? h[i + 1] : h[i]
      s[i] = h[i] + spread * (left - 2 * h[i] + right)
    }
    const melt = 1 - BANK.melt * seconds
    const thaw = BANK.thaw * seconds
    const steep = BANK.slope * bank.step
    for (let i = 0; i < n; i++) h[i] = Math.max(0, s[i] * melt - thaw)
    for (let i = 0; i < n - 1; i++) {
      const d = h[i + 1] - h[i]
      if (d > steep) {
        const move = (d - steep) / 2
        h[i + 1] -= move
        h[i] += move
      } else if (d < -steep) {
        const move = (-d - steep) / 2
        h[i] -= move
        h[i + 1] += move
      }
    }
    for (let i = 0; i < n; i++) if (h[i] > bank.most[i]) h[i] = bank.most[i]
  }

  // How far above the picture's top edge a bank's surface is at x, if the
  // bank reaches x (on a corner, the edge is lower, so it can be less than 0).
  function riseOf(bank: Bank, x: number): number | undefined {
    const at = (x - bank.from) / bank.step
    if (at < 0 || at > bank.height.length - 1) return undefined
    const i = Math.floor(at)
    const j = Math.min(i + 1, bank.height.length - 1)
    const t = at - i
    return (bank.view[i] - bank.drop[i]) * (1 - t) + (bank.view[j] - bank.drop[j]) * t
  }

  // A bank's surface as drawn: its heights evened out over about
  // BANK.round pixels (three passes of a running average), so its clumps
  // are rounded.
  function round(bank: Bank) {
    const n = bank.height.length
    const reach = Math.max(1, Math.round(BANK.round / bank.step / 2))
    let from = bank.height
    for (let pass = 0; pass < 3; pass++) {
      const to = pass % 2 ? bank.scratch : bank.view
      let sum = 0
      for (let k = -reach; k <= reach; k++) sum += from[clamp(k, 0, n - 1)]
      for (let i = 0; i < n; i++) {
        to[i] = sum / (2 * reach + 1)
        sum += from[Math.min(n - 1, i + reach + 1)] - from[Math.max(0, i - reach)]
      }
      from = to
    }
    if (from !== bank.view) bank.view.set(from)
    for (let i = 0; i < n; i++) bank.view[i] = Math.min(bank.view[i], bank.most[i])
  }

  // The bank under x on a picture, and how far above the edge its surface is there.
  function bankAt(picture: Picture, x: number): [Bank, number] | undefined {
    for (const bank of picture.banks) {
      const rise = riseOf(bank, x)
      if (rise !== undefined) return [bank, rise]
    }
    return undefined
  }

  const swayOf = (flake: Flake) => Math.sin(flake.phase + time * flake.swayRate) * flake.sway

  // The banks as they are once built, for the still frame with Reduce Motion:
  // as they would be after 45 seconds of fine snow.
  function settleAll() {
    for (let i = 0; i < 450; i++) settleFor(0.1)
    bandDirty = true
  }

  // Near a side, a flake eases outward so it clears the picture by its top,
  // then stays clear beside it. Elsewhere it lands on the snowbank there, or
  // where there's none, passes behind the picture.
  function flowAround(flake: Flake, seconds: number) {
    const core = flake.radius * colors.size
    const x = flake.x + swayOf(flake)
    const box = flake.around ?? devices.find((d) => x > d.left - core * 2 && x < d.right + core * 2 && flake.y < d.bottom)
    if (!box) return
    const under = flake.around ? undefined : bankAt(box, x)
    const gap = box.top - (under ? under[1] : 0) - core * 0.6 - flake.y
    if (flake.y > box.bottom) {
      flake.around = undefined
    } else if (flake.around) {
      const clear = flake.side < 0 ? box.left - core * 2 : box.right + core * 2
      const top = box.top - core - flake.y
      if (top > 0) flake.x += (clear - x) * Math.min(1, (flake.speed * seconds) / top)
      else if (flake.side * (x - clear) < 0) flake.x += clear - x
    } else if (gap <= FLOW.approach && gap > 0 && Math.min(x - box.left, box.right - x) < FLOW.side) {
      flake.around = box
      flake.side = x - box.left < box.right - x ? -1 : 1
    } else if (under && gap <= 0 && gap > -flake.speed * seconds - 1) {
      // It lands on the bank and sinks into it, leaving a clump, and a new
      // flake starts at the top in its place.
      const [wide, high] = BANK.clump
      const grain: Grain = {
        bank: under[0],
        x,
        radius: flake.radius,
        reach: 0,
        soft: false,
        alpha: flake.alpha,
        age: 0,
        half: core * wide * lerp([0.8, 1.3], random()),
        snow: 0,
        given: 0,
      }
      grain.snow = grain.half * core * high * lerp([0.7, 1.3], random())
      dress(grain)
      grains.push(grain)
      flake.y = -flake.reach - random() * 30
      flake.x = random() * width
    }
  }

  function draw() {
    ctx!.setTransform(scale, 0, 0, scale, 0, 0)
    ctx!.clearRect(0, 0, width, height)
    // The banks, behind the falling flakes: their canvas, drawn again if it's
    // due, then the flakes that have just landed, sinking in.
    if (bandHeight) {
      if (bandDirty || time - bandAt >= BANK.redraw || time < bandAt) drawBanks()
      ctx!.globalAlpha = 1
      if (bandShows) ctx!.drawImage(band, 0, bandTop, width, bandHeight)
      for (const grain of grains) drawGrain(grain)
    }
    for (const flake of flakes) {
      const fade = fadeAt(flake.y)
      if (fade <= 0 || !flake.sprite) continue
      const x = flake.x + swayOf(flake)
      // Behind the text: dimmer, easing back to full over CALM.edge pixels.
      const outside = Math.max(calm.left - x, x - calm.right, calm.top - flake.y, flake.y - calm.bottom, 0)
      const quiet = flake.soft ? CALM.soft : CALM.point
      const calmed = outside >= CALM.edge ? 1 : quiet + (1 - quiet) * (outside / CALM.edge)
      ctx!.globalAlpha = flake.alpha * fade * calmed * colors.opacity
      ctx!.drawImage(flake.sprite, x - flake.reach, flake.y - flake.reach, flake.reach * 2, flake.reach * 2)
    }
    ctx!.globalAlpha = 1
    if (!shown) {
      shown = true
      canvas.classList.add('holiday-snow--on')
    }
  }

  // The banks, in their own canvas. Each is one shape: its surface, with
  // rounded ends that overhang the corners a little, and its foot behind the
  // picture, which hides it, so it sits on the edge. It's lit from above
  // and shaded cool toward the edge, in a soft glow (on a dark page) or
  // shadow (on a light one) that sets it apart.
  function drawBanks() {
    const g = band.getContext('2d')!
    g.setTransform(scale, 0, 0, scale, 0, -bandTop * scale)
    g.clearRect(0, bandTop, width, bandHeight)
    bandShows = false
    const { core, edge, glow, shade } = colors
    const halo = shade ?? glow
    const soft = shade ? [0.03, 0.04, 0.05, 0.06] : [0.04, 0.06, 0.08, 0.1]
    for (const picture of devices) {
      for (const bank of picture.banks) {
        round(bank)
        if (!bank.view.some((h) => h > 0.05)) continue
        bandShows = true
        g.globalAlpha = colors.opacity * fadeAt(bank.top)
        // The glow or shadow: the shape a little larger, four times, nearer and darker each time.
        for (let k = 0; k < soft.length; k++) {
          g.fillStyle = rgba(halo, soft[k])
          g.fill(bankShape(bank, (soft.length - k) * 1.2))
        }
        const fill = g.createLinearGradient(0, bank.top - bank.highest, 0, bank.top + Math.max(2, bank.lowest * 0.6))
        if (shade) {
          fill.addColorStop(0, rgba(core, 1))
          fill.addColorStop(0.55, rgba(core, 1))
          fill.addColorStop(1, rgba(mix(core, shade, 0.3), 1))
        } else {
          fill.addColorStop(0, rgba(core, 1))
          fill.addColorStop(0.4, rgba(mix(core, edge, 0.5), 1))
          fill.addColorStop(0.75, rgba(edge, 1))
          fill.addColorStop(1, rgba(mix(edge, glow, 0.4), 1))
        }
        g.fillStyle = fill
        g.fill(bankShape(bank, 0))
      }
    }
    g.globalAlpha = 1
    bandAt = time
    bandDirty = false
  }

  // A bank's outline, grown by `grow` pixels where there's snow (for its
  // glow or shadow): along its surface, round its ends, and back along its
  // foot, below the edge, where the picture hides it.
  function bankShape(bank: Bank, grow: number): Path2D {
    const path = new Path2D()
    const h = bank.view
    const n = h.length
    const foot = bank.top + bank.lowest + 2
    const y = (i: number) => {
      const depth = h[i] > 0.05 ? h[i] + bank.grain[i] * Math.min(1, h[i] / 1.5) : 0
      return bank.top + bank.drop[i] - depth - grow * Math.min(1, depth / 0.8)
    }
    const x = (i: number) => bank.from + i * bank.step
    // Each end: a rounded nose, sticking out past the last slot by more the
    // deeper the snow is there, over the corner, or less against a picture.
    const nose = (i: number, side: number, corner: boolean) => {
      const depth = Math.max(0, bank.top + bank.drop[i] - y(i))
      const out = depth > 0.1 ? Math.min(BANK.lip, (corner ? 0.3 : 0.2) + depth * (corner ? 0.35 : 0.25)) + grow * 0.6 : 0
      return [x(i) + side * out, bank.top + bank.drop[i]] as const
    }
    const [sx, sy] = nose(0, -1, bank.corners[0])
    path.moveTo(x(0), foot)
    path.lineTo(x(0), bank.top + bank.drop[0])
    path.quadraticCurveTo(sx, sy, sx, (sy + y(0)) / 2)
    path.quadraticCurveTo(sx, y(0), x(0), y(0))
    for (let i = 1; i < n - 1; i++) path.quadraticCurveTo(x(i), y(i), (x(i) + x(i + 1)) / 2, (y(i) + y(i + 1)) / 2)
    path.lineTo(x(n - 1), y(n - 1))
    const [ex, ey] = nose(n - 1, 1, bank.corners[1])
    path.quadraticCurveTo(ex, y(n - 1), ex, (ey + y(n - 1)) / 2)
    path.quadraticCurveTo(ex, ey, x(n - 1), ey)
    path.lineTo(x(n - 1), foot)
    path.closePath()
    return path
  }

  // A flake that has just landed, sinking into the bank as its clump builds.
  function drawGrain(grain: Grain) {
    if (!grain.sprite) return
    const top = grain.bank.top - (riseOf(grain.bank, grain.x) ?? 0)
    const sunk = Math.min(1, grain.age / BANK.settle)
    const size = 1 - 0.35 * sunk
    const r = grain.reach * size
    ctx!.globalAlpha = grain.alpha * (1 - sunk) ** 0.8 * fadeAt(grain.bank.top) * colors.opacity
    ctx!.drawImage(grain.sprite, grain.x - r * (1 + 0.4 * sunk), top - grain.radius * colors.size * 0.6 * size - r, r * 2 * (1 + 0.4 * sunk), r * 2)
  }

  // Flakes fade out from the pictures' top edge to the canvas's foot.
  const fadeAt = (y: number) => (y > fadeFrom ? 1 - (y - fadeFrom) / Math.max(1, height - fadeFrom) : 1)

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
    if (motion.matches) settleAll()
    draw()
  }

  function onTheme() {
    colors = readColors(canvas)
    sprites = new Map()
    for (const flake of flakes) dress(flake)
    for (const grain of grains) dress(grain)
    bandDirty = true
    draw()
  }

  layout()

  const sizes = new ResizeObserver(() => layout())
  for (const el of document.querySelectorAll('.vela-hero, .vela-hero__mac, .vela-hero__iphone')) sizes.observe(el)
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

// How far a picture's top corners are rounded, across and down, in CSS pixels.
function cornerOf(el: Element, box: { width: number; height: number }): [number, number] {
  const [across = '0', down = across] = getComputedStyle(el).borderTopLeftRadius.split(' ')
  const size = (value: string, length: number) => {
    const n = Number.parseFloat(value) || 0
    return value.endsWith('%') ? (n / 100) * length : n
  }
  return [size(across, box.width), size(down, box.height)]
}

// Stretches of an edge, less what the pictures above it cover (and BANK.clear
// either side, so a bank never runs into another picture's side).
function spansOf(spans: Range[], covers: Box[]): Range[] {
  for (const cover of covers) {
    const [a, b] = [cover.left - BANK.clear, cover.right + BANK.clear]
    spans = spans.flatMap(([from, to]): Range[] => [[from, Math.min(to, a)], [Math.max(from, b), to]])
  }
  return spans.filter(([from, to]) => to - from >= BANK.slot * 4)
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
const mix = (a: number[], b: number[], t: number) => a.map((value, i) => Math.round(value + (b[i] - value) * t))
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
