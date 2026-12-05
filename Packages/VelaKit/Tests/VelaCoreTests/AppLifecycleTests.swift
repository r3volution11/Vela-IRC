// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#endif
import Foundation
import Testing
@testable import VelaCore
import VelaTestKit

/// On iOS the app reports its scene phase to `AppLifecycle`; on macOS
/// AppKit's notifications drive it.
///
/// The macOS test posts activation only: a fake "will sleep" would
/// disconnect the sessions of other tests running at the same time.
@MainActor
@Suite("AppLifecycle", .serialized)
struct AppLifecycleTests {
    #if os(macOS)
    @Test("Activation arrives as events")
    func macActivation() async throws {
        let events = Recorder()
        let observation = AppLifecycle.observe { events.items.append($0) }
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: nil)
        try await waitUntil { events.items.count == 2 }
        #expect(events.items == [.becameActive, .resignedActive])
        withExtendedLifetime(observation) {}
    }
    #else
    @Test("Reported scene phases arrive as events and set isActive")
    func reportedEvents() async throws {
        let events = Recorder()
        let observation = AppLifecycle.observe { events.items.append($0) }
        AppLifecycle.report(.becameActive)
        #expect(AppLifecycle.isActive)
        AppLifecycle.report(.suspending)
        #expect(!AppLifecycle.isActive)
        AppLifecycle.report(.resuming)
        try await waitUntil { events.items.count == 3 }
        #expect(events.items == [.becameActive, .suspending, .resuming])
        withExtendedLifetime(observation) {}
    }
    #endif

    @Test("Releasing the token stops the events")
    func releaseStops() async throws {
        let events = Recorder()
        var observation: AppLifecycle.Observation? = AppLifecycle.observe { events.items.append($0) }
        observation = nil
        #if os(macOS)
        NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: nil)
        #else
        AppLifecycle.report(.resignedActive)
        #endif
        // Observers run on the main queue: give one 200 ms of running time.
        #expect(!(await RunningDeadline.wait(timeout: .milliseconds(200)) { !events.items.isEmpty }))
        _ = observation
    }

    /// Collects the events an observer gets.
    final class Recorder {
        var items: [AppLifecycleEvent] = []
    }
}
