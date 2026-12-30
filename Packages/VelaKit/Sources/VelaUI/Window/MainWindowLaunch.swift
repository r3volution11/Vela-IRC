// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
import SwiftUI

/// The main window at every launch on the Mac.
///
/// SwiftUI presents it by itself (`defaultLaunchBehavior(.presented)`),
/// except when macOS starts Vela without bringing it to the front and has
/// saved window state for it: at login (Open at Login, or windows reopened
/// after a restart), and when another app opens Vela in the background
/// after it quit unexpectedly, or with "Close windows when quitting an
/// application" turned off. macOS then restores the saved state in place
/// of opening a window, the main window opts out of restoration
/// (`restorationBehavior(.disabled)`), and Vela ran with no window until its
/// Dock icon was clicked. So once launching is done, if the main window
/// hasn't appeared, Vela asks for it as a click on its Dock icon does, but
/// without asking to come forward: Vela stays where macOS started it,
/// behind the app you're using (#243).
@MainActor
enum MainWindowLaunch {
    /// Whether the main window has appeared since launch.
    private(set) static var hasAppeared = false
    private static var observer: NSObjectProtocol?

    /// How long after launching finishes SwiftUI gets to present the window
    /// itself.
    static let grace: Duration = .seconds(1)

    /// Called by the main window's content when it appears.
    static func windowAppeared() {
        hasAppeared = true
    }

    /// Opens the main window once launching is done, if it hasn't appeared.
    /// Not for runs that keep it closed on purpose: the scroll benchmark and
    /// snapshots.
    static func install(isSuppressed: Bool) {
        guard !isSuppressed, observer == nil else { return }
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                Task { @MainActor in
                    try? await Task.sleep(for: grace)
                    openIfNeeded(hasAppeared: hasAppeared) { openWindow(app: NSApp) }
                }
            }
        }
    }

    /// Asks for the window with `reopen` unless it has appeared. Returns
    /// whether it asked.
    @discardableResult
    static func openIfNeeded(hasAppeared: Bool, reopen: () -> Void) -> Bool {
        guard !hasAppeared else { return false }
        reopen()
        return true
    }

    /// Opens the main window as a click on Vela's Dock icon does, by the
    /// app delegate's (SwiftUI's) reopen and untitled-window steps, without
    /// the step that asks to bring Vela forward. It used to send Vela the
    /// "reopen" Apple event, and AppKit's handling of that asks to
    /// activate the app too. Returns whether the delegate opened one.
    @discardableResult
    static func openWindow(app: NSApplication?, delegate: NSApplicationDelegate? = nil) -> Bool {
        guard let app, let delegate = delegate ?? app.delegate else { return false }
        // As AppKit asks after a click: the main window isn't up.
        guard delegate.applicationShouldHandleReopen?(app, hasVisibleWindows: false) ?? true,
              delegate.applicationShouldOpenUntitledFile?(app) ?? true
        else { return false }
        return delegate.applicationOpenUntitledFile?(app) ?? false
    }
}
#endif
