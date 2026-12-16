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
/// hasn't appeared, Vela asks for it the way a click on its Dock icon does
/// (the "reopen" Apple event), which doesn't bring it forward.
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
                    openIfNeeded(hasAppeared: hasAppeared, reopen: sendReopen)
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

    /// Sends Vela the "reopen" Apple event, as the Dock does when its icon
    /// is clicked: SwiftUI opens the main window, and Vela stays where it is
    /// (in the background, if it was).
    private static func sendReopen() {
        let target = NSAppleEventDescriptor(processIdentifier: ProcessInfo.processInfo.processIdentifier)
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass),
            eventID: AEEventID(kAEReopenApplication),
            targetDescriptor: target,
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        _ = try? event.sendEvent(options: [.noReply], timeout: 5)
    }
}
#endif
