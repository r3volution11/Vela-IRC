// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

extension View {
    /// A button that's there only for its keyboard shortcut (⌘1…⌘9, Esc to
    /// close, ⌘[ and ⌘]): not drawn, skipped by VoiceOver, on the Mac never
    /// a Tab stop, and on iPhone and iPad not among the elements UI tests
    /// find either.
    ///
    /// With keyboard navigation on, the Mac's Tab stops at every button,
    /// drawn or not, and an invisible one has no ring to show the focus
    /// went there. The nine ⌘1…⌘9 buttons in the middle of the main window
    /// took nine presses of Tab on the way from the sidebar into Set Up
    /// Vela's pages, with nothing on screen changing.
    ///
    /// On iPhone and iPad, VoiceOver already never reached these buttons,
    /// but XCUITest found them, 0 by 0 points: SwiftUI keeps a view hidden
    /// with `accessibilityHidden(true)` among the elements it gives UI
    /// automation (`automationElements`), marked hidden. The image
    /// viewer's Esc button was a second "Close" beside the one on the
    /// screen, and it stayed when a tap hid the buttons. With an empty
    /// representation there's nothing to list, and the shortcut works as
    /// before.
    func shortcutOnly() -> some View {
        self
            #if os(macOS)
            .focusable(false)
            #endif
            .frame(width: 0, height: 0)
            .opacity(0)
            #if os(iOS)
            .accessibilityRepresentation { EmptyView() }
            #endif
            .accessibilityHidden(true)
    }
}
