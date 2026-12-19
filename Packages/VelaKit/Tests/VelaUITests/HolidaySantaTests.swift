// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaUI

@MainActor
@Suite("Holiday Santa")
struct HolidaySantaTests {
    let size = CGSize(width: 600, height: 380)
    /// The moon (by day, the sun) in the welcome scene.
    var moon: CGPoint { CGPoint(x: 0.74 * size.width, y: 0.24 * size.height) }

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

    @Test func heFliesAtMostOnceAnHour() {
        let saved = SantaSchedule.lastFlight
        defer { SantaSchedule.lastFlight = saved }
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        SantaSchedule.lastFlight = nil
        #expect(SantaSchedule.mayFly(at: now))
        SantaSchedule.lastFlight = now
        #expect(!SantaSchedule.mayFly(at: now.addingTimeInterval(60)))
        #expect(!SantaSchedule.mayFly(at: now.addingTimeInterval(3599)))
        #expect(SantaSchedule.mayFly(at: now.addingTimeInterval(3600)))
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
}
