// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Foundation
import SwiftUI
import Testing
@testable import VelaCore
@testable import VelaIntelligence
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

extension LinkSelectionTests {
    /// A menu whose label has more than one piece (words and a chevron, a
    /// glyph and words) is one menu button, the size of its label and named
    /// by it: Recap's Where and When, and a translation's caption
    /// (`menuLabelIsOneElement()`, #215).
    ///
    /// SwiftUI makes each element in the label of a menu it draws
    /// (`.menuStyle(.button)` with a plain or custom button style) a menu
    /// button of its own, all with the menu's name: on macOS 26 an app that
    /// reads the window's elements found three in "Where: #vela ⌄", and
    /// VoiceOver's cursor sat on the chevron. The tree these tests read
    /// splits the same way on 26 and 27, so they fail on either without
    /// the fix. They run on the host and in the vela-26 VM (macOS 26.6.2).
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Menus with a label of several pieces, hosted", .serialized)
    struct MenuLabelElementHostedTests {
        // MARK: What VoiceOver reads

        /// A menu button's name: macOS 26 gives it as the label, 27 as the
        /// title (SwiftUI's can be attributed, whatever the signature says).
        private static func name(of element: AnyObject) -> String? {
            for selector in ["accessibilityLabel", "accessibilityTitle"].map(NSSelectorFromString) {
                guard let object = element as? NSObject, object.responds(to: selector) else { continue }
                let value = object.perform(selector)?.takeUnretainedValue()
                if let name = value as? String ?? (value as? NSAttributedString)?.string, !name.isEmpty { return name }
            }
            return nil
        }

        /// Every menu button in `window`, read with VoiceOver's view of
        /// SwiftUI on, by name, in the order VoiceOver meets them.
        private func menuButtons(in window: NSWindow) -> [(name: String, element: AnyObject)] {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            var found: [(String, AnyObject)] = []
            func visit(_ object: AnyObject, depth: Int) {
                guard depth < 100 else { return }
                if (object.accessibilityRole?() ?? nil) == .menuButton {
                    found.append((Self.name(of: object) ?? "", object))
                }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject, depth: depth + 1) }
            }
            visit(window, depth: 0)
            return found
        }

        /// The one menu button named `name` in `window`. Fails, saying how
        /// many there were, unless there's exactly one: a label in pieces
        /// is a menu button for each, all named the same.
        private func theMenuButton(_ name: String, in window: NSWindow, sourceLocation: SourceLocation = #_sourceLocation) throws -> AnyObject {
            let named = menuButtons(in: window).filter { $0.name == name }
            #expect(named.count == 1, "\(named.count) menu buttons named \"\(name)\": one for each piece of its label", sourceLocation: sourceLocation)
            return try #require(named.first?.element, sourceLocation: sourceLocation)
        }

        /// Menu buttons that share a name with the one before them: the
        /// pieces of a label that was split.
        private func splitMenus(in window: NSWindow) -> [String] {
            let buttons = menuButtons(in: window)
            return zip(buttons, buttons.dropFirst()).compactMap { $0.name == $1.name ? $1.name : nil }
        }

        // MARK: Recap

        private final class HostedRecap {
            let window: NSWindow
            let session: RecapSession
            init(window: NSWindow, session: RecapSession) {
                self.window = window
                self.session = session
            }
            func close() {
                window.orderOut(nil)
                window.contentView = nil
                session.close()
            }
        }

        /// #vela's Recap window, its last 4 hours as a log, in an offscreen
        /// window that's never made key.
        private func hostRecap() async throws -> HostedRecap {
            let app = AppModel.demo()
            await app.ready()
            let libera = try #require(app.sessions.first { $0.displayName == "Libera.Chat" })
            let vela = try #require(libera.buffer(named: "#vela"))
            app.select(vela)
            let session = RecapWindowView.makeSession(
                RecapScope(place: .buffer(vela.id), span: .last(minutes: 240), output: .log), app: app, intelligence: .demo()
            )
            session.start()
            let themeStore = ThemeStore(
                userThemesDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("VelaMenuLabel-\(UUID().uuidString)"),
                settings: ThemeSettings(settings: app.settings)
            )
            let size = CGSize(width: 780, height: 600)
            let view = RecapWindowContent(session: session, choosesPerson: .constant(false))
                .velaEnvironment(app: app, themeStore: themeStore, uiState: UIState(), services: SceneServices(intelligence: .demo()), isPrimary: false)
                .frame(width: size.width, height: size.height)
            let host = NSHostingView(rootView: view)
            host.sizingOptions = []
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            let hosted = HostedRecap(window: window, session: session)
            let shown = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
                window.contentView?.layoutSubtreeIfNeeded()
                return menuButtons(in: window).contains { $0.name.hasPrefix("When: ") }
            }
            if !shown { hosted.close() }
            try #require(shown, "Recap's header, with its menus")
            return hosted
        }

        @Test func recapsWhereAndWhenAreOneMenuButtonEach() async throws {
            let hosted = try await hostRecap()
            defer { hosted.close() }
            let whereMenu = try theMenuButton("Where: #vela", in: hosted.window)
            let whenMenu = try theMenuButton("When: Last 4 hours", in: hosted.window)
            #expect(splitMenus(in: hosted.window).isEmpty, "split: \(splitMenus(in: hosted.window))")

            // Each is the element its Press finds, by its identifier, and
            // covers its whole label.
            let foundWhere = MenuPress.element("recap-where-menu", in: hosted.window)
            let foundWhen = MenuPress.element("recap-when-menu", in: hosted.window)
            let sameWhere = foundWhere === whereMenu, sameWhen = foundWhen === whenMenu
            #expect(sameWhere, "Where's identifier is on the menu button")
            #expect(sameWhen, "When's identifier is on the menu button")
            for menu in [whereMenu, whenMenu] {
                let frame = menu.accessibilityFrame?() ?? .zero
                // "Where", "#vela" and the chevron, with the label's padding.
                #expect(frame.height >= 20 && frame.width >= 60, "the whole label: \(frame)")
            }
        }

        /// With Vela's Press, as macOS 26 has it (and 27 for the test), the
        /// one menu button's Press clicks it, in its window: its own menu.
        @Test func pressingRecapsWhereClicksIt() async throws {
            try await withVelasPress { clicks in
                let hosted = try await hostRecap()
                defer { hosted.close() }
                let whereMenu = try theMenuButton("Where: #vela", in: hosted.window)
                EnhancedAccessibility.begin()
                defer { EnhancedAccessibility.end() }
                #expect(whereMenu.accessibilityPerformPress?() == true)
                let clicked = await RunningDeadline.wait(timeout: .seconds(10)) { !clicks.all.isEmpty }
                try #require(clicked, "a click")
                #expect(clicks.all.count == 1)
                #expect(clicks.click(0, on: whereMenu, in: hosted.window), "on Where")
                #expect(clicks.shown.isEmpty)
            }
        }

        // MARK: A translation's caption

        /// #vela-offtopic, whose Spanish, Japanese and German lines the demo
        /// translates, with each translation landed.
        private func hostTranslations() async throws -> KeyboardHostedWindow {
            let translations = TranslationStore(translator: CannedTranslator(translations: CannedTranslator.demoTranslations))
            let hosted = try await KeyboardHostedWindow.show(
                size: CGSize(width: 1100, height: 700),
                configure: { app in
                    if let offtopic = app.sessions.first(where: { $0.displayName == "Libera.Chat" })?.buffer(named: "#vela-offtopic") {
                        app.select(offtopic)
                    }
                },
                content: { AnyView(MainWindowView().environment(translations)) }
            )
            let shown = await RunningDeadline.wait(timeout: .seconds(45), every: .milliseconds(100)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                let names = menuButtons(in: hosted.window).map(\.name)
                return ["Spanish", "Japanese", "German"].allSatisfy { names.contains("Translated from \($0)") }
            }
            if !shown { hosted.close() }
            try #require(shown, "the three translations' captions")
            return hosted
        }

        @Test func aTranslationsCaptionIsOneMenuButton() async throws {
            let hosted = try await hostTranslations()
            defer { hosted.close() }
            for language in ["Spanish", "Japanese", "German"] {
                _ = try theMenuButton("Translated from \(language)", in: hosted.window)
            }
            // Nor is any other menu in the main window in pieces.
            #expect(splitMenus(in: hosted.window).isEmpty, "split: \(splitMenus(in: hosted.window))")
        }

        /// With Vela's Press, the caption's one menu button has its line's
        /// identifier, and its Press clicks it.
        @Test func pressingACaptionClicksIt() async throws {
            try await withVelasPress { clicks in
                let hosted = try await hostTranslations()
                defer { hosted.close() }
                let buffer = try #require(hosted.app.selectedBuffer)
                let spanish = try #require(buffer.lines.first { $0.nick == "marisol" && $0.text.hasPrefix("¡Qué envidia!") })
                let caption = try theMenuButton("Translated from Spanish", in: hosted.window)
                EnhancedAccessibility.begin()
                defer { EnhancedAccessibility.end() }
                let found = MenuPress.element("translation-menu-\(spanish.id)", in: hosted.window)
                let same = found === caption
                #expect(same, "the line's identifier is on the menu button")
                #expect(caption.accessibilityPerformPress?() == true)
                let clicked = await RunningDeadline.wait(timeout: .seconds(10)) { !clicks.all.isEmpty }
                try #require(clicked, "a click")
                #expect(clicks.all.count == 1)
                #expect(clicks.click(0, on: caption, in: hosted.window), "on the caption")
            }
        }

        // MARK: Vela's Press, recorded

        /// The clicks Vela's Press made, and the menus it showed, recorded
        /// rather than made and shown.
        @MainActor
        private final class Clicks {
            var all: [(point: NSPoint, window: NSWindow)] = []
            var shown: [AnyObject] = []

            /// Whether click `index` was in `window`, on `element`. Outside
            /// `#expect`: `===` on `AnyObject` inside it crashes Xcode
            /// 27.1's compiler.
            func click(_ index: Int, on element: AnyObject, in window: NSWindow) -> Bool {
                guard all.indices.contains(index), all[index].window === window,
                      let frame = element.accessibilityFrame?() else { return false }
                return frame.contains(window.convertPoint(toScreen: all[index].point))
            }
        }

        /// Vela's Press, as macOS 26 has it, turned on before the menus are
        /// hosted, with its clicks and shown menus recorded in `clicks`.
        private func withVelasPress(_ body: (_ clicks: Clicks) async throws -> Void) async throws {
            let addsPress = MenuPress.addsPress
            let click = MenuPress.clicks
            let showsMenu = MenuPress.showsMenu
            let clicks = Clicks()
            MenuPress.addsPress = true
            MenuPress.clicks = { clicks.all.append(($0, $1)) }
            MenuPress.showsMenu = { clicks.shown.append($0); return true }
            defer {
                MenuPress.addsPress = addsPress
                MenuPress.clicks = click
                MenuPress.showsMenu = showsMenu
            }
            try await body(clicks)
        }
    }
}
