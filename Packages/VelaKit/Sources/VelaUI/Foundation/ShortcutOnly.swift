// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

extension View {
    /// A button that's there only for its keyboard shortcut (⌘1…⌘9, Esc to
    /// close, ⌘[ and ⌘]): not drawn, skipped by VoiceOver, and on the Mac
    /// never a Tab stop.
    ///
    /// With keyboard navigation on, the Mac's Tab stops at every button,
    /// drawn or not, and an invisible one has no ring to show the focus
    /// went there. The nine ⌘1…⌘9 buttons in the middle of the main window
    /// took nine presses of Tab on the way from the sidebar into Set Up
    /// Vela's pages, with nothing on screen changing. (iPhone and iPad are
    /// left as they were.)
    func shortcutOnly() -> some View {
        self
            #if os(macOS)
            .focusable(false)
            #endif
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
    }
}
