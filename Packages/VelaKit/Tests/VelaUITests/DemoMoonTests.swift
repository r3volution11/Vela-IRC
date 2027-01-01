// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import VelaCore
@testable import VelaMedia
@testable import VelaUI

/// `--demo-moon-today`: the demo's moon GIF held on the real Moon's phase
/// (`DemoMoon`), and the phase itself (`MoonPhase`). These never install
/// demo mode's media, so the app's media sessions are left alone.
@MainActor
@Suite("Demo moon")
struct DemoMoonTests {
    private static let moonFile = DemoMedia.File(DemoMoon.fileName, "image/gif")

    private static func moonGIF() throws -> Data {
        try Data(contentsOf: try #require(DemoMedia.bundledURL(moonFile)))
    }

    private static func date(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }

    /// 9:41 AM Eastern on December 30, 2026, as the 2.7 stills were taken.
    private static let stillsDate = date("2026-12-30T14:41:00Z")

    // MARK: The phase

    enum Phase: String, Sendable, CaseIterable {
        case new, firstQuarter, full, lastQuarter

        var cycleAngle: Double {
            switch self {
            case .new: 0
            case .firstQuarter: 90
            case .full: 180
            case .lastQuarter: 270
            }
        }
    }

    /// The U.S. Naval Observatory's times of the phases, in UTC
    /// (aa.usno.navy.mil/api/moon/phases/year, 2026 and 2027).
    nonisolated static let navalObservatory: [(String, Phase)] = [
        ("2026-01-03T10:03:00Z", .full),
        ("2026-01-10T15:48:00Z", .lastQuarter),
        ("2026-01-18T19:52:00Z", .new),
        ("2026-01-26T04:47:00Z", .firstQuarter),
        ("2026-03-03T11:38:00Z", .full),
        ("2026-06-21T21:55:00Z", .firstQuarter),
        ("2026-08-12T17:37:00Z", .new),
        ("2026-08-28T04:18:00Z", .full),
        ("2026-12-01T06:08:00Z", .lastQuarter),
        ("2026-12-09T00:52:00Z", .new),
        ("2026-12-17T05:42:00Z", .firstQuarter),
        ("2026-12-24T01:28:00Z", .full),
        ("2026-12-30T18:59:00Z", .lastQuarter),
        ("2027-01-07T20:24:00Z", .new),
        ("2027-01-15T20:34:00Z", .firstQuarter),
        ("2027-01-22T12:17:00Z", .full),
        ("2027-01-29T10:55:00Z", .lastQuarter),
        ("2027-04-13T22:56:00Z", .firstQuarter),
        ("2027-07-04T03:02:00Z", .new),
        ("2027-07-26T16:55:00Z", .lastQuarter),
        ("2027-12-13T16:09:00Z", .full),
        ("2027-12-27T20:12:00Z", .new),
    ]

    /// At each published phase the cycle is within a degree of it, about
    /// two hours of the Moon's motion (the worst over 2026 and 2027 is
    /// under an hour), and the lit share and the side agree.
    @Test(arguments: navalObservatory)
    func phasesMatchTheNavalObservatory(_ iso: String, _ phase: Phase) {
        let moon = MoonPhase(at: Self.date(iso))
        let apart = abs(moon.cycleAngle - phase.cycleAngle).truncatingRemainder(dividingBy: 360)
        #expect(min(apart, 360 - apart) < 1, "\(iso): \(moon.cycleAngle)° for \(phase)")
        let lit = (1 - cos(phase.cycleAngle * .pi / 180)) / 2
        #expect(abs(moon.illuminatedFraction - lit) < 0.01, "\(iso): \(moon.illuminatedFraction) lit")
        switch phase {
        case .firstQuarter: #expect(moon.isWaxing)
        case .lastQuarter: #expect(!moon.isWaxing)
        case .new, .full: break
        }
    }

    /// The age counts from the last new moon, to within two hours.
    @Test(arguments: [
        ("2026-12-24T01:28:00Z", "2026-12-09T00:52:00Z"),  // full
        ("2026-12-30T18:59:00Z", "2026-12-09T00:52:00Z"),  // last quarter
        ("2027-01-15T20:34:00Z", "2027-01-07T20:24:00Z"),  // first quarter
        ("2027-07-26T16:55:00Z", "2027-07-04T03:02:00Z"),  // last quarter
    ])
    func ageCountsFromTheLastNewMoon(_ iso: String, _ newMoon: String) {
        let days = Self.date(iso).timeIntervalSince(Self.date(newMoon)) / 86_400
        #expect(abs(MoonPhase(at: Self.date(iso)).age - days) < 2.0 / 24)
    }

    /// Three hours after each new moon, the Moon is three hours old, give
    /// or take an hour and a half. (At the new moon itself it's either
    /// about nothing or a whole month, the month before's, when the formula
    /// has the new moon a few minutes later.)
    @Test func ageRestartsAtEachNewMoon() {
        for (iso, phase) in Self.navalObservatory where phase == .new {
            let age = MoonPhase(at: Self.date(iso).addingTimeInterval(3 * 3_600)).age
            #expect(abs(age * 24 - 3) < 1.5, "\(iso): \(age * 24) hours")
        }
    }

    /// The stills' morning: waning, half lit, 21 and a half days old, with
    /// the last quarter that afternoon (6:59 PM UTC).
    @Test func theStillsMorning() {
        let moon = MoonPhase(at: Self.stillsDate)
        #expect(!moon.isWaxing)
        #expect((0.50...0.54).contains(moon.illuminatedFraction))
        #expect((21.5...21.7).contains(moon.age))
    }

    // MARK: The frames

    /// The GIF's frames, measured: a month from new to new, lit on the
    /// right while waxing and on the left while waning, as NASA's north-up
    /// frames show the Moon from the northern hemisphere.
    @Test func framesAreMeasured() throws {
        let frames = DemoMoon.frames(of: try Self.moonGIF())
        try #require(frames.count == 30)
        #expect(frames.first!.litFraction < 0.01)
        #expect(frames.last!.litFraction < 0.01)
        let fullest = try #require(frames.max { $0.litFraction < $1.litFraction })
        #expect(fullest.litFraction > 0.97)
        #expect((12...16).contains(fullest.index))
        for frame in frames where frame.showsSide {
            #expect(frame.litOnRight == (frame.index < fullest.index), "frame \(frame.index)")
        }
        // Lit more each frame to full, then less each frame.
        for (earlier, later) in zip(frames, frames.dropFirst()) where earlier.showsSide && later.showsSide {
            if later.index <= fullest.index {
                #expect(later.litFraction > earlier.litFraction, "frame \(later.index)")
            } else {
                #expect(later.litFraction < earlier.litFraction, "frame \(later.index)")
            }
        }
    }

    /// The frame held for a few dates, on the Moon's own side.
    @Test(arguments: [
        ("2026-12-30T14:41:00Z", [22]),       // the stills: waning, 52% lit
        ("2026-12-30T18:59:00Z", [22]),       // last quarter
        ("2026-12-31T14:41:00Z", [23]),       // 2.7 (21)'s stills, the store's and the site's
        ("2026-12-03T00:00:00Z", [24]),       // waning, 32% lit
        ("2026-12-12T12:00:00Z", [3]),        // a waxing crescent, 10% lit
        ("2026-12-17T05:42:00Z", [6, 7]),     // first quarter, between the two
        ("2026-12-24T01:28:00Z", [13, 14]),   // full: the fullest frames
        ("2027-01-07T20:24:00Z", [0, 29]),    // new
    ])
    func frameForADate(_ iso: String, _ expected: [Int]) throws {
        let frames = DemoMoon.frames(of: try Self.moonGIF())
        let moon = MoonPhase(at: Self.date(iso))
        let frame = try #require(DemoMoon.frame(for: moon, among: frames))
        #expect(expected.contains(frame.index), "\(iso): frame \(frame.index)")
        if frame.showsSide {
            #expect(frame.litOnRight == moon.isWaxing)
        }
    }

    /// The GIF served in its place shows that frame and only it, the size
    /// it was, as a GIF of two frames, so the app still shows its badge.
    @Test func theHeldGIFIsThatFrameTwice() throws {
        let original = try Self.moonGIF()
        let hold = try #require(DemoMoon.hold(original, at: Self.stillsDate))
        #expect(hold.frame.index == 22)
        #expect(hold.frameCount == 30)
        let held = try #require(CGImageSourceCreateWithData(hold.data as CFData, nil))
        #expect(CGImageSourceGetType(held) as String? == "com.compuserve.gif")
        try #require(CGImageSourceGetCount(held) == 2)
        let source = try #require(CGImageSourceCreateWithData(original as CFData, nil))
        let frame = try #require(CGImageSourceCreateImageAtIndex(source, 22, nil))
        for index in 0..<2 {
            let image = try #require(CGImageSourceCreateImageAtIndex(held, index, nil))
            #expect(image.width == frame.width && image.height == frame.height)
            #expect(try Self.largestDifference(image, frame) <= 8, "frame \(index) of the held GIF")
        }
        // As the app reads it (`ImageLoader`): an animation, the size it was.
        let loaded = try ImageLoader.inspect(hold.data)
        #expect(loaded.isAnimated)
        #expect(loaded.pixelSize == CGSize(width: frame.width, height: frame.height))
    }

    // MARK: Without the flag

    /// Without `--demo-moon-today`, the moon GIF is served as it's bundled,
    /// every frame of it, and holding the Moon changes no other file.
    @Test func withoutTheFlagNothingChanges() async throws {
        let original = try Self.moonGIF()
        #expect(!DemoMedia.holdsTheMoon)
        #expect(DemoMedia.body(of: Self.moonFile, data: original, holdingTheMoon: false) == original)
        #expect(DemoMedia.body(of: Self.moonFile, data: original) == original)
        let bloom = DemoMedia.File("barents-bloom.jpg", "image/jpeg")
        let photo = try Data(contentsOf: try #require(DemoMedia.bundledURL(bloom)))
        #expect(DemoMedia.body(of: bloom, data: photo, holdingTheMoon: true) == photo)

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DemoMediaURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let url = try #require(URL(string: "https://ada.example.org/gifs/moon-phases.gif"))
        let (served, response) = try await session.data(from: url)
        #expect((response as? HTTPURLResponse)?.mimeType == "image/gif")
        #expect(served == original)
        let source = try #require(CGImageSourceCreateWithData(served as CFData, nil))
        #expect(CGImageSourceGetCount(source) == 30)
    }

    /// With it, the same address serves a GIF that holds one frame.
    @Test func withTheFlagTheMoonIsHeld() throws {
        let original = try Self.moonGIF()
        let served = DemoMedia.body(of: Self.moonFile, data: original, holdingTheMoon: true)
        #expect(served != original)
        let source = try #require(CGImageSourceCreateWithData(served as CFData, nil))
        #expect(CGImageSourceGetType(source) as String? == "com.compuserve.gif")
        #expect(CGImageSourceGetCount(source) == 2)
    }

    /// It takes no value: the argument after it is read as its own.
    @Test func theFlagTakesNoValue() {
        #expect(DemoMoon.argument == "--demo-moon-today")
        let settings = AppModel.demo().settings
        DemoArguments.apply(["Vela", "--demo", DemoMoon.argument, "--theme", "Nord"], to: settings)
        #expect(settings[.appearanceTheme] == "Nord")
    }

    // MARK: A day's Moon

    /// `--demo-moon-date 2026-12-31` names that day, and holds its Moon at
    /// the demo's time of day: two days on, 9:41 AM Eastern still holds
    /// December 31's frame, as 2.7 (21)'s stills show it.
    @Test func theDateFlagHoldsThatDaysMoon() throws {
        let eastern = try #require(TimeZone(identifier: "America/New_York"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = eastern
        let day = try #require(DemoMoon.day(from: ["Vela", "--demo", DemoMoon.dateArgument, "2026-12-31"], timeZone: eastern))
        let moment = DemoMoon.date(Self.date("2027-01-02T14:41:00Z"), on: day, calendar: calendar)
        #expect(moment == Self.date("2026-12-31T14:41:00Z"))
        let hold = try #require(DemoMoon.hold(try Self.moonGIF(), at: moment))
        #expect(hold.frame.index == 23)
    }

    /// Anything but a real date, or no value, names no day.
    @Test(arguments: [["--demo-moon-date", "2026-12-32"], ["--demo-moon-date", "tomorrow"], ["--demo-moon-date"], ["--demo-moon-today"]])
    func theDateFlagNeedsARealDate(_ arguments: [String]) {
        #expect(DemoMoon.day(from: ["Vela", "--demo"] + arguments) == nil)
    }

    /// It takes a value, which isn't read as an argument of its own.
    @Test func theDateFlagTakesAValue() {
        #expect(DemoMoon.dateArgument == "--demo-moon-date")
        let settings = AppModel.demo().settings
        DemoArguments.apply(["Vela", "--demo", DemoMoon.dateArgument, "--theme", "Nord"], to: settings)
        #expect(settings[.appearanceTheme] != "Nord")
        DemoArguments.apply(["Vela", "--demo", DemoMoon.dateArgument, "2026-12-31", "--theme", "Nord"], to: settings)
        #expect(settings[.appearanceTheme] == "Nord")
    }

    /// The largest difference in any channel between two images of a size.
    private static func largestDifference(_ a: CGImage, _ b: CGImage) throws -> Int {
        func pixels(_ image: CGImage) throws -> [UInt8] {
            var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
            try bytes.withUnsafeMutableBytes { buffer in
                let context = try #require(CGContext(
                    data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                    bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ))
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            }
            return bytes
        }
        return zip(try pixels(a), try pixels(b)).reduce(0) { max($0, abs(Int($1.0) - Int($1.1))) }
    }
}
