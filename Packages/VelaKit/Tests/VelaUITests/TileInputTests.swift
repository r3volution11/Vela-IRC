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

    /// Esc in an empty tile's field with nothing typed, or its ×, closes
    /// the tile, and the keyboard goes to the tile that takes over, as
    /// Close Tile puts it there. It went nowhere.
    @Test(arguments: [true, false])
    func closingAnEmptyTilePutsTheKeysInTheTileThatTakesOver(_ byEscape: Bool) async throws {
        let hosted = try await KeyboardHostedWindow.show(size: CGSize(width: 1400, height: 800), configure: { app in
            let session = app.sessions.first { $0.displayName == "Libera.Chat" }!
            app.select(session.buffer(named: "#vela")!)
            app.split(.trailing, showing: session.buffer(named: "#swift")!)
        }, actsAsKey: true)
        defer { hosted.close() }
        try await hosted.settle()
        #expect(hosted.app.selectedBuffer?.name == "#swift")
        TileActions.split(.trailing, app: hosted.app, uiState: hosted.uiState)
        let empty = hosted.app.activeTileID
        #expect(hosted.app.tileGroup?.layout.tile(empty)?.bufferID == nil, "a new, empty tile")
        let inField = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.fieldEditorHasFocus }
        #expect(inField, "its field has the keyboard")

        if byEscape {
            try await hosted.press(.escape)
        } else {
            try await hosted.click("Close Tile")
        }
        let closed = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            hosted.app.tileGroup?.layout.tile(empty) == nil
        }
        #expect(closed, "the empty tile closed")
        #expect(hosted.app.tileGroup?.layout.count == 2)
        #expect(hosted.app.selectedBuffer?.name == "#swift", "#swift, active before, took over")
        let messageBox = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            (hosted.window.firstResponder as? ComposerNSTextView)?.accessibilityLabel() == "Message #swift"
        }
        #expect(messageBox, "the keyboard went to #swift's message box")
    }
}

// MARK: Scrolling another tile

extension LinkSelectionTests.TileHostedTests {
    /// The list showing `name`, by its controller (through its key view).
    private func listController(_ name: String, in hosted: KeyboardHostedWindow) -> MessageListController? {
        KeyboardHostedWindow.findAll(in: hosted.host) { $0 is MessageKeyView }
            .compactMap { ($0 as? MessageKeyView)?.handler?.controller }
            .first { $0.buffer.name == name && $0.isShown }
    }

    /// A trackpad swipe of `distance` points at `point` in the window (its
    /// began, changed and ended phases, as the scroll benchmark sends
    /// them), through the app, whose monitors see it (`TileClickMonitor`),
    /// and the window. An event made this way belongs to no window: its
    /// location on screen, flipped, is its location in the window
    /// (`MessageListFuzzTests`).
    private func swipe(_ distance: Int32, at point: CGPoint, in hosted: KeyboardHostedWindow) async throws {
        let location = CGPoint(x: point.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - point.y)
        let steps: Int32 = 8
        for index in 0...steps {
            let event = try #require(CGEvent(
                scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1,
                wheel1: index == steps ? 0 : distance / steps, wheel2: 0, wheel3: 0
            ))
            event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            event.setIntegerValueField(.scrollWheelEventScrollPhase, value: index == 0 ? 1 : index == steps ? 4 : 2)
            event.location = location
            let scroll = try #require(NSEvent(cgEvent: event))
            NSApp.sendEvent(scroll)
            hosted.window.sendEvent(scroll)
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// Typing in #swift's tile, a trackpad's scroll in #vela's changes
    /// nothing else: #swift's tile stays active, with the keyboard in its
    /// box, and what's typed next goes there. A click in #vela's tile makes
    /// it the active one.
    @Test func scrollingAnotherTileLeavesTheKeysWhereTheyAre() async throws {
        let hosted = try await hostKeyTiles(["#swift", "#vela"], active: 1)
        defer { hosted.close() }
        hosted.uiState.focusInput()
        #expect(await waitForMessageBox(hosted, "Message #swift"))
        let swiftTile = try tile("#swift", in: hosted)
        let vela = try #require(listController("#vela", in: hosted))
        let scrollView = try #require(vela.scrollView)
        let frame = scrollView.convert(scrollView.bounds, to: nil)
        let point = CGPoint(x: frame.midX, y: frame.midY)

        // (A window off screen draws no frames, which a swipe's scrolling
        // waits for: the list stays put, but everything else sees it.)
        var seen = 0
        let probe = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            seen += 1
            return event
        }
        try await swipe(400, at: point, in: hosted)
        try await swipe(-400, at: point, in: hosted)
        try await hosted.settle()
        if let probe { NSEvent.removeMonitor(probe) }
        #expect(seen == 18, "the app's monitors saw the swipes")
        #expect(hosted.app.activeTileID == swiftTile, "#swift's tile is still the active one")
        #expect(focusedMessageBox(hosted) == "Message #swift", "with the keyboard")
        try await hosted.press(.text("still"))
        #expect(messageBox("#swift", in: hosted)?.string == "still")
        #expect(messageBox("#vela", in: hosted)?.string.isEmpty == true)

        // A click in #vela's tile: its tile is active. Only on macOS 27 and
        // later: the click lands on message text, which macOS 26 can draw as
        // a SelectionTextField, and its own mouse-tracking loop waits for a
        // release a sent click never gives it, so the test hung there
        // (`.needsTextInteraction`).
        guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27 else { return }
        let accept: @convention(block) (AnyObject, NSEvent?) -> Bool = { _, _ in true }
        class_addMethod(type(of: hosted.host), #selector(NSView.acceptsFirstMouse(for:)), imp_implementationWithBlock(accept), "c@:@")
        for (number, type) in [NSEvent.EventType.leftMouseDown, .leftMouseUp].enumerated() {
            NSApp.sendEvent(try #require(NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: hosted.window.windowNumber, context: nil, eventNumber: 62300 + number, clickCount: 1,
                pressure: type == .leftMouseUp ? 0 : 1
            )))
        }
        let activated = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            hosted.app.selectedBuffer?.name == "#vela"
        }
        #expect(activated, "a click makes #vela's tile active")
    }

    // MARK: Switching tiles quickly

    /// ⌘] then ⌘[ ⌘[ back to back: the keyboard ends in #vela-offtopic's
    /// box, its tile stays the active one, and what's typed goes there.
    /// #swift's box, which took the keyboard for ⌘], made its tile the
    /// active one again as it said so, after ⌘[ ⌘[ had moved on (#57): the
    /// keys were in #vela-offtopic's box, the active tile was #swift's,
    /// and typing went to #swift. And ⌘[ ⌘[ before the window updates
    /// leave the keyboard in #vela's box, not in #swift's on the way. A
    /// few rounds, since the first depends on when the box says so.
    @Test func switchingTilesQuicklyKeepsTheKeyboardInTheActiveTile() async throws {
        let hosted = try await hostKeyTiles(["#vela", "#swift", "#vela-offtopic"], active: 1)
        defer { hosted.close() }
        let (app, uiState) = (hosted.app, hosted.uiState)
        let vela = try tile("#vela", in: hosted)
        let offtopic = try tile("#vela-offtopic", in: hosted)
        uiState.focusInput()
        #expect(await waitForMessageBox(hosted, "Message #vela"))

        for (round, letter) in ["a", "b", "c"].enumerated() {
            TileActions.adjacent(forward: true, app: app, uiState: uiState)
            #expect(await waitForMessageBox(hosted, "Message #swift"), "round \(round + 1): ⌘] to #swift")
            TileActions.adjacent(forward: false, app: app, uiState: uiState)
            TileActions.adjacent(forward: false, app: app, uiState: uiState)
            #expect(await waitForMessageBox(hosted, "Message #vela-offtopic"), "round \(round + 1): ⌘[ ⌘[ round to #vela-offtopic")
            // Long enough for #swift's box to have said it took the keyboard.
            try await hosted.settle()
            #expect(app.activeTileID == offtopic, "round \(round + 1): #vela-offtopic's tile is still the active one")
            #expect(focusedMessageBox(hosted) == "Message #vela-offtopic", "round \(round + 1): with the keyboard")
            try await hosted.press(.text(letter))
            #expect(focusedMessageBox(hosted) == "Message #vela-offtopic", "round \(round + 1): typing left it there")
            TileActions.activate(vela, app: app, uiState: uiState)
            #expect(await waitForMessageBox(hosted, "Message #vela"))
        }
        #expect(messageBox("#vela-offtopic", in: hosted)?.string == "abc", "what was typed went to #vela-offtopic")
        #expect(messageBox("#swift", in: hosted)?.string.isEmpty == true)
        #expect(messageBox("#vela", in: hosted)?.string.isEmpty == true)

        // From #vela-offtopic, ⌘[ ⌘[ in one go: #swift, then #vela.
        TileActions.activate(offtopic, app: app, uiState: uiState)
        #expect(await waitForMessageBox(hosted, "Message #vela-offtopic"))
        TileActions.adjacent(forward: false, app: app, uiState: uiState)
        TileActions.adjacent(forward: false, app: app, uiState: uiState)
        #expect(await waitForMessageBox(hosted, "Message #vela"))
        try await hosted.settle()
        #expect(app.activeTileID == vela, "#vela's tile is the active one")
        #expect(focusedMessageBox(hosted) == "Message #vela", "with the keyboard")
        try await hosted.press(.text("d"))
        #expect(messageBox("#vela", in: hosted)?.string == "d")
        #expect(messageBox("#swift", in: hosted)?.string.isEmpty == true)
    }
}

/// A finger on the tiles on iPhone and iPad: a tap makes its tile active,
/// a scroll doesn't (`TileTouch`).
@Suite("Tiles: a tap or a scroll")
struct TileTouchTests {
    @Test func aHeaderOrAButtonActivatesAsTheFingerLands() {
        #expect(TileTouch.landing(onScrollingView: false, isGliding: false) == .activates)
    }

    @Test func theMessagesWait() {
        #expect(TileTouch.landing(onScrollingView: true, isGliding: false) == .waits)
    }

    /// A touch that stops a list gliding from a flick is part of scrolling.
    @Test func stoppingAFlickIsAScroll() {
        #expect(TileTouch.landing(onScrollingView: true, isGliding: true) == .scrolls)
    }

    @Test func aTapActivates() {
        var touch = TileTouch(start: CGPoint(x: 100, y: 200))
        touch.moved(to: CGPoint(x: 104, y: 207))
        #expect(touch.activates, "a finger shifts a little in a tap")
    }

    @Test func aScrollOrADragDoesnt() {
        for end in [CGPoint(x: 100, y: 140), CGPoint(x: 100, y: 211), CGPoint(x: 120, y: 200)] {
            var touch = TileTouch(start: CGPoint(x: 100, y: 200))
            touch.moved(to: end)
            #expect(!touch.activates, "to \(end)")
            // And back where it began, it's still a scroll.
            touch.moved(to: touch.start)
            #expect(!touch.activates)
        }
    }

    @Test func aSecondFingerIsAScroll() {
        var touch = TileTouch(start: .zero)
        touch.addedFinger()
        #expect(!touch.activates)
    }

    /// Held still, a touch activates before a message's menu opens (half
    /// a second), so its actions are the tile's.
    @Test func aTouchAndHoldActivatesBeforeTheMenuOpens() {
        #expect(TileTouch.pressDelay < .milliseconds(500))
        #expect(TileTouch.pressDelay > .milliseconds(150), "longer than a tap")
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

    /// Mention in the members panel on iPhone, showing #swift's members:
    /// the nick is for #swift's message box, in #swift's tile, and the
    /// panel goes as the keyboard comes up there. Where the member list is
    /// beside the conversation (the Mac, an iPad with room), it stays.
    @Test func mentionFromTheMembersPanelPutsItAway() throws {
        let (app, session, _, swift) = try tiles()
        let uiState = UIState()
        uiState.isCompactLayout = true
        uiState.compactPanel = .members
        let actions = UserMenuActions(app: app, uiState: uiState, session: session, buffer: swift)
        actions.perform(.mention, on: [actions.target(nick: "mina")])
        #expect(uiState.compactPanel == nil, "the panel went")
        #expect(uiState.mentionRequest?.nick == "mina")
        #expect(uiState.mentionRequest?.bufferID == swift.id, "for #swift's message box")
        #expect(app.selectedBuffer === swift, "in #swift's tile, the active one")

        let wide = UIState()
        let shown = app.settings.memberListShown
        UserMenuActions(app: app, uiState: wide, session: session, buffer: swift)
            .perform(.mention, on: [actions.target(nick: "mina")])
        #expect(wide.mentionRequest?.nick == "mina")
        #expect(app.settings.memberListShown == shown, "the member list beside the conversation stays")
    }

    /// Members from #swift's header on iPhone (its button, the More menu's
    /// Members, VoiceOver's Show Members), with #vela active: the panel
    /// shows the active tile's channel, so #swift's tile becomes active and
    /// the panel shows #swift's members, not #vela's.
    @Test func membersFromATileShowThatTilesMembers() throws {
        let (app, _, vela, swift) = try tiles()
        let uiState = UIState()
        let shell = CompactShell(
            showsSidebarButton: false, showsMembersButton: true,
            toggleSidebar: {}, toggleMembers: { uiState.toggleCompactPanel(.members, selectedNetwork: nil) }
        )
        let swiftTile = try #require(app.tileGroup?.layout.tile(showing: swift.id)?.id)
        let velaTile = try #require(app.tileGroup?.layout.tile(showing: vela.id)?.id)

        TileActions.toggleMembers(from: swiftTile, app: app, uiState: uiState, shell: shell)
        #expect(app.selectedBuffer === swift, "the panel shows #swift's members")
        #expect(uiState.compactPanel == .members)
        // In the active tile, it shows and hides.
        TileActions.toggleMembers(from: swiftTile, app: app, uiState: uiState, shell: shell)
        #expect(uiState.compactPanel == nil)
        TileActions.toggleMembers(from: swiftTile, app: app, uiState: uiState, shell: shell)
        // From another tile with the panel out: that tile's, still out.
        TileActions.toggleMembers(from: velaTile, app: app, uiState: uiState, shell: shell)
        #expect(app.selectedBuffer === vela)
        #expect(uiState.compactPanel == .members)
    }
}
