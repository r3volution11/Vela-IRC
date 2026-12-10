// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaIntelligence
import VelaStore
@testable import VelaUI

/// `--demo-clock 9:41`, as `DemoArguments` reads it, and the times shown
/// against now that follow it.
@MainActor
@Suite("--demo-clock")
struct DemoClockArgumentTests {
    private func clock(_ value: String) -> DemoClock.TimeOfDay? {
        DemoArguments.clock(from: ["Vela", "--demo", "--theme", "Palenight", "--demo-clock", value])
    }

    @Test func readsATimeOfDay() {
        #expect(clock("9:41") == DemoClock.TimeOfDay(hour: 9, minute: 41))
        #expect(clock("09:41") == DemoClock.TimeOfDay(hour: 9, minute: 41))
        #expect(clock("21:05") == DemoClock.TimeOfDay(hour: 21, minute: 5))
        #expect(clock("0:00") == DemoClock.TimeOfDay(hour: 0, minute: 0))
        #expect(clock("23:59") == DemoClock.TimeOfDay(hour: 23, minute: 59))
    }

    /// Anything else is ignored, as other bad demo arguments are.
    @Test func ignoresAnythingElse() {
        let bad = [
            "24:00", "9:60", "9:4", "9:415", "941", "9.41", "9:41pm", "9:41 PM", " 9:41", "9:41 ",
            "+9:41", "-1:30", "9:41:00", ":41", "9:", "", "nine", "123:45", "٩:٤١",
        ]
        for value in bad {
            #expect(clock(value) == nil, "\(value)")
        }
        #expect(DemoArguments.clock(from: ["Vela", "--demo", "--demo-clock"]) == nil)
        #expect(DemoArguments.clock(from: ["Vela", "--demo"]) == nil)
    }

    /// `apply` steps over the time rather than reading it as an argument
    /// of its own.
    @Test func applySkipsTheTime() {
        let settings = AppModel.demo().settings
        DemoArguments.apply(["Vela", "--demo", "--demo-clock", "9:41", "--theme", "Nord"], to: settings)
        #expect(settings[.appearanceTheme] == "Nord")
    }

    /// A Recap's labels and spans count from the demo's time: with the
    /// clock at 9:41, its newest line is today's and in the last hour.
    /// Started and put back on the main actor with no `await` between, so
    /// no other test sees it.
    @Test func recapCountsFromTheDemosTime() throws {
        let time = try #require(DemoClock.TimeOfDay(hour: 9, minute: 41))
        DemoClock.start(at: time)
        defer { DemoClock.reset() }
        let app = AppModel.demo()
        let newest = try #require(app.selectedBuffer?.lines.last?.time)
        let format = RecapFormat()
        #expect(Calendar.current.component(.hour, from: format.now) == 9)
        #expect(Calendar.current.component(.minute, from: format.now) == 41)
        #expect(format.day(newest) == "Today")
        let start = try #require(RecapScope.Span.last(minutes: 60).start(now: format.now))
        #expect(start < newest && newest <= format.now)
    }
}
