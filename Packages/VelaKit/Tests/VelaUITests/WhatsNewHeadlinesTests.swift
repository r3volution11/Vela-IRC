// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import AVFoundation
import SwiftUI
import Testing
import VelaTestKit
import VelaTheme
@testable import VelaUI

@Suite("What's New: headlines")
struct WhatsNewHeadlinesTests {
    // MARK: Which versions have them

    /// Only the current release's: 2.0's went with 2.5, 2.5's with 2.6,
    /// and 2.6's with 2.7, as What's New shows the running version's alone.
    @Test func onlyTwoPointSevenHasHeadlines() {
        #expect(Array(WhatsNewHeadlines.byVersion.keys) == ["2.7"])
        #expect(WhatsNewHeadlines.headlines(for: "2.7").map(\.id) == ["window-sizes", "nick-width"])
        #expect(WhatsNewHeadlines.headlines(for: "2.7.0").map(\.id) == WhatsNewHeadlines.headlines(for: "2.7").map(\.id))
        for version in ["2.0", "2.0.0", "2.0.1", "2.1", "2.5", "2.5.0", "2.5.1", "2.6", "2.6.0", "2.6.1", "2.7.1", "2.8", "1.6.1", "1.0.0", "0.1", ""] {
            #expect(WhatsNewHeadlines.headlines(for: version).isEmpty, "\(version)")
        }
        #expect(WhatsNewHeadlines.normalized("2.0.0") == "2")
        #expect(WhatsNewHeadlines.normalized("2.0.1") == "2.0.1")
        #expect(WhatsNewHeadlines.normalized("10.0") == "10")
    }

    /// A version without headlines is the notes alone, as before.
    @Test func windowContentCarriesThemByVersion() {
        let notes = "# What's New in Vela\n\n## 2.7 - Unreleased\n\n- Layouts.\n\n## 2.6 - 2026-12-24\n\n- Custom.\n\n## 1.6.1 - 2026-12-04\n\n- Fixed.\n"
        #expect(WhatsNewContent.make(version: "2.7", notes: notes).headlines.map(\.clip)
            == ["mac-window-sizes", "mac-nick-width"])
        #expect(WhatsNewContent.make(version: "2.6", notes: notes).headlines.isEmpty)
        #expect(WhatsNewContent.make(version: "1.6.1", notes: notes).headlines.isEmpty)
        #expect(WhatsNewContent.make(version: "2.7", notes: nil).headlines.count == 2)
    }

    // MARK: The clips

    @Test func everyClipAndPosterIsBundled() async throws {
        var bytesByVersion: [String: Int] = [:]
        for (version, headline) in WhatsNewHeadlines.byVersion.flatMap({ version, headlines in headlines.map { (version, $0) } }) {
            let clip = try #require(headline.clipURL, "\(headline.clip).mp4 isn't in VelaUI's bundle")
            let poster = try #require(headline.posterURL, "\(headline.clip).webp isn't in VelaUI's bundle")
            for url in [clip, poster] {
                let values = try url.resourceValues(forKeys: [.fileSizeKey, .isSymbolicLinkKey])
                #expect(values.isSymbolicLink != true, "\(url.lastPathComponent) is a link in the bundle, not the file")
                bytesByVersion[version, default: 0] += try #require(values.fileSize)
            }
            // The size the data says is the clip's own, so its frame has
            // the clip's shape before it loads.
            let track = try #require(try await AVURLAsset(url: clip).loadTracks(withMediaType: .video).first)
            let size = try await track.load(.naturalSize)
            #expect(size == headline.pixelSize, "\(headline.clip): \(size)")
            #expect(try await AVURLAsset(url: clip).loadTracks(withMediaType: .audio).isEmpty, "\(headline.clip) has sound")
            #expect(NSImage(contentsOf: poster) != nil, "\(headline.clip).webp doesn't decode")
        }
        // Every copy of Vela carries them: a release's, about 2 MB in all.
        for (version, bytes) in bytesByVersion {
            #expect(bytes < 2_500_000, "\(bytes) bytes of \(version)'s headline clips")
        }
        #expect(bytesByVersion.keys.sorted() == WhatsNewHeadlines.byVersion.keys.sorted())
        // 2.0's, 2.5's and 2.6's aren't in the app any more (the site still has them).
        for clip in ["iphone-navigation", "mac-discover", "mac-themes", "mac-command-palette",
                     "mac-tiles", "ipad-tiles", "mac-find-in-conversation", "mac-search-or-commands",
                     "mac-custom-formats", "mac-narrow-window"] {
            let gone = WhatsNewHeadline(id: clip, title: "", line: "", clip: clip, pixelSize: .zero)
            #expect(gone.clipURL == nil && gone.posterURL == nil, "\(clip) is still in VelaUI's bundle")
        }
    }

    // MARK: Words

    /// Titles in Capital Case, lines one sentence in sentence case.
    @Test func titlesAndLinesFollowTheHouseStyle() {
        let small: Set<String> = ["a", "an", "and", "as", "at", "but", "by", "for", "in", "of", "on", "or", "the", "to", "with"]
        for headline in WhatsNewHeadlines.byVersion.values.joined() {
            let words = headline.title.split(separator: " ")
            for (index, word) in words.enumerated() where index == 0 || !small.contains(word.lowercased()) {
                // Names Apple writes that way keep their small first letter.
                #expect(word.first?.isUppercase == true || ["iPhone", "iPad"].contains(word), "\(headline.title): \(word)")
            }
            #expect(headline.line.first?.isUppercase == true, "\(headline.line)")
            #expect(headline.line.hasSuffix("."), "\(headline.line)")
            #expect(headline.line.dropLast().contains(". ") == false, "One sentence: \(headline.line)")
            #expect(headline.accessibilityLabel == "\(headline.title). \(headline.line)")
        }
        let ids = WhatsNewHeadlines.byVersion.values.joined().map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    // MARK: Arguments and playback

    @Test func stillsAreForDemoModeOnly() {
        #expect(WhatsNewHeadlineStill.from(arguments: ["--whats-new-frame", "poster"]) == nil)
        #expect(WhatsNewHeadlineStill.from(arguments: ["--demo", "--whats-new-frame", "poster"]) == .poster)
        #expect(WhatsNewHeadlineStill.from(arguments: ["--demo", "--whats-new-frame", "4.5"]) == .time(4.5))
        #expect(WhatsNewHeadlineStill.from(arguments: ["--demo", "--whats-new-frame", "-1"]) == nil)
        #expect(WhatsNewHeadlineStill.from(arguments: ["--demo"]) == nil)
    }

    /// Clips play by themselves only on screen and without Reduce Motion;
    /// with it they wait for Play, then loop until Pause.
    @Test func playback() {
        typealias P = WhatsNewHeadlinePlayback
        #expect(P.shouldPlay(isVisible: true, isStill: false, userChoice: nil, reduceMotion: false))
        #expect(!P.shouldPlay(isVisible: false, isStill: false, userChoice: nil, reduceMotion: false))
        #expect(!P.shouldPlay(isVisible: false, isStill: false, userChoice: true, reduceMotion: false))
        #expect(!P.shouldPlay(isVisible: true, isStill: true, userChoice: true, reduceMotion: false))
        #expect(!P.shouldPlay(isVisible: true, isStill: false, userChoice: nil, reduceMotion: true))
        #expect(P.shouldPlay(isVisible: true, isStill: false, userChoice: true, reduceMotion: true))
        #expect(!P.shouldPlay(isVisible: true, isStill: false, userChoice: false, reduceMotion: false))

        #expect(P.showsPlayButton(isPlaying: false, userChoice: nil, reduceMotion: true))
        #expect(!P.showsPlayButton(isPlaying: false, userChoice: nil, reduceMotion: false))
        #expect(P.showsPlayButton(isPlaying: false, userChoice: false, reduceMotion: false))
        #expect(!P.showsPlayButton(isPlaying: true, userChoice: true, reduceMotion: true))
    }

    // MARK: Layout

    @Test func aClipKeepsItsShape() {
        // A Mac clip takes the width it's offered, as tall as its shape is.
        #expect(ClipFitLayout.fitted(ratio: 1.6, in: CGSize(width: 480, height: 300)) == CGSize(width: 480, height: 300))
        #expect(ClipFitLayout.fitted(ratio: 1.6, in: CGSize(width: 320, height: 300)) == CGSize(width: 320, height: 200))
        // Too tall at that width, it's as tall as it may be and only as
        // wide as its shape: an iPhone's clip is never the column's width.
        let phone = ClipFitLayout.fitted(ratio: 600.0 / 1304, in: CGSize(width: 480, height: 300))
        #expect(phone.height == 300)
        #expect(phone.width == (300 * 600.0 / 1304).rounded())
        #expect(ClipFitLayout.fitted(ratio: 1.6, in: .zero) == .zero)
    }

    @Test func theBandsRowsStackWhenNarrowOrAtLargeText() {
        #expect(HeadlineRowLayout().isSideBySide(504))
        #expect(!HeadlineRowLayout().isSideBySide(424))
        #expect(!HeadlineRowLayout(allowsSideBySide: false).isSideBySide(900))
    }
}

// The tags these read are Vela Dev's (`DevTools`), in Debug builds only.
#if DEBUG
extension LinkSelectionTests {
    /// The headlines in an offscreen window at the sizes What's New takes:
    /// their text never shares space with a clip, a clip keeps its own
    /// shape, and VoiceOver reads each headline as one element.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows and the developer tools' switchboard
    /// (`DevTools.shared`), whose tags report where the text and clips are.
    @MainActor
    @Suite("What's New: headlines, hosted", .serialized)
    struct WhatsNewHeadlinesHostedTests {
        private final class Hosted {
            let window: NSWindow
            let registry: DevTagRegistry

            init(window: NSWindow, registry: DevTagRegistry) {
                self.window = window
                self.registry = registry
            }

            func frames(named name: String) -> [CGRect] {
                registry.entries.values.filter { $0.tag?.name == name }.map(\.frame)
            }

            func close() {
                window.orderOut(nil)
                window.contentView = nil
            }
        }

        /// The current release's, led by one with an iPhone's tall clip
        /// (shaped as 2.0's first was; any bundled clip plays in it), so
        /// the layout is tried with both shapes.
        private static let headlines = [
            WhatsNewHeadline(
                id: "tall", title: "A Tall Clip", line: "An iPhone's clip is taller than it is wide.",
                clip: "mac-nick-width", pixelSize: CGSize(width: 600, height: 1304)
            ),
        ] + WhatsNewHeadlines.headlines(for: "2.7")

        /// The headlines as What's New lays them out, `width` wide, tall
        /// enough to show them all.
        private func host(
            width: CGFloat,
            theme: ResolvedTheme = .fallbackDark,
            reducesMotion: Bool = false
        ) async throws -> Hosted {
            // The tags report where the text and the clips are.
            DevTools.shared.showsOutlines = true
            let registry = DevTagRegistry()
            let size = CGSize(width: width, height: 2600)
            let view = ScrollView {
                WhatsNewHeadlinesView(headlines: Self.headlines, maxClipHeight: 300, margin: 28)
                    .padding(.vertical, 22)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .devToolsHost(isPrimary: true, registry: registry)
            .environment(\.theme, theme)
            .environment(\.reducesMotion, reducesMotion)
            let window = NSWindow(
                contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size),
                styleMask: [.borderless], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: view)
            window.orderFrontRegardless()
            let hosted = Hosted(window: window, registry: registry)
            // The posters decode off the main actor; wait for the layout
            // to have every tag before measuring.
            var deadline = RunningDeadline(.seconds(30))
            while hosted.frames(named: "Headline text").count < Self.headlines.count, deadline.hasTimeLeft() {
                try await Task.sleep(for: .milliseconds(50))
                window.contentView?.layoutSubtreeIfNeeded()
            }
            try await Task.sleep(for: .milliseconds(100))
            window.contentView?.layoutSubtreeIfNeeded()
            return hosted
        }

        private func reset() {
            DevTools.shared.isInspecting = false
            DevTools.shared.showsOutlines = false
            DevTools.shared.showsPerformanceHUD = false
        }

        /// The widths the band is laid out at: an iPhone's sheet, the Mac
        /// window at its narrowest, its usual width and its widest, and an
        /// iPad's sheet. Under 496 (a 440-point row and the margins) each
        /// clip is above its text; from there, beside it.
        private static let widths: [CGFloat] = [402, 480, 540, 560, 700, 760]

        @Test func textNeverRunsUnderAClip() async throws {
            reset()
            defer { reset() }
            for width in Self.widths {
                let hosted = try await host(width: width)
                defer { hosted.close() }
                let texts = hosted.frames(named: "Headline text")
                let clips = hosted.frames(named: "Headline clip")
                #expect(texts.count == Self.headlines.count, "At \(width)")
                #expect(clips.count == Self.headlines.count, "At \(width)")
                for text in texts {
                    #expect(text.height > 30, "At \(width): a title and a line need room, \(text)")
                    #expect(text.minX >= 28 - 0.5 && text.maxX <= width - 28 + 0.5, "At \(width): text runs past the margin, \(text)")
                    for clip in clips {
                        #expect(!text.insetBy(dx: 0.5, dy: 0.5).intersects(clip), "At \(width): \(text) over \(clip)")
                    }
                }
                for clip in clips {
                    #expect(clip.height <= 300.5 && clip.minX >= 28 - 0.5 && clip.maxX <= width - 28 + 0.5, "At \(width): \(clip)")
                }
            }
        }

        /// Each clip is its own shape, with nothing filled in beside it: the
        /// iPhone's is no wider than its height allows. Side by side, every
        /// clip ends at the same edge, 18 points from its text, and every
        /// text starts at the same place; stacked, a clip starts where its
        /// text does.
        @Test func clipsKeepTheirShapeBesideTheirText() async throws {
            reset()
            defer { reset() }
            let ratios = Self.headlines.map(\.aspectRatio)
            let phone = try #require(Self.headlines.first { $0.id == "tall" })
            for width in Self.widths {
                let hosted = try await host(width: width)
                defer { hosted.close() }
                let clips = hosted.frames(named: "Headline clip").sorted { $0.minY < $1.minY }
                let texts = hosted.frames(named: "Headline text").sorted { $0.minY < $1.minY }
                try #require(clips.count == Self.headlines.count && texts.count == Self.headlines.count, "At \(width)")
                for (index, clip) in clips.enumerated() {
                    // Rounded to whole points: within a point of its shape.
                    let ratio = ratios[index]
                    #expect(abs(clip.width - clip.height * ratio) <= 1, "At \(width): \(clip) isn't \(ratio):1")
                }
                let phoneClip = clips[0]
                #expect(phoneClip.width <= phoneClip.height * phone.aspectRatio + 1, "At \(width): the iPhone's clip is \(phoneClip)")
                #expect(phoneClip.width < (width - 56) * 0.46, "At \(width): the iPhone's clip fills its column, \(phoneClip)")
                let sideBySide = HeadlineRowLayout().isSideBySide(width - 56)
                for (clip, text) in zip(clips, texts) {
                    if sideBySide {
                        #expect(abs(text.minX - clip.maxX - 18) <= 1, "At \(width): \(clip) and \(text)")
                        #expect(abs(text.minX - texts[0].minX) <= 0.5, "At \(width): the text doesn't line up, \(text)")
                    } else {
                        #expect(abs(clip.minX - text.minX) <= 0.5, "At \(width): \(clip) and \(text)")
                        #expect(clip.maxY <= text.minY, "At \(width): \(clip) and \(text)")
                    }
                }
            }
        }

        /// Each headline is one element, its title then its line; the
        /// clips are hidden. With Reduce Motion nothing plays, and each clip
        /// has Play.
        @Test func voiceOverAndReduceMotion() async throws {
            reset()
            defer { reset() }
            let hosted = try await host(width: 560, reducesMotion: true)
            defer { hosted.close() }
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            var labels: [String] = []
            func walk(_ object: AnyObject, depth: Int) {
                guard depth < 40 else { return }
                if let label = object.accessibilityLabel?() ?? nil, !label.isEmpty { labels.append(label) }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] { walk(child as AnyObject, depth: depth + 1) }
            }
            walk(hosted.window, depth: 0)
            for headline in Self.headlines {
                #expect(labels.filter { $0 == headline.accessibilityLabel }.count == 1, "\(headline.title)")
                #expect(!labels.contains(headline.title), "The title isn't an element of its own: \(headline.title)")
            }
            #expect(labels.filter { $0 == "Play Video" }.count == Self.headlines.count)
            #expect(!labels.contains("Pause Video"))
            #expect(Self.players(in: hosted.window.contentView).isEmpty)

            // Play, as VoiceOver presses it: that clip gets its player and
            // loops, with Pause in place of Play.
            var buttons: [AnyObject] = []
            func findPlay(_ object: AnyObject, depth: Int) {
                guard depth < 40 else { return }
                if (object.accessibilityLabel?() ?? nil) == "Play Video" { buttons.append(object) }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] { findPlay(child as AnyObject, depth: depth + 1) }
            }
            findPlay(hosted.window, depth: 0)
            let play = try #require(buttons.first)
            #expect(play.accessibilityPerformPress?() == true)
            var deadline = RunningDeadline(.seconds(30))
            while Self.players(in: hosted.window.contentView).isEmpty, deadline.hasTimeLeft() {
                try await Task.sleep(for: .milliseconds(50))
            }
            #expect(Self.players(in: hosted.window.contentView).count == 1)
            labels = []
            walk(hosted.window, depth: 0)
            #expect(labels.filter { $0 == "Play Video" }.count == Self.headlines.count - 1)
            #expect(labels.filter { $0 == "Pause Video" }.count == 1)
        }

        /// Only the clips in view get a player, and it loads its video;
        /// closing the window lets every player go.
        @Test func onlyClipsInViewGetAPlayer() async throws {
            reset()
            defer { reset() }
            let registry = DevTagRegistry()
            let size = CGSize(width: 560, height: 480)
            let view = ScrollView {
                WhatsNewHeadlinesView(headlines: Self.headlines, maxClipHeight: 300, margin: 28)
                    .padding(.vertical, 22)
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .devToolsHost(isPrimary: true, registry: registry)
            .environment(\.theme, .fallbackDark)
            let window = NSWindow(
                contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size),
                styleMask: [.borderless], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: view)
            window.orderFrontRegardless()
            defer {
                window.orderOut(nil)
                window.contentView = nil
            }
            // Two rows are in view: 480 points hold the iPhone's
            // 300-point clip and the Mac clip beside the next text, and
            // none of the third.
            var deadline = RunningDeadline(.seconds(30))
            var ready = false
            while deadline.hasTimeLeft() {
                try await Task.sleep(for: .milliseconds(50))
                let layers = Self.players(in: window.contentView).compactMap { $0.layer?.sublayers?.first as? AVPlayerLayer }
                if layers.contains(where: { $0.player?.currentItem?.status == .readyToPlay }) {
                    ready = true
                    break
                }
            }
            #expect(ready, "No clip in view loaded its video")
            let players = Self.players(in: window.contentView)
            #expect((1...2).contains(players.count), "\(players.count) players for at most two clips in view")
            window.contentView = nil
            #expect(Self.players(in: window.contentView).isEmpty)
        }

        private static func players(in view: NSView?) -> [HeadlineVideoPlatformView] {
            guard let view else { return [] }
            return (view as? HeadlineVideoPlatformView).map { [$0] } ?? view.subviews.flatMap { players(in: $0) }
        }
    }
}
#endif
