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
    /// Return holds back only while Writing Tools works on the message
    /// (#155). On macOS 27, Writing Tools' button by the text, shown as you
    /// pause and opened under the pointer, can leave AppKit saying Writing
    /// Tools is active once it has gone, and a session can end without
    /// saying so. Either one alone kept Return from sending in that message
    /// box, after switching apps and back, until switching conversations
    /// made a new one. In the main window, nested in the serialized
    /// `LinkSelectionTests` with the other suites that use offscreen windows.
    @MainActor
    @Suite("Return and Writing Tools, hosted", .serialized)
    struct ComposerWritingToolsTests {
        @Test func returnSendsOnceWritingToolsIsDoneThoughAppKitStillSaysItsActive() async throws {
            let (hosted, view) = try await hostWithText("after writing tools")
            defer { hosted.close() }
            let appKit = WritingToolsFlag(view)
            defer { appKit.stop() }

            // A session comes and goes; AppKit's flag stays up.
            appKit.isActive = true
            view.delegate?.textViewWritingToolsWillBegin?(view)
            view.delegate?.textViewWritingToolsDidEnd?(view)
            #expect(view.isWritingToolsActive, "AppKit still says Writing Tools is active")
            try await switchAppsAndBack(hosted)

            try await hosted.press(.return)
            try await expectSent("after writing tools", hosted: hosted, view: view)
        }

        @Test func returnSendsWhenASessionEndsWithoutSaying() async throws {
            let (hosted, view) = try await hostWithText("no word of the end")
            defer { hosted.close() }
            let appKit = WritingToolsFlag(view)
            defer { appKit.stop() }

            appKit.isActive = true
            view.delegate?.textViewWritingToolsWillBegin?(view)
            // AppKit is done with it, but no did-end comes.
            appKit.isActive = false
            try await switchAppsAndBack(hosted)

            try await hosted.press(.return)
            try await expectSent("no word of the end", hosted: hosted, view: view)
            // And the session is over: what's typed next is an undo step
            // of its own, not part of a Writing Tools group left open.
            try await hosted.press(.text("next"))
            #expect(view.undoManager?.groupingLevel == 0, "no undo group left open")
        }

        @Test func returnWaitsWhileWritingToolsWorks() async throws {
            let (hosted, view) = try await hostWithText("being rewritten")
            defer { hosted.close() }
            let appKit = WritingToolsFlag(view)
            defer { appKit.stop() }

            appKit.isActive = true
            view.delegate?.textViewWritingToolsWillBegin?(view)
            try await hosted.press(.return)
            try await hosted.settle()
            #expect(view.string == "being rewritten", "the text stays for Writing Tools")
            #expect(try !sent("being rewritten", hosted: hosted), "nothing is sent while it works")

            appKit.isActive = false
            view.delegate?.textViewWritingToolsDidEnd?(view)
            try await hosted.press(.return)
            try await expectSent("being rewritten", hosted: hosted, view: view)
        }

        /// What macOS left behind after it had looked at what's on screen:
        /// a session that began, AppKit saying Writing Tools is active, and
        /// never an end to either (#303). You type on, and Return sends.
        @Test func returnSendsWhatYouTypedThoughWritingToolsNeverSaysItsDone() async throws {
            let (hosted, view) = try await hostWithText("typed ")
            defer { hosted.close() }
            let appKit = WritingToolsFlag(view)
            defer { appKit.stop() }

            appKit.isActive = true
            view.delegate?.textViewWritingToolsWillBegin?(view)
            try await switchAppsAndBack(hosted)
            try await hosted.press(.text("after"))
            try await hosted.press(.return)
            try await expectSent("typed after", hosted: hosted, view: view)
        }

        @Test func tabCompletesThoughWritingToolsNeverSaysItsDone() async throws {
            let (hosted, view) = try await hostWithText("hi ")
            defer { hosted.close() }
            let appKit = WritingToolsFlag(view)
            defer { appKit.stop() }

            appKit.isActive = true
            view.delegate?.textViewWritingToolsWillBegin?(view)
            try await hosted.press(.text("maris"))
            view.doCommand(by: #selector(NSResponder.insertTab(_:)))
            #expect(view.string.hasPrefix("hi marisol"), "Tab completes: \"\(view.string)\"")
        }

        /// The message was written before the session that never ended, so
        /// nothing is typed: Return sends once Writing Tools has been quiet
        /// a while, and until then the second time.
        @Test func returnSendsOnceWritingToolsHasBeenQuiet() async throws {
            let (hosted, view) = try await hostWithText("written before")
            defer { hosted.close() }
            let appKit = WritingToolsFlag(view)
            defer { appKit.stop() }

            appKit.isActive = true
            view.delegate?.textViewWritingToolsWillBegin?(view)
            try #require(view.delegate as? ComposerTextView.Coordinator).writingToolsPatience = .zero
            try await hosted.press(.return)
            try await expectSent("written before", hosted: hosted, view: view)
        }

        @Test func returnSendsTheSecondTime() async throws {
            let (hosted, view) = try await hostWithText("twice")
            defer { hosted.close() }
            let appKit = WritingToolsFlag(view)
            defer { appKit.stop() }

            appKit.isActive = true
            view.delegate?.textViewWritingToolsWillBegin?(view)
            try await hosted.press(.return)
            try await hosted.settle()
            #expect(view.string == "twice", "the first waits")
            try await hosted.press(.return)
            try await expectSent("twice", hosted: hosted, view: view)
        }

        // MARK: Helpers

        /// The main window with `text` typed in #vela's message box.
        private func hostWithText(_ text: String) async throws -> (KeyboardHostedWindow, ComposerNSTextView) {
            let hosted = try await KeyboardHostedWindow.show()
            #expect(try await hosted.waitForMessageBox())
            let view = try #require(hosted.window.firstResponder as? ComposerNSTextView)
            try await hosted.press(.text(text))
            #expect(view.string == text)
            return (hosted, view)
        }

        /// What Vela does as it goes to the back and comes forward again
        /// without a click (⌘Tab): the message box keeps the keyboard.
        private func switchAppsAndBack(_ hosted: KeyboardHostedWindow) async throws {
            ActivationFocus.settle(hosted.window, uiState: hosted.uiState)
            try await hosted.settle()
            #expect(hosted.messageBoxHasFocus)
        }

        private func sent(_ text: String, hosted: KeyboardHostedWindow) throws -> Bool {
            let buffer = try #require(try hosted.session("Libera.Chat").buffer(named: "#vela"))
            return buffer.lines.contains { $0.isSelf && $0.text == text }
        }

        private func expectSent(_ text: String, hosted: KeyboardHostedWindow, view: ComposerNSTextView) async throws {
            let wasSent = await RunningDeadline.wait(timeout: .seconds(30)) { (try? sent(text, hosted: hosted)) == true }
            #expect(wasSent, "Return sent \"\(text)\"")
            let cleared = await RunningDeadline.wait(timeout: .seconds(30)) { view.string.isEmpty }
            #expect(cleared, "and the message box is empty again: \"\(view.string)\"")
        }
    }
}

/// Stands in for AppKit's `NSTextView.isWritingToolsActive` on one message
/// box, which only a real Writing Tools session (Apple Intelligence, a
/// person at the keyboard) sets. Others read AppKit's own.
@MainActor
private final class WritingToolsFlag {
    var isActive: Bool {
        get { view.map { Self.flags[ObjectIdentifier($0)] ?? false } ?? false }
        set { if let view { Self.flags[ObjectIdentifier(view)] = newValue } }
    }

    private weak var view: ComposerNSTextView?

    init(_ view: ComposerNSTextView) {
        self.view = view
        Self.install()
        Self.flags[ObjectIdentifier(view)] = false
    }

    func stop() {
        if let view { Self.flags[ObjectIdentifier(view)] = nil }
    }

    /// The flag for each view standing in, read on the main thread, where
    /// AppKit asks.
    nonisolated(unsafe) private static var flags: [ObjectIdentifier: Bool] = [:]
    private static var isInstalled = false

    /// `ComposerNSTextView` gets a getter of its own that answers with the
    /// flag for its view, and with AppKit's for the rest.
    private static func install() {
        guard !isInstalled else { return }
        isInstalled = true
        let selector = #selector(getter: NSTextView.isWritingToolsActive)
        typealias Getter = @convention(c) (AnyObject, Selector) -> Bool
        let appKit = unsafeBitCast(class_getMethodImplementation(NSTextView.self, selector), to: Getter.self)
        class_addMethod(ComposerNSTextView.self, selector, imp_implementationWithBlock(getter(appKit, selector)), "c@:")
    }

    nonisolated private static func getter(
        _ appKit: @escaping @convention(c) (AnyObject, Selector) -> Bool, _ selector: Selector
    ) -> @convention(block) (AnyObject) -> Bool {
        { object in flags[ObjectIdentifier(object)] ?? appKit(object, selector) }
    }
}
