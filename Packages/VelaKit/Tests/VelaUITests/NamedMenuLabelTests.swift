// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
import VelaCore
import VelaIntelligence
import VelaTestKit
@testable import VelaUI

extension LinkSelectionTests {
    /// The menus AppKit draws whose label is words and a symbol, and whose
    /// name for VoiceOver isn't the words, have that name on macOS 26 and 27
    /// (`NamedMenuLabel`, #220): the network editor's Presets ("Network
    /// presets"), AI Providers' Add Provider, and the format editor's Color
    /// ("Insert a theme color").
    ///
    /// Before, once the window had been in the background, the menu button
    /// took the label's words for its title, and VoiceOver, which reads a
    /// title first, said "Presets, menu button" and "Color, menu button".
    /// Each test sends its window to the background and back, as far as
    /// SwiftUI can tell (the window answers as the key window, then as one
    /// in the background, then as the key window again, without ever being
    /// made key), and reads the names again. On macOS 27 a borderless menu
    /// also described itself by its image: "List" for Presets, "add" for
    /// Add Provider.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Menus AppKit draws, named for VoiceOver, hosted", .serialized)
    struct NamedMenuLabelHostedTests {
        /// A string attribute, which SwiftUI may give as an attributed one.
        private static func string(_ value: Any?) -> String? {
            value as? String ?? (value as? NSAttributedString)?.string
        }

        private static func string(of element: AnyObject, _ selector: String) -> String? {
            let selector = NSSelectorFromString(selector)
            guard let object = element as? NSObject, object.responds(to: selector) else { return nil }
            return string(object.perform(selector)?.takeUnretainedValue())
        }

        /// Every menu button in `window`, with VoiceOver's view of SwiftUI on.
        private static func menuButtons(in window: NSWindow) -> [AnyObject] {
            var found: [AnyObject] = []
            func visit(_ object: AnyObject, depth: Int) {
                guard depth < 100 else { return }
                if (object.accessibilityRole?() ?? nil) == .menuButton { found.append(object) }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject, depth: depth + 1) }
            }
            visit(window, depth: 0)
            return found
        }

        /// The menu button drawn with the words `title`, found by them, by
        /// its name, or by its help, whichever it has: a wrong name mustn't
        /// hide it.
        private func menuButton(titled title: String, named name: String, help: String? = nil, in hosted: KeyboardHostedWindow) async throws -> AnyObject {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            func isIt(_ element: AnyObject) -> Bool {
                if let help, Self.string(of: element, "accessibilityHelp") == help { return true }
                let words = [(element as? NSCell)?.title, Self.string(of: element, "accessibilityLabel"), Self.string(of: element, "accessibilityTitle")]
                return words.contains(title) || words.contains(name)
            }
            var match: AnyObject?
            let found = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                match = Self.menuButtons(in: hosted.window).first(where: isIt)
                return match != nil
            }
            let names = Self.menuButtons(in: hosted.window).map {
                "\(Self.string(of: $0, "accessibilityLabel") ?? "-") / \(Self.string(of: $0, "accessibilityTitle") ?? "-")"
            }
            try #require(found, "no menu button drawn as \"\(title)\" in: \(names)")
            return try #require(match)
        }

        /// The window in the background and back, as SwiftUI sees it, with
        /// VoiceOver's view of it on, as when someone switches apps.
        private func toTheBackgroundAndBack(_ hosted: KeyboardHostedWindow) async throws {
            let window = try #require(hosted.window as? KeyLikeWindow)
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            window.answersAsKey = false
            NotificationCenter.default.post(name: NSWindow.didResignKeyNotification, object: window)
            try await hosted.settle()
            window.answersAsKey = true
            NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
            try await hosted.settle()
        }

        /// What the menu button's names are, and, for a borderless menu,
        /// what its image says.
        private func expect(_ element: AnyObject, isNamed name: String, imageDescribed: Bool, _ when: String, sourceLocation: SourceLocation = #_sourceLocation) {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            // Its description (AXDescription), which macOS 27 gave a
            // borderless menu from its image, and its title, which
            // VoiceOver reads first: each is the name, or there is none.
            let description = Self.string(of: element, "accessibilityLabel") ?? ""
            let title = Self.string(of: element, "accessibilityTitle") ?? ""
            #expect(description.isEmpty || description == name, "\(when), its description: \"\(description)\"", sourceLocation: sourceLocation)
            #expect(title.isEmpty || title == name, "\(when), its title: \"\(title)\"", sourceLocation: sourceLocation)
            #expect(description == name || title == name, "\(when), named at all", sourceLocation: sourceLocation)
            // A borderless menu describes itself by its image.
            if imageDescribed, let cell = element as? NSButtonCell {
                #expect(cell.image?.accessibilityDescription == name, "\(when), its image: \"\(cell.image?.accessibilityDescription ?? "-")\"", sourceLocation: sourceLocation)
            }
        }

        /// Finds the menu button, checks its names, and checks them again
        /// after the window has been in the background.
        private func check(titled title: String, named name: String, help: String? = nil, imageDescribed: Bool, in hosted: KeyboardHostedWindow) async throws {
            let first = try await menuButton(titled: title, named: name, help: help, in: hosted)
            expect(first, isNamed: name, imageDescribed: imageDescribed, "as it opens")
            try await toTheBackgroundAndBack(hosted)
            let again = try await menuButton(titled: title, named: name, help: help, in: hosted)
            expect(again, isNamed: name, imageDescribed: imageDescribed, "after the background")
        }

        @Test func theNetworkEditorsPresets() async throws {
            let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 620, height: 800), actsAsKey: true, content: {
                AnyView(NetworkEditorView(target: .new))
            })
            defer { hosted.close() }
            try await check(titled: "Presets", named: "Network presets", help: "Fill in a well-known network", imageDescribed: true, in: hosted)
        }

        @Test func aiProvidersAddProvider() async throws {
            var intelligence: IntelligenceServices?
            let hosted = try await KeyboardHostedWindow.show(
                size: CGSize(width: 620, height: 600),
                configure: { app in
                    // Providers can be added outside demo mode: with settings.
                    let availability = IntelligenceAvailability.fixed(.available)
                    let models = AIModels(settings: app.settings, keys: AIKeyStore(keychain: .inMemory()), availability: availability)
                    intelligence = IntelligenceServices(availability: availability, summarizer: CannedSummarizer(stepDelay: .zero), models: models)
                },
                actsAsKey: true,
                content: {
                    AnyView(AIProvidersSection(navigate: { _ in }, startSetup: { _ in }).environment(intelligence!))
                }
            )
            defer { hosted.close() }
            try await check(titled: "Add Provider", named: "Add Provider", imageDescribed: true, in: hosted)
        }

        @Test func theFormatEditorsColor() async throws {
            let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 620, height: 720), actsAsKey: true, content: {
                AnyView(MessageFormatEditor())
            })
            defer { hosted.close() }
            try await check(titled: "Color", named: "Insert a theme color", imageDescribed: false, in: hosted)
        }
    }
}
