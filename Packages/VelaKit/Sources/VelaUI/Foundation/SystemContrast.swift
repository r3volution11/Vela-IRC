// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import Combine
import Foundation

/// The system's Increase Contrast setting, for `appearance.increaseContrast`
/// `system`. Read from the system itself rather than a view's environment:
/// Vela sets its windows' appearance to match the theme, which would hide
/// the accessibility variant.
@MainActor
enum SystemContrast {
    /// Whether Increase Contrast is on.
    static var isIncreased: Bool {
        #if os(macOS)
        NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        #else
        UIAccessibility.isDarkerSystemColorsEnabled
        #endif
    }

    /// Posts when the setting may have changed.
    static var changes: NotificationCenter.Publisher {
        #if os(macOS)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification)
        #else
        NotificationCenter.default.publisher(for: UIAccessibility.darkerSystemColorsStatusDidChangeNotification)
        #endif
    }
}
