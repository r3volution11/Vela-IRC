// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation

/// A small touch Vela adds on a holiday (`appearance.celebrateHolidays`).
nonisolated public enum HolidayTouch: String, Sendable, CaseIterable {
    /// Snow falling on the welcome scene.
    case snow
    /// Santa's sleigh flying across the welcome scene's sky.
    case santa
}

/// A day, or days, that Vela marks with a touch, and where.
///
/// Vela works holidays out on the device, from its own clock, time zone
/// and region: nothing is looked up online.
nonisolated public struct Holiday: Sendable, Identifiable, Equatable {
    /// When a holiday falls, on the Gregorian calendar.
    public enum Days: Sendable, Equatable {
        /// Every day of a month (1 is January).
        case month(Int)
        /// Some days of a month: `.days(month: 7, 4...4)`.
        case days(month: Int, ClosedRange<Int>)
        // A holiday that moves (the fourth Thursday in November, say)
        // would be a case here, with its rule in `contains(_:calendar:)`.

        /// Whether `date` is one of these days, on `calendar`.
        func contains(_ date: Date, calendar: Calendar) -> Bool {
            let parts = calendar.dateComponents([.month, .day], from: date)
            guard let month = parts.month, let day = parts.day else { return false }
            switch self {
            case .month(let m): return month == m
            case .days(let m, let range): return month == m && range.contains(day)
            }
        }
    }

    public let id: String
    public let touch: HolidayTouch
    public let days: Days
    /// The regions it's marked in, as ISO 3166 codes ("US"), or nil for
    /// everywhere. A device's region is the one in its language and region
    /// settings.
    public let regions: Set<String>?

    public init(id: String, touch: HolidayTouch, days: Days, regions: Set<String>? = nil) {
        self.id = id
        self.touch = touch
        self.days = days
        self.regions = regions
    }

    /// Whether it's marked on `date` in `region`.
    public func falls(on date: Date, calendar: Calendar, region: String?) -> Bool {
        if let regions {
            guard let region, regions.contains(region.uppercased()) else { return false }
        }
        return days.contains(date, calendar: calendar)
    }
}

/// The holidays Vela marks, and what to show on a given day. Pure: the
/// date, time zone and region come in, so tests can ask about any day
/// anywhere.
///
/// To add a holiday, add it to ``holidays`` (and a ``HolidayTouch`` if it
/// brings a new one), with `regions` when it's only marked in some
/// countries.
nonisolated public enum HolidayCalendar {
    public static let holidays: [Holiday] = [
        // Snow on the welcome scene, all December, everywhere.
        Holiday(id: "december", touch: .snow, days: .month(12)),
        // Santa flies across it until Christmas Day, everywhere.
        Holiday(id: "santa", touch: .santa, days: .days(month: 12, 1...25)),
    ]

    /// The Gregorian calendar in `timeZone`: holidays fall on its days,
    /// whatever calendar the device shows.
    public static func calendar(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// The touches to show at `date` in `timeZone`, for a device in
    /// `region` (an ISO 3166 code, or nil when it has none).
    public static func touches(
        on date: Date,
        timeZone: TimeZone = .current,
        region: String? = Locale.current.region?.identifier,
        holidays: [Holiday] = holidays
    ) -> Set<HolidayTouch> {
        let calendar = calendar(in: timeZone)
        return Set(holidays.filter { $0.falls(on: date, calendar: calendar, region: region) }.map(\.touch))
    }

    /// When to look again: the start of the next day in `timeZone`.
    public static func nextCheck(after date: Date, timeZone: TimeZone = .current) -> Date {
        let calendar = calendar(in: timeZone)
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: 1, to: start) ?? date.addingTimeInterval(24 * 3600)
    }

    /// The date `--holiday-date 2026-12-20` asks for: noon that day in
    /// `timeZone`. Nil for anything else.
    public static func date(fromArgument text: String, timeZone: TimeZone = .current) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        let components = DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)
        let calendar = calendar(in: timeZone)
        guard let date = calendar.date(from: components),
              calendar.dateComponents([.year, .month, .day], from: date) == DateComponents(year: parts[0], month: parts[1], day: parts[2])
        else { return nil }
        return date
    }
}

/// Today's holiday touches, kept current: checked when the day changes
/// (and when the clock, the time zone or the region does, and on waking),
/// never on a timer that runs all day. Whether to show them is
/// `appearance.celebrateHolidays`, which the views read.
@MainActor
@Observable
public final class HolidayController {
    /// What today brings.
    public private(set) var touches: Set<HolidayTouch>

    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let region: () -> String?
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var lifecycle: AppLifecycle.Observation?

    /// - Parameters:
    ///   - date: A fixed date to use in place of the clock
    ///     (`--holiday-date`, for screenshots and tests).
    public init(date: Date? = nil, now: @escaping () -> Date = Date.init, region: @escaping () -> String? = { Locale.current.region?.identifier }) {
        let clock = date.map { fixed in { fixed } } ?? now
        self.now = clock
        self.region = region
        self.touches = HolidayCalendar.touches(on: clock(), region: region())
    }

    /// The date `--holiday-date 2026-12-20` forces, in demo mode and
    /// Debug builds; nil otherwise.
    public nonisolated static func forcedDate(in arguments: [String], isDemo: Bool) -> Date? {
        #if !DEBUG
        guard isDemo else { return nil }
        #endif
        guard let index = arguments.firstIndex(of: "--holiday-date"), arguments.indices.contains(index + 1) else { return nil }
        return HolidayCalendar.date(fromArgument: arguments[index + 1])
    }

    /// Watches the clock. Safe to call twice.
    public func start() {
        guard observers.isEmpty else { return }
        let names: [Notification.Name] = [.NSCalendarDayChanged, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange, NSLocale.currentLocaleDidChangeNotification]
        for name in names {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            })
        }
        lifecycle = AppLifecycle.observe { [weak self] event in
            guard event == .resuming else { return }
            self?.update()
        }
        update()
    }

    public func stop() {
        timer?.cancel()
        timer = nil
        for token in observers { NotificationCenter.default.removeObserver(token) }
        observers = []
        lifecycle = nil
    }

    /// Looks at the date again, and waits for the next day.
    public func update() {
        let date = now()
        let today = HolidayCalendar.touches(on: date, region: region())
        if today != touches { touches = today }
        timer?.cancel()
        guard !observers.isEmpty else { return }
        // A second past midnight; `NSCalendarDayChanged` usually comes
        // first, and either one does.
        let delay = max(1, HolidayCalendar.nextCheck(after: date).timeIntervalSince(date) + 1)
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.update()
        }
    }
}

/// When Santa last flew across the welcome scene, so he comes at most once
/// an hour, however often Vela is opened (iOS opens it afresh often). It's
/// kept in this device's defaults (`Vela.santa.lastFlight`), never synced:
/// each device has its own hour.
@MainActor
public final class SantaFlightLog {
    /// The defaults key for the last flight's time.
    public static let key = "Vela.santa.lastFlight"
    /// He flies at most once in this many seconds.
    public static let rest: TimeInterval = 3600

    private let defaults: UserDefaults?
    private let now: () -> Date
    /// The last flight, without `defaults`.
    private var unsaved: Date?

    /// - Parameters:
    ///   - defaults: Where the last flight is kept; nil keeps it in memory
    ///     only.
    ///   - now: The clock.
    public init(defaults: UserDefaults?, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
    }

    /// When he last flew, if he has.
    public var lastFlight: Date? {
        guard let defaults else { return unsaved }
        return defaults.object(forKey: Self.key) as? Date
    }

    /// Whether he may fly now: if he hasn't flown in the last hour (or the
    /// clock has gone back since he did), or whatever the time with
    /// `ignoringRest` (`--santa now` and `--santa loop`).
    public func mayFly(ignoringRest: Bool = false) -> Bool {
        guard !ignoringRest, let lastFlight else { return true }
        let since = now().timeIntervalSince(lastFlight)
        return since >= Self.rest || since < 0
    }

    /// Notes that he's flying now.
    public func recordFlight() {
        let date = now()
        if let defaults {
            defaults.set(date, forKey: Self.key)
        } else {
            unsaved = date
        }
    }
}
