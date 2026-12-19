// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaStore
@testable import VelaCore

/// Santa comes at most once an hour, however often Vela opens: the last
/// flight is kept in the device's defaults.
@MainActor
@Suite("Santa's flight log")
struct SantaFlightLogTests {
    /// A defaults suite of the test's own, and a clock it sets.
    final class Fixture {
        let name = "VelaTests.santa.\(UUID().uuidString)"
        lazy var defaults = UserDefaults(suiteName: name)!
        var now = Date(timeIntervalSinceReferenceDate: 800_000_000)

        @MainActor
        func log() -> SantaFlightLog { SantaFlightLog(defaults: defaults, now: { [unowned self] in self.now }) }

        deinit { UserDefaults.standard.removePersistentDomain(forName: name) }
    }

    @Test func theHourOutlastsTheLog() {
        let fixture = Fixture()
        #expect(fixture.log().mayFly())
        fixture.log().recordFlight()
        #expect(fixture.defaults.object(forKey: SantaFlightLog.key) as? Date == fixture.now)
        // A new log on the same defaults, as after Vela opens again.
        for (later, mayFly) in [(60.0, false), (3599, false), (3600, true), (7200, true)] {
            let now = fixture.now
            fixture.now = now.addingTimeInterval(later)
            #expect(fixture.log().mayFly() == mayFly, "after \(later) seconds")
            fixture.now = now
        }
    }

    @Test func itsKeptUnderOneKeyOfItsOwn() {
        #expect(SantaFlightLog.key == "Vela.santa.lastFlight")
        #expect(SantaFlightLog.rest == 3600)
    }

    @Test func santaNowAndLoopIgnoreTheHour() {
        let fixture = Fixture()
        let log = fixture.log()
        log.recordFlight()
        #expect(!log.mayFly())
        #expect(log.mayFly(ignoringRest: true))
    }

    @Test func aClockSetBackDoesntGroundHim() {
        let fixture = Fixture()
        fixture.log().recordFlight()
        fixture.now = fixture.now.addingTimeInterval(-600)
        #expect(fixture.log().mayFly())
    }

    @Test func withoutDefaultsTheHourIsKeptInMemoryOnly() {
        var now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let log = SantaFlightLog(defaults: nil, now: { now })
        log.recordFlight()
        #expect(log.lastFlight == now)
        now = now.addingTimeInterval(60)
        #expect(!log.mayFly())
        #expect(SantaFlightLog(defaults: nil, now: { now }).mayFly())
    }

    @Test func aNewAppModelRemembersTheFlight() {
        // Demo runs keep it in their own defaults, never the real ones.
        let real = UserDefaults.standard.object(forKey: SantaFlightLog.key) as? Date
        func app(_ folder: TemporaryFolder) -> AppModel {
            AppModel(
                settings: SettingsStore(fileURL: folder.url.appending(path: "settings.json"), watchForChanges: false),
                networkStore: NetworkConfigStore(fileURL: folder.url.appending(path: "networks.json")),
                database: nil,
                keychain: .inMemory(),
                notifier: SilentNotifier(),
                isDemo: true
            )
        }
        let first = app(TemporaryFolder())
        first.santaFlights.recordFlight()
        #expect(!app(TemporaryFolder()).santaFlights.mayFly())
        #expect(UserDefaults.standard.object(forKey: SantaFlightLog.key) as? Date == real)
    }
}
