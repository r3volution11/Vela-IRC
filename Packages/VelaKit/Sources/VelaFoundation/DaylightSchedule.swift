// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// When day and night begin, for themes that switch with the time: at
/// sunrise and sunset (moved earlier or later by offsets), or at two set
/// times of day.
public struct DaylightSchedule: Sendable, Equatable {
    public enum Rule: Sendable, Equatable {
        /// Day from sunrise to sunset at `place`, each moved by its offset
        /// in minutes (negative is earlier). Midnight sun counts as day,
        /// polar night as night.
        case sun(place: GeoCoordinate, sunriseOffset: Int, sunsetOffset: Int)
        /// Day from `dayStarts` to `nightStarts`, in minutes after
        /// midnight. Night can start before day does (a night owl's day
        /// from 14:00 to 06:00 runs through midnight).
        case times(dayStarts: Int, nightStarts: Int)
    }

    /// Day or night at a moment, and when that changes.
    public struct Phase: Sendable, Equatable {
        public var isDaytime: Bool
        /// The next switch, or nil when none comes within the next two days.
        public var nextChange: Date?
    }

    public var rule: Rule
    public var timeZone: TimeZone

    public init(rule: Rule, timeZone: TimeZone) {
        self.rule = rule
        self.timeZone = timeZone
    }

    /// Whether it's day at `date`, and the next switch after it.
    public func phase(at date: Date) -> Phase {
        let events = events(around: date)
        let current = events.last { $0.date <= date }?.isDaytime ?? true
        let next = events.first { $0.date > date && $0.isDaytime != current }?.date
        return Phase(isDaytime: current, nextChange: next)
    }

    /// The day and night that `date` falls in: when the current phase began
    /// and when it ends, for showing "Day until 5:48 PM".
    public func todaysSwitches(containing date: Date) -> (dayStarts: Date?, nightStarts: Date?) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(for: date)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        let todays = events(onDays: [today]).filter { $0.date >= today && $0.date < tomorrow }
        return (todays.first { $0.isDaytime }?.date, todays.first { !$0.isDaytime }?.date)
    }

    private struct Event {
        let date: Date
        let isDaytime: Bool
    }

    /// Switches from the day before `date` to two days after, in order.
    private func events(around date: Date) -> [Event] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(for: date)
        let days = (-1...2).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        return events(onDays: days)
    }

    private func events(onDays days: [Date]) -> [Event] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var events: [Event] = []
        for day in days {
            switch rule {
            case .sun(let place, let sunriseOffset, let sunsetOffset):
                // Midday, so a day that starts at a DST change still finds
                // its own calendar date.
                let noon = day.addingTimeInterval(12 * 3600)
                switch SolarTimes.day(containing: noon, at: place, in: timeZone) {
                case .normal(let sunrise, let sunset):
                    events.append(Event(date: sunrise.addingTimeInterval(Double(sunriseOffset) * 60), isDaytime: true))
                    events.append(Event(date: sunset.addingTimeInterval(Double(sunsetOffset) * 60), isDaytime: false))
                case .alwaysUp:
                    events.append(Event(date: day, isDaytime: true))
                case .alwaysDown:
                    events.append(Event(date: day, isDaytime: false))
                }
            case .times(let dayStarts, let nightStarts):
                if let start = Self.time(dayStarts, on: day, calendar: calendar) {
                    events.append(Event(date: start, isDaytime: true))
                }
                if let start = Self.time(nightStarts, on: day, calendar: calendar) {
                    events.append(Event(date: start, isDaytime: false))
                }
            }
        }
        // Stable, so day comes first when two switches land together.
        return events.enumerated()
            .sorted { $0.element.date == $1.element.date ? $0.offset < $1.offset : $0.element.date < $1.element.date }
            .map(\.element)
    }

    /// `minutes` after midnight on `day`, in the calendar's time zone. A
    /// time skipped by a DST change moves to the next one that exists.
    private static func time(_ minutes: Int, on day: Date, calendar: Calendar) -> Date? {
        let minutes = ((minutes % 1440) + 1440) % 1440
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day, matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)
    }

    /// "07:30" → 450 minutes after midnight; nil for anything else.
    public static func minutes(fromClockTime text: String) -> Int? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        return hour * 60 + minute
    }

    /// 450 → "07:30".
    public static func clockTime(fromMinutes minutes: Int) -> String {
        let minutes = ((minutes % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
}
