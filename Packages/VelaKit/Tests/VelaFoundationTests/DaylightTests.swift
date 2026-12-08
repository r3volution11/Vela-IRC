// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaFoundation

/// Sunrise and sunset worked out on the device, and the day and night they
/// make for switching themes.
@Suite("Daylight")
struct DaylightTests {
    private static let newYork = GeoCoordinate(latitude: 40.7128, longitude: -74.0060)
    private static let indianapolis = GeoCoordinate(latitude: 39.7684, longitude: -86.1581)
    private static let sydney = GeoCoordinate(latitude: -33.8688, longitude: 151.2093)
    private static let tromso = GeoCoordinate(latitude: 69.6492, longitude: 18.9553)

    private func date(_ text: String, _ zone: String) -> Date {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: zone)
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: text)!
    }

    private func expect(_ actual: Date, near expected: Date, minutes: Double = 4, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(abs(actual.timeIntervalSince(expected)) <= minutes * 60, "\(actual) vs \(expected)", sourceLocation: sourceLocation)
    }

    // Almanac times (US Naval Observatory / timeanddate.com), to the minute.

    @Test func newYorkOnTheLongestDay() throws {
        let zone = "America/New_York"
        guard case .normal(let rise, let set) = SolarTimes.day(containing: date("2026-06-21 12:00", zone), at: Self.newYork, in: TimeZone(identifier: zone)!) else {
            Issue.record("the sun rises and sets in New York")
            return
        }
        expect(rise, near: date("2026-06-21 05:25", zone))
        expect(set, near: date("2026-06-21 20:31", zone))
    }

    @Test func indianapolisOnTheShortestDay() throws {
        let zone = "America/Indiana/Indianapolis"
        guard case .normal(let rise, let set) = SolarTimes.day(containing: date("2026-12-21 12:00", zone), at: Self.indianapolis, in: TimeZone(identifier: zone)!) else {
            Issue.record("the sun rises and sets in Indianapolis")
            return
        }
        expect(rise, near: date("2026-12-21 08:03", zone))
        expect(set, near: date("2026-12-21 17:24", zone))
    }

    @Test func sydneyInItsSummer() throws {
        let zone = "Australia/Sydney"
        guard case .normal(let rise, let set) = SolarTimes.day(containing: date("2026-12-21 12:00", zone), at: Self.sydney, in: TimeZone(identifier: zone)!) else {
            Issue.record("the sun rises and sets in Sydney")
            return
        }
        expect(rise, near: date("2026-12-21 05:41", zone))
        expect(set, near: date("2026-12-21 20:05", zone))
    }

    @Test func tromsoHasPolarNightAndMidnightSun() {
        let zone = TimeZone(identifier: "Europe/Oslo")!
        #expect(SolarTimes.day(containing: date("2026-12-21 12:00", "Europe/Oslo"), at: Self.tromso, in: zone) == .alwaysDown)
        #expect(SolarTimes.day(containing: date("2026-06-21 12:00", "Europe/Oslo"), at: Self.tromso, in: zone) == .alwaysUp)
    }

    // MARK: Schedules

    @Test func sunriseAndSunsetWithOffsets() throws {
        let zone = TimeZone(identifier: "America/New_York")!
        let plain = DaylightSchedule(rule: .sun(place: Self.newYork, sunriseOffset: 0, sunsetOffset: 0), timeZone: zone)
        let late = DaylightSchedule(rule: .sun(place: Self.newYork, sunriseOffset: 30, sunsetOffset: 60), timeZone: zone)
        let evening = date("2026-06-21 21:00", "America/New_York")
        #expect(!plain.phase(at: evening).isDaytime, "after sunset")
        #expect(late.phase(at: evening).isDaytime, "night waits an hour past sunset")
        let next = try #require(late.phase(at: evening).nextChange)
        expect(next, near: date("2026-06-21 21:31", "America/New_York"))
        let morning = date("2026-06-21 05:40", "America/New_York")
        #expect(plain.phase(at: morning).isDaytime)
        #expect(!late.phase(at: morning).isDaytime, "day waits half an hour past sunrise")
    }

    @Test func polarNightStaysNight() {
        let schedule = DaylightSchedule(rule: .sun(place: Self.tromso, sunriseOffset: 0, sunsetOffset: 0), timeZone: TimeZone(identifier: "Europe/Oslo")!)
        #expect(!schedule.phase(at: date("2026-12-21 12:00", "Europe/Oslo")).isDaytime)
        let summer = schedule.phase(at: date("2026-06-21 02:00", "Europe/Oslo"))
        #expect(summer.isDaytime, "midnight sun")
    }

    @Test func setTimes() throws {
        let zone = TimeZone(identifier: "America/Chicago")!
        let schedule = DaylightSchedule(rule: .times(dayStarts: 7 * 60, nightStarts: 19 * 60), timeZone: zone)
        #expect(schedule.phase(at: date("2026-03-03 06:59", "America/Chicago")).isDaytime == false)
        let noon = schedule.phase(at: date("2026-03-03 12:00", "America/Chicago"))
        #expect(noon.isDaytime)
        #expect(noon.nextChange == date("2026-03-03 19:00", "America/Chicago"))
        let night = schedule.phase(at: date("2026-03-03 23:00", "America/Chicago"))
        #expect(night.nextChange == date("2026-03-04 07:00", "America/Chicago"))
    }

    @Test func setTimesThroughMidnight() {
        let zone = TimeZone(identifier: "UTC")!
        // A night owl's day: 14:00 to 06:00.
        let schedule = DaylightSchedule(rule: .times(dayStarts: 14 * 60, nightStarts: 6 * 60), timeZone: zone)
        #expect(schedule.phase(at: date("2026-03-03 02:00", "UTC")).isDaytime)
        #expect(!schedule.phase(at: date("2026-03-03 10:00", "UTC")).isDaytime)
        #expect(schedule.phase(at: date("2026-03-03 15:00", "UTC")).isDaytime)
    }

    @Test func setTimesAcrossADaylightSavingChange() {
        let zone = TimeZone(identifier: "America/New_York")!
        let schedule = DaylightSchedule(rule: .times(dayStarts: 7 * 60, nightStarts: 19 * 60), timeZone: zone)
        // 8 March 2026: clocks go forward at 2:00.
        let phase = schedule.phase(at: date("2026-03-08 01:30", "America/New_York"))
        #expect(!phase.isDaytime)
        #expect(phase.nextChange == date("2026-03-08 07:00", "America/New_York"))
    }

    @Test func clockTimes() {
        #expect(DaylightSchedule.minutes(fromClockTime: "07:30") == 450)
        #expect(DaylightSchedule.minutes(fromClockTime: " 19:05 ") == 1145)
        #expect(DaylightSchedule.minutes(fromClockTime: "24:00") == nil)
        #expect(DaylightSchedule.minutes(fromClockTime: "7") == nil)
        #expect(DaylightSchedule.clockTime(fromMinutes: 450) == "07:30")
    }

    // MARK: Time zones

    @Test func timeZoneCities() throws {
        let indianapolis = try #require(TimeZoneLocations.coordinate(for: TimeZone(identifier: "America/Indiana/Indianapolis")!))
        #expect(abs(indianapolis.latitude - 39.77) < 0.01)
        #expect(abs(indianapolis.longitude - -86.16) < 0.01)
        #expect(TimeZoneLocations.cityName(for: TimeZone(identifier: "America/New_York")!) == "New York")
        #expect(TimeZoneLocations.coordinate(for: TimeZone(identifier: "GMT")!) == nil)
        #expect(TimeZoneLocations.table.count > 400)
        // The device's own zone, whatever it is, should be there.
        #expect(TimeZoneLocations.coordinate(for: .current) != nil || TimeZone.current.identifier.hasPrefix("GMT") || TimeZone.current.identifier == "UTC")
    }
}
