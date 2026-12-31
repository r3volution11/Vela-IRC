// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaIntelligence
import VelaMedia
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

extension LinkSelectionTests {
    /// The messages from the keyboard, and the message box scrolling them:
    /// the chat column hosted as in the window (`ChatColumnView`) in an
    /// offscreen window, driven with key events as AppKit delivers them.
    ///
    /// Menus are caught as they'd open (`MessageListController.menuPresenter`),
    /// links as they'd open, and copies land on a pasteboard of the test's
    /// own: a real menu would open on screen and run its own event loop.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that send events to offscreen windows.
    @MainActor
    @Suite("Messages from the keyboard", .serialized)
    struct MessageKeyboardHostedTests {
        private final class Caught {
            var menus: [NSMenu] = []
            var links: [URL] = []
            var beeps = 0
        }

        private final class Hosted {
            let app: AppModel
            let uiState: UIState
            let services: SceneServices
            let buffer: BufferModel
            let lines: Lines
            let window: NSWindow
            let host: NSView
            let caught = Caught()
            let pasteboard = NSPasteboard(name: NSPasteboard.Name("app.vela.tests.keyboard.\(UUID().uuidString)"))

            init(app: AppModel, uiState: UIState, services: SceneServices, buffer: BufferModel, lines: Lines, window: NSWindow, host: NSView) {
                self.app = app
                self.uiState = uiState
                self.services = services
                self.buffer = buffer
                self.lines = lines
                self.window = window
                self.host = host
            }

            var keyView: MessageKeyView? {
                MessageKeyboardHostedTests.findAll(in: host) { $0 is MessageKeyView }.first as? MessageKeyView
            }

            var controller: MessageListController? { keyView?.handler?.controller }

            var composer: ComposerNSTextView? {
                MessageKeyboardHostedTests.findAll(in: host) { $0 is ComposerNSTextView }.first as? ComposerNSTextView
            }

            var selectedID: DisplayItemID? { controller?.selection?.id }

            func close() {
                pasteboard.releaseGlobally()
                window.orderOut(nil)
                window.contentView = nil
            }
        }

        /// The lines the tests act on, oldest first, after a long history
        /// with a run of joins early on.
        private struct Lines {
            var earlyJoins: [ChatLine]
            var oneLink: ChatLine
            var twoLinks: ChatLine
            var joins: [ChatLine]
            var mode: ChatLine
            var spanish: ChatLine
            var newest: ChatLine
        }

        private static var lineNumber = 0

        private static func line(_ nick: String, _ text: String, at time: Date, kind: ChatLineKind = .message) -> ChatLine {
            lineNumber += 1
            return ChatLine(msgid: "keys-\(lineNumber)", time: time, kind: kind, nick: nick, userHost: "\(nick)@user/\(nick)", text: text, isHistory: true)
        }

        /// `replies: false`: a server without IRCv3 replies (no message tags).
        private func host(history: Int = 120, replies: Bool = true) async throws -> Hosted {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("VelaKeys-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let app = AppModel(
                settings: SettingsStore(fileURL: root.appendingPathComponent("settings.json")),
                networkStore: NetworkConfigStore(fileURL: root.appendingPathComponent("networks.json")),
                database: nil,
                isDemo: true
            )
            DemoContent.populate(app)
            // Nothing fetched or shown under the messages.
            app.settings[.mediaShowLinkCards] = false
            app.settings[.mediaAutoLoad] = false
            let session = try #require(app.sessions.first)
            if !replies { session.capabilities.remove("message-tags") }
            let buffer = session.ensureBuffer(name: "##keys", kind: .channel, persist: false)
            buffer.isJoined = true
            let start = Date().addingTimeInterval(-Double(history + 20) * 30)
            func at(_ index: Int) -> Date { start.addingTimeInterval(Double(index) * 30) }
            var all = (0..<history).map { index in
                Self.line(["ann", "bob", "cy", "dee"][index % 4], "message number \(index)", at: at(index))
            }
            let lines = Lines(
                earlyJoins: [
                    Self.line("hal", "hal (hal@user/hal) joined", at: at(30).addingTimeInterval(10), kind: .join),
                    Self.line("ivy", "ivy (ivy@user/ivy) joined", at: at(30).addingTimeInterval(20), kind: .join),
                ],
                oneLink: Self.line("ann", "notes at https://example.com/one for later", at: at(history)),
                twoLinks: Self.line("bob", "compare https://example.com/two with https://example.org/three", at: at(history + 1)),
                joins: [
                    Self.line("fay", "fay (fay@user/fay) joined", at: at(history + 2), kind: .join),
                    Self.line("gus", "gus (gus@user/gus) joined", at: at(history + 3), kind: .join),
                ],
                mode: Self.line("ChanServ", "ChanServ sets mode +v fay", at: at(history + 4), kind: .mode),
                spanish: Self.line("marisol", "¡Qué envidia! Aquí en Madrid el cielo estaba despejado, pero no se veía nada.", at: at(history + 5)),
                newest: Self.line("wren", "the newest message", at: at(history + 6))
            )
            all += lines.earlyJoins + [lines.oneLink, lines.twoLinks] + lines.joins + [lines.mode, lines.spanish, lines.newest]
            buffer.insertSorted(all)
            app.select(buffer)

            let size = CGSize(width: 900, height: 640)
            let themeStore = ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes"))
            let uiState = UIState()
            let services = SceneServices(intelligence: .demo())
            let view = ChatColumnView()
                .velaEnvironment(app: app, themeStore: themeStore, uiState: uiState, services: services, isPrimary: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            let host = NSHostingView(rootView: view)
            host.sizingOptions = []
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            let hosted = Hosted(app: app, uiState: uiState, services: services, buffer: buffer, lines: lines, window: window, host: host)
            try await settle(hosted, for: 500)
            let controller = try #require(hosted.controller)
            controller.pasteboard = hosted.pasteboard
            controller.menuPresenter = { [caught = hosted.caught] (menu: NSMenu, _: NSPoint, _: NSView) in caught.menus.append(menu) }
            controller.linkOpener = { [caught = hosted.caught] url in caught.links.append(url) }
            controller.beep = { [caught = hosted.caught] in caught.beeps += 1 }
            return hosted
        }

        fileprivate static func findAll(in view: NSView, where matches: (NSView) -> Bool) -> [NSView] {
            (matches(view) ? [view] : []) + view.subviews.flatMap { findAll(in: $0, where: matches) }
        }

        private func settle(_ hosted: Hosted, for milliseconds: Int = 120) async throws {
            try await Task.sleep(for: .milliseconds(milliseconds / 2))
            hosted.host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(milliseconds / 2))
        }

        // MARK: Keys

        private enum Key {
            case up, down, pageUp, pageDown, home, end, returnKey, space, escape
            case character(String, keyCode: UInt16)
            case command(String, keyCode: UInt16)

            static let r = character("r", keyCode: 15)
            static let e = character("e", keyCode: 14)
            static let c = character("c", keyCode: 8)
            static let u = character("u", keyCode: 32)
            static let t = character("t", keyCode: 17)
            static let x = character("x", keyCode: 7)
            static let commandC = command("c", keyCode: 8)

            private static func function(_ key: Int) -> String { String(Character(UnicodeScalar(UInt32(key))!)) }

            var event: (characters: String, modifiers: NSEvent.ModifierFlags, keyCode: UInt16) {
                switch self {
                case .up: (Self.function(NSUpArrowFunctionKey), [.function, .numericPad], 126)
                case .down: (Self.function(NSDownArrowFunctionKey), [.function, .numericPad], 125)
                case .pageUp: (Self.function(NSPageUpFunctionKey), .function, 116)
                case .pageDown: (Self.function(NSPageDownFunctionKey), .function, 121)
                case .home: (Self.function(NSHomeFunctionKey), .function, 115)
                case .end: (Self.function(NSEndFunctionKey), .function, 119)
                case .returnKey: ("\r", [], 36)
                case .space: (" ", [], 49)
                case .escape: ("\u{1b}", [], 53)
                case .character(let text, let keyCode): (text, [], keyCode)
                case .command(let text, let keyCode): (text, .command, keyCode)
                }
            }
        }

        /// Presses `key` in the window, as the keyboard would.
        private func press(_ key: Key, in hosted: Hosted, settling milliseconds: Int = 120) async throws {
            let (characters, modifiers, keyCode) = key.event
            let event = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: hosted.window.windowNumber,
                context: nil, characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: keyCode
            ))
            hosted.window.sendEvent(event)
            try await settle(hosted, for: milliseconds)
        }

        private func focusMessages(_ hosted: Hosted) async throws {
            hosted.uiState.focus(.messages)
            try await settle(hosted, for: 200)
        }

        private func select(_ id: DisplayItemID, in hosted: Hosted, from start: Key = .up) async throws {
            for _ in 0..<12 where hosted.selectedID != id {
                try await press(start, in: hosted)
            }
            #expect(hosted.selectedID == id)
        }

        /// The selected row is laid out and all of it is in view.
        private static func showsWhole(_ controller: MessageListController) -> Bool {
            controller.selectedRowScrollDistance().map { abs($0) <= 0.5 } ?? false
        }

        /// Whether the selected row comes into view whole within a second
        /// (longer than it takes, for a machine busy with other tests).
        private func comesIntoViewWhole(_ controller: MessageListController) async throws -> Bool {
            for _ in 0..<20 {
                if Self.showsWhole(controller) { return true }
                try await Task.sleep(for: .milliseconds(50))
            }
            return Self.showsWhole(controller)
        }

        // MARK: Focus and moving

        @Test func takesTheFocusAndSelectsTheNewestMessage() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            let keyView = try #require(hosted.keyView)
            #expect(hosted.window.firstResponder !== keyView)
            try await focusMessages(hosted)
            #expect(hosted.window.firstResponder === keyView)
            #expect(hosted.uiState.focusedArea == .messages)
            #expect(hosted.uiState.focusRequest == nil)
            #expect(hosted.selectedID == .line(hosted.lines.newest.id))
            // The selected row is drawn as selected, in view.
            let controller = try #require(hosted.controller)
            #expect(controller.selectedRowView != nil)
            #expect(try await comesIntoViewWhole(controller), "\(String(describing: controller.selectedRowScrollDistance()))")
        }

        /// The focus is reported as it moves, not a turn later: a message
        /// box that appears meanwhile (after switching channels) must see
        /// that the messages have it. The selection is there at once too.
        @Test func reportsTheFocusAtOnce() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            let keyView = try #require(hosted.keyView)
            let composer = try #require(hosted.composer)
            hosted.window.makeFirstResponder(keyView)
            #expect(hosted.uiState.focusedArea == .messages)
            #expect(hosted.selectedID == .line(hosted.lines.newest.id))
            hosted.window.makeFirstResponder(composer)
            #expect(hosted.uiState.focusedArea != .messages)
            // The selection goes on the next turn.
            try await settle(hosted)
            #expect(hosted.selectedID == nil)
        }

        @Test func arrowsSkipEventsAndSelectRuns() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            try await focusMessages(hosted)
            let lines = hosted.lines
            try await press(.up, in: hosted)
            // Past nothing: the Spanish message is just above.
            #expect(hosted.selectedID == .line(lines.spanish.id))
            try await press(.up, in: hosted)
            // Past the mode change, to the run of joins.
            #expect(hosted.selectedID == .membershipRun(lines.joins[0].id))
            try await press(.up, in: hosted)
            #expect(hosted.selectedID == .line(lines.twoLinks.id))
            try await press(.down, in: hosted)
            try await press(.down, in: hosted)
            #expect(hosted.selectedID == .line(lines.spanish.id))
            // Return on the run shows its events, and again hides them.
            try await press(.up, in: hosted)
            let controller = try #require(hosted.controller)
            try await press(.returnKey, in: hosted)
            #expect(controller.expandedRuns.contains(lines.joins[0].id))
            try await press(.returnKey, in: hosted)
            #expect(!controller.expandedRuns.contains(lines.joins[0].id))
            // ↓ at the newest stays there.
            try await press(.end, in: hosted)
            try await press(.down, in: hosted)
            #expect(hosted.selectedID == .line(lines.newest.id))
        }

        @Test func homeEndAndPagesMoveAndKeepTheSelectionInView() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            try await focusMessages(hosted)
            let controller = try #require(hosted.controller)
            let items = controller.displayCache.items
            let newest = try #require(MessageSelection.newest(in: items))
            try await press(.pageUp, in: hosted, settling: 300)
            let afterPage = try #require(controller.selectedItem?.index)
            // A page: more than one row, fewer than all of them.
            let moved = (afterPage..<newest).count(where: { MessageSelection.isSelectable(items[$0]) })
            #expect(moved > 3 && moved < 40, "moved \(moved) rows")
            #expect(controller.selectedRowView != nil)
            #expect(try await comesIntoViewWhole(controller), "\(String(describing: controller.selectedRowScrollDistance()))")
            // The first page goes to the row at the top of the view, which
            // may already be whole on screen; the next one turns the page.
            // Off the bottom, the list no longer follows new lines.
            try await press(.pageUp, in: hosted, settling: 300)
            #expect(try await comesIntoViewWhole(controller), "\(String(describing: controller.selectedRowScrollDistance()))")
            #expect(!controller.isPinnedToBottom)
            try await press(.home, in: hosted, settling: 500)
            let oldest = try #require(MessageSelection.oldest(in: items))
            #expect(controller.selectedItem?.index == oldest)
            #expect(controller.selectedRowView != nil)
            #expect(try await comesIntoViewWhole(controller), "\(String(describing: controller.selectedRowScrollDistance()))")
            try await press(.down, in: hosted)
            #expect(controller.selectedItem?.index == MessageSelection.step(from: oldest, by: 1, in: items))
            try await press(.pageDown, in: hosted, settling: 300)
            #expect(controller.selectedRowView != nil)
            #expect(try await comesIntoViewWhole(controller), "\(String(describing: controller.selectedRowScrollDistance()))")
            try await press(.end, in: hosted, settling: 600)
            #expect(hosted.selectedID == .line(hosted.lines.newest.id))
            #expect(controller.isPinnedToBottom)
            #expect(try await comesIntoViewWhole(controller), "\(String(describing: controller.selectedRowScrollDistance()))")
        }

        /// A run of joins just above the top of the list comes into view
        /// whole when the selection reaches it, and so does each message
        /// on the way, going up and coming back down.
        @Test func rowsComeIntoViewWholeOneAtATime() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            try await focusMessages(hosted)
            let controller = try #require(hosted.controller)
            let run = DisplayItemID.membershipRun(hosted.lines.earlyJoins[0].id)
            var presses = 0
            while hosted.selectedID != run, presses < 140 {
                try await press(.up, in: hosted, settling: 40)
                presses += 1
                let whole = try await comesIntoViewWhole(controller)
                #expect(whole, "press \(presses): \(String(describing: controller.selectedRowScrollDistance()))")
            }
            #expect(hosted.selectedID == run)
            let runWhole = try await comesIntoViewWhole(controller)
            #expect(runWhole, "\(String(describing: controller.selectedRowScrollDistance()))")
            // Back down past it, then up onto it again.
            for _ in 0..<10 { try await press(.down, in: hosted, settling: 80) }
            let downWhole = try await comesIntoViewWhole(controller)
            #expect(downWhole, "\(String(describing: controller.selectedRowScrollDistance()))")
            try await select(run, in: hosted)
            let againWhole = try await comesIntoViewWhole(controller)
            #expect(againWhole, "\(String(describing: controller.selectedRowScrollDistance()))")
        }

        @Test func scrolledUpItSelectsTheLowestMessageInView() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            let composer = try #require(hosted.composer)
            hosted.window.makeFirstResponder(composer)
            try await press(.pageUp, in: hosted, settling: 300)
            try await press(.pageUp, in: hosted, settling: 500)
            let controller = try #require(hosted.controller)
            #expect(!controller.isPinnedToBottom)
            try await focusMessages(hosted)
            let selected = try #require(controller.selectedItem)
            #expect(MessageSelection.isMessage(selected.item))
            // In view, near the bottom of it: nothing in view below it is a message.
            #expect(controller.visibleIDs.contains(selected.item.id))
            let below = controller.visibleIDs.drop { $0 != selected.item.id }.dropFirst()
            let items = controller.displayCache.items
            #expect(below.allSatisfy { id in
                guard let index = MessageSelection.index(of: id, in: items) else { return true }
                return !MessageSelection.isMessage(items[index])
            }, "\(below)")
            #expect(hosted.selectedID != .line(hosted.lines.newest.id))
        }

        // MARK: Acting

        @Test func rRepliesAndGoesToTheMessageBox() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            try await focusMessages(hosted)
            try await press(.up, in: hosted)
            try await press(.r, in: hosted, settling: 300)
            #expect(hosted.uiState.replyTargets[hosted.buffer.id]?.id == hosted.lines.spanish.id)
            #expect(hosted.window.firstResponder === hosted.composer)
            #expect(hosted.uiState.focusedArea == .messageBox)
            // The selection goes with the focus.
            #expect(hosted.selectedID == nil)
        }

        /// Without IRCv3 replies, R answers the usual IRC way: "nick: ".
        @Test func rAddressesTheSenderWithoutIRCv3Replies() async throws {
            let hosted = try await host(replies: false)
            defer { hosted.close() }
            try await focusMessages(hosted)
            try await press(.up, in: hosted)
            try await press(.r, in: hosted, settling: 300)
            #expect(hosted.uiState.replyTargets[hosted.buffer.id] == nil)
            #expect(hosted.composer?.string == "marisol: ")
            #expect(hosted.window.firstResponder === hosted.composer)
            #expect(hosted.uiState.focusedArea == .messageBox)

            // Any message: your own too, after what's already typed.
            let mine = ChatLine(time: Date(), kind: .message, nick: "doug", text: "one of mine", isSelf: true)
            hosted.buffer.insertSorted([mine])
            try await focusMessages(hosted)
            try await press(.r, in: hosted, settling: 300)
            #expect(hosted.composer?.string == "marisol: doug ")
            // Put in as Mention puts a nick in: bold, in its color (#184).
            let nicks = try CompletedNickStyle.nicks(in: #require(hosted.composer?.textStorage))
            #expect(nicks.map(\.nick) == ["marisol", "doug"])
            #expect(nicks.map(\.range) == [NSRange(location: 0, length: 7), NSRange(location: 9, length: 4)])
        }

        @Test func cAndCommandCCopyTheText() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            try await focusMessages(hosted)
            try await press(.c, in: hosted)
            #expect(hosted.pasteboard.string(forType: .string) == "the newest message")
            try await press(.up, in: hosted)
            try await press(.commandC, in: hosted)
            #expect(hosted.pasteboard.string(forType: .string) == hosted.lines.spanish.text)
            // Edit → Copy is on for a message.
            let keyView = try #require(hosted.keyView)
            let copy = NSMenuItem(title: "Copy", action: #selector(MessageKeyView.copy(_:)), keyEquivalent: "c")
            #expect(keyView.validateMenuItem(copy))
            // Not for a run of joins, which has nothing to copy.
            try await press(.up, in: hosted)
            #expect(!keyView.validateMenuItem(copy))
            try await press(.c, in: hosted)
            #expect(hosted.caught.beeps == 1)
        }

        @Test func returnOpensTheLinkOrAMenuOfThem() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            try await focusMessages(hosted)
            // No link: nothing to open.
            try await press(.returnKey, in: hosted)
            #expect(hosted.caught.beeps == 1)
            #expect(hosted.caught.links.isEmpty)
            try await select(.line(hosted.lines.twoLinks.id), in: hosted)
            try await press(.returnKey, in: hosted)
            let menu = try #require(hosted.caught.menus.last)
            #expect(menu.items.map(\.title) == ["https://example.com/two", "https://example.org/three"])
            menu.performActionForItem(at: 1)
            #expect(hosted.caught.links == [URL(string: "https://example.org/three")!])
            try await press(.up, in: hosted)
            try await press(.returnKey, in: hosted)
            #expect(hosted.caught.links.last == URL(string: "https://example.com/one")!)
            #expect(hosted.caught.menus.count == 1)
        }

        @Test func uOpensTheSendersMenu() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            try await focusMessages(hosted)
            try await press(.up, in: hosted)
            try await press(.u, in: hosted)
            let menu = try #require(hosted.caught.menus.last)
            #expect(menu.title == "marisol")
            let items = menu.items.filter { !$0.isSeparatorItem }.map(\.title)
            #expect(Array(items.prefix(3)) == ["Message", "Mention", "Whois"], "\(items)")
            #expect(items.contains("Copy Nick"))
            // Its items work: Mention puts the nick in the message box.
            menu.performActionForItem(at: menu.indexOfItem(withTitle: "Mention"))
            try await settle(hosted, for: 300)
            #expect(hosted.composer?.string == "marisol: ")
            #expect(hosted.window.firstResponder === hosted.composer)
            // Kept as the draft too, so it's what gets sent.
            #expect(hosted.uiState.drafts[hosted.buffer.id] == "marisol: ")
        }

        /// A mention from a user menu while the message box doesn't have
        /// the focus (the messages or the member list do) lands in it. It
        /// used to show for a moment, then vanish.
        @Test func aMentionReachesAMessageBoxWithoutTheFocus() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            hosted.window.makeFirstResponder(nil)
            try await settle(hosted)
            hosted.uiState.mentionRequest = MentionRequest(bufferID: hosted.buffer.id, nick: "kenji")
            try await settle(hosted, for: 600)
            #expect(hosted.composer?.string == "kenji: ")
            #expect(hosted.uiState.drafts[hosted.buffer.id] == "kenji: ")
            #expect(hosted.window.firstResponder === hosted.composer)
        }

        @Test func spaceOpensTheMessagesOwnMenu() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            try await focusMessages(hosted)
            try await press(.up, in: hosted)
            try await press(.space, in: hosted)
            let menu = try #require(hosted.caught.menus.last)
            let items = menu.items.filter { !$0.isSeparatorItem }.map(\.title)
            #expect(Array(items.prefix(2)) == ["Add Reaction", "Reply"], "\(items)")
            for item in ["Translate", "Copy Text", "Copy Nick", "Whois marisol"] {
                #expect(items.contains(item), "\(item): \(items)")
            }
            // The same menu a right-click opens: its items work.
            menu.performActionForItem(at: menu.indexOfItem(withTitle: "Copy Text"))
            #expect(hosted.pasteboard.string(forType: .string) == hosted.lines.spanish.text)
        }

        @Test func tTranslatesAndAgainHides() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            try await focusMessages(hosted)
            try await press(.up, in: hosted)
            let store = hosted.services.translations
            let id = hosted.lines.spanish.id
            try await press(.t, in: hosted)
            #expect(store.state(for: id)?.isShowing == true)
            for _ in 0..<40 {
                if case .translated = store.state(for: id) { break }
                try await Task.sleep(for: .milliseconds(50))
            }
            if case .translated(let text, _) = store.state(for: id) {
                #expect(text == CannedTranslator.demoTranslations[hosted.lines.spanish.text])
            } else {
                Issue.record("not translated: \(String(describing: store.state(for: id)))")
            }
            try await press(.t, in: hosted)
            #expect(store.state(for: id)?.isShowing != true)
            // The newest message is in English already: nothing to do.
            try await press(.down, in: hosted)
            try await press(.t, in: hosted)
            #expect(hosted.caught.beeps == 1)
        }

        @Test func eOpensTheReactionPicker() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            let before = Set(NSApp.windows.map(ObjectIdentifier.init))
            try await focusMessages(hosted)
            try await press(.e, in: hosted, settling: 600)
            let popovers = NSApp.windows.filter { !before.contains(ObjectIdentifier($0)) && $0.isVisible && $0 !== hosted.window }
            #expect(!popovers.isEmpty, "no picker opened")
            let texts = popovers.flatMap { window in
                window.contentView.map { Self.findAll(in: $0) { $0 is NSTextField } } ?? []
            }
            #expect(!texts.isEmpty, "no search field in \(popovers)")
            for window in popovers { window.orderOut(nil) }
        }

        @Test func escAndTypingGoBackToTheMessageBox() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            let composer = try #require(hosted.composer)
            try await focusMessages(hosted)
            try await press(.escape, in: hosted, settling: 300)
            #expect(hosted.window.firstResponder === composer)
            #expect(hosted.uiState.focusedArea == .messageBox)
            #expect(hosted.selectedID == nil)
            try await focusMessages(hosted)
            #expect(hosted.selectedID == .line(hosted.lines.newest.id))
            try await press(.x, in: hosted, settling: 300)
            #expect(hosted.window.firstResponder === composer)
            #expect(composer.string == "x")
        }

        @Test func switchingChannelsKeepsTheFocusOnTheMessages() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            try await focusMessages(hosted)
            let session = try #require(hosted.app.sessions.first)
            let other = try #require(session.buffer(named: "#vela"))
            hosted.app.select(other)
            try await settle(hosted, for: 500)
            let keyView = try #require(hosted.keyView)
            #expect(hosted.window.firstResponder === keyView)
            #expect(hosted.uiState.focusedArea == .messages)
            #expect(keyView.handler?.controller.buffer === other)
            #expect(keyView.handler?.controller.selection != nil)
        }

        // MARK: VoiceOver

        @Test func voiceOverReadsTheSelectionAndOffersItsActions() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            let keyView = try #require(hosted.keyView)
            // Not an element of its own until it has the focus.
            #expect(!keyView.isAccessibilityElement())
            try await focusMessages(hosted)
            try await press(.up, in: hosted)
            #expect(keyView.isAccessibilityElement())
            let value = try #require(keyView.accessibilityValue() as? String)
            #expect(value.hasPrefix("marisol, "), "\(value)")
            #expect(value.contains("¡Qué envidia!"), "\(value)")
            let actions = try #require(keyView.accessibilityCustomActions())
            #expect(actions.map(\.name) == [
                "Reply", "Add Reaction", "Copy Text", "Actions for marisol…", "Translate", "Show Menu",
            ])
            // They do what the keys do.
            let copy = try #require(actions.first { $0.name == "Copy Text" })
            #expect(copy.handler?() == true)
            #expect(hosted.pasteboard.string(forType: .string) == hosted.lines.spanish.text)
            // A run says whether its events show.
            try await press(.up, in: hosted)
            #expect((keyView.accessibilityValue() as? String)?.hasSuffix(", collapsed") == true)
            #expect(keyView.accessibilityCustomActions()?.map(\.name) == ["Show or Hide Events"])
        }

        /// The message's own VoiceOver element (its text) has Add Reaction,
        /// which opens its reaction picker.
        @Test func aMessageOffersAddReactionToVoiceOver() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            try await settle(hosted, for: 300)
            let element = try #require(
                Self.accessibilityElement(in: hosted.window) { $0.hasPrefix("wren, ") && $0.contains("the newest message") },
                "no element for the newest message"
            )
            let actions = Self.customActions(of: element)
            let names = actions.map(\.name)
            #expect(names.contains("Reply"), "\(names)")
            let react = try #require(actions.first { $0.name == "Add Reaction" }, "\(names)")
            let before = Set(NSApp.windows.map(ObjectIdentifier.init))
            _ = react.handler?()
            try await settle(hosted, for: 600)
            let popovers = NSApp.windows.filter { !before.contains(ObjectIdentifier($0)) && $0.isVisible && $0 !== hosted.window }
            #expect(!popovers.isEmpty, "no picker opened")
            for window in popovers { window.orderOut(nil) }
        }

        /// A message is one element, read as one item with its reactions,
        /// its actions most used first; events say what happened first.
        @Test func aMessageIsOneElementReadAsOneItem() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            let newest = hosted.lines.newest
            hosted.buffer.setReaction(msgid: try #require(newest.msgid), nick: "bob", emoji: "👀", active: true)
            try await Self.withAccessibility(hosted) {
                let element = try #require(Self.accessibilityElement(in: hosted.window) { $0.hasPrefix("wren, the newest message") })
                let spoken = try #require(Self.spoken(element))
                #expect(spoken.hasPrefix("wren, the newest message, 1 reaction: 👀 from bob"), "\(spoken)")
                // Its time last (the list shows times).
                #expect(spoken.hasSuffix(MessageAccessibility.spokenTime(newest.time)), "\(spoken)")
                // Nothing inside it for VoiceOver to stop at.
                #expect(Self.children(of: element).isEmpty)
                let names = Self.customActions(of: element).map(\.name)
                #expect(names.first == "Reply", "\(names)")
                #expect(names[1] == "React with 👀", "\(names)")
                let order = ["Reply", "Add Reaction", "Copy Text", "Copy Nick", "Message wren", "Actions for wren…"]
                let positions = order.compactMap { names.firstIndex(of: $0) }
                #expect(positions.count == order.count && positions == positions.sorted(), "\(names)")
                // An event: what happened, then when.
                let mode = try #require(Self.accessibilityElement(in: hosted.window) { $0.hasPrefix("ChanServ sets mode +v fay") })
                #expect(Self.spoken(mode) == "ChanServ sets mode +v fay, \(MessageAccessibility.spokenTime(hosted.lines.mode.time))")
            }
        }

        /// Actions for… on a message opens its sender's menu, as U does
        /// from the keyboard, at the message, which is selected while the
        /// menu is open and not after. (VO-Shift-M opens the message's own
        /// menu: SwiftUI shows the row's context menu for it, a real menu
        /// that a test can't catch.)
        @Test func actionsForTheSenderOpenTheirMenu() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            let controller = try #require(hosted.controller)
            var selectedWhileOpen: DisplayItemID?
            controller.menuPresenter = { [caught = hosted.caught] menu, _, _ in
                selectedWhileOpen = controller.selection?.id
                caught.menus.append(menu)
            }
            try await Self.withAccessibility(hosted) {
                let element = try #require(Self.accessibilityElement(in: hosted.window) { $0.hasPrefix("wren, the newest message") })
                let userMenu = try #require(Self.customActions(of: element).first { $0.name == "Actions for wren…" })
                _ = userMenu.handler?()
                for _ in 0..<40 where hosted.caught.menus.isEmpty { try await Task.sleep(for: .milliseconds(25)) }
                let menu = try #require(hosted.caught.menus.first, "no menu opened")
                #expect(!menu.items.isEmpty)
                #expect(selectedWhileOpen == .line(hosted.lines.newest.id))
                #expect(hosted.selectedID == nil)
            }
        }

        /// The list's Messages and Mentions rotors (and VoiceOver's Links
        /// rotor) go to the rows they're for. Their entries are worked out
        /// when VoiceOver asks, not as the list updates.
        @Test func theListsRotorsGoToTheirMessages() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            let controller = try #require(hosted.controller)
            try await Self.withAccessibility(hosted) {
                var mention = Self.line("yuki", "doug: the build is green", at: hosted.lines.newest.time.addingTimeInterval(30))
                mention.isHighlight = true
                hosted.buffer.insertSorted([mention])
                try await settle(hosted, for: 300)
                #expect(controller.rotorEntriesMade == 0)
                let rotors = try #require(Self.accessibilityRotors(in: hosted.window), "no rotors")
                #expect(Set(rotors.map(\.label)).isSuperset(of: ["Messages", "Mentions"]), "\(rotors.map(\.label))")
                #expect(rotors.contains { $0.type == .link })
                let mentions = try #require(rotors.first { $0.label == "Mentions" })
                let search = NSAccessibilityCustomRotor.SearchParameters()
                search.searchDirection = .previous
                let found = try #require(mentions.itemSearchDelegate?.rotor(mentions, resultFor: search), "no mention found")
                #expect(found.customLabel == "yuki: doug: the build is green")
                // SwiftUI finds the message's element by its line (the
                // entry's id) when VoiceOver goes there.
                #expect(found.itemLoadingToken != nil)
                #expect(controller.rotorEntriesMade > 0)
            }
        }

        /// With the messages' keyboard focus, the rotors move the
        /// selection: VoiceOver lists them, then goes to one.
        @Test func keyboardRotorsMoveTheSelection() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            let keyView = try #require(hosted.keyView)
            #expect(keyView.accessibilityCustomRotors().isEmpty)
            try await focusMessages(hosted)
            let rotors = keyView.accessibilityCustomRotors()
            #expect(rotors.filter { $0.type != .link }.map(\.label) == ["Messages", "Mentions"])
            #expect(rotors.contains { $0.type == .link })
            let links = try #require(rotors.first { $0.type == .link })
            // Back from the newest message: the one with two links.
            let search = NSAccessibilityCustomRotor.SearchParameters()
            search.searchDirection = .previous
            let found = try #require(keyView.rotor(links, resultFor: search))
            #expect(found.customLabel == "bob: example.com/two, example.org/three")
            // Listing it doesn't move the selection; going to it does.
            #expect(hosted.selectedID == .line(hosted.lines.newest.id))
            let token = try #require(found.itemLoadingToken)
            #expect(keyView.accessibilityElement(withToken: token) === keyView)
            #expect(hosted.selectedID == .line(hosted.lines.twoLinks.id))
            // And on from it, as the rotor menu lists them.
            search.currentItem = found
            let before = try #require(keyView.rotor(links, resultFor: search))
            #expect(before.customLabel == "ann: example.com/one")
            search.filterString = "nothing like this"
            #expect(keyView.rotor(links, resultFor: search) == nil)
        }

        // MARK: Accessibility elements

        /// Turns SwiftUI's accessibility on, as a client asking for the
        /// window's elements does, while `body` runs.
        private static func withAccessibility(_ hosted: Hosted, _ body: () async throws -> Void) async throws {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            try await Task.sleep(for: .milliseconds(150))
            hosted.host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(150))
            try await body()
        }

        /// An accessibility attribute of `object`, which may be one of
        /// SwiftUI's own elements (not an `NSAccessibilityProtocol`).
        private static func attribute(_ object: AnyObject, _ name: String) -> Any? {
            guard let object = object as? NSObject else { return nil }
            let selector = NSSelectorFromString(name)
            guard object.responds(to: selector) else { return nil }
            return object.perform(selector)?.takeUnretainedValue()
        }

        /// What VoiceOver reads: the label, or a static text's value.
        private static func spoken(_ object: AnyObject) -> String? {
            (attribute(object, "accessibilityLabel") as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? attribute(object, "accessibilityValue") as? String
        }

        private static func children(of object: AnyObject) -> [AnyObject] {
            ((attribute(object, "accessibilityChildren") as? [Any]) ?? []).map { $0 as AnyObject }
        }

        private static func customActions(of object: AnyObject) -> [NSAccessibilityCustomAction] {
            (attribute(object, "accessibilityCustomActions") as? [NSAccessibilityCustomAction]) ?? []
        }

        /// The first element under `root` whose spoken text matches.
        private static func accessibilityElement(in root: AnyObject, where matches: (String) -> Bool) -> NSObject? {
            if let text = spoken(root), matches(text) { return root as? NSObject }
            for child in children(of: root) {
                if let found = accessibilityElement(in: child, where: matches) { return found }
            }
            return nil
        }

        /// The rotors of the first element under `root` that has any.
        private static func accessibilityRotors(in root: AnyObject) -> [NSAccessibilityCustomRotor]? {
            if let rotors = attribute(root, "accessibilityCustomRotors") as? [NSAccessibilityCustomRotor], !rotors.isEmpty { return rotors }
            for child in children(of: root) {
                if let found = accessibilityRotors(in: child) { return found }
            }
            return nil
        }

        // MARK: The message box

        /// Where the list is shown: the clip view's offset, what the reader
        /// sees. SwiftUI's report of it can be out of step
        /// (`ClipViewSync.shown`).
        private func scrollOffset(_ hosted: Hosted) throws -> CGFloat {
            try #require(shownOffset(hosted))
        }

        private func shownOffset(_ hosted: Hosted) -> CGFloat? {
            hosted.controller?.scrollView?.contentView.bounds.minY
        }

        /// The list shows the newest line at the bottom, nothing under it.
        private static func showsTheBottom(_ controller: MessageListController) -> Bool {
            controller.shownMetrics.map(ScrollPinning.isAtBottom) == true
        }

        /// Whether `condition` comes true within `timeout` of running time
        /// (`RunningDeadline`): a scroll glides for a quarter of a second,
        /// and settles a moment later.
        private func eventually(within timeout: Duration = .seconds(3), _ condition: () throws -> Bool) async rethrows -> Bool {
            try await RunningDeadline.wait(timeout: timeout, until: condition)
        }

        /// A selected row SwiftUI scrolled away from (macOS 26) is found
        /// again by the rows in view: as many average rows from them as it's
        /// away, never past an end.
        @Test func aRowScrolledAwayFromIsFoundByTheRowsInView() {
            let metrics = ScrollMetrics(visibleMinY: 2000, visibleMaxY: 2500, contentHeight: 3000, containerHeight: 500)
            func offset(_ row: Int, _ inView: [Int], _ metrics: ScrollMetrics) -> CGFloat? {
                KeyboardPaging.offset(toRow: row, rowsInView: inView, rows: 100, metrics: metrics)
            }
            #expect(offset(50, [70, 71, 72], metrics) == 1400)
            #expect(offset(75, [70, 71, 72], metrics) == 2090)
            #expect(offset(0, [70, 71, 72], metrics) == 0, "the top")
            #expect(offset(99, [70, 71, 72], metrics) == 2500, "the bottom")
            #expect(offset(71, [70, 71, 72], metrics) == nil, "in view")
            #expect(offset(50, [], metrics) == nil, "nothing to go by")
        }

        /// Page Up and back down from the bottom: a page each way, measured
        /// where the list is shown. On macOS 26, with other list tests
        /// running, SwiftUI reported the list 74 pt short of the bottom the
        /// clip view showed; paging from that report came back 74 pt short,
        /// no longer following the newest line (`ClipViewSync.shown`).
        @Test func pageKeysInTheMessageBoxScrollTheMessages() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            let composer = try #require(hosted.composer)
            hosted.window.makeFirstResponder(composer)
            composer.string = "half a thought"
            let controller = try #require(hosted.controller)
            #expect(controller.isPinnedToBottom)
            let opened = await eventually { Self.showsTheBottom(controller) }
            #expect(opened, "\(String(describing: controller.shownMetrics))")
            let bottom = try scrollOffset(hosted)
            let height = try #require(controller.metrics?.containerHeight)
            // A page, less a little.
            let page = KeyboardPaging.distance(containerHeight: height)
            try await press(.pageUp, in: hosted)
            let pagedUp = try await eventually {
                try abs((bottom - scrollOffset(hosted)) - page) < 2 && controller.scrollDriver == .idle
            }
            #expect(pagedUp, "moved \(bottom - (shownOffset(hosted) ?? .nan)) of \(height)")
            #expect(!controller.isPinnedToBottom)
            #expect(await eventually { controller.showsJumpToPresent })
            // The text and the focus stay.
            #expect(composer.string == "half a thought")
            #expect(hosted.window.firstResponder === composer)
            // Back down to the bottom, following the newest line again.
            try await press(.pageDown, in: hosted)
            let pagedDown = try await eventually {
                try controller.isPinnedToBottom && abs(scrollOffset(hosted) - bottom) < 2
            }
            #expect(pagedDown, "at \(String(describing: shownOffset(hosted))), bottom \(bottom), pinned \(controller.isPinnedToBottom)")
            try await press(.home, in: hosted)
            let top = try await eventually { try scrollOffset(hosted) < 600 }
            #expect(top, "at \(String(describing: shownOffset(hosted)))")
            try await press(.end, in: hosted)
            let end = await eventually(within: .seconds(5)) { controller.isPinnedToBottom && Self.showsTheBottom(controller) }
            #expect(end, "pinned \(controller.isPinnedToBottom), \(String(describing: controller.shownMetrics))")
        }

        @Test func escWithNothingToCancelJumpsToThePresent() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            let composer = try #require(hosted.composer)
            hosted.window.makeFirstResponder(composer)
            let controller = try #require(hosted.controller)
            try await press(.pageUp, in: hosted, settling: 300)
            try await press(.pageUp, in: hosted)
            let away = await eventually { !controller.isPinnedToBottom && controller.scrollDriver == .idle }
            #expect(away)
            let scrolledTo = try scrollOffset(hosted)
            // A reply to cancel: Esc cancels it, and the list stays.
            hosted.uiState.replyTargets[hosted.buffer.id] = hosted.lines.newest
            try await settle(hosted, for: 300)
            try await press(.escape, in: hosted)
            #expect(await eventually { hosted.uiState.replyTargets[hosted.buffer.id] == nil })
            // Given the time a jump would take: the list stays.
            try await settle(hosted, for: 600)
            #expect(!controller.isPinnedToBottom)
            #expect(abs(try scrollOffset(hosted) - scrolledTo) < 2)
            // Nothing left to cancel: back to the newest message.
            try await press(.escape, in: hosted)
            let present = await eventually(within: .seconds(5)) { controller.isPinnedToBottom && Self.showsTheBottom(controller) }
            #expect(present, "pinned \(controller.isPinnedToBottom), \(String(describing: controller.shownMetrics))")
            #expect(hosted.window.firstResponder === composer)
        }

        // MARK: Hidden messages

        private func item(_ line: ChatLine, in controller: MessageListController) -> LineItem? {
            controller.displayCache.items.lazy.compactMap { item -> LineItem? in
                if case .line(let lineItem) = item, lineItem.line.id == line.id { return lineItem }
                return nil
            }.first
        }

        /// A message that says a hidden word is one line until Return
        /// opens it; VoiceOver hears who it's from, never what it says.
        @Test func returnOpensAHiddenMessage() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            hosted.app.addHiddenWord("ENVIDIA")
            try await settle(hosted, for: 300)
            let controller = try #require(hosted.controller)
            let spanish = hosted.lines.spanish
            #expect(item(spanish, in: controller)?.isHidden == true)
            try await focusMessages(hosted)
            try await press(.up, in: hosted)
            #expect(hosted.selectedID == .line(spanish.id))
            let keyView = try #require(hosted.keyView)
            #expect(keyView.accessibilityValue() as? String == "Hidden message from marisol, collapsed")
            #expect(keyView.accessibilityCustomActions()?.map(\.name) == ["Show Message", "Actions for marisol…"])
            // Nothing to copy while it's hidden.
            try await press(.c, in: hosted)
            #expect(hosted.caught.beeps == 1)
            try await press(.returnKey, in: hosted)
            #expect(controller.revealedLines.contains(spanish.id))
            #expect((keyView.accessibilityValue() as? String)?.contains("¡Qué envidia!") == true)
            #expect(hosted.caught.menus.isEmpty && hosted.caught.links.isEmpty)
        }

        @Test func spaceOpensAHiddenMessageRatherThanItsMenu() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            // With Reduce Motion, the hidden row is swapped for the message
            // at once: the outgoing row's anchor used to check in last, then
            // leave the window, so Space found no row to open a menu at.
            hosted.app.settings[.accessibilityReduceMotion] = .on
            hosted.app.addHiddenWord("newest message")
            try await settle(hosted, for: 300)
            let controller = try #require(hosted.controller)
            try await focusMessages(hosted)
            #expect(hosted.selectedID == .line(hosted.lines.newest.id))
            try await press(.space, in: hosted)
            #expect(await eventually { controller.revealedLines.contains(hosted.lines.newest.id) })
            #expect(hosted.caught.menus.isEmpty)
            // Open, Space shows its menu again, with Report and Hide. The
            // revealed row lays out again first: on a busy machine (CI's
            // runner) the menu comes later than a fixed pause.
            try await press(.space, in: hosted)
            #expect(await eventually { !hosted.caught.menus.isEmpty })
            let titles = try #require(hosted.caught.menus.last).items.map(\.title)
            for title in ["Report Message…", "Hide Messages Like This…", "Ignore wren"] {
                #expect(titles.contains(title), "\(title): \(titles)")
            }
        }

        @Test func ignoringTheSenderTakesTheirMessagesOutAtOnce() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            let session = try #require(hosted.app.sessions.first)
            let controller = try #require(hosted.controller)
            #expect(item(hosted.lines.newest, in: controller) != nil)
            session.perform(.ignore, on: [session.userMenuTarget(nick: "wren", in: hosted.buffer)], in: hosted.buffer)
            try await settle(hosted, for: 300)
            #expect(item(hosted.lines.newest, in: controller) == nil)
            #expect(item(hosted.lines.spanish, in: controller) != nil)
            session.perform(.unignore, on: [session.userMenuTarget(nick: "wren", in: hosted.buffer)], in: hosted.buffer)
            try await settle(hosted, for: 300)
            #expect(item(hosted.lines.newest, in: controller) != nil)
        }
    }
}
