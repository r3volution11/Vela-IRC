// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization

/// The time demo mode shows: the real time, unless `--demo-clock 9:41`
/// (`DemoArguments`) started it at 9:41 today. It runs on from there like
/// any clock, so App Store screenshots and preview videos show messages
/// that agree with a status bar fixed at 9:41, whatever the real time.
///
/// What shows demo content against now reads it: the sample conversations'
/// times (`DemoContent`), what you send in the demo, Activity's and a
/// Recap's labels and spans, Catch Me Up's Recap, a report's time, the
/// Settings preview's messages and the demo's day and night themes. Day
/// dividers need nothing: the content stays on the real today. Everything
/// measured against the real clock keeps it (typing indicators, expiry,
/// timers, caches), so the two clocks never meet.
///
/// Set once, as a demo run starts and before its content is made. Without
/// `--demo-clock` it reads `Date()`, and nothing outside demo mode sets it.
nonisolated public enum DemoClock {
    /// A time of day, on the 24-hour clock: `--demo-clock 9:41`.
    public struct TimeOfDay: Hashable, Sendable {
        public let hour: Int
        public let minute: Int

        /// Nil unless `hour` is 0–23 and `minute` 0–59.
        public init?(hour: Int, minute: Int) {
            guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
            self.hour = hour
            self.minute = minute
        }

        /// This time on `day`'s date, on the minute.
        public func date(on day: Date, calendar: Calendar = .current) -> Date {
            var parts = calendar.dateComponents([.era, .year, .month, .day], from: day)
            parts.hour = hour
            parts.minute = minute
            parts.second = 0
            return calendar.date(from: parts) ?? day
        }
    }

    /// Seconds from the real clock to the demo's, while it's set.
    private static let offset = Mutex<TimeInterval?>(nil)

    /// Now, as the demo shows it.
    public static var now: Date {
        offset.withLock { $0 }.map { Date(timeIntervalSinceNow: $0) } ?? Date()
    }

    /// Whether `--demo-clock` set the time.
    public static var isSet: Bool {
        offset.withLock { $0 != nil }
    }

    /// Makes now read `time` today, from here on.
    public static func start(at time: TimeOfDay, calendar: Calendar = .current) {
        let real = Date()
        offset.withLock { $0 = time.date(on: real, calendar: calendar).timeIntervalSince(real) }
    }

    /// The real time again (tests).
    static func reset() {
        offset.withLock { $0 = nil }
    }
}
