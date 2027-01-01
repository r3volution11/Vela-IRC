// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import ObjectiveC
import Testing
import VelaTestKit
@testable import VelaCore
@testable import VelaUI

extension LinkSelectionTests {
    /// Sending while something is still being composed (#168): a Japanese
    /// or Chinese word not yet confirmed, an accent waiting for its
    /// letter. It's marked text, which isn't the message box's text until
    /// the input method lets go of it, so the message went without it, and
    /// the box, which doesn't take text away from an input method, kept
    /// everything: sent again, it went twice. Now sending takes what's
    /// being composed as typed, sends all of it once, and empties the box.
    /// In the main window, nested in the serialized `LinkSelectionTests`
    /// with the other suites that use offscreen windows.
    @MainActor
    @Suite("Sending while composing, hosted", .serialized)
    struct ComposerMarkedTextTests {
        @Test func returnWhileComposingSendsTheWholeMessageOnce() async throws {
            let (hosted, view) = try await hostComposing("hello ", marked: "wor")
            defer { hosted.close() }

            try await hosted.press(.return)
            try await expectSentOnce("hello wor", hosted: hosted, view: view)
            #expect(!view.hasMarkedText())

            // What's typed next starts a new message, with nothing left
            // of the last one, and goes out on its own.
            try await hosted.press(.text("next"))
            #expect(view.string == "next")
            try await hosted.press(.return)
            try await expectSentOnce("next", hosted: hosted, view: view)
            #expect(try count("hello wor", hosted: hosted) == 1, "the first message isn't sent again")
        }

        @Test func returnSendsWhatsComposedWhenThatsAllThereIs() async throws {
            let (hosted, view) = try await hostComposing("", marked: "konnichiwa")
            defer { hosted.close() }

            try await hosted.press(.return)
            try await expectSentOnce("konnichiwa", hosted: hosted, view: view)
        }

        @Test func theSendButtonWhileComposingSendsTheWholeMessageOnce() async throws {
            let (hosted, view) = try await hostComposing("from the ", marked: "button") {
                $0.settings[.inputShowSendButton] = true
            }
            defer { hosted.close() }

            try await hosted.click("Send message")
            try await expectSentOnce("from the button", hosted: hosted, view: view)
            #expect(!view.hasMarkedText())

            try await hosted.press(.return)
            try await hosted.settle()
            #expect(try count("from the button", hosted: hosted) == 1, "Return after it sends nothing again")
        }

        /// Tab used to be swallowed without a word or a beep while the box
        /// held marked text, and went on being so in that box for as long
        /// as it did (#296). An input method that wants Tab keeps it, so
        /// one that gets here completes what's been typed.
        @Test func tabWhileComposingCompletesTheNick() async throws {
            let (hosted, view) = try await hostComposing("", marked: "wr")
            defer { hosted.close() }

            try await hosted.press(.tab)
            #expect(view.string == "wren: ")
            #expect(!view.hasMarkedText())

            try await hosted.press(.text("hi"))
            try await hosted.press(.return)
            try await expectSentOnce("wren: hi", hosted: hosted, view: view)
        }

        @Test func tabCompletesAWordOnlyPartlyComposed() async throws {
            let (hosted, view) = try await hostComposing("hi w", marked: "r")
            defer { hosted.close() }

            try await hosted.press(.tab)
            #expect(view.string == "hi wren ")
            #expect(!view.hasMarkedText())
        }

        // MARK: Helpers

        /// The main window with `typed` in #vela's message box, and then
        /// `marked` being composed after it, as an input method shows it
        /// (and lets go of it: `ComposingInputMethod`).
        private func hostComposing(
            _ typed: String, marked: String, configure: (AppModel) -> Void = { _ in }
        ) async throws -> (KeyboardHostedWindow, ComposerNSTextView) {
            let hosted = try await KeyboardHostedWindow.show(configure: configure)
            #expect(try await hosted.waitForMessageBox())
            let view = try #require(hosted.window.firstResponder as? ComposerNSTextView)
            ComposingInputMethod.composes(in: view)
            if !typed.isEmpty { try await hosted.press(.text(typed)) }
            view.setMarkedText(
                marked,
                selectedRange: NSRange(location: (marked as NSString).length, length: 0),
                replacementRange: NSRange(location: NSNotFound, length: 0)
            )
            try await hosted.settle()
            #expect(view.hasMarkedText())
            #expect(view.string == typed + marked)
            return (hosted, view)
        }

        private func count(_ text: String, hosted: KeyboardHostedWindow) throws -> Int {
            let buffer = try #require(try hosted.session("Libera.Chat").buffer(named: "#vela"))
            return buffer.lines.filter { $0.isSelf && $0.text == text }.count
        }

        private func expectSentOnce(_ text: String, hosted: KeyboardHostedWindow, view: ComposerNSTextView) async throws {
            let wasSent = await RunningDeadline.wait(timeout: .seconds(30)) { (try? count(text, hosted: hosted)) == 1 }
            let times = try count(text, hosted: hosted)
            let lines = try selfLines(hosted)
            #expect(wasSent, "sent \"\(text)\" \(times) times; your last lines: \(lines)")
            let cleared = await RunningDeadline.wait(timeout: .seconds(30)) { view.string.isEmpty }
            #expect(cleared, "and the message box is empty again: \"\(view.string)\"")
        }

        private func selfLines(_ hosted: KeyboardHostedWindow) throws -> [String] {
            let buffer = try #require(try hosted.session("Libera.Chat").buffer(named: "#vela"))
            return buffer.lines.filter(\.isSelf).suffix(4).map(\.text)
        }
    }
}

/// Stands in for an input method such as Japanese's, in one message box:
/// as the text view takes the word it's composing as typed, the input
/// method puts it in again, as plain text, so the text view reports a
/// change in the middle of a send. Other text views unmark as AppKit does.
@MainActor
private enum ComposingInputMethod {
    static func composes(in view: ComposerNSTextView) {
        install()
        views.insert(ObjectIdentifier(view))
    }

    /// The views it's composing in, read on the main thread, where AppKit
    /// unmarks.
    nonisolated(unsafe) private static var views: Set<ObjectIdentifier> = []
    private static var isInstalled = false

    private static func install() {
        guard !isInstalled else { return }
        isInstalled = true
        let selector = #selector(NSTextView.unmarkText)
        let appKit = unsafeBitCast(class_getMethodImplementation(NSTextView.self, selector), to: UnmarkText.self)
        class_addMethod(ComposerNSTextView.self, selector, imp_implementationWithBlock(unmark(appKit, selector)), "v@:")
    }

    /// What Japanese input did, in a probe: an empty marked text, then the
    /// word inserted.
    nonisolated private static func unmark(_ appKit: @escaping UnmarkText, _ selector: Selector) -> @convention(block) (AnyObject) -> Void {
        { object in
            guard views.contains(ObjectIdentifier(object)) else { return appKit(object, selector) }
            nonisolated(unsafe) let view = object as! NSTextView
            MainActor.assumeIsolated {
                let range = view.markedRange()
                guard range.location != NSNotFound, range.length > 0 else { return }
                let word = (view.string as NSString).substring(with: range)
                let nowhere = NSRange(location: NSNotFound, length: 0)
                view.setMarkedText("", selectedRange: NSRange(location: 0, length: 0), replacementRange: nowhere)
                view.insertText(word, replacementRange: nowhere)
                // And asks where the text is now, for its candidates' window,
                // which lays the window out.
                _ = view.firstRect(forCharacterRange: NSRange(location: range.location, length: 0), actualRange: nil)
                view.window?.layoutIfNeeded()
            }
        }
    }
}

private typealias UnmarkText = @convention(c) (AnyObject, Selector) -> Void
