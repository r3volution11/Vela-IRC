// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import QuartzCore
import SwiftUI
import Testing
import VelaCore
import VelaTheme
@testable import VelaUI

@MainActor
@Suite("Holiday Santa")
struct HolidaySantaTests {
    let size = CGSize(width: 600, height: 380)
    /// The moon (by day, the sun) in the welcome scene.
    var moon: CGPoint { WelcomeArt.lightCenter(in: size) }

    @Test func heCrossesTheSkyInAFewSecondsThenLeavesInUnderOne() {
        #expect(SantaFlight.crossing >= 4 && SantaFlight.crossing <= 6)
        #expect(SantaFlight.exit > 0 && SantaFlight.exit < 1)
        #expect(SantaFlight().duration == SantaFlight.crossing + SantaFlight.exit)
    }

    @Test func heIsOnlyThereDuringTheFlight() throws {
        let flight = SantaFlight()
        #expect(flight.pose(at: -0.1, size: size) == nil)
        #expect(flight.pose(at: flight.duration + 0.01, size: size) == nil)
        // In from beyond the right edge…
        let first = try #require(flight.pose(at: 0, size: size))
        #expect(first.center.x > size.width)
        #expect(first.exit == nil)
        // …heading left, and the right way up.
        #expect(cos(first.heading) < 0)
        // The jump starts after the crossing, in the open sky.
        let jump = try #require(flight.pose(at: SantaFlight.crossing + 0.01, size: size))
        #expect(jump.exit != nil)
        #expect(jump.center.x > 0.2 * size.width && jump.center.x < 0.4 * size.width)
        #expect(jump.center.y < 0.25 * size.height)
    }

    @Test func heFliesAcrossTheMoon() {
        let flight = SantaFlight()
        let nearest = stride(from: 0.0, through: SantaFlight.crossing, by: 0.05)
            .compactMap { flight.pose(at: $0, size: size) }
            .map { hypot($0.center.x - moon.x, $0.center.y - moon.y) }
            .min() ?? .infinity
        // Within the moon's disk (its radius is 0.068 of the width).
        #expect(nearest < 0.068 * size.width * 0.5)
    }

    @Test func withReduceMotionHeRestsInFrontOfTheMoon() {
        let still = SantaFlight().stillPose(size: size)
        #expect(hypot(still.center.x - moon.x, still.center.y - moon.y) < 0.068 * size.width)
        #expect(still.exit == nil)
        // Small and still, by default; he never flies, so nothing glints.
        #expect(SantaOptions.still == .small)
        #expect(!SnowfallView.moves(reducesMotion: true, isVisible: true, isLowPower: false, isInFront: true))
    }

    // MARK: The sparkle

    /// At night: the scene's own stars, in the open sky, near where he
    /// vanished first (a ripple out from the flash) and a few across the
    /// sky after, all once the flash has faded.
    @Test func atNightTheStarsGlintAfterTheFlash() throws {
        let flight = SantaFlight()
        let sparkle = SantaSparkle(scene: WelcomeScene(theme: .fallbackDark), size: size, flight: flight)
        let sky = WelcomeArt.nightStars(size: size)
        let stars = sky.scattered.map(\.point) + sky.vela.map(\.point)
        #expect(sparkle.glints.count >= 10)
        let vanish = flight.vanishPoint(size: size)
        // The flash is brightest 47% into the exit.
        let flash = SantaFlight.crossing + 0.47 * SantaFlight.exit
        for glint in sparkle.glints {
            #expect(stars.contains(glint.point))
            #expect(glint.point.y < SantaSparkle.skyline * size.height)
            #expect(glint.begins > flash)
            #expect(glint.begins + glint.length <= SantaSparkle.ends)
            #expect(glint.length >= 0.7 && glint.length <= 1.3)
        }
        func distance(_ g: SantaSparkle.Glint) -> Double { hypot(g.point.x - vanish.x, g.point.y - vanish.y) }
        let near = sparkle.glints.filter { distance($0) < SantaSparkle.reach * size.width }.sorted { distance($0) < distance($1) }
        #expect(near.count >= 5)
        let nearest = try #require(near.first), farthest = try #require(near.last)
        #expect(nearest.begins < farthest.begins)
        #expect(nearest.peak > farthest.peak)
        #expect(sparkle.glints.count > near.count)
        // About a second and a half in all, after the exit's flash.
        #expect(SantaSparkle.length >= 1 && SantaSparkle.length <= 2)
    }

    /// By day there are no stars, and nothing glints: the flash is the end.
    @Test func byDayNothingGlints() {
        let sparkle = SantaSparkle(scene: WelcomeScene(theme: .fallbackLight), size: size, flight: SantaFlight())
        #expect(sparkle.glints.isEmpty)
    }

    /// Each brightens, twinkles and settles back into its star: nothing of
    /// it is left before it starts or after it ends.
    @Test func eachGlintSettlesBackIntoItsStar() {
        let sparkle = SantaSparkle(scene: WelcomeScene(theme: .fallbackDark), size: size, flight: SantaFlight())
        for glint in sparkle.glints {
            #expect(SantaSparkle.look(of: glint, at: glint.begins).opacity == 0)
            #expect(SantaSparkle.look(of: glint, at: glint.begins + glint.length).opacity == 0)
            let looks = stride(from: glint.begins, through: glint.begins + glint.length, by: 1.0 / 60).map { SantaSparkle.look(of: glint, at: $0) }
            let brightest = looks.map(\.opacity).max() ?? 0
            #expect(brightest > 0.6 * glint.peak && brightest <= glint.peak)
            #expect(looks.allSatisfy { $0.scale > 0.5 && $0.scale <= 1.01 })
            // It twinkles: brighter and dimmer more than once on the way.
            var turns = 0
            for i in 2..<looks.count where (looks[i].opacity - looks[i - 1].opacity) * (looks[i - 1].opacity - looks[i - 2].opacity) < 0 { turns += 1 }
            #expect(turns >= 3)
        }
    }

    /// Round, glowing points, as the scene's stars are: never spiked.
    @Test func aGlintIsARoundGlowingPoint() throws {
        let sparkle = SantaSparkle(scene: WelcomeScene(theme: .fallbackDark), size: size, flight: SantaFlight())
        let glint = try #require(sparkle.glints.max { $0.radius < $1.radius })
        let content = SantaGlintPicture(glint: glint)
        let renderer = ImageRenderer(content: content)
        let side = Int((content.side * 2).rounded(.up))
        let picture = try #require(SantaFilm.picture(of: renderer, width: side, height: side, scale: 2))
        let pixels = Self.pixels(of: picture)
        func alpha(_ x: Double, _ y: Double) -> Int {
            let index: Int = (Int(y) * side + Int(x)) * 4 + 3
            return Int(pixels[index])
        }
        let c = Double(side) / 2, d = Double(glint.radius) * 2 * 2.5
        // As bright along the axes as along the diagonals at the same distance.
        let slant = d / 2.0.squareRoot()
        let axis = alpha(c + d, c), diagonal = alpha(c + slant, c + slant)
        #expect(axis > 0)
        #expect(abs(axis - diagonal) <= 3)
        // Bright in the middle, soft at the edge.
        #expect(alpha(c, c) > 200)
        #expect(alpha(1, c) < 8)
    }

    @Test func coreAnimationPlaysTheGlints() async throws {
        let film = try #require(await SantaFilm.make(scene: WelcomeScene(theme: .fallbackDark), flight: SantaFlight(), size: size, scale: 2))
        #expect(film.glints.count == film.sparkle.glints.count)
        let view = SantaGlintsPlatformView(frame: CGRect(origin: .zero, size: size))
        view.layout()
        view.update(film: film, start: Date())
        let layers = try #require(view.sky.sublayers)
        #expect(layers.count == film.glints.count)
        for (layer, glint) in zip(layers, film.sparkle.glints) {
            #expect(layer.position == glint.point)
            #expect(layer.opacity == 0)
            let keys = try #require(layer.animationKeys())
            #expect(Set(keys) == ["opacity", "transform.scale"])
        }
        let animations = SantaGlintsPlatformView.animations(for: film.sparkle.glints[0])
        for animation in animations {
            #expect(animation.preferredFrameRateRange.maximum <= 30)
            #expect(animation.duration == film.sparkle.glints[0].length)
        }
        let opacity = try #require(animations.first { $0.keyPath == "opacity" }?.values as? [Float])
        #expect(opacity.first == 0 && opacity.last == 0)
        view.letGo()
        #expect(view.sky.sublayers == nil)
    }

    @Test func heFliesOnlyWhileVelaCelebratesHolidays() {
        let december20: Set<HolidayTouch> = [.snow, .santa]
        #expect(HolidayTouch.shown(today: december20, celebrates: true, santaNow: false) == december20)
        // After Christmas Day, the snow alone, unless he's asked for.
        #expect(HolidayTouch.shown(today: [.snow], celebrates: true, santaNow: false) == [.snow])
        #expect(HolidayTouch.shown(today: [], celebrates: true, santaNow: true) == [.santa])
        // With Celebrate holidays off, nothing, even when he's asked for.
        #expect(HolidayTouch.shown(today: december20, celebrates: false, santaNow: true).isEmpty)
    }


    @Test func thePicturesAreLetGoAsTheCrossingEnds() async throws {
        let film = try #require(await SantaFilm.make(scene: WelcomeScene(theme: .fallbackDark), flight: SantaFlight(), size: size, scale: 1))
        let view = SantaLayersPlatformView(frame: CGRect(origin: .zero, size: size))
        view.layout()
        view.update(film: film, start: Date())
        #expect(view.team.contents != nil)
        #expect(view.team.animationKeys()?.count == 3)
        view.letGo()
        #expect(view.team.contents == nil)
        #expect(view.team.animationKeys() == nil)
    }

    /// The view lays out on whole pixels: a scene 600.33 points wide is
    /// 600 there, and the team still flies (in Set Up Vela's band, on an
    /// iPhone, it didn't). A scene of another size waits for its own film.
    @Test func theTeamFliesInAViewLaidOutOnWholePixels() async throws {
        let sceneSize = CGSize(width: 600.33, height: 380.25)
        let film = try #require(await SantaFilm.make(scene: WelcomeScene(theme: .fallbackDark), flight: SantaFlight(), size: sceneSize, scale: 3))
        let view = SantaLayersPlatformView(frame: CGRect(origin: .zero, size: size))
        view.layout()
        view.update(film: film, start: Date())
        #expect(!view.team.isHidden)
        #expect(view.team.animationKeys()?.count == 3)
        let other = SantaLayersPlatformView(frame: CGRect(x: 0, y: 0, width: 500, height: 300))
        other.layout()
        other.update(film: film, start: Date())
        #expect(other.team.isHidden)
    }

    @Test func theReindeerGallopAsHeFlies() throws {
        let flight = SantaFlight()
        let a = try #require(flight.pose(at: 1, size: size)), b = try #require(flight.pose(at: 1.2, size: size))
        #expect(b.gallop > a.gallop)
    }

    @Test func theExitEndsWithNothingLeft() throws {
        let flight = SantaFlight()
        let end = try #require(flight.pose(at: flight.duration, size: size))
        #expect(abs(try #require(end.exit) - 1) < 1e-9)
    }

    /// He dives into the point ahead at the speed he crossed at, faster
    /// and faster: no stop at the jump.
    @Test func heNeverStopsAtTheJump() {
        let flight = SantaFlight()
        let vanish = flight.vanishPoint(size: size), end = SantaFlight.point(1)
        let distance = hypot(vanish.x - end.x * size.width, vanish.y - end.y * size.height)
        let speed = flight.endSpeed(size: size)
        let step = 0.01
        // Just after the jump, as fast as the crossing's end.
        let first = SantaArt.dive(step / SantaFlight.exit, distance: distance, speed: speed) * distance / step
        #expect(abs(first - speed) / speed < 0.1)
        // Faster and faster, into the point by the dive's end.
        var last = 0.0, previous = 0.0
        for k in 1...40 {
            let into = SantaArt.dive(Double(k) / 40 * 0.45, distance: distance, speed: speed)
            #expect(into >= previous)
            if k > 1 { #expect(into - previous >= last - 1e-9) }
            last = into - previous
            previous = into
        }
        #expect(abs(previous - 1) < 1e-9)
    }

    // MARK: The crossing, on Core Animation

    @Test func theCrossingIsDrawnBeforeHeFlies() async throws {
        let film = try #require(await SantaFilm.make(scene: WelcomeScene(theme: .fallbackDark), flight: SantaFlight(), size: size, scale: 2))
        // Eight pictures a stride, for the whole crossing.
        #expect(film.pictures.count == Int((SantaFlight.crossing * SantaFlight.strides * 8).rounded()))
        for picture in [film.pictures[0], film.pictures[film.pictures.count / 2]] {
            #expect(picture.width == Int(film.frame.width * 2) && picture.height == Int(film.frame.height * 2))
            #expect(Self.paintedShare(of: picture) > 0.05)
        }
        // Each step of the gallop is a picture of its own.
        #expect(film.pictures[0].dataProvider?.data != film.pictures[1].dataProvider?.data)
    }

    @Test func coreAnimationMovesTheTeamAsTheFlightDoes() async throws {
        let film = try #require(await SantaFilm.make(scene: WelcomeScene(theme: .fallbackLight), flight: SantaFlight(), size: size, scale: 1))
        let animations = SantaLayersPlatformView.animations(for: film)
        let moving = try #require(animations.first { $0.keyPath == "position" })
        let turning = try #require(animations.first { $0.keyPath == "transform.rotation.z" })
        let galloping = try #require(animations.first { $0.keyPath == "contents" })
        let flight = SantaFlight()
        for animation in animations {
            #expect(animation.duration == SantaFlight.crossing)
            #expect(animation.preferredFrameRateRange.maximum <= 30)
        }
        // Thirty places a second, each where the flight has the team.
        let places = try #require(moving.values as? [NSValue])
        #expect(places.count == Int(SantaFlight.crossing * 30) + 1)
        for (i, value) in places.enumerated() where i % 25 == 0 {
            let pose = try #require(flight.pose(at: SantaFlight.crossing * Double(i) / Double(places.count - 1), size: size))
            let at = value.pointValue
            #expect(abs(at.x - pose.center.x) < 0.001)
            // Layers measure up from the bottom on the Mac.
            #expect(abs(at.y - (size.height - pose.center.y)) < 0.001)
        }
        // Turned a little up from level as he climbs, never upside down.
        let turns = try #require(turning.values as? [Double])
        #expect(turns.allSatisfy { abs($0) < .pi / 4 })
        // The pictures in turn, each for its step of the gallop.
        #expect(galloping.calculationMode == .discrete)
        #expect(galloping.keyTimes?.count == film.pictures.count + 1)
        #expect(galloping.keyTimes?.last?.doubleValue == 1)
    }

    @Test func theTeamFadesAtTheScenesSoftEdges() throws {
        #expect(SantaEdges.alpha(SantaEdges.across, 0) == 0)
        #expect(abs(SantaEdges.alpha(SantaEdges.across, 0.05) - 0.4) < 1e-9)
        #expect(SantaEdges.alpha(SantaEdges.across, 0.5) == 1)
        #expect(SantaEdges.alpha(SantaEdges.down, 1) == 0)
        let mask = try #require(SantaEdges.mask())
        #expect(mask.width == 240 && mask.height == 160)
    }

    /// Core Graphics draws each picture (on iOS, `ImageRenderer.cgImage`
    /// kept GPU memory for every one): the same picture, the right way up.
    @Test func eachPictureIsDrawnAsTheRendererWouldDrawIt() throws {
        let scene = WelcomeScene(theme: .fallbackDark)
        let pose = try #require(SantaFlight().pose(at: 2, size: size))
        let length = SantaFlight.length * size.width
        let box = WelcomeSanta(look: SantaOptions.look).bounds(length: length)
        let frame = CGSize(width: ceil(box.width + 6), height: ceil(box.height + 6))
        let renderer = ImageRenderer(content: SantaPicture(scene: scene, size: size, pose: pose, length: length, frame: frame))
        renderer.scale = 2
        let expected = try #require(renderer.cgImage)
        let drawn = try #require(SantaFilm.picture(of: renderer, width: Int(frame.width * 2), height: Int(frame.height * 2), scale: 2))
        #expect(drawn.width == expected.width && drawn.height == expected.height)
        #expect(Self.paintedShare(of: drawn) > 0.05)
        // Pixel for pixel, all but the antialiasing.
        let a = Self.pixels(of: drawn), b = Self.pixels(of: expected)
        let difference = zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        #expect(Double(difference) / Double(a.count * 255) < 0.02)
    }

    /// A picture's pixels, premultiplied RGBA, top row first.
    static func pixels(of image: CGImage) -> [UInt8] {
        let w = image.width, h = image.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        guard let context = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return pixels
    }

    /// The share of a picture's pixels with something drawn.
    static func paintedShare(of image: CGImage) -> Double {
        let pixels = pixels(of: image)
        guard !pixels.isEmpty else { return 0 }
        var painted = 0
        for i in stride(from: 3, to: pixels.count, by: 4) where pixels[i] > 8 { painted += 1 }
        return Double(painted) / Double(pixels.count / 4)
    }
}
