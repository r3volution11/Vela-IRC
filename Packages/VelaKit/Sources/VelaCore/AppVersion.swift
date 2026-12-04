// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// The app's version as people see it: "1.6.1", or "1.6.1 Beta 2" for a
/// beta.
///
/// The number is `CFBundleShortVersionString` (`MARKETING_VERSION`), the
/// same for a version's betas and its final release. A beta's label,
/// such as "Beta 2", is `VelaVersionLabel` in Info.plist, set from the
/// `VELA_VERSION_LABEL` build setting (scripts/release.sh passes it; it's
/// empty otherwise). Sparkle compares build numbers, which keep rising
/// across betas and releases.
///
/// Read everywhere the version shows: the About window, Settings, What's
/// New's title and the CTCP VERSION reply. What's New finds its changelog
/// section, and one-time migrations record what ran, by the bare
/// ``number``.
nonisolated public struct AppVersion: Equatable, Sendable {
    /// Info.plist's key for the label.
    public static let labelKey = "VelaVersionLabel"

    /// "1.6.1".
    public var number: String
    /// "Beta 2", or nil for a stable version.
    public var label: String?
    /// The build number (`CFBundleVersion`), such as "7".
    public var build: String?

    public init(number: String, label: String? = nil, build: String? = nil) {
        self.number = number
        self.label = Self.cleanLabel(label)
        self.build = build
    }

    /// Reads an Info.plist dictionary.
    public init(infoDictionary: [String: Any]) {
        self.init(
            number: infoDictionary["CFBundleShortVersionString"] as? String ?? "0.1",
            label: infoDictionary[Self.labelKey] as? String,
            build: infoDictionary["CFBundleVersion"] as? String
        )
    }

    /// This app's version, read once.
    public static let current = AppVersion(infoDictionary: Bundle.main.infoDictionary ?? [:])

    /// "1.6.1 Beta 2", or "1.6.1" with no label: what people see.
    public var display: String {
        label.map { "\(number) \($0)" } ?? number
    }

    /// A beta (or any labeled build), not a stable release.
    public var isPrerelease: Bool { label != nil }

    /// Empty or blank is no label, and so is a build setting that was never
    /// filled in (`$(VELA_VERSION_LABEL)` left as written).
    private static func cleanLabel(_ label: String?) -> String? {
        guard let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty, !trimmed.contains("$(")
        else { return nil }
        return trimmed
    }
}
