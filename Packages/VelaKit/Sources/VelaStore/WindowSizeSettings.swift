// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

// Vela 2.7's responsive layouts (WindowSize.swift): the switch they're
// built behind.

/// Fitting the layouts to the window, while it's built: off in every build
/// until it ships, so Vela lays out exactly as 2.6 does. `--window-sizes
/// on` turns it on for a run (demo mode, tests, screenshots), and
/// `--window-sizes off` keeps it off once it's on everywhere.
nonisolated public enum WindowSizeFeature {
    public static let isEnabled = false

    /// Whether this run fits its layouts to the window: ``isEnabled``,
    /// unless the launch arguments say otherwise.
    public static let isActive: Bool = isActive(arguments: ProcessInfo.processInfo.arguments)

    /// `--window-sizes on|off` in `arguments`, or ``isEnabled``.
    public static func isActive(arguments: [String]) -> Bool {
        guard let index = arguments.firstIndex(of: "--window-sizes"), arguments.indices.contains(index + 1) else { return isEnabled }
        switch arguments[index + 1] {
        case "on": return true
        case "off": return false
        default: return isEnabled
        }
    }
}
