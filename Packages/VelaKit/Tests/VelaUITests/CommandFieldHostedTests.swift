// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Synchronization
import Testing
import VelaCore
import VelaIntents
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

extension LinkSelectionTests {
    /// Search or Commands in the main window, hosted offscreen: ⇧⌘F and
    /// ⇧⌘P put the keys in the title bar's field, typing ">" lists
    /// commands, ↑ ↓ and Return run one, Esc closes it, and the message box
    /// gets the keys back. A narrow window has a magnifying glass, whose
    /// panel carries its own field. Nested in the serialized
    /// `LinkSelectionTests` with the other suites that use offscreen
    /// windows.
    @MainActor
    @Suite("Search or Commands, hosted", .serialized)
    struct CommandFieldHostedTests {
        private func catalog(_ hosted: KeyboardHostedWindow) -> VelaCommandCatalog {
            VelaCommandCatalog(VelaCommandContext(
                app: hosted.app,
                themeStore: ThemeStore(userThemesDirectory: FileManager.default.temporaryDirectory.appending(path: "VelaCommandField-\(UUID().uuidString)")),
                uiState: hosted.uiState,
                openWindow: EnvironmentValues().openWindow,
                openSettings: EnvironmentValues().openSettings
            ))
        }

        /// The field you type in, while it's open.
        private func textField(_ hosted: KeyboardHostedWindow) -> PaletteTextField? {
            KeyboardHostedWindow.findAll(in: hosted.host) { $0 is PaletteTextField }.first as? PaletteTextField
        }

        /// How far below the window's top edge a view starts.
        private func top(of view: NSView, in hosted: KeyboardHostedWindow) -> CGFloat {
            let frame = view.convert(view.bounds, to: nil)
            return hosted.window.contentLayoutRect.height - frame.maxY
        }

        /// The field has the keys, with `text` in it.
        private func waitForField(_ hosted: KeyboardHostedWindow, text: String) async -> Bool {
            await RunningDeadline.wait(timeout: .seconds(5)) {
                hosted.fieldEditorHasFocus && self.textField(hosted)?.stringValue == text
            }
        }

        @Test func shiftCommandFLandsInTheTitleBarsField() async throws {
            let hosted = try await KeyboardHostedWindow.show()
            defer { hosted.close() }
            #expect(try await hosted.waitForMessageBox())
            // At rest, the field is in the title bar for VoiceOver.
            #expect(hosted.accessibilityFrames()["Search or Commands"] != nil)

            catalog(hosted).searchMessages.perform()
            try await hosted.settle()
            #expect(await waitForField(hosted, text: ""), "\(String(describing: hosted.window.firstResponder))")
            let field = try #require(textField(hosted))
            // In the title bar (52 points tall), where the field at rest is,
            // not in a panel below it.
            #expect(top(of: field, in: hosted) < 52, "\(top(of: field, in: hosted))")
            #expect(hosted.uiState.commandField?.mode == .messages)

            // Typing searches messages.
            try await hosted.press(.text("release"))
            #expect(hosted.uiState.commandField?.text == "release")
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) {
                hosted.uiState.commandField?.messageResults.contains { $0.text.contains("release") } == true
            })

            // Esc closes it, and the message box has the keys again.
            try await hosted.press(.escape)
            #expect(hosted.uiState.commandField == nil)
            #expect(try await hosted.waitForMessageBox())
        }

        @Test func shiftCommandPLandsInTheFieldOnCommands() async throws {
            let hosted = try await KeyboardHostedWindow.show()
            defer { hosted.close() }
            #expect(try await hosted.waitForMessageBox())

            catalog(hosted).commandPalette.perform()
            try await hosted.settle()
            #expect(await waitForField(hosted, text: "> "), "\(String(describing: textField(hosted)?.stringValue))")
            let field = try #require(textField(hosted))
            #expect(top(of: field, in: hosted) < 52)
            let model = try #require(hosted.uiState.commandField)
            #expect(model.mode == .commands)
            #expect(!model.commandRows.isEmpty, "every command, with nothing typed after >")

            // Typing filters; Return runs the highlighted one, as the
            // palette does, and the field closes.
            let wasVisible = hosted.app.settings[.memberListVisible]
            try await hosted.press(.text("toggle member list"))
            #expect(model.commandRows.first?.id == "view.toggleMemberList", "\(model.commandRows.prefix(3).map(\.id))")
            try await hosted.press(.return)
            #expect(hosted.uiState.commandField == nil)
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { hosted.app.settings[.memberListVisible] != wasVisible })
            hosted.app.settings[.memberListVisible] = wasVisible
            #expect(try await hosted.waitForMessageBox())
        }

        /// ">" typed into the field lists commands; one Backspace after ⇧⌘P
        /// goes back to messages; ↓ moves the highlight.
        @Test func greaterThanSwitchesTheList() async throws {
            let hosted = try await KeyboardHostedWindow.show()
            defer { hosted.close() }
            #expect(try await hosted.waitForMessageBox())

            CommandField.open(.messages, uiState: hosted.uiState)
            try await hosted.settle()
            #expect(await waitForField(hosted, text: ""))
            try await hosted.press(.text(">"))
            let model = try #require(hosted.uiState.commandField)
            #expect(model.mode == .commands)
            #expect(!model.commandRows.isEmpty)
            try await hosted.press(.down)
            #expect(model.selection == 1)

            // Back to messages: ⇧⌘P's "> " goes with one Backspace.
            CommandField.toggle(.commands, uiState: hosted.uiState)
            CommandField.toggle(.commands, uiState: hosted.uiState)
            try await hosted.settle()
            #expect(await waitForField(hosted, text: "> "))
            try await hosted.press(.text("\u{7F}"))
            let after = try #require(hosted.uiState.commandField)
            #expect(after.text == "", "\(after.text)")
            #expect(after.mode == .messages)
            #expect(textField(hosted)?.stringValue == "")
            try await hosted.press(.escape)
            #expect(hosted.uiState.commandField == nil)
        }

        /// Short of room in the title bar, a magnifying glass, and the
        /// panel it opens has a field of its own, below the title bar.
        /// With the window sizes off, as with `--window-sizes off`: on, a
        /// window this wide steps the sidebar back to its rail beside the
        /// member list, which leaves the title bar room for the field.
        @Test func aNarrowWindowHasAMagnifyingGlass() async throws {
            let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 760, height: 600), configure: { app in
                app.settings[.memberListVisible] = true
            }, windowSizes: WindowSizes(isActive: false))
            defer { hosted.close() }
            #expect(try await hosted.waitForMessageBox())
            #expect(hosted.accessibilityFrames()["Search or Commands"] != nil, "the magnifying glass")

            catalog(hosted).searchMessages.perform()
            try await hosted.settle()
            #expect(await waitForField(hosted, text: ""))
            let field = try #require(textField(hosted))
            #expect(top(of: field, in: hosted) > 52, "the panel's own field: \(top(of: field, in: hosted))")
            try await hosted.press(.escape)
            #expect(hosted.uiState.commandField == nil)
        }

        /// The element VoiceOver calls `label`, as a button.
        private func button(labeled label: String, in hosted: KeyboardHostedWindow) -> AnyObject? {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            func find(_ object: AnyObject) -> AnyObject? {
                if (object.accessibilityLabel?() ?? nil) == label, (object.accessibilityRole?() ?? nil) == .button { return object }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] {
                    if let found = find(child as AnyObject) { return found }
                }
                return nil
            }
            return find(hosted.window)
        }

        /// The card's Close button (×): VoiceOver finds it as a button
        /// named Close, only while the card is open, and pressing it (as
        /// VoiceOver does) or clicking it closes the card and gives the
        /// message box the keys back, as Esc does. Under the title bar's
        /// field, and in a narrow window's panel, beside its own field (with
        /// the window sizes off, as in `aNarrowWindowHasAMagnifyingGlass`).
        @Test(arguments: [false, true])
        func theCloseButtonClosesIt(narrow: Bool) async throws {
            let hosted = try await KeyboardHostedWindow.show(size: narrow ? CGSize(width: 760, height: 600) : CGSize(width: 1100, height: 700), configure: { app in
                if narrow { app.settings[.memberListVisible] = true }
            }, windowSizes: narrow ? WindowSizes(isActive: false) : nil)
            defer { hosted.close() }
            #expect(try await hosted.waitForMessageBox())
            #expect(hosted.accessibilityFrames()[CommandField.closeLabel] == nil, "nothing else is called Close")

            // VoiceOver presses it.
            catalog(hosted).searchMessages.perform()
            try await hosted.settle()
            #expect(await waitForField(hosted, text: ""))
            let press = try #require(button(labeled: CommandField.closeLabel, in: hosted), "VoiceOver finds a Close button")
            #expect(press.accessibilityPerformPress?() == true)
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { hosted.uiState.commandField == nil })
            #expect(try await hosted.waitForMessageBox())

            // A click, with results showing.
            catalog(hosted).searchMessages.perform()
            try await hosted.settle()
            #expect(await waitForField(hosted, text: ""))
            let field = try #require(textField(hosted))
            let fieldTop = top(of: field, in: hosted)
            #expect(narrow ? fieldTop > 52 : fieldTop < 52, "\(fieldTop)")
            try await hosted.press(.text("release"))

            // In the card, at its trailing edge: right of the field's
            // middle, and no further down than the line under it.
            let close = try #require(hosted.accessibilityFrames()[CommandField.closeLabel])
            let fieldFrame = field.convert(field.bounds, to: nil)
            #expect(close.midX > fieldFrame.midX, "\(close) beside \(fieldFrame)")
            let closeTop = hosted.window.contentLayoutRect.height - close.maxY
            #expect(closeTop < fieldTop + 80, "\(closeTop) under \(fieldTop)")

            try await hosted.click(CommandField.closeLabel)
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { hosted.uiState.commandField == nil })
            #expect(try await hosted.waitForMessageBox())
            #expect(hosted.accessibilityFrames()[CommandField.closeLabel] == nil)
        }

        /// Typing changes only the field's own model: what asks whether
        /// it's open (the window, the header) isn't told of each key.
        @Test func typingReachesOnlyTheField() async throws {
            let hosted = try await KeyboardHostedWindow.show()
            defer { hosted.close() }
            #expect(try await hosted.waitForMessageBox())
            CommandField.open(.messages, uiState: hosted.uiState)
            try await hosted.settle()
            #expect(await waitForField(hosted, text: ""))

            let openChanged = Mutex(false)
            let selectionChanged = Mutex(false)
            withObservationTracking {
                _ = hosted.uiState.commandField
                _ = hosted.uiState.commandPalette
            } onChange: { openChanged.withLock { $0 = true } }
            withObservationTracking {
                _ = hosted.app.selectedBufferID
            } onChange: { selectionChanged.withLock { $0 = true } }
            try await hosted.press(.text("rel"))
            #expect(hosted.uiState.commandField?.text == "rel")
            #expect(!openChanged.withLock { $0 })
            #expect(!selectionChanged.withLock { $0 })
            try await hosted.press(.escape)
        }
    }
}
