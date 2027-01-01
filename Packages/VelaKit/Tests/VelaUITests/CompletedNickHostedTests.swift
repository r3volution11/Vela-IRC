// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Testing
import VelaTestKit
import VelaTheme
@testable import VelaCore
@testable import VelaUI

extension LinkSelectionTests {
    /// A nick completed with Tab, or put in with Mention, shows bold, in
    /// the color the message list gives that person (#184), in the main
    /// window's message box, with keys sent as AppKit delivers them. Only
    /// how it looks: what's sent, saved and recalled is plain. In the
    /// serialized `LinkSelectionTests` with the other suites that use
    /// offscreen windows.
    @MainActor
    @Suite("Completed nicks in the message box, hosted", .serialized)
    struct CompletedNickHostedTests {
        @Test func tabShowsTheNickBoldInItsColor() async throws {
            let (hosted, view) = try await hostMessageBox()
            defer { hosted.close() }

            try await hosted.press(.text("wr"))
            try await hosted.press(.tab)
            #expect(view.string == "wren: ")
            try expectNick("wren", at: NSRange(location: 0, length: 4), in: view, hosted: hosted)
            try expectPlain(NSRange(location: 4, length: 2), in: view, hosted: hosted)
            #expect(view.typingAttributes[CompletedNickStyle.nickKey] == nil, "what's typed next is plain")

            try await hosted.press(.text("hi"))
            #expect(view.string == "wren: hi")
            try expectNick("wren", at: NSRange(location: 0, length: 4), in: view, hosted: hosted)
            try expectPlain(NSRange(location: 4, length: 4), in: view, hosted: hosted)
            #expect(view.accessibilityValue() as? String == "wren: hi", "VoiceOver reads the text as it is")
        }

        @Test func tabAgainRestylesToTheNextNick() async throws {
            let (hosted, view) = try await hostMessageBox { app in
                let buffer = app.sessions.first { $0.displayName == "Libera.Chat" }?.buffer(named: "#vela")
                buffer?.setMember(Member(nick: "wrenna", prefixes: "", userHost: "wrenna@user/wrenna"), forKey: "wrenna")
            }
            defer { hosted.close() }

            try await hosted.press(.text("wr"))
            try await hosted.press(.tab)
            #expect(view.string == "wren: ", "wren spoke last")
            try await hosted.press(.tab)
            #expect(view.string == "wrenna: ")
            try expectNick("wrenna", at: NSRange(location: 0, length: 6), in: view, hosted: hosted)
            try expectPlain(NSRange(location: 6, length: 2), in: view, hosted: hosted)
            try await hosted.press(.tab)
            #expect(view.string == "wren: ", "and round again")
            try expectNick("wren", at: NSRange(location: 0, length: 4), in: view, hosted: hosted)
            try expectPlain(NSRange(location: 4, length: 2), in: view, hosted: hosted)
        }

        /// Just after connecting again, before the server lists who's here,
        /// Tab found nobody (#296).
        @Test func beforeTheMemberListIsKnownTabCompletesThoseWhoSpoke() async throws {
            let (hosted, view) = try await hostMessageBox { app in
                app.sessions.first { $0.displayName == "Libera.Chat" }?.buffer(named: "#vela")?.removeAllMembers()
            }
            defer { hosted.close() }

            try await hosted.press(.text("wr"))
            try await hosted.press(.tab)
            #expect(view.string == "wren: ")
        }

        @Test func editingTheNickMakesItPlain() async throws {
            let (hosted, view) = try await hostMessageBox()
            defer { hosted.close() }

            try await hosted.press(.text("wr"))
            try await hosted.press(.tab)
            // Into the middle of it: "wre|n: ".
            for _ in 0..<3 { try await hosted.press(.left) }
            try await hosted.press(.text("x"))
            #expect(view.string == "wrexn: ")
            try expectPlain(NSRange(location: 0, length: 7), in: view, hosted: hosted)
        }

        @Test func typingRightAfterTheNickLeavesItBold() async throws {
            let (hosted, view) = try await hostMessageBox()
            defer { hosted.close() }

            try await hosted.press(.text("hey wr"))
            try await hosted.press(.tab)
            #expect(view.string == "hey wren ")
            // Back over the space, right after the nick.
            try await hosted.press(.left)
            try await hosted.press(.text("s"))
            #expect(view.string == "hey wrens ")
            try expectNick("wren", at: NSRange(location: 4, length: 4), in: view, hosted: hosted)
            try expectPlain(NSRange(location: 8, length: 2), in: view, hosted: hosted)
        }

        @Test func undoAndRedoKeepTheLookWithTheText() async throws {
            let (hosted, view) = try await hostMessageBox()
            defer { hosted.close() }

            try await hosted.press(.text("wr"))
            try await hosted.press(.tab)
            let undo = try #require(view.undoManager)
            #expect(undo.canUndo)
            undo.undo()
            try await hosted.settle()
            #expect(view.string != "wren: ", "the completion is undone: \"\(view.string)\"")
            #expect(CompletedNickStyle.nicks(in: try #require(view.textStorage)).isEmpty)
            undo.redo()
            try await hosted.settle()
            #expect(view.string == "wren: ")
            try expectNick("wren", at: NSRange(location: 0, length: 4), in: view, hosted: hosted)
        }

        @Test func whatsSentSavedAndRecalledIsPlain() async throws {
            let (hosted, view) = try await hostMessageBox()
            defer { hosted.close() }
            let buffer = try #require(try hosted.session("Libera.Chat").buffer(named: "#vela"))

            try await hosted.press(.text("wr"))
            try await hosted.press(.tab)
            try await hosted.press(.text("hello"))
            #expect(hosted.uiState.drafts[buffer.id] == "wren: hello", "the draft is the plain text")
            try await hosted.press(.return)

            let sent = await RunningDeadline.wait(timeout: .seconds(30)) {
                buffer.lines.last(where: \.isSelf)?.text == "wren: hello"
            }
            #expect(sent, "sent as typed: \(buffer.lines.last(where: \.isSelf)?.text ?? "nothing")")
            let text = buffer.lines.last(where: \.isSelf)?.text ?? ""
            #expect(!text.unicodeScalars.contains { Self.formattingCodes.contains($0.value) }, "no IRC formatting added")
            let cleared = await RunningDeadline.wait(timeout: .seconds(30)) { view.string.isEmpty }
            #expect(cleared)

            // ↑ brings it back as it was sent: plain.
            try await hosted.press(.up)
            #expect(view.string == "wren: hello")
            try expectPlain(NSRange(location: 0, length: 11), in: view, hosted: hosted)
        }

        @Test func copyingIsPlainText() async throws {
            let (hosted, view) = try await hostMessageBox()
            defer { hosted.close() }

            try await hosted.press(.text("wr"))
            try await hosted.press(.tab)
            view.selectAll(nil)
            let types = view.writablePasteboardTypes
            #expect(!types.contains(.rtf) && !types.contains(.rtfd), "plain text only: \(types)")
            let pasteboard = NSPasteboard(name: NSPasteboard.Name("vela.test.\(UUID().uuidString)"))
            defer { pasteboard.releaseGlobally() }
            #expect(view.writeSelection(to: pasteboard, types: view.writablePasteboardTypes))
            #expect(pasteboard.string(forType: .string) == "wren: ")
            #expect(pasteboard.data(forType: .rtf) == nil)
        }

        @Test func withNickColorsOffTheNickIsStillBold() async throws {
            let (hosted, view) = try await hostMessageBox { $0.settings[.chatColorNicks] = false }
            defer { hosted.close() }

            try await hosted.press(.text("wr"))
            try await hosted.press(.tab)
            #expect(view.string == "wren: ")
            let storage = try #require(view.textStorage)
            let font = try #require(storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
            #expect(NSFontManager.shared.traits(of: font).contains(.boldFontMask))
            let color = storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
            #expect(color == theme(hosted).color(ThemeKey.inputForeground).platformColor, "in the message box's own color")
        }

        @Test func commandsChannelsAndEmojiStayPlain() async throws {
            let (hosted, view) = try await hostMessageBox()
            defer { hosted.close() }

            try await hosted.press(.text("/jo"))
            try await hosted.press(.tab)
            try await hosted.press(.text("#ve"))
            try await hosted.press(.tab)
            #expect(view.string.hasPrefix("/join #vela"), "\(view.string)")
            #expect(CompletedNickStyle.nicks(in: try #require(view.textStorage)).isEmpty)
        }

        @Test func aNewThemeRecolorsTheNick() async throws {
            let (hosted, view) = try await hostMessageBox {
                $0.settings[.appearanceSwitching] = .fixed
                $0.settings[.appearanceTheme] = ThemeSettings.defaultDarkTheme
            }
            defer { hosted.close() }
            hosted.themeStore.reload()
            try await hosted.settle()

            try await hosted.press(.text("wr"))
            try await hosted.press(.tab)
            let before = theme(hosted).id
            try expectNick("wren", at: NSRange(location: 0, length: 4), in: view, hosted: hosted)
            hosted.app.settings[.appearanceTheme] = ThemeSettings.defaultLightTheme
            let switched = await RunningDeadline.wait(timeout: .seconds(30)) {
                guard theme(hosted).id != before, let expected = nickColor("wren", hosted: hosted) else { return false }
                return view.textStorage?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor == expected
            }
            #expect(switched, "the nick takes the new theme's color for wren: \(before) → \(theme(hosted).id)")
            try expectNick("wren", at: NSRange(location: 0, length: 4), in: view, hosted: hosted)
            try expectPlain(NSRange(location: 4, length: 2), in: view, hosted: hosted)
        }

        // MARK: Mention

        // Mention in a person's menu (the member list, a nick in a message,
        // a message's menu, U on a message: all `UserMenuActions`) puts the
        // nick in with the same look.

        @Test func mentionShowsTheNickBoldInItsColor() async throws {
            let (hosted, view) = try await hostMessageBox()
            defer { hosted.close() }

            try await mention("wren", in: hosted, expecting: "wren: ", view: view)
            try expectNick("wren", at: NSRange(location: 0, length: 4), in: view, hosted: hosted)
            try expectPlain(NSRange(location: 4, length: 2), in: view, hosted: hosted)
            #expect(view.typingAttributes[CompletedNickStyle.nickKey] == nil, "what's typed next is plain")

            try await hosted.press(.text("hi"))
            #expect(view.string == "wren: hi")
            try expectNick("wren", at: NSRange(location: 0, length: 4), in: view, hosted: hosted)
            try expectPlain(NSRange(location: 4, length: 4), in: view, hosted: hosted)
            #expect(view.accessibilityValue() as? String == "wren: hi", "VoiceOver reads the text as it is")
        }

        @Test func aMentionAfterTextStylesOnlyTheNick() async throws {
            let (hosted, view) = try await hostMessageBox()
            defer { hosted.close() }

            // After a word, " wren "; after a space, "kenji ".
            try await hosted.press(.text("thanks"))
            try await mention("wren", in: hosted, expecting: "thanks wren ", view: view)
            try await mention("kenji", in: hosted, expecting: "thanks wren kenji ", view: view)
            try expectPlain(NSRange(location: 0, length: 7), in: view, hosted: hosted)
            try expectNick("wren", at: NSRange(location: 7, length: 4), in: view, hosted: hosted)
            try expectPlain(NSRange(location: 11, length: 1), in: view, hosted: hosted)
            try expectNick("kenji", at: NSRange(location: 12, length: 5), in: view, hosted: hosted)
            try expectPlain(NSRange(location: 17, length: 1), in: view, hosted: hosted)
        }

        @Test func editingAMentionedNickMakesItPlain() async throws {
            let (hosted, view) = try await hostMessageBox()
            defer { hosted.close() }

            try await mention("wren", in: hosted, expecting: "wren: ", view: view)
            // Into the middle of it: "wre|n: ".
            for _ in 0..<3 { try await hosted.press(.left) }
            try await hosted.press(.text("x"))
            #expect(view.string == "wrexn: ")
            try expectPlain(NSRange(location: 0, length: 7), in: view, hosted: hosted)
        }

        @Test func undoAndRedoKeepAMentionsLookWithTheText() async throws {
            let (hosted, view) = try await hostMessageBox()
            defer { hosted.close() }

            try await mention("wren", in: hosted, expecting: "wren: ", view: view)
            let undo = try #require(view.undoManager)
            #expect(undo.canUndo)
            undo.undo()
            try await hosted.settle()
            #expect(view.string.isEmpty, "the mention is undone: \"\(view.string)\"")
            #expect(CompletedNickStyle.nicks(in: try #require(view.textStorage)).isEmpty)
            undo.redo()
            try await hosted.settle()
            #expect(view.string == "wren: ")
            try expectNick("wren", at: NSRange(location: 0, length: 4), in: view, hosted: hosted)
            try expectPlain(NSRange(location: 4, length: 2), in: view, hosted: hosted)
        }

        @Test func whatsSentAfterAMentionIsPlain() async throws {
            let (hosted, view) = try await hostMessageBox()
            defer { hosted.close() }
            let buffer = try #require(try hosted.session("Libera.Chat").buffer(named: "#vela"))

            try await mention("wren", in: hosted, expecting: "wren: ", view: view)
            try await hosted.press(.text("hello"))
            #expect(hosted.uiState.drafts[buffer.id] == "wren: hello", "the draft is the plain text")
            try await hosted.press(.return)

            let sent = await RunningDeadline.wait(timeout: .seconds(30)) {
                buffer.lines.last(where: \.isSelf)?.text == "wren: hello"
            }
            #expect(sent, "sent as typed: \(buffer.lines.last(where: \.isSelf)?.text ?? "nothing")")
            let text = buffer.lines.last(where: \.isSelf)?.text ?? ""
            #expect(!text.unicodeScalars.contains { Self.formattingCodes.contains($0.value) }, "no IRC formatting added")
            let cleared = await RunningDeadline.wait(timeout: .seconds(30)) { view.string.isEmpty }
            #expect(cleared)

            // ↑ brings it back as it was sent: plain.
            try await hosted.press(.up)
            #expect(view.string == "wren: hello")
            try expectPlain(NSRange(location: 0, length: 11), in: view, hosted: hosted)
        }

        @Test func withNickColorsOffAMentionIsStillBold() async throws {
            let (hosted, view) = try await hostMessageBox { $0.settings[.chatColorNicks] = false }
            defer { hosted.close() }

            try await mention("wren", in: hosted, expecting: "wren: ", view: view)
            let storage = try #require(view.textStorage)
            #expect(storage.attribute(CompletedNickStyle.nickKey, at: 0, effectiveRange: nil) as? String == "wren")
            let font = try #require(storage.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
            #expect(NSFontManager.shared.traits(of: font).contains(.boldFontMask))
            let color = storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
            #expect(color == theme(hosted).color(ThemeKey.inputForeground).platformColor, "in the message box's own color")
        }

        // MARK: Helpers

        /// Mention in `nick`'s menu in #vela, as the menus run it, and the
        /// message box's text once it's in.
        private func mention(_ nick: String, in hosted: KeyboardHostedWindow, expecting text: String, view: ComposerNSTextView) async throws {
            let session = try hosted.session("Libera.Chat")
            let buffer = try #require(session.buffer(named: "#vela"))
            let actions = UserMenuActions(app: hosted.app, uiState: hosted.uiState, session: session, buffer: buffer)
            actions.perform(.mention, on: [actions.target(nick: nick)])
            let landed = await RunningDeadline.wait(timeout: .seconds(30)) { view.string == text }
            #expect(landed, "\"\(view.string)\", not \"\(text)\"")
            try await hosted.settle()
        }

        /// The C0 codes IRC formats text with: bold, color, hex color,
        /// reset, reverse, italic, underline, strikethrough, monospace.
        private static let formattingCodes: Set<UInt32> = [0x02, 0x03, 0x04, 0x0F, 0x16, 0x1D, 0x1F, 0x1E, 0x11]

        /// The main window with #vela's message box focused.
        private func hostMessageBox(configure: (AppModel) -> Void = { _ in }) async throws -> (KeyboardHostedWindow, ComposerNSTextView) {
            let hosted = try await KeyboardHostedWindow.show(configure: configure)
            #expect(try await hosted.waitForMessageBox())
            let view = try #require(hosted.window.firstResponder as? ComposerNSTextView)
            // Nothing but what the test types (no spelling guesses: #64).
            view.isContinuousSpellCheckingEnabled = false
            view.isAutomaticSpellingCorrectionEnabled = false
            return (hosted, view)
        }

        /// The theme the window draws with, nick shades as the app sets them.
        private func theme(_ hosted: KeyboardHostedWindow) -> ResolvedTheme {
            var theme = hosted.themeStore.current
            theme.usesNickShades = hosted.app.settings[.chatNickColorSource] == .themeAndShades
            return theme
        }

        /// `nick`'s color in #vela's message list.
        private func nickColor(_ nick: String, hosted: KeyboardHostedWindow) -> NSColor? {
            let buffer = try? hosted.session("Libera.Chat").buffer(named: "#vela")
            let colorNicks = hosted.app.settings[.chatColorNicks]
            return theme(hosted).nickDisplayThemeColor(nick, isSelf: false, colorNicks: colorNicks, in: buffer)?.platformColor
        }

        private func expectNick(_ nick: String, at range: NSRange, in view: ComposerNSTextView, hosted: KeyboardHostedWindow) throws {
            let storage = try #require(view.textStorage)
            var run = NSRange()
            let value = storage.attribute(CompletedNickStyle.nickKey, at: range.location, longestEffectiveRange: &run, in: NSRange(location: 0, length: storage.length))
            #expect(value as? String == nick)
            #expect(run == range, "just the nick: \(run) in \"\(storage.string)\"")
            let font = try #require(storage.attribute(.font, at: range.location, effectiveRange: nil) as? NSFont)
            #expect(NSFontManager.shared.traits(of: font).contains(.boldFontMask), "bold: \(font)")
            #expect(font.pointSize == view.font?.pointSize)
            let color = storage.attribute(.foregroundColor, at: range.location, effectiveRange: nil) as? NSColor
            #expect(color != nil && color == nickColor(nick, hosted: hosted), "the list's color for \(nick): \(String(describing: color))")
        }

        private func expectPlain(_ range: NSRange, in view: ComposerNSTextView, hosted: KeyboardHostedWindow) throws {
            let storage = try #require(view.textStorage)
            let plainColor = theme(hosted).color(ThemeKey.inputForeground).platformColor
            for location in range.location..<NSMaxRange(range) {
                #expect(storage.attribute(CompletedNickStyle.nickKey, at: location, effectiveRange: nil) == nil, "plain at \(location)")
                let font = storage.attribute(.font, at: location, effectiveRange: nil) as? NSFont
                #expect(font.map { !NSFontManager.shared.traits(of: $0).contains(.boldFontMask) } ?? true, "not bold at \(location)")
                #expect(storage.attribute(.foregroundColor, at: location, effectiveRange: nil) as? NSColor == plainColor, "the box's color at \(location)")
            }
        }
    }
}
