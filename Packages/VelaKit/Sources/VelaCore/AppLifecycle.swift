// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#endif
import Foundation

/// An app-level event VelaCore reacts to.
public enum AppLifecycleEvent: Sendable, Equatable {
    /// The Mac is going to sleep, or the iOS app is leaving the foreground.
    case suspending
    /// The Mac woke up, or the iOS app is back in the foreground.
    case resuming
    /// Vela became the active app.
    case becameActive
    /// Vela stopped being the active app.
    case resignedActive
}

/// Sleep, wake and activation, on either platform.
///
/// - **macOS** reads them from AppKit: `NSWorkspace` for sleep and wake,
///   `NSApplication` for activation.
/// - **iOS** has no app-wide equivalent that works in every process (tests
///   have no `UIApplication`), so the app reports its scene phase with
///   ``report(_:)``. Until the first report, Vela counts as inactive.
@MainActor
public enum AppLifecycle {
    /// Whether Vela is the active app.
    public static var isActive: Bool {
        #if os(macOS)
        (NSApp as NSApplication?)?.isActive == true
        #else
        reportedActive
        #endif
    }

    /// Calls `handler` on the main actor for every event. Keep the returned
    /// token; observation stops when it's released.
    public static func observe(_ handler: @escaping @MainActor (AppLifecycleEvent) -> Void) -> Observation {
        var tokens: [(NotificationCenter, NSObjectProtocol)] = []
        func on(_ center: NotificationCenter, _ name: Notification.Name, _ event: @escaping @Sendable (Notification) -> AppLifecycleEvent?) {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { note in
                guard let event = event(note) else { return }
                MainActor.assumeIsolated { handler(event) }
            }
            tokens.append((center, token))
        }
        #if os(macOS)
        let workspace = NSWorkspace.shared.notificationCenter
        on(workspace, NSWorkspace.willSleepNotification) { _ in .suspending }
        on(workspace, NSWorkspace.didWakeNotification) { _ in .resuming }
        on(.default, NSApplication.didBecomeActiveNotification) { _ in .becameActive }
        on(.default, NSApplication.didResignActiveNotification) { _ in .resignedActive }
        #else
        on(.default, reportedNotification) { $0.userInfo?[eventKey] as? AppLifecycleEvent }
        #endif
        return Observation(tokens: tokens)
    }

    #if !os(macOS)
    /// Reports an event from the iOS app's scene phase: `.becameActive`
    /// and `.resignedActive` as it gains and loses the foreground,
    /// `.suspending` and `.resuming` as it goes to the background and back.
    public static func report(_ event: AppLifecycleEvent) {
        switch event {
        case .becameActive: reportedActive = true
        case .resignedActive, .suspending: reportedActive = false
        case .resuming: break
        }
        NotificationCenter.default.post(name: reportedNotification, object: nil, userInfo: [eventKey: event])
    }

    private static var reportedActive = false
    nonisolated private static let reportedNotification = Notification.Name("VelaAppLifecycleEvent")
    nonisolated private static let eventKey = "event"
    #endif

    /// Removes the observers when released.
    nonisolated public final class Observation: @unchecked Sendable {
        private let tokens: [(NotificationCenter, NSObjectProtocol)]

        init(tokens: [(NotificationCenter, NSObjectProtocol)]) {
            self.tokens = tokens
        }

        deinit {
            for (center, token) in tokens { center.removeObserver(token) }
        }
    }
}
