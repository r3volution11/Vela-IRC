// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Savage
import SwiftUI

/// Santa in his sleigh, pulled by a team of reindeer in harness: December's
/// visitor to the welcome scene's sky. Drawn like the stargazer and the
/// kayaker: each part a material of its own, modelled and lit by the
/// scene's moon or sun, a rim of light on the side toward it, no outlines.
///
/// It can be drawn anywhere in the sky, at any size and heading, at any
/// point of the reindeer's gallop, so it can be animated. A frame is a few
/// hundred fills of flat colors and linear and radial gradients, with no
/// blur and nothing cached between frames.
nonisolated struct WelcomeSanta: Equatable, Sendable {
    /// The looks to choose from.
    enum Look: String, CaseIterable, Sendable {
        /// Eight reindeer in four pairs, side on: small and graceful.
        case a
        /// Four reindeer in two pairs, side on: bigger, easier to read.
        case b
        /// Six reindeer in three pairs, the team turned a little away from
        /// us: the leaders further off, both reindeer of each pair showing,
        /// the sleigh's back and inside.
        case c
    }

    var look: Look

    init(look: Look = .b) {
        self.look = look
    }

    /// `--santa-look a|b|c` (Debug builds), for comparing the looks.
    static func look(from arguments: [String]) -> Look? {
        #if DEBUG
        guard let index = arguments.firstIndex(of: "--santa-look"), arguments.indices.contains(index + 1) else { return nil }
        return Look(rawValue: arguments[index + 1].lowercased())
        #else
        return nil
        #endif
    }

    // MARK: Placing it

    /// Draws the team with its middle at `center`, `length` points from the
    /// back of the sleigh to the lead reindeer's nose, flying along
    /// `heading` (on screen; leftward flips it, so it never flies upside
    /// down). `light` is where the moon or the sun is (the theme says
    /// which), in the same coordinates. `gallopPhase` runs 0 to 1 through
    /// one stride and loops; the sleigh bobs with it.
    func draw<Surface: Painter>(_ g: inout Surface, theme: WelcomeScene, at center: CGPoint, length: CGFloat,
                                heading: CGPoint = CGPoint(x: 1, y: 0), light: CGPoint, gallopPhase: Double) {
        let layout = Layout(look)
        let t = transform(at: center, length: length, heading: heading)
        var linear = t
        linear.tx = 0
        linear.ty = 0
        let away = light - center
        let toward = hypot(away.x, away.y) < 0.001 ? CGPoint(x: 0.6, y: -0.8) : away.unit
        var m = g
        m.concatenate(t)
        Self.drawTeam(&m, theme: theme, layout: layout, toward: toward.applying(linear.inverted()).unit,
                      pointsPerUnit: length / layout.box.width, phase: gallopPhase - floor(gallopPhase))
    }

    /// From the team's own units (the sleigh at the origin, x forward, y
    /// down) to the screen: for placing things by it, like the streaks it
    /// leaves.
    func transform(at center: CGPoint, length: CGFloat, heading: CGPoint = CGPoint(x: 1, y: 0)) -> CGAffineTransform {
        let box = Layout(look).box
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
        let box = Layout(look).box
        let s = length / box.width
        return CGRect(x: -box.width * s / 2, y: -box.height * s / 2, width: box.width * s, height: box.height * s)
    }

    /// Santa's middle in the team's own units: through
    /// `transform(at:length:heading:)`, where he is on screen (where the
    /// lightspeed streaks might start).
    var santaPoint: CGPoint { CGPoint(x: -0.3 * Layout(look).squash, y: -1.0) }

    // MARK: Layout

    /// How a look arranges the team, in Santa's units (about a metre).
    struct Layout {
        /// Pairs of reindeer.
        var pairs: Int
        /// A reindeer's size (1 is life size beside Santa).
        var deer: CGFloat
        /// From one pair's middle to the next, in reindeer lengths.
        var gap: CGFloat
        /// Each pair this much higher than the one behind it.
        var climb: CGFloat
        /// The far reindeer of a pair, from the near one, in its lengths
        /// (y up).
        var far: CGPoint
        /// The far reindeer's size, from the near one's.
        var farScale: CGFloat
        /// Each pair's size, from the one behind it: 1 side on, less when the
        /// team turns away and the leaders are further off.
        var recede: CGFloat
        /// How much the figures' lengths shorten as the team turns away.
        var squash: CGFloat
        /// The sleigh's far side, from its near side (y up).
        var depth: CGPoint

        init(_ look: Look) {
            switch look {
            case .a:
                pairs = 4; deer = 0.80; gap = 2.25; climb = 0.12; far = CGPoint(x: 0.24, y: 0.03); farScale = 1; recede = 1; squash = 1
                depth = CGPoint(x: 0.06, y: 0.08)
            case .b:
                pairs = 2; deer = 1.0; gap = 2.3; climb = 0.16; far = CGPoint(x: 0.26, y: 0.03); farScale = 1; recede = 1; squash = 1
                depth = CGPoint(x: 0.06, y: 0.08)
            case .c:
                pairs = 3; deer = 1.0; gap = 2.2; climb = 0.20; far = CGPoint(x: -0.34, y: 0.30); farScale = 0.95; recede = 0.84; squash = 0.9
                depth = CGPoint(x: -0.30, y: 0.22)
            }
        }

        /// The sleigh's hitch, where the traces start (sleigh units, y up).
        static let hitch = CGPoint(x: 1.05, y: 0.30)

        /// Each pair's near reindeer: its middle (model units, y down) and size.
        var placements: [(center: CGPoint, size: CGFloat)] {
            var out: [(CGPoint, CGFloat)] = []
            var size = deer
            var x = (1.5 + 0.84 * size) * squash
            for i in 0..<pairs {
                if i > 0 {
                    let next = size * recede
                    x += gap * squash * (size + next) / 2
                    size = next
                }
                out.append((CGPoint(x: x, y: -(0.62 + climb * CGFloat(i))), size))
            }
            return out
        }

        /// The drawing's extent in model units (y down), at any point of the
        /// stride.
        var box: CGRect {
            // The sleigh, its far side, Santa's hat and the sack.
            var r = CGRect(x: -1.38 * squash, y: -2.02, width: 2.86 * squash, height: 2.6)
            r = r.union(r.offsetBy(dx: depth.x * squash, dy: -depth.y))
            for (c, k) in placements {
                for (o, s) in [(CGPoint.zero, k), (CGPoint(x: far.x * k * squash, y: -far.y * k), k * farScale)] {
                    // A reindeer: hind hooves to nose, hooves to antlers.
                    let q = c + o
                    r = r.union(CGRect(x: q.x - 1.36 * s * squash, y: q.y - 1.7 * s, width: 2.96 * s * squash, height: 2.72 * s))
                }
            }
            return r.insetBy(dx: -0.04, dy: -0.04)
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

    // MARK: Materials

    private static let suit = PaintColor(red: 0.82, green: 0.11, blue: 0.10), fur = PaintColor(red: 0.96, green: 0.95, blue: 0.91)
    private static let skin = PaintColor(red: 0.98, green: 0.72, blue: 0.60), rosy = PaintColor(red: 0.95, green: 0.42, blue: 0.40)
    private static let glove = PaintColor(red: 0.16, green: 0.13, blue: 0.12), belt = PaintColor(red: 0.13, green: 0.11, blue: 0.10)
    private static let gold = PaintColor(red: 0.93, green: 0.72, blue: 0.30), lacquer = PaintColor(red: 0.50, green: 0.06, blue: 0.10)
    private static let sackCloth = PaintColor(red: 0.66, green: 0.50, blue: 0.33), twine = PaintColor(red: 0.42, green: 0.28, blue: 0.17)
    private static let boxGreen = PaintColor(red: 0.12, green: 0.52, blue: 0.34), boxBlue = PaintColor(red: 0.20, green: 0.42, blue: 0.78)
    private static let coat = PaintColor(red: 0.47, green: 0.32, blue: 0.20), coatDark = PaintColor(red: 0.30, green: 0.20, blue: 0.13)
    private static let neckFur = PaintColor(red: 0.62, green: 0.50, blue: 0.38), mane = PaintColor(red: 0.88, green: 0.82, blue: 0.70)
    private static let pale = PaintColor(red: 0.86, green: 0.80, blue: 0.68), hoof = PaintColor(red: 0.13, green: 0.11, blue: 0.10)
    private static let antler = PaintColor(red: 0.93, green: 0.72, blue: 0.44), leather = PaintColor(red: 0.72, green: 0.12, blue: 0.12)

    // MARK: Drawing

    private static func drawTeam<Surface: Painter>(_ g: inout Surface, theme: WelcomeScene, layout: Layout, toward: CGPoint, pointsPerUnit u: CGFloat, phase: Double) {
        let p = WelcomeArt.Palette(theme)
        let light: WelcomeArt.Lighting = theme.dark
            // Cool moonlight over the night sky's fill, as on the stargazer
            // (a little less of the accent in it, so the antlers stay bone).
            ? WelcomeArt.Lighting(amb: theme.bg.mix(with: theme.accent, by: 0.15).atLuma(0.22), key: p.light.times(0.7), desat: 0.3, toward: toward)
            // Warm sun over the day sky's, as on the kayaker.
            : WelcomeArt.Lighting(amb: theme.bg.mix(with: theme.accent, by: 0.15).atLuma(0.5),
                                  key: PaintColor(red: 1, green: 0.93, blue: 0.80).mix(with: p.light, by: 0.12).times(0.64), desat: 0, toward: toward)
        let tau = 2 * Double.pi
        let sq = layout.squash

        func paint(_ path: Path, _ m: PaintColor, lo: Double = 0, hi: Double = 1, axis: (CGPoint, CGPoint)? = nil, r: CGFloat = 0) {
            g.fill(path, with: light.shade(path, m, lo: lo, hi: hi, axis: axis, r: r))
        }
        func ball(_ path: Path, _ m: PaintColor, lo: Double = 0, hi: Double = 1) { g.fill(path, with: light.ball(path, m, lo: lo, hi: hi)) }
        func tint(_ path: Path, _ m: PaintColor, _ k: Double, _ o: Double = 1) { g.fill(path, with: .color(light.at(m, k).opacity(o))) }
        /// The light catching the edge of a form that faces it: the shape
        /// less a copy of itself moved away from the light, `w` units wide.
        func rim(_ path: Path, _ m: PaintColor, _ w: CGFloat, _ k: Double = 1.3, _ o: Double = 0.85) {
            var edge = g
            edge.clip(to: path)
            var cut = Path(path.boundingRect.insetBy(dx: -1, dy: -1))
            cut.addPath(path.offsetBy(dx: -toward.x * w, dy: -toward.y * w))
            edge.fill(cut, with: .color(light.at(m, k).opacity(o)), style: FillStyle(eoFill: true))
        }
        /// Thin parts stay at least `points` wide (half-width) on screen, so
        /// they hold together small.
        func thin(_ r: CGFloat, _ points: CGFloat = 0.32) -> CGFloat { max(r, points / u) }
        func disc(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)) }

        let places = layout.placements
        let ph = phase * tau

        // MARK: A reindeer

        /// A reindeer, its middle at `o` (model units), `k` its size, at
        /// `phase` of its stride; `far` for the far one of a pair, in the
        /// near one's shadow. Returns where its traces and reins attach.
        func reindeer(at o: CGPoint, size k: CGFloat, phase: Double, far: Bool) -> (collar: CGPoint, mouth: CGPoint) {
            let ph = phase * tau
            // The body rises at full stretch and rocks with the stride.
            let bob = CGFloat(0.035 * cos(ph))
            let pitch = CGFloat(0.05 * cos(ph - 0.6))
            let cp = cos(pitch), sp = sin(pitch)
            // Its own units: x forward, y up, the middle of the body at 0.
            func d(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                let yy = y + bob
                return CGPoint(x: o.x + (x * cp - yy * sp) * k * sq, y: o.y - (x * sp + yy * cp) * k)
            }
            func d(_ q: CGPoint) -> CGPoint { d(q.x, q.y) }
            // The head nods against the stride; the neck bends to follow.
            let nod = CGFloat(-0.07 * cos(ph + 0.4))
            func dh(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                let w = min(1, max(0, (x - 0.45) / 0.5)), a = nod * w
                let px: CGFloat = 0.6, py: CGFloat = 0.16, dx = x - px, dy = y - py
                return d(px + dx * cos(a) - dy * sin(a), py + dx * sin(a) + dy * cos(a))
            }
            func shape(_ pts: [(CGFloat, CGFloat)], head: Bool = false) -> Path {
                SceneShapes.closed(pts.map { head ? dh($0.0, $0.1) : d($0.0, $0.1) })
            }
            let hi = far ? 0.72 : 1.0
            // One light across the body, its muscles and the neck, so they
            // read as one form without seams.
            let mid = d(0.25, 0.15), reach = (abs(toward.x) * 2.3 * sq + abs(toward.y) * 1.3) * k / 2
            func fur(_ m: PaintColor, _ h: Double = 1) -> Paint { light.form(m, mid - toward * reach, mid + toward * reach, lo: 0.02, hi: hi * h) }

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
            /// A leg below the body: the upper leg, the slim cannon, a pale
            /// fetlock and a broad, split hoof.
            func leg(_ l: Leg, near: Bool) {
                let h = near ? hi : hi * 0.68
                let upper = SceneShapes.capsule(d(l.top), d(l.joint), (l.front ? 0.105 : 0.13) * k, thin(0.06 * k))
                paint(upper, near ? coat : coatDark, lo: 0, hi: h, axis: (d(l.top), d(l.joint)), r: 0.1 * k)
                let lower = SceneShapes.capsule(d(l.joint), d(l.foot), thin(0.054 * k), thin(0.045 * k))
                paint(lower, coatDark, lo: 0, hi: h, axis: (d(l.joint), d(l.foot)), r: 0.05 * k)
                paint(SceneShapes.capsule(d(l.foot - l.lowDir * 0.07), d(l.foot), thin(0.052 * k), thin(0.056 * k)), coatDark.mix(with: pale, by: 0.3), lo: 0, hi: h * 0.9)
                let toe = CGPoint(x: -l.lowDir.y, y: l.lowDir.x)
                let hw = max(0.062, 0.45 / (u * k))
                let pts = [l.foot - toe * (hw * 0.85), l.foot + toe * (hw * 0.9), l.foot + l.lowDir * 0.09 + toe * (hw * 1.3), l.foot + l.lowDir * 0.12 + toe * (hw * 0.2),
                           l.foot + l.lowDir * 0.11 - toe * (hw * 0.8)]
                g.fill(SceneShapes.closed(pts.map(d)), with: .color(light.at(hoof, h * 0.6)))
            }
            /// The muscle where a near leg meets the body: shoulder or thigh,
            /// lit with the body so the leg grows out of it.
            func muscle(_ l: Leg) {
                let path = l.front ? SceneShapes.capsule(d(0.47, 0.06), d(l.top + dir(l.a) * 0.11), 0.18 * k, 0.11 * k)
                                   : SceneShapes.capsule(d(-0.50, 0.06), d(l.top + dir(l.a) * 0.13), 0.23 * k, 0.135 * k)
                g.fill(path, with: fur(coat))
            }

            let frontNear = pose(front: true, ph), frontFar = pose(front: true, ph + 0.45)
            let hindNear = pose(front: false, ph + 0.25), hindFar = pose(front: false, ph + 0.7)
            // The far legs, in the body's shadow.
            leg(frontFar, near: false)
            leg(hindFar, near: false)

            // Antlers: a beam swept back, then up and forward, its tines
            // reaching forward, a broad brow tine over the face.
            func antlers(_ off: CGPoint) -> [Path] {
                func a(_ x: CGFloat, _ y: CGFloat) -> CGPoint { dh(x + off.x, y + off.y) }
                let beam = WelcomeSanta.ribbon([a(1.02, 0.83), a(0.95, 0.99), a(0.87, 1.15), a(0.85, 1.30), a(0.90, 1.44), a(1.00, 1.52)],
                                               thin(0.05 * k), thin(0.022 * k, 0.26))
                let tines: [[CGPoint]] = [[a(0.90, 1.08), a(1.00, 1.15), a(1.09, 1.18)],
                                          [a(0.86, 1.26), a(0.96, 1.34), a(1.03, 1.38)],
                                          [a(0.87, 1.19), a(0.79, 1.25), a(0.74, 1.31)],
                                          [a(0.89, 1.42), a(0.85, 1.50), a(0.84, 1.56)]]
                let brow = WelcomeSanta.ribbon([a(1.00, 0.89), a(1.08, 0.96), a(1.16, 0.97), a(1.21, 0.93)], thin(0.03 * k), thin(0.034 * k, 0.26))
                return [beam, brow] + tines.map { WelcomeSanta.ribbon($0, thin(0.03 * k, 0.28), thin(0.016 * k, 0.24)) }
            }
            for path in antlers(CGPoint(x: 0.08, y: 0.03)) { tint(path, antler, 0.3 * hi) }

            // The tail, a short tuft over the rump.
            paint(shape([(-0.72, 0.18), (-0.80, 0.25), (-0.85, 0.22), (-0.82, 0.13)]), pale.mix(with: coat, by: 0.45), lo: 0.05, hi: hi * 0.9)

            // The body: the withers' hump, a deep girth, the flank tucked up
            // before the thigh, the croup sloping to a round rump.
            let body = shape([(0.52, 0.33), (0.30, 0.31), (0.0, 0.26), (-0.35, 0.27), (-0.58, 0.25), (-0.74, 0.16), (-0.82, 0.02), (-0.78, -0.12),
                              (-0.66, -0.24), (-0.50, -0.27), (-0.32, -0.20), (-0.05, -0.24), (0.25, -0.33), (0.46, -0.37), (0.66, -0.28), (0.75, -0.08),
                              (0.73, 0.14), (0.64, 0.29)])
            g.fill(body, with: fur(coat))
            if !far { rim(body, coat, 0.06 * k, 1.25, 0.75) }

            // The near legs, the muscles they move from; the belly's round
            // underside, the pale rump.
            leg(hindNear, near: true)
            leg(frontNear, near: true)
            if !far {
                muscle(hindNear)
                muscle(frontNear)
            }
            do {
                var under = g
                under.clip(to: body)
                let dark = light.at(coatDark, 0)
                under.fill(body,
                           with: .linearGradient(PaintGradient(colors: [dark.opacity(0), dark.opacity(0.55)]), startPoint: d(0, -0.08), endPoint: d(0, -0.36)))
                let rump = d(-0.82, 0.06), patch = light.at(pale, 0.35 * hi)
                under.fill(Path(ellipseIn: CGRect(x: rump.x - 0.2 * k, y: rump.y - 0.2 * k, width: 0.4 * k, height: 0.4 * k)),
                           with: .radialGradient(PaintGradient(colors: [patch.opacity(0.55), patch.opacity(0)]), center: rump, startRadius: 0.02 * k, endRadius: 0.18 * k))
            }

            // The neck and its pale, shaggy mane, the head.
            let neck = shape([(0.28, 0.30), (0.55, 0.52), (0.80, 0.74), (0.96, 0.83), (1.07, 0.68), (1.00, 0.56), (0.91, 0.38), (0.81, 0.12), (0.74, -0.12), (0.50, -0.14)], head: true)
            g.fill(neck, with: fur(coat.mix(with: neckFur, by: 0.55), 1.05))
            if !far { rim(neck, neckFur, 0.05 * k, 1.25, 0.7) }
            let maneShape = shape([(1.02, 0.62), (0.97, 0.50), (1.00, 0.43), (0.92, 0.35), (0.95, 0.26), (0.86, 0.18), (0.89, 0.08), (0.80, 0.01), (0.81, -0.11),
                                   (0.71, -0.06), (0.70, 0.12), (0.78, 0.34), (0.88, 0.52), (0.95, 0.62)], head: true)
            paint(maneShape, mane, lo: 0.1, hi: hi * 1.05)
            let head = shape([(0.94, 0.80), (1.04, 0.86), (1.16, 0.83), (1.28, 0.76), (1.39, 0.70), (1.47, 0.65), (1.515, 0.58), (1.505, 0.49), (1.44, 0.45),
                              (1.32, 0.46), (1.18, 0.52), (1.06, 0.555), (0.98, 0.62)], head: true)
            g.fill(head, with: light.shade(head, coat.mix(with: neckFur, by: 0.35), lo: 0.04, hi: hi * 1.08))
            do {
                var face = g
                face.clip(to: head)
                // The furred muzzle, pale to the nose; the cheek's shadow.
                let m0 = dh(1.30, 0.58), m1 = dh(1.48, 0.56)
                face.fill(shape([(1.30, 0.78), (1.60, 0.66), (1.58, 0.40), (1.30, 0.44)], head: true),
                          with: .linearGradient(PaintGradient(colors: [light.at(pale, 0.55 * hi).opacity(0), light.at(pale, 0.6 * hi).opacity(0.95)]), startPoint: m0, endPoint: m1))
                face.fill(shape([(1.02, 0.60), (1.16, 0.66), (1.30, 0.60), (1.20, 0.52), (1.06, 0.53)], head: true), with: .color(light.at(coatDark, 0.15).opacity(0.45)))
            }
            if !far { rim(head, neckFur, 0.04 * k, 1.3, 0.8) }
            // The nose, dark at the tip; a big dark eye.
            g.fill(shape([(1.465, 0.645), (1.515, 0.59), (1.51, 0.54), (1.465, 0.565)], head: true), with: .color(light.at(hoof, 0.7 * hi).opacity(0.85)))
            let eye = dh(1.15, 0.72)
            g.fill(disc(eye, thin(0.032 * k, 0.38)), with: .color(light.at(hoof, 0.15)))
            if u * k > 60 { g.fill(disc(eye + (toward * (0.012 * k)), 0.009 * k), with: .color(light.at(PaintColor.white, 1).opacity(0.8))) }
            // The ear, laid back in the wind.
            paint(shape([(0.99, 0.79), (0.89, 0.87), (0.78, 0.90), (0.84, 0.81), (0.96, 0.74)], head: true), neckFur, lo: 0.02, hi: hi)
            for path in antlers(.zero) { paint(path, antler, lo: 0.06, hi: hi * 1.1) }

            // Harness: a collar hung with bells, the girth and its pad, a
            // noseband for the reins.
            let collar = WelcomeSanta.ribbon([dh(0.58, 0.46), dh(0.74, 0.28), dh(0.84, 0.03)], thin(0.06 * k), thin(0.055 * k))
            paint(collar, leather, lo: 0.02, hi: hi * 1.05)
            for (x, y) in [(0.65, 0.39), (0.745, 0.245), (0.815, 0.10)] as [(CGFloat, CGFloat)] {
                ball(disc(dh(x, y), thin(0.045 * k, 0.45)), gold, lo: 0.05, hi: hi * 1.3)
            }
            paint(WelcomeSanta.ribbon([d(0.28, 0.33), d(0.30, 0.0), d(0.33, -0.33)], thin(0.04 * k), thin(0.04 * k)), leather, lo: 0.02, hi: hi)
            paint(SceneShapes.closed([d(0.14, 0.27), d(0.44, 0.33), d(0.44, 0.42), d(0.14, 0.36)]), leather.mix(with: gold, by: 0.15), lo: 0.02, hi: hi * 1.1)
            if u * k > 22 {
                let strap = thin(0.017 * k, 0.24)
                paint(WelcomeSanta.ribbon([dh(1.355, 0.73), dh(1.35, 0.47)], strap, strap), leather, lo: 0.02, hi: hi)
            }
            return (collar: dh(0.83, 0.06), mouth: dh(1.37, 0.55))
        }

        // MARK: Santa and the sleigh

        let sbob = CGFloat(0.045 * sin(ph - 1.0)), spitch = CGFloat(0.018 * sin(ph - 1.4))
        let scp = cos(spitch), ssp = sin(spitch)
        /// Sleigh units (x forward, y up) to the team's.
        func q(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            let yy = y + sbob
            return CGPoint(x: (x * scp - yy * ssp) * sq, y: -(x * ssp + yy * scp))
        }
        func q(_ v: CGPoint) -> CGPoint { q(v.x, v.y) }
        func sshape(_ pts: [(CGFloat, CGFloat)], smooth: Bool = true) -> Path { SceneShapes.closed(pts.map { q($0.0, $0.1) }, smooth: smooth) }
        /// The sleigh's far side.
        func qf(_ x: CGFloat, _ y: CGFloat) -> CGPoint { q(x + layout.depth.x, y + layout.depth.y) }

        // Traces and reins are straps: the far set behind, the near in front.
        func strap(_ pts: [CGPoint], _ m: PaintColor, _ w: CGFloat, hi: Double) {
            g.fill(WelcomeSanta.ribbon(pts, thin(w, 0.3), thin(w, 0.3)), with: .color(light.at(m, hi * 0.75)))
        }
        func sag(_ a: CGPoint, _ b: CGPoint, _ amount: CGFloat) -> [CGPoint] {
            let m = (a + b) * 0.5 + CGPoint(x: 0, y: amount)
            return [a, (a + m) * 0.5 + CGPoint(x: 0, y: amount * 0.35), m, (m + b) * 0.5 + CGPoint(x: 0, y: amount * 0.35), b]
        }
        // The pairs out of step with each other; the far reindeer a little
        // behind the near.
        func pairPhase(_ i: Int) -> Double { phase + Double(i) * 0.31 }
        func farCenter(_ place: (center: CGPoint, size: CGFloat)) -> CGPoint {
            place.center + CGPoint(x: layout.far.x * place.size * sq, y: -layout.far.y * place.size)
        }

        // The far reindeer and their traces.
        var farCollars: [CGPoint] = []
        for (i, place) in places.enumerated().reversed() {
            farCollars.insert(reindeer(at: farCenter(place), size: place.size * layout.farScale, phase: pairPhase(i) + 0.13, far: true).collar, at: 0)
        }
        for i in places.indices {
            let from = i == 0 ? qf(Layout.hitch.x, Layout.hitch.y) : farCollars[i - 1] + CGPoint(x: -1.45 * places[i - 1].size * sq, y: 0.02)
            strap(sag(from, farCollars[i], 0.05), leather, 0.024, hi: 0.4)
        }

        // The sleigh's far runner and far side.
        let runner: [(CGFloat, CGFloat)] = [(-1.16, -0.33), (-1.04, -0.43), (-0.4, -0.45), (0.5, -0.45), (0.98, -0.42), (1.26, -0.30), (1.42, -0.08), (1.42, 0.14),
                                            (1.30, 0.24), (1.18, 0.18), (1.20, 0.07)]
        tint(WelcomeSanta.ribbon(runner.map { qf($0.0, $0.1) }, thin(0.045), thin(0.035)), gold, 0.3)
        for x in [-0.72, 0.62] as [CGFloat] {
            tint(SceneShapes.capsule(qf(x, -0.43), qf(x + 0.04, 0.02), thin(0.035), thin(0.035)), gold, 0.25)
        }
        let panelPts: [(CGFloat, CGFloat)] = [(-1.10, 1.04), (-0.98, 1.08), (-0.86, 0.98), (-0.80, 0.66), (-0.60, 0.52), (-0.10, 0.45), (0.38, 0.49), (0.70, 0.66),
                                              (0.90, 0.88), (1.04, 0.95), (1.13, 0.86), (1.06, 0.76), (1.02, 0.50), (0.95, 0.20), (0.76, 0.03), (0.0, -0.02),
                                              (-0.80, 0.0), (-1.02, 0.14), (-1.10, 0.52)]
        tint(SceneShapes.closed(panelPts.map { qf($0.0, $0.1) }), lacquer, 0.12)
        // The inside: the far side's inner face and the floor, in shadow.
        let rimLine: [(CGFloat, CGFloat)] = [(-0.84, 0.96), (-0.80, 0.66), (-0.60, 0.52), (-0.10, 0.45), (0.38, 0.49), (0.70, 0.66), (0.92, 0.88)]
        tint(SceneShapes.closed(rimLine.map { qf($0.0, $0.1) } + rimLine.reversed().map { q($0.0, $0.1) }), lacquer, 0.04)
        // Turned away, the back of the sleigh shows: the seat's back, lit
        // across its curve, joining the sides.
        if layout.depth.x < 0 {
            let back: [(CGFloat, CGFloat)] = [(-1.10, 1.04), (-1.12, 0.80), (-1.10, 0.52), (-1.02, 0.14)]
            let face = SceneShapes.closed(back.map { q($0.0, $0.1) } + back.reversed().map { qf($0.0, $0.1) })
            g.fill(face, with: light.form(lacquer, q(-1.1, 0.6), qf(-1.1, 0.6), lo: 0.05, hi: 0.8))
            paint(WelcomeSanta.ribbon([q(-1.10, 1.04), qf(-1.10, 1.04)], thin(0.04), thin(0.04)), gold, lo: 0.08, hi: 1.2)
        }

        // The sack of gifts in the back, two presents peeking out.
        func gift(_ c: CGPoint, _ w: CGFloat, _ h: CGFloat, _ turn: CGFloat, _ m: PaintColor, _ bow: PaintColor) {
            let ux = CGPoint(x: cos(turn), y: sin(turn)), uy = CGPoint(x: -sin(turn), y: cos(turn))
            func b(_ x: CGFloat, _ y: CGFloat) -> CGPoint { q(c + ux * x + uy * y) }
            paint(SceneShapes.closed([b(-w, -h), b(w, -h), b(w, h), b(-w, h)], smooth: false), m, lo: 0.05, hi: 1.05)
            tint(SceneShapes.closed([b(-w, h * 0.55), b(w, h * 0.55), b(w, h), b(-w, h)], smooth: false), m, 1.1, 0.5)
            paint(SceneShapes.closed([b(-w * 0.16, -h), b(w * 0.16, -h), b(w * 0.16, h), b(-w * 0.16, h)], smooth: false), bow, lo: 0.1, hi: 1.2)
            paint(SceneShapes.closed([b(-w * 0.05, h), b(-w * 0.55, h + 0.10), b(-w * 0.35, h + 0.02), b(w * 0.35, h + 0.02), b(w * 0.55, h + 0.10), b(w * 0.05, h)]),
                  bow, lo: 0.1, hi: 1.25)
        }
        gift(CGPoint(x: -1.08, y: 1.48), 0.15, 0.13, 0.30, boxGreen, suit)
        gift(CGPoint(x: -0.80, y: 1.46), 0.12, 0.11, -0.25, boxBlue, gold)
        let sack = sshape([(-0.80, 0.62), (-0.64, 0.92), (-0.66, 1.22), (-0.78, 1.40), (-0.92, 1.47), (-1.10, 1.42), (-1.27, 1.22), (-1.32, 0.92), (-1.20, 0.62)])
        paint(sack, sackCloth, lo: 0.04, hi: 1.05)
        rim(sack, sackCloth, 0.06, 1.25, 0.7)
        do {
            var folds = g
            folds.clip(to: sack)
            let dark = light.at(sackCloth, 0.05).opacity(0.7)
            folds.fill(sshape([(-0.86, 1.40), (-0.96, 1.18), (-0.92, 0.95), (-0.88, 1.18)]), with: .color(dark))
            folds.fill(sshape([(-1.14, 1.36), (-1.22, 1.10), (-1.16, 1.12)]), with: .color(dark))
        }
        paint(WelcomeSanta.ribbon([q(-1.10, 1.40), q(-0.94, 1.43), q(-0.78, 1.38)], thin(0.035), thin(0.035)), twine, lo: 0, hi: 1)

        // Santa: the far arm, then the body, the head and the near arm.
        let farShoulder = CGPoint(x: -0.28, y: 1.30), farElbow = CGPoint(x: 0.0, y: 1.00), hands = CGPoint(x: 0.30, y: 1.08)
        paint(SceneShapes.capsule(q(farShoulder), q(farElbow), 0.10, 0.09), suit, lo: 0, hi: 0.55, axis: (q(farShoulder), q(farElbow)), r: 0.1)
        paint(SceneShapes.capsule(q(farElbow), q(hands + CGPoint(x: 0.04, y: 0.04)), 0.09, 0.08), suit, lo: 0, hi: 0.6, axis: (q(farElbow), q(hands)), r: 0.09)
        g.fill(disc(q(hands + CGPoint(x: 0.08, y: 0.05)), 0.065), with: .color(light.at(glove, 0.4)))

        // The coat, its fur trim down the front, the belt and its buckle.
        let torso = sshape([(-0.72, 0.52), (-0.72, 0.92), (-0.62, 1.26), (-0.44, 1.40), (-0.20, 1.40), (-0.06, 1.24), (0.08, 0.98), (0.12, 0.72), (0.02, 0.52)])
        paint(torso, suit, lo: 0.03, hi: 1.05)
        rim(torso, suit, 0.06, 1.2, 0.75)
        let thigh = SceneShapes.capsule(q(-0.30, 0.66), q(0.36, 0.70), 0.19, 0.16)
        paint(thigh, suit, lo: 0.02, hi: 1.0, axis: (q(-0.30, 0.66), q(0.36, 0.70)), r: 0.18)
        rim(thigh, suit, 0.05, 1.2, 0.7)
        do {
            var trim = g
            trim.clip(to: torso)
            trim.fill(sshape([(0.16, 1.30), (-0.03, 1.30), (0.03, 1.0), (0.06, 0.70), (0.22, 0.70)]), with: light.form(fur, q(-0.1, 1.0), q(0.12, 1.0), lo: 0.1, hi: 1.05))
            trim.fill(sshape([(-0.80, 0.86), (0.20, 0.86), (0.20, 0.72), (-0.80, 0.72)], smooth: false), with: light.form(belt, q(0, 0.70), q(0, 0.88), lo: 0, hi: 1.4))
        }
        paint(sshape([(0.02, 0.89), (0.14, 0.89), (0.14, 0.69), (0.02, 0.69)], smooth: false), gold, lo: 0.1, hi: 1.3)

        // The head: a face in profile, a rosy nose, the white beard swept back.
        let face = sshape([(-0.26, 1.71), (-0.15, 1.67), (-0.12, 1.61), (-0.08, 1.56), (-0.12, 1.50), (-0.22, 1.46), (-0.38, 1.50), (-0.42, 1.63)])
        paint(face, skin, lo: 0.08, hi: 1.1)
        g.fill(disc(q(-0.22, 1.555), 0.05), with: .radialGradient(PaintGradient(colors: [light.at(rosy, 0.9).opacity(0.7), light.at(rosy, 0.9).opacity(0)]),
                                                                  center: q(-0.22, 1.555), startRadius: 0, endRadius: 0.05))
        let beard = sshape([(-0.44, 1.60), (-0.30, 1.50), (-0.16, 1.50), (-0.06, 1.46), (-0.02, 1.32), (-0.07, 1.16), (-0.14, 1.06), (-0.22, 1.12), (-0.32, 1.22),
                            (-0.40, 1.30), (-0.48, 1.44)])
        paint(beard, fur, lo: 0.12, hi: 1.08)
        rim(beard, fur, 0.04, 1.25, 0.8)
        do {
            var locks = g
            locks.clip(to: beard)
            let shade = light.at(fur, 0.25).opacity(0.7)
            locks.fill(sshape([(-0.30, 1.42), (-0.22, 1.28), (-0.16, 1.12), (-0.20, 1.26), (-0.26, 1.36)]), with: .color(shade))
            locks.fill(sshape([(-0.12, 1.40), (-0.10, 1.26), (-0.08, 1.18), (-0.06, 1.30)]), with: .color(shade))
        }
        // The moustache, curling back over the cheek; the nose; an eye under
        // a bushy white brow.
        paint(sshape([(-0.07, 1.535), (-0.12, 1.49), (-0.22, 1.48), (-0.30, 1.52), (-0.20, 1.515), (-0.12, 1.53)]), fur, lo: 0.15, hi: 1.12)
        ball(disc(q(-0.085, 1.565), 0.042), rosy, lo: 0.2, hi: 1.15)
        g.fill(disc(q(-0.17, 1.625), thin(0.018, 0.3)), with: .color(light.at(belt, 0.3)))
        paint(sshape([(-0.24, 1.66), (-0.13, 1.665), (-0.11, 1.64), (-0.20, 1.645)]), fur, lo: 0.2, hi: 1.15)

        // The hat: a fur brim, the red stocking blown back, its pompom
        // bobbing twice a stride.
        let flap = CGFloat(0.05 * sin(2 * ph))
        let tip = CGPoint(x: -0.86, y: 1.78 + flap)
        let hat = sshape([(-0.44, 1.68), (-0.16, 1.72), (-0.22, 1.85), (-0.40, 1.92), (-0.60, 1.90), (tip.x + 0.06, tip.y + 0.03), (tip.x, tip.y), (tip.x + 0.10, tip.y - 0.06),
                          (-0.56, 1.78)])
        paint(hat, suit, lo: 0.03, hi: 1.05)
        rim(hat, suit, 0.045, 1.2, 0.8)
        paint(SceneShapes.capsule(q(-0.45, 1.66), q(-0.14, 1.71), 0.06, 0.055), fur, lo: 0.12, hi: 1.1, axis: (q(-0.45, 1.66), q(-0.14, 1.71)), r: 0.06)
        ball(disc(q(tip.x - 0.03, tip.y - 0.02), 0.085), fur, lo: 0.15, hi: 1.12)

        // The near arm, out to the reins: a sleeve, a fur cuff, a glove.
        let shoulder = CGPoint(x: -0.36, y: 1.30), elbow = CGPoint(x: -0.14, y: 0.98)
        let sleeve = SceneShapes.capsule(q(shoulder), q(elbow), 0.115, 0.10)
        paint(sleeve, suit, lo: 0.02, hi: 1.05, axis: (q(shoulder), q(elbow)), r: 0.11)
        paint(SceneShapes.capsule(q(elbow), q(hands), 0.10, 0.085), suit, lo: 0.02, hi: 1.05, axis: (q(elbow), q(hands)), r: 0.1)
        rim(sleeve, suit, 0.04, 1.2, 0.7)
        let cuffAt = elbow + (hands - elbow) * 0.78
        paint(SceneShapes.capsule(q(cuffAt), q(cuffAt + (hands - elbow).unit * 0.06), 0.105, 0.105), fur, lo: 0.1, hi: 1.08)
        ball(disc(q(hands + CGPoint(x: 0.02, y: 0.0)), 0.075), glove, lo: 0, hi: 1.3)

        // The near side: lacquered, a gold rail along its top, a recessed
        // panel and a gold scroll; the near runner below.
        let panel = sshape(panelPts)
        paint(panel, lacquer, lo: 0.04, hi: 1.1)
        do {
            var inset = g
            inset.clip(to: panel)
            let recess = sshape([(-0.66, 0.40), (0.30, 0.34), (0.66, 0.50), (0.80, 0.34), (0.66, 0.14), (0.0, 0.10), (-0.66, 0.14), (-0.82, 0.26)])
            inset.fill(recess.offsetBy(dx: toward.x * 0.025, dy: toward.y * 0.025), with: .color(light.at(lacquer, 1.2).opacity(0.6)))
            inset.fill(recess, with: .color(light.at(lacquer, 0.15).opacity(0.9)))
            inset.fill(sshape([(-1.0, 0.92), (-0.92, 0.95), (-0.94, 0.30), (-1.02, 0.40)]), with: .color(light.at(lacquer, 1.4).opacity(0.5)))
        }
        rim(panel, lacquer, 0.05, 1.5, 0.7)
        let rail = WelcomeSanta.ribbon([q(-1.08, 1.04), q(-0.92, 1.03), q(-0.84, 0.92), q(-0.78, 0.66), q(-0.58, 0.535), q(-0.10, 0.465), q(0.38, 0.505), q(0.70, 0.675),
                                        q(0.90, 0.89), q(1.03, 0.94)], thin(0.04), thin(0.04))
        paint(rail, gold, lo: 0.08, hi: 1.3)
        paint(WelcomeSanta.ribbon([q(0.40, 0.30), q(0.56, 0.36), q(0.66, 0.28), q(0.60, 0.20), q(0.53, 0.25)], thin(0.03), thin(0.02)), gold, lo: 0.1, hi: 1.25)
        for x in [-0.72, 0.62] as [CGFloat] {
            paint(SceneShapes.capsule(q(x, -0.43), q(x + 0.04, 0.02), thin(0.04), thin(0.04)), gold, lo: 0.05, hi: 1.1, axis: (q(x, -0.43), q(x + 0.04, 0.02)), r: 0.04)
        }
        let nearRunner = WelcomeSanta.ribbon(runner.map { q($0.0, $0.1) }, thin(0.05), thin(0.04))
        paint(nearRunner, gold, lo: 0.06, hi: 1.3)
        rim(nearRunner, gold, 0.02, 1.6, 0.8)

        // The near reindeer, their traces, and the reins.
        var near: [(collar: CGPoint, mouth: CGPoint)] = []
        for (i, place) in places.enumerated().reversed() {
            near.insert(reindeer(at: place.center, size: place.size, phase: pairPhase(i), far: false), at: 0)
        }
        for i in places.indices {
            strap(sag(i == 0 ? q(Layout.hitch) : near[i - 1].collar, near[i].collar, 0.04), leather, 0.026, hi: 0.95)
        }
        strap(sag(q(hands + CGPoint(x: 0.06, y: 0.02)), near[0].mouth, 0.10), leather.mix(with: belt, by: 0.4), 0.02, hi: 0.9)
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
