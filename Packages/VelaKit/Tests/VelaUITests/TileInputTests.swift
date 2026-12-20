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

    // MARK: VoiceOver in a tile that isn't active

    /// An accessibility attribute of `object`, which may be one of
    /// SwiftUI's own elements (not an `NSAccessibilityProtocol`).
    private static func attribute(_ object: AnyObject, _ name: String) -> Any? {
        guard let object = object as? NSObject else { return nil }
        let selector = NSSelectorFromString(name)
        guard object.responds(to: selector) else { return nil }
        return object.perform(selector)?.takeUnretainedValue()
    }

    private static func children(of object: AnyObject) -> [AnyObject] {
        ((attribute(object, "accessibilityChildren") as? [Any]) ?? []).map { $0 as AnyObject }
    }

    /// What VoiceOver reads: the label, or a static text's value.
    private static func spoken(_ object: AnyObject) -> String? {
        (attribute(object, "accessibilityLabel") as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? attribute(object, "accessibilityValue") as? String
    }

    /// The first element under `root` whose spoken text starts with `prefix`.
    private static func element(in root: AnyObject, labelled prefix: String) -> NSObject? {
        if let spoken = spoken(root), spoken.hasPrefix(prefix) { return root as? NSObject }
        for child in children(of: root) {
            if let found = element(in: child, labelled: prefix) { return found }
        }
        return nil
    }

    /// The VoiceOver action `name` of the message that starts with `prefix`
    /// ("wren, anyone…"), with SwiftUI's accessibility on.
    private func messageAction(_ name: String, of prefix: String, in hosted: KeyboardHostedWindow) async throws -> NSAccessibilityCustomAction {
        var element: NSObject?
        _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(100)) {
            hosted.window.contentView?.layoutSubtreeIfNeeded()
            element = Self.element(in: hosted.window, labelled: prefix)
            return element != nil
        }
        let found = try #require(element, "no element for \(prefix)")
        let actions = (Self.attribute(found, "accessibilityCustomActions") as? [NSAccessibilityCustomAction]) ?? []
        return try #require(actions.first { $0.name == name }, "\(actions.map(\.name))")
    }

    /// #vela's tile active with the keyboard in its box, and #swift beside
    /// it, its newest message wren's, with an id (IRCv3 replies).
    private func hostWithMessageInSwift(_ msgid: String) async throws -> KeyboardHostedWindow {
        let hosted = try await hostKeyTiles(["#vela", "#swift"], active: 1) { app in
            let session = app.sessions.first { $0.displayName == "Libera.Chat" }!
            session.buffer(named: "#swift")!.insertSorted([ChatLine(
                msgid: msgid, time: Date(), kind: .message, nick: "wren", userHost: "wren@user/wren",
                text: "anyone tried the new tiles", isHistory: true
            )])
        }
        hosted.uiState.focusInput()
        #expect(await waitForMessageBox(hosted, "Message #vela"), "#vela's box has the keyboard to begin with")
        return hosted
    }

    /// VoiceOver's Reply on a message in #swift, with #vela active: the
    /// keyboard goes to #swift's box with the reply bar, and what's typed
    /// is sent to #swift as the reply. It went into #vela's box, and was
    /// sent there without the reply.
    @Test func voiceOversReplyInAnotherTileTypesAndSendsThere() async throws {
        let msgid = "tile-reply-\(UUID().uuidString)"
        let hosted = try await hostWithMessageInSwift(msgid)
        defer { hosted.close() }
        let vela = try buffer("#vela", in: hosted)
        let swift = try buffer("#swift", in: hosted)
        #expect(try hosted.session("Libera.Chat").supportsReplies)
        EnhancedAccessibility.begin()
        defer { EnhancedAccessibility.end() }
        let reply = try await messageAction("Reply", of: "wren, anyone tried the new tiles", in: hosted)
        _ = reply.handler?()
        #expect(await waitForMessageBox(hosted, "Message #swift"), "the keyboard went to #swift's box")
        #expect(hosted.uiState.replyTargets[swift.id]?.msgid == msgid)
        #expect(hosted.app.activeTileID == (try tile("#swift", in: hosted)))

        try await hosted.press(.text("thanks"))
        #expect(messageBox("#swift", in: hosted)?.string == "thanks")
        #expect(messageBox("#vela", in: hosted)?.string.isEmpty == true)
        try await hosted.press(.return)
        let sentReply = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            swift.lines.contains { $0.isSelf && $0.text == "thanks" && $0.replyTo == msgid }
        }
        #expect(sentReply, "sent to #swift, as the reply")
        #expect(!sent("thanks", to: vela), "nothing was sent to #vela")
        #expect(hosted.uiState.replyTargets[swift.id] == nil)
    }

    /// VoiceOver's Message wren on a message in #swift, with #vela active:
    /// the conversation opens in #swift's tile, as from a right-click
    /// there, not in place of #vela.
    @Test func voiceOversMessageInAnotherTileOpensThere() async throws {
        let hosted = try await hostWithMessageInSwift("tile-message-\(UUID().uuidString)")
        defer { hosted.close() }
        let vela = try buffer("#vela", in: hosted)
        let swiftTile = try tile("#swift", in: hosted)
        EnhancedAccessibility.begin()
        defer { EnhancedAccessibility.end() }
        let message = try await messageAction("Message wren", of: "wren, anyone tried the new tiles", in: hosted)
        _ = message.handler?()
        let opened = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            hosted.app.selectedBuffer?.name == "wren"
        }
        #expect(opened)
        let layout = try #require(hosted.app.tileGroup?.layout)
        #expect(layout.tile(swiftTile)?.bufferID == hosted.app.selectedBufferID, "wren opened in #swift's tile")
        #expect(layout.tile(showing: vela.id) != nil, "#vela kept its tile")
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

// MARK: Closing a tile

extension LinkSelectionTests.TileHostedTests {
    /// A middle-click's release, as the mouse sends it.
    private func middleClick() throws -> NSEvent {
        let event = try #require(CGEvent(mouseEventSource: nil, mouseType: .otherMouseUp, mouseCursorPosition: .zero, mouseButton: .center))
        event.setIntegerValueField(.mouseEventButtonNumber, value: 2)
        return try #require(NSEvent(cgEvent: event))
    }

    /// A middle-click on #swift's tab in the tiles' row closes its tile, as
    /// the tab's × (Close Tile) does: the keyboard goes to the tile that
    /// takes over, and #swift stays open and joined, with nothing asked.
    /// It closed the conversation, asking to leave the channel. (The
    /// pointer can't be put on a tab in a window off screen, so the tab's
    /// hover is set as its row sets it.)
    @Test func aMiddleClickOnATilesTabClosesTheTileNotTheConversation() async throws {
        let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 1400, height: 800), configure: { app in
            app.settings.apply(.tabbed)
            let session = app.sessions.first { $0.displayName == "Libera.Chat" }!
            app.select(session.buffer(named: "#vela")!)
            app.split(.trailing, showing: session.buffer(named: "#swift")!)
        }, actsAsKey: true)
        defer { hosted.close() }
        try await hosted.settle()
        let session = try hosted.session("Libera.Chat")
        let swift = try #require(session.buffer(named: "#swift"))
        #expect(swift.isJoined)
        let swiftTile = try #require(hosted.app.tileGroup?.layout.tile(showing: swift.id))
        #expect(hosted.app.activeTileID == swiftTile.id)
        #expect(hosted.accessibilityFrames()["Tiles"] != nil, "the tiles' row is there")

        let interaction = TabInteraction()
        interaction.installMiddleClickMonitor { [app = hosted.app, uiState = hosted.uiState] in
            TabActions.middleClick($0, app: app, uiState: uiState)
        }
        defer { interaction.removeMiddleClickMonitor() }
        interaction.setHovering(true, TileTabRow.hoverKey(for: swiftTile))
        #expect(interaction.handleOtherMouseUp(try middleClick()) == nil, "the click is used up")

        #expect(hosted.uiState.channelConfirmation == nil, "nothing asked")
        #expect(hosted.app.tileGroup?.layout.tile(swiftTile.id) == nil, "the tile closed")
        #expect(session.buffer(id: swift.id) != nil && swift.isJoined, "#swift is still open and joined")
        let messageBox = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            (hosted.window.firstResponder as? ComposerNSTextView)?.accessibilityLabel() == "Message #vela"
        }
        #expect(messageBox, "the keyboard went to #vela, which took over")
    }
}

/// Actions that come without a click in their tile (VoiceOver's, Voice
/// Control's, a menu opened from the keyboard) act from it, as a click
/// would have made it the active one first.
@MainActor
@Suite("Tiles: acting from a tile that isn't active")
struct TileActionOriginTests {
    /// #vela and #swift in tiles, #vela active.
    private func tiles() throws -> (app: AppModel, session: NetworkSession, vela: BufferModel, swift: BufferModel) {
        let app = AppModel.demo()
        let session = try #require(app.sessions.first { $0.displayName == "Libera.Chat" })
        let vela = try #require(session.buffer(named: "#vela"))
        let swift = try #require(session.buffer(named: "#swift"))
        app.select(vela)
        app.split(.trailing, showing: swift)
        app.activateTile(number: 1)
        #expect(app.selectedBuffer === vela)
        return (app, session, vela, swift)
    }

    @Test func theTileShowingTheConversationBecomesActive() throws {
        let (app, _, vela, swift) = try tiles()
        let activations = app.tileActivations
        TileActions.activateTile(showing: vela.id, app: app)
        #expect(app.tileActivations == activations, "already active: nothing")
        TileActions.activateTile(showing: swift.id, app: app)
        #expect(app.selectedBuffer === swift)
        // Parked, the tiles stay parked.
        app.clearSelection()
        TileActions.activateTile(showing: vela.id, app: app)
        #expect(!app.tilesOnScreen)
    }

    /// Message in a user menu from #swift's messages (Actions for…,
    /// VO-Shift-M) opens the conversation in #swift's tile, not #vela's.
    @Test func aUserMenuActsFromItsConversationsTile() throws {
        let (app, session, vela, swift) = try tiles()
        let swiftTile = try #require(app.tileGroup?.layout.tile(showing: swift.id)?.id)
        let actions = UserMenuActions(app: app, uiState: UIState(), session: session, buffer: swift)
        actions.perform(.message, on: [actions.target(nick: "wren")])
        #expect(app.selectedBuffer?.name == "wren")
        #expect(app.tileGroup?.layout.tile(swiftTile)?.bufferID == app.selectedBufferID, "in #swift's tile")
        #expect(app.tileGroup?.layout.tile(showing: vela.id) != nil, "#vela kept its tile")
    }
}
