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
// - the line of snow on the pictures' edges, a hundred or more pieces that
//   change slowly, kept in a small canvas of its own that's copied onto the
//   snow each frame, while the next one is drawn a third at a time, so that
//   every three frames it's new and no one frame draws it all;
// - about 50 to 90 flakes, fewer on smaller screens;
// - quieter behind the hero's text and buttons, so they stay easy to read;
// - it stops while the hero is off screen or the tab is hidden;
// - with Reduce Motion, one still frame.
//
// Flakes at the devices' depth flow around the pictures under the hero, and
// the snow that lands on their top edges builds a thin line there, one flake
// deep, that keeps melting, so it never piles up. With Reduce Motion, the
// still frame shows the line as it is once it has built. The pictures'
// places are read with the rest of the layout, never per frame.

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
/**
 * On a light page, how dark a flake's shadow is under its middle: point and
 * soft (near) flakes, and snow settled on an edge, lighter, since its pieces
 * lie side by side and their shadows add up.
 */
const SHADE = { point: 0.4, soft: 0.26, settled: 0.22 }
/** Behind the hero's text and buttons, flakes dim to this much (near ones more), and back over this many pixels. */
const CALM = { point: 0.7, soft: 0.3, edge: 36 }
/**
 * Flowing around the pictures: flakes this close to a side ease outward over
 * the last `approach` pixels above its top; the rest land on the top edge.
 */
const FLOW = { approach: 110, side: 90 }
/**
 * The line of snow on the pictures' top edges, one flake deep, along the
 * flat part of each edge and clear of the pictures in front of it by
 * `clear` pixels. A flake that lands where there's room stays `rest`
 * seconds; where there isn't, it passes behind the picture. Finer snow, too
 * small to see falling, settles at `dust` flakes a second for every 1,000
 * pixels of edge, of `dustRadius`, again only where there's room, and
 * appears over `settle` seconds. Each piece melts over its last `melt`
 * seconds, shrinking as it fades. Settled snow spreads to `widen` times its
 * width as it settles, `sink` of its core below the edge, where the picture
 * hides it, so it sits flat on the edge. It holds `room` of its width.
 */
const LINE = {
  rest: [14, 26] as Range,
  dust: 34,
  dustRadius: [1.1, 2.5] as Range,
  dustLife: [12, 26] as Range,
  settle: 0.5,
  melt: 3,
  widen: 1.9,
  sink: 0.3,
  room: 0.32,
  clear: 6,
  /** The line's next canvas is drawn over this many frames, a share of its pieces in each. */
  steps: 3,
}
/** The width of a slot on an edge, in CSS pixels, for keeping track of where snow lies. */
const SLOT = 2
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

/** A picture under the hero: flakes flow around it, and snow settles on its top edge. */
type Picture = Box & {
  /** Where snow can lie on its top edge: the flat part, clear of the pictures in front of it. */
  spans: Range[]
  /** Their total length, in CSS pixels. */
  length: number
  /** Which slots of its top edge hold snow, counted from its left. */
  taken: Uint8Array
  /** Fine snow it's owed, in flakes. */
  due: number
}

/** A piece of snow settled on a picture's top edge. */
type Grain = {
  picture: Picture
  x: number
  /** Its core's radius, in CSS pixels, before the theme's size. */
  radius: number
  /** Its sprite's radius, in CSS pixels. */
  reach: number
  soft: false
  settled: true
  sprite?: HTMLCanvasElement
  alpha: number
  /** Seconds since it settled, and seconds it has left. */
  age: number
  life: number
  /** Fine snow appears as it settles; a flake that lands is already there. */
  appears: boolean
  /** The slots it holds on its picture's edge. */
  from: number
  to: number
  /** In the line's canvas that's showing; until it is (a flake that has just landed), it's drawn on its own each frame. */
  cached: boolean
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
  // The line's own canvases: bands across the snow's canvas, around the
  // pictures' top edges, from lineTop down lineHeight CSS pixels. One is
  // shown while the next is drawn, from the pieces queued when it began.
  let line = document.createElement('canvas')
  let next = document.createElement('canvas')
  let lineTop = 0
  let lineHeight = 0
  let lineDirty = true
  let lineDrawn = 0
  let lineStep = 0
  const queued: Grain[] = []
  let queuedIn = 0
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
  // devices under it, fading out over the devices so no flake is cut off,
  // from the pictures' top edge down, so the snow on that edge stays bright.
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
    fadeFrom = Math.max(0, shotTop)
    // Where the hero's text and buttons are, so flakes stay quiet behind them.
    const text = hero.querySelector('.main')?.getBoundingClientRect()
    const placed = canvas.getBoundingClientRect()
    calm = text
      ? { left: text.left - placed.left, top: text.top - placed.top, right: text.right - placed.left, bottom: text.bottom - placed.top }
      : { left: 0, top: 0, right: 0, bottom: 0 }
    // The pictures under the hero that flakes flow around (only those showing).
    const pictures = [...document.querySelectorAll('.home-hero-shot__mac, .home-hero-shot__device')]
      .map((el) => ({ el, box: el.getBoundingClientRect() }))
      .filter(({ box }) => box.width > 0)
      .map(({ el, box }) => ({
        left: box.left - placed.left,
        top: box.top - placed.top,
        right: box.right - placed.left,
        bottom: box.bottom - placed.top,
        corner: cornerOf(el, box.width),
      }))
      .sort((a, b) => a.top - b.top)
    const placesNow = pictures.map((d) => [d.left, d.top, d.right, d.bottom, d.corner].map(Math.round).join()).join(';')
    const moved = placesNow !== places
    if (moved) {
      places = placesNow
      // Snow lies on a top edge only inside the canvas, along its flat part,
      // and not where another picture covers the space just above it.
      devices = pictures.map((d) => {
        const covers = pictures.filter((o) => o !== d && o.top < d.top && o.bottom > d.top)
        const spans = d.top < newHeight - 2 ? spansOf([[d.left + d.corner, d.right - d.corner]], covers) : []
        return {
          left: d.left,
          top: d.top,
          right: d.right,
          bottom: d.bottom,
          spans,
          length: spans.reduce((sum, [from, to]) => sum + to - from, 0),
          taken: new Uint8Array(Math.ceil((d.right - d.left) / SLOT) + 1),
          due: 0,
        }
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
      for (const grain of grains) dress(grain)
    }
    if (moved || resized) sizeLine()
    // With Reduce Motion, the still frame has the line as it is once built.
    if (moved && motion.matches && !grains.length) settleAll()
    if (resized || !raf) draw()
  }

  // The line's canvas: as wide as the snow's, and as tall as the pictures'
  // top edges and the largest settled piece need.
  function sizeLine() {
    const tops = devices.filter((d) => d.length).map((d) => d.top)
    const biggest = Math.max(LINE.dustRadius[1], ...LAYERS.filter((layer) => layer.flows).map((layer) => layer.radius[1]))
    const band = Math.ceil(biggest * colors.size * GLOW * 1.25)
    lineTop = tops.length ? Math.floor(Math.min(...tops)) - band : 0
    lineHeight = tops.length ? Math.ceil(Math.max(...tops)) + band - lineTop : 0
    for (const band of [line, next]) {
      band.width = Math.max(1, Math.round(width * scale))
      band.height = Math.max(1, Math.round(lineHeight * scale))
    }
    lineDrawn = 0
    lineDirty = true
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

  // A flake's (or settled snow's) size and look in the site's theme.
  function dress(flake: Flake | Grain) {
    flake.reach = flake.radius * colors.size * (flake.soft && !colors.shade ? SOFT : GLOW)
    flake.sprite = spriteFor(flake)
  }

  // A flake's look, drawn once for its size and the site's theme.
  function spriteFor(flake: Flake | Grain): HTMLCanvasElement {
    const size = Math.ceil(flake.reach * 2 * scale) + 2
    const settled = 'settled' in flake && !!colors.shade
    const key = `${flake.soft ? 's' : settled ? 'g' : 'p'}${size}`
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
      const dark = flake.soft ? SHADE.soft : settled ? SHADE.settled : SHADE.point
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

  // The line on the pictures' edges: what's melted goes, and fine snow
  // settles where there's room.
  function settleFor(seconds: number) {
    for (let i = grains.length - 1; i >= 0; i--) {
      const grain = grains[i]
      grain.age += seconds
      grain.life -= seconds
      if (grain.life > 0) continue
      free(grain)
      grains[i] = grains[grains.length - 1]
      grains.pop()
    }
    for (const picture of devices) {
      if (!picture.length) continue
      picture.due += (LINE.dust * picture.length * seconds) / 1000
      for (; picture.due >= 1; picture.due--) dust(picture, 0, lerp(LINE.dustLife, random()))
    }
  }

  const swayOf = (flake: Flake) => Math.sin(flake.phase + time * flake.swayRate) * flake.sway

  // A piece of snow settles on a picture's top edge at x, if it's on the
  // flat part and there's room: the slots its core covers are free.
  function settle(picture: Picture, x: number, piece: Pick<Grain, 'radius' | 'soft' | 'alpha' | 'age' | 'life' | 'appears'>): boolean {
    if (!picture.spans.some(([from, to]) => x >= from && x <= to)) return false
    const half = piece.radius * colors.size * LINE.widen * LINE.room
    const from = Math.max(0, Math.floor((x - half - picture.left) / SLOT))
    const to = Math.min(picture.taken.length - 1, Math.floor((x + half - picture.left) / SLOT))
    for (let i = from; i <= to; i++) if (picture.taken[i]) return false
    for (let i = from; i <= to; i++) picture.taken[i] = 1
    const grain: Grain = { ...piece, picture, x, from, to, reach: 0, settled: true, cached: false }
    dress(grain)
    grains.push(grain)
    return true
  }

  function free(grain: Grain) {
    grain.picture.taken.fill(0, grain.from, grain.to + 1)
  }

  // Fine snow, too small to see falling, settling somewhere on a picture's
  // edge: `age` seconds ago, with `life` seconds left.
  function dust(picture: Picture, age: number, life: number) {
    let at = random() * picture.length
    const span = picture.spans.find(([from, to]) => (at -= to - from) <= 0) ?? picture.spans[0]
    const x = span[1] + at
    settle(picture, x, { radius: lerp(LINE.dustRadius, random()), soft: false, alpha: lerp([0.75, 1], random()), age, life, appears: true })
  }

  // The line as it is once built, for the still frame with Reduce Motion:
  // as it would be after half a minute of snow.
  function settleAll() {
    for (let i = 0; i < 300; i++) settleFor(0.1)
    lineDirty = true
  }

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
    } else if (gap <= 0 && gap > -flake.speed * seconds - 1) {
      // It lands and stays, and a new flake starts at the top in its place.
      const piece = { radius: flake.radius, soft: false as const, alpha: flake.alpha, age: 0, life: lerp(LINE.rest, random()), appears: false }
      if (!settle(box, x, piece)) return
      flake.y = -flake.reach - random() * 30
      flake.x = random() * width
    }
  }

  function draw() {
    ctx!.setTransform(scale, 0, 0, scale, 0, 0)
    ctx!.clearRect(0, 0, width, height)
    // The snow on the edges, behind the falling flakes: the line's canvas,
    // then what has just landed.
    if (grains.length || lineDrawn) {
      drawLine()
      ctx!.globalAlpha = 1
      if (lineDrawn) ctx!.drawImage(line, 0, lineTop, width, lineHeight)
      for (const grain of grains) if (!grain.cached) drawGrain(ctx!, grain)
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

  // The line on the edges, in its own canvas, but for a flake that has just
  // landed and is still settling. The next canvas takes LINE.steps frames:
  // it starts with the pieces settled then, draws a share of them each
  // frame, and then is shown in place of the last. After a change of layout
  // or theme, it's drawn all at once.
  function drawLine() {
    const g = next.getContext('2d')!
    if (lineDirty) lineStep = 0
    if (lineStep === 0) {
      g.setTransform(1, 0, 0, 1, 0, 0)
      g.clearRect(0, 0, next.width, next.height)
      queued.length = 0
      for (const grain of grains) if (grain.appears || grain.age >= LINE.settle) queued.push(grain)
      queuedIn = 0
    }
    lineStep = lineDirty ? LINE.steps : lineStep + 1
    const upTo = Math.ceil((queued.length * lineStep) / LINE.steps)
    g.setTransform(scale, 0, 0, scale, 0, -lineTop * scale)
    for (; queuedIn < upTo; queuedIn++) drawGrain(g, queued[queuedIn])
    g.globalAlpha = 1
    if (lineStep < LINE.steps) return
    // It's done: show it. Pieces that landed since it began are drawn on
    // their own until the next one has them.
    ;[line, next] = [next, line]
    for (const grain of grains) grain.cached = false
    for (const grain of queued) grain.cached = true
    lineDrawn = queued.length
    lineStep = 0
    lineDirty = false
  }

  // A piece of snow on an edge. As it settles it spreads and sinks a little
  // below the edge, where the picture hides it, so it sits flat there; fine
  // snow fades in as it does. As it melts, it fades and shrinks onto the edge.
  function drawGrain(g: CanvasRenderingContext2D, grain: Grain) {
    if (!grain.sprite) return
    const settled = Math.min(1, grain.age / LINE.settle)
    const left = Math.min(1, grain.life / LINE.melt)
    const size = (grain.appears ? 0.6 + 0.4 * settled : 1) * (0.55 + 0.45 * left)
    const top = grain.picture.top
    g.globalAlpha = grain.alpha * (grain.appears ? settled : 1) * left * fadeAt(top) * colors.opacity
    const h = grain.reach * size
    const w = h * (1 + (LINE.widen - 1) * settled)
    const y = top - grain.radius * colors.size * size * (1 - LINE.sink * settled)
    g.drawImage(grain.sprite, grain.x - w, y - h, w * 2, h * 2)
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
    if (motion.matches && !grains.length) settleAll()
    draw()
  }

  function onTheme() {
    colors = readColors(canvas)
    sprites = new Map()
    for (const flake of flakes) dress(flake)
    for (const grain of grains) dress(grain)
    sizeLine()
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

// How wide a picture's top corners are rounded, in CSS pixels.
function cornerOf(el: Element, width: number): number {
  const [across = '0'] = getComputedStyle(el).borderTopLeftRadius.split(' ')
  const value = Number.parseFloat(across) || 0
  return across.endsWith('%') ? (value / 100) * width : value
}

// Stretches of an edge, less what the pictures above it cover (and LINE.clear
// either side, so a line never runs into another picture's side).
function spansOf(spans: Range[], covers: Box[]): Range[] {
  for (const cover of covers) {
    const [a, b] = [cover.left - LINE.clear, cover.right + LINE.clear]
    spans = spans.flatMap(([from, to]): Range[] => [[from, Math.min(to, a)], [Math.max(from, b), to]])
  }
  return spans.filter(([from, to]) => to - from >= SLOT * 4)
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
