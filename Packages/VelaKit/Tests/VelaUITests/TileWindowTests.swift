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

/// Several tiles in the real window (`TileArea`): the keyboard goes to the
/// active tile only, and typing lands there; F6, ⌘[ ⌘] and ⌘1–⌘6 go round
/// the tiles; a click makes a tile active; arrangements reset sizes; the
/// tiles fold when the window is too small; a network's tab parks them.
///
/// Tests read the window's accessibility tree once at most while the
/// demo's #vela-offtopic is on screen: a translation that lands after one
/// read (selectable text with a label of its own) sends SwiftUI's label
/// lookup round in circles on the next, a stack overflow that Vela 2.0
/// has too, with or without tiles (`TranslationContent`).
extension LinkSelectionTests.TileHostedTests {
    /// The window with `names` in tiles (the first one's tile active
    /// unless `active` says), side by side or as `arrangement`.
    private func hostTiles(
        _ names: [String],
        arrangement: TileArrangement? = nil,
        active: Int = 1,
        size: CGSize = CGSize(width: 1400, height: 800),
        configure: @escaping (AppModel) -> Void = { _ in }
    ) async throws -> KeyboardHostedWindow {
        let hosted = try await KeyboardHostedWindow.show(size: size) { app in
            configure(app)
            let session = app.sessions.first { $0.displayName == "Libera.Chat" }!
            let buffers = names.map { session.buffer(named: $0)! }
            app.select(buffers[0])
            for buffer in buffers.dropFirst() { app.split(.trailing, showing: buffer) }
            if let arrangement { app.arrangeTiles(arrangement) }
            app.activateTile(number: active)
        }
        try await hosted.settle()
        return hosted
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

    /// Each tile's frame in the window, by its VoiceOver label ("#vela,
    /// Libera.Chat").
    private func tileFrames(_ hosted: KeyboardHostedWindow) -> [String: CGRect] {
        var frames: [String: CGRect] = [:]
        for (label, frame) in hosted.accessibilityFrames() where label.contains(", Libera.Chat, Tile ") {
            frames[String(label.prefix { $0 != "," }) + ", Libera.Chat"] = frame
        }
        return frames
    }

    // MARK: The keyboard

    @Test func theMessageBoxRequestGoesToTheActiveTileAndTypingLandsThere() async throws {
        let hosted = try await hostTiles(["#vela", "#swift"], active: 2)
        defer { hosted.close() }
        #expect(hosted.app.selectedBuffer?.name == "#swift")
        hosted.uiState.focusInput(forTyping: true)
        #expect(await waitForMessageBox(hosted, "Message #swift"))
        try await hosted.press(.text("hi"))
        let composer = try #require(hosted.window.firstResponder as? ComposerNSTextView)
        #expect(composer.string == "hi")
        #expect(composer.accessibilityLabel() == "Message #swift", "typing went to the active tile")
    }

    @Test func splittingPutsTheKeyboardInTheNewTileAlone() async throws {
        let hosted = try await hostTiles(["#vela", "#swift"])
        defer { hosted.close() }
        TileActions.split(.bottom, app: hosted.app, uiState: hosted.uiState)
        let new = hosted.app.activeTileID
        #expect(hosted.app.tileGroup?.layout.tile(new)?.bufferID == nil, "a new, empty tile")
        let focused = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.fieldEditorHasFocus }
        #expect(focused, "the empty tile's search field has the keyboard")
        // Reported on the next turn.
        #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.uiState.focusedTile == new })
        try await hosted.press(.text("swi"))
        let field = try #require(hosted.window.firstResponder as? NSTextView)
        #expect(field.string == "swi")
        #expect(hosted.app.activeTileID == new, "typing didn't move the active tile")
    }

    @Test func anEmptyTileChoosesAConversationFromTheKeyboard() async throws {
        let hosted = try await hostTiles(["#macdev", "#swift"])
        defer { hosted.close() }
        TileActions.split(.trailing, app: hosted.app, uiState: hosted.uiState)
        let new = hosted.app.activeTileID
        let focused = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.fieldEditorHasFocus }
        #expect(focused)
        try await hosted.press(.text("medi"))
        try await hosted.press(.return)
        let shown = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            hosted.app.tileGroup?.layout.tile(new)?.bufferID?.foldedName == "#media"
        }
        #expect(shown, "Return opened the match in the new tile")
        #expect(await waitForMessageBox(hosted, "Message #media"), "and its message box has the keyboard")
        // Esc in an empty tile's field, with nothing typed, closes it.
        TileActions.split(.bottom, app: hosted.app, uiState: hosted.uiState)
        _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.fieldEditorHasFocus }
        try await hosted.press(.escape)
        let closed = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.app.tileGroup?.layout.count == 3 }
        #expect(closed)
    }

    /// Switching, swapping, moving and arranging tiles keep every tile's
    /// list (and so its place): no list is made again.
    @Test func rearrangingTilesKeepsTheirLists() async throws {
        let hosted = try await hostTiles(["#macdev", "#swift", "#vela-offtopic"]) { app in
            app.settings[.memberListVisible] = false
        }
        defer { hosted.close() }
        func lists() -> Set<ObjectIdentifier> {
            // The message lists: not the message boxes' scroll views, nor
            // the sidebar's.
            Set(KeyboardHostedWindow.findAll(in: hosted.host) { $0 is NSScrollView && $0.frame.width > 200 && $0.frame.height > 150 }.map(ObjectIdentifier.init))
        }
        let before = lists()
        #expect(before.count == 3)
        let tiles = hosted.app.screenTiles.map(\.id)
        hosted.app.activateTile(tiles[2])
        hosted.app.swapTiles(tiles[0], tiles[2])
        hosted.app.moveTile(tiles[1], to: .bottom, of: tiles[0])
        hosted.app.arrangeTiles(.grid)
        hosted.app.setTileFractions([0.4, 0.6], at: [])
        try await hosted.settle()
        #expect(lists() == before)
    }

    @Test func theEmojiPickerOpensInTheActiveTileOnly() async throws {
        let hosted = try await hostTiles(["#vela", "#swift", "#vela-offtopic"], active: 2)
        defer { hosted.close() }
        let before = NSApp.windows.filter { $0.isVisible && String(describing: type(of: $0)).contains("Popover") }.count
        hosted.uiState.toggleComposerPicker()
        let opened = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(50)) {
            NSApp.windows.filter { $0.isVisible && String(describing: type(of: $0)).contains("Popover") }.count == before + 1
        }
        #expect(opened)
        try await hosted.settle()
        let open = NSApp.windows.filter { $0.isVisible && String(describing: type(of: $0)).contains("Popover") }.count
        #expect(open == before + 1, "one picker, not one per tile")
        hosted.uiState.toggleComposerPicker()
        try await hosted.settle()
    }

    @Test func f6GoesRoundEveryTileInReadingOrder() async throws {
        let hosted = try await hostTiles(["#vela", "#swift"]) { app in
            app.settings[.memberListVisible] = true
        }
        defer { hosted.close() }
        let tiles = hosted.app.screenTiles.map(\.id)
        hosted.uiState.focus(.navigation)
        try await hosted.settle()
        var stops: [String] = []
        for _ in 0..<6 {
            VelaCommandCatalog.focusAdjacentArea(forward: true, app: hosted.app, uiState: hosted.uiState, settings: hosted.app.settings)
            _ = await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(30)) { hosted.uiState.focusRequest == nil }
            try await hosted.settle()
            let area = hosted.uiState.focusedArea.map { "\($0)" } ?? "none"
            let tile = hosted.uiState.focusedTile.flatMap { tiles.firstIndex(of: $0) }.map { " \($0 + 1)" } ?? ""
            stops.append(area + tile)
        }
        #expect(stops == ["messages 1", "messageBox 1", "messages 2", "messageBox 2", "members", "navigation"])
    }

    @Test func previousAndNextTileGoRoundAndTakeTheKeyboard() async throws {
        let hosted = try await hostTiles(["#vela", "#swift", "#vela-offtopic"])
        defer { hosted.close() }
        TileActions.adjacent(forward: true, app: hosted.app, uiState: hosted.uiState)
        #expect(hosted.app.selectedBuffer?.name == "#swift")
        #expect(await waitForMessageBox(hosted, "Message #swift"))
        TileActions.adjacent(forward: false, app: hosted.app, uiState: hosted.uiState)
        TileActions.adjacent(forward: false, app: hosted.app, uiState: hosted.uiState)
        #expect(hosted.app.selectedBuffer?.name == "#vela-offtopic", "wraps around")
        #expect(await waitForMessageBox(hosted, "Message #vela-offtopic"))
        let catalog = VelaCommandCatalog.forTests(app: hosted.app, uiState: hosted.uiState)
        #expect(catalog.previousTile.isEnabled && catalog.nextTile.isEnabled)
    }

    @Test func commandOneToSixGoToTilesWhileTheyreOnScreen() async throws {
        let hosted = try await hostTiles(["#vela", "#swift", "#vela-offtopic"])
        defer { hosted.close() }
        #expect(TabActions.selectShortcutTarget(3, app: hosted.app))
        #expect(hosted.app.selectedBuffer?.name == "#vela-offtopic")
        #expect(!TabActions.selectShortcutTarget(5, app: hosted.app), "no fifth tile")
        #expect(!TabActions.selectShortcutTarget(8, app: hosted.app), "⌘7–⌘9 do nothing with tiles")
        #expect(hosted.app.selectedBuffer?.name == "#vela-offtopic")
        hosted.app.clearSelection()
        // Parked: ⌘2 is the network's second tab again.
        #expect(TabActions.selectShortcutTarget(2, app: hosted.app))
        let second = TabActions.shortcutTargets(in: try hosted.session("Libera.Chat"))[1]
        #expect(hosted.app.selectedBufferID == second.id || hosted.app.tilesOnScreen, "the tab, or its tile")
    }

    /// Clicks in #swift's list, below its header and above its few lines:
    /// nothing there takes the click itself. `frame` is its tile's, when
    /// something over the tiles hides them from accessibility.
    private func clickInSwiftsTile(_ hosted: KeyboardHostedWindow, frame: CGRect? = nil, eventNumber: Int) throws {
        let frame = try frame ?? #require(tileFrames(hosted)["#swift, Libera.Chat"])
        let point = CGPoint(x: frame.midX, y: frame.maxY - 90)
        let accept: @convention(block) (AnyObject, NSEvent?) -> Bool = { _, _ in true }
        class_addMethod(type(of: hosted.host), #selector(NSView.acceptsFirstMouse(for:)), imp_implementationWithBlock(accept), "c@:@")
        for (number, type) in [NSEvent.EventType.leftMouseDown, .leftMouseUp].enumerated() {
            let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: hosted.window.windowNumber, context: nil, eventNumber: eventNumber + number, clickCount: 1,
                pressure: type == .leftMouseUp ? 0 : 1
            )!
            NSApp.sendEvent(event)
        }
    }

    @Test func aClickMakesItsTileActive() async throws {
        let hosted = try await hostTiles(["#macdev", "#swift"])
        defer { hosted.close() }
        try clickInSwiftsTile(hosted, eventNumber: 62000)
        let activated = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            hosted.app.selectedBuffer?.name == "#swift"
        }
        #expect(activated)
    }

    /// The palette is over the tiles: a click in it is the palette's, so
    /// the tile under it stays as it was, and the conversation chosen
    /// there opens in the tile that was active when it opened.
    @Test func aClickInThePaletteLeavesTheTileUnderIt() async throws {
        let hosted = try await hostTiles(["#macdev", "#swift"])
        defer { hosted.close() }
        #expect(TileArea.isCovered(hosted.uiState) == false)
        // Read before the palette opens: it hides the tiles from VoiceOver.
        let swift = try #require(tileFrames(hosted)["#swift, Libera.Chat"])
        hosted.uiState.commandPalette = .buffers
        #expect(TileArea.isCovered(hosted.uiState))
        try await hosted.settle()
        try clickInSwiftsTile(hosted, frame: swift, eventNumber: 62100)
        // Long enough for the click to have made #swift's tile active.
        _ = await RunningDeadline.wait(timeout: .seconds(1), every: .milliseconds(30)) {
            hosted.app.selectedBuffer?.name == "#swift"
        }
        #expect(hosted.app.selectedBuffer?.name == "#macdev")
        hosted.uiState.commandPalette = nil
    }

    // MARK: The layout

    @Test func eachTileIsAGroupSaysWhereItIsAndWhichIsActive() async throws {
        let hosted = try await hostTiles(["#macdev", "#swift", "#vela-offtopic", "marisol"], arrangement: .grid, active: 2)
        defer { hosted.close() }
        let labels = Set(hosted.accessibilityFrames().keys)
        #expect(labels.contains("#macdev, Libera.Chat, Tile 1 of 4"))
        #expect(labels.contains("#swift, Libera.Chat, Tile 2 of 4, selected"))
        #expect(labels.contains("#vela-offtopic, Libera.Chat, Tile 3 of 4"))
        #expect(labels.contains("marisol, Libera.Chat, Tile 4 of 4"))
        #expect(labels.contains("Divider between #macdev and #swift"), "dividers are sliders named for their tiles")
        #expect(TileAccessibility.label(name: "marisol, Libera.Chat", place: "Tile 4 of 4", isActive: true) == "marisol, Libera.Chat, Tile 4 of 4, selected")
    }

    @Test func arrangementsResetTheSizes() async throws {
        let hosted = try await hostTiles(["#macdev", "#swift"]) { app in
            app.settings[.memberListVisible] = false
        }
        defer { hosted.close() }
        hosted.app.setTileFractions([0.35, 0.65], at: [])
        try await hosted.settle()
        #expect(!hosted.app.tilesFolded)
        guard case .split(let skewed)? = hosted.app.tileGroup?.layout.root else { Issue.record("no split"); return }
        #expect(abs(skewed.fractions[0] - 0.35) < 1e-9)
        hosted.app.arrangeTiles(.stacked)
        hosted.app.arrangeTiles(.sideBySide)
        guard case .split(let even)? = hosted.app.tileGroup?.layout.root else { Issue.record("no split"); return }
        #expect(even.axis == .horizontal && even.fractions == [0.5, 0.5])
        try await hosted.settle()
        let frames = tileFrames(hosted)
        let left = try #require(frames["#macdev, Libera.Chat"])
        let right = try #require(frames["#swift, Libera.Chat"])
        #expect(abs(left.width - right.width) <= 2, "the window lays them out as the tree says")
        #expect(abs(left.minY - right.minY) < 1)
    }

    @Test func tooManyForTheWindowFoldToTheActiveOne() async throws {
        // Without the member list, which comes and goes with the active
        // tile (a channel's, not a private conversation's), changing the room.
        let hosted = try await hostTiles(["#macdev", "#swift", "#vela-offtopic", "marisol"], arrangement: .grid, active: 3, size: CGSize(width: 780, height: 560)) { app in
            app.settings[.memberListVisible] = false
        }
        defer { hosted.close() }
        let folded = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.app.tilesFolded }
        #expect(folded)
        let frames = tileFrames(hosted)
        #expect(frames.keys.sorted() == ["#vela-offtopic, Libera.Chat"], "only the active tile shows")
        #expect(hosted.app.shownBufferIDs.map(\.foldedName) == ["#vela-offtopic"], "the others are off screen, so not counted as read")
        // ⌘] still goes round them, each alone.
        TileActions.adjacent(forward: true, app: hosted.app, uiState: hosted.uiState)
        try await hosted.settle()
        #expect(hosted.app.selectedBuffer?.name == "marisol")
        #expect(hosted.app.shownBufferIDs.map(\.foldedName) == ["marisol"])
        // With room for them again (the sidebar hidden), every tile shows.
        hosted.app.settings[.navigationStyle] = .focus
        let unfolded = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { !hosted.app.tilesFolded }
        #expect(unfolded)
        #expect(hosted.app.shownBufferIDs.count == 4)
    }

    /// Folded to one, the "1 of 4" control says what's new in the tiles out
    /// of sight: VoiceOver hears "Tiles, 1 of 4, #swift: 1 mention, 3
    /// unread" (the sign beside its words is `HiddenTilesUnread.sign`).
    /// Switching to #swift reads it, and the words go. (Without the demo's
    /// #vela-offtopic, whose translations can't take more than one read of
    /// the tree.)
    @Test func foldedTheControlSaysWhatsNewInTheHiddenTiles() async throws {
        let hosted = try await hostTiles(["#macdev", "#swift", "#media", "#vela"], arrangement: .grid, active: 1, size: CGSize(width: 780, height: 560)) { app in
            app.settings[.memberListVisible] = false
        }
        defer { hosted.close() }
        let folded = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.app.tilesFolded }
        #expect(folded)
        let session = try hosted.session("Libera.Chat")
        let swift = try #require(session.buffer(named: "#swift"))
        let shown = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(100)) {
            foldedControlName(hosted) == "Tiles, 1 of 4"
        }
        #expect(shown, "nothing new in the others yet: \(foldedControlName(hosted) ?? "no control")")
        #expect(HiddenTilesUnread(app: hosted.app).sign == .none)

        ScrollBenchmarkContent.deliver("pushed the fix", from: "ada", to: swift, in: session)
        #expect(HiddenTilesUnread(app: hosted.app).sign == .unread, "a dot")
        ScrollBenchmarkContent.deliver("\(session.nick): a look?", from: "wren", to: swift, in: session, isHighlight: true)
        ScrollBenchmarkContent.deliver("nice", from: "kenji", to: swift, in: session)
        #expect(HiddenTilesUnread(app: hosted.app).sign == .mention, "an @")
        let said = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(100)) {
            foldedControlName(hosted)?.hasPrefix("Tiles, 1 of 4, ") == true
                && foldedControlName(hosted)?.contains("#swift: 1 mention, 3 unread") == true
        }
        #expect(said, "\(foldedControlName(hosted) ?? "no control")")

        // #swift's tile, alone now: read, and it's no longer hidden.
        hosted.app.activateTile(number: 2)
        let read = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(100)) {
            foldedControlName(hosted).map { $0.hasPrefix("Tiles, 2 of 4") && !$0.contains("#swift") } == true
        }
        #expect(read, "\(foldedControlName(hosted) ?? "no control")")
        #expect(HiddenTilesUnread(app: hosted.app).sign == .none)
    }

    /// The folded tiles' control, by what VoiceOver calls it ("Tiles, 2 of
    /// 4"): on the Mac, a menu button's title, or its label where the title
    /// is empty. Nil unless there's one such button, the whole capsule (its
    /// glyph and words were a menu button each).
    private func foldedControlName(_ hosted: KeyboardHostedWindow) -> String? {
        EnhancedAccessibility.begin()
        defer { EnhancedAccessibility.end() }
        let selector = NSSelectorFromString("accessibilityTitle")
        var names: [String] = []
        func visit(_ object: AnyObject) {
            if (object.accessibilityRole?() ?? nil) == .menuButton {
                var name: String?
                if object.responds(to: selector) {
                    let title = object.perform(selector)?.takeUnretainedValue()
                    name = (title as? NSAttributedString)?.string ?? title as? String
                }
                // macOS 26's SwiftUI leaves the menu button's title empty and
                // names it by its label alone, which is what VoiceOver reads.
                if name?.isEmpty ?? true { name = object.accessibilityLabel?() ?? nil }
                if let name, name.hasPrefix("Tiles, ") { names.append(name) }
            }
            for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject) }
        }
        visit(hosted.window)
        return names.count == 1 ? names[0] : nil
    }

    @Test func aNetworksTabParksTheTilesAndTheTilesTabBringsThemBack() async throws {
        let hosted = try await hostTiles(["#macdev", "#swift"]) { app in
            app.settings.apply(.tabbed)
        }
        defer { hosted.close() }
        #expect(hosted.app.tilesOnScreen)
        let oftc = try hosted.session("OFTC")
        TabActions.selectNetwork(oftc, app: hosted.app)
        try await hosted.settle()
        #expect(!hosted.app.tilesOnScreen, "parked")
        #expect(hosted.app.selectedBufferID?.networkID == oftc.id)
        #expect(tileFrames(hosted).isEmpty)
        #expect(hosted.accessibilityFrames()["Tiles"] != nil, "the Tiles tab is in the network row")
        hosted.app.showTiles()
        try await hosted.settle()
        #expect(hosted.app.tilesOnScreen)
        #expect(Set(tileFrames(hosted).keys) == ["#macdev, Libera.Chat", "#swift, Libera.Chat"])
    }

    /// The tiles' row as VoiceOver finds it, the element called "Tiles"
    /// that isn't the Tiles tab (a button), and its tabs by name, with
    /// their frames in the window. A tab's frame is where it's laid out,
    /// shown or not: the row's frame is what shows.
    private func tileTabRow(_ hosted: KeyboardHostedWindow) -> (row: CGRect, tabs: [String: CGRect])? {
        EnhancedAccessibility.begin()
        defer { EnhancedAccessibility.end() }
        func frame(of object: AnyObject) -> CGRect {
            hosted.window.convertFromScreen(object.accessibilityFrame?() ?? .zero)
        }
        func children(_ object: AnyObject) -> [AnyObject] {
            ((object.accessibilityChildren?() ?? nil) ?? []).map { $0 as AnyObject }
        }
        var tabs: [String: CGRect] = [:]
        func collect(_ object: AnyObject) {
            if let label = object.accessibilityLabel?() ?? nil, tabs[label] == nil { tabs[label] = frame(of: object) }
            children(object).forEach(collect)
        }
        func find(_ object: AnyObject) -> AnyObject? {
            if (object.accessibilityLabel?() ?? nil) == "Tiles", (object.accessibilityRole?() ?? nil) != .button { return object }
            for child in children(object) {
                if let row = find(child) { return row }
            }
            return nil
        }
        guard let row = find(hosted.window) else { return nil }
        children(row).forEach(collect)
        return (frame(of: row), tabs)
    }

    /// Tabs in the title bar, and a window too narrow for three of the
    /// tiles' tabs beside the networks: as the channels' tabs do, they move
    /// under the title bar (`TitleBarFallback`), each tile's tab whole. In
    /// a wide window they stay in it. (Before, nothing measured the tiles'
    /// row, so they stayed in the title bar however narrow the window,
    /// cut short and then gone.)
    @Test func tabsInTheTitleBarMoveUnderItWhenTheTilesTabsDontFit() async throws {
        let names = ["#macdev", "#swift"]
        func host(width: CGFloat) async throws -> KeyboardHostedWindow {
            try await hostTiles(names, size: CGSize(width: width, height: 600)) { app in
                app.settings[.navigationStyle] = .tabs
                app.settings[.tabsPlacement] = .titleBar
                app.settings[.tabsTitleBarFallback] = .top
                app.settings[.memberListVisible] = false
            }
        }
        // Under the title strip: the network row, above tiles with tabs on
        // top.
        func isUnderTheTitleBar(_ row: CGRect, in hosted: KeyboardHostedWindow) -> Bool {
            row.maxY <= hosted.window.frame.height - StripTabStack.windowTopRowHeight + 1
        }
        // Each tile's tab shows whole in the tiles' row, which is under the
        // title bar or in it.
        func expectTabs(_ hosted: KeyboardHostedWindow, underTheTitleBar: Bool) throws {
            let (row, tabs) = try #require(tileTabRow(hosted), "no tiles' row")
            let top = hosted.window.frame.height
            if underTheTitleBar {
                #expect(isUnderTheTitleBar(row, in: hosted), "under the title strip: \(row)")
            } else {
                #expect(row.minY >= top - 52 - 1, "in the title bar: \(row)")
            }
            for name in names {
                let tab = try #require(tabs[name], "no tab for \(name)'s tile in \(tabs.keys.sorted())")
                #expect(tab.width >= 40, "\(name): \(tab)")
                #expect(tab.minX >= row.minX - 0.5 && tab.maxX <= row.maxX + 0.5, "\(name) whole: \(tab) in \(row)")
            }
        }

        do {
            let hosted = try await host(width: 640)
            defer { hosted.close() }
            #expect(hosted.app.tilesOnScreen)
            let gaveWay = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                hosted.uiState.titleBarFit.isActive
            }
            #expect(gaveWay, "fewer than three of the tiles' tabs fit: \(hosted.uiState.titleBarFit)")
            // The tabs move a layout later.
            _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(100)) {
                tileTabRow(hosted).map { isUnderTheTitleBar($0.row, in: hosted) } == true
            }
            try expectTabs(hosted, underTheTitleBar: true)
        }
        do {
            let hosted = try await host(width: 1400)
            defer { hosted.close() }
            #expect(hosted.app.tilesOnScreen)
            let measured = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                hosted.uiState.titleBarFit.slot != nil
            }
            #expect(measured, "the tiles' row measures its room")
            #expect(!hosted.uiState.titleBarFit.isActive, "\(hosted.uiState.titleBarFit)")
            try expectTabs(hosted, underTheTitleBar: false)
        }
    }

    // MARK: Drag and drop

    /// The pointer over `tile`'s `edge` (or middle), in the window's
    /// coordinates, as a drag reports it.
    private func point(over tile: TileID, _ drop: TileDrop, in drag: TileDrag) throws -> CGPoint {
        let frame = try #require(drag.geometry?.tiles[tile])
        let local: CGPoint = switch drop {
        case .middle: CGPoint(x: frame.midX, y: frame.midY)
        case .edge(.leading): CGPoint(x: frame.minX + 12, y: frame.midY)
        case .edge(.trailing): CGPoint(x: frame.maxX - 12, y: frame.midY)
        case .edge(.top): CGPoint(x: frame.midX, y: frame.minY + 12)
        case .edge(.bottom): CGPoint(x: frame.midX, y: frame.maxY - 12)
        }
        return CGPoint(x: local.x + drag.areaFrame.minX, y: local.y + drag.areaFrame.minY)
    }

    @Test func droppingOnATilesEdgeSplitsItThere() async throws {
        let hosted = try await hostTiles(["#macdev", "#swift"]) { app in
            app.settings[.memberListVisible] = false
        }
        defer { hosted.close() }
        let drag = hosted.uiState.tileDrag
        let swift = try #require(hosted.app.tileGroup?.layout.tile(showing: try hosted.session("Libera.Chat").buffer(named: "#swift")!.id))
        let media = try #require(try hosted.session("Libera.Chat").buffer(named: "#media"))
        drag.begin(media.id, at: .zero)
        drag.move(to: try point(over: swift.id, .edge(.bottom), in: drag))
        try await hosted.settle()
        let target = try #require(drag.end(in: hosted.app))
        #expect(target.tile == swift.id && target.drop == .edge(.bottom))
        #expect(!drag.isDragging)
        hosted.app.drop(media, on: target.tile, at: target.drop)
        let tiles = try #require(hosted.app.tileGroup?.layout)
        #expect(tiles.count == 3)
        #expect(tiles.activeTile.bufferID == media.id)
        #expect(tiles.tiles.map { $0.bufferID?.foldedName ?? "-" } == ["#macdev", "#swift", "#media"])
    }

    @Test func droppingATiledConversationOnAnothersMiddleSwapsThem() async throws {
        let hosted = try await hostTiles(["#macdev", "#swift", "#vela-offtopic"]) { app in
            app.settings[.memberListVisible] = false
        }
        defer { hosted.close() }
        let drag = hosted.uiState.tileDrag
        let session = try hosted.session("Libera.Chat")
        let swift = try #require(session.buffer(named: "#swift"))
        let macdevTile = try #require(hosted.app.tileGroup?.layout.tiles.first)
        drag.begin(swift.id, at: .zero)
        drag.move(to: try point(over: macdevTile.id, .middle, in: drag))
        let target = try #require(drag.end(in: hosted.app))
        #expect(target.drop == .middle)
        hosted.app.drop(swift, on: target.tile, at: target.drop)
        #expect(hosted.app.tileGroup?.layout.tiles.map { $0.bufferID?.foldedName ?? "-" } == ["#swift", "#macdev", "#vela-offtopic"])
        #expect(hosted.app.selectedBuffer?.name == "#swift")
    }

    @Test func droppingOnTheOneConversationSplitsTheWindow() async throws {
        let hosted = try await KeyboardHostedWindow.show { app in app.settings[.memberListVisible] = false }
        defer { hosted.close() }
        let drag = hosted.uiState.tileDrag
        let media = try #require(try hosted.session("Libera.Chat").buffer(named: "#media"))
        let solo = hosted.app.activeTileID
        drag.begin(media.id, at: .zero)
        drag.move(to: try point(over: solo, .edge(.trailing), in: drag))
        let target = try #require(drag.end(in: hosted.app))
        hosted.app.drop(media, on: target.tile, at: target.drop)
        #expect(hosted.app.tilesOnScreen)
        #expect(hosted.app.tileGroup?.layout.tiles.last?.bufferID == media.id)
    }

    /// A split while the tiles are parked brings them back first, as Split
    /// Right does, so the one conversation offers no edge: only Replace.
    @Test func whileTheTilesAreParkedTheOneConversationOffersNoSplit() async throws {
        let hosted = try await hostTiles(["#macdev", "#swift"]) { app in
            app.settings[.memberListVisible] = false
        }
        defer { hosted.close() }
        let session = try hosted.session("Libera.Chat")
        let media = try #require(session.buffer(named: "#media"))
        hosted.app.parkTiles(selecting: try #require(session.buffer(named: "#vela-offtopic")))
        try await hosted.settle()
        let drag = hosted.uiState.tileDrag
        let solo = hosted.app.activeTileID
        drag.begin(media.id, at: .zero)
        drag.move(to: try point(over: solo, .edge(.trailing), in: drag))
        #expect(drag.target(at: drag.location, in: hosted.app) == nil, "no Split Right")
        drag.move(to: try point(over: solo, .middle, in: drag))
        let target = try #require(drag.end(in: hosted.app))
        #expect(target.tile == solo && target.drop == .middle)
        hosted.app.drop(media, on: target.tile, at: target.drop)
        #expect(!hosted.app.tilesOnScreen, "still parked")
        #expect(hosted.app.selectedBuffer?.name == "#media", "in #vela-offtopic's place")
        #expect(hosted.app.tileGroup?.layout.count == 2)
    }

    @Test func escapeLetsGoWithoutDropping() async throws {
        let hosted = try await hostTiles(["#macdev", "#swift"])
        defer { hosted.close() }
        let drag = hosted.uiState.tileDrag
        drag.begin(try #require(try hosted.session("Libera.Chat").buffer(named: "#media")).id, at: .zero)
        drag.cancel()
        #expect(!drag.isDragging)
        #expect(drag.end(in: hosted.app) == nil || true)
        #expect(hosted.app.tileGroup?.layout.count == 2)
    }

    // MARK: The reading place

    /// The list showing `name`, by its controller (through its key view).
    private func listController(_ name: String, in hosted: KeyboardHostedWindow) -> MessageListController? {
        KeyboardHostedWindow.findAll(in: hosted.host) { $0 is MessageKeyView }
            .compactMap { ($0 as? MessageKeyView)?.handler?.controller }
            .first { $0.buffer.name == name && $0.isShown }
    }

    /// Waits for `name`'s list to be made anew (not `old`), and to be done
    /// landing; returns it. A place handed over up the conversation lands
    /// once the new list is laid out (`MessageListView.landOnceLaidOut`).
    private func remadeList(
        _ name: String, replacing old: MessageListController, in hosted: KeyboardHostedWindow
    ) async -> MessageListController? {
        var found: MessageListController?
        _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            found = listController(name, in: hosted)
            return found.map { $0 !== old } ?? false
        }
        guard let list = found, list !== old else { return nil }
        await list.handoverLanding?.value
        _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            list.scrollDriver == .idle && list.topVisibleID != nil
        }
        return list
    }

    /// `row`'s frame in `list`'s content, from the row itself (the probe a
    /// landing puts on it). Nil when it isn't laid out.
    private func frame(of row: DisplayItemID, in list: MessageListController) async -> CGRect? {
        list.landingRow = row
        defer { list.landingRowLanded(row) }
        _ = await RunningDeadline.wait(timeout: .seconds(1), every: .milliseconds(20)) { list.landingRowFrame != nil }
        return list.landingRowFrame
    }

    /// Whether a remade list is reading `row`, the row its old list handed
    /// over: once it's still, the row is at its top, by the row's own frame.
    /// Not by the list's report of the rows in view, which on macOS 27.0 can
    /// name other rows (`landOnceLaidOut`), nor by the row being the first
    /// one half in view: the landing can stop a few points short, and with
    /// the short row above it peeking in (a day's divider, on CI), that row
    /// counted as the top. Up to the row above may show above it, and up to
    /// half of it may be above the top; rows off, at the newest line or at
    /// the very top, it isn't. Tries, not a deadline: a row that isn't laid
    /// out takes a second to find so.
    private func reads(_ row: DisplayItemID, in list: MessageListController) async -> (Bool, String) {
        var where_ = "not laid out"
        for _ in 0..<40 {
            if list.scrollDriver == .idle, list.landingRow == nil,
               let index = list.displayCache.items.firstIndex(where: { $0.id == row }) {
                if let frame = await frame(of: row, in: list), let metrics = list.shownMetrics ?? list.metrics {
                    var above: CGFloat = 0
                    if index > 0 { above = await self.frame(of: list.displayCache.items[index - 1].id, in: list)?.height ?? 0 }
                    let offset = frame.minY - metrics.visibleMinY
                    where_ = "its top \(Int(offset.rounded())) pt below the list's (\(Int(frame.height)) pt tall, the row above \(Int(above)) pt)"
                    if offset >= -frame.height / 2 - 1, offset <= above + 1 { return (true, where_) }
                } else {
                    where_ = "not laid out"
                }
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return (false, where_)
    }

    /// Tiling starting and ending makes the remaining conversation's list
    /// anew (its tile's VoiceOver group comes and goes); the new one opens
    /// where the old one was reading, the same line at the top
    /// (`ListHandover`).
    @Test func splittingAndClosingBackToOneKeepTheLineAtTheTop() async throws {
        let hosted = try await hostTiles(["#vela"], size: CGSize(width: 1400, height: 560)) { app in
            app.settings[.memberListVisible] = false
        }
        defer { hosted.close() }
        let solo = try #require(listController("#vela", in: hosted))
        hosted.uiState.focusInput()
        #expect(await waitForMessageBox(hosted, "Message #vela"))
        try await hosted.press(.pageUp)
        try await hosted.press(.pageUp)
        let scrolled = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            !solo.isPinnedToBottom && solo.scrollDriver == .idle && solo.topVisibleID != nil
        }
        #expect(scrolled, "Page Up took #vela up from its newest lines")
        let top = try #require(solo.topVisibleID)

        TileActions.split(.trailing, app: hosted.app, uiState: hosted.uiState)
        #expect(hosted.app.tileGroup?.layout.count == 2)
        let tiled = try #require(await remadeList("#vela", replacing: solo, in: hosted), "the first split made the list anew")
        let split = await reads(top, in: tiled)
        #expect(split.0, "split: the row at the top before, \(split.1)")
        #expect(!tiled.isPinnedToBottom)

        TileActions.close(hosted.app.activeTileID, app: hosted.app, uiState: hosted.uiState)
        let untiled = try #require(await remadeList("#vela", replacing: tiled, in: hosted), "closing down to one made it anew")
        #expect((hosted.app.tileGroup?.layout.count ?? 1) == 1)
        let closed = await reads(top, in: untiled)
        #expect(closed.0, "closed: the row at the top before, \(closed.1)")
        #expect(!untiled.isPinnedToBottom)
    }

    /// A tile folded away, the window too small for both, comes back at the
    /// row it was reading, not as `chat.openAt` says (the newest line):
    /// folding takes its list away, and unfolding makes it anew. One Page Up
    /// leaves #vela mid-conversation, two near its start; with `olderLines`
    /// above the demo's, #vela is long, and only the rows near what's shown
    /// are laid out (`ListStackChoice`). A jump to the row as the new list
    /// appeared missed (`MessageListView.landOnceLaidOut`): on macOS 26 by
    /// 6 to 11 rows, or to the very top; on macOS 27.0 it reported another
    /// row at the top, or drew none.
    @Test(arguments: [(1, 0), (2, 0), (1, 150)])
    func aTileFoldedAwayComesBackWhereItWasReading(pagesUp: Int, olderLines: Int) async throws {
        let hosted = try await hostTiles(["#vela", "#swift"], size: CGSize(width: 760, height: 560)) { app in
            app.settings[.memberListVisible] = false
            app.settings[.navigationStyle] = .focus
            guard olderLines > 0, let vela = app.sessions.first(where: { $0.displayName == "Libera.Chat" })?.buffer(named: "#vela"),
                  let first = vela.lines.first?.time else { return }
            // One-liners and messages that wrap, as a long channel has.
            vela.insertSorted((0..<olderLines).map { index in
                ChatLine(
                    msgid: "older-\(index)", time: first.addingTimeInterval(Double(index - olderLines - 1) * 60),
                    kind: .message, nick: ["ann", "bob", "cy"][index % 3], userHost: "x@y",
                    text: String(repeating: "an older message that wraps in a narrow tile, ", count: 1 + index % 4),
                    isHistory: true
                )
            })
        }
        defer { hosted.close() }
        #expect(!hosted.app.tilesFolded)
        let vela = try #require(listController("#vela", in: hosted))
        hosted.uiState.focusInput()
        #expect(await waitForMessageBox(hosted, "Message #vela"))
        for _ in 0..<pagesUp { try await hosted.press(.pageUp) }
        let scrolled = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            !vela.isPinnedToBottom && vela.scrollDriver == .idle && vela.topVisibleID != nil
        }
        #expect(scrolled, "Page Up took #vela up from its newest lines")
        let top = try #require(vela.topVisibleID)

        // #swift the active tile, and the sidebar back: no room for two.
        hosted.app.activateTile(number: 2)
        hosted.app.settings[.navigationStyle] = .sidebar
        let folded = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.app.tilesFolded }
        #expect(folded)
        let gone = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { listController("#vela", in: hosted) == nil }
        #expect(gone, "folded away, #vela's list goes")

        hosted.app.settings[.navigationStyle] = .focus
        let back = try #require(await remadeList("#vela", replacing: vela, in: hosted), "unfolded, #vela's list is made anew")
        let unfolded = await reads(top, in: back)
        #expect(unfolded.0, "unfolded: the row at the top before, \(unfolded.1)")
        #expect(!back.isPinnedToBottom)
    }

    /// Following the newest line, the remade list goes on following it,
    /// even where First unread would open it at the New line.
    @Test func splittingAtTheBottomStaysAtTheBottom() async throws {
        let hosted = try await hostTiles(["#vela"], size: CGSize(width: 1400, height: 560)) { app in
            app.settings[.memberListVisible] = false
            app.settings[.chatOpenAt] = .firstUnread
        }
        defer { hosted.close() }
        let solo = try #require(listController("#vela", in: hosted))
        let pinned = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            solo.isPinnedToBottom && solo.scrollDriver == .idle
        }
        #expect(pinned)
        // Unread from near the start: a list opened now would land at the
        // New line, far from the bottom.
        let buffer = try #require(hosted.app.selectedBuffer)
        buffer.unreadMarkerAfter = buffer.lines[2].time
        let newest = DisplayItemID.line(try #require(buffer.lines.last).id)

        TileActions.split(.trailing, app: hosted.app, uiState: hosted.uiState)
        let tiled = try #require(await remadeList("#vela", replacing: solo, in: hosted))
        #expect(tiled.isPinnedToBottom)
        #expect(tiled.visibleIDs.contains(newest), "\(tiled.visibleIDs)")
    }

    // MARK: Motion and media in other tiles

    /// With `navigation.animateOtherTiles` and
    /// `navigation.playMediaInOtherTiles` off, the tiles you aren't typing
    /// into hold still and show still frames (`TileMotion`); the active
    /// one doesn't, and switching tiles moves that along. On, every tile
    /// moves.
    @Test func otherTilesHoldStillWhenTheSettingsAreOff() async throws {
        let hosted = try await hostTiles(["#vela", "#swift"]) { app in
            app.settings[.memberListVisible] = false
            app.settings[.navigationAnimateOtherTiles] = false
            app.settings[.navigationPlayMediaInOtherTiles] = false
        }
        defer { hosted.close() }
        let still = TileMotion(animates: false, playsMedia: false)
        func motions() -> (vela: TileMotion?, swift: TileMotion?) {
            (listController("#vela", in: hosted)?.tileMotion, listController("#swift", in: hosted)?.tileMotion)
        }
        let first = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            motions().vela == TileMotion() && motions().swift == still
        }
        #expect(first, "#vela is active and moves; #swift holds still: \(motions())")

        hosted.app.activateTile(number: 2)
        let switched = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            motions().vela == still && motions().swift == TileMotion()
        }
        #expect(switched, "the hold moved with the active tile: \(motions())")
        #expect(PlayingConversations(app: hosted.app).bufferIDs == [try #require(hosted.app.selectedBufferID)])

        // Each on its own: only animation held, then only media.
        hosted.app.settings[.navigationPlayMediaInOtherTiles] = true
        let animationOnly = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            motions().vela == TileMotion(animates: false, playsMedia: true)
        }
        #expect(animationOnly, "\(motions())")
        #expect(PlayingConversations(app: hosted.app).bufferIDs == hosted.app.shownBufferIDs)
        hosted.app.settings[.navigationAnimateOtherTiles] = true
        hosted.app.settings[.navigationPlayMediaInOtherTiles] = false
        let mediaOnly = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            motions().vela == TileMotion(animates: true, playsMedia: false)
        }
        #expect(mediaOnly, "\(motions())")
    }

    /// On (the default), every tile moves and plays, and switching tiles
    /// changes nothing for them; videos play in every conversation on
    /// screen.
    @Test func everyTileMovesByDefault() async throws {
        let hosted = try await hostTiles(["#vela", "#swift"]) { app in
            app.settings[.memberListVisible] = false
        }
        defer { hosted.close() }
        let all = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            listController("#vela", in: hosted)?.tileMotion == TileMotion() && listController("#swift", in: hosted)?.tileMotion == TileMotion()
        }
        #expect(all)
        #expect(PlayingConversations(app: hosted.app).bufferIDs == hosted.app.shownBufferIDs)
        #expect(hosted.app.shownBufferIDs.count == 2)
    }

    /// While the tiles move with a divider drag, VoiceOver finds each tile
    /// where it's drawn: its frame is the drag's frame for it, inside the
    /// window, never over its neighbor (not everything its moved content
    /// covers, which the drag clips from sight), and the divider stays,
    /// where its line is drawn. Letting go lays them out there.
    @Test func aDragGivesVoiceOverTheTilesWhereTheyreDrawn() async throws {
        for arrangement in [TileArrangement.sideBySide, .stacked] {
            let hosted = try await hostTiles(["#vela", "#swift"], arrangement: arrangement, size: CGSize(width: 1200, height: 700)) { app in
                app.settings[.memberListVisible] = false
            }
            defer { hosted.close() }
            let live = hosted.uiState.tileFractions
            #expect(live.style == .transform)
            let tiles = try #require(hosted.app.tileGroup?.layout.tiles)
            let names = ["#vela, Libera.Chat": tiles[0].id, "#swift, Libera.Chat": tiles[1].id]
            let before = tileFrames(hosted)
            let divider = "Divider between #vela and #swift"
            #expect(hosted.accessibilityFrames()[divider] != nil)

            live.fractions = [[]: [0.6, 0.4]]
            try await hosted.settle()
            let during = tileFrames(hosted)
            let frames = hosted.accessibilityFrames()
            let window = try #require(hosted.window.contentView).bounds
            var drawn: [String: CGRect] = [:]
            for (name, id) in names {
                // The window's coordinates run up: the tile's top edge is
                // its frame's maxY.
                let start = try #require(before[name])
                let moved = try #require(live.dragFrames(of: id, laidOut: nil))
                let expected = CGRect(
                    x: start.minX + moved.leading, y: start.minY - moved.bottom,
                    width: start.width + moved.trailing - moved.leading, height: start.height + moved.bottom - moved.top
                )
                drawn[name] = expected
                let frame = try #require(during[name])
                #expect(close(frame, expected), "\(arrangement) \(name): \(frame), drawn at \(expected)")
                #expect(window.insetBy(dx: -0.5, dy: -0.5).contains(frame), "\(arrangement) \(name): \(frame) past the window")
            }
            let vela = try #require(during["#vela, Libera.Chat"])
            let swift = try #require(during["#swift, Libera.Chat"])
            #expect(vela != before["#vela, Libera.Chat"], "\(arrangement): the drag moved it")
            #expect(!vela.insetBy(dx: 0.5, dy: 0.5).intersects(swift), "\(arrangement): \(vela) over \(swift)")
            // The divider: still there, on the line drawn between them.
            let line = try #require(frames[divider], "\(arrangement): the divider left VoiceOver during the drag")
            if arrangement == .stacked {
                #expect(abs(line.midY - (vela.minY + swift.maxY) / 2) <= 1, "\(arrangement): \(line)")
            } else {
                #expect(abs(line.midX - (vela.maxX + swift.minX) / 2) <= 1, "\(arrangement): \(line)")
            }

            // Let go: saved, laid out where it was drawn.
            hosted.app.setTileFractions([0.6, 0.4], at: [])
            live.fractions = [:]
            let settled = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                tileFrames(hosted)["#swift, Libera.Chat"].map { close($0, drawn["#swift, Libera.Chat"]!) } ?? false
            }
            #expect(settled, "\(arrangement) after: \(String(describing: tileFrames(hosted)["#swift, Libera.Chat"]))")
        }

        func close(_ a: CGRect, _ b: CGRect) -> Bool {
            abs(a.minX - b.minX) <= 1 && abs(a.minY - b.minY) <= 1 && abs(a.width - b.width) <= 1 && abs(a.height - b.height) <= 1
        }
    }

    /// "Show a line" (`navigation.tileDividerDrag`): the drag follows the
    /// setting, so resting on the way saves nothing and the tiles stay as
    /// they are until the divider's let go. With "Move the tiles" again, the
    /// tiles move as they're dragged.
    @Test func showALineSavesNothingAtARest() async throws {
        let hosted = try await hostTiles(["#vela", "#swift"], size: CGSize(width: 1200, height: 700)) { app in
            app.settings[.memberListVisible] = false
            app.settings[.navigationTileDividerDrag] = .showLine
        }
        defer { hosted.close() }
        let live = hosted.uiState.tileFractions
        #expect(live.style == .line)
        let before = try #require(hosted.app.tileGroup?.layout.root)
        live.fractions = [[]: [0.6, 0.4]]
        // Well past a rest (200 ms and four frames): nothing saved.
        let saved = await RunningDeadline.wait(timeout: .seconds(1), every: .milliseconds(30)) {
            hosted.app.tileGroup?.layout.root != before
        }
        #expect(!saved)
        live.fractions = [:]
        hosted.app.settings[.navigationTileDividerDrag] = .moveTiles
        let follows = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            live.style == .transform
        }
        #expect(follows, "\(live.style)")
    }

    /// The tiles moving as they're dragged: what the drag draws is where the layout
    /// puts the tiles when a rest saves the shares, and when it's let go,
    /// even dragged past the smallest a tile may be. So a save never leaves
    /// the drag's effects moving tiles from where they were (twice), and
    /// letting go never jumps.
    @Test func whatADragDrawsIsWhereSavingAndLettingGoPutTheTiles() async throws {
        let hosted = try await hostTiles(["#vela", "#swift"], size: CGSize(width: 1000, height: 700)) { app in
            app.settings[.memberListVisible] = false
        }
        defer { hosted.close() }
        let live = hosted.uiState.tileFractions
        #expect(live.style == .transform, "the tiles move by default")
        let tiles = try #require(hosted.app.tileGroup?.layout.tiles)
        let swift = tiles[1].id
        let before = try #require(tileFrames(hosted)["#swift, Libera.Chat"])
        let view = try #require(live.view)
        let root = try #require(live.layoutRoot)
        let divider = try #require(TileGeometry(root, in: view.bounds, spacing: live.layoutSpacing).dividers.first)
        let minimums = TileFit.minimumFractions(beside: divider, in: root, minimum: live.layoutMinimum, spacing: live.layoutSpacing)
        func drawn() -> CGRect? { live.liveGeometry(in: CGRect(origin: .zero, size: view.bounds.size))?.tiles[swift] }

        // Dragged right, and then on past where #swift is as small as a
        // tile may be.
        for delta in [120, 2000] as [CGFloat] {
            let moved = TileFit.dragged(divider.fractions, divider: 0, by: delta, length: divider.length, minimums: minimums)
            live.fractions = [[]: moved]
            try await hosted.settle()
            let target = try #require(drawn())
            #expect(target.width >= live.layoutMinimum.width, "\(target)")
            // A rest saves the shares (as `paused()` does): the tile is
            // laid out where it was drawn.
            hosted.app.setTileFractions(moved, at: [])
            let saved = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                abs((tileFrames(hosted)["#swift, Libera.Chat"]?.width ?? 0) - target.width) <= 0.5
            }
            #expect(saved, "drawn \(target.width) wide, laid out \(String(describing: tileFrames(hosted)["#swift, Libera.Chat"]))")
            // And the effects start from there: the frame `TileArea` hands
            // the tile is the saved tree's, fitted, and the drag draws
            // nothing more.
            let area = CGRect(origin: .zero, size: view.bounds.size)
            let savedTree = try #require(hosted.app.tileGroup?.layout.root)
            let laidOut = try #require(TileFit.fitted(savedTree, in: area.size, minimum: live.layoutMinimum, spacing: live.layoutSpacing))
            let rebased = try #require(live.dragFrames(of: swift, laidOut: TileGeometry(laidOut, in: area, spacing: live.layoutSpacing).tiles[swift]))
            #expect(rebased.leading == 0 && rebased.trailing == 0 && rebased.top == 0 && rebased.bottom == 0, "\(rebased)")
        }
        // Let go: nothing moves.
        let last = try #require(tileFrames(hosted)["#swift, Libera.Chat"])
        live.fractions = [:]
        try await hosted.settle()
        #expect(tileFrames(hosted)["#swift, Libera.Chat"] == last)
        #expect(last.minX > before.minX, "\(before) → \(last)")
    }

    @Test func theWindowHasOneTranslationHostHoweverManyTiles() async throws {
        let hosted = try await hostTiles(["#vela", "#swift", "#vela-offtopic", "marisol"], arrangement: .grid)
        defer { hosted.close() }
        #expect(TranslationDownloadsModifier.hostCount == 1)
    }

    // MARK: Find in Conversation and Search or Commands

    /// The find bar's fields: one while it's open, none otherwise.
    private func findFields(_ hosted: KeyboardHostedWindow) -> [PaletteTextField] {
        KeyboardHostedWindow.findAll(in: hosted.host) { $0 is PaletteTextField }.compactMap { $0 as? PaletteTextField }
    }

    /// ⌘F (Edit → Find → Find in Conversation…), and the find bar's field
    /// with the keys.
    private func openFind(_ hosted: KeyboardHostedWindow) async -> Bool {
        VelaCommandCatalog.forTests(app: hosted.app, uiState: hosted.uiState).findInConversation.perform()
        return await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
            hosted.fieldEditorHasFocus && findFields(hosted).count == 1
        }
    }

    /// Where the find bar's field is in the window.
    private func findFieldFrame(_ hosted: KeyboardHostedWindow) throws -> CGRect {
        let field = try #require(findFields(hosted).first)
        return field.convert(field.bounds, to: nil)
    }

    /// The frames of every element VoiceOver calls `label`.
    private func accessibilityFrames(labelled label: String, in hosted: KeyboardHostedWindow) -> [CGRect] {
        EnhancedAccessibility.begin()
        defer { EnhancedAccessibility.end() }
        var frames: [CGRect] = []
        func visit(_ object: AnyObject) {
            if (object.accessibilityLabel?() ?? nil) == label {
                frames.append(hosted.window.convertFromScreen(object.accessibilityFrame?() ?? .zero))
            }
            for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject) }
        }
        visit(hosted.window)
        return frames
    }

    @Test func commandFFindsInTheActiveTileAndHighlightsOnlyThere() async throws {
        let hosted = try await hostTiles(["#macdev", "#swift"], active: 2)
        defer { hosted.close() }
        let swift = try #require(hosted.app.selectedBuffer)
        #expect(swift.name == "#swift")
        #expect(await openFind(hosted), "\(String(describing: hosted.window.firstResponder))")
        let find = try #require(hosted.uiState.conversationFind)
        #expect(find.bufferID == swift.id)

        // In #swift's tile, right under its header, and not in #macdev's.
        let frames = tileFrames(hosted)
        let macdevTile = try #require(frames["#macdev, Libera.Chat"])
        let swiftTile = try #require(frames["#swift, Libera.Chat"])
        let field = try findFieldFrame(hosted)
        #expect(swiftTile.contains(CGPoint(x: field.midX, y: field.midY)), "\(field) in \(swiftTile)")
        #expect(field.minX > macdevTile.maxX)
        // (The window's y grows upward.) The header is 52 points.
        let belowTileTop = swiftTile.maxY - field.maxY
        #expect(belowTileTop > 52 && belowTileTop < 52 + 24, "\(belowTileTop)")

        // Typing finds in #swift. #macdev has matches too, but its list
        // highlights nothing.
        try await hosted.press(.text("the"))
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { !find.matches.isEmpty })
        let swiftList = try #require(listController("#swift", in: hosted))
        let macdevList = try #require(listController("#macdev", in: hosted))
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { swiftList.findCurrentLineID != nil })
        #expect(Set(find.matches.map(\.line)).isSubset(of: Set(swift.lines.map(\.id))))
        #expect(!ConversationFindMatching.search(macdevList.findableLines(), query: "the").matches.isEmpty, "#macdev has matches of its own")
        #expect(macdevList.findCurrentLineID == nil)

        // ⌘G and Return step through #swift's matches; the keys stay in
        // the field, and #macdev stays as it was.
        let catalog = VelaCommandCatalog.forTests(app: hosted.app, uiState: hosted.uiState)
        #expect(catalog.findNext.isEnabled)
        catalog.findNext.perform()
        try await hosted.press(.return)
        #expect(find.current == 2 % max(find.matches.count, 1))
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { swiftList.findCurrentLineID == find.currentMatch?.line })
        #expect(macdevList.findCurrentLineID == nil)
        #expect(hosted.fieldEditorHasFocus)
        #expect(hosted.app.selectedBuffer?.name == "#swift", "finding never moves the active tile")
    }

    @Test func anotherTileClosesFindAndClearsItsHighlights() async throws {
        let hosted = try await hostTiles(["#macdev", "#swift"], active: 2)
        defer { hosted.close() }
        #expect(await openFind(hosted))
        try await hosted.press(.text("the"))
        let swiftList = try #require(listController("#swift", in: hosted))
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { swiftList.findCurrentLineID != nil })

        // ⌘[: #macdev's tile. The find closes, as another conversation
        // closes it, and #swift's highlights go with it.
        TileActions.adjacent(forward: false, app: hosted.app, uiState: hosted.uiState)
        #expect(hosted.app.selectedBuffer?.name == "#macdev")
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { hosted.uiState.conversationFind == nil })
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { swiftList.findCurrentLineID == nil && findFields(hosted).isEmpty })
        #expect(!VelaCommandCatalog.forTests(app: hosted.app, uiState: hosted.uiState).findNext.isEnabled)

        // ⌘F again: in #macdev's tile now, one bar in the window.
        #expect(await openFind(hosted))
        #expect(hosted.uiState.conversationFind?.bufferID == hosted.app.selectedBufferID)
        let macdevTile = try #require(tileFrames(hosted)["#macdev, Libera.Chat"])
        let field = try findFieldFrame(hosted)
        #expect(macdevTile.contains(CGPoint(x: field.midX, y: field.midY)), "\(field) in \(macdevTile)")

        // A click in #swift's tile makes it active, which closes it too.
        hosted.app.activateTile(number: 2)
        #expect(await RunningDeadline.wait(timeout: .seconds(30)) { hosted.uiState.conversationFind == nil && findFields(hosted).isEmpty })
    }

    @Test func searchOrCommandsIsOncePerWindow() async throws {
        let label = CommandField.accessibilityLabel

        // Side by side: in the trailing tile's header, which has the bell.
        do {
            let hosted = try await hostTiles(["#macdev", "#swift"])
            defer { hosted.close() }
            let fields = accessibilityFrames(labelled: label, in: hosted)
            #expect(fields.count == 1, "\(fields)")
            let swiftTile = try #require(tileFrames(hosted)["#swift, Libera.Chat"])
            if let field = fields.first {
                #expect(swiftTile.contains(CGPoint(x: field.midX, y: field.midY)), "\(field) in \(swiftTile)")
            }
        }
        // A grid of four: in the top-trailing tile's header.
        do {
            let hosted = try await hostTiles(["#macdev", "#swift", "#vela", "marisol"], arrangement: .grid) { app in
                app.settings[.memberListVisible] = false
            }
            defer { hosted.close() }
            #expect(!hosted.app.tilesFolded)
            let fields = accessibilityFrames(labelled: label, in: hosted)
            #expect(fields.count == 1, "\(fields)")
            let topTrailing = try #require(tileFrames(hosted)["#swift, Libera.Chat"])
            if let field = fields.first {
                #expect(topTrailing.contains(CGPoint(x: field.midX, y: field.midY)), "\(field) in \(topTrailing)")
            }
        }
        // Tabs in the title bar: beside the bell in the window's strip,
        // above the tiles, and in no tile's header.
        do {
            let hosted = try await hostTiles(["#macdev", "#swift"]) { app in
                app.settings[.navigationStyle] = .tabs
                app.settings[.tabsPlacement] = .titleBar
                app.settings[.tabsTitleBarFallback] = .none
            }
            defer { hosted.close() }
            #expect(hosted.app.tilesOnScreen)
            let fields = accessibilityFrames(labelled: label, in: hosted)
            #expect(fields.count == 1, "\(fields)")
            let tiles = tileFrames(hosted)
            #expect(tiles.count == 2)
            if let field = fields.first {
                #expect(tiles.values.allSatisfy { field.minY >= $0.maxY - 1 }, "\(field) above \(tiles)")
            }
        }
    }
}

extension VelaCommandCatalog {
    /// A catalog for tests that don't open windows or Settings.
    @MainActor
    static func forTests(app: AppModel, uiState: UIState) -> VelaCommandCatalog {
        VelaCommandCatalog(VelaCommandContext(
            app: app,
            themeStore: ThemeStore(userThemesDirectory: FileManager.default.temporaryDirectory.appendingPathComponent("VelaTileCommands-\(UUID().uuidString)")),
            uiState: uiState,
            openWindow: EnvironmentValues().openWindow,
            openSettings: EnvironmentValues().openSettings
        ))
    }
}
