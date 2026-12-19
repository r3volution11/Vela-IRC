// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Savage
import SwiftUI
import VelaCore

// MARK: - The exits, while one is picked

/// How Santa leaves the sky, in a burst of speed. Three to choose from
/// while Doug C. Hardester picks one (`--lightspeed a|b|c`); the others go
/// once he has. Each takes under a second.
nonisolated enum SantaExit: String, CaseIterable, Sendable {
    /// A: the team stretches into streaks of light along its heading, with
    /// a small flash at their head, and is gone.
    case streaks = "a"
    /// B: the stars near him stretch into streaks from a point ahead of the
    /// sleigh (by day, streaks of sunlight); the team shrinks into that
    /// point with a flash, and the stars snap back.
    case starfield = "b"
    /// C: the team draws together into one bright star, like the scene's
    /// own, which shoots away with a tail and leaves a few sparkles.
    case shootingStar = "c"

    /// Seconds from the jump to gone.
    var duration: Double {
        switch self {
        case .streaks: 0.45
        case .starfield: 0.9
        case .shootingStar: 0.85
        }
    }
}

/// With Reduce Motion, what shows instead of the flight.
enum SantaStill: String, CaseIterable, Sendable {
    /// Santa small and still in the sky, on his way past the moon or sun.
    case small
    /// Nothing.
    case none
}

/// Santa's options from the launch arguments, in demo mode and Debug
/// builds: `--lightspeed a|b|c` (the exit), `--santa now` (flies a second
/// after the scene appears, on any date), `--santa loop` (again and again,
/// to measure it) and `--santa-still small|none` (with Reduce Motion).
enum SantaOptions {
    static let exit: SantaExit = SnowOptions.argument("--lightspeed").flatMap(SantaExit.init(rawValue:)) ?? .streaks
    static let fliesNow = ["now", "loop"].contains(SnowOptions.argument("--santa"))
    static let loops = SnowOptions.argument("--santa") == "loop"
    static let still: SantaStill = SnowOptions.argument("--santa-still").flatMap(SantaStill.init(rawValue:)) ?? .small
}

// MARK: - The flight

/// Santa's flight across the welcome scene's sky: in from the right, low,
/// rising on a gentle arc across the moon (by day, the sun) into the open
/// sky, then gone in a burst of speed. Pure: where the team is follows
/// from the time alone.
nonisolated struct SantaFlight: Sendable {
    let exit: SantaExit

    /// Seconds after the scene appears before he comes.
    static let delay: Double = 3
    /// The same, with `--santa now`.
    static let nowDelay: Double = 1
    /// Seconds to cross the sky, before the jump.
    static let crossing: Double = 5
    /// He flies at most once in this many seconds.
    static let rest: TimeInterval = 3600
    /// The team's length, as a share of the scene's width.
    static let length = 0.19

    var duration: Double { Self.crossing + exit.duration }

    /// The arc, as shares of the scene: a quadratic curve across the moon
    /// (or the sun), at 0.74, 0.24, halfway, to the open sky on the left.
    static let start = CGPoint(x: 1.20, y: 0.40)
    static let bend = CGPoint(x: 0.70, y: 0.17)
    static let end = CGPoint(x: 0.28, y: 0.13)

    static func point(_ u: Double) -> CGPoint {
        let a = (1 - u) * (1 - u), b = 2 * u * (1 - u), c = u * u
        return CGPoint(x: a * start.x + b * bend.x + c * end.x, y: a * start.y + b * bend.y + c * end.y)
    }

    static func velocity(_ u: Double) -> CGPoint {
        CGPoint(x: 2 * (1 - u) * (bend.x - start.x) + 2 * u * (end.x - bend.x),
                y: 2 * (1 - u) * (bend.y - start.y) + 2 * u * (end.y - bend.y))
    }

    /// Where the team is at one moment.
    struct Pose: Equatable {
        /// The team's middle, in points.
        var center: CGPoint
        /// Its heading, in radians (0 is to the right; y grows downward).
        var heading: Double
        /// The reindeer's gallop, in strides.
        var gallop: Double
        /// How far through the exit, 0–1, once it has begun.
        var exit: Double?
    }

    /// The team at `time` seconds into the flight, in a scene of `size`, or
    /// nil before it comes and after it's gone.
    func pose(at time: Double, size: CGSize) -> Pose? {
        guard time >= 0, time <= duration, size.width > 0, size.height > 0 else { return nil }
        let u = min(1, time / Self.crossing)
        let p = Self.point(u), v = Self.velocity(u)
        return Pose(
            center: CGPoint(x: p.x * size.width, y: p.y * size.height),
            heading: atan2(v.y * size.height, v.x * size.width),
            gallop: time * 2.2,
            exit: time > Self.crossing ? min(1, (time - Self.crossing) / exit.duration) : nil
        )
    }

    /// With Reduce Motion: where he's shown, small and still, across the
    /// moon (or the sun).
    func stillPose(size: CGSize) -> Pose {
        let u = 0.48
        let p = Self.point(u), v = Self.velocity(u)
        return Pose(center: CGPoint(x: p.x * size.width, y: p.y * size.height),
                    heading: atan2(v.y * size.height, v.x * size.width), gallop: 0.25, exit: nil)
    }
}

/// When Santa last flew, so he flies at most once an hour.
@MainActor
enum SantaSchedule {
    static var lastFlight: Date?

    static func mayFly(at date: Date) -> Bool {
        SantaOptions.fliesNow || lastFlight.map { date.timeIntervalSince($0) >= SantaFlight.rest } ?? true
    }
}

// MARK: - The view

/// Santa over the welcome scene: once each time the scene appears, a few
/// seconds in, at most once an hour, December 1–25 (`HolidayTouch.santa`).
/// It draws only while he flies, about six seconds; otherwise it's nothing
/// at all. The same rules as the snow stop it: off screen, Vela not in
/// front, Low Power Mode. With Reduce Motion he's small and still in the
/// sky instead. Decorative: hidden from VoiceOver, never takes hits.
struct SantaFlybyView: View {
    let scene: WelcomeScene
    var isShown = true

    @Environment(\.reducesMotion) private var reducesMotion
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.scenePhase) private var scenePhase
    @State private var isVisible = false
    @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    /// When the flight under way began.
    @State private var flightStart: Date?

    /// In a clip, how long the sky is empty before he comes.
    static let clipLeadIn: Double = 0.5

    var body: some View {
        let flight = SantaFlight(exit: SantaOptions.exit)
        let mayFly = SnowfallView.moves(
            reducesMotion: reducesMotion, isVisible: isVisible && isShown, isLowPower: isLowPower,
            isInFront: SnowOptions.fallsInBackground || (appearsActive && scenePhase == .active)
        )
        #if DEBUG
        let frameTime = SnowFrameClock.shared.time
        #else
        let frameTime: Double? = nil
        #endif
        Group {
            if let frameTime {
                SantaCanvas(scene: scene, flight: flight, time: frameTime - SnowOptions.stillTime - Self.clipLeadIn)
            } else if let flightStart {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                    SantaCanvas(scene: scene, flight: flight, time: context.date.timeIntervalSince(flightStart))
                }
            } else if reducesMotion, SantaOptions.still == .small {
                SantaCanvas(scene: scene, flight: flight, time: nil)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in
            isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        // A flight each time he may fly; called off when he no longer may.
        .task(id: mayFly && frameTime == nil) {
            flightStart = nil
            guard mayFly, frameTime == nil else { return }
            repeat {
                try? await Task.sleep(for: .seconds(SantaOptions.fliesNow ? SantaFlight.nowDelay : SantaFlight.delay))
                guard !Task.isCancelled, SantaSchedule.mayFly(at: Date()) else { return }
                SantaSchedule.lastFlight = Date()
                flightStart = Date()
                try? await Task.sleep(for: .seconds(flight.duration))
                flightStart = nil
            } while SantaOptions.loops && !Task.isCancelled
        }
    }
}

/// One moment of the flight (or, with `time` nil, the still), faded at
/// the scene's soft edges as the scene is.
private struct SantaCanvas: View {
    let scene: WelcomeScene
    let flight: SantaFlight
    let time: Double?

    var body: some View {
        Canvas { context, size in
            SantaArt.draw(&context, size: size, scene: scene, flight: flight, time: time)
        }
        .mask(WelcomeEdgeFade())
    }
}

/// The welcome scene's own fade at its sides and foot, as a mask.
private struct WelcomeEdgeFade: View {
    var body: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.4), location: 0.05),
                               .init(color: .black, location: 0.16), .init(color: .black, location: 0.84),
                               .init(color: .black.opacity(0.4), location: 0.95), .init(color: .clear, location: 1)],
                       startPoint: .leading, endPoint: .trailing)
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.10),
                                         .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
    }
}

// MARK: - Drawing

/// Santa's drawing: the team, and its exit.
nonisolated enum SantaArt {
    /// The flight at `time` (nil: the still, small).
    static func draw(_ context: inout GraphicsContext, size: CGSize, scene: WelcomeScene, flight: SantaFlight, time: Double?) {
        let p = WelcomeArt.Palette(scene)
        let W = size.width
        let length = SantaFlight.length * W
        guard let time else {
            let pose = flight.stillPose(size: size)
            drawTeam(&context, pose: pose, length: length * 0.55, palette: p)
            return
        }
        guard let pose = flight.pose(at: time, size: size) else { return }
        guard let e = pose.exit else {
            drawTeam(&context, pose: pose, length: length, palette: p)
            return
        }
        switch flight.exit {
        case .streaks: drawStreaks(&context, pose: pose, e: e, length: length, size: size, palette: p)
        case .starfield: drawStarfield(&context, pose: pose, e: e, length: length, size: size, palette: p)
        case .shootingStar: drawShootingStar(&context, pose: pose, e: e, length: length, size: size, palette: p)
        }
    }

    // MARK: The team

    /// The team, `length` points long, as `pose` has it. A stand-in until
    /// the drawn sleigh and reindeer land: the shapes only.
    static func drawTeam(_ context: inout GraphicsContext, pose: SantaFlight.Pose, length: CGFloat, palette p: WelcomeArt.Palette,
                         stretch: CGFloat = 1, squash: CGFloat = 1, opacity: Double = 1) {
        guard opacity > 0.01, length > 0.5 else { return }
        var g = context
        g.opacity = opacity
        g.translateBy(x: pose.center.x, y: pose.center.y)
        g.rotate(by: .radians(pose.heading))
        // Heading left, the team is turned around, not upside down.
        if cos(pose.heading) < 0 { g.scaleBy(x: 1, y: -1) }
        g.scaleBy(x: length * stretch, y: length * squash)
        var painter = CanvasPainter(context: g)
        SantaPlaceholder.draw(into: &painter, gallopPhase: pose.gallop, night: p.night, body: p.front, rim: p.night ? p.light : p.lit)
    }

    // MARK: A: streaks

    static func drawStreaks(_ context: inout GraphicsContext, pose: SantaFlight.Pose, e: Double, length: CGFloat, size: CGSize, palette p: WelcomeArt.Palette) {
        let W = size.width
        let h = CGPoint(x: cos(pose.heading), y: sin(pose.heading)), n = CGPoint(x: -h.y, y: h.x)
        // The team stretches along its heading and thins as it goes.
        drawTeam(&context, pose: pose, length: length, palette: p, stretch: 1 + 2.2 * e, squash: max(0.2, 1 - 0.7 * e),
                 opacity: 1 - smooth(0, 0.45, e))
        // Its streaks rush ahead, then their tails catch up.
        let lead = length * 0.5 + W * 1.1 * pow(e, 1.6)
        let tailLength = length * (0.7 + 2.4 * e) * (1 - smooth(0.55, 1, e))
        let fade = smooth(0, 0.08, e) * (1 - smooth(0.75, 1, e))
        let color = p.night ? p.star : PaintColor.white.mix(with: p.light, by: 0.25)
        for k in 0..<7 {
            let across = (Double(k) - 3) / 3 * 0.07 * length
            let head = CGPoint(x: pose.center.x + h.x * lead + n.x * across, y: pose.center.y + h.y * lead + n.y * across)
            let tail = CGPoint(x: head.x - h.x * tailLength * (0.75 + 0.25 * cos(Double(k) * 1.7)), y: head.y - h.y * tailLength * (0.75 + 0.25 * cos(Double(k) * 1.7)))
            var line = Path()
            line.move(to: tail)
            line.addLine(to: head)
            let width = W / 600 * (k == 3 ? 2.6 : 1.7)
            // A soft glow, then the bright line.
            context.stroke(line, with: .linearGradient(Gradient(colors: [Color(p.glow.opacity(0)), Color(p.glow.opacity(0.25 * fade))]), startPoint: tail, endPoint: head),
                           style: StrokeStyle(lineWidth: width * 2.2, lineCap: .round))
            context.stroke(line, with: .linearGradient(Gradient(colors: [Color(color.opacity(0)), Color(color.opacity(fade))]), startPoint: tail, endPoint: head),
                           style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
        // A small flash at their head.
        let flash = bump(0.08, 0.25, 0.55, e)
        flashAt(&context, CGPoint(x: pose.center.x + h.x * lead, y: pose.center.y + h.y * lead), radius: 0.035 * W, strength: flash, palette: p)
    }

    // MARK: B: the stars stretch

    static func drawStarfield(_ context: inout GraphicsContext, pose: SantaFlight.Pose, e: Double, length: CGFloat, size: CGSize, palette p: WelcomeArt.Palette) {
        let W = size.width
        let h = CGPoint(x: cos(pose.heading), y: sin(pose.heading))
        let vanish = CGPoint(x: pose.center.x + h.x * 0.12 * W, y: pose.center.y + h.y * 0.12 * W)
        // Stretch out, hold a moment, snap back.
        let stretch = e < 0.45 ? pow(e / 0.45, 2) : e < 0.6 ? 1 : 1 - smooth(0.6, 0.74, e)
        let reach = 0.5 * W
        // The streaks stay in the sky, above the mountains.
        let skyline = 0.30 * size.height
        if p.night {
            let sky = WelcomeArt.nightStars(size: size)
            let stars = sky.scattered.map { ($0.point, $0.radius, $0.brightness) } + sky.vela.map { ($0.point, $0.radius, 1.0) }
            for (q, r, b) in stars {
                let dx = q.x - vanish.x, dy = q.y - vanish.y
                let d = hypot(dx, dy)
                guard d > 1, d < reach, stretch > 0.001 else { continue }
                let falloff = (1 - smooth(0.55 * reach, reach, d)) * (1 - smooth(0.7 * skyline, skyline, q.y))
                guard falloff > 0.01 else { continue }
                var streak = stretch * falloff * (0.04 * W + 0.38 * d)
                if dy > 0 { streak = min(streak, max(0, skyline - q.y) * d / dy) }
                let end = CGPoint(x: q.x + dx / d * streak, y: q.y + dy / d * streak)
                var line = Path()
                line.move(to: q)
                line.addLine(to: end)
                context.stroke(line, with: .linearGradient(Gradient(colors: [Color(p.star.opacity(b * falloff)), Color(p.star.opacity(0))]), startPoint: q, endPoint: end),
                               style: StrokeStyle(lineWidth: max(0.8, r * 1.5), lineCap: .round))
            }
        } else {
            // By day, streaks of sunlight.
            var rng = SceneRandom(state: 0x5A17)
            let light = PaintColor.white.mix(with: p.light, by: 0.3)
            for _ in 0..<30 {
                let angle = rng.range(0, 2 * .pi)
                let from = (0.02 + rng.range(0, 0.05)) * W
                var long = stretch * rng.range(0.12, 0.38) * W
                let dir = CGPoint(x: cos(angle), y: sin(angle))
                let a = CGPoint(x: vanish.x + dir.x * from, y: vanish.y + dir.y * from)
                if dir.y > 0 { long = min(long, max(0, skyline - a.y) / dir.y) }
                guard long > 0.5 else { continue }
                let b = CGPoint(x: a.x + dir.x * long, y: a.y + dir.y * long)
                var line = Path()
                line.move(to: a)
                line.addLine(to: b)
                context.stroke(line, with: .linearGradient(Gradient(colors: [Color(light.opacity(0.85 * stretch)), Color(light.opacity(0))]), startPoint: a, endPoint: b),
                               style: StrokeStyle(lineWidth: W / 600 * rng.range(1.0, 2.6), lineCap: .round))
            }
        }
        // The team shrinks into the point ahead.
        let into = smooth(0, 0.45, e)
        var shrinking = pose
        shrinking.center = CGPoint(x: pose.center.x + (vanish.x - pose.center.x) * into, y: pose.center.y + (vanish.y - pose.center.y) * into)
        drawTeam(&context, pose: shrinking, length: length * (1 - into), palette: p, opacity: 1 - smooth(0.25, 0.45, e))
        flashAt(&context, vanish, radius: 0.07 * W, strength: bump(0.36, 0.47, 0.66, e), palette: p)
    }

    // MARK: C: a shooting star

    static func drawShootingStar(_ context: inout GraphicsContext, pose: SantaFlight.Pose, e: Double, length: CGFloat, size: CGSize, palette p: WelcomeArt.Palette) {
        let W = size.width
        let h = CGPoint(x: cos(pose.heading), y: sin(pose.heading))
        let color = p.night ? p.star : PaintColor.white
        // The team draws together into one point.
        let gather = smooth(0, 0.3, e)
        drawTeam(&context, pose: pose, length: length * (1 - gather), palette: p, opacity: 1 - smooth(0.15, 0.3, e))
        // A star there, which shoots away.
        let k = max(0, (e - 0.3) / 0.7)
        let travel = W * 0.8 * pow(k, 2.2)
        let at = CGPoint(x: pose.center.x + h.x * travel, y: pose.center.y + h.y * travel)
        let core = W / 300 * 2.4 * smooth(0.1, 0.3, e) * (1 - smooth(0.8, 1, e))
        // A small flash as the star lights.
        flashAt(&context, pose.center, radius: 0.035 * W, strength: bump(0.18, 0.3, 0.5, e), palette: p)
        if k > 0 {
            // Its tail tapers to nothing behind it, in a soft glow.
            let tail = W * (0.02 + 0.3 * k) * (1 - smooth(0.85, 1, e))
            let from = CGPoint(x: at.x - h.x * tail, y: at.y - h.y * tail)
            let n = CGPoint(x: -h.y, y: h.x)
            let half = max(0.6, core * 0.8)
            for (spread, opacity, tint) in [(3.2, 0.10, p.glow), (2.0, 0.16, p.glow), (1.0, 0.9, color)] {
                var wedge = Path()
                wedge.move(to: from)
                wedge.addLine(to: CGPoint(x: at.x + n.x * half * spread, y: at.y + n.y * half * spread))
                wedge.addLine(to: CGPoint(x: at.x - n.x * half * spread, y: at.y - n.y * half * spread))
                wedge.closeSubpath()
                context.fill(wedge, with: .linearGradient(Gradient(colors: [Color(tint.opacity(0)), Color(tint.opacity(opacity))]), startPoint: from, endPoint: at))
            }
        }
        var painter = CanvasPainter(context: context)
        if core > 0.05 {
            WelcomeArt.drawStar(&painter, at, core: core, color: color, glow: 5.5, spikes: 5, angle: 0.12)
        }
        // A few sparkles left behind, twinkling out.
        var rng = SceneRandom(state: 0x5B4C)
        for i in 0..<6 {
            let offset = CGPoint(x: rng.range(-0.05, 0.05) * W, y: rng.range(-0.025, 0.025) * W)
            let twinkle = sin(.pi * k) * (0.55 + 0.45 * sin(k * 22 + Double(i) * 1.9))
            guard k > 0, twinkle > 0.05 else { continue }
            let r = W / 300 * rng.range(0.5, 1.0)
            WelcomeArt.drawStar(&painter, CGPoint(x: pose.center.x + offset.x, y: pose.center.y + offset.y), core: r, color: color,
                                glow: 4, spikes: 3.5, angle: 0.12, opacity: twinkle)
        }
    }

    // MARK: Helpers

    /// A soft, round flash of light.
    static func flashAt(_ context: inout GraphicsContext, _ c: CGPoint, radius: CGFloat, strength: Double, palette p: WelcomeArt.Palette) {
        guard strength > 0.01 else { return }
        let r = radius * (0.6 + 0.4 * strength)
        let white = PaintColor.white
        context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                     with: .radialGradient(Gradient(stops: [.init(color: Color(white.opacity(strength)), location: 0),
                                                            .init(color: Color(p.glow.opacity(0.55 * strength)), location: 0.25),
                                                            .init(color: Color(p.glow.opacity(0)), location: 1)]),
                                           center: c, startRadius: 0, endRadius: r))
    }

    /// 0 before `a`, 1 after `b`, smooth between.
    static func smooth(_ a: Double, _ b: Double, _ v: Double) -> Double {
        let t = min(1, max(0, (v - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    /// Rises from `a` to its peak at `peak`, falls back by `b`.
    static func bump(_ a: Double, _ peak: Double, _ b: Double, _ v: Double) -> Double {
        v < peak ? smooth(a, peak, v) : 1 - smooth(peak, b, v)
    }
}

/// A stand-in for Santa's sleigh and reindeer, until the drawn ones land:
/// flat shaded shapes, one unit long, heading right, centered on the
/// origin.
nonisolated enum SantaPlaceholder {
    static func draw<Surface: Painter>(into painter: inout Surface, gallopPhase: Double, night: Bool, body: PaintColor, rim: PaintColor) {
        let shade = Paint.linearGradient(PaintGradient(colors: [body.mix(with: rim, by: night ? 0.38 : 0.15), body.mix(with: rim, by: night ? 0.08 : 0)]),
                                         startPoint: CGPoint(x: 0, y: -0.12), endPoint: CGPoint(x: 0, y: 0.08))
        var shapes = Path()
        // The sleigh, with Santa and his sack.
        shapes.addRoundedRect(in: CGRect(x: -0.50, y: -0.065, width: 0.24, height: 0.075), cornerSize: CGSize(width: 0.03, height: 0.03))
        shapes.addEllipse(in: CGRect(x: -0.29, y: -0.085, width: 0.06, height: 0.06))
        shapes.addRoundedRect(in: CGRect(x: -0.52, y: 0.022, width: 0.32, height: 0.014), cornerSize: CGSize(width: 0.007, height: 0.007))
        shapes.addEllipse(in: CGRect(x: -0.43, y: -0.13, width: 0.07, height: 0.08))
        shapes.addEllipse(in: CGRect(x: -0.415, y: -0.165, width: 0.04, height: 0.04))
        shapes.addEllipse(in: CGRect(x: -0.50, y: -0.125, width: 0.075, height: 0.07))
        // The traces.
        shapes.addRoundedRect(in: CGRect(x: -0.26, y: -0.045, width: 0.66, height: 0.008), cornerSize: CGSize(width: 0.004, height: 0.004))
        // Four reindeer, galloping.
        for (i, x) in [-0.13, 0.05, 0.23, 0.41].enumerated() {
            let stride = sin(2 * .pi * (gallopPhase + Double(i) * 0.18))
            let lift = 0.012 * stride
            shapes.addEllipse(in: CGRect(x: x - 0.055, y: -0.075 + lift, width: 0.11, height: 0.045))
            shapes.addEllipse(in: CGRect(x: x + 0.045, y: -0.115 + lift, width: 0.045, height: 0.03))
            shapes.addRoundedRect(in: CGRect(x: x + 0.035, y: -0.1 + lift, width: 0.02, height: 0.04), cornerSize: CGSize(width: 0.008, height: 0.008))
            // Antlers.
            shapes.addEllipse(in: CGRect(x: x + 0.05, y: -0.145 + lift, width: 0.012, height: 0.035))
            shapes.addEllipse(in: CGRect(x: x + 0.065, y: -0.15 + lift, width: 0.025, height: 0.01))
            // Legs, reaching and folding.
            for (leg, side) in [(x + 0.035, 1.0), (x - 0.04, -1.0)] {
                let swing = 0.025 * stride * side
                shapes.addRoundedRect(in: CGRect(x: leg + swing - 0.005, y: -0.045 + lift, width: 0.012, height: 0.05), cornerSize: CGSize(width: 0.005, height: 0.005))
            }
        }
        painter.fill(shapes, with: shade, style: FillStyle())
    }
}
