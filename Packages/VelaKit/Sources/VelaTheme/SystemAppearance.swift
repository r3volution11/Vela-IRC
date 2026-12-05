// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
#if !os(macOS)
import Synchronization
#endif

/// Reads and observes the *system* light/dark setting.
///
/// On macOS this deliberately doesn't use `NSApp.effectiveAppearance`: the
/// app sets `NSApp.appearance` to match the active theme (so menus and
/// alerts follow it), which would feed back into theme selection. The global
/// `AppleInterfaceStyle` preference and its distributed notification reflect
/// the user's System Settings choice, including automatic switching.
///
/// iOS has no app-wide notification for this; only views see their trait
/// collection change. So the iOS app reports the system setting with
/// ``report(_:)`` as its scene's traits change, and `current` is the last
/// report (light until the first).
public enum SystemAppearance {
    #if os(macOS)
    public static var current: ThemeKind {
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        let style = CFPreferencesCopyAppValue("AppleInterfaceStyle" as CFString, kCFPreferencesAnyApplication)
        return (style as? String)?.caseInsensitiveCompare("Dark") == .orderedSame ? .dark : .light
    }

    private static var center: NotificationCenter { DistributedNotificationCenter.default() }
    private static let changed = Notification.Name("AppleInterfaceThemeChangedNotification")
    #else
    public static var current: ThemeKind { reported.withLock { $0 } }

    /// Records the system setting and tells observers when it changed.
    @MainActor
    public static func report(_ kind: ThemeKind) {
        let previous = reported.withLock { value in
            defer { value = kind }
            return value
        }
        guard previous != kind else { return }
        center.post(name: changed, object: nil)
    }

    private static let reported = Mutex<ThemeKind>(.light)
    private static var center: NotificationCenter { .default }
    private static let changed = Notification.Name("VelaSystemAppearanceChanged")
    #endif

    /// Calls `handler` on the main actor whenever the system appearance
    /// changes. Keep the returned token; observation stops when it's released.
    @MainActor
    public static func observe(_ handler: @escaping @MainActor (ThemeKind) -> Void) -> Observation {
        let token = center.addObserver(forName: changed, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                handler(current)
            }
        }
        return Observation(token: token)
    }

    /// Removes the notification observer when released.
    public final class Observation: @unchecked Sendable {
        private let token: NSObjectProtocol

        init(token: NSObjectProtocol) {
            self.token = token
        }

        deinit {
            SystemAppearance.center.removeObserver(token)
        }
    }
}
