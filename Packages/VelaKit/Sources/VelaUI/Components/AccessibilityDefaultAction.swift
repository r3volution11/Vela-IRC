// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// What VoiceOver's activate (a double-tap, or VO-Space) does for a view
/// that reacts to a tap but isn't a button: the same as the tap. A tap
/// gesture on its own isn't something VoiceOver can perform, least of all
/// on an element made of several views. With no action, nothing is added,
/// so VoiceOver doesn't offer a press that does nothing.
struct AccessibilityDefaultAction: ViewModifier {
    let action: (() -> Void)?

    init(_ action: (() -> Void)?) {
        self.action = action
    }

    func body(content: Content) -> some View {
        if let action {
            content.accessibilityAction(.default, action)
        } else {
            content
        }
    }
}
