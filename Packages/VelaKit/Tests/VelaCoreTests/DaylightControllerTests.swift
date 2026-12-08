// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaFoundation
import VelaStore

/// Day or night for switching themes, from the settings and a place kept
/// on the device.
@MainActor
@Suite("Day and night")
struct DaylightControllerTests {
    private func settings() throws -> SettingsStore {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaDaylight-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false)
    }

    private func defaults() -> (UserDefaults, String) {
        let name = "VelaDaylightTests-\(UUID().uuidString)"
        return (UserDefaults(suiteName: name)!, name)
    }

    /// Today at `hour`:`minute` on this device's clock.
    private func today(_ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now)!
    }

    @Test func oneThemeAndTheSystemAreAlwaysDay() throws {
        let settings = try settings()
        let (defaults, name) = defaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let night = today(23)
        let controller = DaylightController(settings: settings, defaults: defaults, now: { night })
        #expect(controller.isDaytime)
        #expect(controller.schedule == nil)
        settings[.appearanceSwitching] = .system
        controller.update()
        #expect(controller.isDaytime)
        #expect(controller.nextChange == nil)
    }

    @Test func setTimes() throws {
        let settings = try settings()
        let (defaults, name) = defaults()
        defer { defaults.removePersistentDomain(forName: name) }
        settings[.appearanceSwitching] = .times
        settings[.appearanceDayStarts] = "08:00"
        settings[.appearanceNightStarts] = "20:30"
        var now = today(12)
        let controller = DaylightController(settings: settings, defaults: defaults, now: { now })
        #expect(controller.isDaytime)
        #expect(controller.nextChange == today(20, 30))
        now = today(21)
        controller.update()
        #expect(!controller.isDaytime)
        // A time it can't read falls back to 19:00, so 21:00 is still night.
        settings[.appearanceNightStarts] = "not a time"
        controller.update()
        #expect(!controller.isDaytime)
    }

    @Test func startingReadsTheSettingsAgain() throws {
        let settings = try settings()
        let (defaults, name) = defaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let night = today(23)
        let controller = DaylightController(settings: settings, defaults: defaults, now: { night })
        #expect(controller.isDaytime)
        // Changed before start(), as demo arguments or a sync can.
        settings[.appearanceSwitching] = .times
        controller.start()
        defer { controller.stop() }
        #expect(!controller.isDaytime)
        #expect(controller.nextChange != nil)
    }

    @Test func thePlaceStaysOnTheDevice() throws {
        let settings = try settings()
        let (defaults, name) = defaults()
        defer { defaults.removePersistentDomain(forName: name) }
        settings[.appearanceSwitching] = .sun
        let controller = DaylightController(settings: settings, defaults: defaults)
        #expect(controller.place.source == .timeZone)
        #expect(controller.resolvedPlace.name == DaylightController.timeZonePlace(.current).name)

        let reykjavik = NamedPlace(name: "Reykjavík", coordinate: GeoCoordinate(latitude: 64.15, longitude: -21.94))
        controller.use(reykjavik)
        #expect(controller.resolvedPlace == reykjavik)
        #expect(settings.value(forKey: "appearance.place") == nil)
        #expect(!settings.fileText().contains("64.15"), "never in settings.json, so never in iCloud")

        // A new launch reads it back.
        let again = DaylightController(settings: settings, defaults: defaults)
        #expect(again.place.source == .chosen)
        #expect(again.resolvedPlace == reykjavik)

        again.useTimeZone()
        #expect(again.place.source == .timeZone)
        #expect(again.place.chosen == reykjavik, "kept for next time")
    }

    @Test func offsetsStayWithinThreeHours() {
        #expect(DaylightController.clampedOffset(500) == 180)
        #expect(DaylightController.clampedOffset(-500) == -180)
        #expect(DaylightController.clampedOffset(45) == 45)
    }
}
