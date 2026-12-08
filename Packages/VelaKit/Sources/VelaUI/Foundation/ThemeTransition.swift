// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import QuartzCore

/// Fades a theme change in over a moment, for the changes that happen on
/// their own: day turning to night, the system's appearance, Increase
/// Contrast. A cross-fade of each window's layer, so it costs one composite
/// rather than drawing every row twice. With Reduce Motion on, the new
/// theme shows at once.
@MainActor
enum ThemeTransition {
    static let duration: TimeInterval = 0.35

    static func fade(_ apply: () -> Void) {
        guard !reducesMotion else {
            apply()
            return
        }
        #if os(macOS)
        for window in NSApp.windows where window.isVisible {
            guard let layer = window.contentView?.layer else { continue }
            let transition = CATransition()
            transition.type = .fade
            transition.duration = duration
            transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(transition, forKey: "velaThemeFade")
        }
        apply()
        #else
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .filter { !$0.isHidden }
        for window in windows {
            let transition = CATransition()
            transition.type = .fade
            transition.duration = duration
            transition.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            window.layer.add(transition, forKey: "velaThemeFade")
        }
        apply()
        #endif
    }

    private static var reducesMotion: Bool {
        #if os(macOS)
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        #else
        UIAccessibility.isReduceMotionEnabled
        #endif
    }
}
