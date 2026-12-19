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
        for exit in SantaExit.allCases {
            #expect(exit.duration > 0 && exit.duration < 1)
            #expect(SantaFlight(exit: exit).duration == SantaFlight.crossing + exit.duration)
        }
    }

    @Test func heIsOnlyThereDuringTheFlight() throws {
        let flight = SantaFlight(exit: .streaks)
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
        let flight = SantaFlight(exit: .streaks)
        let nearest = stride(from: 0.0, through: SantaFlight.crossing, by: 0.05)
            .compactMap { flight.pose(at: $0, size: size) }
            .map { hypot($0.center.x - moon.x, $0.center.y - moon.y) }
            .min() ?? .infinity
        // Within the moon's disk (its radius is 0.068 of the width).
        #expect(nearest < 0.068 * size.width * 0.5)
    }

    @Test func withReduceMotionHeRestsInFrontOfTheMoon() {
        let still = SantaFlight(exit: .streaks).stillPose(size: size)
        #expect(hypot(still.center.x - moon.x, still.center.y - moon.y) < 0.068 * size.width)
        #expect(still.exit == nil)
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

    @Test func theStarsStretchUnlessAnotherExitIsAskedFor() {
        #expect(SantaOptions.exit == .starfield)
    }

    @Test func thePicturesAreLetGoAsTheCrossingEnds() async throws {
        let film = try #require(await SantaFilm.make(scene: WelcomeScene(theme: .fallbackDark), flight: SantaFlight(exit: .starfield), size: size, scale: 1))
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
        let film = try #require(await SantaFilm.make(scene: WelcomeScene(theme: .fallbackDark), flight: SantaFlight(exit: .starfield), size: sceneSize, scale: 3))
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
        let flight = SantaFlight(exit: .starfield)
        let a = try #require(flight.pose(at: 1, size: size)), b = try #require(flight.pose(at: 1.2, size: size))
        #expect(b.gallop > a.gallop)
    }

    @Test func eachExitEndsWithNothingLeft() throws {
        for exit in SantaExit.allCases {
            let flight = SantaFlight(exit: exit)
            let end = try #require(flight.pose(at: flight.duration, size: size))
            #expect(abs(try #require(end.exit) - 1) < 1e-9)
        }
    }

    // MARK: The crossing, on Core Animation

    @Test func theCrossingIsDrawnBeforeHeFlies() async throws {
        let film = try #require(await SantaFilm.make(scene: WelcomeScene(theme: .fallbackDark), flight: SantaFlight(exit: .streaks), size: size, scale: 2))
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
        let film = try #require(await SantaFilm.make(scene: WelcomeScene(theme: .fallbackLight), flight: SantaFlight(exit: .streaks), size: size, scale: 1))
        let animations = SantaLayersPlatformView.animations(for: film)
        let moving = try #require(animations.first { $0.keyPath == "position" })
        let turning = try #require(animations.first { $0.keyPath == "transform.rotation.z" })
        let galloping = try #require(animations.first { $0.keyPath == "contents" })
        let flight = SantaFlight(exit: .streaks)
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
        let pose = try #require(SantaFlight(exit: .streaks).pose(at: 2, size: size))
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
