// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Which edition of Vela this is: the Mac's direct download, or one from
/// the App Store.
///
/// - **Direct** (`Vela.dmg` from velairc.app): updates itself with Sparkle,
///   has the Beta channel, and installs the Alfred workflow it carries.
/// - **App Store**: iPhone, iPad and the Mac App Store edition (the
///   Vela-AppStore target). The App Store updates it, so there's no
///   Settings → Updates, Check for Updates… or Beta channel; the Alfred
///   workflow is a download; and the Community Terms come first, once per
///   device (`CommunityTerms` in VelaCore).
///
/// The app targets say which with Info.plist's `VelaEdition` key
/// (Vela-AppStore/Info.plist has `appStore`). Compile flags in an app
/// target don't reach this package, so code asks ``current`` at runtime.
/// iPhone and iPad are always the App Store's; a Mac build without the key
/// is the direct download, as every build before 2.0 was.
nonisolated public enum AppEdition: String, CaseIterable, Sendable {
    case direct
    case appStore

    /// Info.plist's key.
    public static let infoPlistKey = "VelaEdition"

    /// The launch argument that picks an edition in a demo run, for
    /// screenshots and UI work on the Mac: `--edition app-store` or
    /// `--edition direct`. Real runs ignore it.
    public static let demoArgument = "--edition"

    /// This app's edition, read once: Info.plist's ``infoPlistKey``, or
    /// ``demoArgument`` in a demo run.
    public static let current = resolve(
        infoValue: Bundle.main.object(forInfoDictionaryKey: infoPlistKey),
        arguments: ProcessInfo.processInfo.arguments
    )

    /// Whether this edition updates itself (Sparkle, Settings → Updates,
    /// the Beta channel), rather than through the App Store.
    public var updatesItself: Bool { self == .direct }

    /// The edition an Info.plist value names. On iPhone and iPad, always
    /// ``appStore``. On the Mac, ``appStore`` for "appStore" (in any case,
    /// with or without a hyphen or space), and ``direct`` for anything else,
    /// a missing key included.
    public static func parse(_ value: Any?, isMac: Bool = Self.isMac) -> AppEdition {
        guard isMac else { return .appStore }
        guard let text = value as? String else { return .direct }
        return named(text) ?? .direct
    }

    /// The edition in `arguments` after ``demoArgument``, in a demo run
    /// (`--demo`) on the Mac; nil otherwise. iPhone and iPad are always the
    /// App Store's.
    public static func demoOverride(in arguments: [String], isMac: Bool = Self.isMac) -> AppEdition? {
        guard isMac, arguments.contains("--demo"),
              let index = arguments.firstIndex(of: demoArgument),
              arguments.indices.contains(index + 1)
        else { return nil }
        return named(arguments[index + 1])
    }

    /// Info.plist's value, unless a demo run picks another edition.
    public static func resolve(infoValue: Any?, arguments: [String], isMac: Bool = Self.isMac) -> AppEdition {
        demoOverride(in: arguments, isMac: isMac) ?? parse(infoValue, isMac: isMac)
    }

    /// "appStore", "app-store", "App Store" or "direct", in any case.
    static func named(_ text: String) -> AppEdition? {
        let folded = text.lowercased().filter { $0.isLetter }
        return allCases.first { $0.rawValue.lowercased() == folded }
    }

    public static let isMac: Bool = {
        #if os(macOS)
        true
        #else
        false
        #endif
    }()
}
