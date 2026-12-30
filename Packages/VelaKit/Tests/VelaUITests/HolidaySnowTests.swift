// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import QuartzCore
import Savage
import SwiftUI
import Testing
import VelaCore
import VelaTestKit
import VelaTheme
@testable import VelaUI

@MainActor
@Suite("Holiday snow")
struct HolidaySnowTests {
    let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test func theSnowfallHasItsFlakes() {
        #expect(SnowField.depth.flakes.count == 90)
        // Three layers: the near ones are the larger, softer and faster.
        let near = SnowField.depth.flakes.filter(\.soft)
        let far = SnowField.depth.flakes.filter { !$0.soft }
        #expect(near.count == 16)
        #expect(near.map(\.radius).min()! > far.map(\.radius).max()!)
        #expect(near.map(\.period).max()! < far.map(\.period).min()!)
        #expect(SnowfallView(scene: WelcomeScene(theme: .fallbackDark)).field == .depth)
    }

    @Test func theFieldIsTheSameEveryTime() {
        let a = SnowField.depth.flakes.map(\.x), b = SnowField.depth.flakes.map(\.x)
        #expect(a == b)
        #expect(SnowField.depth.longestFall == SnowField.depth.flakes.map(\.period).max())
    }

    @Test func flakesFadeAtTheScenesSoftEdges() {
        #expect(SnowField.edgeFade(x: 0.5, y: 0.4) == 1)
        #expect(SnowField.edgeFade(x: 0, y: 0.4) == 0)
        #expect(SnowField.edgeFade(x: 1, y: 0.4) == 0)
        #expect(SnowField.edgeFade(x: 0.5, y: 0) == 0)
        // Gone by the scene's foot, where the title rises over it.
        #expect(SnowField.edgeFade(x: 0.5, y: 0.98) == 0)
        #expect(SnowField.edgeFade(x: 0.5, y: 0.9) < 0.6)
    }

    @Test func snowFallsOnlyWhenItCanBeSeen() {
        #expect(SnowfallView.moves(reducesMotion: false, isVisible: true, isLowPower: false, isInFront: true))
        // Reduce Motion: a still.
        #expect(!SnowfallView.moves(reducesMotion: true, isVisible: true, isLowPower: false, isInFront: true))
        // The scene off screen, or slid away while you search.
        #expect(!SnowfallView.moves(reducesMotion: false, isVisible: false, isLowPower: false, isInFront: true))
        // Low Power Mode.
        #expect(!SnowfallView.moves(reducesMotion: false, isVisible: true, isLowPower: true, isInFront: true))
        // Vela's window inactive, or the app in the background.
        #expect(!SnowfallView.moves(reducesMotion: false, isVisible: true, isLowPower: false, isInFront: false))
    }

    @Test func theSnowNeverRunsFasterThanThirtyFramesASecond() {
        #expect(SnowLayers.framesPerSecond <= 30)
    }

    @Test func snowTimeRunsOnlyWhileItFalls() {
        var clock = SnowClock()
        #expect(clock.time(at: start) == 0)
        // Paused: time stands still.
        #expect(clock.time(at: start.addingTimeInterval(30)) == 0)
        clock.run(true, at: start)
        #expect(clock.time(at: start.addingTimeInterval(10)) == 10)
        // Vela goes to the background: the flakes stop where they are…
        clock.run(false, at: start.addingTimeInterval(10))
        #expect(clock.time(at: start.addingTimeInterval(100)) == 10)
        // …and pick up from there, with no jump.
        clock.run(true, at: start.addingTimeInterval(100))
        #expect(clock.time(at: start.addingTimeInterval(105)) == 15)
        // Asking twice changes nothing.
        clock.run(true, at: start.addingTimeInterval(105))
        #expect(clock.time(at: start.addingTimeInterval(106)) == 16)
    }

    @Test func aStillStartsWhereItsAskedTo() {
        let clock = SnowClock(start: 12)
        #expect(clock.time(at: start) == 12)
    }

    @Test func aMinutesSnowStopsThenStartsAgainFromTheTop() throws {
        var clock = SnowClock()
        clock.run(true, at: start)
        // No new flakes after a minute; the last are down after the
        // slowest fall.
        #expect(clock.window.from == nil)
        #expect(clock.window.until == SnowClock.spell)
        let end = clock.end(field: .depth)
        #expect(end == SnowClock.spell + SnowField.depth.longestFall)
        clock.markStopped()
        #expect(clock.stopped)
        // It stays stopped while the scene stays…
        clock.run(true, at: start.addingTimeInterval(200))
        #expect(clock.stopped)
        // …and snows again after a pause, from the top: only flakes that
        // start falling from then on.
        clock.run(false, at: start.addingTimeInterval(200))
        let paused = clock.time(at: start.addingTimeInterval(200))
        clock.run(true, at: start.addingTimeInterval(300))
        #expect(!clock.stopped)
        #expect(clock.window.from == paused)
        #expect(clock.window.until == paused + SnowClock.spell)
    }

    @Test func theSnowTakesItsColorsFromTheTheme() {
        let night = WelcomeScene(theme: .fallbackDark)
        let day = WelcomeScene(theme: .fallbackLight)
        #expect(day.snow == PaintColorProbe.color(.fallbackLight, ThemeKey.welcomeSnow))
        #expect(night.snow != day.snow || night.snowShade != day.snowShade)
        // By day the edge is darker than the flake, so it shows on a pale sky.
        #expect(day.snowShade.luma < day.snow.luma - 0.2)
        #expect(night.snow == PaintColorProbe.color(.fallbackDark, ThemeKey.welcomeSnow))
        #expect(night.snowShade == PaintColorProbe.color(.fallbackDark, ThemeKey.welcomeSnowShade))
    }

    @Test func settledSnowIsPartOfTheStillScene() {
        let night = WelcomeScene(theme: .fallbackDark)
        var snowy = night
        snowy.snowCover = true
        // A different scene, so the still canvas draws again only when it
        // changes, never per frame.
        #expect(snowy != night)
        #expect(!(WelcomeSceneView(scene: snowy) == WelcomeSceneView(scene: night)))
        let size = CGSize(width: 600, height: 380)
        #expect(snowy.svg(size: size).count > night.svg(size: size).count)
    }

    @Test func settledSnowWhitensThePeaks() throws {
        for base in [WelcomeScene(theme: .fallbackDark), WelcomeScene(theme: .fallbackLight)] {
            var snowy = base
            snowy.snowCover = true
            let size = CGSize(width: 600, height: 380)
            let plain = try #require(WelcomeSceneRendering.render(base, size: size))
            let covered = try #require(WelcomeSceneRendering.render(snowy, size: size))
            // The left mass's highest peak.
            let peak = CGRect(x: 0.15, y: 0.32, width: 0.05, height: 0.04)
            #expect(covered.luma(in: peak) > plain.luma(in: peak) + 0.03)
            // The river and the sky are as they were.
            #expect(abs(covered.luma(in: CGRect(x: 0.45, y: 0.88, width: 0.05, height: 0.04)) - plain.luma(in: CGRect(x: 0.45, y: 0.88, width: 0.05, height: 0.04))) < 0.01)
            #expect(abs(covered.luma(in: CGRect(x: 0.40, y: 0.05, width: 0.1, height: 0.05)) - plain.luma(in: CGRect(x: 0.40, y: 0.05, width: 0.1, height: 0.05))) < 0.01)
        }
    }

    @Test func nothingShowsWithoutAHoliday() {
        #expect(EnvironmentValues().holidayTouches.isEmpty)
    }

    // MARK: Falling, by Core Animation

    /// Where Core Animation puts a flake at snow time `time`, from its
    /// layer's fall: the share of the scene's height, or nil when it isn't
    /// falling then.
    private func animatedFall(_ layer: CALayer, at time: Double, height: Double) throws -> Double? {
        let group = try #require(layer.animation(forKey: "fall") as? CAAnimationGroup)
        let fall = try #require(group.animations?.first as? CABasicAnimation)
        let local = time - group.beginTime
        guard local >= 0, group.repeatCount == .infinity || local < group.duration * Double(group.repeatCount) else { return nil }
        let fraction = local.truncatingRemainder(dividingBy: group.duration) / group.duration
        let from = try #require(fall.fromValue as? Double), to = try #require(fall.toValue as? Double)
        return (from + fraction * (to - from)) / height
    }

    /// Where the still puts a flake at `time`, or nil when it's out of the
    /// window.
    private func stillFall(_ flake: SnowField.Flake, at time: Double, window: SnowField.Window) -> Double? {
        let progress = SnowField.progress(of: flake, at: time)
        let lap = progress.rounded(.down)
        guard SnowField.includes(window, SnowField.begins(lap, of: flake)) else { return nil }
        return SnowField.fallTop + (progress - lap) * SnowField.fallSpan
    }

    private func layers(time: Double, window: SnowField.Window, size: CGSize = CGSize(width: 600, height: 380)) -> SnowLayersPlatformView {
        let view = SnowLayersPlatformView(frame: CGRect(origin: .zero, size: size))
        view.update(SnowLayers.Run(
            id: 1, field: .depth, shading: SnowShading(scene: WelcomeScene(theme: .fallbackDark)),
            time: time, since: Date(), window: window
        ))
        return view
    }

    @Test func fallingSnowIsWhereTheStillWouldBe() throws {
        let view = layers(time: 37, window: .always)
        let sublayers = try #require(view.flakes.sublayers)
        #expect(sublayers.count == SnowField.depth.flakes.count)
        // The flakes' clock reads the snow's time.
        #expect(abs(view.flakes.convertTime(CACurrentMediaTime(), from: nil) - 37) < 0.5)
        for (flake, layer) in zip(SnowField.depth.flakes, sublayers) {
            #expect(layer.animation(forKey: "sway") != nil)
            #expect(layer.contents != nil)
            for time in [37.0, 41.3, 90, 300] {
                let animated = try animatedFall(layer, at: time, height: 380)
                let still = try #require(stillFall(flake, at: time, window: .always))
                #expect(abs(try #require(animated) - still) < 1e-6)
            }
        }
    }

    #if os(macOS)
    @Test func coreAnimationPutsTheFlakesWhereTheStillDoes() async throws {
        // In a window far off screen, so Core Animation runs the flakes.
        let view = layers(time: 37, window: .always)
        let window = NSWindow(contentRect: CGRect(x: -9000, y: -9000, width: 600, height: 380), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderFrontRegardless()
        defer { window.close() }
        let sublayers = try #require(view.flakes.sublayers)
        var deadline = RunningDeadline(.seconds(30))
        while sublayers.first?.presentation() == nil, deadline.hasTimeLeft() {
            try await Task.sleep(for: .milliseconds(50))
        }
        // Its own reading of each flake, against the still's sums at the
        // same snow time. Core Animation works out every presentation() in a
        // turn of the run loop for one moment, which on a busy runner, where
        // other tests hold the main thread, can be well before this reads the
        // clock (#245). So the test looks for the one snow time, within a
        // second of the clock's, at which every flake is where the still has
        // it. (fallingSnowIsWhereTheStillWouldBe checks the clock itself.)
        let now = view.flakes.convertTime(CACurrentMediaTime(), from: nil)
        let shown = zip(SnowField.depth.flakes, sublayers).compactMap { flake, layer in
            layer.presentation().map { (flake: flake, layer: $0) }
        }
        #expect(shown.count == sublayers.count)
        func isWhereTheStillIs(_ flake: SnowField.Flake, _ layer: CALayer, at time: Double) -> Bool {
            guard let y = stillFall(flake, at: time, window: .always) else { return false }
            let x = flake.x + SnowField.sway(of: flake, at: time)
            let opacity = flake.opacity * SnowField.sideFade(x: flake.x) * SnowField.heightFade(y: y)
            return abs(Double(layer.position.y) / 380 - y) < 0.01
                && abs(Double(layer.position.x) / 600 - x) < 0.01
                && abs(Double(layer.opacity) - opacity) < 0.05
        }
        let times = Array(stride(from: now - 1, through: now + 0.1, by: 0.005))
        let fits = times.map { time in shown.filter { isWhereTheStillIs($0.flake, $0.layer, at: time) }.count }
        let best = fits.max() ?? 0
        let bestTime = times[fits.firstIndex(of: best) ?? 0]
        #expect(best == shown.count, "At best, \(best) of \(shown.count) flakes are where the still has them, at \(bestTime); the clock read \(now).")
    }
    #endif

    @Test func aMinutesFallingSnowEndsWithTheStill() throws {
        // A minute's snow, 50 seconds in: every flake that falls has falls
        // only in the window, as the still has them.
        let window = SnowField.Window(from: nil, until: SnowClock.spell)
        let view = layers(time: 50, window: window)
        let sublayers = view.flakes.sublayers ?? []
        #expect(!sublayers.isEmpty)
        let falling = SnowField.depth.flakes.filter { SnowField.falls(of: $0, from: 50, window: window) != nil }
        #expect(sublayers.count == falling.count)
        for (flake, layer) in zip(falling, sublayers) {
            for time in stride(from: 50.0, through: 90, by: 0.7) {
                let animated = try animatedFall(layer, at: time, height: 380)
                let still = stillFall(flake, at: time, window: window)
                #expect((animated == nil) == (still == nil))
                if let animated, let still { #expect(abs(animated - still) < 1e-6) }
            }
        }
        // After the last flake is down, nothing's left to fall.
        #expect(layers(time: SnowClock.spell + SnowField.depth.longestFall, window: window).flakes.sublayers?.isEmpty ?? true)
    }

    @Test func aNewSpellOfSnowBeginsFromTheTop() {
        // Restarted at snow time 200: flakes already falling then wait for
        // their next fall.
        let window = SnowField.Window(from: 200, until: 260)
        for flake in SnowField.depth.flakes {
            let falls = SnowField.falls(of: flake, from: 200, window: window)
            #expect(falls != nil)
            #expect((falls?.begins ?? 0) >= 200)
            #expect((falls?.count ?? 0) >= 1)
        }
    }

    @Test func flakesFadeAsTheyFallAsTheStillDoes() {
        let flake = SnowField.depth.flakes[0]
        let frames = SnowField.fadeKeyframes(for: flake)
        #expect(frames.first == 0)
        #expect(frames.last == 0)
        #expect(abs(frames.max()! - flake.opacity * SnowField.sideFade(x: flake.x)) < 1e-9)
    }
}

/// A theme color as the scene composites it.
@MainActor
private enum PaintColorProbe {
    static func color(_ theme: ResolvedTheme, _ key: String) -> PaintColor {
        let dark = theme.kind == .dark
        let background = theme.color(ThemeKey.chatBackground).composited(over: dark ? .black : .white)
        return PaintColor(theme.color(key).composited(over: background))
    }
}
