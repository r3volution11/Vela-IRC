// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore

@Suite("Holiday calendar")
struct HolidayCalendarTests {
    let newYork = TimeZone(identifier: "America/New_York")!
    let tokyo = TimeZone(identifier: "Asia/Tokyo")!
    let losAngeles = TimeZone(identifier: "America/Los_Angeles")!

    /// `hour`:`minute` on the day in `timeZone`.
    func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0, in timeZone: TimeZone) -> Date {
        HolidayCalendar.calendar(in: timeZone).date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test func snowsAllDecemberAndNoOtherDay() {
        func snows(_ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Bool {
            HolidayCalendar.touches(on: date(2026, month, day, hour, minute, in: newYork), timeZone: newYork, region: "US").contains(.snow)
        }
        #expect(!snows(11, 30))
        #expect(!snows(11, 30, 23, 59))
        #expect(snows(12, 1, 0, 0))
        #expect(snows(12, 1))
        #expect(snows(12, 20))
        #expect(snows(12, 31))
        #expect(snows(12, 31, 23, 59))
        #expect(HolidayCalendar.touches(on: date(2027, 1, 1, 0, 0, in: newYork), timeZone: newYork, region: "US").isEmpty)
        #expect(HolidayCalendar.touches(on: date(2027, 7, 4, in: newYork), timeZone: newYork, region: "US").isEmpty)
    }

    @Test func santaFliesUntilChristmasDay() {
        func flies(_ month: Int, _ day: Int, _ hour: Int = 12) -> Bool {
            HolidayCalendar.touches(on: date(2026, month, day, hour, in: newYork), timeZone: newYork, region: "US").contains(.santa)
        }
        #expect(!flies(11, 30))
        #expect(flies(12, 1, 0))
        #expect(flies(12, 24))
        #expect(flies(12, 25, 23))
        #expect(!flies(12, 26, 0))
        #expect(!flies(12, 31))
    }

    @Test func followsTheDevicesTimeZone() {
        // One instant: already December 1 in Tokyo, still November 30 in
        // Los Angeles.
        let instant = date(2026, 12, 1, 9, 0, in: tokyo)
        #expect(HolidayCalendar.touches(on: instant, timeZone: tokyo, region: "JP") == [.snow, .santa])
        #expect(HolidayCalendar.touches(on: instant, timeZone: losAngeles, region: "US").isEmpty)
        // And the other end: New Year's Day in Tokyo, still December 31 in
        // Los Angeles.
        let newYear = date(2027, 1, 1, 9, 0, in: tokyo)
        #expect(HolidayCalendar.touches(on: newYear, timeZone: tokyo, region: "JP").isEmpty)
        // December 31: snow, and Santa's home.
        #expect(HolidayCalendar.touches(on: newYear, timeZone: losAngeles, region: "US") == [.snow])
    }

    @Test func decemberSnowIsEverywhere() {
        let day = date(2026, 12, 20, in: newYork)
        for region in ["US", "GB", "JP", "AU", "BR", nil] as [String?] {
            #expect(HolidayCalendar.touches(on: day, timeZone: newYork, region: region) == [.snow, .santa])
        }
    }

    @Test func aRegionalHolidayIsOnlyMarkedInItsRegions() {
        let fourth = Holiday(id: "test-fourth", touch: .snow, days: .days(month: 7, 4...4), regions: ["US"])
        let day = date(2026, 7, 4, in: newYork)
        #expect(HolidayCalendar.touches(on: day, timeZone: newYork, region: "US", holidays: [fourth]) == [.snow])
        #expect(HolidayCalendar.touches(on: day, timeZone: newYork, region: "us", holidays: [fourth]) == [.snow])
        #expect(HolidayCalendar.touches(on: day, timeZone: newYork, region: "CA", holidays: [fourth]).isEmpty)
        #expect(HolidayCalendar.touches(on: day, timeZone: newYork, region: nil, holidays: [fourth]).isEmpty)
        #expect(HolidayCalendar.touches(on: date(2026, 7, 5, in: newYork), timeZone: newYork, region: "US", holidays: [fourth]).isEmpty)
    }

    @Test func usesTheGregorianCalendarWhateverTheDeviceShows() {
        #expect(HolidayCalendar.calendar(in: tokyo).identifier == .gregorian)
        #expect(HolidayCalendar.calendar(in: tokyo).timeZone == tokyo)
    }

    @Test func looksAgainAtTheNextMidnight() {
        let evening = date(2026, 11, 30, 21, 15, in: newYork)
        #expect(HolidayCalendar.nextCheck(after: evening, timeZone: newYork) == date(2026, 12, 1, 0, 0, in: newYork))
        let newYearsEve = date(2026, 12, 31, 23, 59, in: newYork)
        #expect(HolidayCalendar.nextCheck(after: newYearsEve, timeZone: newYork) == date(2027, 1, 1, 0, 0, in: newYork))
    }

    @Test func readsTheHolidayDateArgument() throws {
        let day = try #require(HolidayCalendar.date(fromArgument: "2026-12-20", timeZone: newYork))
        #expect(day == date(2026, 12, 20, in: newYork))
        #expect(HolidayCalendar.date(fromArgument: "2026-13-01", timeZone: newYork) == nil)
        #expect(HolidayCalendar.date(fromArgument: "2026-02-30", timeZone: newYork) == nil)
        #expect(HolidayCalendar.date(fromArgument: "December 20", timeZone: newYork) == nil)
        #expect(HolidayCalendar.date(fromArgument: "", timeZone: newYork) == nil)
    }

    @Test func forcesADateOnlyWhenAsked() {
        #expect(HolidayController.forcedDate(in: ["Vela", "--demo"], isDemo: true) == nil)
        #expect(HolidayController.forcedDate(in: ["Vela", "--holiday-date"], isDemo: true) == nil)
        #expect(HolidayController.forcedDate(in: ["Vela", "--holiday-date", "2026-12-20"], isDemo: true) != nil)
    }

    @MainActor
    @Test func theControllerShowsTodaysTouches() {
        let tz = TimeZone.current
        let december = HolidayController(date: date(2026, 12, 18, in: tz), region: { "US" })
        #expect(december.touches == [.snow, .santa])
        let november = HolidayController(date: date(2026, 11, 30, in: tz), region: { "US" })
        #expect(november.touches.isEmpty)
        let january = HolidayController(date: date(2027, 1, 1, in: tz), region: { "US" })
        #expect(january.touches.isEmpty)
    }

    @MainActor
    @Test func theControllerLooksAgainWhenTheDayChanges() async throws {
        let tz = TimeZone.current
        var now = date(2026, 11, 30, 23, 59, in: tz)
        let controller = HolidayController(now: { now }, region: { nil })
        #expect(controller.touches.isEmpty)
        controller.start()
        defer { controller.stop() }
        now = date(2026, 12, 1, 0, 0, in: tz)
        NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
        try await waitUntil { controller.touches == [.snow, .santa] }
        now = date(2027, 1, 1, 0, 1, in: tz)
        NotificationCenter.default.post(name: .NSSystemClockDidChange, object: nil)
        try await waitUntil { controller.touches.isEmpty }
    }
}
