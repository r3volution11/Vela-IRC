// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import QuartzCore
import Savage
import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

extension EnvironmentValues {
    /// Today's holiday touches, when `appearance.celebrateHolidays` is on
    /// (`HolidayController`); empty otherwise (`HolidayTouch.shown`).
    @Entry var holidayTouches: Set<HolidayTouch> = []
    /// When Santa last flew (`AppModel.santaFlights`); nil keeps it in
    /// memory (`SantaFlightLog.unsaved`).
    @Entry var santaFlights: SantaFlightLog? = nil
    /// True under something that hides the welcome scene while it stays
    /// laid out (Set Up Vela over the whole screen on an iPhone): its snow
    /// and Santa stop, as off screen.
    @Entry var welcomeSceneCovered = false
}

extension HolidayTouch {
    /// The touches to show: today's while `appearance.celebrateHolidays`
    /// is on, with Santa on any date too with `--santa now`, and none at
    /// all while it's off.
    nonisolated static func shown(today: Set<HolidayTouch>, celebrates: Bool, santaNow: Bool) -> Set<HolidayTouch> {
        guard celebrates else { return [] }
        return santaNow ? today.union([.santa]) : today
    }
}

extension SantaFlightLog {
    /// Santa's flights where no app keeps them (previews, tests): in
    /// memory.
    static let unsaved = SantaFlightLog(defaults: nil)
}

/// The snow's options from the launch arguments, in demo mode and Debug
/// builds: `--snow-time <seconds>` (where the snowfall starts, and the
/// still frame a snapshot shows) and, in Debug builds, `--snow-always`
/// (falls even while Vela isn't in front, to measure and record it).
enum SnowOptions {
    static let stillTime: Double = argument("--snow-time").flatMap(Double.init) ?? 0
    #if DEBUG
    static let fallsInBackground = ProcessInfo.processInfo.arguments.contains("--snow-always")
    #else
    static let fallsInBackground = false
    #endif

    #if DEBUG && os(macOS)
    /// With `--snow-always`: puts Vela's windows on screen, all but
    /// invisible and letting clicks through, never activated or made key, so
    /// a measurement sees the snow drawn and composited as it would be.
    /// Again a second and three seconds on, as launching can order them out.
    static func showWindowsForMeasuring() {
        for delay in [0.0, 1, 3] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                for window in NSApp.windows where window.canBecomeMain {
                    window.alphaValue = 0.01
                    window.ignoresMouseEvents = true
                    window.orderFrontRegardless()
                }
            }
        }
    }
    #endif

    static func argument(_ flag: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        #if !DEBUG
        guard arguments.contains("--demo") || UserDefaults.standard.bool(forKey: "VelaDemoMode") else { return nil }
        #endif
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }

    /// Whether `flag` was given, in demo mode or a Debug build.
    static func has(_ flag: String) -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        #if !DEBUG
        guard arguments.contains("--demo") || UserDefaults.standard.bool(forKey: "VelaDemoMode") else { return false }
        #endif
        return arguments.contains(flag)
    }
}

#if DEBUG
/// A snapshot's frames of the snow: the time it's drawn at, set frame by
/// frame (`--snow-frames`), so a clip can be rendered offscreen.
@MainActor
@Observable
final class SnowFrameClock {
    static let shared = SnowFrameClock()
    var time: Double?
}
#endif

// MARK: - The scene with its holiday touches

/// The welcome scene, with today's holiday touches: in December, snow
/// settled on its hills and falling over it for a minute, and until
/// Christmas, Santa flying across its sky. The scene stays still and drawn
/// once; only what's above it moves.
struct WelcomeSceneArt: View {
    let scene: WelcomeScene
    /// False while the scene is out of sight but still laid out (Find
    /// Your People's, slid away while you search): the snow stops. So it
    /// does under Set Up Vela on an iPhone (`welcomeSceneCovered`).
    var isShown = true
    @Environment(\.holidayTouches) private var touches
    @Environment(\.welcomeSceneCovered) private var isCovered

    var body: some View {
        let snows = touches.contains(.snow)
        let isShown = isShown && !isCovered
        var art = scene
        art.snowCover = snows
        return WelcomeSceneView(scene: art)
            .equatable()
            .overlay {
                // Santa flies behind the falling snow.
                if touches.contains(.santa) {
                    SantaFlybyView(scene: scene, isShown: isShown)
                }
                if snows {
                    SnowfallView(scene: scene, isShown: isShown)
                }
            }
            #if DEBUG && os(macOS)
            .onAppear {
                if SnowOptions.fallsInBackground { SnowOptions.showWindowsForMeasuring() }
            }
            #endif
    }
}

// MARK: - The snowfall

/// Snow falling over the welcome scene for about a minute: about 90 soft,
/// round points in three layers, each one's place worked out from the time
/// and a fixed seed. Then no new flakes start and the last ones fall away;
/// it snows again when the scene comes back, or Vela does.
///
/// While it falls, Core Animation moves the flakes (`SnowLayers`), at most
/// 30 frames a second, so Vela draws nothing frame by frame; otherwise it's
/// a still, drawn once. It pauses while the scene is off screen, Vela isn't
/// in front or Low Power Mode is on, and with Reduce Motion it's a still.
/// Decorative: hidden from VoiceOver, and never takes a click or a touch.
struct SnowfallView: View {
    let scene: WelcomeScene
    var isShown = true
    let field = SnowField.depth

    @Environment(\.reducesMotion) private var reducesMotion
    @Environment(\.appearsActive) private var appearsActive
    @Environment(\.scenePhase) private var scenePhase
    @State private var isVisible = false
    @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var clock = SnowClock(start: SnowOptions.stillTime)

    /// Whether the snow moves: only while the scene can be seen and Vela
    /// is in front (its window active, the app not in the background), and
    /// never with Reduce Motion or in Low Power Mode.
    static func moves(reducesMotion: Bool, isVisible: Bool, isLowPower: Bool, isInFront: Bool) -> Bool {
        !reducesMotion && isVisible && !isLowPower && isInFront
    }

    var body: some View {
        let shading = SnowShading(scene: scene)
        let wantsMotion = Self.moves(
            reducesMotion: reducesMotion, isVisible: isVisible && isShown, isLowPower: isLowPower,
            isInFront: SnowOptions.fallsInBackground || (appearsActive && scenePhase == .active)
        )
        let runs = wantsMotion && !clock.stopped
        let clock = self.clock
        let field = self.field
        let still = reducesMotion
        #if DEBUG
        let frameTime = SnowFrameClock.shared.time
        #else
        let frameTime: Double? = nil
        #endif
        Group {
            if runs, frameTime == nil, let since = clock.runningSince {
                SnowLayers(run: SnowLayers.Run(
                    id: clock.runID, field: field, shading: shading,
                    time: clock.time(at: since), since: since, window: clock.window
                ))
            } else {
                // The still: where the flakes stopped, drawn once.
                let time = frameTime ?? (still ? SnowOptions.stillTime : clock.time(at: Date()))
                Canvas { graphics, size in
                    field.draw(in: &graphics, size: size, time: time, window: still ? .always : clock.window, shading: shading)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: DispatchQueue.main)) { _ in
            isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onChange(of: wantsMotion, initial: true) { _, wants in
            self.clock.run(wants, at: Date())
        }
        // The minute's end: stop drawing once the last flakes are down.
        .task(id: runs ? clock.runID : nil) {
            guard runs else { return }
            let end = clock.end(field: field)
            let left = end - clock.time(at: Date())
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            guard !Task.isCancelled else { return }
            self.clock.markStopped()
        }
    }
}

/// The snow's own time: it runs only while the snow falls, so flakes pick
/// up where they paused rather than jumping ahead.
struct SnowClock: Equatable {
    /// Seconds of snowfall before the current run.
    private(set) var banked: Double
    /// When the current run started, if it's running.
    private(set) var runningSince: Date?
    /// When this spell of snow began, in snow time. Flakes that started
    /// falling before it are left out after a restart, so the snow begins
    /// again from the top.
    private(set) var spellStart: Double = 0
    private(set) var restarted = false
    private(set) var stopped = false
    /// Changes with each run, for the task that ends a minute's snow.
    private(set) var runID = 0

    /// How long a spell of snow lasts.
    static let spell: Double = 60

    /// - Parameter start: Seconds of snowfall to start from: the still
    ///   that shows before the snow runs (`--snow-time`).
    init(start: Double = 0) {
        banked = start
    }

    func time(at date: Date) -> Double {
        banked + (runningSince.map { max(0, date.timeIntervalSince($0)) } ?? 0)
    }

    /// Starts or pauses the snow. Snow that had stopped starts a new spell
    /// when it runs again.
    mutating func run(_ on: Bool, at date: Date) {
        if on {
            guard runningSince == nil else { return }
            if stopped {
                spellStart = banked
                restarted = true
                stopped = false
            }
            runningSince = date
            runID &+= 1
        } else if let since = runningSince {
            banked += max(0, date.timeIntervalSince(since))
            runningSince = nil
        }
    }

    mutating func markStopped() {
        stopped = true
    }

    /// Which flakes fall: those whose fall began in this spell.
    var window: SnowField.Window {
        SnowField.Window(from: restarted ? spellStart : nil, until: spellStart + Self.spell)
    }

    /// When the last flake of this spell is down, in snow time.
    func end(field: SnowField) -> Double {
        spellStart + Self.spell + field.longestFall
    }
}

/// The colors a flake is drawn with, from the theme (`welcome.snow` and
/// `welcome.snowShade`). At night a flake is a bright core in a soft glow,
/// like the stars; by day it's a small white ball, shaded on the side
/// away from the sun, in a soft cool shadow, so it shows on a pale sky as
/// well as on the hills. Made once per theme, not per frame.
nonisolated struct SnowShading: Equatable, Sendable {
    /// A gradient's stops, for SwiftUI's canvas and for Core Graphics.
    struct Stops: Equatable, Sendable {
        var colors: [PaintColor]
        var locations: [Double]

        init(_ stops: [(PaintColor, Double)]) {
            colors = stops.map(\.0)
            locations = stops.map(\.1)
        }

        var gradient: Gradient {
            Gradient(stops: zip(colors, locations).map { Gradient.Stop(color: Color($0), location: $1) })
        }

        var cgGradient: CGGradient? {
            let space = CGColorSpace(name: CGColorSpace.sRGB)
            let components = colors.flatMap { [$0.red, $0.green, $0.blue, $0.opacity].map { CGFloat($0) } }
            return space.flatMap { CGGradient(colorSpace: $0, colorComponents: components, locations: locations.map { CGFloat($0) }, count: colors.count) }
        }
    }

    let night: Bool
    /// A small, clear flake (by day, its shadow).
    let crisp: Stops
    /// A near flake: a smaller core in a wider, softer edge.
    let soft: Stops
    /// By day, the ball: white where the sun catches it, cooler away.
    let ball: Stops
    /// The same, for the canvas.
    let crispGradient: Gradient, softGradient: Gradient, ballGradient: Gradient

    init(scene: WelcomeScene) {
        night = scene.dark
        let snow = scene.snow, shade = scene.snowShade
        if scene.dark {
            crisp = Stops([(snow, 0), (snow.opacity(0.95), 0.30), (shade.opacity(0.30), 0.55), (shade.opacity(0), 1)])
            soft = Stops([(snow.opacity(0.95), 0), (snow.opacity(0.75), 0.22), (shade.opacity(0.22), 0.55), (shade.opacity(0), 1)])
            ball = crisp
        } else {
            crisp = Stops([(shade.opacity(0.55), 0), (shade.opacity(0.34), 0.45), (shade.opacity(0), 1)])
            soft = Stops([(shade.opacity(0.40), 0), (shade.opacity(0.22), 0.45), (shade.opacity(0), 1)])
            ball = Stops([(snow, 0), (snow, 0.40), (snow.mix(with: shade, by: 0.38), 1)])
        }
        crispGradient = crisp.gradient
        softGradient = soft.gradient
        ballGradient = ball.gradient
    }
}

/// A seeded field of snowflakes. Each flake falls the scene's height in
/// its own time, again and again, swaying as it goes; where it is follows
/// from the time alone.
nonisolated struct SnowField: Equatable, Sendable {
    struct Flake: Equatable, Sendable {
        /// Across the scene, 0–1.
        var x: Double
        /// Where in its fall it is at time 0, 0–1.
        var phase: Double
        /// Seconds to fall the scene's height.
        var period: Double
        /// How far it sways, as a share of the scene's width.
        var sway: Double
        /// Radians a second.
        var swayRate: Double
        var swayPhase: Double
        /// Its radius with the glow, at a 600-point-wide scene.
        var radius: Double
        var opacity: Double
        /// A near flake: softer.
        var soft: Bool
    }

    /// Which flakes are drawn: those whose current fall began in
    /// `from..<until` (either open).
    struct Window: Equatable, Sendable {
        var from: Double?
        var until: Double?
        static let always = Window(from: nil, until: nil)
    }

    let flakes: [Flake]
    /// The slowest fall, for when the last flake is down.
    let longestFall: Double

    init(flakes: [Flake]) {
        self.flakes = flakes
        longestFall = flakes.map(\.period).max() ?? 0
    }

    /// One layer of flakes.
    struct Layer {
        var count: Int
        var radius: ClosedRange<Double>
        var opacity: ClosedRange<Double>
        var period: ClosedRange<Double>
        var sway: ClosedRange<Double>
        var swayPeriod: ClosedRange<Double>
        var soft = false
    }

    static func make(_ layers: [Layer], seed: UInt64) -> SnowField {
        var rng = SceneRandom(state: seed)
        var flakes: [Flake] = []
        for layer in layers {
            for _ in 0..<layer.count {
                flakes.append(Flake(
                    x: rng.unit(),
                    phase: rng.unit(),
                    period: rng.range(layer.period.lowerBound, layer.period.upperBound),
                    sway: rng.range(layer.sway.lowerBound, layer.sway.upperBound),
                    swayRate: 2 * .pi / rng.range(layer.swayPeriod.lowerBound, layer.swayPeriod.upperBound),
                    swayPhase: rng.range(0, 2 * .pi),
                    radius: rng.range(layer.radius.lowerBound, layer.radius.upperBound),
                    opacity: rng.range(layer.opacity.lowerBound, layer.opacity.upperBound),
                    soft: layer.soft
                ))
            }
        }
        return SnowField(flakes: flakes)
    }

    /// December's snowfall, with depth: far, middle and near.
    static let depth = make([
        Layer(count: 42, radius: 1.8...2.8, opacity: 0.40...0.60, period: 15...19, sway: 0.003...0.006, swayPeriod: 7...10),
        Layer(count: 32, radius: 3.2...4.6, opacity: 0.65...0.85, period: 10...13, sway: 0.006...0.010, swayPeriod: 5...8),
        Layer(count: 16, radius: 6.0...8.5, opacity: 0.75...0.92, period: 6.5...8.5, sway: 0.010...0.016, swayPeriod: 4...6, soft: true),
    ], seed: 0x5B0F)

    // MARK: Where a flake is

    /// A fall starts a little above the scene's top and ends at its foot,
    /// as shares of its height.
    static let fallTop = -0.04, fallSpan = 1.04

    /// How many falls in, from time 0, a flake is at `time`.
    static func progress(of flake: Flake, at time: Double) -> Double {
        time / flake.period + flake.phase
    }

    /// When (in snow time) a flake's fall number `lap` begins.
    static func begins(_ lap: Double, of flake: Flake) -> Double {
        (lap - flake.phase) * flake.period
    }

    /// Whether a fall that begins at `began` is in `window`.
    static func includes(_ window: Window, _ began: Double) -> Bool {
        if let from = window.from, began < from { return false }
        if let until = window.until, began >= until { return false }
        return true
    }

    /// The falls a flake makes from snow time `time` on, within `window`:
    /// when the first begins (perhaps already under way) and how many
    /// there are (nil: no end). Nil when it makes none.
    static func falls(of flake: Flake, from time: Double, window: Window) -> (begins: Double, count: Int?)? {
        var first = progress(of: flake, at: time).rounded(.down)
        if let from = window.from {
            first = max(first, (from / flake.period + flake.phase).rounded(.up))
        }
        guard let until = window.until else { return (begins(first, of: flake), nil) }
        let last = (until / flake.period + flake.phase).rounded(.up) - 1
        guard last >= first else { return nil }
        return (begins(first, of: flake), Int(last - first) + 1)
    }

    /// A flake's sway at `time`, as a share of the scene's width.
    static func sway(of flake: Flake, at time: Double) -> Double {
        flake.sway * sin(time * flake.swayRate + flake.swayPhase)
    }

    /// A flake's opacity through one fall, at `steps + 1` even points: its
    /// own, faded at the scene's sides (where it falls) and its top and
    /// foot. Core Animation runs through these as the flake falls.
    static func fadeKeyframes(for flake: Flake, steps: Int = 48) -> [Double] {
        let sides = sideFade(x: flake.x)
        return (0...steps).map { step in
            flake.opacity * sides * heightFade(y: fallTop + Double(step) / Double(steps) * fallSpan)
        }
    }

    // MARK: Drawing a flake

    /// What a flake is filled with: its shading's gradients.
    enum Paint: Sendable { case crisp, soft, ball }

    /// One of the circles a flake is drawn with, and its radial gradient.
    struct Fill {
        var circle: CGRect
        var paint: Paint
        var center: CGPoint
        var radius: Double
    }

    /// How far a flake's picture reaches from its center, in radii (by
    /// day, its shadow sits a touch below).
    static let reach = 1.15

    /// The circles that make a flake of radius `r` at `center`. At night,
    /// a bright core in a soft glow; by day, a soft shadow a touch below,
    /// then the ball, lit from the sun's side (up and to the right).
    static func fills(soft: Bool, radius r: Double, at center: CGPoint, night: Bool) -> [Fill] {
        func circle(_ c: CGPoint, _ radius: Double) -> CGRect {
            CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)
        }
        let edge: Paint = soft ? .soft : .crisp
        if night {
            return [Fill(circle: circle(center, r), paint: edge, center: center, radius: r)]
        }
        let low = CGPoint(x: center.x, y: center.y + r * 0.12)
        let core = r * (soft ? 0.36 : 0.42)
        let lit = CGPoint(x: center.x + core * 0.35, y: center.y - core * 0.35)
        return [
            Fill(circle: circle(low, r), paint: edge, center: low, radius: r),
            Fill(circle: circle(center, core), paint: .ball, center: lit, radius: core * 1.35),
        ]
    }

    /// Draws the flakes at `time` (seconds of snowfall) in a scene of
    /// `size`, faded at the scene's own soft edges: the still, while the
    /// snow isn't falling.
    func draw(in graphics: inout GraphicsContext, size: CGSize, time: Double, window: Window, shading: SnowShading) {
        let W = size.width, H = size.height
        guard W > 0, H > 0 else { return }
        let scale = W / 600
        let windowed = window.from != nil || window.until != nil
        for flake in flakes {
            let progress = Self.progress(of: flake, at: time)
            let lap = progress.rounded(.down)
            if windowed, !Self.includes(window, Self.begins(lap, of: flake)) { continue }
            let y = Self.fallTop + (progress - lap) * Self.fallSpan
            let x = flake.x + Self.sway(of: flake, at: time)
            let fade = Self.edgeFade(x: x, y: y)
            guard fade > 0.01 else { continue }
            graphics.opacity = flake.opacity * fade
            let center = CGPoint(x: x * W, y: y * H)
            for fill in Self.fills(soft: flake.soft, radius: flake.radius * scale, at: center, night: shading.night) {
                graphics.fill(
                    Path(ellipseIn: fill.circle),
                    with: .radialGradient(shading.gradient(fill.paint), center: fill.center, startRadius: 0, endRadius: fill.radius)
                )
            }
        }
    }

    // MARK: The scene's fades

    /// How much of a flake shows at (`x`, `y`), shares of the scene: the
    /// welcome scene's own fades, so snow never shows past its soft edges.
    static func edgeFade(x: Double, y: Double) -> Double {
        sideFade(x: x) * heightFade(y: y)
    }

    static func sideFade(x: Double) -> Double {
        ramp(x, 0, 0.16) * (1 - ramp(x, 0.84, 1))
    }

    static func heightFade(y: Double) -> Double {
        ramp(y, 0, 0.10) * (1 - ramp(y, 0.80, 0.98))
    }

    private static func ramp(_ v: Double, _ a: Double, _ b: Double) -> Double {
        let t = min(1, max(0, (v - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }
}

nonisolated extension SnowShading {
    func gradient(_ paint: SnowField.Paint) -> Gradient {
        switch paint {
        case .crisp: crispGradient
        case .soft: softGradient
        case .ball: ballGradient
        }
    }

    func stops(_ paint: SnowField.Paint) -> Stops {
        switch paint {
        case .crisp: crisp
        case .soft: soft
        case .ball: ball
        }
    }
}

// MARK: - Falling, on the render server

/// The snow while it falls: each flake a small layer with its picture
/// drawn once, moved by Core Animation's render server, so Vela itself
/// does nothing frame by frame. Where each flake is follows the same sums
/// as the still (`SnowField.draw`): its fall, its fades and its sway.
struct SnowLayers {
    /// One run of snowfall: what falls, and the snow time it began at.
    struct Run: Equatable {
        /// The clock's run, so a new run starts afresh.
        var id: Int
        var field: SnowField
        var shading: SnowShading
        /// Seconds of snowfall at `since`.
        var time: Double
        var since: Date
        var window: SnowField.Window
    }

    let run: Run

    /// The most frames a second Core Animation draws the snow at.
    static let framesPerSecond: Float = 30
}

#if os(macOS)
extension SnowLayers: NSViewRepresentable {
    func makeNSView(context: Context) -> SnowLayersPlatformView { SnowLayersPlatformView() }
    func updateNSView(_ view: SnowLayersPlatformView, context: Context) { view.update(run) }
}
#else
extension SnowLayers: UIViewRepresentable {
    func makeUIView(context: Context) -> SnowLayersPlatformView { SnowLayersPlatformView() }
    func updateUIView(_ view: SnowLayersPlatformView, context: Context) { view.update(run) }
}
#endif

/// `SnowLayers`' view: a layer of flakes, its clock set to the snow's time,
/// each flake falling, fading and swaying by Core Animation. It's built
/// once per run and size; nothing in it changes frame by frame.
final class SnowLayersPlatformView: PlatformView {
    /// The flakes' layer. Its clock reads seconds of snowfall, so each
    /// flake's animations begin at the snow time their fall does.
    let flakes = CALayer()
    private var run: SnowLayers.Run?
    private var builtSize = CGSize.zero
    private var builtScale: CGFloat = 0

    override init(frame frameRect: CGRect) {
        super.init(frame: frameRect)
        #if os(macOS)
        wantsLayer = true
        layer?.addSublayer(flakes)
        // Top to bottom, as the sums are.
        flakes.isGeometryFlipped = true
        setAccessibilityElement(false)
        #else
        layer.addSublayer(flakes)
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

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        layOut()
    }

    private var pixelScale: CGFloat { window?.backingScaleFactor ?? 2 }
    #else
    override func layoutSubviews() {
        super.layoutSubviews()
        layOut()
    }

    private var pixelScale: CGFloat { traitCollection.displayScale > 0 ? traitCollection.displayScale : 2 }
    #endif

    func update(_ run: SnowLayers.Run) {
        guard run != self.run else { return }
        self.run = run
        build()
    }

    private func layOut() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        flakes.frame = bounds
        CATransaction.commit()
        if bounds.size != builtSize || pixelScale != builtScale { build() }
    }

    /// Lays the flakes out afresh, from the snow time now.
    private func build() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        flakes.sublayers = nil
        builtSize = bounds.size
        builtScale = pixelScale
        guard let run, bounds.width > 0, bounds.height > 0 else { return }
        let time = run.time + max(0, Date().timeIntervalSince(run.since))
        // Set the flakes' clock to the snow's time.
        flakes.timeOffset = 0
        flakes.timeOffset = time - flakes.convertTime(CACurrentMediaTime(), from: nil)
        var sprites: [SpriteKey: CGImage] = [:]
        for flake in run.field.flakes {
            guard let layer = Self.layer(
                for: flake, size: bounds.size, time: time, window: run.window,
                shading: run.shading, scale: builtScale, sprites: &sprites
            ) else { continue }
            flakes.addSublayer(layer)
        }
    }

    private struct SpriteKey: Hashable {
        var soft: Bool
        var pixels: Int
    }

    /// A flake's layer, with its animations, or nil when it doesn't fall
    /// in this run's window.
    private static func layer(
        for flake: SnowField.Flake, size: CGSize, time: Double, window: SnowField.Window,
        shading: SnowShading, scale: CGFloat, sprites: inout [SpriteKey: CGImage]
    ) -> CALayer? {
        guard let falls = SnowField.falls(of: flake, from: time, window: window) else { return nil }
        let W = size.width, H = size.height
        let radius = flake.radius * W / 600
        // The picture, a whole number of pixels, shared by flakes of a size.
        let pixels = Int((radius * SnowField.reach * 2 * scale).rounded(.up))
        let key = SpriteKey(soft: flake.soft, pixels: pixels)
        if sprites[key] == nil {
            sprites[key] = sprite(soft: flake.soft, pixels: pixels, scale: scale, shading: shading)
        }
        guard let image = sprites[key] else { return nil }

        let layer = CALayer()
        let side = CGFloat(pixels) / scale
        layer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        layer.contents = image
        layer.contentsScale = scale
        // Out of sight between falls and after the last.
        layer.position = CGPoint(x: flake.x * W, y: (SnowField.fallTop + SnowField.fallSpan) * H)
        layer.opacity = 0

        let rate = CAFrameRateRange(minimum: 10, maximum: SnowLayers.framesPerSecond, preferred: SnowLayers.framesPerSecond)
        let fall = CABasicAnimation(keyPath: "position.y")
        fall.fromValue = SnowField.fallTop * H
        fall.toValue = (SnowField.fallTop + SnowField.fallSpan) * H
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = SnowField.fadeKeyframes(for: flake).map { Float($0) }
        for animation in [fall, fade] as [CAAnimation] {
            animation.duration = flake.period
        }
        let falling = CAAnimationGroup()
        falling.animations = [fall, fade]
        falling.duration = flake.period
        falling.beginTime = nonZero(falls.begins)
        falling.repeatCount = falls.count.map(Float.init) ?? .infinity
        falling.preferredFrameRateRange = rate
        layer.add(falling, forKey: "fall")

        let steps = 24
        let sway = CAKeyframeAnimation(keyPath: "position.x")
        sway.isAdditive = true
        sway.values = (0...steps).map { flake.sway * W * sin(2 * .pi * Double($0) / Double(steps)) }
        sway.duration = 2 * .pi / flake.swayRate
        // At snow time t it's sin(t × rate + phase), as the still has it.
        sway.beginTime = nonZero(-flake.swayPhase / flake.swayRate)
        sway.repeatCount = .infinity
        sway.preferredFrameRateRange = rate
        layer.add(sway, forKey: "sway")
        return layer
    }

    /// Core Animation reads a begin time of 0 as "now".
    private static func nonZero(_ time: Double) -> Double {
        time == 0 ? 1e-6 : time
    }

    /// A flake's picture, `pixels` square: drawn once, with the same
    /// circles and gradients as the still.
    private static func sprite(soft: Bool, pixels: Int, scale: CGFloat, shading: SnowShading) -> CGImage? {
        guard pixels > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }
        // Points, top to bottom.
        context.translateBy(x: 0, y: CGFloat(pixels))
        context.scaleBy(x: scale, y: -scale)
        let side = CGFloat(pixels) / scale
        let center = CGPoint(x: side / 2, y: side / 2)
        let radius = side / 2 / SnowField.reach
        for fill in SnowField.fills(soft: soft, radius: radius, at: center, night: shading.night) {
            guard let gradient = shading.stops(fill.paint).cgGradient else { continue }
            context.saveGState()
            context.addEllipse(in: fill.circle)
            context.clip()
            context.drawRadialGradient(
                gradient, startCenter: fill.center, startRadius: 0, endCenter: fill.center, endRadius: fill.radius,
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            context.restoreGState()
        }
        return context.makeImage()
    }
}
