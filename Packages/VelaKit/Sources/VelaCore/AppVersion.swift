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
/// ``number``; it opens for each new beta, and for the release after its
/// betas, by the whole version (``isNewer(than:)``).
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

    /// Reads what ``display`` wrote: "1.6.1 Beta 2", or "1.6.1".
    public init(display: String) {
        let parts = display.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1)
        self.init(number: parts.first.map(String.init) ?? display, label: parts.count > 1 ? String(parts[1]) : nil)
    }

    /// Whether this version came out after `other`: a higher number
    /// (1.10.0 after 1.9.2), or the same number further along. A version's
    /// betas come before it, in order: 1.6.1 Beta 1, 1.6.1 Beta 2, 1.6.1.
    /// Builds aren't compared.
    public func isNewer(than other: AppVersion) -> Bool {
        switch number.compare(other.number, options: .numeric) {
        case .orderedDescending: return true
        case .orderedAscending: return false
        case .orderedSame: break
        }
        switch (label, other.label) {
        // The release after its betas.
        case (nil, .some): return true
        case (nil, nil), (.some, nil): return false
        case let (.some(mine), .some(theirs)): return mine.compare(theirs, options: .numeric) == .orderedDescending
        }
    }

    /// Empty or blank is no label, and so is a build setting that was never
    /// filled in (`$(VELA_VERSION_LABEL)` left as written).
    private static func cleanLabel(_ label: String?) -> String? {
        guard let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty, !trimmed.contains("$(")
        else { return nil }
        return trimmed
    }
}
