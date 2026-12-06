// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import OSLog
import UIKit
#endif
import Foundation
import VelaStore

/// The app icon choices (`appearance.appIcon`), named and pictured the same
/// everywhere: the Mac's Dock icon (`DockIcon`), iPhone and iPad's Home
/// Screen icon (`HomeScreenIcon`), and the command palette.
enum AppIconInfo {
    /// "Vela", "Midnight", …
    static func title(_ icon: AppIcon) -> String {
        SettingsMetadata.enumLabel(icon.rawValue)
    }

    /// A short description for the pickers and VoiceOver, without a period.
    static func summary(_ icon: AppIcon) -> String {
        switch icon {
        case .vela: "The standard icon: navy, with a cyan V"
        case .midnight: "Near-black, with a pale ice V"
        case .graphite: "Charcoal, with a silver V"
        case .sunrise: "Deep plum, with a peach-to-coral V and a warm star"
        case .paper: "White, with a deep blue V and star"
        case .vivid: "Bright blue, with a white V"
        }
    }

    /// The bundled render of `icon` (design/app-icon/build.sh), for a
    /// picker's thumbnail. Every choice has one, `.vela` included.
    static func resourceURL(for icon: AppIcon, in bundle: Bundle = .module) -> URL? {
        bundle.url(forResource: icon.rawValue, withExtension: "png", subdirectory: "AppIcons")
    }
}

#if os(iOS)
/// The Home Screen icon on iPhone and iPad: `appearance.appIcon`, as one of
/// the app's alternate icons (`Vela-iOS/AlternateIcons`, made by
/// design/app-icon/build.sh with the Dock's colourways). Unlike the Mac's
/// Dock icon, it stays when Vela isn't running, and it's the icon in
/// Spotlight and Settings too. iOS confirms each change with an alert.
@MainActor
enum HomeScreenIcon {
    /// The alternate icon's name in the app, or nil for the standard icon.
    nonisolated static func alternateName(for icon: AppIcon) -> String? {
        guard icon != .vela else { return nil }
        return "AppIcon" + icon.rawValue.prefix(1).uppercased() + icon.rawValue.dropFirst()
    }

    private static let log = Logger(subsystem: "io.github.r3volution11.Vela", category: "AppIcon")

    /// Puts `icon` on the Home Screen, unless it's there already. Only
    /// while the app is active: iOS cancels a change asked for as Vela
    /// launches.
    static func apply(_ icon: AppIcon) {
        let application = UIApplication.shared
        let name = alternateName(for: icon)
        guard application.supportsAlternateIcons, application.alternateIconName != name else { return }
        application.setAlternateIconName(name) { error in
            if let error {
                log.error("Couldn't change the app icon to \(name ?? "primary", privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
#endif
