// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// What text calls the device Vela runs on, and its system, so the same
/// sentence reads right on each: "saved on this Mac" on the Mac, "saved on
/// this iPhone" on an iPhone.
nonisolated public enum DeviceWords {
    /// "Mac", "iPhone" or "iPad".
    public static let device: String = {
        #if os(macOS)
        "Mac"
        #else
        isPad ? "iPad" : "iPhone"
        #endif
    }()

    /// "macOS", "iOS" or "iPadOS".
    public static let system: String = {
        #if os(macOS)
        "macOS"
        #else
        isPad ? "iPadOS" : "iOS"
        #endif
    }()

    /// The app where the system's settings are: "System Settings" on the
    /// Mac, "Settings" on iPhone and iPad.
    public static let settingsApp: String = {
        #if os(macOS)
        "System Settings"
        #else
        "Settings"
        #endif
    }()

    /// How you open something's menu: "right-click" on the Mac, "touch and
    /// hold" on iPhone and iPad (as in "right-click a message").
    public static let openMenu: String = {
        #if os(macOS)
        "right-click"
        #else
        "touch and hold"
        #endif
    }()

    /// The same, starting a sentence.
    public static var openMenuCapitalized: String {
        openMenu.prefix(1).uppercased() + openMenu.dropFirst()
    }

    /// A thing's menu, as text names it: "right-click menu" on the Mac, and
    /// on iPhone and iPad "menu", which a touch and hold opens.
    public static let contextMenu: String = {
        #if os(macOS)
        "right-click menu"
        #else
        "menu"
        #endif
    }()

    /// Where the system's typing switches are: "System Settings →
    /// Keyboard → Text Input" on the Mac, "Settings → General → Keyboard"
    /// on iPhone and iPad.
    public static let keyboardSettings: String = {
        #if os(macOS)
        "System Settings → Keyboard → Text Input"
        #else
        "Settings → General → Keyboard"
        #endif
    }()

    /// "click" on the Mac, "tap" on iPhone and iPad.
    public static let click: String = {
        #if os(macOS)
        "click"
        #else
        "tap"
        #endif
    }()

    #if !os(macOS)
    /// An iPad, by its model identifier (the Simulator says which device it
    /// stands in for). Readable from any thread, unlike `UIDevice`.
    private static var isPad: Bool {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
            return simulated.hasPrefix("iPad")
        }
        var size = 0
        sysctlbyname("hw.machine", nil, &size, nil, 0)
        var machine = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.machine", &machine, &size, nil, 0)
        return String(cString: machine).hasPrefix("iPad")
    }
    #endif
}
