// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
import VelaCore
import VelaMedia
import VelaTestKit
import VelaTheme
@testable import VelaUI

/// What the window's views do per tile: requests for the message box, the
/// messages and the picker go to one tile; jumps go to one conversation's
/// list; each list's rendered text shares the window's budget.
@MainActor
@Suite("Tiles in the window")
struct TileUITests {
    // MARK: Requests

    @Test func aRequestNamingNoTileGoesToTheActiveOne() {
        let state = UIState()
        let active = TileID()
        let other = TileID()
        state.activeTile = { active }
        let token = state.focusInputToken
        state.focusInput()
        #expect(state.focusInputToken == token &+ 1, "the window's count goes up as ever")
        #expect(state.requests(for: active).focus == 1)
        #expect(state.requests(for: other).focus == 0)

        state.focusInput(forTyping: true, tile: other)
        #expect(state.requests(for: other).focus == 1)
        #expect(state.requests(for: other).typing == 1)
        #expect(state.requests(for: active).focus == 1, "another tile's request")

        state.focus(.messageBox, tile: other)
        #expect(state.requests(for: other).focus == 2)
        #expect(state.focusRequest == nil)
    }

    @Test func outsideATileOnlyTheWindowsCountsGoUp() {
        let state = UIState()
        let token = state.typingFocusToken
        state.focusInput(forTyping: true)
        #expect(state.typingFocusToken == token &+ 1)
        state.toggleComposerPicker()
        #expect(state.composerPickerToken == 1)
    }

    @Test func thePickerOpensInTheActiveTileOnly() {
        let state = UIState()
        var active = TileID()
        let first = active
        state.activeTile = { active }
        state.toggleComposerPicker()
        active = TileID()
        state.toggleComposerPicker()
        #expect(state.requests(for: first).picker == 1)
        #expect(state.requests(for: active).picker == 1)
        #expect(state.composerPickerToken == 2)
    }

    @Test func messagesRequestsAreForOneTile() {
        let active = TileID()
        let other = TileID()
        let forActive = FocusRequest(area: .messages)
        #expect(forActive.isFor(tile: active, active: active))
        #expect(!forActive.isFor(tile: other, active: active))
        #expect(forActive.isFor(tile: nil, active: active), "a list outside a tile takes any")
        let forOther = FocusRequest(area: .messages, tile: other)
        #expect(forOther.isFor(tile: other, active: active))
        #expect(!forOther.isFor(tile: active, active: active))
        let state = UIState()
        state.focus(.messages, tile: other)
        #expect(state.focusRequest?.tile == other)
    }

    // MARK: Jumps

    @Test func aJumpIsForItsConversationsList() {
        let vela = BufferID(networkID: UUID(), foldedName: "#vela")
        let swift = BufferID(networkID: vela.networkID, foldedName: "#swift")
        let line = UUID()
        let state = UIState()
        state.jump(to: line, in: vela)
        #expect(state.lineJump == LineJump(bufferID: vela, lineID: line))
        #expect(state.scrollTarget == line)
        #expect(state.lineJump?.isFor(vela) == true)
        #expect(state.lineJump?.isFor(swift) == false)
        // A line alone: whichever list has it.
        state.scrollTarget = line
        #expect(state.lineJump == LineJump(bufferID: nil, lineID: line))
        #expect(state.lineJump?.isFor(swift) == true)
        state.scrollTarget = nil
        #expect(state.lineJump == nil)
    }

    // MARK: Memory

    @Test func renderedTextIsSharedOutAmongTiles() {
        let whole = MessageTextCache.capacity(forTiles: 1)
        #expect(whole == MemoryBudget.scaled(4_000))
        #expect(MessageTextCache().capacity == whole, "one tile holds what the list always did")
        #expect(MessageTextCache.capacity(forTiles: 2) == whole / 2)
        #expect(MessageTextCache.capacity(forTiles: 6) == MemoryBudget.scaled(1_000), "never under a quarter")

        let palette = MessageTextPalette(theme: .fallbackDark, style: ChatStyle())
        let cache = MessageTextCache(capacity: 8)
        cache.prepare(palette: palette, options: MessageTextOptions(selfNick: "doug"))
        let lines = (0..<8).map { ChatLine(kind: .message, nick: "a", text: "line \($0)") }
        for line in lines { _ = cache.rendered(line) }
        #expect(cache.count == 8)
        cache.setCapacity(3)
        #expect(cache.capacity == 3)
        #expect(cache.count == 3, "the least recently used go at once")
        cache.setCapacity(10)
        #expect(cache.count == 3)
    }

    @Test func goneObjectsHandlersAreForgottenAsOthersRegister() {
        final class Client {}
        let monitor = MemoryPressureMonitor()
        var gone: [Client]? = (0..<10).map { _ in Client() }
        for client in gone! { monitor.register(client) { _, _ in } }
        #expect(monitor.handlerCount == 10)
        gone = nil
        let kept = Client()
        monitor.register(kept) { _, _ in }
        #expect(monitor.handlerCount == 1, "no memory warning needed to let them go")
        withExtendedLifetime(kept) {}
    }
}

extension LinkSelectionTests {
    /// The window with its one tile: the message box and the messages take
    /// the requests meant for that tile, and only those.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Tiles, hosted", .serialized)
    struct TileHostedTests {
        @Test func theTileTakesTheWindowsRequestsAndOnlyItsOwn() async throws {
            let hosted = try await KeyboardHostedWindow.show()
            defer { hosted.close() }
            let tile = hosted.app.activeTileID
            #expect(hosted.uiState.activeTile() == tile, "the column follows the active tile")

            hosted.uiState.focusInput()
            #expect(try await hosted.waitForMessageBox())

            // Away to the sidebar, then a request for some other tile: the
            // message box stays where it is.
            hosted.uiState.focus(.navigation)
            try await hosted.settle()
            #expect(!hosted.messageBoxHasFocus)
            hosted.uiState.focusInput(tile: TileID())
            try await hosted.settle()
            #expect(!hosted.messageBoxHasFocus)

            hosted.uiState.focusInput(tile: tile)
            #expect(try await hosted.waitForMessageBox())
        }

        @Test func aJumpForAnotherConversationLeavesTheListAlone() async throws {
            let hosted = try await KeyboardHostedWindow.show()
            defer { hosted.close() }
            let buffer = try #require(hosted.app.selectedBuffer)
            let line = try #require(buffer.lines.first)
            let elsewhere = BufferID(networkID: buffer.id.networkID, foldedName: "#elsewhere")
            hosted.uiState.jump(to: line.id, in: elsewhere)
            try await hosted.settle()
            #expect(hosted.uiState.lineJump != nil, "not taken")
            hosted.uiState.jump(to: line.id, in: buffer.id)
            let taken = await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(30)) {
                hosted.uiState.lineJump == nil
            }
            #expect(taken)
        }
    }
}
