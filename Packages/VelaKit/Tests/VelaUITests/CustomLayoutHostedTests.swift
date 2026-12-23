// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore
import VelaTestKit
@testable import VelaUI

extension LinkSelectionTests {
    /// The custom layout (`chat.layout` custom) in the hosted main window:
    /// #vela's messages draw in their format, a format on one line keeps
    /// rows one line tall, a format with a problem still draws (Name
    /// Above's), and the format editor's buttons edit the template and say
    /// what's wrong. Nested in the serialized `LinkSelectionTests` with the
    /// other suites that use offscreen windows.
    @MainActor
    @Suite("Custom layout, hosted", .serialized)
    struct CustomLayoutHostedTests {
        /// #vela's mention of you, near the bottom of the demo.
        private static let mention = "doug: can you review the sidebar rail PR when you get a sec?"
        /// #vela's action.
        private static let action = "reads the release notes"

        private func show(_ configure: @escaping (SettingsStore) -> Void) async throws -> KeyboardHostedWindow {
            try await KeyboardHostedWindow.show(configure: { app in configure(app.settings) })
        }

        /// #vela's message just after the mention.
        private static let next = "on it 👍"

        /// A message as drawn: its text (with the format's text on its
        /// line), and where its text's top is in the window.
        private struct Drawn {
            var text: String
            var top: CGFloat
            var height: CGFloat
        }

        private func currentlyDrawn(_ message: String, in hosted: KeyboardHostedWindow) -> Drawn? {
            hosted.window.contentView?.layoutSubtreeIfNeeded()
            let regions = KeyboardHostedWindow.findAll(in: hosted.host) { $0 is LinkPointerRegionView }.compactMap { $0 as? LinkPointerRegionView }
            return regions.lazy.compactMap { region -> Drawn? in
                guard let text = region.words?.text, text.hasSuffix(message) else { return nil }
                let frame = region.convert(region.bounds, to: nil)
                return Drawn(text: text, top: frame.maxY, height: frame.height)
            }.first
        }

        /// `message` once it's drawn.
        private func drawn(_ message: String, in hosted: KeyboardHostedWindow) async -> Drawn? {
            var found: Drawn?
            _ = await RunningDeadline.wait(timeout: .seconds(20), every: .milliseconds(100)) {
                found = currentlyDrawn(message, in: hosted)
                return found != nil
            }
            return found
        }

        /// The mention and the message after it, and the distance from one's
        /// text to the next's.
        private func mentionAndNext(in hosted: KeyboardHostedWindow) async throws -> (mention: Drawn, next: Drawn, gap: CGFloat) {
            let mention = try #require(await drawn(Self.mention, in: hosted), "the mention")
            let next = try #require(await drawn(Self.next, in: hosted), "the message after it")
            return (mention, next, mention.top - next.top)
        }

        @Test func eachMessageDrawsInItsFormat() async throws {
            let classic = try await show { $0[.chatLayout] = .classic }
            let inClassic = try await mentionAndNext(in: classic)
            classic.close()
            let custom = try await show { $0[.chatLayout] = .custom }
            defer { custom.close() }
            let inCustom = try await mentionAndNext(in: custom)
            let action = try #require(await drawn(Self.action, in: custom), "the action")

            #expect(inClassic.mention.text.hasPrefix("<wren> doug:"), "\(inClassic.mention.text)")
            // Name Above: `<wren> [time]` on a line of its own, above the
            // message, so the message's text is the message alone…
            #expect(inCustom.mention.text == Self.mention)
            #expect(inCustom.next.text == Self.next)
            #expect(action.text == Self.action)
            // …and each message is a line taller than classic's.
            #expect(inCustom.gap > inClassic.gap + inClassic.mention.height * 0.6,
                    "\(inCustom.gap) between messages, against classic's \(inClassic.gap)")
        }

        /// A format on one line keeps rows one line tall.
        @Test func oneLineFormatsStayOneLine() async throws {
            let classic = try await show { $0[.chatLayout] = .classic }
            let inClassic = try await mentionAndNext(in: classic)
            classic.close()
            let custom = try await show { settings in
                settings[.chatLayout] = .custom
                settings[.chatCustomFormat] = .instantMessage
            }
            defer { custom.close() }
            let inCustom = try await mentionAndNext(in: custom)
            #expect(inCustom.mention.text.hasPrefix("("), "\(inCustom.mention.text)")
            #expect(inCustom.mention.text.hasSuffix(") wren: " + Self.mention), "\(inCustom.mention.text)")
            #expect(abs(inCustom.gap - inClassic.gap) < inClassic.mention.height * 0.4, "\(inCustom.gap) against classic's \(inClassic.gap)")
        }

        /// A template with a problem draws Name Above's, so the list never
        /// breaks; once it's fixed, rows draw it straight away.
        @Test func aBadTemplateFallsBackAndAFixRedraws() async throws {
            let hosted = try await show { settings in
                settings[.chatLayout] = .custom
                settings[.chatCustomFormat] = .custom
                settings[.chatMessageTemplate] = "<b>{nick}"
            }
            defer { hosted.close() }
            let fallen = try #require(await drawn(Self.mention, in: hosted))
            #expect(fallen.text == Self.mention, "Name Above's: the nick on the line above")

            hosted.app.settings[.chatMessageTemplate] = "{nick} » {text}"
            var text = fallen.text
            let redrawn = await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(100)) {
                text = currentlyDrawn(Self.mention, in: hosted)?.text ?? text
                return text == "wren » " + Self.mention
            }
            #expect(redrawn, "\(text)")
        }

        /// `{mode}` and `{account}` in the window, from the demo's members
        /// (wren is logged in with no status; you're #vela's owner), and a
        /// row drawn again when its sender's status changes.
        @Test func modeAndAccountShowEachSendersStatus() async throws {
            let hosted = try await show { settings in
                settings[.chatLayout] = .custom
                settings[.chatCustomFormat] = .custom
                settings[.chatMessageTemplate] = "{mode}{nick} ({account}): {text}"
            }
            defer { hosted.close() }
            let mention = try #require(await drawn(Self.mention, in: hosted))
            #expect(mention.text == "wren (wren): " + Self.mention)
            let next = try #require(await drawn(Self.next, in: hosted))
            #expect(next.text == "~doug (doug): " + Self.next)

            func redraws(to expected: String) async -> (Bool, String) {
                var text = ""
                let done = await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(100)) {
                    text = currentlyDrawn(Self.mention, in: hosted)?.text ?? text
                    return text == expected
                }
                return (done, text)
            }
            // wren is made an operator, then logs out of services.
            let session = try #require(hosted.app.sessions.first { $0.displayName == "Libera.Chat" })
            let vela = try #require(session.buffer(named: "#vela"))
            vela.updateMember(forKey: "wren") { $0.prefixes = "@" }
            let opped = await redraws(to: "@wren (wren): " + Self.mention)
            #expect(opped.0, "\(opped.1)")
            vela.updateMember(forKey: "wren") { $0.account = nil }
            let loggedOut = await redraws(to: "@wren: " + Self.mention)
            #expect(loggedOut.0, "\(loggedOut.1)")
            // VoiceOver says the status in words, never "at".
            #expect(spoken(in: hosted).contains { $0.hasPrefix("wren, operator, " + Self.mention) }, "\(spoken(in: hosted).sorted())")
            #expect(spoken(in: hosted).contains { $0.hasPrefix("You, owner, " + Self.next) && $0.contains("logged in as doug") })
        }

        /// A line said live records its sender's status as it came
        /// (`ChatLine.senderStatus`) and keeps it: when wren is made an
        /// operator, the demo's mention (history, which recorded nothing)
        /// shows her status now, and what she said live stays as it was.
        @Test func aLiveLineKeepsTheStatusItCameWith() async throws {
            let hosted = try await show { settings in
                settings[.chatLayout] = .custom
                settings[.chatCustomFormat] = .custom
                settings[.chatMessageTemplate] = "{mode}{nick} ({account}): {text}"
            }
            defer { hosted.close() }
            let session = try #require(hosted.app.sessions.first { $0.displayName == "Libera.Chat" })
            let vela = try #require(session.buffer(named: "#vela"))
            let said = "said with no status"
            session.handle(.message(IRCMessage(line: "@time=\(IRCTime.format(DemoClock.now)) :wren!wren@user/wren PRIVMSG #vela :\(said)")!, batch: nil))
            #expect(vela.lines.last { $0.text == said }?.senderStatus == "")
            let live = try #require(await drawn(said, in: hosted))
            #expect(live.text == "wren (wren): " + said)

            vela.updateMember(forKey: "wren") { $0.prefixes = "@" }
            var text = ""
            let opped = await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(100)) {
                text = currentlyDrawn(Self.mention, in: hosted)?.text ?? text
                return text == "@wren (wren): " + Self.mention
            }
            #expect(opped, "\(text)")
            #expect(currentlyDrawn(said, in: hosted)?.text == "wren (wren): " + said)
            #expect(spoken(in: hosted).contains { $0.hasPrefix("wren, operator, " + Self.mention) })
            #expect(spoken(in: hosted).contains { $0.hasPrefix("wren, " + said) }, "\(spoken(in: hosted).sorted())")
        }

        /// A nick width in the window: the message's text is drawn on its
        /// own, beside the nick's column, and VoiceOver reads the whole
        /// nick, cut short as it's drawn.
        @Test func aNickWidthKeepsTheWholeNickForVoiceOver() async throws {
            let hosted = try await show { settings in
                settings[.chatLayout] = .custom
                settings[.chatCustomFormat] = .custom
                settings[.chatMessageTemplate] = "<{nick:2}> {text}"
            }
            defer { hosted.close() }
            let mention = try #require(await drawn(Self.mention, in: hosted))
            #expect(mention.text == Self.mention, "the nick is in its column, not the text")
            let said = await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(100)) {
                spoken(in: hosted).contains { $0.hasPrefix("wren, " + Self.mention) }
            }
            #expect(said, "\(spoken(in: hosted).sorted())")
            #expect(!spoken(in: hosted).contains { $0.contains("wr…") })
        }

        // MARK: The editor

        /// Every label, title and value in the window, as VoiceOver finds
        /// them (a menu button's name is its title, an attributed string).
        private func spoken(in hosted: KeyboardHostedWindow) -> Set<String> {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            var texts: Set<String> = []
            func visit(_ object: AnyObject, depth: Int) {
                guard depth < 60 else { return }
                if let label = object.accessibilityLabel?() ?? nil, !label.isEmpty { texts.insert(label) }
                for name in ["accessibilityTitle", "accessibilityValue"] {
                    let selector = NSSelectorFromString(name)
                    guard object.responds(to: selector) else { continue }
                    let value = object.perform(selector)?.takeUnretainedValue()
                    if let text = (value as? NSAttributedString)?.string ?? value as? String, !text.isEmpty { texts.insert(text) }
                }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject, depth: depth + 1) }
            }
            visit(hosted.window, depth: 0)
            return texts
        }

        /// A key equivalent, as AppKit offers one to the window before its
        /// menus: whether something took it.
        private func shortcut(_ characters: String, keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags, in hosted: KeyboardHostedWindow) -> Bool {
            let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: hosted.window.windowNumber, context: nil,
                characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: keyCode
            )!
            return hosted.window.performKeyEquivalent(with: event)
        }

        /// The editor, with the keyboard and VoiceOver: every button has a
        /// name, inserting types into the template, and the line under it
        /// says what's wrong.
        @Test func theEditorsButtonsEditTheTemplate() async throws {
            let hosted = try await KeyboardHostedWindow.show(
                size: CGSize(width: 640, height: 760),
                configure: { app in
                    app.settings[.chatLayout] = .custom
                    app.settings[.chatCustomFormat] = .custom
                    app.settings[.chatMessageTemplate] = "<{nick}> {text}"
                },
                content: { AnyView(MessageFormatEditor()) }
            )
            defer { hosted.close() }
            let texts = spoken(in: hosted)
            for label in ["Message format", "Insert the nick field", "Insert the mode field, the sender's status in the channel",
                          "Insert the account field, the account the sender is logged in to",
                          "Insert the time field", "Insert the text field, where the message goes",
                          "Bold", "Italic", "Underline", "Insert a line break", "Done", "Preview"] {
                #expect(texts.contains(label), "\(label): \(texts.sorted())")
            }
            // The menus: their names are their titles.
            #expect(texts.contains("Insert a theme color"), "\(texts.sorted())")
            #expect(texts.contains("Reset to"), "\(texts.sorted())")
            // The samples read as they're drawn.
            #expect(texts.contains { $0.hasPrefix("<alice> ") }, "\(texts.sorted())")

            // With nothing selected, a field goes at the end.
            try await hosted.click("Insert the nick field")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { hosted.app.settings[.chatMessageTemplate] == "<{nick}> {text}{nick}" },
                    "\(hosted.app.settings[.chatMessageTemplate])")
            // The shortcuts the guide lists: ⌘B puts bold's ** where the
            // cursor is, ⇧⌘Return a line break.
            #expect(shortcut("b", keyCode: 11, [.command], in: hosted))
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { hosted.app.settings[.chatMessageTemplate] == "<{nick}> {text}{nick}****" },
                    "\(hosted.app.settings[.chatMessageTemplate])")
            #expect(shortcut("\r", keyCode: 36, [.shift, .command], in: hosted))
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { hosted.app.settings[.chatMessageTemplate].hasSuffix("<br>**") },
                    "\(hosted.app.settings[.chatMessageTemplate])")
            // The problem line says what's wrong, in words.
            hosted.app.settings[.chatMessageTemplate] = "{nick}"
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) {
                spoken(in: hosted).contains { $0.contains("Add {text}, where the message goes.") }
            }, "\(spoken(in: hosted).sorted())")
            // The samples' status, in words: "<@alice>" reads "operator alice".
            hosted.app.settings[.chatMessageTemplate] = "<{mode}{nick}> ({account}) {text}"
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) {
                spoken(in: hosted).contains { $0.hasPrefix("< operator alice> (alice) has anyone") }
            }, "\(spoken(in: hosted).sorted())")
            #expect(!spoken(in: hosted).contains { $0.contains("<@alice>") })
            // With a nick width, the samples read the long nick whole.
            hosted.app.settings[.chatMessageTemplate] = "<{nick:6}> {text}"
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) {
                spoken(in: hosted).contains { $0.hasPrefix("<a_rather_long_nickname> a longer message") }
            }, "\(spoken(in: hosted).sorted())")
            // A bad width says what's wrong, in words.
            hosted.app.settings[.chatMessageTemplate] = "<{nick:}> {text}"
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) {
                spoken(in: hosted).contains { $0.contains("Give {nick:} a width from 1 to 40, such as {nick:10}.") }
            }, "\(spoken(in: hosted).sorted())")
        }
    }
}
