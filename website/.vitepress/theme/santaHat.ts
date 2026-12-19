// A Santa hat for the Vela icon in the nav bar (HolidayHat.vue), in the app's
// illustration style: shaded and lit from the top left, with no outlines.
// The icon wears it: the fur brim wraps the icon's top, in front of it, and
// the tip flops back and down to the right, behind it and out past its edge.
// So the hat is two pictures, one under the icon and one over it (vela.css,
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
 * The icon's star, moved onto the front of the brim, over the place on the
 * icon where the brim covers it: the four-point star of the site's own mark
 * (public/favicon.svg, the icon's star made fuller to hold its shape when
 * small), centered on the V's axis and on the band of fur, nearly twice the
 * size of the icon's own so it still reads as a star at the nav bar's size.
 * It takes the deep blues the icon gives its star on a light ground (the
 * Paper Dock icon, and the favicon on light tabs), since white would vanish
 * on the fur, lit like the fur, from the top left.
 */
const STAR = { x: 64, y: 37, r: 10, waist: 0.28, stretch: 1.15, lit: '#1A6FB8', deep: '#0A3E7A' }

function starPath({ x, y, r, waist, stretch }: typeof STAR) {
  const q = r * waist
  const v = r * stretch
  const n = (value: number) => +value.toFixed(2)
  return `M${n(x)} ${n(y - v)}Q${n(x + q)} ${n(y - q)} ${n(x + r)} ${n(y)}Q${n(x + q)} ${n(y + q)} ${n(x)} ${n(y + v)}Q${n(x - q)} ${n(y + q)} ${n(x - r)} ${n(y)}Q${n(x - q)} ${n(y - q)} ${n(x)} ${n(y - v)}Z`
}

/** The icon's rounded square, so the brim's shadow falls only on the icon. */
const ICON = '<rect x="13" y="11" width="102" height="102" rx="32"/>'

const VIEW = 'viewBox="-8 -32 152 120" xmlns="http://www.w3.org/2000/svg" focusable="false"'

const at = ([[x0, y0], [cx, cy], [x1, y1]]: Curve, t: number) => [
  (1 - t) ** 2 * x0 + 2 * (1 - t) * t * cx + t ** 2 * x1,
  (1 - t) ** 2 * y0 + 2 * (1 - t) * t * cy + t ** 2 * y1,
]
const circle = (x: number, y: number, r: number) => `<circle cx="${+x.toFixed(1)}" cy="${+y.toFixed(1)}" r="${r}"/>`

/** Tufts of fur along an edge of the brim, uneven in size and place, so it reads as fur rather than a smooth band. */
function tufts(edge: Curve, count: number, size: number) {
  let out = ''
  for (let i = 0; i < count; i++) {
    const [x, y] = at(edge, (i + 0.5 + ((i * 7) % 5) * 0.08 - 0.16) / count)
    out += circle(x, y + (((i * 5) % 3) - 1) * 0.45, +(size + ((i * 3) % 4) * 0.3).toFixed(1))
  }
  return out
}

const FUR = tufts(TOP, 24, 2.4) + tufts(BOTTOM, 22, 2.2)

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
 * The hat in its two layers: `back` goes under the icon and `front` over it,
 * using the gradients `back` defines. The tip is shaded round: darker where
 * it folds and where it turns away to the right, with a soft sheen down it,
 * and the icon's own shadow on it beside the icon's edge. The star on the
 * brim is lit from the top left, as the fur is, and sits in a soft shadow of
 * its own on the fur.
 */
export function santaHat(): { back: string; front: string } {
  const tip = TIP
  const [px, py] = POM
  const star = starPath(STAR)
  const { x: sx, y: sy, r: sr, stretch } = STAR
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
<clipPath id="vela-hat-crown"><path d="${CROWN}"/></clipPath>
<clipPath id="vela-hat-brim"><path d="${BRIM}"/>${FUR}</clipPath>
<clipPath id="vela-hat-icon">${ICON}</clipPath>
<clipPath id="vela-hat-tip-clip"><path d="${tip}"/></clipPath>
<filter id="vela-hat-lift" x="-20" y="-40" width="180" height="140" filterUnits="userSpaceOnUse"><feDropShadow dx="0" dy="1.5" stdDeviation="1.6" flood-color="#0b1020" flood-opacity=".35"/></filter>
<filter id="vela-hat-blur" x="-20" y="-40" width="180" height="140" filterUnits="userSpaceOnUse"><feGaussianBlur stdDeviation="3"/></filter>
<radialGradient id="vela-hat-star" cx="${+(sx - sr * 0.4).toFixed(2)}" cy="${+(sy - sr * stretch * 0.5).toFixed(2)}" r="${+(sr * stretch * 1.7).toFixed(2)}" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="${STAR.lit}"/><stop offset=".45" stop-color="${STAR.lit}"/><stop offset="1" stop-color="${STAR.deep}"/></radialGradient>
<filter id="vela-hat-star-soft" x="${sx - 20}" y="${sy - 20}" width="40" height="40" filterUnits="userSpaceOnUse"><feGaussianBlur stdDeviation=".8"/></filter>
</defs>
<g filter="url(#vela-hat-lift)">
<path d="${tip}" fill="url(#vela-hat-tip)"/>
<g clip-path="url(#vela-hat-tip-clip)">
<rect x="60" y="-40" width="100" height="130" fill="url(#vela-hat-tip-shade)"/>
<rect x="60" y="-40" width="100" height="130" fill="url(#vela-hat-tip-turn)"/>
<ellipse cx="${px - 3}" cy="${(py + 8) / 2}" rx="4.5" ry="${(py - 8) / 2.6}" transform="rotate(-6 ${px - 3} ${(py + 8) / 2})" fill="url(#vela-hat-sheen)"/>
<g transform="translate(3 2)" fill="#02040a" fill-opacity=".55" filter="url(#vela-hat-blur)">${ICON}</g>
</g>
<g fill="url(#vela-hat-pom)">${pompom(POM)}</g>
</g>
</svg>`
  const front = `<svg class="holiday-hat__front" ${VIEW}>
<g clip-path="url(#vela-hat-icon)"><path d="${BRIM}" transform="translate(0 6)" fill="#02040a" fill-opacity=".7" filter="url(#vela-hat-blur)"/></g>
<g filter="url(#vela-hat-lift)">
<path d="${CROWN}" fill="url(#vela-hat-red)"/>
<g clip-path="url(#vela-hat-crown)">
<ellipse cx="44" cy="0" rx="22" ry="7" transform="rotate(-32 44 0)" fill="url(#vela-hat-sheen)"/>
<rect x="0" y="-40" width="130" height="80" fill="url(#vela-hat-fold)"/>
<rect x="0" y="0" width="130" height="40" fill="url(#vela-hat-base)"/>
</g>
<g fill="url(#vela-hat-fur)"><path d="${BRIM}"/>${FUR}</g>
<path d="${star}" transform="translate(.5 1.2)" fill="#4f6178" fill-opacity=".5" filter="url(#vela-hat-star-soft)"/>
<path d="${star}" fill="url(#vela-hat-star)"/>
<rect x="0" y="10" width="130" height="60" fill="url(#vela-hat-wrap)" clip-path="url(#vela-hat-brim)"/>
</g>
</svg>`
  return { back, front }
}
