// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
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
        /// with the header `width` points wide.
        private func frames(width: CGFloat) async throws -> Frames {
            let view = SettingsPageHeader(
                title: "Accessibility",
                subtitle: "Make Vela easier to see, hear and use.",
                pane: .accessibility
            )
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
            try await Task.sleep(for: .milliseconds(120))
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(40))

            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            func find(_ label: String, in object: AnyObject) -> AnyObject? {
                if (object.accessibilityLabel?() ?? nil) == label { return object }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] {
                    if let found = find(label, in: child as AnyObject) { return found }
                }
                return nil
            }
            let title = try #require(find("Accessibility", in: window))
            let link = try #require(find("Show in Settings Editor", in: window))
            return Frames(
                title: try #require(title.accessibilityFrame?()),
                link: try #require(link.accessibilityFrame?()),
                hint: link.accessibilityHelp?() ?? nil
            )
        }

        @Test func theLinkShortensBesideTheTitleThenGoesUnderIt() async throws {
            let wide = try await frames(width: 700)
            let narrow = try await frames(width: 290)
            let narrowest = try await frames(width: 200)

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
    }
}
