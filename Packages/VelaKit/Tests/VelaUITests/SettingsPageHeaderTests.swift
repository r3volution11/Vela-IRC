// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaTestKit
import VelaTheme
@testable import VelaUI

extension LinkSelectionTests {
    /// A settings page's header fits its room like a responsive website's:
    /// the Show in Settings Editor link stays on one line beside the title,
    /// shortening to "Settings Editor", and goes under the title only where
    /// neither fits. VoiceOver reads the full name at every width.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("A settings page's header fits its width", .serialized)
    struct SettingsPageHeaderTests {
        private struct Frames {
            let title: CGRect
            let link: CGRect
            let hint: String?
        }

        /// The title's and the link's frames, found as VoiceOver finds them,
        /// with the header `width` points wide: polled until they're there
        /// and `settled` holds of them (or 30 seconds of running time pass,
        /// for a hang), so a busy Mac's late layout is waited for.
        private func frames(_ pane: SettingsPane = .accessibility, width: CGFloat, settled: (Frames) -> Bool) async throws -> Frames {
            let view = SettingsPageHeader(title: pane.title, subtitle: "What this pane is for.", pane: pane)
            .frame(width: width, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .environment(AppModel.demo())
            .environment(UIState())
            .environment(\.theme, ResolvedTheme.fallbackLight)
            let size = CGSize(width: width, height: 200)
            let window = NSWindow(
                contentRect: CGRect(origin: CGPoint(x: -8000, y: -8000), size: size),
                styleMask: [.borderless], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: view)
            defer { window.contentView = nil }

            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            func find(_ label: String, in object: AnyObject) -> AnyObject? {
                if (object.accessibilityLabel?() ?? nil) == label { return object }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] {
                    if let found = find(label, in: child as AnyObject) { return found }
                }
                return nil
            }
            var latest: Frames?
            _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
                window.contentView?.layoutSubtreeIfNeeded()
                guard let title = find(pane.title, in: window),
                      let link = find("Show in Settings Editor", in: window),
                      let titleFrame = title.accessibilityFrame?(), let linkFrame = link.accessibilityFrame?(),
                      !titleFrame.isEmpty, !linkFrame.isEmpty
                else { return false }
                latest = Frames(title: titleFrame, link: linkFrame, hint: link.accessibilityHelp?() ?? nil)
                return latest.map(settled) ?? false
            }
            return try #require(latest, "the title and the link, found by their VoiceOver names")
        }

        private static func beside(_ frames: Frames) -> Bool { frames.link.minX > frames.title.maxX }
        private static func under(_ frames: Frames) -> Bool { frames.link.maxY <= frames.title.minY + 1 }

        @Test func theLinkShortensBesideTheTitleThenGoesUnderIt() async throws {
            let wide = try await frames(width: 700, settled: Self.beside)
            let narrow = try await frames(width: 290, settled: Self.beside)
            let narrowest = try await frames(width: 200, settled: Self.under)

            // VoiceOver's name (found above) and hint are the same at every width.
            for frames in [wide, narrow, narrowest] {
                #expect(frames.hint == "Opens Advanced, filtered to the Accessibility settings.")
            }

            // Wide and narrow: beside the title, on its line and never
            // lower than it (AppKit's y grows upward).
            for frames in [wide, narrow] {
                #expect(frames.link.minX > frames.title.maxX)
                #expect(frames.link.minY >= frames.title.minY)
                #expect(frames.link.maxY <= frames.title.maxY)
            }
            // Narrow shows the shorter label, still one line high.
            #expect(narrow.link.width < wide.link.width - 20)
            #expect(abs(narrow.link.height - wide.link.height) < 1)

            // Narrowest: under the title, from the same leading edge, and
            // as long as it fits there.
            #expect(narrowest.link.maxY <= narrowest.title.minY + 1)
            #expect(abs(narrowest.link.minX - narrowest.title.minX) < 1)
            #expect(abs(narrowest.link.width - wide.link.width) < 1)
        }

        /// Every pane shows the same label at a width, picked for the
        /// widest title: Layout's short title has room for the full label
        /// at 290 points, but shows "Settings Editor" as Accessibility does,
        /// and goes under its title where Accessibility's link does.
        @Test func everyPaneShowsTheSameLabelAtAWidth() async throws {
            let wide = try await frames(.layout, width: 700, settled: Self.beside)
            let narrow = try await frames(.layout, width: 290, settled: Self.beside)
            let accessibility = try await frames(.accessibility, width: 290, settled: Self.beside)
            let narrowest = try await frames(.layout, width: 200, settled: Self.under)

            #expect(narrow.link.width < wide.link.width - 20)
            #expect(abs(narrow.link.width - accessibility.link.width) < 1)
            #expect(abs(narrow.link.height - wide.link.height) < 1)
            #expect(narrowest.link.maxY <= narrowest.title.minY + 1)
            #expect(narrow.hint == "Opens Advanced, filtered to the Layout settings.")
        }
    }
}
