// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
import VelaCore
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

extension LinkSelectionTests {
    /// Find in Conversation in the main window, hosted offscreen: ⌘F puts
    /// the keys in the bar under the title bar, typing finds, ⌘G, Return
    /// and ↑ go to older matches and ⇧⌘G and ↓ to newer ones, Return
    /// right after typing steps through what's typed, ⌘F again takes the
    /// keys back from the message box, and Esc closes it, clears
    /// the highlights and gives the message box the keys. Nested in the
    /// serialized `LinkSelectionTests` with the other suites that use
    /// offscreen windows.
    @MainActor
    @Suite("Find in Conversation, hosted", .serialized)
    struct ConversationFindHostedTests {
        private func catalog(_ hosted: KeyboardHostedWindow) -> VelaCommandCatalog {
            VelaCommandCatalog(VelaCommandContext(
                app: hosted.app,
                themeStore: ThemeStore(userThemesDirectory: FileManager.default.temporaryDirectory.appending(path: "VelaFind-\(UUID().uuidString)")),
                uiState: hosted.uiState,
                openWindow: EnvironmentValues().openWindow,
                openSettings: EnvironmentValues().openSettings
            ))
        }

        /// The find bar's field.
        private func textField(_ hosted: KeyboardHostedWindow) -> PaletteTextField? {
            KeyboardHostedWindow.findAll(in: hosted.host) { $0 is PaletteTextField }.first as? PaletteTextField
        }

        private func waitForField(_ hosted: KeyboardHostedWindow, text: String) async -> Bool {
            await RunningDeadline.wait(timeout: .seconds(10)) {
                hosted.fieldEditorHasFocus && self.textField(hosted)?.stringValue == text
            }
        }

        /// What VoiceOver reads in the window: labels, and static text's
        /// values.
        private func accessibilityTexts(_ hosted: KeyboardHostedWindow) -> Set<String> {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            var texts: Set<String> = []
            func visit(_ object: AnyObject) {
                if let label = object.accessibilityLabel?() ?? nil { texts.insert(label) }
                // (Typed as Any?? to pick one `accessibilityValue`: on
                // AnyObject it's ambiguous.)
                let raw: Any?? = object.accessibilityValue?()
                if let value = (raw ?? nil) as? String ?? ((raw ?? nil) as? NSAttributedString)?.string { texts.insert(value) }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject) }
            }
            visit(hosted.window)
            return texts
        }

        @Test func commandFFindsAndEscClears() async throws {
            // On from the start, so VoiceOver's tree follows the bar as it
            // opens and counts.
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            let hosted = try await KeyboardHostedWindow.show()
            defer { hosted.close() }
            #expect(try await hosted.waitForMessageBox())
            let commands = catalog(hosted)
            #expect(!commands.findNext.isEnabled, "nothing to step through yet")

            // ⌘F: the bar, with the keys in its field, under the title bar
            // (52 points), not in it.
            commands.findInConversation.perform()
            try await hosted.settle()
            #expect(await waitForField(hosted, text: ""), "\(String(describing: hosted.window.firstResponder))")
            let field = try #require(textField(hosted))
            let top = hosted.window.contentLayoutRect.height - field.convert(field.bounds, to: nil).maxY
            #expect(top > 52, "\(top)")
            let find = try #require(hosted.uiState.conversationFind)
            #expect(find.bufferID == hosted.app.selectedBufferID)

            // Typing finds, newest first.
            try await hosted.press(.text("the"))
            #expect(find.query == "the")
            #expect(await RunningDeadline.wait(timeout: .seconds(30)) { find.matches.count > 3 })
            #expect(find.current == 0)
            let count = find.matches.count
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) {
                accessibilityTexts(hosted).contains("Match 1 of \(count)")
            }, "the count, for VoiceOver: \(accessibilityTexts(hosted).filter { $0.contains(" of ") })")

            // ⌘G (Edit → Find → Find Next): older. Return and ↑ too; ↓ and
            // ⇧⌘G back.
            #expect(catalog(hosted).findNext.isEnabled)
            catalog(hosted).findNext.perform()
            #expect(find.current == 1)
            try await hosted.press(.return)
            #expect(find.current == 2)
            try await hosted.press(.up)
            #expect(find.current == 3)
            try await hosted.press(.down)
            #expect(find.current == 2)
            catalog(hosted).findPrevious.perform()
            #expect(find.current == 1)
            // The keys stayed in the field throughout.
            #expect(hosted.fieldEditorHasFocus)

            // In the message box, ⌘F takes the keys back to the field, with
            // what was typed.
            hosted.uiState.focusInput()
            #expect(try await hosted.waitForMessageBox())
            catalog(hosted).findInConversation.perform()
            try await hosted.settle()
            #expect(await waitForField(hosted, text: "the"))
            #expect(hosted.uiState.conversationFind === find)

            // Another letter and Return at once, before the pause that
            // searches: the second match of what's typed now, not a step
            // through the last words' matches.
            let source = find.lineSource?() ?? []
            let more = try #require(["m", "r", "y", "n", "s"].first { ConversationFindMatching.search(source, query: "the\($0)").matches.count > 1 })
            hosted.typeAtOnce("\(more)\r")
            #expect(await RunningDeadline.wait(timeout: .seconds(30)) { find.searchedQuery == "the\(more)" })
            #expect(find.current == 1, "\(find.countText)")
            #expect(hosted.fieldEditorHasFocus)

            // Esc: closed, the highlights gone, the message box has the keys.
            try await hosted.press(.escape)
            #expect(hosted.uiState.conversationFind == nil)
            #expect(try await hosted.waitForMessageBox())
            #expect(textField(hosted) == nil)
            #expect(!catalog(hosted).findNext.isEnabled)
        }

        /// Another conversation closes it: it finds in one at a time.
        @Test func switchingConversationsClosesIt() async throws {
            let hosted = try await KeyboardHostedWindow.show()
            defer { hosted.close() }
            #expect(try await hosted.waitForMessageBox())
            catalog(hosted).findInConversation.perform()
            try await hosted.settle()
            #expect(await waitForField(hosted, text: ""))
            let other = try #require(hosted.app.selectedSession?.buffers.first { $0.id != hosted.app.selectedBufferID && $0.kind == .channel })
            hosted.app.select(other)
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { hosted.uiState.conversationFind == nil })
        }
    }
}
