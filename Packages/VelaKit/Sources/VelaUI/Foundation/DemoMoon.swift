// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation
import ImageIO
import Synchronization
import UniformTypeIdentifiers
import VelaCore

/// The Moon's phase at a moment, after Jean Meeus, *Astronomical
/// Algorithms* (2nd ed., 1998), chapter 48: the phase angle from the Sun's
/// and the Moon's mean elements (48.4). Against the U.S. Naval
/// Observatory's times of the phases in 2026 and 2027 it's within an hour
/// (`DemoMoonTests`). Only `--demo-moon-today` (`DemoMoon`) uses it.
nonisolated struct MoonPhase: Hashable, Sendable {
    /// The synodic month, new moon to new moon, in days.
    static let synodicMonth = 29.530588853

    /// Where the Moon is in its cycle, in degrees: 0 at new, 90 at first
    /// quarter, 180 at full and 270 at last quarter. It's 180° less the
    /// phase angle i of Meeus 48.4, which is the Moon's elongation from the
    /// Sun, kept on the side the Moon is on: under 180 while it waxes.
    let cycleAngle: Double
    /// Days since the last new moon.
    let age: Double

    init(at date: Date) {
        let angle = Self.cycleAngle(at: date)
        cycleAngle = angle
        // Back to the new moon: step by the angle left at the Moon's mean
        // rate until it's gone (a few steps). The rate varies through the
        // month, so the first step alone can be half a day out.
        let rate = 360 / Self.synodicMonth
        var newMoon = date.addingTimeInterval(-angle / rate * 86_400)
        for _ in 0..<8 {
            var left = Self.cycleAngle(at: newMoon)
            if left > 180 { left -= 360 }
            newMoon.addTimeInterval(-left / rate * 86_400)
            if abs(left) < 1e-6 { break }
        }
        age = date.timeIntervalSince(newMoon) / 86_400
    }

    /// How much of the disk is lit, from 0 at new to 1 at full: (1 + cos i) / 2 (Meeus 48.1).
    var illuminatedFraction: Double {
        (1 - cos(cycleAngle * .pi / 180)) / 2
    }

    /// Whether the lit part is growing: new moon to full.
    var isWaxing: Bool {
        cycleAngle < 180
    }

    /// `cycleAngle` at `date` (Meeus 48.4, with D, M and M′ from 47.2–47.4).
    static func cycleAngle(at date: Date) -> Double {
        // Terrestrial Time runs about 69 seconds ahead of UTC in 2026 (ΔT).
        let julianEphemerisDay = date.timeIntervalSince1970 / 86_400 + 2_440_587.5 + 69.0 / 86_400
        let t = (julianEphemerisDay - 2_451_545) / 36_525
        let t2 = t * t, t3 = t2 * t, t4 = t3 * t
        // The Moon's mean elongation, the Sun's mean anomaly and the Moon's mean anomaly.
        let d = 297.850_192_1 + 445_267.111_403_4 * t - 0.001_881_9 * t2 + t3 / 545_868 - t4 / 113_065_000
        let m = 357.529_109_2 + 35_999.050_290_9 * t - 0.000_153_6 * t2 + t3 / 24_490_000
        let mPrime = 134.963_396_4 + 477_198.867_505_5 * t + 0.008_741_4 * t2 + t3 / 69_699 - t4 / 14_712_000
        func sine(_ degrees: Double) -> Double { sin(degrees * .pi / 180) }
        let phaseAngle = 180 - d
            - 6.289 * sine(mPrime)
            + 2.100 * sine(m)
            - 1.274 * sine(2 * d - mPrime)
            - 0.658 * sine(2 * d)
            - 0.214 * sine(2 * mPrime)
            - 0.110 * sine(d)
        let angle = (180 - phaseAngle).truncatingRemainder(dividingBy: 360)
        return angle < 0 ? angle + 360 : angle
    }
}

/// `--demo-moon-today`, for stills: demo mode's moon GIF (`moon-phases.gif`,
/// ada's in #vela) holds the frame that best matches the real Moon on the
/// demo's date (`DemoClock.now`: today, at `--demo-clock`'s time if given),
/// rather than whichever frame was showing when the shot was taken. Every
/// still of a run, and of a day, then shows the same Moon. Without the flag
/// the GIF plays as ever, for clips; outside demo mode nothing here runs.
///
/// `--demo-moon-date 2026-12-31` holds the Moon of that day instead, at the
/// demo's time of day, whatever today is: for retaking a few stills to sit
/// beside ones taken that day, with the same Moon. It holds the Moon by
/// itself, with or without `--demo-moon-today`.
///
/// The frames are measured, not assumed: each one's lit share of the disk,
/// and which side is lit (`frames(of:)`). They're NASA SVS's "Moon Phase
/// and Libration, 2025" in its north-up version: north at the top, as the
/// Moon looks from the northern hemisphere, so a waxing Moon is lit on the
/// right and a waning one on the left. (South of the equator the same Moon
/// looks turned over; how much is lit, and whether it's waxing, is the same
/// everywhere.) The frame picked is the nearest in the cycle on the Moon's
/// own side (`frame(for:among:)`), and it's served as a GIF of two frames,
/// both that one (`heldGIF(from:frame:)`): two, so the app still treats it
/// as an animation, with its GIF badge, as in the clips.
nonisolated enum DemoMoon {
    /// The launch argument. It takes no value.
    static let argument = "--demo-moon-today"
    /// `--demo-moon-date 2026-12-31`: that day's Moon. It takes a value.
    static let dateArgument = "--demo-moon-date"
    /// The bundled GIF it holds (`DemoMedia.files`).
    static let fileName = "moon-phases.gif"

    /// What a frame of the GIF shows.
    struct Frame: Hashable, Sendable {
        /// Its place in the GIF, from 0.
        let index: Int
        /// The share of the disk that's lit, from 0 to 1.
        let litFraction: Double
        /// Whether the lit part is right of the disk's middle, as a waxing
        /// Moon's is in these north-up frames.
        let litOnRight: Bool

        /// Whether which side is lit can be told: not when the disk is
        /// almost all lit or all dark, near full and new.
        var showsSide: Bool {
            litFraction > 0.01 && litFraction < 0.97
        }

        /// Where in the cycle this frame is, in degrees (as `MoonPhase.cycleAngle`),
        /// on the waxing side or the waning one.
        func cycleAngle(waxing: Bool) -> Double {
            let fromNew = acos(min(1, max(-1, 1 - 2 * litFraction))) * 180 / .pi
            return waxing ? fromNew : 360 - fromNew
        }

        /// How far this frame is from `phase` round the cycle, in degrees.
        /// A frame that doesn't show its side is taken on the nearer one.
        func distance(to phase: MoonPhase) -> Double {
            let sides = showsSide ? [litOnRight] : [true, false]
            return sides.map { waxing in
                let apart = abs(cycleAngle(waxing: waxing) - phase.cycleAngle).truncatingRemainder(dividingBy: 360)
                return min(apart, 360 - apart)
            }.min() ?? 360
        }
    }

    /// The frame held for a date, and the Moon it stands for.
    struct Hold: Sendable {
        let phase: MoonPhase
        let frame: Frame
        let frameCount: Int
        /// The GIF served in its place.
        let data: Data
    }

    /// Measures every frame of a GIF of the Moon on a black sky. A pixel
    /// brighter than 1/255 is the disk (the dark part is faintly drawn, by
    /// earthshine), and brighter than 30/255 is lit, which earthshine never
    /// is in these frames.
    static func frames(of data: Data) -> [Frame] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return [] }
        return (0..<CGImageSourceGetCount(source)).compactMap { index in
            guard let image = CGImageSourceCreateImageAtIndex(source, index, nil) else { return nil }
            return measure(image, index: index)
        }
    }

    private static func measure(_ image: CGImage, index: Int) -> Frame? {
        let width = image.width, height = image.height
        guard width > 0, height > 0,
              let context = CGContext(
                  data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
              )
        else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(bounds)
        context.draw(image, in: bounds)
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        var disk = 0, lit = 0, litX = 0
        var minX = width, maxX = -1
        for y in 0..<height {
            let row = pixels + y * context.bytesPerRow
            for x in 0..<width {
                let value = row[x]
                guard value > 1 else { continue }
                disk += 1
                minX = min(minX, x)
                maxX = max(maxX, x)
                if value > 30 {
                    lit += 1
                    litX += x
                }
            }
        }
        guard disk > 0 else { return nil }
        let middle = Double(minX + maxX) / 2
        let litMiddle = lit > 0 ? Double(litX) / Double(lit) : middle
        return Frame(index: index, litFraction: Double(lit) / Double(disk), litOnRight: litMiddle > middle)
    }

    /// The frame nearest `phase` in the cycle, among those lit on the
    /// Moon's side (or showing no side, near full and new).
    static func frame(for phase: MoonPhase, among frames: [Frame]) -> Frame? {
        let sameSide = frames.filter { !$0.showsSide || $0.litOnRight == phase.isWaxing }
        return (sameSide.isEmpty ? frames : sameSide).min { $0.distance(to: phase) < $1.distance(to: phase) }
    }

    /// A GIF that shows frame `index` of `data` and nothing else: two
    /// frames, both that one, with its delay, looping as the original does.
    static func heldGIF(from data: Data, frame index: Int) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), index < CGImageSourceGetCount(source),
              let image = CGImageSourceCreateImageAtIndex(source, index, nil)
        else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
            ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.gif.identifier as CFString, 2, nil) else { return nil }
        CGImageDestinationSetProperties(destination, [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0],
        ] as CFDictionary)
        let frame = [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay, kCGImagePropertyGIFUnclampedDelayTime: delay],
        ] as CFDictionary
        CGImageDestinationAddImage(destination, image, frame)
        CGImageDestinationAddImage(destination, image, frame)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    /// The Moon GIF `data` held on its frame for `date`, or nil if it
    /// can't be read.
    static func hold(_ data: Data, at date: Date) -> Hold? {
        let frames = frames(of: data)
        let phase = MoonPhase(at: date)
        guard let frame = frame(for: phase, among: frames), let held = heldGIF(from: data, frame: frame.index) else { return nil }
        return Hold(phase: phase, frame: frame, frameCount: frames.count, data: held)
    }

    /// The day `--demo-moon-date 2026-12-31` names (noon that day in
    /// `timeZone`); nil without it, or for anything but a real date.
    static func day(from arguments: [String], timeZone: TimeZone = .current) -> Date? {
        guard let index = arguments.firstIndex(of: dateArgument), arguments.indices.contains(index + 1) else { return nil }
        return HolidayCalendar.date(fromArgument: arguments[index + 1], timeZone: timeZone)
    }

    /// `now`'s time of day on `day`'s date: the moment whose Moon
    /// `--demo-moon-date` holds.
    static func date(_ now: Date, on day: Date, calendar: Calendar = .current) -> Date {
        var parts = calendar.dateComponents([.era, .year, .month, .day], from: day)
        let time = calendar.dateComponents([.hour, .minute, .second], from: now)
        parts.hour = time.hour
        parts.minute = time.minute
        parts.second = time.second
        return calendar.date(from: parts) ?? day
    }

    /// This run's hold, made the first time the GIF is served, for the
    /// demo's date then (`DemoClock.now`), or for its time of day on
    /// `--demo-moon-date`'s day.
    private static let today = Mutex<Hold??>(nil)

    /// The GIF to serve for `data` (the bundled moon GIF) in this run;
    /// `day` is `--demo-moon-date`'s.
    static func todaysGIF(from data: Data, day: Date? = DemoMedia.moonDay) -> Data? {
        today.withLock { cached in
            if let cached { return cached?.data }
            let moment = day.map { date(DemoClock.now, on: $0) } ?? DemoClock.now
            let hold = hold(data, at: moment)
            cached = .some(hold)
            if let hold {
                let line = String(
                    format: "demo: the moon GIF holds frame %d of %d (%.0f%% lit, %@) for the Moon on %@: %.0f%% lit, %@, %.1f days old\n",
                    hold.frame.index, hold.frameCount, hold.frame.litFraction * 100,
                    hold.frame.showsSide ? (hold.frame.litOnRight ? "lit on the right" : "lit on the left") : "no side shown",
                    ISO8601DateFormatter().string(from: moment), hold.phase.illuminatedFraction * 100,
                    hold.phase.isWaxing ? "waxing" : "waning", hold.phase.age
                )
                FileHandle.standardError.write(Data(line.utf8))
            }
            return hold?.data
        }
    }
}
