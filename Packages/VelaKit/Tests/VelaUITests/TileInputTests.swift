// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

/// What's typed, sent and closed from a tile that has the keyboard or
/// VoiceOver, in the real window: it's that tile's, never the first
/// tile's or the active one's by accident.
extension LinkSelectionTests.TileHostedTests {
    /// The window with `names` in tiles, tile `active` (from 1) active,
    /// answering as the key window does, for the keyboard.
    private func hostKeyTiles(
        _ names: [String],
        active: Int,
        configure: @escaping (AppModel) -> Void = { _ in }
    ) async throws -> KeyboardHostedWindow {
        let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 1400, height: 800), configure: { app in
            configure(app)
            let session = app.sessions.first { $0.displayName == "Libera.Chat" }!
            let buffers = names.map { session.buffer(named: $0)! }
            app.select(buffers[0])
            for buffer in buffers.dropFirst() { app.split(.trailing, showing: buffer) }
            app.activateTile(number: active)
        }, actsAsKey: true)
        try await hosted.settle()
        return hosted
    }

    private func buffer(_ name: String, in hosted: KeyboardHostedWindow) throws -> BufferModel {
        try #require(try hosted.session("Libera.Chat").buffer(named: name))
    }

    private func tile(_ name: String, in hosted: KeyboardHostedWindow) throws -> TileID {
        try #require(hosted.app.tileGroup?.layout.tile(showing: try buffer(name, in: hosted).id)?.id)
    }

    /// The message box for `name`.
    private func messageBox(_ name: String, in hosted: KeyboardHostedWindow) -> ComposerNSTextView? {
        KeyboardHostedWindow.findAll(in: hosted.host) {
            ($0 as? ComposerNSTextView)?.accessibilityLabel() == "Message \(name)"
        }.first as? ComposerNSTextView
    }

    /// The message box with the keyboard: "Message #vela".
    private func focusedMessageBox(_ hosted: KeyboardHostedWindow) -> String? {
        (hosted.window.firstResponder as? ComposerNSTextView)?.accessibilityLabel()
    }

    private func waitForMessageBox(_ hosted: KeyboardHostedWindow, _ label: String) async -> Bool {
        await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            focusedMessageBox(hosted) == label
        }
    }

    /// Whether you've sent `text` to `buffer`.
    private func sent(_ text: String, to buffer: BufferModel) -> Bool {
        buffer.lines.contains { $0.isSelf && $0.text == text }
    }

    // MARK: Typing in a tile's messages

    /// ⌥⌘2 (or F6, or a click on a message) puts the keyboard in the
    /// active tile's messages; what's typed there (from a first letter
    /// that isn't one of the messages' keys) goes to that tile's message
    /// box, and Return sends it there. The window's first box is
    /// the first tile's, where it went.
    @Test func typingInATilesMessagesGoesToItsOwnMessageBox() async throws {
        let hosted = try await hostKeyTiles(["#vela", "#swift"], active: 2)
        defer { hosted.close() }
        let vela = try buffer("#vela", in: hosted)
        let swift = try buffer("#swift", in: hosted)
        let session = try hosted.session("Libera.Chat")
        #expect(session.connectionState == .connected && vela.isJoined && swift.isJoined, "Return would send")
        hosted.uiState.focus(.messages)
        let inMessages = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            (hosted.window.firstResponder as? MessageKeyView)?.handler?.controller.buffer === swift
        }
        #expect(inMessages, "#swift's messages have the keyboard")

        try await hosted.press(.text("howdytiles"))
        #expect(focusedMessageBox(hosted) == "Message #swift", "the keyboard went to #swift's box")
        #expect(messageBox("#swift", in: hosted)?.string == "howdytiles", "every key went in")
        #expect(messageBox("#vela", in: hosted)?.string.isEmpty == true, "#vela's box has nothing in it")
        #expect(hosted.app.activeTileID == (try tile("#swift", in: hosted)))

        try await hosted.press(.return)
        let sentToSwift = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            sent("howdytiles", to: swift)
        }
        #expect(sentToSwift, "Return sent it to #swift")
        #expect(!sent("howdytiles", to: vela), "nothing was sent to #vela")
    }

    /// The keyboard in #swift's messages, and a click on #vela's header,
    /// which makes #vela's tile active and leaves the keys where they were:
    /// what's typed goes to the active tile's box, as it does from a
    /// message box (`TypingGate`).
    @Test func typingInMessagesAfterAnotherTileBecameActiveGoesThere() async throws {
        let hosted = try await hostKeyTiles(["#vela", "#swift"], active: 2)
        defer { hosted.close() }
        hosted.uiState.focus(.messages)
        let inMessages = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            (hosted.window.firstResponder as? MessageKeyView)?.handler?.controller.buffer.name == "#swift"
        }
        #expect(inMessages)
        hosted.app.activateTile(try tile("#vela", in: hosted))
        try await hosted.press(.text("over"))
        #expect(focusedMessageBox(hosted) == "Message #vela")
        #expect(messageBox("#vela", in: hosted)?.string == "over")
        #expect(messageBox("#swift", in: hosted)?.string.isEmpty == true)
    }

    /// Esc in a tile's messages goes back to that tile's message box.
    @Test func escInATilesMessagesGoesToItsOwnMessageBox() async throws {
        let hosted = try await hostKeyTiles(["#vela", "#swift"], active: 2)
        defer { hosted.close() }
        hosted.uiState.focus(.messages)
        let inMessages = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            (hosted.window.firstResponder as? MessageKeyView)?.handler?.controller.buffer.name == "#swift"
        }
        #expect(inMessages)
        try await hosted.press(.escape)
        #expect(await waitForMessageBox(hosted, "Message #swift"))
    }
}
