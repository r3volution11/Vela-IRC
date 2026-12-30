// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore

/// `--demo-clock 9:41`: demo mode dated as if it's 9:41 today, for
/// screenshots and videos whose status bar is fixed at 9:41.
///
/// A test that starts the clock does so on the main actor and puts it
/// back before it returns, with no `await` between: no other test's demo
/// sees it.
@MainActor
@Suite("Demo clock")
struct DemoClockTests {
    private let newYork: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    @Test func timesOfDay() {
        #expect(DemoClock.TimeOfDay(hour: 9, minute: 41) != nil)
        #expect(DemoClock.TimeOfDay(hour: 0, minute: 0) != nil)
        #expect(DemoClock.TimeOfDay(hour: 23, minute: 59) != nil)
        #expect(DemoClock.TimeOfDay(hour: 24, minute: 0) == nil)
        #expect(DemoClock.TimeOfDay(hour: 9, minute: 60) == nil)
        #expect(DemoClock.TimeOfDay(hour: -1, minute: 30) == nil)
    }

    /// 9:41 on the same day, from a real time before it or after it.
    @Test func sameDayWhateverTheRealTime() throws {
        let time = try #require(DemoClock.TimeOfDay(hour: 9, minute: 41))
        for (hour, minute) in [(0, 5), (8, 0), (9, 41), (15, 12), (23, 59)] {
            let real = try #require(newYork.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: hour, minute: minute, second: 33)))
            let date = time.date(on: real, calendar: newYork)
            #expect(newYork.isDate(date, inSameDayAs: real), "from \(hour):\(minute)")
            let parts = newYork.dateComponents([.hour, .minute, .second], from: date)
            #expect(parts.hour == 9 && parts.minute == 41 && parts.second == 0, "from \(hour):\(minute)")
        }
        // A time the clocks skip (2:30 AM as summer time starts) stays on that day.
        let skipped = try #require(DemoClock.TimeOfDay(hour: 2, minute: 30))
        let springForward = try #require(newYork.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12)))
        #expect(newYork.isDate(skipped.date(on: springForward, calendar: newYork), inSameDayAs: springForward))
    }

    /// Without `--demo-clock`, the demo's clock is the real one.
    @Test func realTimeUnlessStarted() {
        #expect(!DemoClock.isSet)
        #expect(abs(DemoClock.now.timeIntervalSinceNow) < 1)
    }

    /// The demo's lines count back from 9:41 today: #vela's newest is at
    /// 9:39, nothing anywhere is after 9:41 or on another day (but #ergo's
    /// history from last night, on the day before), and read positions and
    /// Activity's mentions follow.
    @Test func contentCountsBackFromTheClock() throws {
        let time = try #require(DemoClock.TimeOfDay(hour: 9, minute: 41))
        DemoClock.start(at: time)
        defer { DemoClock.reset() }
        #expect(DemoClock.isSet)

        let calendar = Calendar.current
        let now = DemoClock.now
        #expect(calendar.component(.hour, from: now) == 9)
        #expect(calendar.component(.minute, from: now) == 41)

        let app = AppModel.demo()
        let vela = try #require(app.selectedBuffer)
        #expect(vela.name == "#vela")
        let newest = try #require(vela.lines.last?.time)
        #expect(calendar.component(.hour, from: newest) == 9)
        #expect(calendar.component(.minute, from: newest) == 39)

        let later = DemoClock.now
        let yesterday = try #require(calendar.date(byAdding: .day, value: -1, to: now))
        var lines = 0
        var lastNight = 0
        for session in app.sessions {
            for buffer in session.allBuffers {
                for line in buffer.lines {
                    lines += 1
                    #expect(line.time <= later, "\(buffer.name): \(line.text)")
                    if buffer.name == "#ergo", calendar.isDate(line.time, inSameDayAs: yesterday) {
                        lastNight += 1
                        continue
                    }
                    #expect(calendar.isDate(line.time, inSameDayAs: now), "\(buffer.name): \(line.text)")
                }
                if let read = buffer.lastReadAt {
                    #expect(read <= later && calendar.isDate(read, inSameDayAs: now), "\(buffer.name)")
                }
            }
        }
        #expect(lines > 50)
        #expect(lastNight > 0)
        // The consoles too: "Connected as doug" is at 9:41.
        let console = try #require(app.sessions.first?.serverBuffer.lines.first)
        #expect(calendar.component(.minute, from: console.time) == 41)
        #expect(!app.activity.entries.isEmpty)
        for entry in app.activity.entries {
            #expect(entry.time <= later && calendar.isDate(entry.time, inSameDayAs: now))
        }
    }

    /// Reports in a demo are made at its time, after the line they report.
    @Test func reportsAtTheDemosTime() throws {
        let time = try #require(DemoClock.TimeOfDay(hour: 9, minute: 41))
        DemoClock.start(at: time)
        defer { DemoClock.reset() }
        let app = AppModel.demo()
        let session = try #require(app.sessions.first)
        let vela = try #require(app.selectedBuffer)
        let line = try #require(vela.lines.last)
        let report = session.report(line, in: vela)
        #expect(report.reportedAt >= line.time)
        #expect(Calendar.current.component(.minute, from: report.reportedAt) == 41)
    }
}
