// A Santa hat for the large Vela icon at the top of the home page
// (HolidayHeroImage.vue), in the app's illustration style: shaded and lit from
// the top left, with no outlines. Drawn plain, it fits the small icon in the
// nav bar too (HolidayHat.vue).
// The icon wears it: the fur brim wraps the icon's top, in front of it, and
// the tip flops back and down to the right, behind it and out past its edge.
// On the large icon, slouched, the crown goes behind it too (SLOUCH). So the
// hat is two pictures, one under the icon and one over it (vela.css,
// Holidays).
//
// Coordinates are the icon's own: the 128-point square of public/logo.png,
// whose rounded square runs from 13 to 115 across and 11 to 113 down.
type Point = readonly [x: number, y: number]
type Curve = readonly [from: Point, control: Point, to: Point]

/**
 * The part that flops back and down to the right: from behind the crown, out
 * past the icon's right edge and down beside it, ending in the pompom.
 */
const TIP = 'M90-16C114-16 138-4 144 14C148 32 146 56 140 72L127 72C128 52 118 28 99 6L86-10Z'
const POM: Point = [134, 78]

/** The crown: as wide as the icon, rising to the left and folding over to the right, where the tip goes back. */
const CROWN = 'M14 30C15 14 28-2 46-10C58-16 76-18 90-16C96-12 97-4 99 4C101 10 106 14 112 18L116 30Z'

/** The brim's edges: a band of fur that dips in the middle, as a band round a head does seen from a little above. */
const TOP: Curve = [[9, 20], [64, 35.5], [119, 17]]
const BOTTOM: Curve = [[119, 36], [64, 56.5], [9, 39]]
const BRIM = 'M9 20Q64 35.5 119 17C124.5 17.5 126 34.5 119 36Q64 56.5 9 39C3.5 38.5 3 21 9 20Z'

/**
 * The icon's star, moved onto the front of the brim and made gold, like an
 * ornament pinned to the fur: the four-point star of the site's own mark
 * (public/favicon.svg, the icon's star made fuller to hold its shape when
 * small), centered on the V's axis, a little above the band of fur's middle,
 * so its top point stands on the red of the crown and its bottom point on the
 * icon below the fur. Each point is a ridge with a face either side, like a
 * pressed metal star, lit from the top left as the fur is: `rise` is how high
 * its middle stands, against its radius.
 */
const STAR = { x: 64, y: 36, r: 16, waist: 0.28, stretch: 1.15, rise: 0.5 }

/** Gold, from its deepest shade to its brightest light. */
const GOLD = ['#7a3f03', '#a85f06', '#d68a10', '#f0b42c', '#fbd55e', '#ffeaa0', '#fff7d6']

/** The light, toward it from the hat: from the top left, and in front. */
const LIGHT = [-0.55, -0.75, 0.95]

const num = (value: number) => +value.toFixed(2)
const pt = ([x, y]: Point) => `${num(x)} ${num(y)}`

function starPath({ x, y, r, waist, stretch }: typeof STAR) {
  const q = r * waist
  const v = r * stretch
  return `M${pt([x, y - v])}Q${pt([x + q, y - q])} ${pt([x + r, y])}Q${pt([x + q, y + q])} ${pt([x, y + v])}Q${pt([x - q, y + q])} ${pt([x - r, y])}Q${pt([x - q, y - q])} ${pt([x, y - v])}Z`
}

/** A color on the GOLD ramp, 0 deepest to 1 brightest. */
function gold(t: number) {
  const at = Math.min(1, Math.max(0, t)) * (GOLD.length - 1)
  const i = Math.min(GOLD.length - 2, Math.floor(at))
  const f = at - i
  const [a, b] = [GOLD[i], GOLD[i + 1]].map((c) => [1, 3, 5].map((k) => parseInt(c.slice(k, k + 2), 16)))
  return `#${a.map((c, k) => Math.round(c + (b[k] - c) * f).toString(16).padStart(2, '0')).join('')}`
}

/**
 * The star's eight faces, two to a point, one either side of its ridge: each
 * runs from the star's middle out to a tip and back along the edge to the
 * inner corner beside it, and takes the shade its slope turns to the light.
 */
function starFaces({ x, y, r, waist, stretch, rise }: typeof STAR) {
  const q = r * waist
  const v = r * stretch
  const tips: Point[] = [[x, y - v], [x + r, y], [x, y + v], [x - r, y]]
  const bends: Point[] = [[x + q, y - q], [x + q, y + q], [x - q, y + q], [x - q, y - q]]
  const length = Math.hypot(...LIGHT)
  const light = LIGHT.map((l) => l / length)
  const facing = ([ax, ay]: Point, [bx, by]: Point) => {
    // The face's three corners: the middle, raised, and two on the brim.
    const [ux, uy, uz] = [ax - x, ay - y, -r * rise]
    const [vx, vy, vz] = [bx - x, by - y, -r * rise]
    let [nx, ny, nz] = [uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx]
    if (nz < 0) [nx, ny, nz] = [-nx, -ny, -nz]
    const size = Math.hypot(nx, ny, nz)
    return (nx * light[0] + ny * light[1] + nz * light[2]) / size
  }
  const faces: { d: string; lit: number }[] = []
  for (let k = 0; k < 4; k++) {
    const [a, bend, b] = [tips[k], bends[k], tips[(k + 1) % 4]]
    const corner: Point = [(a[0] + 2 * bend[0] + b[0]) / 4, (a[1] + 2 * bend[1] + b[1]) / 4]
    const near: Point = [(a[0] + bend[0]) / 2, (a[1] + bend[1]) / 2]
    const far: Point = [(bend[0] + b[0]) / 2, (bend[1] + b[1]) / 2]
    faces.push({ d: `M${pt([x, y])}L${pt(a)}Q${pt(near)} ${pt(corner)}Z`, lit: facing(a, corner) })
    faces.push({ d: `M${pt([x, y])}L${pt(corner)}Q${pt(far)} ${pt(b)}Z`, lit: facing(corner, b) })
  }
  const lits = faces.map((f) => f.lit)
  const [low, high] = [Math.min(...lits), Math.max(...lits)]
  return faces.map(({ d, lit }) => `<path d="${d}" fill="${gold(0.08 + (0.8 * (lit - low)) / (high - low))}"/>`).join('')
}

/** The icon's rounded square, so the brim's shadow falls only on the icon. */
const ICON = '<rect x="13" y="11" width="102" height="102" rx="32"/>'

const VIEW = 'viewBox="-8 -32 152 120" xmlns="http://www.w3.org/2000/svg" focusable="false"'

const at = ([[x0, y0], [cx, cy], [x1, y1]]: Curve, t: number) => [
  (1 - t) ** 2 * x0 + 2 * (1 - t) * t * cx + t ** 2 * x1,
  (1 - t) ** 2 * y0 + 2 * (1 - t) * t * cy + t ** 2 * y1,
]
const circle = (x: number, y: number, r: number) => `<circle cx="${+x.toFixed(1)}" cy="${+y.toFixed(1)}" r="${r}"/>`

/** An edge of the brim: a curve, or where along a longer line each fraction of its length falls (`along`). */
type Edge = Curve | ((t: number) => number[])
const point = (edge: Edge, t: number) => (typeof edge === 'function' ? edge(t) : at(edge, t))

/** Tufts of fur along an edge of the brim, uneven in size and place, so it reads as fur rather than a smooth band. */
function tufts(edge: Edge, count: number, size: number) {
  let out = ''
  for (let i = 0; i < count; i++) {
    const [x, y] = point(edge, (i + 0.5 + ((i * 7) % 5) * 0.08 - 0.16) / count)
    out += circle(x, y + (((i * 5) % 3) - 1) * 0.45, +(size + ((i * 3) % 4) * 0.3).toFixed(1))
  }
  return out
}

const FUR = tufts(TOP, 24, 2.4) + tufts(BOTTOM, 22, 2.2)

/**
 * The hat slouched, for the large icon: worn raised, so the V and the icon's
 * own star show below it, with no star of its own. The brim is drawn where it
 * lies, in the icon's own coordinates: a soft band resting on the icon's
 * top-left corner and curling down over it, then running down across the top
 * to sit low over the right corner, so the hat slouches to the right. The
 * crown's outline is drawn there too: it rises from behind the brim, and on
 * the right it folds over into the tip and runs down behind the brim's end.
 * The tip, and the light and folds in the crown's cloth, are the plain hat's,
 * tipped `slouch` degrees about `pivot` and raised `lift`, and the tip swings
 * back out from `tipRoot` so it hangs beside the icon, not behind it.
 */
const SLOUCH = {
  pivot: [64, 30] as Point,
  tipRoot: [99, 6] as Point,
  // The brim's edges, left to right along the top and back along the bottom.
  top: [[6.5, 17.5], [10, 9.5], [16, 3], [24.5, -1.8], [34, -3.2], [46.4, -1.8], [61.1, 2.5], [74.3, 6], [85.9, 9], [96, 11.8], [104.5, 15.2], [111.4, 20], [116.8, 26], [120.6, 32.3]] as Point[],
  bottom: [[113.5, 50.5], [109.4, 45.5], [103.8, 40.5], [96.8, 36.5], [88.4, 33], [78.6, 29.5], [67.4, 25.5], [54.7, 21.3], [44, 18.6], [34, 17.4], [26, 18.6], [20, 22], [16, 26.5], [13.6, 31]] as Point[],
  // Where the band folds over the icon's corners, as fractions along it.
  bends: [0.1, 0.86],
  crown: 'M12 12C12.6 9 14.3 2.5 15.1-.4C19.4-15.8 35.4-28.8 54.7-32.9C67.7-36.2 85.7-34.5 99-29.6C104-24.4 103.3-16.4 103.6-8.2C112.5 5 119 17 123 28.5C123.8 31 123.5 35 121 40L64 32L28 26Z',
}

/** The cubic segments of a smooth line through these points (Catmull-Rom). */
function spline(points: readonly Point[]) {
  const n = points.length - 1
  return Array.from({ length: n }, (_, i) => {
    const [a, b, c, d] = [points[Math.max(0, i - 1)], points[i], points[i + 1], points[Math.min(n, i + 2)]]
    return [b, [b[0] + (c[0] - a[0]) / 6, b[1] + (c[1] - a[1]) / 6], [c[0] - (d[0] - b[0]) / 6, c[1] - (d[1] - b[1]) / 6], c] as Point[]
  })
}

/** A smooth line through these points, from the first, as path segments. */
const smooth = (points: readonly Point[]) => spline(points).map(([, c1, c2, to]) => `C${pt(c1)} ${pt(c2)} ${pt(to)}`).join('')

/** Where along a smooth line through these points each fraction of its length falls. */
function along(points: readonly Point[]) {
  const dense: Point[] = [points[0]]
  for (const [p, c1, c2, q] of spline(points)) {
    for (let s = 1; s <= 12; s++) {
      const u = s / 12
      const k = [(1 - u) ** 3, 3 * (1 - u) ** 2 * u, 3 * (1 - u) * u ** 2, u ** 3]
      dense.push([0, 1].map((j) => k[0] * p[j] + k[1] * c1[j] + k[2] * c2[j] + k[3] * q[j]) as unknown as Point)
    }
  }
  const lengths = [0]
  for (let i = 1; i < dense.length; i++) lengths.push(lengths[i - 1] + Math.hypot(dense[i][0] - dense[i - 1][0], dense[i][1] - dense[i - 1][1]))
  return (t: number) => {
    const goal = Math.min(1, Math.max(0, t)) * lengths[lengths.length - 1]
    let i = 1
    while (i < lengths.length - 1 && lengths[i] < goal) i++
    const f = (goal - lengths[i - 1]) / (lengths[i] - lengths[i - 1] || 1)
    return [0, 1].map((j) => dense[i - 1][j] + (dense[i][j] - dense[i - 1][j]) * f)
  }
}

/** The slouched brim as one shape: along the top, round the right end, back along the bottom and round the left end, each end rounded out the way its edges run. */
function drapedBrim(top: readonly Point[], bottom: readonly Point[]) {
  const out = (end: Point, from: Point, k: number): Point => {
    const l = Math.hypot(end[0] - from[0], end[1] - from[1])
    return [end[0] + ((end[0] - from[0]) / l) * k, end[1] + ((end[1] - from[1]) / l) * k]
  }
  const [t0, t1, tn, tm] = [top[0], top[1], top[top.length - 1], top[top.length - 2]]
  const [b0, b1, bn, bm] = [bottom[0], bottom[1], bottom[bottom.length - 1], bottom[bottom.length - 2]]
  return `M${pt(t0)}${smooth(top)}C${pt(out(tn, tm, 6))} ${pt(out(b0, b1, 7))} ${pt(b0)}${smooth(bottom)}C${pt(out(bn, bm, 8))} ${pt(out(t0, t1, 8))} ${pt(t0)}Z`
}

/** The pompom: a ball of fur with a tufted edge. */
function pompom([x, y]: Point, r = 10.5) {
  let out = circle(x, y, r)
  for (let i = 0; i < 7; i++) {
    const a = 0.4 + (i * Math.PI * 2) / 7
    out += circle(x + Math.cos(a) * r * 0.72, y + Math.sin(a) * r * 0.72, +(r * 0.42).toFixed(1))
  }
  return out
}

/**
 * Soft folds in the crown, where the cloth gathers as the tip falls back: a
 * shadow in each, with the light catching the cloth beside it.
 */
const FOLDS = [
  'M66 28C69 16 75 5 86-6C88-9 90-11 92-12C86-2 80 9 74 28Z',
  'M38 28C40 19 44 11 51 4C47 13 45 20 45 28Z',
]

/**
 * The fur in clumps, as plush is up close: two rows along the brim, each
 * clump lit on its top left and shaded below and to the right, where the next
 * one tucks under it. Soft shapes, blurred, so they read as shading.
 */
function clumps(top: Edge = TOP, bottom: Edge = BOTTOM) {
  let shade = ''
  let light = ''
  for (const [row, count, offset] of [[0.3, 13, 0], [0.7, 12, 0.5]] as const) {
    for (let i = 0; i < count; i++) {
      const t = (i + 0.5 + offset - 0.25 + ((i * 7) % 5) * 0.06) / count
      const [tx, ty] = point(top, t)
      const [bx, by] = point(bottom, 1 - t)
      const [x, y] = [tx + (bx - tx) * row, ty + (by - ty) * row]
      const w = +(110 / count / 2 + ((i * 3) % 4) * 0.5).toFixed(1)
      shade += `<ellipse cx="${num(x + w * 0.45)}" cy="${num(y + 3.6)}" rx="${w}" ry="2.6"/>`
      light += `<ellipse cx="${num(x - w * 0.25)}" cy="${num(y - 1.8)}" rx="${num(w * 0.6)}" ry="2"/>`
    }
  }
  return `<g filter="url(#vela-hat-clump)"><g fill="#7d8ea6" fill-opacity=".42">${shade}</g><g fill="#fff" fill-opacity=".8">${light}</g></g>`
}

/** The pompom's clumps, the same way: lit on the top left, shaded below. */
function pomClumps([x, y]: Point, r = 10.5) {
  let out = ''
  for (let i = 0; i < 6; i++) {
    const a = 0.9 + (i * Math.PI * 2) / 6
    const [cx, cy] = [x + Math.cos(a) * r * 0.45, y + Math.sin(a) * r * 0.45]
    out += `<ellipse cx="${num(cx + 1.4)}" cy="${num(cy + 2)}" rx="${num(r * 0.36)}" ry="${num(r * 0.24)}" fill="#7d8ea6" fill-opacity=".4"/><ellipse cx="${num(cx - 1)}" cy="${num(cy - 1.4)}" rx="${num(r * 0.26)}" ry="${num(r * 0.18)}" fill="#fff" fill-opacity=".75"/>`
  }
  return `<g filter="url(#vela-hat-clump)">${out}</g>`
}

/** The large hat's filters: fluffed fur, velvet cloth, and soft shading. */
const DETAIL = `<clipPath id="vela-hat-pom-clip">${pompom(POM)}</clipPath>
<filter id="vela-hat-fluff" x="-20" y="-40" width="180" height="140" filterUnits="userSpaceOnUse">
<feTurbulence type="fractalNoise" baseFrequency=".3" numOctaves="2" seed="7" result="clumps"/>
<feDisplacementMap in="SourceGraphic" in2="clumps" scale="2.6" xChannelSelector="R" yChannelSelector="G" result="fur"/>
<feTurbulence type="fractalNoise" baseFrequency=".85" numOctaves="3" seed="3" result="fine"/>
<feColorMatrix in="fine" type="matrix" values="0 0 0 0 .36  0 0 0 0 .44  0 0 0 0 .56  .9 0 0 0 -.37"/>
<feGaussianBlur stdDeviation=".35" result="flecks"/>
<feComposite in="flecks" in2="fur" operator="in" result="shade"/>
<feMerge><feMergeNode in="fur"/><feMergeNode in="shade"/></feMerge>
</filter>
<filter id="vela-hat-velvet" x="-20" y="-40" width="180" height="140" filterUnits="userSpaceOnUse">
<feTurbulence type="fractalNoise" baseFrequency=".8 .4" numOctaves="2" seed="11"/>
<feColorMatrix type="matrix" values="0 0 0 0 .2  0 0 0 0 0  0 0 0 0 .03  .8 0 0 0 -.33"/>
<feGaussianBlur stdDeviation=".3" result="nap"/>
<feComposite in="nap" in2="SourceGraphic" operator="in" result="shade"/>
<feMerge><feMergeNode in="SourceGraphic"/><feMergeNode in="shade"/></feMerge>
</filter>
<filter id="vela-hat-clump" x="-20" y="-40" width="180" height="140" filterUnits="userSpaceOnUse"><feGaussianBlur stdDeviation="1.2"/></filter>
<filter id="vela-hat-crease" x="-20" y="-40" width="180" height="140" filterUnits="userSpaceOnUse"><feGaussianBlur stdDeviation="1.6"/></filter>`

/**
 * The hat in its two layers: `back` goes under the icon and `front` over it,
 * using the gradients `back` defines. The tip is shaded round: darker where
 * it folds and where it turns away to the right, with a soft sheen down it,
 * and the icon's own shadow on it beside the icon's edge. The star on the
 * brim is lit from the top left, as the fur is, and sits in a soft shadow of
 * its own on the fur. With `detail`, for a large icon, the fur is fluffed and
 * in clumps, as plush is up close, and the cloth has a velvet grain and folds
 * in the crown. `id` starts the ids of its gradients, clips and filters, so
 * two hats can share a page. `lift` raises the hat that many points up the
 * icon, so it sits higher, while the brim's shadow and the icon's shadow on
 * the tip stay on the icon. `starSize` is the brim star's radius, and 0
 * leaves the star off: the large icon's own star shows below a raised brim.
 * `slouch` slouches the hat to the right (SLOUCH), its tip and its cloth's
 * light tipped that many degrees, and `tipSwing` swings the tip back out by
 * that many. Slouched, the hat has no star, and its crown goes under the icon
 * with the tip, so only the brim is in front of the icon.
 */
export function santaHat({ detail = false, id = 'vela-hat', lift = 0, starSize = STAR.r, slouch = 0, tipSwing = 0 } = {}): { back: string; front: string } {
  const velvet = detail ? ' filter="url(#vela-hat-velvet)"' : ''
  const fluff = detail ? ' filter="url(#vela-hat-fluff)"' : ''
  const tip = TIP
  const [px, py] = POM
  const shape = { ...STAR, r: slouch ? 0 : starSize }
  const star = starPath(shape)
  const { x: sx, y: sy, r: sr } = shape
  const [top, bottom]: Edge[] = slouch ? [along(SLOUCH.top), along(SLOUCH.bottom)] : [TOP, BOTTOM]
  const brim = slouch ? drapedBrim(SLOUCH.top, SLOUCH.bottom) : BRIM
  const crown = slouch ? SLOUCH.crown : CROWN
  const fur = slouch ? tufts(top, 28, 2.4) + tufts(bottom, 26, 2.2) : FUR
  // Where the hat goes on the icon, and back: the brim's shadow and the
  // icon's own shadow on the tip are placed on the icon, not on the hat.
  const place = [lift ? `translate(0 ${-lift})` : '', slouch ? `rotate(${slouch} ${pt(SLOUCH.pivot)})` : ''].filter(Boolean).join(' ')
  const raised = place ? ` transform="${place}"` : ''
  // The slouched brim is drawn where it lies (SLOUCH), so only the plain one moves.
  const brimPlace = slouch ? '' : place
  const brimRaised = brimPlace ? ` transform="${brimPlace}"` : ''
  const swing = tipSwing ? ` transform="rotate(${-tipSwing} ${pt(SLOUCH.tipRoot)})"` : ''
  // From the tip's own coordinates back to the icon's, shifted the way a
  // shadow falls, for shadows cast on the tip by the icon and the brim.
  const unplace = (dx: number, dy: number) => [tipSwing ? `rotate(${tipSwing} ${pt(SLOUCH.tipRoot)})` : '', slouch ? `rotate(${-slouch} ${pt(SLOUCH.pivot)})` : '', `translate(${dx} ${dy + lift})`].filter(Boolean).join(' ')
  // The slouched brim's own shadow on the tip, beside its right end.
  const tipShade = !slouch ? '' : `<g transform="${unplace(1.5, 3)}" fill="#2a0207" fill-opacity=".55" filter="url(#vela-hat-tuck)"><path d="${brim}"/>${fur}</g>\n`
  // Where the slouched brim bends over the icon's corners, a soft shadow
  // across the fur shows each fold.
  const fold = !slouch || !detail ? '' : SLOUCH.bends.map((f) => {
    const [ax, ay] = point(top, f)
    const [bx, by] = point(bottom, 1 - f)
    const angle = (Math.atan2(by - ay, bx - ax) * 180) / Math.PI - 90
    const [cx, cy] = [(ax + bx) / 2, (ay + by) / 2]
    return `<g clip-path="url(#vela-hat-brim)"><ellipse cx="${num(cx + 1.5)}" cy="${num(cy)}" rx="2.6" ry="${num(Math.hypot(bx - ax, by - ay) / 2 + 2)}" transform="rotate(${num(angle)} ${num(cx)} ${num(cy)})" fill="#6f8197" fill-opacity=".28" filter="url(#vela-hat-crease)"/></g>\n`
  }).join('')
  // The crown's cloth: the light on it, its folds, and the shade where it
  // folds over into the tip and where it meets the brim.
  const cloth = `<ellipse cx="44" cy="0" rx="22" ry="7" transform="rotate(-32 44 0)" fill="url(#vela-hat-sheen)"/>
${detail ? FOLDS.map((d) => `<path d="${d}" transform="translate(-2.2 .4)" fill="#ff8a8c" fill-opacity=".22" filter="url(#vela-hat-crease)"/><path d="${d}" fill="#3d0208" fill-opacity=".42" filter="url(#vela-hat-crease)"/>`).join('') : ''}
<rect x="0" y="-40" width="130" height="80" fill="url(#vela-hat-fold)"/>
<rect x="0" y="0" width="130" height="40" fill="url(#vela-hat-base)"/>`
  // The plain hat's crown is in front of the icon, with the brim. The slouched
  // hat's is behind it, with the tip: under the icon, which hides it where the
  // hat goes over the icon's edges, and under the brim, which shades it where
  // it tucks in under the fur, in a soft shadow close to the fur and a wider,
  // fainter one above. The cloth darkens as it turns away behind, toward the
  // icon's top-right corner and the tip.
  const frontCrown = slouch ? '' : `<g${velvet}>
<path d="${crown}" fill="url(#vela-hat-red)"/>
<g clip-path="url(#vela-hat-crown)">
${cloth}
</g>
</g>
`
  const backCrown = !slouch ? '' : `<g filter="url(#vela-hat-lift)">
<g${velvet}>
<g clip-path="url(#vela-hat-crown)">
<g${raised}>
<rect x="-20" y="-60" width="180" height="150" fill="url(#vela-hat-red)"/>
${cloth}
</g>
<rect x="-10" y="-40" width="150" height="90" fill="url(#vela-hat-behind)"/>
<g fill="#2a0207"><path d="${brim}" fill-opacity=".38" filter="url(#vela-hat-shade)"/><g fill-opacity=".62" filter="url(#vela-hat-tuck)"><path d="${brim}"/>${fur}</g></g>
</g>
</g>
</g>
`
  const slouchDefs = !slouch ? '' : `<radialGradient id="vela-hat-behind" cx="117" cy="24" r="30" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#2e0207" stop-opacity=".6"/><stop offset="1" stop-color="#2e0207" stop-opacity="0"/></radialGradient>
<linearGradient id="vela-hat-fur-draped" x1="0" y1="-2" x2="0" y2="54" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#fff"/><stop offset=".4" stop-color="#f3f6f9"/><stop offset=".75" stop-color="#cfd8e2"/><stop offset="1" stop-color="#a8b5c4"/></linearGradient>
<filter id="vela-hat-tuck" x="-20" y="-40" width="180" height="140" filterUnits="userSpaceOnUse"><feGaussianBlur stdDeviation="1.8"/></filter>
<filter id="vela-hat-shade" x="-20" y="-40" width="180" height="140" filterUnits="userSpaceOnUse"><feGaussianBlur stdDeviation="5"/></filter>
`
  const back = `<svg class="holiday-hat__back" ${VIEW}>
<defs>
<linearGradient id="vela-hat-red" x1="18" y1="-16" x2="112" y2="34" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#f45d61"/><stop offset=".42" stop-color="#d72d36"/><stop offset=".8" stop-color="#a3141e"/><stop offset="1" stop-color="#7e0b14"/></linearGradient>
<radialGradient id="vela-hat-sheen"><stop offset="0" stop-color="#fff" stop-opacity=".42"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient>
<radialGradient id="vela-hat-fold" cx="103" cy="-4" r="18" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#42030a" stop-opacity=".45"/><stop offset="1" stop-color="#42030a" stop-opacity="0"/></radialGradient>
<linearGradient id="vela-hat-base" x1="0" y1="8" x2="0" y2="28" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#3d0208" stop-opacity="0"/><stop offset="1" stop-color="#3d0208" stop-opacity=".55"/></linearGradient>
<linearGradient id="vela-hat-tip" x1="92" y1="-22" x2="${px + 4}" y2="${py}" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#c92f39"/><stop offset="1" stop-color="#7a0b14"/></linearGradient>
<radialGradient id="vela-hat-tip-shade" cx="102" cy="0" r="16" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#4a0610" stop-opacity=".45"/><stop offset="1" stop-color="#4a0610" stop-opacity="0"/></radialGradient>
<linearGradient id="vela-hat-tip-turn" x1="${px - 6}" y1="0" x2="${px + 15}" y2="0" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#3d0208" stop-opacity="0"/><stop offset="1" stop-color="#3d0208" stop-opacity=".5"/></linearGradient>
<linearGradient id="vela-hat-fur" x1="0" y1="15" x2="0" y2="56" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#fff"/><stop offset=".4" stop-color="#f3f6f9"/><stop offset=".75" stop-color="#cfd8e2"/><stop offset="1" stop-color="#a8b5c4"/></linearGradient>
<linearGradient id="vela-hat-wrap" x1="3" y1="0" x2="125" y2="0" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#6f8197" stop-opacity=".5"/><stop offset=".14" stop-color="#6f8197" stop-opacity="0"/><stop offset=".72" stop-color="#5f7188" stop-opacity="0"/><stop offset="1" stop-color="#5f7188" stop-opacity=".6"/></linearGradient>
<radialGradient id="vela-hat-pom" cx="${px - 4}" cy="${py - 5}" r="17" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#fff"/><stop offset=".45" stop-color="#f1f4f8"/><stop offset="1" stop-color="#a9b6c5"/></radialGradient>
<clipPath id="vela-hat-crown"><path d="${crown}"/></clipPath>
<clipPath id="vela-hat-brim"><path d="${brim}"/>${fur}</clipPath>
<clipPath id="vela-hat-icon">${ICON}</clipPath>
<clipPath id="vela-hat-tip-clip"><path d="${tip}"/></clipPath>
<filter id="vela-hat-lift" x="-20" y="-40" width="180" height="140" filterUnits="userSpaceOnUse"><feDropShadow dx="0" dy="1.5" stdDeviation="1.6" flood-color="#0b1020" flood-opacity=".35"/></filter>
<filter id="vela-hat-blur" x="-20" y="-40" width="180" height="140" filterUnits="userSpaceOnUse"><feGaussianBlur stdDeviation="3"/></filter>
<radialGradient id="vela-hat-star-glint" cx="${num(sx - sr * 0.1)}" cy="${num(sy - sr * 0.14)}" r="${num(sr * 0.42)}" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#fffbea" stop-opacity=".95"/><stop offset=".35" stop-color="#fff6cf" stop-opacity=".5"/><stop offset="1" stop-color="#fff6cf" stop-opacity="0"/></radialGradient>
<linearGradient id="vela-hat-star-depth" x1="${num(sx - sr)}" y1="${num(sy - sr)}" x2="${num(sx + sr)}" y2="${num(sy + sr * 1.2)}" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#fff3c0" stop-opacity=".18"/><stop offset=".5" stop-color="#fff3c0" stop-opacity="0"/><stop offset="1" stop-color="#4a2200" stop-opacity=".28"/></linearGradient>
<clipPath id="vela-hat-star-clip"><path d="${star}"/></clipPath>
${detail ? DETAIL : ''}
${slouchDefs}<filter id="vela-hat-star-soft" x="${sx - 20}" y="${sy - 20}" width="40" height="40" filterUnits="userSpaceOnUse"><feGaussianBlur stdDeviation="1.1"/></filter>
</defs>
<g${raised}>
<g filter="url(#vela-hat-lift)">
${tipSwing ? `<g${swing}>\n` : ''}<g${velvet}>
<path d="${tip}" fill="url(#vela-hat-tip)"/>
<g clip-path="url(#vela-hat-tip-clip)">
<rect x="60" y="-40" width="100" height="130" fill="url(#vela-hat-tip-shade)"/>
<rect x="60" y="-40" width="100" height="130" fill="url(#vela-hat-tip-turn)"/>
<ellipse cx="${px - 3}" cy="${(py + 8) / 2}" rx="4.5" ry="${(py - 8) / 2.6}" transform="rotate(-6 ${px - 3} ${(py + 8) / 2})" fill="url(#vela-hat-sheen)"/>
<g transform="${unplace(3, 2)}" fill="#02040a" fill-opacity=".55" filter="url(#vela-hat-blur)">${ICON}</g>
${tipShade}</g>
</g>
<g${fluff}><g fill="url(#vela-hat-pom)">${pompom(POM)}</g>${detail ? `<g clip-path="url(#vela-hat-pom-clip)">${pomClumps(POM)}</g>` : ''}</g>
${tipSwing ? '</g>\n' : ''}</g>
</g>
${backCrown}</svg>`
  const front = `<svg class="holiday-hat__front" ${VIEW}>
<g clip-path="url(#vela-hat-icon)"><path d="${brim}" transform="translate(0 6)${brimPlace ? ` ${brimPlace}` : ''}" fill="#02040a" fill-opacity=".7" filter="url(#vela-hat-blur)"/></g>
<g${brimRaised}>
<g filter="url(#vela-hat-lift)">
${frontCrown}<g${fluff}><g fill="url(#vela-hat-fur${slouch ? '-draped' : ''})"><path d="${brim}"/>${fur}</g>${detail ? `<g clip-path="url(#vela-hat-brim)">${clumps(top, bottom)}</g>` : ''}</g>
${fold}${shape.r > 0 ? `<path d="${star}" transform="translate(.9 1.9)" fill="#3c4658" fill-opacity=".55" filter="url(#vela-hat-star-soft)"/>
${starFaces(shape)}
<g clip-path="url(#vela-hat-star-clip)"><rect x="${sx - 20}" y="${sy - 20}" width="40" height="40" fill="url(#vela-hat-star-depth)"/><circle cx="${num(sx - sr * 0.1)}" cy="${num(sy - sr * 0.14)}" r="${num(sr * 0.42)}" fill="url(#vela-hat-star-glint)"/></g>` : ''}
<rect ${slouch ? 'x="-10" y="-10" width="150" height="70"' : 'x="0" y="10" width="130" height="60"'} fill="url(#vela-hat-wrap)" clip-path="url(#vela-hat-brim)"/>
</g>
</g>
</svg>`
  const own = (svg: string) => (id === 'vela-hat' ? svg : svg.replaceAll('vela-hat-', `${id}-`))
  return { back: own(back), front: own(front) }
}
