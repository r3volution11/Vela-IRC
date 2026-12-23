// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import SwiftUI
import Testing
@testable import VelaCore
import VelaStore
import VelaTestKit
@testable import VelaUI

/// The taken nickname's question with tiles: Libera.Chat's console in one
/// tile, #vela in the other. The sheet over the console never takes the
/// keyboard from the tile you're typing in, only from its own once it's
/// the active one; and Not Now lasts until you come back to the console,
/// not until you click another tile.
extension LinkSelectionTests.TileHostedTests {
    private static let nickTitle = "Choose Another Nickname"

    /// Libera.Chat's console in the first tile and #vela in the second,
    /// `active` the active one, in a window that answers as the key window.
    private func hostConsoleBesideVela(active: Int) async throws -> KeyboardHostedWindow {
        let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 1400, height: 800), configure: { app in
            let libera = app.sessions.first { $0.displayName == "Libera.Chat" }!
            app.select(libera.serverBuffer)
            app.split(.trailing, showing: libera.buffer(named: "#vela")!)
            app.activateTile(number: active)
        }, actsAsKey: true)
        try await hosted.settle()
        return hosted
    }

    /// Waits for `condition`, laying the window out each time as the
    /// display cycle does for a window on screen (an offscreen one waits
    /// for SwiftUI's own update).
    private func wait(_ hosted: KeyboardHostedWindow, timeout: Duration = .seconds(30), _ condition: () -> Bool) async -> Bool {
        await RunningDeadline.wait(timeout: timeout, every: .milliseconds(30)) {
            hosted.window.contentView?.layoutSubtreeIfNeeded()
            return condition()
        }
    }

    /// The message box with the keyboard: "Message #vela".
    private func messageBoxWithKeyboard(_ hosted: KeyboardHostedWindow) -> String? {
        (hosted.window.firstResponder as? ComposerNSTextView)?.accessibilityLabel()
    }

    /// The sheet's nickname field has the keyboard.
    private func nickFieldHasKeyboard(_ hosted: KeyboardHostedWindow) -> Bool {
        guard let editor = hosted.window.firstResponder as? NSTextView, editor.isFieldEditor,
              let field = editor.delegate as? NSTextField
        else { return false }
        // Its prompt, the suggestion, is its only mark of its own. macOS 27's
        // SwiftUI gives the field its prompt as an attributed string; macOS
        // 26's, as a plain one, leaving `placeholderAttributedString` nil.
        let prompt = field.placeholderAttributedString?.string ?? field.placeholderString
        return prompt == DemoContent.nick + "_"
    }

    /// Whether the sheet is up: its title is in VoiceOver's reach.
    private func sheetShows(_ hosted: KeyboardHostedWindow) -> Bool {
        EnhancedAccessibility.begin()
        defer { EnhancedAccessibility.end() }
        func visit(_ object: AnyObject, depth: Int) -> Bool {
            guard depth < 60 else { return false }
            if (object.accessibilityLabel?() ?? nil) == Self.nickTitle { return true }
            if let element = object as? NSObject, element.value(forKey: "accessibilityValue") as? String == Self.nickTitle { return true }
            return ((object.accessibilityChildren?() ?? nil) ?? []).contains { visit($0 as AnyObject, depth: depth + 1) }
        }
        return visit(hosted.window, depth: 0)
    }

    /// Clicks low in tile `number` (over its message box, or the sheet's
    /// dimmed pane), as a person clicks into it.
    private func clickInTile(_ number: Int, of count: Int, _ hosted: KeyboardHostedWindow) async throws {
        let frames = hosted.accessibilityFrames()
        let frame = try #require(frames.first { $0.key.contains("Tile \(number) of \(count)") }?.value, "\(frames.keys.sorted())")
        let point = CGPoint(x: frame.midX, y: frame.minY + 40)
        let accept: @convention(block) (AnyObject, NSEvent?) -> Bool = { _, _ in true }
        class_addMethod(type(of: hosted.host), #selector(NSView.acceptsFirstMouse(for:)), imp_implementationWithBlock(accept), "c@:@")
        for (offset, type) in [NSEvent.EventType.leftMouseDown, .leftMouseUp].enumerated() {
            NSApp.sendEvent(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: hosted.window.windowNumber, context: nil, eventNumber: 63000 + number * 10 + offset, clickCount: 1,
                pressure: type == .leftMouseUp ? 0 : 1
            )!)
            try await Task.sleep(for: .milliseconds(30))
        }
        try await hosted.settle()
    }

    // MARK: The keyboard

    /// Typing in #vela as Libera.Chat asks for a nickname over its console,
    /// in the other tile: the keys stay in #vela, and "lol" and Return send
    /// no nickname. Made active (⌘[, ⌘1, a click), the console's tile
    /// gives its sheet the keyboard.
    @Test func theNicknameSheetLeavesTheKeyboardInTheTileYoureTypingIn() async throws {
        let hosted = try await hostConsoleBesideVela(active: 2)
        defer { hosted.close() }
        let libera = try hosted.session("Libera.Chat")
        hosted.uiState.focusInput()
        #expect(await wait(hosted) { messageBoxWithKeyboard(hosted) == "Message #vela" })
        try await hosted.press(.text("so"))

        // Libera.Chat reconnects, and every nickname is taken.
        hosted.app.showNickRequestForDemo(selectsConsole: false)
        #expect(await wait(hosted) { sheetShows(hosted) }, "the sheet, over the console")
        // Long past the moment the sheet's field would take the keyboard.
        let taken = await wait(hosted, timeout: .seconds(1)) { nickFieldHasKeyboard(hosted) }
        #expect(!taken, "the sheet in the other tile left the keyboard alone")
        #expect(messageBoxWithKeyboard(hosted) == "Message #vela", "\(String(describing: hosted.window.firstResponder))")
        try await hosted.press(.text("lol"))
        try await hosted.press(.return)
        #expect(libera.nickRequest != nil, "no nickname was sent")
        #expect(hosted.app.selectedBuffer?.name == "#vela", "#vela's tile is still the active one")

        // ⌘[: the console's tile, and its sheet's field.
        TileActions.adjacent(forward: false, app: hosted.app, uiState: hosted.uiState)
        #expect(await wait(hosted) { nickFieldHasKeyboard(hosted) }, "⌘[")
        // ⌘]: #vela's message box again.
        TileActions.adjacent(forward: true, app: hosted.app, uiState: hosted.uiState)
        #expect(await wait(hosted) { messageBoxWithKeyboard(hosted) == "Message #vela" }, "⌘]")
        // ⌘1, as its button presses it.
        #expect(TabActions.selectShortcutTarget(1, app: hosted.app))
        hosted.uiState.focusInput(tile: hosted.app.activeTileID)
        #expect(await wait(hosted) { nickFieldHasKeyboard(hosted) }, "⌘1")
        // A click back in #vela, then one on the console's dimmed pane.
        try await clickInTile(2, of: 2, hosted)
        #expect(await wait(hosted) { hosted.app.selectedBuffer?.name == "#vela" })
        hosted.uiState.focusInput()
        #expect(await wait(hosted) { messageBoxWithKeyboard(hosted) == "Message #vela" })
        // As a person's next click comes: after the message box has said
        // it has the keyboard.
        try await hosted.settle()
        try await clickInTile(1, of: 2, hosted)
        #expect(await wait(hosted) { nickFieldHasKeyboard(hosted) }, "a click in its tile")
        #expect(libera.nickRequest != nil)
    }

    /// Typing in the console itself as the question comes: the field waits
    /// for a pause, so the keys don't land in it mid-word.
    @Test func theNicknameSheetWaitsForAPauseInTheConsolesTyping() async throws {
        let hosted = try await KeyboardHostedWindow.show(configure: { app in
            let libera = app.sessions.first { $0.displayName == "Libera.Chat" }!
            app.select(libera.serverBuffer)
        }, actsAsKey: true)
        defer { hosted.close() }
        hosted.uiState.focusInput()
        #expect(try await hosted.waitForMessageBox())
        try await hosted.press(.text("whois"))
        hosted.app.showNickRequestForDemo(selectsConsole: false)
        // Still typing, a key every few tenths of a second.
        for letter in "abcdefgh" {
            try await hosted.press(.text(String(letter)), after: 0.25)
            #expect(!nickFieldHasKeyboard(hosted), "not mid-typing (\(letter))")
        }
        #expect(sheetShows(hosted), "the sheet is up")
        // The pause: the field takes the keyboard.
        #expect(await wait(hosted) { nickFieldHasKeyboard(hosted) }, "once the typing pauses")
    }

    /// Only typing in the console's own message box holds the field back,
    /// and only until it pauses.
    @Test func onlyTypingInTheConsoleHoldsTheFieldBack() {
        let uiState = UIState()
        let network = UUID()
        let console = BufferID(networkID: network, foldedName: "*")
        let vela = BufferID(networkID: network, foldedName: "#vela")
        let now = Date()
        #expect(NickQuestion.typingWait(console: console, uiState: uiState, now: now) == nil, "nothing typed")
        uiState.lastTypedAt = now.addingTimeInterval(-1)
        uiState.lastTypedBufferID = vela
        #expect(NickQuestion.typingWait(console: console, uiState: uiState, now: now) == nil, "typed elsewhere: you came to the console")
        uiState.lastTypedBufferID = console
        let wait = NickQuestion.typingWait(console: console, uiState: uiState, now: now)
        #expect(wait.map { abs($0 - (NickQuestion.typingPause - 1)) < 0.001 } == true, "the rest of the pause: \(String(describing: wait))")
        uiState.lastTypedAt = now.addingTimeInterval(-NickQuestion.typingPause - 0.1)
        #expect(NickQuestion.typingWait(console: console, uiState: uiState, now: now) == nil, "after the pause")
    }

    // MARK: Not Now

    /// Not Now (Esc) in the console's tile, then a click in #vela's: the
    /// question stays put off, and #vela keeps the keyboard. Back in the
    /// console's tile it asks again; and after the tiles leave the screen
    /// (Discover) and come back, it asks again too.
    @Test func notNowLastsUntilYouComeBackToTheConsole() async throws {
        let hosted = try await hostConsoleBesideVela(active: 1)
        defer { hosted.close() }
        let libera = try hosted.session("Libera.Chat")
        hosted.app.showNickRequestForDemo(selectsConsole: false)
        #expect(await wait(hosted) { nickFieldHasKeyboard(hosted) }, "the console's tile is active")
        try await hosted.press(.escape)
        #expect(await wait(hosted, timeout: .seconds(10)) { !sheetShows(hosted) }, "put off")
        #expect(hosted.uiState.nickQuestionPutOff?.sessionID == libera.id)
        try await hosted.settle()

        // Into #vela's tile.
        try await clickInTile(2, of: 2, hosted)
        #expect(await wait(hosted) { hosted.app.selectedBuffer?.name == "#vela" })
        hosted.uiState.focusInput()
        #expect(await wait(hosted) { messageBoxWithKeyboard(hosted) == "Message #vela" })
        try await Task.sleep(for: .milliseconds(500))
        #expect(hosted.uiState.nickQuestionPutOff?.sessionID == libera.id, "still put off")
        #expect(!sheetShows(hosted), "no sheet over the console")
        #expect(messageBoxWithKeyboard(hosted) == "Message #vela")
        // ⌘[ and ⌘] between #vela's tile and an empty one leave it put off too.
        TileActions.split(.bottom, app: hosted.app, uiState: hosted.uiState)
        try await hosted.settle()
        TileActions.adjacent(forward: false, app: hosted.app, uiState: hosted.uiState)
        try await hosted.settle()
        #expect(hosted.app.selectedBuffer?.name == "#vela")
        #expect(hosted.uiState.nickQuestionPutOff?.sessionID == libera.id, "still put off")
        if let empty = hosted.app.tileGroup?.layout.tiles.first(where: { $0.bufferID == nil }) {
            _ = hosted.app.closeTile(empty.id)
        }
        try await hosted.settle()

        // Back in the console's tile: asked again.
        TileActions.activate(try #require(hosted.app.tileGroup?.layout.tiles.first?.id), app: hosted.app, uiState: hosted.uiState)
        #expect(await wait(hosted, timeout: .seconds(10)) { sheetShows(hosted) }, "asked again in the console")
        #expect(hosted.uiState.nickQuestionPutOff == nil)

        // Put off again, from #vela's tile; then the tiles leave the screen
        // and come back: asked again, over the console, without the
        // keyboard (#vela's tile is the active one).
        hosted.uiState.putOffNickQuestion(session: libera.id, request: try #require(libera.nickRequest))
        TileActions.activate(try #require(hosted.app.tileGroup?.layout.tiles.last?.id), app: hosted.app, uiState: hosted.uiState)
        try await hosted.settle()
        #expect(hosted.uiState.nickQuestionPutOff != nil)
        hosted.app.clearSelection()
        try await hosted.settle()
        #expect(!hosted.app.isShown(libera.serverBuffer.id), "the tiles are parked")
        #expect(hosted.uiState.nickQuestionPutOff != nil, "away from the console: still put off")
        hosted.app.select(try #require(libera.buffer(named: "#vela")))
        try await hosted.settle()
        #expect(hosted.app.isShown(libera.serverBuffer.id))
        #expect(hosted.uiState.nickQuestionPutOff == nil, "back on screen: asked again")
        #expect(await wait(hosted, timeout: .seconds(10)) { sheetShows(hosted) })
    }

    /// The rule itself: selecting or activating the console, or its coming
    /// back on screen, asks again; anything else leaves it put off.
    @Test func aPutOffQuestionComesBackOnlyAtItsConsole() throws {
        let app = AppModel.demo()
        let uiState = UIState()
        let libera = try #require(app.sessions.first { $0.displayName == "Libera.Chat" })
        app.showNickRequestForDemo(selectsConsole: false)
        let request = try #require(libera.nickRequest)
        let console = libera.serverBuffer.id
        let vela = try #require(libera.buffer(named: "#vela")).id
        let swift = try #require(libera.buffer(named: "#swift")).id
        uiState.putOffNickQuestion(session: libera.id, request: request)

        uiState.nickQuestionSelectionChanged(to: vela, app: app)
        uiState.nickQuestionSelectionChanged(to: nil, app: app)
        uiState.nickQuestionScreenChanged(from: [console, vela], to: [console, swift], app: app)
        uiState.nickQuestionScreenChanged(from: [console, vela], to: [vela], app: app)
        #expect(uiState.nickQuestionPutOff != nil, "other tiles, other conversations, the console leaving")

        uiState.nickQuestionScreenChanged(from: [vela], to: [console, vela], app: app)
        #expect(uiState.nickQuestionPutOff == nil, "the console back on screen")

        uiState.putOffNickQuestion(session: libera.id, request: request)
        uiState.nickQuestionSelectionChanged(to: console, app: app)
        #expect(uiState.nickQuestionPutOff == nil, "the console selected, or its tile made active")
    }
}
