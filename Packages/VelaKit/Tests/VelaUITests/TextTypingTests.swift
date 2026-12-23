// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
import VelaTestKit
@testable import VelaUI

/// What's typed in Settings stays as typed (#106). On iPhone and iPad the
/// keyboard capitalized the first letter of every field, so "r3v" became
/// "R3v"; `Vela-iOSUITests/SettingsTypingTests` types it there. These hold
/// the defaults that keep it so.
@MainActor
@Suite("Typing in text fields")
struct TextTypingTests {
    /// Vela's fields hold nicks, servers, words and commands unless they
    /// say they hold sentences.
    @Test func fieldsKeepWhatsTypedByDefault() {
        #expect(ThemedTextField("Add a word", text: .constant("")).typing == .verbatim)
        #expect(ThemedTextField("No reason", text: .constant(""), typing: .prose).typing == .prose)
        let commit = CommitTextField(placeholder: "", value: "", accessibilityName: "Nickname", validate: { .accept($0) }, write: { _ in })
        #expect(commit.typing == .verbatim)
    }

    @Test func addingAWordAppendsIt() {
        #expect(StringListEditor.adding("r3v", to: ["vela"]) == ["vela", "r3v"])
        #expect(StringListEditor.adding("vela", to: ["vela", "r3v"]) == ["vela", "r3v"])
    }

    /// An "R3v" saved before the fix becomes "r3v" by adding "r3v", in its
    /// place, rather than staying as it was.
    @Test func addingAWordInOtherCapitalsWritesItAsTyped() {
        #expect(StringListEditor.adding("r3v", to: ["vela", "R3v", "ergo"]) == ["vela", "r3v", "ergo"])
        #expect(StringListEditor.adding("Vela", to: ["vela"]) == ["Vela"])
    }
}

extension LinkSelectionTests {
    /// On the Mac a field's editor never capitalizes, and makes no quotes
    /// or dashes smart; it corrects spelling only where SwiftUI turns its
    /// checking on. A field kept as typed has correcting off for certain,
    /// whatever System Settings → Keyboard → Text Input says.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Typing in text fields, hosted", .serialized)
    struct TextTypingHostedTests {
        private struct Field: View {
            let typing: TextTyping
            @State private var text = ""

            var body: some View {
                ThemedTextField("Probe", text: $text, typing: typing, accessibilityName: "Probe")
                    .frame(width: 280)
                    .padding(30)
            }
        }

        private func show(_ typing: TextTyping) async throws -> (KeyboardHostedWindow, NSTextView) {
            let hosted = try await KeyboardHostedWindow.show(
                size: CGSize(width: 360, height: 140), actsAsKey: true, content: { AnyView(Field(typing: typing)) }
            )
            let field = try #require(KeyboardHostedWindow.findAll(in: hosted.host) { ($0 as? NSTextField)?.isEditable == true }.first as? NSTextField)
            #expect(hosted.window.makeFirstResponder(field))
            try await hosted.settle()
            let editor = try #require(field.currentEditor() as? NSTextView)
            return (hosted, editor)
        }

        @Test func aFieldKeptAsTypedNeverCorrects() async throws {
            let (hosted, editor) = try await show(.verbatim)
            defer { hosted.close() }
            #expect(!editor.isAutomaticSpellingCorrectionEnabled)
            #expect(!editor.isContinuousSpellCheckingEnabled)
            #expect(!editor.isAutomaticQuoteSubstitutionEnabled)
            #expect(!editor.isAutomaticDashSubstitutionEnabled)

            try await hosted.press(.text("r3v"))
            try await hosted.press(.space)
            try await hosted.press(.text("teh"))
            try await hosted.press(.space)
            #expect(editor.string == "r3v teh ")
        }

        /// A sentence's field is left as it was: correcting as macOS says,
        /// with no spelling underlines turned on.
        @Test func aSentencesFieldIsLeftAsItWas() async throws {
            let (hosted, editor) = try await show(.prose)
            defer { hosted.close() }
            #expect(editor.isAutomaticSpellingCorrectionEnabled == NSSpellChecker.isAutomaticSpellingCorrectionEnabled)
            #expect(!editor.isContinuousSpellCheckingEnabled)
        }
    }
}
