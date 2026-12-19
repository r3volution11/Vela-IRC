// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Savage
import SwiftUI

/// Santa in his sleigh, pulled by eight reindeer in four pairs: December's
/// visitor to the welcome scene's sky. It's seen small and moving, so it's
/// drawn for its silhouettes, colors and light more than its detail, like
/// the stargazer and the kayaker: each part a material of its own, lit by
/// the scene's moon or sun, a rim of that light on the edges toward it,
/// shadows in the sky's own colors, and no outlines.
///
/// It can be drawn anywhere in the sky, at any size and heading, at any
/// point of the reindeer's gallop, so it can be animated. A frame is about a
/// hundred fills of flat colors and linear gradients, with no blur and
/// nothing cached between frames.
nonisolated struct WelcomeSanta: Equatable, Sendable {
    init() {}

    // MARK: Placing it

    /// Draws the team with its middle at `center`, `length` points from the
    /// back of the sleigh to the lead reindeer's nose, flying along
    /// `heading` (on screen; leftward flips it, so it never flies upside
    /// down). `light` is where the moon or the sun is (the theme says
    /// which), in the same coordinates. `gallopPhase` runs 0 to 1 through
    /// one stride and loops; the sleigh bobs with it.
    func draw<Surface: Painter>(_ g: inout Surface, theme: WelcomeScene, at center: CGPoint, length: CGFloat,
                                heading: CGPoint = CGPoint(x: 1, y: 0), light: CGPoint, gallopPhase: Double) {
        let t = transform(at: center, length: length, heading: heading)
        var linear = t
        linear.tx = 0
        linear.ty = 0
        // Toward the light in the team's own units, and from above more
        // than not: backs and hats catch it, and it doesn't swing round as
        // the team crosses in front of the moon (or the sun).
        let away = light - center, distance = hypot(away.x, away.y)
        var toward = CGPoint(x: 0, y: -0.55)
        if distance > 0.001 {
            toward = toward + away.applying(linear.inverted()).unit * min(1, distance / (0.6 * length))
        }
        var m = g
        m.concatenate(t)
        Self.drawTeam(&m, theme: theme, toward: toward.unit, pointsPerUnit: length / Layout.box.width, phase: gallopPhase - floor(gallopPhase))
    }

    /// From the team's own units (the sleigh at the origin, x forward, y
    /// down) to the screen: for placing things by it, like the streaks it
    /// leaves.
    func transform(at center: CGPoint, length: CGFloat, heading: CGPoint = CGPoint(x: 1, y: 0)) -> CGAffineTransform {
        let box = Layout.box
        let s = length / box.width
        let h = hypot(heading.x, heading.y) < 0.0001 ? CGPoint(x: 1, y: 0) : heading.unit
        let facing: CGFloat = h.x < 0 ? -1 : 1
        let angle = atan2(h.y * facing, h.x * facing)
        return CGAffineTransform(translationX: -box.midX, y: -box.midY)
            .concatenating(CGAffineTransform(scaleX: s * facing, y: s))
            .concatenating(CGAffineTransform(rotationAngle: angle))
            .concatenating(CGAffineTransform(translationX: center.x, y: center.y))
    }

    /// The box the team fills around its middle, flying right at `length`
    /// points, at any point of its stride.
    func bounds(length: CGFloat) -> CGRect {
        let box = Layout.box
        let s = length / box.width
        return CGRect(x: -box.width * s / 2, y: -box.height * s / 2, width: box.width * s, height: box.height * s)
    }

    /// Santa's middle in the team's own units: through
    /// `transform(at:length:heading:)`, where he is on screen (where the
    /// lightspeed streaks might start).
    var santaPoint: CGPoint { CGPoint(x: -0.3, y: -1.0) }

    // MARK: Until the flight stops naming a look

    /// What the flight (`SantaOptions.look`) still passes while
    /// HolidaySanta.swift catches up: there's one team now, and every look
    /// draws it. Goes once nothing names a look.
    struct Look: Equatable, Sendable {
        static let a = Look(), b = Look(), c = Look()
    }

    init(look _: Look) {}

    static func look(from _: [String]) -> Look? { nil }

    // MARK: Layout

    /// How the team is arranged, in Santa's units (about a metre).
    nonisolated enum Layout {
        /// Pairs of reindeer.
        static let pairs = 4
        /// A reindeer's size (1 is life size beside Santa).
        static let deer: CGFloat = 0.80
        /// From one pair's middle to the next, in reindeer lengths.
        static let gap: CGFloat = 2.25
        /// Each pair this much higher than the one behind it.
        static let climb: CGFloat = 0.12
        /// The far reindeer of a pair, from the near one, in its lengths
        /// (y up).
        static let far = CGPoint(x: 0.24, y: 0.03)
        /// The sleigh's far side, from its near side (y up).
        static let depth = CGPoint(x: 0.06, y: 0.08)
        /// The sleigh's hitch, where the traces start (sleigh units, y up).
        static let hitch = CGPoint(x: 1.05, y: 0.30)

        /// Each pair's near reindeer's middle (model units, y down), from
        /// the sleigh to the leaders.
        static let placements: [CGPoint] = (0..<pairs).map { i in
            CGPoint(x: 1.5 + 0.84 * deer + gap * deer * CGFloat(i), y: -(0.62 + climb * CGFloat(i)))
        }

        /// The far reindeer's middle, beside the near one at `c`.
        static func farCenter(_ c: CGPoint) -> CGPoint { c + CGPoint(x: far.x * deer, y: -far.y * deer) }

        /// The drawing's extent in model units (y down), at any point of the
        /// stride.
        static let box: CGRect = {
            // The sleigh, its far side, Santa's hat and the sack.
            var r = CGRect(x: -1.38, y: -2.02, width: 2.86, height: 2.6)
            r = r.union(r.offsetBy(dx: depth.x, dy: -depth.y))
            for c in placements {
                for q in [c, farCenter(c)] {
                    // A reindeer: hind hooves to nose, hooves to antlers.
                    r = r.union(CGRect(x: q.x - 1.36 * deer, y: q.y - 1.7 * deer, width: 2.96 * deer, height: 2.72 * deer))
                }
            }
            return r.insetBy(dx: -0.04, dy: -0.04)
        }()

        /// Where the sleigh and Santa are, and the lead pair (model units).
        static let sleigh = CGRect(x: -1.38, y: -2.02, width: 2.86, height: 2.6)
        static var leaders: CGRect {
            let c = placements[pairs - 1]
            return CGRect(x: c.x - 1.36 * deer, y: c.y - 1.7 * deer, width: 2.96 * deer + far.x * deer, height: 2.72 * deer + far.y * deer)
        }
    }

    /// A reindeer's leg at one point of its stride, in its own units: where
    /// it leaves the body, the knee or hock, the hoof, the cannon's
    /// direction, and the upper leg's angle (degrees forward of down).
    private struct Leg {
        var top, joint, foot, lowDir: CGPoint
        var front: Bool
        var a: Double
    }

    // MARK: Light

    /// The moon's or the sun's light on the team, and the sky's in its
    /// shadows. Unlike the figures on the ground, which take the sky's fill
    /// by multiplying, the team's shadows mix in a blue-violet drawn from
    /// the scene: multiplied by the night's cyan, warm browns, reds and golds
    /// turn khaki and olive, and by day, muddy green.
    private struct Light {
        /// Toward the moon or the sun, in the team's units.
        let toward: CGPoint
        /// The light on the side toward it.
        let key: PaintColor
        /// The sky's color, which fills the shadows.
        let sky: PaintColor
        /// The light itself, on the edges toward it and in highlights.
        let glint: PaintColor
        /// How much of a material's color is left in full shadow, and how
        /// much of the sky's is mixed in there.
        let dim, fill: Double

        init(_ theme: WelcomeScene, toward: CGPoint) {
            self.toward = toward
            let p = WelcomeArt.Palette(theme)
            let violet = PaintColor(red: 0.42, green: 0.34, blue: 0.80)
            if theme.dark {
                // Moonlight: cool and bright on the side toward the moon,
                // with no less red in it than green, so warm colors stay
                // warm rather than going khaki. The shadows are the night's
                // own blue-violet, darker than the sky, so the team reads
                // against it.
                key = PaintColor(red: 0.86, green: 0.86, blue: 0.94)
                sky = theme.bg.mix(with: violet, by: 0.35).atLuma(0.07)
                glint = p.light.mix(with: PaintColor(red: 0.72, green: 0.78, blue: 1), by: 0.4)
                dim = 0.30
                fill = 0.40
            } else {
                // Sunlight: warm on the side toward the sun; the shadows a
                // cool lilac from the day sky, never green.
                key = PaintColor(red: 1, green: 0.95, blue: 0.86).times(1.08)
                sky = theme.bg.mix(with: theme.accent, by: 0.15).mix(with: violet, by: 0.6).atLuma(0.38)
                glint = PaintColor(red: 1, green: 0.96, blue: 0.86)
                dim = 0.42
                fill = 0.30
            }
        }

        /// A material lit to `k`: 0 in full shadow, 1 in full light, past
        /// that toward a highlight.
        func at(_ m: PaintColor, _ k: Double) -> PaintColor {
            let shadow = m.times(dim).mix(with: sky, by: fill)
            let lit = PaintColor(red: min(0.97, m.red * key.red), green: min(0.97, m.green * key.green), blue: min(0.97, m.blue * key.blue))
            return k <= 1 ? shadow.mix(with: lit, by: max(0, k)) : lit.mix(with: glint, by: min(0.6, (k - 1) * 0.8))
        }

        /// The edge of a material where the light catches it.
        func rim(_ m: PaintColor) -> PaintColor { at(m, 1).mix(with: glint, by: 0.45) }

        /// Across a rounded form from its shadow edge `a` to its lit edge
        /// `b`: light bounced from the sky, the core shadow, the base, a
        /// highlight short of the edge.
        func form(_ m: PaintColor, _ a: CGPoint, _ b: CGPoint, lo: Double = 0, hi: Double = 1) -> Paint {
            let ks: [(CGFloat, Double)] = [(0, 0.14), (0.2, 0), (0.5, 0.4), (0.78, 0.78), (0.91, 1), (1, 0.8)]
            return .linearGradient(PaintGradient(stops: ks.map { PaintGradient.Stop(color: at(m, lo + (hi - lo) * $0.1), location: $0.0) }), startPoint: a, endPoint: b)
        }

        /// Shading for a rounded shape, or, given its axis and radius, a
        /// cylinder (lit along its side nearer the light).
        func shade(_ path: Path, _ m: PaintColor, lo: Double = 0, hi: Double = 1, axis: (CGPoint, CGPoint)? = nil, r: CGFloat = 0) -> Paint {
            if let (a, b) = axis {
                var n = (b - a).unit.turned
                if n.x * toward.x + n.y * toward.y < 0 { n = n * -1 }
                let mid = (a + b) * 0.5
                return form(m, mid - n * r, mid + n * r, lo: lo, hi: hi)
            }
            let bb = path.boundingRect, c = CGPoint(x: bb.midX, y: bb.midY)
            let e = (abs(toward.x) * bb.width + abs(toward.y) * bb.height) / 2
            return form(m, c - toward * e, c + toward * e, lo: lo, hi: hi)
        }
    }

    // MARK: Materials

    private static let suit = PaintColor(red: 0.86, green: 0.12, blue: 0.10), fur = PaintColor(red: 0.96, green: 0.95, blue: 0.92)
    private static let skin = PaintColor(red: 0.98, green: 0.72, blue: 0.60), rosy = PaintColor(red: 0.95, green: 0.42, blue: 0.40)
    private static let glove = PaintColor(red: 0.16, green: 0.13, blue: 0.12), belt = PaintColor(red: 0.13, green: 0.11, blue: 0.10)
    private static let gold = PaintColor(red: 0.95, green: 0.74, blue: 0.30), lacquer = PaintColor(red: 0.64, green: 0.07, blue: 0.10)
    private static let sackCloth = PaintColor(red: 0.70, green: 0.52, blue: 0.34), twine = PaintColor(red: 0.42, green: 0.28, blue: 0.17)
    private static let boxBlue = PaintColor(red: 0.20, green: 0.42, blue: 0.80)
    private static let coat = PaintColor(red: 0.56, green: 0.36, blue: 0.21), coatDark = PaintColor(red: 0.36, green: 0.23, blue: 0.14)
    private static let mane = PaintColor(red: 0.84, green: 0.76, blue: 0.65), hoof = PaintColor(red: 0.13, green: 0.11, blue: 0.10)
    private static let antler = PaintColor(red: 0.92, green: 0.83, blue: 0.72), leather = PaintColor(red: 0.74, green: 0.12, blue: 0.12)

    // MARK: Drawing

    private static func drawTeam<Surface: Painter>(_ g: inout Surface, theme: WelcomeScene, toward: CGPoint, pointsPerUnit u: CGFloat, phase: Double) {
        let light = Light(theme, toward: toward)
        let tau = 2 * Double.pi
        let ph = phase * tau

        func paint(_ path: Path, _ m: PaintColor, lo: Double = 0, hi: Double = 1, axis: (CGPoint, CGPoint)? = nil, r: CGFloat = 0) {
            g.fill(path, with: light.shade(path, m, lo: lo, hi: hi, axis: axis, r: r))
        }
        func flat(_ path: Path, _ m: PaintColor, _ k: Double) { g.fill(path, with: .color(light.at(m, k))) }
        /// The light catching the edges of a form that face it: the shape
        /// less a copy of itself moved `w` away from the light. `path` is
        /// one outline (where outlines overlap, the light would show inside).
        func rim(_ path: Path, _ m: PaintColor, _ w: CGFloat, _ o: Double = 0.8) {
            var edge = g
            edge.clip(to: path)
            var cut = Path(path.boundingRect.insetBy(dx: -1, dy: -1))
            cut.addPath(path.offsetBy(dx: -toward.x * w, dy: -toward.y * w))
            edge.fill(cut, with: .color(light.rim(m).opacity(o)), style: FillStyle(eoFill: true))
        }
        /// Thin parts stay at least `points` wide (half-width) on screen, so
        /// they hold together small.
        func thin(_ r: CGFloat, _ points: CGFloat = 0.32) -> CGFloat { max(r, points / u) }
        func disc(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)) }
        func closed(_ q: [CGPoint], smooth: Bool = true) -> Path { SceneShapes.closed(WelcomeSanta.wound(q), smooth: smooth) }

        // MARK: A reindeer

        /// Antlers, in a reindeer's own units (x forward, y up), the same on
        /// every head: a beam swept back, then up and forward, its tines
        /// reaching forward, a broad brow tine over the face.
        let antlers: Path = {
            let k = Layout.deer
            func w(_ r: CGFloat, _ points: CGFloat = 0.32) -> CGFloat { thin(r * k, points) / k }
            func a(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
            var path = WelcomeSanta.ribbon([a(1.02, 0.83), a(0.95, 0.99), a(0.87, 1.15), a(0.85, 1.30), a(0.90, 1.44), a(1.00, 1.52)], w(0.05), w(0.022, 0.26))
            path.addPath(WelcomeSanta.ribbon([a(1.00, 0.89), a(1.08, 0.96), a(1.16, 0.97), a(1.21, 0.93)], w(0.03), w(0.034, 0.26)))
            for tine in [[a(0.90, 1.08), a(1.00, 1.15), a(1.09, 1.18)], [a(0.86, 1.26), a(0.96, 1.34), a(1.03, 1.38)],
                         [a(0.87, 1.19), a(0.79, 1.25), a(0.74, 1.31)], [a(0.89, 1.42), a(0.85, 1.50), a(0.84, 1.56)]] {
                path.addPath(WelcomeSanta.ribbon(tine, w(0.03, 0.28), w(0.016, 0.24)))
            }
            return path
        }()

        /// A reindeer, its middle at `o` (model units), at `phase` of its
        /// stride; `far` for the far one of a pair, in the near one's
        /// shadow. Returns where its traces and reins attach.
        func reindeer(at o: CGPoint, phase: Double, far: Bool) -> (collar: CGPoint, mouth: CGPoint) {
            let k = Layout.deer
            let ph = phase * tau
            // The body rises at full stretch and rocks with the stride.
            let bob = CGFloat(0.035 * cos(ph))
            let pitch = CGFloat(0.05 * cos(ph - 0.6))
            let cp = cos(pitch), sp = sin(pitch)
            // Its own units: x forward, y up, the middle of the body at 0.
            func d(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                let yy = y + bob
                return CGPoint(x: o.x + (x * cp - yy * sp) * k, y: o.y - (x * sp + yy * cp) * k)
            }
            func d(_ q: CGPoint) -> CGPoint { d(q.x, q.y) }
            // The head nods against the stride; the neck bends to follow
            // (behind the shoulders, nothing moves).
            let nod = CGFloat(-0.07 * cos(ph + 0.4))
            func dh(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                let w = min(1, max(0, (x - 0.45) / 0.5)), a = nod * w
                let px: CGFloat = 0.6, py: CGFloat = 0.16, dx = x - px, dy = y - py
                return d(px + dx * cos(a) - dy * sin(a), py + dx * sin(a) + dy * cos(a))
            }
            func shape(_ pts: [(CGFloat, CGFloat)]) -> Path { SceneShapes.closed(pts.map { dh($0.0, $0.1) }) }
            let hi = far ? 0.72 : 1.0

            // Legs: `dir(a)` is `a` degrees forward of straight down. Front
            // legs fold at the knee, back; hind legs at the hock, forward.
            func dir(_ deg: Double) -> CGPoint { let r = deg * .pi / 180; return CGPoint(x: CGFloat(sin(r)), y: CGFloat(-cos(r))) }
            func pose(front: Bool, _ ph: Double) -> Leg {
                let top: CGPoint, a: Double, fold: Double, l1: CGFloat, l2: CGFloat
                if front {
                    top = CGPoint(x: 0.50, y: -0.16)
                    a = 28 + 50 * cos(ph)
                    fold = min(130, max(4, 50 - 72 * sin(ph + 0.5)))
                    l1 = 0.33; l2 = 0.30
                } else {
                    top = CGPoint(x: -0.52, y: -0.10)
                    a = -28 - 46 * cos(ph)
                    fold = min(110, max(8, 34 + 62 * sin(ph - 0.4)))
                    l1 = 0.36; l2 = 0.32
                }
                let joint = top + dir(a) * l1, lowDir = dir(front ? a - fold : a + fold)
                return Leg(top: top, joint: joint, foot: joint + lowDir * l2, lowDir: lowDir, front: front, a: a)
            }
            /// A leg into `legs`: the shoulder or thigh it moves from, the
            /// upper leg, the slim cannon; its broad, split hoof into
            /// `hooves`.
            func leg(_ l: Leg, muscle: Bool, _ legs: inout Path, _ hooves: inout Path) {
                if muscle {
                    legs.addPath(l.front ? SceneShapes.capsule(d(0.47, 0.06), d(l.top + dir(l.a) * 0.11), 0.18 * k, 0.11 * k)
                                         : SceneShapes.capsule(d(-0.50, 0.06), d(l.top + dir(l.a) * 0.13), 0.23 * k, 0.135 * k))
                }
                legs.addPath(SceneShapes.capsule(d(l.top), d(l.joint), (l.front ? 0.105 : 0.13) * k, thin(0.06 * k)))
                legs.addPath(SceneShapes.capsule(d(l.joint), d(l.foot), thin(0.054 * k), thin(0.045 * k)))
                let toe = CGPoint(x: -l.lowDir.y, y: l.lowDir.x)
                let hw = max(0.062, 0.45 / (u * k))
                let pts = [l.foot - toe * (hw * 0.85), l.foot + toe * (hw * 0.9), l.foot + l.lowDir * 0.09 + toe * (hw * 1.3), l.foot + l.lowDir * 0.12 + toe * (hw * 0.2),
                           l.foot + l.lowDir * 0.11 - toe * (hw * 0.8)]
                hooves.addPath(closed(pts.map(d), smooth: false))
            }
            /// The head's own units (as `d`) to the team's: the skull nods
            /// as a whole, the antlers with it.
            let head = CGAffineTransform(translationX: -0.6, y: -0.16)
                .concatenating(CGAffineTransform(rotationAngle: nod))
                .concatenating(CGAffineTransform(translationX: 0.6, y: 0.16 + bob))
                .concatenating(CGAffineTransform(rotationAngle: pitch))
                .concatenating(CGAffineTransform(scaleX: k, y: -k))
                .concatenating(CGAffineTransform(translationX: o.x, y: o.y))

            let frontNear = pose(front: true, ph), frontFar = pose(front: true, ph + 0.45)
            let hindNear = pose(front: false, ph + 0.25), hindFar = pose(front: false, ph + 0.7)
            // The far legs and antlers, in the body's shadow.
            var farLegs = Path(), farHooves = Path(), legs = Path(), hooves = Path()
            leg(frontFar, muscle: false, &farLegs, &farHooves)
            leg(hindFar, muscle: false, &farLegs, &farHooves)
            farLegs.addPath(farHooves)
            flat(farLegs, coatDark, 0.12 * hi)
            flat(antlers.applying(CGAffineTransform(translationX: 0.08, y: 0.03).concatenating(head)), antler, 0.28 * hi)
            // The near legs, then their hooves.
            leg(hindNear, muscle: true, &legs, &hooves)
            leg(frontNear, muscle: true, &legs, &hooves)
            paint(legs, coat.mix(with: coatDark, by: 0.45), lo: 0, hi: 0.85 * hi)
            flat(hooves, hoof, 0.5 * hi)

            // The body, neck and head in one outline: the withers, the back,
            // a round rump, the flank tucked up before the thigh, a deep
            // girth, the chest, the throat, the jaw to the nose, the brow,
            // the crest of the neck.
            let body = shape([(0.30, 0.32), (0.0, 0.26), (-0.35, 0.27), (-0.58, 0.25), (-0.74, 0.16), (-0.82, 0.02), (-0.78, -0.12), (-0.66, -0.24),
                              (-0.50, -0.27), (-0.32, -0.20), (-0.05, -0.24), (0.25, -0.33), (0.46, -0.37), (0.66, -0.28), (0.76, -0.10), (0.83, 0.12),
                              (0.92, 0.38), (1.01, 0.56), (1.14, 0.52), (1.30, 0.46), (1.44, 0.45), (1.505, 0.49), (1.515, 0.58), (1.47, 0.65),
                              (1.36, 0.71), (1.22, 0.79), (1.08, 0.86), (0.95, 0.84), (0.80, 0.74), (0.55, 0.52)])
            let mid = d(0.25, 0.2), reach = (abs(toward.x) * 2.3 + abs(toward.y) * 1.4) * k / 2
            g.fill(body, with: light.form(coat, mid - toward * reach, mid + toward * reach, lo: 0.02, hi: hi))
            if !far { rim(body, coat, thin(0.06 * k, 0.45)) }
            // The pale, shaggy mane under the neck; the eye, when it shows.
            paint(shape([(1.02, 0.62), (0.97, 0.50), (1.00, 0.43), (0.92, 0.35), (0.95, 0.26), (0.86, 0.18), (0.89, 0.08), (0.80, 0.01), (0.81, -0.11),
                         (0.71, -0.06), (0.70, 0.12), (0.78, 0.34), (0.88, 0.52), (0.95, 0.62)]), mane, lo: 0.12, hi: hi * 1.05)
            if u * k > 24 { flat(disc(dh(1.17, 0.70), 0.032 * k), hoof, 0.1) }
            paint(antlers.applying(head), antler, lo: 0.1, hi: hi * 1.1)

            // Harness: a collar hung with gold bells, the girth and its pad.
            var harness = WelcomeSanta.ribbon([dh(0.58, 0.46), dh(0.74, 0.28), dh(0.84, 0.03)], thin(0.06 * k), thin(0.055 * k))
            harness.addPath(WelcomeSanta.ribbon([d(0.28, 0.33), d(0.30, 0.0), d(0.33, -0.33)], thin(0.04 * k), thin(0.04 * k)))
            harness.addPath(closed([d(0.14, 0.27), d(0.44, 0.33), d(0.44, 0.42), d(0.14, 0.36)]))
            paint(harness, leather, lo: 0.05, hi: hi * 1.05)
            var bells = Path()
            for (x, y) in [(0.65, 0.39), (0.745, 0.245), (0.815, 0.10)] as [(CGFloat, CGFloat)] { bells.addPath(disc(dh(x, y), thin(0.045 * k, 0.45))) }
            flat(bells, gold, 1.15 * hi)
            return (collar: dh(0.83, 0.06), mouth: dh(1.37, 0.55))
        }

        // MARK: Santa and the sleigh

        let sbob = CGFloat(0.045 * sin(ph - 1.0)), spitch = CGFloat(0.018 * sin(ph - 1.4))
        let scp = cos(spitch), ssp = sin(spitch)
        /// Sleigh units (x forward, y up) to the team's.
        func q(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let yy = y + sbob
            return CGPoint(x: x * scp - yy * ssp, y: -(x * ssp + yy * scp))
        }
        func q(_ v: CGPoint) -> CGPoint { q(v.x, v.y) }
        func sshape(_ pts: [(CGFloat, CGFloat)], smooth: Bool = true) -> Path { closed(pts.map { q($0.0, $0.1) }, smooth: smooth) }
        /// The sleigh's far side.
        func qf(_ x: CGFloat, _ y: CGFloat) -> CGPoint { q(x + Layout.depth.x, y + Layout.depth.y) }

        /// Traces and reins are straps, sagging between where they're tied.
        func strap(_ a: CGPoint, _ b: CGPoint, _ amount: CGFloat, _ w: CGFloat) -> Path {
            let m = (a + b) * 0.5 + CGPoint(x: 0, y: amount)
            return WelcomeSanta.ribbon([a, (a + m) * 0.5 + CGPoint(x: 0, y: amount * 0.35), m, (m + b) * 0.5 + CGPoint(x: 0, y: amount * 0.35), b], thin(w, 0.3), thin(w, 0.3))
        }
        // The pairs out of step with each other; the far reindeer a little
        // behind the near.
        func pairPhase(_ i: Int) -> Double { phase + Double(i) * 0.31 }
        let places = Layout.placements

        // The far reindeer and their traces.
        var farCollars: [CGPoint] = []
        for (i, place) in places.enumerated().reversed() {
            farCollars.insert(reindeer(at: Layout.farCenter(place), phase: pairPhase(i) + 0.13, far: true).collar, at: 0)
        }
        var farTraces = Path()
        for i in places.indices {
            let from = i == 0 ? qf(Layout.hitch.x, Layout.hitch.y) : farCollars[i - 1] + CGPoint(x: -1.45 * Layout.deer, y: 0.02)
            farTraces.addPath(strap(from, farCollars[i], 0.05, 0.024))
        }
        flat(farTraces, leather, 0.3)

        // The sleigh's far runner and side, and its inside, in shadow.
        let runner: [(CGFloat, CGFloat)] = [(-1.16, -0.33), (-1.04, -0.43), (-0.4, -0.45), (0.5, -0.45), (0.98, -0.42), (1.26, -0.30), (1.42, -0.08), (1.42, 0.14),
                                            (1.30, 0.24), (1.18, 0.18), (1.20, 0.07)]
        var farRunner = WelcomeSanta.ribbon(runner.map { qf($0.0, $0.1) }, thin(0.045), thin(0.035))
        for x in [-0.72, 0.62] as [CGFloat] { farRunner.addPath(SceneShapes.capsule(qf(x, -0.43), qf(x + 0.04, 0.02), thin(0.035), thin(0.035))) }
        flat(farRunner, gold, 0.3)
        let panelPts: [(CGFloat, CGFloat)] = [(-1.10, 1.04), (-0.98, 1.08), (-0.86, 0.98), (-0.80, 0.66), (-0.60, 0.52), (-0.10, 0.45), (0.38, 0.49), (0.70, 0.66),
                                              (0.90, 0.88), (1.04, 0.95), (1.13, 0.86), (1.06, 0.76), (1.02, 0.50), (0.95, 0.20), (0.76, 0.03), (0.0, -0.02),
                                              (-0.80, 0.0), (-1.02, 0.14), (-1.10, 0.52)]
        flat(SceneShapes.closed(panelPts.map { qf($0.0, $0.1) }), lacquer, 0.15)
        let rimLine: [(CGFloat, CGFloat)] = [(-0.84, 0.96), (-0.80, 0.66), (-0.60, 0.52), (-0.10, 0.45), (0.38, 0.49), (0.70, 0.66), (0.92, 0.88)]
        flat(SceneShapes.closed(rimLine.map { qf($0.0, $0.1) } + rimLine.reversed().map { q($0.0, $0.1) }), lacquer, 0.04)

        // The sack of gifts in the back, two presents peeking out.
        func gift(_ c: CGPoint, _ w: CGFloat, _ h: CGFloat, _ turn: CGFloat, _ m: PaintColor, _ bow: PaintColor) {
            let ux = CGPoint(x: cos(turn), y: sin(turn)), uy = CGPoint(x: -sin(turn), y: cos(turn))
            func b(_ x: CGFloat, _ y: CGFloat) -> CGPoint { q(c + ux * x + uy * y) }
            paint(closed([b(-w, -h), b(w, -h), b(w, h), b(-w, h)], smooth: false), m, lo: 0.05, hi: 1.05)
            var ribbon = closed([b(-w * 0.16, -h), b(w * 0.16, -h), b(w * 0.16, h), b(-w * 0.16, h)], smooth: false)
            ribbon.addPath(closed([b(-w * 0.05, h), b(-w * 0.55, h + 0.10), b(-w * 0.35, h + 0.02), b(w * 0.35, h + 0.02), b(w * 0.55, h + 0.10), b(w * 0.05, h)]))
            paint(ribbon, bow, lo: 0.1, hi: 1.2)
        }
        gift(CGPoint(x: -1.08, y: 1.48), 0.15, 0.13, 0.30, gold, suit)
        gift(CGPoint(x: -0.80, y: 1.46), 0.12, 0.11, -0.25, boxBlue, gold)
        let sack = sshape([(-0.80, 0.62), (-0.64, 0.92), (-0.66, 1.22), (-0.78, 1.40), (-0.92, 1.47), (-1.10, 1.42), (-1.27, 1.22), (-1.32, 0.92), (-1.20, 0.62)])
        paint(sack, sackCloth, lo: 0.04, hi: 1.05)
        rim(sack, sackCloth, thin(0.06, 0.4), 0.75)
        paint(WelcomeSanta.ribbon([q(-1.10, 1.40), q(-0.94, 1.43), q(-0.78, 1.38)], thin(0.035), thin(0.035)), twine, lo: 0, hi: 1)

        // Santa: the far arm, then the body, the head and the near arm.
        let farShoulder = CGPoint(x: -0.28, y: 1.30), farElbow = CGPoint(x: 0.0, y: 1.00), hands = CGPoint(x: 0.30, y: 1.08)
        var farArm = SceneShapes.capsule(q(farShoulder), q(farElbow), 0.10, 0.09)
        farArm.addPath(SceneShapes.capsule(q(farElbow), q(hands + CGPoint(x: 0.04, y: 0.04)), 0.09, 0.08))
        paint(farArm, suit, lo: 0, hi: 0.55)

        // The coat, its fur trim down the front, the belt and its buckle.
        let thigh = SceneShapes.capsule(q(-0.30, 0.66), q(0.36, 0.70), 0.19, 0.16)
        paint(thigh, suit, lo: 0.02, hi: 1.0, axis: (q(-0.30, 0.66), q(0.36, 0.70)), r: 0.18)
        let torso = sshape([(-0.72, 0.52), (-0.72, 0.92), (-0.62, 1.26), (-0.44, 1.40), (-0.20, 1.40), (-0.06, 1.24), (0.08, 0.98), (0.12, 0.72), (0.02, 0.52)])
        paint(torso, suit, lo: 0.03, hi: 1.05)
        rim(torso, suit, thin(0.06, 0.45))
        do {
            var trim = g
            trim.clip(to: torso)
            trim.fill(sshape([(0.16, 1.30), (-0.03, 1.30), (0.03, 1.0), (0.06, 0.70), (0.22, 0.70)]), with: light.form(fur, q(-0.1, 1.0), q(0.12, 1.0), lo: 0.15, hi: 1.05))
            trim.fill(sshape([(-0.80, 0.86), (0.20, 0.86), (0.20, 0.72), (-0.80, 0.72)], smooth: false), with: .color(light.at(belt, 0.5)))
        }
        flat(sshape([(0.02, 0.89), (0.14, 0.89), (0.14, 0.69), (0.02, 0.69)], smooth: false), gold, 1.2)

        // The head: a face in profile under the white beard, moustache and
        // brow; a rosy nose.
        paint(sshape([(-0.26, 1.71), (-0.15, 1.67), (-0.12, 1.61), (-0.08, 1.56), (-0.12, 1.50), (-0.22, 1.46), (-0.38, 1.50), (-0.42, 1.63)]), skin, lo: 0.1, hi: 1.1)
        var beard = sshape([(-0.44, 1.60), (-0.30, 1.50), (-0.16, 1.50), (-0.06, 1.46), (-0.02, 1.32), (-0.07, 1.16), (-0.14, 1.06), (-0.22, 1.12), (-0.32, 1.22),
                            (-0.40, 1.30), (-0.48, 1.44)])
        beard.addPath(sshape([(-0.07, 1.535), (-0.12, 1.49), (-0.22, 1.48), (-0.30, 1.52), (-0.20, 1.515), (-0.12, 1.53)]))
        beard.addPath(sshape([(-0.24, 1.66), (-0.13, 1.665), (-0.11, 1.64), (-0.20, 1.645)]))
        paint(beard, fur, lo: 0.15, hi: 1.08)
        flat(disc(q(-0.085, 1.565), thin(0.042, 0.35)), rosy, 0.95)
        if u > 30 { flat(disc(q(-0.17, 1.625), 0.018), belt, 0.3) }

        // The hat: the red stocking blown back over a fur brim, its pompom
        // bobbing twice a stride.
        let flap = CGFloat(0.05 * sin(2 * ph))
        let tip = CGPoint(x: -0.86, y: 1.78 + flap)
        let hat = sshape([(-0.44, 1.68), (-0.16, 1.72), (-0.22, 1.85), (-0.40, 1.92), (-0.60, 1.90), (tip.x + 0.06, tip.y + 0.03), (tip.x, tip.y), (tip.x + 0.10, tip.y - 0.06),
                          (-0.56, 1.78)])
        paint(hat, suit, lo: 0.03, hi: 1.05)
        rim(hat, suit, thin(0.045, 0.4))
        var brim = SceneShapes.capsule(q(-0.45, 1.66), q(-0.14, 1.71), 0.06, 0.055)
        brim.addPath(disc(q(tip.x - 0.03, tip.y - 0.02), 0.085))
        paint(brim, fur, lo: 0.2, hi: 1.1)

        // The near arm, out to the reins: a sleeve, a fur cuff, a glove.
        let shoulder = CGPoint(x: -0.36, y: 1.30), elbow = CGPoint(x: -0.14, y: 0.98)
        var sleeve = SceneShapes.capsule(q(shoulder), q(elbow), 0.115, 0.10)
        sleeve.addPath(SceneShapes.capsule(q(elbow), q(hands), 0.10, 0.085))
        paint(sleeve, suit, lo: 0.02, hi: 1.08)
        let cuffAt = elbow + (hands - elbow) * 0.78
        paint(SceneShapes.capsule(q(cuffAt), q(cuffAt + (hands - elbow).unit * 0.06), 0.105, 0.105), fur, lo: 0.15, hi: 1.08)
        flat(disc(q(hands + CGPoint(x: 0.02, y: 0.0)), 0.075), glove, 0.8)

        // The near side: red lacquer, a darker recessed panel, a gold rail
        // and scroll; the near runner below.
        let panel = sshape(panelPts)
        paint(panel, lacquer, lo: 0.04, hi: 1.1)
        do {
            var inset = g
            inset.clip(to: panel)
            inset.fill(sshape([(-0.66, 0.40), (0.30, 0.34), (0.66, 0.50), (0.80, 0.34), (0.66, 0.14), (0.0, 0.10), (-0.66, 0.14), (-0.82, 0.26)]),
                       with: .color(light.at(lacquer, 0.2).opacity(0.8)))
        }
        rim(panel, lacquer, thin(0.05, 0.45))
        var rail = WelcomeSanta.ribbon([q(-1.08, 1.04), q(-0.92, 1.03), q(-0.84, 0.92), q(-0.78, 0.66), q(-0.58, 0.535), q(-0.10, 0.465), q(0.38, 0.505), q(0.70, 0.675),
                                        q(0.90, 0.89), q(1.03, 0.94)], thin(0.04), thin(0.04))
        rail.addPath(WelcomeSanta.ribbon([q(0.40, 0.30), q(0.56, 0.36), q(0.66, 0.28), q(0.60, 0.20), q(0.53, 0.25)], thin(0.03), thin(0.02)))
        paint(rail, gold, lo: 0.1, hi: 1.3)
        var nearRunner = WelcomeSanta.ribbon(runner.map { q($0.0, $0.1) }, thin(0.05), thin(0.04))
        for x in [-0.72, 0.62] as [CGFloat] { nearRunner.addPath(SceneShapes.capsule(q(x, -0.43), q(x + 0.04, 0.02), thin(0.04), thin(0.04))) }
        paint(nearRunner, gold, lo: 0.08, hi: 1.3)

        // The near reindeer, their traces, and the reins.
        var near: [(collar: CGPoint, mouth: CGPoint)] = []
        for (i, place) in places.enumerated().reversed() {
            near.insert(reindeer(at: place, phase: pairPhase(i), far: false), at: 0)
        }
        var traces = Path()
        for i in places.indices { traces.addPath(strap(i == 0 ? q(Layout.hitch) : near[i - 1].collar, near[i].collar, 0.04, 0.026)) }
        flat(traces, leather, 0.8)
        flat(strap(q(hands + CGPoint(x: 0.06, y: 0.02)), near[0].mouth, 0.10, 0.02), leather.mix(with: belt, by: 0.4), 0.8)
    }

    /// Points wound the way ribbons and capsules are, so a path of several
    /// overlapping shapes fills as their union.
    static func wound(_ q: [CGPoint]) -> [CGPoint] {
        var area: CGFloat = 0
        for i in q.indices {
            let a = q[i], b = q[(i + 1) % q.count]
            area += a.x * b.y - b.x * a.y
        }
        return area > 0 ? q.reversed() : q
    }

    /// A band along `pts`, `w0` wide at the start to `w1` at the end
    /// (half-widths), with round ends: straps, rails, runners, antlers.
    static func ribbon(_ pts: [CGPoint], _ w0: CGFloat, _ w1: CGFloat) -> Path {
        let c = pts.count > 2 ? SceneShapes.spline(pts, per: 5) : pts
        guard c.count > 1 else { return Path() }
        var left: [CGPoint] = [], right: [CGPoint] = []
        left.reserveCapacity(c.count)
        right.reserveCapacity(c.count)
        for i in c.indices {
            let n = (c[min(c.count - 1, i + 1)] - c[max(0, i - 1)]).unit.turned
            let w = w0 + (w1 - w0) * CGFloat(i) / CGFloat(c.count - 1)
            left.append(c[i] + n * w)
            right.append(c[i] - n * w)
        }
        let endOut = (c[c.count - 1] - c[c.count - 2]).unit, startOut = (c[0] - c[1]).unit
        var path = Path()
        path.move(to: left[0])
        for p in left.dropFirst() { path.addLine(to: p) }
        path.addQuadCurve(to: right[c.count - 1], control: c[c.count - 1] + endOut * (w1 * 1.6))
        for p in right.reversed().dropFirst() { path.addLine(to: p) }
        path.addQuadCurve(to: left[0], control: c[0] + startOut * (w0 * 1.6))
        path.closeSubpath()
        return path
    }
}
