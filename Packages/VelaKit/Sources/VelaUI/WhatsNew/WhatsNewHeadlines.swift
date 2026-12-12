// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreGraphics
import Foundation

/// One of a release's biggest changes, at the top of What's New: a short
/// clip that loops, muted, with a title and a line under it.
nonisolated struct WhatsNewHeadline: Identifiable, Hashable, Sendable {
    /// "find-your-people".
    let id: String
    /// In Capital Case: "Find Your People".
    let title: String
    /// One sentence under the title, in sentence case.
    let line: String
    /// The clip's name: `<clip>.mp4` and its poster, `<clip>.webp`, linked
    /// from website/public/videos into VelaUI's resources.
    let clip: String
    /// The clip's size in pixels, for its shape before it's loaded.
    let pixelSize: CGSize

    /// Width divided by height.
    var aspectRatio: CGFloat {
        pixelSize.width / max(1, pixelSize.height)
    }

    /// The video, or nil when it isn't in the bundle.
    var clipURL: URL? { Bundle.module.url(forResource: clip, withExtension: "mp4") }

    /// The poster, a frame of the clip chosen for the website.
    var posterURL: URL? { Bundle.module.url(forResource: clip, withExtension: "webp") }

    /// What VoiceOver reads for the headline, as one element.
    var accessibilityLabel: String { "\(title). \(line)" }
}

/// The headlines each release has, by version. Most releases have none,
/// and their What's New is the notes alone.
///
/// To add a release's: record its clips with website/scripts/videos.sh
/// (iPhone and iPad) or videos-mac.sh, link each clip and poster into
/// `Resources/WhatsNew/` with a `.copy` for each in Package.swift, and
/// add the headlines here under the bare version (`AppVersion.number`). A
/// few clips, about 2 MB in all: they're in every copy of Vela.
nonisolated enum WhatsNewHeadlines {
    static let byVersion: [String: [WhatsNewHeadline]] = [
        "2.0": [
            WhatsNewHeadline(
                id: "iphone-and-ipad",
                title: "Vela on iPhone and iPad",
                line: "The same Vela, made for touch: swipe right for your channels, and left for the people in them.",
                clip: "iphone-navigation",
                pixelSize: CGSize(width: 600, height: 1304)
            ),
            WhatsNewHeadline(
                id: "find-your-people",
                title: "Find Your People",
                line: "Discover finds channels about what you're into, on your networks and across IRC.",
                clip: "mac-discover",
                pixelSize: CGSize(width: 1280, height: 800)
            ),
            WhatsNewHeadline(
                id: "day-and-night",
                title: "Themes for Day and Night",
                line: "Vela Night is the new default, and Vela can change to a day theme with Light Mode or at sunrise.",
                clip: "mac-themes",
                pixelSize: CGSize(width: 1280, height: 800)
            ),
            WhatsNewHeadline(
                id: "command-palette",
                title: "Every Command, Explained",
                line: "Each command in the palette says what it does, and every switch and choice in Settings is there too.",
                clip: "mac-command-palette",
                pixelSize: CGSize(width: 1280, height: 800)
            ),
        ],
    ]

    /// `version`'s headlines: "2.0" and "2.0.0" are the same version.
    static func headlines(for version: String) -> [WhatsNewHeadline] {
        let wanted = normalized(version)
        return byVersion.first { normalized($0.key) == wanted }?.value ?? []
    }

    /// "2.0.0" → "2", "2.0.1" → "2.0.1": trailing zero parts dropped.
    static func normalized(_ version: String) -> String {
        var parts = version.split(separator: ".").map(String.init)
        while parts.count > 1, parts.last.flatMap(Int.init) == 0 {
            parts.removeLast()
        }
        return parts.joined(separator: ".")
    }
}

/// How the headline area looks, while the maintainer chooses:
/// `--whats-new-headlines a|b|c`. Each sets the area apart from the notes
/// in the theme's own colors, in its own way. Until one is chosen, What's
/// New uses ``panel``.
nonisolated enum WhatsNewHeadlineLook: String, CaseIterable, Sendable {
    /// A rounded panel a step deeper than the window, with an outline; the
    /// headlines one under the other in it.
    case panel = "a"
    /// A band from edge to edge, tinted with the accent and ruled above
    /// and below; each clip beside its text where there's room.
    case band = "b"
    /// Each headline its own card, raised above the window by a shadow.
    case cards = "c"

    static let argument = "--whats-new-headlines"

    static func from(arguments: [String]) -> WhatsNewHeadlineLook {
        guard let index = arguments.firstIndex(of: argument), arguments.indices.contains(index + 1) else { return .panel }
        let value = arguments[index + 1].lowercased()
        return WhatsNewHeadlineLook(rawValue: value)
            ?? allCases.first { "\($0)" == value }
            ?? .panel
    }

    static let current = from(arguments: ProcessInfo.processInfo.arguments)
}

/// A still shown in place of each clip in demo mode, for screenshots:
/// `--whats-new-frame poster` (the poster) or `--whats-new-frame 4.5` (the
/// frame that far into the clip). No player is made.
nonisolated enum WhatsNewHeadlineStill: Equatable, Sendable {
    case poster
    case time(Double)

    static let argument = "--whats-new-frame"

    static func from(arguments: [String]) -> WhatsNewHeadlineStill? {
        guard arguments.contains("--demo"), let index = arguments.firstIndex(of: argument),
              arguments.indices.contains(index + 1)
        else { return nil }
        let value = arguments[index + 1]
        if value == "poster" { return .poster }
        guard let seconds = Double(value), seconds >= 0 else { return nil }
        return .time(seconds)
    }

    static let current = from(arguments: ProcessInfo.processInfo.arguments)
}

/// When a headline's clip plays.
nonisolated enum WhatsNewHeadlinePlayback {
    /// Only while it's on screen and not standing in for a still. Then as
    /// the user chose with Play or Pause; otherwise by itself, unless
    /// Reduce Motion is on.
    static func shouldPlay(isVisible: Bool, isStill: Bool, userChoice: Bool?, reduceMotion: Bool) -> Bool {
        guard isVisible, !isStill else { return false }
        if let userChoice { return userChoice }
        return !reduceMotion
    }

    /// Whether the clip shows the Play button, centered on it: paused by
    /// the user, or never started because of Reduce Motion.
    static func showsPlayButton(isPlaying: Bool, userChoice: Bool?, reduceMotion: Bool) -> Bool {
        guard !isPlaying else { return false }
        return userChoice == false || (userChoice == nil && reduceMotion)
    }
}
