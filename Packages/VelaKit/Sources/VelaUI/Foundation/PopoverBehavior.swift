// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
import SwiftUI

extension View {
    /// On a popover's content: keeps the popover open while you're in
    /// another app, for one you type in. SwiftUI's popovers are
    /// `.transient`, which AppKit closes as the app loses the front, and
    /// what you typed goes with them. `.semitransient` closes for a click
    /// in the window it points at, and for Esc.
    func staysOpenInOtherApps() -> some View {
        background(PopoverFinder())
    }
}

/// Finds the `NSPopover` it's shown in, which SwiftUI doesn't offer: the one
/// whose content is in the same window, when AppKit says it's showing.
private struct PopoverFinder: NSViewRepresentable {
    func makeNSView(context: Context) -> Finder { Finder() }
    func updateNSView(_ view: Finder, context: Context) {}

    final class Finder: NSView {
        init() {
            super.init(frame: .zero)
            for name in [NSPopover.willShowNotification, NSPopover.didShowNotification] {
                NotificationCenter.default.addObserver(self, selector: #selector(popoverShows), name: name, object: nil)
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        @objc private func popoverShows(_ notification: Notification) {
            guard let popover = notification.object as? NSPopover, let window,
                  popover.contentViewController?.viewIfLoaded?.window === window else { return }
            popover.behavior = .semitransient
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
#endif
