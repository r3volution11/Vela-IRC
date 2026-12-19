// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Savage
import SwiftUI
import VelaCore

/// With Reduce Motion, what shows instead of the flight.
enum SantaStill: String, CaseIterable, Sendable {
    /// Santa small and still in the sky, on his way past the moon or sun.
    case small
    /// Nothing.
    case none
}

/// Santa's options from the launch arguments, in demo mode and Debug
/// builds: `--santa now` (flies a second after the scene appears, on any
/// date), `--santa loop` (again and again, to measure it), `--santa-still
/// small|none` (with Reduce Motion), `--santa-canvas` (draws the whole
/// flight frame by frame, to compare), `--santa-delay <seconds>` and
/// `--santa-look a|b|c` (the team; Debug builds).
enum SantaOptions {
    static let drawsEveryFrame = SnowOptions.has("--santa-canvas")
    /// `--santa-delay <seconds>`: how long after the scene appears he
    /// comes, in place of the usual wait (for measuring).
    static let delay = SnowOptions.argument("--santa-delay").flatMap(Double.init)
    nonisolated static let look = WelcomeSanta.look(from: ProcessInfo.processInfo.arguments) ?? .b
    static let fliesNow = ["now", "loop"].contains(SnowOptions.argument("--santa"))
    static let loops = SnowOptions.argument("--santa") == "loop"
    static let still: SantaStill = SnowOptions.argument("--santa-still").flatMap(SantaStill.init(rawValue:)) ?? .small
}

// MARK: - The flight

/// Santa's flight across the welcome scene's sky: in from the right, low,
/// rising on a gentle arc across the moon (by day, the sun) into the open
/// sky, then gone in a burst of speed: the stars near him stretch out from a
/// point ahead of the sleigh (by day, streaks of sunlight), the team dives
/// into it with a flash, and the stars snap back and glint (`SantaSparkle`).
/// Pure: where the team is follows from the time alone.
nonisolated struct SantaFlight: Sendable {
    /// Seconds after the scene appears before he comes.
    static let delay: Double = 3
    /// The same, with `--santa now`.
    static let nowDelay: Double = 1
    /// Seconds to cross the sky, before the jump.
    static let crossing: Double = 5
    /// How long before he comes his pictures start to be drawn, so
    /// they're ready in time even on the slowest Macs, and held no longer
    /// than that.
    static let drawingLead: Double = 1.5
    /// The team's length, as a share of the scene's width.
    static let length = 0.19
    /// The reindeer's strides a second.
    static let strides = 2.2
    /// Seconds from the jump to gone: the stars stretch, he dives into the
    /// point ahead and flashes, and they snap back.
    static let exit: Double = 0.9
    /// How far ahead of the team, at the jump, the point it dives into
    /// is, as a share of the scene's width.
    static let vanishAhead = 0.12

    var duration: Double { Self.crossing + Self.exit }

    /// The arc, as shares of the scene: a quadratic curve across the moon
    /// (or the sun, `WelcomeArt.lightSpot`), halfway, to the open sky on the
    /// left.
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
            gallop: time * Self.strides,
            exit: time > Self.crossing ? min(1, (time - Self.crossing) / Self.exit) : nil
        )
    }

    /// Where the team vanishes: the point ahead of it at the jump.
    func vanishPoint(size: CGSize) -> CGPoint {
        let p = Self.point(1), v = Self.velocity(1)
        let heading = atan2(v.y * size.height, v.x * size.width)
        return CGPoint(x: p.x * size.width + cos(heading) * Self.vanishAhead * size.width,
                       y: p.y * size.height + sin(heading) * Self.vanishAhead * size.width)
    }

    /// The team's speed as the crossing ends, in points a second.
    func endSpeed(size: CGSize) -> Double {
        let v = Self.velocity(1)
        return hypot(v.x * size.width, v.y * size.height) / Self.crossing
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

// MARK: - The view

/// Santa over the welcome scene: once each time the scene appears, a few
/// seconds in, at most once an hour, December 1–25 (`HolidayTouch.santa`).
/// It's nothing at all unless he flies, about seven seconds. While he
/// crosses the sky, Core Animation moves pictures of the team drawn just
/// before (`SantaFilm`, `SantaLayers`), and it plays the stars' glints
/// after he's gone (`SantaGlints`), so Vela draws nothing frame by frame
/// but the exit, under a second. The same rules as the snow stop it: off
/// screen, Vela not in front, Low Power Mode. With Reduce Motion he's small
/// and still in the sky instead, and nothing glints. Decorative: hidden
/// from VoiceOver, never takes hits.
struct SantaFlybyView: View {
    let scene: WelcomeScene
    /// Whether the scene can be seen (Find Your People slides it away).
    let isShown: Bool

    @Environment(\.reducesMotion) private var reducesMotion
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.displayScale) private var displayScale
    @Environment(\.santaFlights) private var santaFlights
    @State private var isVisible = false
    @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var size = CGSize.zero
    /// The flight under way: when it began, and its crossing's pictures.
    @State private var flying: Flying?
    /// With `--santa loop`, the pictures kept for the next flight.
    @State private var keptFilm: SantaFilm?

    struct Flying {
        var start: Date
        var film: SantaFilm?
        /// Past the crossing, in the exit.
        var leaving = false
        /// Past the exit: only the stars' glints are left.
        var exited = false
    }

    /// In a clip, how long the sky is empty before he comes.
    static let clipLeadIn: Double = 0.5

    var body: some View {
        let flight = SantaFlight()
        let mayFly = SnowfallView.moves(
            reducesMotion: reducesMotion, isVisible: isVisible && isShown, isLowPower: isLowPower,
            isInFront: SnowOptions.fallsInBackground || (appearsActive && scenePhase == .active)
        )
        #if DEBUG
        let frameTime = SnowFrameClock.shared.time
        #else
        let frameTime: Double? = nil
        #endif
        ZStack {
            Color.clear
            if let frameTime {
                SantaCanvas(scene: scene, flight: flight, time: frameTime - SnowOptions.stillTime - Self.clipLeadIn, glints: true)
            } else if let flying {
                if let film = flying.film, film.isDrawn(for: size) {
                    if !flying.leaving {
                        SantaLayers(film: film, start: flying.start)
                    } else if !flying.exited {
                        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                            SantaCanvas(scene: scene, flight: flight, time: context.date.timeIntervalSince(flying.start), glints: false)
                        }
                    }
                    if flying.leaving, !film.sparkle.glints.isEmpty {
                        SantaGlints(film: film, start: flying.start)
                    }
                } else {
                    // No pictures (`--santa-canvas`): all of it as it goes.
                    TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                        SantaCanvas(scene: scene, flight: flight, time: context.date.timeIntervalSince(flying.start), glints: true)
                    }
                }
            } else if reducesMotion, SantaOptions.still == .small {
                SantaCanvas(scene: scene, flight: flight, time: nil, glints: false)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in
            isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        // A flight each time he may fly; called off when he no longer may.
        .task(id: mayFly && frameTime == nil) {
            flying = nil
            guard mayFly, frameTime == nil else { return }
            let flights = santaFlights ?? SantaFlightLog.unsaved
            repeat {
                let waited = Date()
                let delay = SantaOptions.delay ?? (SantaOptions.fliesNow ? SantaFlight.nowDelay : SantaFlight.delay)
                guard flights.mayFly(ignoringRest: SantaOptions.fliesNow) else { return }
                // His pictures are drawn in the wait's last moments (with
                // `--santa loop`, kept for the next flight).
                try? await Task.sleep(for: .seconds(max(0, delay - SantaFlight.drawingLead)))
                guard !Task.isCancelled else { return }
                var film: SantaFilm?
                if let keptFilm, keptFilm.fits(scene: scene, size: size, scale: displayScale) {
                    film = keptFilm
                } else if !SantaOptions.drawsEveryFrame {
                    film = await SantaFilm.make(scene: scene, flight: flight, size: size, scale: displayScale)
                    if SantaOptions.loops { keptFilm = film }
                }
                try? await Task.sleep(for: .seconds(max(0, delay - Date().timeIntervalSince(waited))))
                guard !Task.isCancelled, flights.mayFly(ignoringRest: SantaOptions.fliesNow) else { return }
                flights.recordFlight()
                flying = Flying(start: Date(), film: film)
                // On the dot: the system may otherwise wake a long sleep
                // late, and the exit would be cut short.
                try? await Task.sleep(for: .seconds(SantaFlight.crossing), tolerance: .milliseconds(5))
                flying?.leaving = true
                try? await Task.sleep(for: .seconds(SantaFlight.exit), tolerance: .milliseconds(5))
                flying?.exited = true
                // At night the stars glint and settle (by day nothing does):
                // gone, and his pictures with him.
                if WelcomeArt.Palette(scene).night {
                    try? await Task.sleep(for: .seconds(SantaSparkle.ends - flight.duration), tolerance: .milliseconds(20))
                }
                flying = nil
            } while SantaOptions.loops && !Task.isCancelled
        }
    }
}

/// One moment of the flight (or, with `time` nil, the still), faded at
/// the scene's soft edges as the scene is; with `glints`, the stars'
/// glints too (Core Animation plays them otherwise).
private struct SantaCanvas: View {
    let scene: WelcomeScene
    let flight: SantaFlight
    let time: Double?
    let glints: Bool

    var body: some View {
        Canvas { context, size in
            SantaArt.draw(&context, size: size, scene: scene, flight: flight, time: time, glints: glints)
        }
        .mask(WelcomeEdgeFade())
    }
}

/// The welcome scene's own fade at its sides, top and foot, as a mask.
private struct WelcomeEdgeFade: View {
    var body: some View {
        LinearGradient(stops: SantaEdges.across.map { .init(color: .black.opacity($0.alpha), location: $0.at) },
                       startPoint: .leading, endPoint: .trailing)
            .mask(LinearGradient(stops: SantaEdges.down.map { .init(color: .black.opacity($0.alpha), location: $0.at) },
                                 startPoint: .top, endPoint: .bottom))
    }
}

/// Where the scene fades at its edges, as shares of it: across, then down.
nonisolated enum SantaEdges {
    static let across: [(at: Double, alpha: Double)] = [(0, 0), (0.05, 0.4), (0.16, 1), (0.84, 1), (0.95, 0.4), (1, 0)]
    static let down: [(at: Double, alpha: Double)] = [(0, 0), (0.10, 1), (0.82, 1), (1, 0)]

    /// How much shows at `v`, 0–1, by `stops`.
    static func alpha(_ stops: [(at: Double, alpha: Double)], _ v: Double) -> Double {
        guard let next = stops.firstIndex(where: { $0.at >= v }) else { return stops.last?.alpha ?? 1 }
        guard next > 0 else { return stops[0].alpha }
        let a = stops[next - 1], b = stops[next]
        return a.alpha + (b.alpha - a.alpha) * (v - a.at) / (b.at - a.at)
    }

    /// The fade as a picture, `width` by `height` pixels, white where the
    /// scene shows: the mask for `SantaLayers`, stretched over the scene.
    static func mask(width: Int = 240, height: Int = 160) -> CGImage? {
        // White, its alpha the fade (premultiplied).
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for row in 0..<height {
            let down = alpha(Self.down, (Double(row) + 0.5) / Double(height))
            for column in 0..<width {
                let a = UInt8((255 * down * alpha(across, (Double(column) + 0.5) / Double(width))).rounded())
                for channel in 0..<4 { pixels[(row * width + column) * 4 + channel] = a }
            }
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

// MARK: - The crossing, on Core Animation

/// The team's crossing, drawn ahead of time: a picture for each step of
/// the reindeer's gallop (eight a stride), each lit as the moon or sun
/// lights the team at that moment, drawn level. Core Animation turns and
/// moves them along the flight (`SantaLayers`).
struct SantaFilm {
    /// The scene, its size, and the pixels a point, it's drawn for.
    let scene: WelcomeScene
    let size: CGSize
    let scale: CGFloat
    /// Each picture's size, in points.
    let frame: CGSize
    let pictures: [CGImage]
    /// The stars' glints after he's gone, and a picture of each.
    let sparkle: SantaSparkle
    let glints: [CGImage]

    /// Pictures a stride.
    static let stepsPerStride = 8.0

    /// How many pictures the crossing takes.
    static var count: Int { Int((SantaFlight.crossing * SantaFlight.strides * stepsPerStride).rounded()) }

    /// The time of picture `k`.
    static func time(_ k: Int) -> Double { SantaFlight.crossing * Double(k) / Double(count) }

    /// The team's turn from level, on screen, at `pose` (flying left, it's
    /// mirrored rather than turned over), in radians, y down.
    nonisolated static func turn(_ pose: SantaFlight.Pose) -> Double {
        let h = CGPoint(x: cos(pose.heading), y: sin(pose.heading))
        let facing: Double = h.x < 0 ? -1 : 1
        return atan2(h.y * facing, h.x * facing)
    }

    /// How long Vela draws pictures before letting the main thread go.
    /// `ImageRenderer` only draws there, and a picture takes about 2 ms on
    /// a recent Mac but several times that on a 2019 Intel one, so the
    /// pause comes by time, not by count: after two pictures on a recent
    /// Mac, after every one on a slow Mac. 88 pictures at 8 ms, with the
    /// pauses, still fit in ``SantaFlight/drawingLead``.
    static let slice: Duration = .milliseconds(4)

    /// Draws the pictures a few milliseconds at a time so the app stays
    /// responsive; nil if they can't be drawn (Vela then draws the crossing
    /// as it goes). The flight waits for them, so a slow Mac starts it a
    /// little later rather than dropping frames.
    ///
    /// Core Graphics draws each one, into a bitmap of its own
    /// (``picture(of:width:height:scale:)``), never `ImageRenderer.cgImage`:
    /// on iOS that kept about 3 MB for every picture it made, after the
    /// flight too (Vela took over 600 MB on an iPhone 17 with the films
    /// behind and in Set Up Vela, against about 50 MB this way). One
    /// renderer draws them all.
    static func make(scene: WelcomeScene, flight: SantaFlight, size: CGSize, scale: CGFloat) async -> SantaFilm? {
        guard size.width > 0, size.height > 0, scale > 0 else { return nil }
        let length = SantaFlight.length * size.width
        let box = WelcomeSanta(look: SantaOptions.look).bounds(length: length)
        let frame = CGSize(width: ceil(box.width + 6), height: ceil(box.height + 6))
        let width = Int((frame.width * scale).rounded(.up)), height = Int((frame.height * scale).rounded(.up))
        var renderer: ImageRenderer<SantaPicture>?
        var pictures: [CGImage] = []
        pictures.reserveCapacity(count)
        let clock = ContinuousClock()
        var sliceStart = clock.now
        for k in 0..<count {
            guard let pose = flight.pose(at: time(k), size: size) else { return nil }
            let content = SantaPicture(scene: scene, size: size, pose: pose, length: length, frame: frame)
            if let renderer {
                renderer.content = content
            } else {
                renderer = ImageRenderer(content: content)
            }
            guard let renderer, let picture = picture(of: renderer, width: width, height: height, scale: scale) else { return nil }
            pictures.append(picture)
            if k < count - 1, clock.now - sliceStart >= slice {
                try? await Task.sleep(for: .milliseconds(4))
                if Task.isCancelled { return nil }
                sliceStart = clock.now
            }
        }
        // And the glints, a picture each.
        let sparkle = SantaSparkle(scene: scene, size: size, flight: flight)
        var glints: [CGImage] = []
        var glintRenderer: ImageRenderer<SantaGlintPicture>?
        for glint in sparkle.glints {
            let content = SantaGlintPicture(glint: glint)
            if let glintRenderer {
                glintRenderer.content = content
            } else {
                glintRenderer = ImageRenderer(content: content)
            }
            let side = Int((content.side * scale).rounded(.up))
            guard let glintRenderer, let picture = picture(of: glintRenderer, width: side, height: side, scale: scale) else { return nil }
            glints.append(picture)
        }
        return SantaFilm(scene: scene, size: size, scale: scale, frame: frame, pictures: pictures, sparkle: sparkle, glints: glints)
    }

    /// The renderer's picture, drawn by Core Graphics into a bitmap
    /// `width` by `height` pixels, `scale` of them a point: no GPU, and
    /// nothing kept but the picture.
    static func picture(of renderer: ImageRenderer<some View>, width: Int, height: Int, scale: CGFloat) -> CGImage? {
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }
        context.scaleBy(x: scale, y: scale)
        renderer.render(rasterizationScale: scale) { _, draw in draw(context) }
        return context.makeImage()
    }

    /// Whether it's drawn for this scene, size and scale.
    func fits(scene: WelcomeScene, size: CGSize, scale: CGFloat) -> Bool {
        self.scene == scene && self.size == size && self.scale == scale
    }

    /// Whether it's drawn for a scene `size`, to within a point: the view
    /// that shows it lays out on whole pixels, so a scene 426.12 points
    /// wide is 426 there (in Set Up Vela's band, on an iPhone).
    func isDrawn(for size: CGSize) -> Bool {
        abs(size.width - self.size.width) < 1 && abs(size.height - self.size.height) < 1
    }
}

/// One of the film's pictures: the team level in the middle, lit from where
/// the moon or sun would be if the team were turned as `pose` has it.
struct SantaPicture: View {
    let scene: WelcomeScene
    let size: CGSize
    let pose: SantaFlight.Pose
    let length: CGFloat
    /// The picture's size, in points.
    let frame: CGSize

    var body: some View {
        Canvas { context, frame in
            var painter = CanvasPainter(context: context)
            let middle = CGPoint(x: frame.width / 2, y: frame.height / 2)
            let a = SantaFilm.turn(pose)
            let light = WelcomeArt.lightCenter(in: size)
            let away = CGPoint(x: light.x - pose.center.x, y: light.y - pose.center.y)
            // Turned level, the team sees the light turned the other way.
            let level = CGPoint(x: away.x * cos(a) + away.y * sin(a), y: -away.x * sin(a) + away.y * cos(a))
            WelcomeSanta(look: SantaOptions.look).draw(
                &painter, theme: scene, at: middle, length: length,
                heading: CGPoint(x: cos(pose.heading) < 0 ? -1 : 1, y: 0),
                light: CGPoint(x: middle.x + level.x, y: middle.y + level.y), gallopPhase: pose.gallop
            )
        }
        .frame(width: frame.width, height: frame.height)
    }
}

/// The crossing on Core Animation: the film's pictures in turn, turned and
/// moved along the flight by the render server at no more than 30 frames a
/// second, inside the scene's soft edges. Built once per flight.
struct SantaLayers {
    let film: SantaFilm
    let start: Date
}

#if os(macOS)
extension SantaLayers: NSViewRepresentable {
    func makeNSView(context: Context) -> SantaLayersPlatformView { SantaLayersPlatformView() }
    func updateNSView(_ view: SantaLayersPlatformView, context: Context) { view.update(film: film, start: start) }
    static func dismantleNSView(_ view: SantaLayersPlatformView, coordinator: ()) { view.letGo() }
}
#else
extension SantaLayers: UIViewRepresentable {
    func makeUIView(context: Context) -> SantaLayersPlatformView { SantaLayersPlatformView() }
    func updateUIView(_ view: SantaLayersPlatformView, context: Context) { view.update(film: film, start: start) }
    static func dismantleUIView(_ view: SantaLayersPlatformView, coordinator: ()) { view.letGo() }
}
#endif

/// `SantaLayers`' view: the sky, masked by the scene's soft edges, and the
/// team in it.
final class SantaLayersPlatformView: PlatformView {
    let sky = CALayer()
    let team = CALayer()
    private let edges = CALayer()
    private var film: SantaFilm?
    private var start: Date?
    private var builtSize = CGSize.zero

    override init(frame frameRect: CGRect) {
        super.init(frame: frameRect)
        edges.contents = SantaEdges.mask()
        edges.contentsGravity = .resize
        sky.mask = edges
        sky.addSublayer(team)
        team.isHidden = true
        #if os(macOS)
        wantsLayer = true
        layer?.addSublayer(sky)
        setAccessibilityElement(false)
        #else
        layer.addSublayer(sky)
        isUserInteractionEnabled = false
        // Decoration: nothing here for VoiceOver or the accessibility tree.
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        #endif
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    #if os(macOS)
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        layOut()
    }
    #else
    override func layoutSubviews() {
        super.layoutSubviews()
        layOut()
    }
    #endif

    /// Lets go of the pictures, as the crossing ends.
    func letGo() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        team.removeAllAnimations()
        team.contents = nil
        team.isHidden = true
        CATransaction.commit()
        film = nil
        start = nil
    }

    func update(film: SantaFilm, start: Date) {
        guard start != self.start else { return }
        self.film = film
        self.start = start
        build()
    }

    private func layOut() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sky.frame = bounds
        edges.frame = sky.bounds
        CATransaction.commit()
        if bounds.size != builtSize { build() }
    }

    /// The flight's animations, from its start.
    private func build() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        team.removeAllAnimations()
        team.isHidden = true
        builtSize = bounds.size
        guard let film, let start, film.isDrawn(for: bounds.size), let first = film.pictures.first else { return }
        team.bounds = CGRect(origin: .zero, size: film.frame)
        team.contentsScale = film.scale
        team.contents = first
        team.isHidden = false
        for animation in Self.animations(for: film) {
            animation.beginTime = team.convertTime(CACurrentMediaTime(), from: nil) - Date().timeIntervalSince(start)
            team.add(animation, forKey: animation.keyPath)
        }
    }

    /// The crossing: its pictures in turn, and where the team is and how
    /// it's turned, 30 times a second.
    static func animations(for film: SantaFilm) -> [CAKeyframeAnimation] {
        let flight = SantaFlight()
        let samples = Int(SantaFlight.crossing * 30)
        let poses = (0...samples).compactMap { flight.pose(at: SantaFlight.crossing * Double($0) / Double(samples), size: film.size) }
        #if os(macOS)
        // Layers here measure up from the bottom, and turn the other way.
        let up: CGFloat = -1
        #else
        let up: CGFloat = 1
        #endif
        let rate = CAFrameRateRange(minimum: 15, maximum: SnowLayers.framesPerSecond, preferred: SnowLayers.framesPerSecond)
        let moving = CAKeyframeAnimation(keyPath: "position")
        moving.values = poses.map { pose in
            let at = CGPoint(x: pose.center.x, y: up < 0 ? film.size.height - pose.center.y : pose.center.y)
            #if os(macOS)
            return NSValue(point: at)
            #else
            return NSValue(cgPoint: at)
            #endif
        }
        let turning = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        turning.values = poses.map { up * SantaFilm.turn($0) }
        let galloping = CAKeyframeAnimation(keyPath: "contents")
        galloping.values = film.pictures
        galloping.calculationMode = .discrete
        galloping.keyTimes = (0...film.pictures.count).map { NSNumber(value: Double($0) / Double(film.pictures.count)) }
        for animation in [moving, turning, galloping] {
            animation.duration = SantaFlight.crossing
            animation.fillMode = .both
            animation.isRemovedOnCompletion = false
            animation.preferredFrameRateRange = rate
        }
        return [moving, turning, galloping]
    }
}

// MARK: - The sparkle

/// After the flash, the night sky glints: the stars near where he vanished
/// light up first, in a ripple going out from the flash, and a few across
/// the sky after them; each twinkles for about a second, then settles back
/// as it was. Each glint is a round, glowing point in the scene's own star
/// style (`WelcomeArt.drawStar`, never spiked), over the star it brightens.
/// By day there are no stars, and nothing glints: on the pale sky a soft
/// white glint doesn't show, and a tinted one reads as a ring.
/// Pure: how bright each is follows from the time alone, so Core Animation
/// plays it (`SantaGlints`) and a clip's frames draw it (`SantaArt`) alike.
nonisolated struct SantaSparkle: Equatable, Sendable {
    struct Glint: Equatable, Sendable {
        /// Where it is, in points.
        var point: CGPoint
        /// Its core's radius at its brightest, in points.
        var radius: CGFloat
        var color: PaintColor
        /// Seconds into the flight it starts, and how long it lasts.
        var begins: Double
        var length: Double
        /// How bright it gets, 0–1.
        var peak: Double
        /// Twinkles a second, and where in a twinkle it starts.
        var rate: Double
        var phase: Double
    }

    let glints: [Glint]

    /// Seconds into the flight it starts: as the stretched stars snap back
    /// and the flash fades.
    static let begins = SantaFlight.crossing + 0.55
    /// How long it lasts: every glint has settled by then.
    static let length = 1.8
    static var ends: Double { begins + length }
    /// A glint's glow, as a multiple of its core: tighter than the scene's
    /// bright stars' (4.5 to 5.5), so it reads as the star flaring, not a
    /// soft blur like a near snowflake.
    static let glow: CGFloat = 3.5
    /// Only stars in the open sky glint, above the mountains: the top of
    /// the scene, as a share of its height (where the stretched stars stay).
    static let skyline = 0.30
    /// Around where he vanished, the stars that glint first, as a share of
    /// the scene's width.
    static let reach = 0.22

    init(scene: WelcomeScene, size: CGSize, flight: SantaFlight) {
        let W = size.width, H = size.height
        let p = WelcomeArt.Palette(scene)
        guard W > 0, H > 0, p.night else { glints = []; return }
        let vanish = flight.vanishPoint(size: size)
        var rng = SceneRandom(state: 0x5A2C)
        /// How much of a point shows inside the scene's soft edges.
        func shows(_ q: CGPoint) -> Double {
            SantaEdges.alpha(SantaEdges.across, q.x / W) * SantaEdges.alpha(SantaEdges.down, q.y / H)
        }
        var glints: [Glint] = []
        // The scene's stars, tinted as it tints them.
        let warm = PaintColor(red: 1, green: 0.86, blue: 0.70), cool = PaintColor(red: 0.78, green: 0.86, blue: 1)
        let sky = WelcomeArt.nightStars(size: size)
        let stars = sky.scattered.map { (point: $0.point, radius: $0.radius, brightness: $0.brightness, color: p.star.mix(with: $0.tint > 0 ? warm : cool, by: abs($0.tint) * 0.35)) }
            + sky.vela.map { (point: $0.point, radius: $0.radius, brightness: 1.0, color: p.star) }
        let open = stars.filter { $0.point.y < Self.skyline * H && shows($0.point) > 0.35 }
        func distance(_ q: CGPoint) -> Double { hypot(q.x - vanish.x, q.y - vanish.y) }
        let reach = Self.reach * W
        /// A glint over `star`: the faint ones grow more than the bright.
        func glint(_ star: (point: CGPoint, radius: CGFloat, brightness: Double, color: PaintColor), begins: Double, length: Double, peak: Double) -> Glint {
            let unit = W / 300
            let grows: CGFloat = star.radius > 1.4 * unit ? 1.45 : 2.0
            return Glint(point: star.point, radius: max(0.9 * unit, star.radius * grows), color: star.color,
                         begins: begins, length: length, peak: peak * shows(star.point),
                         rate: rng.range(2.4, 3.6), phase: rng.range(0, 2 * .pi))
        }
        // Near where he vanished: a ripple out from the flash.
        let near = open.filter { distance($0.point) < reach }.sorted { distance($0.point) < distance($1.point) }.prefix(10)
        for star in near {
            let d = distance(star.point) / reach
            glints.append(glint(star, begins: Self.begins + 0.32 * d + rng.range(0, 0.06),
                                length: rng.range(1.0, 1.25), peak: 1 - 0.3 * d))
        }
        // A few across the sky, after.
        var far = open.filter { distance($0.point) >= reach && $0.brightness > 0.5 }
        for _ in 0..<6 where !far.isEmpty {
            let star = far.remove(at: Int(rng.range(0, Double(far.count) - 0.001)))
            glints.append(glint(star, begins: Self.begins + rng.range(0.15, 0.55), length: rng.range(0.8, 1.1), peak: rng.range(0.6, 0.85)))
        }
        self.glints = glints
    }

    /// How a glint looks at `time` seconds into the flight: its opacity,
    /// 0–1, and its size, as a share of its radius at its brightest. It
    /// brightens quickly, twinkles, and fades back into its star.
    static func look(of glint: Glint, at time: Double) -> (opacity: Double, scale: Double) {
        let t = time - glint.begins
        guard t > 0, t < glint.length else { return (0, 0.55) }
        let envelope = SantaArt.smooth(0, 0.16, t) * (1 - SantaArt.smooth(0.35 * glint.length, glint.length, t))
        // Two waves, so it doesn't pulse like a light: -1 to 1.
        let wave = 0.6 * sin(2 * .pi * glint.rate * t + glint.phase) + 0.4 * sin(2 * .pi * glint.rate * 1.618 * t + 2.3 * glint.phase)
        let opacity = glint.peak * envelope * (0.55 + 0.45 * wave)
        let scale = 0.55 + 0.45 * envelope * (0.85 + 0.15 * wave)
        return (opacity, scale)
    }
}

/// A glint's picture: its star at its brightest, round and glowing, in the
/// middle (`SantaFilm` draws them with the crossing's).
struct SantaGlintPicture: View {
    let glint: SantaSparkle.Glint

    /// Its width and height, in points.
    var side: CGFloat { ceil(2 * glint.radius * SantaSparkle.glow + 2) }

    var body: some View {
        Canvas { context, frame in
            var painter = CanvasPainter(context: context)
            WelcomeArt.drawStar(&painter, CGPoint(x: frame.width / 2, y: frame.height / 2), core: glint.radius, color: glint.color,
                                glow: SantaSparkle.glow, spikes: 0, angle: 0)
        }
        .frame(width: side, height: side)
    }
}

/// The glints on Core Animation: each glint's picture, its opacity and
/// size keyed 30 times a second over its twinkle, and played by the render
/// server. Built once, as the exit begins.
struct SantaGlints {
    let film: SantaFilm
    let start: Date
}

#if os(macOS)
extension SantaGlints: NSViewRepresentable {
    func makeNSView(context: Context) -> SantaGlintsPlatformView { SantaGlintsPlatformView() }
    func updateNSView(_ view: SantaGlintsPlatformView, context: Context) { view.update(film: film, start: start) }
    static func dismantleNSView(_ view: SantaGlintsPlatformView, coordinator: ()) { view.letGo() }
}
#else
extension SantaGlints: UIViewRepresentable {
    func makeUIView(context: Context) -> SantaGlintsPlatformView { SantaGlintsPlatformView() }
    func updateUIView(_ view: SantaGlintsPlatformView, context: Context) { view.update(film: film, start: start) }
    static func dismantleUIView(_ view: SantaGlintsPlatformView, coordinator: ()) { view.letGo() }
}
#endif

/// `SantaGlints`' view: a layer of glints over the stars.
final class SantaGlintsPlatformView: PlatformView {
    let sky = CALayer()
    private var film: SantaFilm?
    private var start: Date?

    override init(frame frameRect: CGRect) {
        super.init(frame: frameRect)
        #if os(macOS)
        wantsLayer = true
        layer?.addSublayer(sky)
        // Top to bottom, as the scene's points are.
        sky.isGeometryFlipped = true
        setAccessibilityElement(false)
        #else
        layer.addSublayer(sky)
        isUserInteractionEnabled = false
        // Decoration: nothing here for VoiceOver or the accessibility tree.
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        #endif
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    #if os(macOS)
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        layOut()
    }
    #else
    override func layoutSubviews() {
        super.layoutSubviews()
        layOut()
    }
    #endif

    /// Lets go of the glints' pictures.
    func letGo() {
        sky.sublayers = nil
        film = nil
        start = nil
    }

    func update(film: SantaFilm, start: Date) {
        guard start != self.start else { return }
        self.film = film
        self.start = start
        build()
    }

    private func layOut() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sky.frame = bounds
        CATransaction.commit()
    }

    private func build() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        sky.sublayers = nil
        guard let film, let start else { return }
        let now = sky.convertTime(CACurrentMediaTime(), from: nil)
        let into = Date().timeIntervalSince(start)
        for (glint, picture) in zip(film.sparkle.glints, film.glints) {
            let layer = CALayer()
            layer.bounds = CGRect(x: 0, y: 0, width: CGFloat(picture.width) / film.scale, height: CGFloat(picture.height) / film.scale)
            layer.contents = picture
            layer.contentsScale = film.scale
            layer.position = glint.point
            layer.opacity = 0
            for animation in Self.animations(for: glint) {
                // Core Animation reads a begin time of 0 as "now".
                animation.beginTime = max(1e-6, now - into + glint.begins)
                layer.add(animation, forKey: animation.keyPath)
            }
            sky.addSublayer(layer)
        }
    }

    /// A glint's twinkle: its opacity and size, 30 times a second.
    static func animations(for glint: SantaSparkle.Glint) -> [CAKeyframeAnimation] {
        let samples = max(2, Int((glint.length * 30).rounded()))
        let looks = (0...samples).map { SantaSparkle.look(of: glint, at: glint.begins + glint.length * Double($0) / Double(samples)) }
        let rate = CAFrameRateRange(minimum: 15, maximum: SnowLayers.framesPerSecond, preferred: SnowLayers.framesPerSecond)
        let shining = CAKeyframeAnimation(keyPath: "opacity")
        shining.values = looks.map { Float($0.opacity) }
        let growing = CAKeyframeAnimation(keyPath: "transform.scale")
        growing.values = looks.map { $0.scale }
        for animation in [shining, growing] {
            animation.duration = glint.length
            animation.preferredFrameRateRange = rate
        }
        return [shining, growing]
    }
}

// MARK: - Drawing

/// Santa's drawing: the team, its exit, and the glints after.
nonisolated enum SantaArt {
    /// The flight at `time` (nil: the still, small), with the stars'
    /// glints after it when `glints` is on.
    static func draw(_ context: inout GraphicsContext, size: CGSize, scene: WelcomeScene, flight: SantaFlight, time: Double?, glints: Bool) {
        let p = WelcomeArt.Palette(scene)
        let W = size.width
        let length = SantaFlight.length * W
        let team = Team(scene: scene, size: size)
        guard let time else {
            let pose = flight.stillPose(size: size)
            team.draw(&context, pose: pose, length: length * 0.55)
            return
        }
        if let pose = flight.pose(at: time, size: size) {
            if let e = pose.exit {
                drawExit(&context, team: team, flight: flight, pose: pose, e: e, length: length, size: size, palette: p)
            } else {
                team.draw(&context, pose: pose, length: length)
            }
        }
        if glints, time > SantaSparkle.begins, time < SantaSparkle.ends {
            drawGlints(&context, sparkle: SantaSparkle(scene: scene, size: size, flight: flight), time: time)
        }
    }

    // MARK: The team

    /// The sleigh and reindeer (`WelcomeSanta`), lit by the scene's moon or
    /// sun.
    struct Team {
        let scene: WelcomeScene
        let size: CGSize

        /// The team, `length` points long, as `pose` has it: stretched along
        /// its heading and thinned across it, and faded, as asked.
        func draw(_ context: inout GraphicsContext, pose: SantaFlight.Pose, length: CGFloat,
                  stretch: CGFloat = 1, squash: CGFloat = 1, opacity: Double = 1) {
            guard opacity > 0.01, length > 0.5 else { return }
            var g = context
            g.opacity = opacity
            if stretch != 1 || squash != 1 {
                g.translateBy(x: pose.center.x, y: pose.center.y)
                g.rotate(by: .radians(pose.heading))
                g.scaleBy(x: stretch, y: squash)
                g.rotate(by: .radians(-pose.heading))
                g.translateBy(x: -pose.center.x, y: -pose.center.y)
            }
            var painter = CanvasPainter(context: g)
            WelcomeSanta(look: SantaOptions.look).draw(
                &painter, theme: scene, at: pose.center, length: length,
                heading: CGPoint(x: cos(pose.heading), y: sin(pose.heading)),
                light: WelcomeArt.lightCenter(in: size), gallopPhase: pose.gallop
            )
        }
    }

    // MARK: The exit: the stars stretch

    /// The stars near him stretch out from the point ahead (by day, streaks
    /// of sunlight), the team dives into it and flashes, and they snap back.
    static func drawExit(_ context: inout GraphicsContext, team: Team, flight: SantaFlight, pose: SantaFlight.Pose, e: Double, length: CGFloat, size: CGSize, palette p: WelcomeArt.Palette) {
        let W = size.width
        let vanish = flight.vanishPoint(size: size)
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
        // The team dives into the point ahead, shrinking: at the speed it
        // crossed at, then faster and faster, so it never stops at the jump.
        let into = dive(e, distance: hypot(vanish.x - pose.center.x, vanish.y - pose.center.y), speed: flight.endSpeed(size: size))
        var shrinking = pose
        shrinking.center = CGPoint(x: pose.center.x + (vanish.x - pose.center.x) * into, y: pose.center.y + (vanish.y - pose.center.y) * into)
        team.draw(&context, pose: shrinking, length: length * (1 - into), opacity: 1 - smooth(0.25, 0.45, e))
        flashAt(&context, vanish, radius: 0.07 * W, strength: bump(0.36, 0.47, 0.66, e), palette: p)
    }

    // MARK: The glints

    static func drawGlints(_ context: inout GraphicsContext, sparkle: SantaSparkle, time: Double) {
        var painter = CanvasPainter(context: context)
        for glint in sparkle.glints {
            let look = SantaSparkle.look(of: glint, at: time)
            guard look.opacity > 0.005 else { continue }
            WelcomeArt.drawStar(&painter, glint.point, core: glint.radius * look.scale, color: glint.color,
                                glow: SantaSparkle.glow, spikes: 0, angle: 0, opacity: look.opacity)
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

    /// How far into the point ahead the team is, 0–1, at `e` of the exit:
    /// it goes on at `speed` points a second and speeds up to cover
    /// `distance` points in the dive, the exit's first 45%.
    static func dive(_ e: Double, distance: Double, speed: Double) -> Double {
        guard distance > 0 else { return 1 }
        let span = 0.45 * SantaFlight.exit, t = min(max(0, e), 0.45) * SantaFlight.exit
        let cruise = min(speed, distance / span)
        let travel = cruise * t + (distance - cruise * span) * pow(t / span, 2)
        return min(1, travel / distance)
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
