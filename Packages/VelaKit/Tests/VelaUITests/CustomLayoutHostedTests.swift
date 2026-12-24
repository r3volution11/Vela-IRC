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
    /// Above's), the format editor's buttons edit the template and say
    /// what's wrong, and its Nick width stepper sets the nick's width.
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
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

        // MARK: The nick width

        /// The Nick width stepper, as VoiceOver finds it: the one
        /// incrementor in the editor.
        private func nickWidth(in hosted: KeyboardHostedWindow) -> AnyObject? {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            func find(_ object: AnyObject, depth: Int) -> AnyObject? {
                guard depth < 60 else { return nil }
                if (object.accessibilityRole?() ?? nil) == .incrementor { return object }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] {
                    if let found = find(child as AnyObject, depth: depth + 1) { return found }
                }
                return nil
            }
            return find(hosted.window, depth: 0)
        }

        /// What VoiceOver reads for it: its label, value, hint, and whether
        /// it can be changed.
        private struct Spoken: Equatable {
            var label: String?
            var value: String?
            var hint: String?
            var enabled: Bool
        }

        private func spokenNickWidth(in hosted: KeyboardHostedWindow) -> Spoken? {
            guard let stepper = nickWidth(in: hosted) else { return nil }
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            let value = (stepper as? NSObject)?.perform(NSSelectorFromString("accessibilityValue"))?.takeUnretainedValue()
            return Spoken(
                label: stepper.accessibilityLabel?() ?? nil,
                value: (value as? NSAttributedString)?.string ?? value as? String,
                hint: stepper.accessibilityHelp?() ?? nil,
                enabled: stepper.isAccessibilityEnabled?() ?? false
            )
        }

        /// Every label in the window, each time it's there.
        private func labels(in hosted: KeyboardHostedWindow) -> [String] {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            var labels: [String] = []
            func visit(_ object: AnyObject, depth: Int) {
                guard depth < 60 else { return }
                if let label = object.accessibilityLabel?() ?? nil, !label.isEmpty { labels.append(label) }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject, depth: depth + 1) }
            }
            visit(hosted.window, depth: 0)
            return labels
        }

        /// Steps it as a click on one of its arrows does, through its action
        /// (nothing when it's off, or that way is), and waits for `key`'s
        /// template to be `expected`; with no `expected`, lets it settle.
        ///
        /// Not as VoiceOver does: its increment leaves SwiftUI's stepper
        /// editing until a text field next takes the focus, which then
        /// stops the main run loop. An app's event loop carries on from
        /// that, but a test process ends there, passing, with every test
        /// after it unrun. Vela Dev's live check covers VoiceOver's.
        @discardableResult
        private func step(_ up: Bool, to expected: String? = nil, _ key: SettingKey<String> = .chatMessageTemplate, in hosted: KeyboardHostedWindow) async throws -> Bool {
            let stepper = try #require(KeyboardHostedWindow.findAll(in: hosted.host) { $0 is NSStepper }.first as? NSStepper)
            if stepper.isEnabled {
                // The stepper keeps to its range, so a way it can't go
                // changes nothing, as a click there doesn't.
                stepper.doubleValue += up ? stepper.increment : -stepper.increment
                stepper.sendAction(stepper.action, to: stepper.target)
            }
            guard let expected else {
                try await hosted.settle()
                return true
            }
            return await RunningDeadline.wait(timeout: .seconds(5)) { hosted.app.settings[key] == expected }
        }

        private func reads(_ value: String, enabled: Bool = true, in hosted: KeyboardHostedWindow) async -> Bool {
            await RunningDeadline.wait(timeout: .seconds(5)) {
                let spoken = spokenNickWidth(in: hosted)
                return spoken?.value == value && spoken?.enabled == enabled
            }
        }

        /// The template's field.
        private func templateField(in hosted: KeyboardHostedWindow) -> NSTextField? {
            let fields = KeyboardHostedWindow.findAll(in: hosted.host) { view in
                guard let field = view as? NSTextField else { return false }
                return field.isEditable
            }
            return fields.first as? NSTextField
        }

        /// The long nick's sample in the preview: as tall as its message's
        /// lines, more of them beside a wider column.
        private func longSampleHeight(in hosted: KeyboardHostedWindow) -> CGFloat? {
            hosted.accessibilityFrames().first { $0.key.contains("a longer message, so you can see") }?.value.height
        }

        /// The editor with `message` and `action` for templates.
        private func showEditor(message: String, action: String = "", actsAsKey: Bool = false) async throws -> KeyboardHostedWindow {
            try await KeyboardHostedWindow.show(
                size: CGSize(width: 640, height: 760),
                configure: { app in
                    app.settings[.chatLayout] = .custom
                    app.settings[.chatCustomFormat] = .custom
                    app.settings[.chatMessageTemplate] = message
                    app.settings[.chatActionTemplate] = action
                },
                actsAsKey: actsAsKey,
                content: { AnyView(MessageFormatEditor()) }
            )
        }

        /// The Nick width row: one adjustable element for VoiceOver, named
        /// once, that Tab reaches, and that steps the width in the
        /// template's text (Off, then 10, one at a time to 40, and from 1
        /// to Off), which the preview draws.
        @Test func theNickWidthStepperSetsTheTemplatesWidth() async throws {
            let hosted = try await showEditor(message: "[{time}] <{nick}> {text}")
            defer { hosted.close() }
            let settings = hosted.app.settings

            // One adjustable element, its name read once, and Off.
            let spoken = try #require(spokenNickWidth(in: hosted), "\(labels(in: hosted))")
            #expect(spoken == Spoken(label: "Nick width", value: "Off", hint: "", enabled: true))
            // Adjustable: VoiceOver's swipes up and down are its increment and decrement.
            // (Asked outside #expect: the macro's call on an AnyObject
            // crashes Xcode 27.1's compiler.)
            let element = try #require(nickWidth(in: hosted))
            let increments = element.responds(to: #selector(NSAccessibilityProtocol.accessibilityPerformIncrement))
            let decrements = element.responds(to: #selector(NSAccessibilityProtocol.accessibilityPerformDecrement))
            #expect(increments)
            #expect(decrements)
            #expect(labels(in: hosted).filter { $0.localizedCaseInsensitiveContains("nick width") } == ["Nick width"], "\(labels(in: hosted))")
            #expect(!labels(in: hosted).contains("Off"), "the value is the stepper's, not a text of its own")
            let plainHeight = try #require(longSampleHeight(in: hosted), "the long nick's sample")

            // With keyboard navigation on, Tab from the template reaches it.
            // (Not ↑ and ↓: AppKit sends them on as moveUp(_:) and
            // moveDown(_:) only in the active app's key window.)
            if NSApp.isFullKeyboardAccessEnabled {
                let stepper = try #require(KeyboardHostedWindow.findAll(in: hosted.host) { $0 is NSStepper }.first)
                let field = try #require(templateField(in: hosted))
                hosted.window.makeFirstResponder(field)
                try await hosted.settle()
                try await hosted.press(.tab)
                #expect(hosted.window.firstResponder === stepper, "\(String(describing: hosted.window.firstResponder))")
            }

            // Up from Off starts at 10, then goes one at a time.
            #expect(try await step(true, to: "[{time}] <{nick:10}> {text}", in: hosted), "\(settings[.chatMessageTemplate])")
            #expect(await reads("10 characters", in: hosted), "\(String(describing: spokenNickWidth(in: hosted)))")
            #expect(try await step(true, to: "[{time}] <{nick:11}> {text}", in: hosted), "\(settings[.chatMessageTemplate])")
            #expect(await reads("11 characters", in: hosted))

            // To 40 and no further; the preview's column is that wide, so
            // the long message wraps beside it in more lines.
            settings[.chatMessageTemplate] = "[{time}] <{nick:39}> {text}"
            #expect(await reads("39 characters", in: hosted))
            #expect(try await step(true, to: "[{time}] <{nick:40}> {text}", in: hosted), "\(settings[.chatMessageTemplate])")
            #expect(await reads("40 characters", in: hosted))
            try await step(true, in: hosted)
            #expect(settings[.chatMessageTemplate] == "[{time}] <{nick:40}> {text}", "no further than 40")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { (longSampleHeight(in: hosted) ?? 0) > plainHeight * 1.5 },
                    "\(String(describing: longSampleHeight(in: hosted))) against \(plainHeight) without a width")

            // Down from 1 is Off, and no further.
            settings[.chatMessageTemplate] = "[{time}] <{nick:1}> {text}"
            #expect(await reads("1 character", in: hosted))
            #expect(try await step(false, to: "[{time}] <{nick}> {text}", in: hosted), "\(settings[.chatMessageTemplate])")
            #expect(await reads("Off", in: hosted))
            try await step(false, in: hosted)
            #expect(settings[.chatMessageTemplate] == "[{time}] <{nick}> {text}", "no further than Off")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { longSampleHeight(in: hosted) == plainHeight }, "the column's gone")
        }

        /// Without a nick the row stays, Off, can't be changed and says
        /// why; and it edits only the format that's shown, here the
        /// action's.
        @Test func theNickWidthIsTheShownFormatsAndNeedsANick() async throws {
            let hosted = try await showEditor(message: "[{time}] {text}", action: "* {nick} {text}")
            defer { hosted.close() }
            let settings = hosted.app.settings
            #expect(await reads("Off", enabled: false, in: hosted), "\(String(describing: spokenNickWidth(in: hosted)))")
            #expect(spokenNickWidth(in: hosted)?.hint == "Add {nick} to the format to give it a width.")
            let stepper = try #require(KeyboardHostedWindow.findAll(in: hosted.host) { $0 is NSStepper }.first as? NSControl)
            #expect(!stepper.isEnabled)

            // The action's format, picked above it (which focuses its field).
            let formats = try #require(KeyboardHostedWindow.findAll(in: hosted.host) { $0 is NSSegmentedControl }.first as? NSSegmentedControl)
            formats.selectedSegment = 1
            formats.sendAction(formats.action, to: formats.target)
            #expect(await reads("Off", in: hosted), "the action's: \(String(describing: spokenNickWidth(in: hosted)))")
            #expect(spokenNickWidth(in: hosted)?.hint == "")
            #expect(try await step(true, to: "* {nick:10} {text}", .chatActionTemplate, in: hosted), "\(settings[.chatActionTemplate])")
            #expect(settings[.chatMessageTemplate] == "[{time}] {text}", "the message's is as it was")

            // Its nick gone: it can't be stepped.
            settings[.chatActionTemplate] = "* {text}"
            #expect(await reads("Off", enabled: false, in: hosted))
            try await step(true, in: hosted)
            #expect(settings[.chatActionTemplate] == "* {text}")
        }

        /// A step while the template is being typed in is the field's own
        /// edit: what's typed next goes where the cursor was, and the
        /// field's Undo takes the step back in turn with the typing. With
        /// the stepper focused (Tab), the window's Undo takes it back.
        @Test func aNickWidthStepUndoesWithTheTyping() async throws {
            let hosted = try await showEditor(message: "<{nick}> {text}", actsAsKey: true)
            defer { hosted.close() }
            let settings = hosted.app.settings
            let field = try #require(templateField(in: hosted))
            hosted.window.makeFirstResponder(field)
            try await hosted.settle()
            // The field selects all of it as it takes the focus: → goes to its end.
            try await hosted.press(.right)
            try await hosted.press(.text("ab"))
            #expect(settings[.chatMessageTemplate] == "<{nick}> {text}ab")
            #expect(try await step(true, to: "<{nick:10}> {text}ab", in: hosted), "\(settings[.chatMessageTemplate])")
            try await hosted.press(.text("cd"))
            #expect(settings[.chatMessageTemplate] == "<{nick:10}> {text}abcd", "typed where the cursor was")

            let editor = try #require(hosted.window.firstResponder as? NSTextView)
            let undo = try #require(editor.undoManager)
            #expect(undo.undoActionName == "Typing")
            undo.undo()
            #expect(editor.string == "<{nick:10}> {text}ab")
            #expect(undo.undoActionName == "Nick Width")
            undo.undo()
            #expect(editor.string == "<{nick}> {text}ab")
            undo.redo()
            #expect(editor.string == "<{nick:10}> {text}ab")

            // The stepper focused: the window's Undo.
            let stepper = try #require(KeyboardHostedWindow.findAll(in: hosted.host) { $0 is NSStepper }.first)
            hosted.window.makeFirstResponder(stepper)
            settings[.chatMessageTemplate] = "<{nick}> {text}"
            try await hosted.settle()
            #expect(try await step(true, to: "<{nick:10}> {text}", in: hosted))
            #expect(hosted.window.undoManager?.undoActionName == "Nick Width")
            _ = stepper.tryToPerform(Selector(("undo:")), with: nil)
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { settings[.chatMessageTemplate] == "<{nick}> {text}" }, "\(settings[.chatMessageTemplate])")
            _ = stepper.tryToPerform(Selector(("redo:")), with: nil)
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { settings[.chatMessageTemplate] == "<{nick:10}> {text}" }, "\(settings[.chatMessageTemplate])")
        }
    }
}
