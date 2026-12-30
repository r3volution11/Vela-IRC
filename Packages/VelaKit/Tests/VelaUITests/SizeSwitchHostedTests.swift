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

extension LinkSelectionTests {
    /// The hosted main window resized by its edge, with 1,000 rows in
    /// Columns (`WindowSizes`): as the conversation's own room crosses its
    /// line, mid-drag, its messages restyle, once a drag, and the panes
    /// as the window crosses its own; whatever waited settles at the end.
    /// Through each restyle the reader keeps their place: the newest line,
    /// or the row they were reading at the top. With the window sizes off,
    /// nothing changes at all.
    ///
    /// Each prints how long the main thread stalled where things changed,
    /// and for the same switch made by hand (`chat.layout`), at the same
    /// size. Those are indicative only: this Mac's, at the time, and no
    /// test fails on them.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Window sizes, hosted", .serialized)
    struct SizeSwitchHostedTests {
        static let wide = CGSize(width: 1180, height: 760)
        static let narrow = CGSize(width: 640, height: 760)
        static let rows = 1_000
        static let diagFrame = ProcessInfo.processInfo.environment["VELA_DIAG_FRAME"].flatMap(Int.init) ?? 16

        private func host(sizesOn: Bool, members: Bool = false, configure: @escaping (AppModel) -> Void = { _ in }) async throws -> KeyboardHostedWindow {
            try await KeyboardHostedWindow.show(size: Self.wide, configure: { app in
                app.settings[.chatLayout] = .columns
                if !members { app.settings[.memberListVisible] = false }
                configure(app)
                Self.fill(app)
            }, reduceMotion: true, resizable: true, windowSizes: WindowSizes(isActive: sizesOn))
        }

        private func has(_ hosted: KeyboardHostedWindow, _ label: String) -> Bool {
            hosted.accessibilityFrames()[label] != nil
        }

        /// #vela, `rows` long: one-liners and messages that wrap.
        private static func fill(_ app: AppModel) {
            guard let vela = app.sessions.first(where: { $0.displayName == "Libera.Chat" })?.buffer(named: "#vela"),
                  let first = vela.lines.first?.time else { return }
            let count = max(0, rows - vela.lines.count)
            vela.insertSorted((0..<count).map { index in
                ChatLine(
                    msgid: "size-\(index)", time: first.addingTimeInterval(Double(index - count - 1) * 30),
                    kind: .message, nick: ["ann", "bob", "cy", "dee"][index % 4], userHost: "x@y",
                    text: "message \(index): " + String(repeating: "a message that wraps once the window is narrow, ", count: index % 4),
                    isHistory: true
                )
            })
            app.select(vela)
        }

        private func list(in hosted: KeyboardHostedWindow) -> MessageListController? {
            KeyboardHostedWindow.findAll(in: hosted.host) { $0 is MessageKeyView }
                .compactMap { ($0 as? MessageKeyView)?.handler?.controller }
                .first { $0.buffer.name == "#vela" && $0.isShown }
        }

        /// Takes the list up the conversation with Page Up, as a reader would.
        private func scrollUp(_ list: MessageListController, in hosted: KeyboardHostedWindow) async throws {
            hosted.uiState.focusInput()
            _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { hosted.messageBoxHasFocus }
            for _ in 0..<3 { try await hosted.press(.pageUp) }
            let scrolled = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                !list.isPinnedToBottom && list.scrollDriver == .idle && list.topVisibleID != nil
            }
            #expect(scrolled, "Page Up took #vela up from its newest lines")
        }

        /// How far `row`'s top is below the list's, by the row's own frame
        /// (the probe a landing puts on it), once nothing moves the list; nil
        /// when it isn't laid out. The report of the rows in view can be out
        /// of date.
        private static func distanceFromTop(of row: DisplayItemID, in list: MessageListController, hosted: KeyboardHostedWindow) async -> CGFloat? {
            _ = await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(20)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return list.scrollDriver == .idle && list.landingRow == nil
            }
            list.landingRow = row
            defer { list.landingRowLanded(row) }
            _ = await RunningDeadline.wait(timeout: .seconds(2), every: .milliseconds(20)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return list.landingRowFrame != nil
            }
            guard let frame = list.landingRowFrame, let metrics = list.metrics else { return nil }
            return frame.minY - metrics.visibleMinY
        }

        /// The window resized by its edge to `size`, in `steps` frames, and
        /// held there a moment, longer than a change takes to settle; the
        /// end of the resize is left to the test.
        private func resize(_ hosted: KeyboardHostedWindow, to size: CGSize, steps: Int = 30) async throws {
            let window = hosted.window
            let start = window.frame.size
            NotificationCenter.default.post(name: NSWindow.willStartLiveResizeNotification, object: window)
            for step in 1...steps {
                let fraction = Double(step) / Double(steps)
                let width = (start.width + (size.width - start.width) * fraction).rounded()
                window.setFrame(CGRect(origin: window.frame.origin, size: CGSize(width: width, height: size.height)), display: true)
                window.contentView?.layoutSubtreeIfNeeded()
                try await Task.sleep(for: .milliseconds(16))
            }
            try await Task.sleep(for: .milliseconds(400))
            window.contentView?.layoutSubtreeIfNeeded()
        }

        /// The longest the main thread was held up, in milliseconds, in
        /// `duration` from `change`: what a reader sees as a hitch.
        /// `watch` looks at what's going on at each turn meanwhile.
        private func longestStall(for duration: Duration = .milliseconds(800), watching watch: () -> Void = {}, after change: () -> Void) async throws -> Double {
            let clock = ContinuousClock()
            var last = clock.now
            let end = last + duration
            change()
            var longest: Duration = .zero
            while clock.now < end {
                try await Task.sleep(for: .milliseconds(1))
                watch()
                let now = clock.now
                longest = max(longest, now - last)
                last = now
            }
            return Double(longest.components.seconds) * 1000 + Double(longest.components.attoseconds) / 1e15
        }

        /// The same pane change by hand, for the numbers: with the window
        /// sizes off, Make Room for the Conversation at 660 points (no room
        /// for both lists) and the list shown, the sidebar steps back as it
        /// does in 2.6.
        @Test func thePaneSwitchByHand() async throws {
            let hosted = try await host(sizesOn: false, members: false) { app in
                app.settings[.navigationWhenNoRoom] = .makeRoom
                app.settings[.chatLayout] = .grouped
            }
            defer { hosted.close() }
            try await resize(hosted, to: CGSize(width: 660, height: 760))
            NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            try await hosted.settle()
            let stall = try await longestStall { hosted.app.settings.memberListShown = true }
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return has(hosted, "Show Sidebar") && has(hosted, "Member list width")
            })
            print("SizeSwitchHostedTests: \(Self.rows) rows, off: the list shown and the sidebar stepped back by hand at 660 pt stalled \(Int(stall)) ms (indicative only)")

            // Both at once by hand: the sidebar forward again and Columns,
            // then the list shown and Modern in one change.
            hosted.app.settings.memberListShown = false
            hosted.app.settings[.chatLayout] = .columns
            try await hosted.settle()
            try await Task.sleep(for: .milliseconds(500))
            let both = try await longestStall {
                hosted.app.settings.memberListShown = true
                hosted.app.settings[.chatLayout] = .grouped
            }
            print("SizeSwitchHostedTests: \(Self.rows) rows, off: the sidebar stepped back and Columns to Modern together by hand at 660 pt stalled \(Int(both)) ms (indicative only)")
        }

        @Test func atTheNewestLineTheListStaysThere() async throws {
            let hosted = try await host(sizesOn: true)
            defer { hosted.close() }
            let list = try #require(list(in: hosted))
            _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                list.isPinnedToBottom && list.scrollDriver == .idle
            }
            try await resize(hosted, to: Self.narrow)
            let stall = try await longestStall {
                NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            }
            print("SizeSwitchHostedTests: \(Self.rows) rows, 1180 to 640 pt at the newest line: Columns to Modern at the resize's end stalled \(Int(stall)) ms (indicative only)")
            let atBottom = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return list.scrollDriver == .idle && list.isPinnedToBottom && list.metrics.map(ScrollPinning.isAtBottom) == true
            }
            #expect(atBottom, "still at the newest line")
        }

        @Test func offTheResizeChangesNothing() async throws {
            let hosted = try await host(sizesOn: false)
            defer { hosted.close() }
            let sizes = hosted.uiState.windowSizes
            try await resize(hosted, to: Self.narrow)
            NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            try await hosted.settle()
            #expect(sizes.commitID == 0)
            #expect(sizes.window == nil)
            #expect(sizes.tiles.isEmpty)
            #expect(sizes.shownLayout(in: hosted.app.activeTileID, settings: hosted.app.settings) == nil)

            // Columns to Modern by hand at 640 points, up the conversation
            // as above, for the numbers.
            let list = try #require(list(in: hosted))
            try await scrollUp(list, in: hosted)
            let byHand = try await longestStall { hosted.app.settings[.chatLayout] = .grouped }
            print("SizeSwitchHostedTests: \(Self.rows) rows, off: Columns to Modern by hand at 640 pt stalled \(Int(byHand)) ms (indicative only)")
        }

        // MARK: Fit layouts to the window

        /// The window at 740 points shows Modern for Columns. Turning Fit
        /// layouts to the window off brings Columns back at once, in one
        /// commit, keeping the reader's place (the newest line, or the row
        /// they were reading at the top); on again, Modern comes back at
        /// once, the place kept too. Prints what each flip stalled: one
        /// restyle, as one size commit does (indicative only).
        @Test(arguments: [false, true])
        func theSwitchRestylesAtOnceKeepingThePlace(scrolled: Bool) async throws {
            let hosted = try await host(sizesOn: true)
            defer { hosted.close() }
            let sizes = hosted.uiState.windowSizes
            let tile = hosted.app.activeTileID
            let settings = hosted.app.settings
            try await resize(hosted, to: CGSize(width: 740, height: Self.wide.height))
            NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return sizes.isSettled && sizes.shownLayout(in: tile, settings: settings) == .grouped
            }, "Modern for Columns at 740 points")
            let list = try #require(list(in: hosted))
            if scrolled { try await scrollUp(list, in: hosted) } else {
                _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { list.isPinnedToBottom && list.scrollDriver == .idle }
            }
            try await Task.sleep(for: .milliseconds(500))

            var notes: [String] = []
            for fits in [false, true] {
                let top = list.topVisibleID
                list.restyleKeptRow = nil
                list.landingMiss = nil
                let commits = sizes.commitID
                let stall = try await longestStall { settings[.navigationFitToWindowSize] = fits }
                if fits {
                    #expect(sizes.shownLayout(in: tile, settings: settings) == .grouped, "Modern again, at once")
                    #expect(sizes.window?.width == .medium)
                } else {
                    #expect(!sizes.isActive)
                    #expect(sizes.window == nil && sizes.tiles.isEmpty, "Columns, the person's own")
                    #expect(sizes.commitID == commits + 1, "one commit")
                }
                _ = await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(20)) {
                    hosted.window.contentView?.layoutSubtreeIfNeeded()
                    let landed = !scrolled || (list.restyleKeptRow != nil && list.landingMiss != nil)
                    return landed && list.scrollDriver == .idle && list.landingRow == nil
                }
                if scrolled {
                    let kept = try #require(list.restyleKeptRow, "the restyle kept a row")
                    #expect(kept == top, "the row at the top as it came")
                    #expect(list.landingMiss.map { abs($0) <= 1 } == true, "at the top: \(list.landingMiss.map { "\($0)" } ?? "-") pt off")
                    #expect(!list.isPinnedToBottom)
                } else {
                    let atBottom = list.isPinnedToBottom && list.metrics.map(ScrollPinning.isAtBottom) == true
                    #expect(atBottom, "still at the newest line")
                }
                notes.append("\(fits ? "on" : "off") stalled \(Int(stall)) ms")
            }
            print("SizeSwitchHostedTests: \(Self.rows) rows at 740 pt, \(scrolled ? "scrolled up" : "at the newest line"): Fit layouts to the window \(notes.joined(separator: ", then ")) (indicative only)")
        }

        /// Off, a drag across every line changes nothing, as with the window
        /// sizes off for the run, and nothing a view reads changes.
        @Test func switchedOffAResizeChangesNothing() async throws {
            let hosted = try await host(sizesOn: true) { app in app.settings[.navigationFitToWindowSize] = false }
            defer { hosted.close() }
            let sizes = hosted.uiState.windowSizes
            try await hosted.settle()
            #expect(!sizes.isActive)
            let commits = sizes.commitID
            try await resize(hosted, to: Self.narrow)
            NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            try await hosted.settle()
            #expect(sizes.commitID == commits)
            #expect(sizes.window == nil && sizes.tiles.isEmpty)
            #expect(!sizes.isLive)
            #expect(WindowNoticeCandidates.sizeSwitch(app: hosted.app, sizes: sizes) == nil, "no card")
        }

        // MARK: Dragging the window's edge

        /// With the member list showing, 1180 to 740 points: the window
        /// goes Medium, so the sidebar steps back to its rail beside the
        /// list, and the conversation, 513 points at the rail, is Narrow:
        /// Modern. In Columns, the messages went to Modern beside the whole
        /// sidebar, before the rail, and the room the rail freed didn't
        /// bring Columns back in the drag; in Modern, nothing restyles.
        @Test(arguments: [ChatLayout.columns, .grouped])
        func aDragStepsTheSidebarBackBesideTheMemberList(own: ChatLayout) async throws {
            // DIAG (temporary): a process like a whole run's by now, with
            // windows made and closed, and the accessibility tree read.
            if let prior = ProcessInfo.processInfo.environment["VELA_DIAG_PRIOR"].flatMap(Int.init), own == .columns {
                for index in 0..<prior {
                    let earlier = try await host(sizesOn: true, members: index % 2 == 0) { app in app.settings[.chatLayout] = index % 3 == 0 ? .grouped : .columns }
                    _ = has(earlier, "Sidebar width")
                    try await resize(earlier, to: CGSize(width: [1000, 760, 700][index % 3], height: Self.wide.height), steps: 6)
                    NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: earlier.window)
                    try await earlier.settle()
                    earlier.close()
                }
            }
            // DIAG (temporary): VoiceOver's view of SwiftUI on and off as
            // other suites, side by side in a whole run, turn it.
            let diagAX = ProcessInfo.processInfo.environment["VELA_DIAG_AX"] ?? ""
            var diagHolding = false
            if diagAX == "hold" || diagAX == "holdall" { EnhancedAccessibility.begin(); diagHolding = true }
            defer { if diagHolding { EnhancedAccessibility.end() } }
            let diagToggle: Task<Void, Never>? = diagAX.hasPrefix("toggle") ? Task { @MainActor in
                var turn = 0
                while !Task.isCancelled {
                    EnhancedAccessibility.begin()
                    try? await Task.sleep(for: .milliseconds([7, 23, 41][turn % 3]))
                    EnhancedAccessibility.end()
                    try? await Task.sleep(for: .milliseconds([13, 29, 5, 61][turn % 4]))
                    turn += 1
                }
            } : nil
            defer { diagToggle?.cancel() }
            let hosted = try await host(sizesOn: true, members: true) { app in app.settings[.chatLayout] = own }
            defer { hosted.close() }
            let sizes = hosted.uiState.windowSizes
            if let ms = ProcessInfo.processInfo.environment["VELA_DIAG_STEP"].flatMap(Int.init) { sizes.stepDelay = .milliseconds(ms) }
            let tile = hosted.app.activeTileID
            DiagLog.reset()
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                sizes.tiles[tile] != nil && has(hosted, "Sidebar width") && has(hosted, "Member list width")
            })
            let list = try #require(list(in: hosted))
            var places: [String] = []
            let first = DragFrame(width: Self.wide.width, stall: 0, window: sizes.window?.width, style: sizes.shownLayout(in: tile, settings: hosted.app.settings))
            // DIAG (temporary): what the view decided, frame by frame.
            var diagSteps: [String] = []
            var diagLastStep: Bool? = nil
            var diagLastWindow: WidthClass? = nil
            let diagClock = ContinuousClock()
            let diagStart = diagClock.now
            if diagAX == "hold" { EnhancedAccessibility.end(); diagHolding = false }
            if diagAX == "drag" { EnhancedAccessibility.begin(); diagHolding = true }
            let drag = try await drag(hosted, list: list, through: [Self.wide.width, 740], step: 15, tile: tile, places: &places) {
                let stepped = PaneRoom.shared.sidebarSteppedBack
                let w = sizes.window?.width
                if stepped != diagLastStep || w != diagLastWindow {
                    diagSteps.append("t=\(Int(Self.ms(diagClock.now - diagStart)))ms width=\(Int(hosted.window.frame.width)) window=\(w.map { "\($0)" } ?? "nil") steppedBack=\(stepped)")
                    diagLastStep = stepped
                    diagLastWindow = w
                }
            }
            if diagAX == "drag" { EnhancedAccessibility.end(); diagHolding = false }
            if diagAX != "toggleall" { diagToggle?.cancel() }
            #expect(sizes.window?.width == .medium)
            #expect(sizes.tiles[tile]?.size.width == .narrow)
            #expect(sizes.shownLayout(in: tile, settings: hosted.app.settings) == .grouped)
            let diagRail = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return has(hosted, "Show Sidebar") && has(hosted, "Member list width") && !has(hosted, "Sidebar width")
            }
            #expect(diagRail, "the rail by the member list")
            if !diagRail || ProcessInfo.processInfo.environment["VELA_DIAG"] == "1" {
                let frames = hosted.accessibilityFrames()
                let keys = frames.keys.filter { $0.contains("Sidebar") || $0.contains("Member") || $0.contains("Show") || $0.contains("Expand") || $0.contains("width") }.sorted()
                print("DIAG rail \(own.rawValue) ok=\(diagRail): steppedBack=\(PaneRoom.shared.sidebarSteppedBack) membersHaveRoom=\(PaneRoom.shared.membersHaveRoom) window=\(sizes.window.map { "\($0)" } ?? "nil") tile=\(sizes.tiles[tile].map { "\($0)" } ?? "nil") settled=\(sizes.isSettled) live=\(sizes.isLive) frame=\(hosted.window.frame.size) labels=\(frames.count) memberListShown=\(hosted.app.settings.memberListShown) firstResponder=\(hosted.window.firstResponder.map { String(describing: type(of: $0)) } ?? "nil") selected=\(hosted.app.selectedBuffer?.name ?? "nil")")
                for key in keys { print("DIAG   \(key): \(frames[key]!)") }
                for step in diagSteps { print("DIAG   step \(step)") }
                // The layout itself, not the accessibility tree: the
                // message list's width in the window (about 513 points
                // beside the rail, about 348 beside the whole sidebar), and
                // Vela's pick from the committed size.
                let listView = KeyboardHostedWindow.findAll(in: hosted.host) { ($0 as? MessageKeyView)?.handler?.controller === list }.first
                let listFrame = listView.map { $0.convert($0.bounds, to: nil) }
                let pick = hosted.app.settings.panePick(at: sizes.window, navigation: hosted.app.settings[.navigationStyle], chosen: SizeChoices())
                print("DIAG   list frame in window: \(listFrame.map { "\($0)" } ?? "none"); model pick: \(pick)")
            }
            if !diagRail {
                DiagLog.log("--- test: the rail check failed; trace above ---")
                DiagLog.dump()
                DiagLog.reset()
                // Another conversation and back: MainWindowView reads the
                // selection, so its body runs again. If the rail comes then,
                // the window size's commit never reached that body.
                let vela = hosted.app.selectedBuffer
                if let other = hosted.app.selectedSession?.buffers.first(where: { $0.kind == .channel && $0 !== vela }), let vela {
                    hosted.app.select(other)
                    try await hosted.settle()
                    hosted.app.select(vela)
                    try await hosted.settle()
                }
                let kicked = await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(30)) {
                    hosted.window.contentView?.layoutSubtreeIfNeeded()
                    return has(hosted, "Show Sidebar") && has(hosted, "Member list width") && !has(hosted, "Sidebar width")
                }
                print("DIAG after another conversation and back: rail=\(kicked) steppedBack=\(PaneRoom.shared.sidebarSteppedBack)")
                DiagLog.dump()
            }
            let restyles = styleChanges(in: drag.frames, from: first)
            #expect(restyles == (own == .columns ? 1 : 0), "\(changes(in: drag.frames, from: first))")
            #expect(drag.letGoStyle == drag.frames.last?.style, "nothing waited for the end")
            for place in places { #expect(!place.contains("LOST") && !place.contains("LEFT"), "\(place)") }
            print("SizeSwitchHostedTests: \(Self.rows) rows, 1180 to 740 pt with the member list, \(own.rawValue): \(changes(in: drag.frames, from: first).joined(separator: "; ")); let go \(Int(drag.letGo)) ms (indicative only)")
        }

        /// One frame of a hand's drag: the window `width` points wide and
        /// laid out, and then the rest of a 16 ms frame. `stall`: the
        /// longest the main thread was held up in it, so the window's edge
        /// didn't follow the pointer.
        struct DragFrame {
            var width: Double
            var stall: Double
            var window: WidthClass?
            var style: ChatLayout?
        }

        /// A drag, frame by frame, and as it was let go: how long the main
        /// thread stalled then, and the style after.
        struct Drag {
            var frames: [DragFrame]
            var letGo: Double
            var letGoStyle: ChatLayout?
        }

        private static func ms(_ duration: Duration) -> Double {
            Double(duration.components.seconds) * 1000 + Double(duration.components.attoseconds) / 1e15
        }

        /// The window's edge dragged through `widths`, `step` points a
        /// frame, as one live resize, let go at the end. Where the message
        /// style changed in a frame, the drag waits for the list to land
        /// and notes whether the reader's place held through that restyle
        /// (`places`): the row at the top just before it still at the top,
        /// or the newest line still in view. `watch` looks at what's going
        /// on at each turn.
        private func drag(
            _ hosted: KeyboardHostedWindow, list: MessageListController, through widths: [Double], step: Double = 4, tile: TileID,
            places: inout [String], watch: () -> Void = {}
        ) async throws -> Drag {
            let window = hosted.window
            let sizes = hosted.uiState.windowSizes
            let settings = hosted.app.settings
            let clock = ContinuousClock()
            var frames: [DragFrame] = []
            var style = sizes.shownLayout(in: tile, settings: settings)
            var path: [Double] = []
            for (from, to) in zip(widths, widths.dropFirst()) {
                let count = Int((abs(to - from) / step).rounded(.up))
                path += (1...count).map { from + (to - from) * Double($0) / Double(count) }
            }
            NotificationCenter.default.post(name: NSWindow.willStartLiveResizeNotification, object: window)
            for width in path {
                let top = list.topVisibleID
                let pinned = list.isPinnedToBottom
                list.restyleKeptRow = nil
                list.landingMiss = nil
                let start = clock.now
                window.setFrame(CGRect(origin: window.frame.origin, size: CGSize(width: width.rounded(), height: Self.wide.height)), display: true)
                window.contentView?.layoutSubtreeIfNeeded()
                var longest = clock.now - start
                var last = clock.now
                // At least a turn a frame, as AppKit's live resize gives the
                // main queue between its frames, however long one took.
                repeat {
                    try await Task.sleep(for: .milliseconds(1))
                    watch()
                    let now = clock.now
                    longest = max(longest, now - last)
                    last = now
                } while clock.now < start + .milliseconds(Self.diagFrame)
                let now = sizes.shownLayout(in: tile, settings: settings)
                frames.append(DragFrame(width: width.rounded(), stall: Self.ms(longest), window: sizes.window?.width, style: now))
                guard now != style else { continue }
                style = now
                // Until the restyle has landed: at the newest line, the list
                // idle again; up the conversation, the row it held measured
                // where it went (`correctLanding`).
                _ = await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(20)) {
                    window.contentView?.layoutSubtreeIfNeeded()
                    watch()
                    let landed = pinned || (list.restyleKeptRow != nil && list.landingMiss != nil)
                    // A row held through the drag keeps its probe.
                    return landed && list.scrollDriver == .idle && (list.landingRow == nil || list.landingRow == list.dragHeldRow)
                }
                try await Task.sleep(for: .milliseconds(150))
                watch()
                window.contentView?.layoutSubtreeIfNeeded()
                if pinned {
                    // Where the clip view shows the list, as the reader
                    // sees it (`shownMetrics`). On macOS 27.0 SwiftUI's
                    // report can stay behind after a restyle mid-drag:
                    // 72 pt above the clip view, which showed the end, with
                    // a content height 1,961 pt past the document's, and
                    // nothing new reported while the list didn't move.
                    let atBottom = list.isPinnedToBottom && list.shownMetrics.map(ScrollPinning.isAtBottom) == true
                    let behind = list.metrics.map(ScrollPinning.isAtBottom) == true ? "" : " (SwiftUI's report behind)"
                    places.append("\(Int(width)) pt: \(atBottom ? "newest line kept\(behind)" : "LEFT the newest line")")
                } else {
                    // The row the restyle held (the one at the top as it
                    // came) is at the top, by its own frame; and was it the
                    // row at the top a frame before, or had the drag itself
                    // moved it?
                    let kept = list.restyleKeptRow
                    let held = kept != nil && list.landingMiss.map { abs($0) <= 1 } == true
                    let drift = kept == top ? "" : ", a frame's drag had moved the top row first"
                    let miss = list.landingMiss.map { String(format: "%.1f", $0) } ?? "-"
                    let topNote = list.topVisibleID == kept ? "" : ", another row's edge at the top"
                    places.append("\(Int(width)) pt: \(held ? "reading row kept" : "LOST the reading row") (landing miss \(miss) pt\(drift)\(topNote))")
                }
            }
            let letGoStart = clock.now
            NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: window)
            var longest = clock.now - letGoStart
            var last = clock.now
            while clock.now < letGoStart + .milliseconds(800) {
                try await Task.sleep(for: .milliseconds(1))
                watch()
                let now = clock.now
                longest = max(longest, now - last)
                last = now
            }
            return Drag(frames: frames, letGo: Self.ms(longest), letGoStyle: sizes.shownLayout(in: tile, settings: settings))
        }

        /// What changed in a drag, frame by frame: the window's class (the
        /// panes) and the message style, at which width, and the stall
        /// there and in the frame after (a commit lays out in the next).
        private func changes(in frames: [DragFrame], from first: DragFrame) -> [String] {
            var notes: [String] = []
            var before = first
            for (index, frame) in frames.enumerated() {
                let after = index + 1 < frames.count ? frames[index + 1].stall : 0
                let stall = Int(max(frame.stall, after))
                if frame.window != before.window {
                    notes.append("\(Int(frame.width)) pt: window \(before.window.map { "\($0)" } ?? "nil") to \(frame.window.map { "\($0)" } ?? "nil") (\(stall) ms)")
                }
                if frame.style != before.style {
                    notes.append("\(Int(frame.width)) pt: \(before.style?.rawValue ?? "nil") to \(frame.style?.rawValue ?? "nil") (\(stall) ms)")
                }
                before = frame
            }
            return notes
        }

        /// How many times the message style changed in a drag's frames.
        private func styleChanges(in frames: [DragFrame], from first: DragFrame) -> Int {
            var count = 0
            var previous = first.style
            for style in frames.map(\.style) where style != previous {
                count += 1
                previous = style
            }
            return count
        }

        /// 1,000 rows in Columns, the window's edge dragged slowly (4
        /// points a frame) from 1180 to 740 points and back, as two drags,
        /// with the member list or without, at the newest line or scrolled
        /// up. Each way the messages restyle once, mid-drag, as the
        /// conversation's own room crosses its line, and nothing waits for
        /// the end: with the member list, the rail's room (going narrower)
        /// and the sidebar coming back (going wider) would have brought the
        /// other style back for a moment, and don't. The reader's place
        /// holds through each restyle. (Through the drag itself it drifts on
        /// the Mac, as in 2.6: `MessageListView.widthChanged` is iPhone and
        /// iPad only.)
        ///
        /// Prints, for each case, where each change came and how long the
        /// edge stopped following the pointer there, and the stall as it's
        /// let go: indicative only.
        @Test(arguments: [true, false])
        func aDragRestylesTheConversationOnceEachWay(members: Bool) async throws {
            for scrolled in [false, true] {
                let hosted = try await host(sizesOn: true, members: members)
                defer { hosted.close() }
                let sizes = hosted.uiState.windowSizes
                let tile = hosted.app.activeTileID
                let settings = hosted.app.settings
                #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                    sizes.tiles[tile] != nil && sizes.window != nil
                })
                #expect(sizes.shownLayout(in: tile, settings: settings) == .columns)
                let list = try #require(list(in: hosted))
                if scrolled { try await scrollUp(list, in: hosted) } else {
                    _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { list.isPinnedToBottom && list.scrollDriver == .idle }
                }
                // VELA_SIZES_AX=1: the accessibility tree read first, as an
                // accessibility client (VoiceOver, a UI test) reads it.
                if ProcessInfo.processInfo.environment["VELA_SIZES_AX"] == "1" { _ = has(hosted, "Sidebar width") }
                try await Task.sleep(for: .milliseconds(500))

                var lines: [String] = []
                var places: [String] = []
                for (from, to) in [(Self.wide.width, 740.0), (740.0, Self.wide.width)] {
                    let first = DragFrame(width: from, stall: 0, window: sizes.window?.width, style: sizes.shownLayout(in: tile, settings: settings))
                    let drag = try await drag(hosted, list: list, through: [from, to], tile: tile, places: &places)
                    let restyles = styleChanges(in: drag.frames, from: first)
                    #expect(restyles == 1, "one restyle from \(Int(from)) to \(Int(to)): \(changes(in: drag.frames, from: first))")
                    #expect(drag.letGoStyle == drag.frames.last?.style, "nothing waited for the end")
                    #expect(drag.letGoStyle == (from > to ? .grouped : .columns))
                    var notes = changes(in: drag.frames, from: first)
                    if drag.letGoStyle != drag.frames.last?.style { notes.append("let go: \(drag.letGoStyle?.rawValue ?? "nil")") }
                    // The frames that changed nothing, nor followed a change.
                    var changed = Set<Int>()
                    for (index, frame) in drag.frames.enumerated() {
                        let prior = index > 0 ? drag.frames[index - 1] : first
                        if frame.style != prior.style || frame.window != prior.window { changed.formUnion([index, index + 1]) }
                    }
                    let quiet = drag.frames.indices.filter { !changed.contains($0) }.map { drag.frames[$0].stall }.sorted()
                    let typical = quiet.isEmpty ? 0 : quiet[quiet.count / 2]
                    lines.append("\(Int(from)) to \(Int(to)): \(notes.joined(separator: "; ")); let go \(Int(drag.letGo)) ms; frames otherwise median \(Int(typical)) ms, longest \(Int(quiet.last ?? 0)) ms")
                    if !scrolled {
                        _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                            hosted.window.contentView?.layoutSubtreeIfNeeded()
                            return list.scrollDriver == .idle && list.isPinnedToBottom
                        }
                        let atBottom = list.isPinnedToBottom && list.metrics.map(ScrollPinning.isAtBottom) == true
                        #expect(atBottom, "at the newest line after \(Int(from)) to \(Int(to))")
                    }
                }
                #expect(places.count == 2, "a place noted for each restyle: \(places)")
                for place in places { #expect(!place.contains("LOST") && !place.contains("LEFT"), "\(place)") }
                print("SizeSwitchHostedLive: \(members ? "member list" : "no member list"), \(scrolled ? "scrolled up" : "newest line"): \(lines.joined(separator: " | ")); place through each restyle: \(places.joined(separator: ", "))")
            }
        }

        /// One drag with the member list, 1180 to 740 points and back to
        /// 1180 without letting go: the messages go to Modern once on the
        /// way in, and stay Modern on the way back, however the room
        /// changes, until the drag is let go, which brings Columns back
        /// once. Never Columns, Modern, Columns in a drag.
        @Test func aDragThereAndBackSettlesAtTheEnd() async throws {
            let hosted = try await host(sizesOn: true, members: true)
            defer { hosted.close() }
            let sizes = hosted.uiState.windowSizes
            let tile = hosted.app.activeTileID
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                sizes.tiles[tile] != nil && sizes.window != nil
            })
            let list = try #require(list(in: hosted))
            _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { list.isPinnedToBottom && list.scrollDriver == .idle }
            var places: [String] = []
            let first = DragFrame(width: Self.wide.width, stall: 0, window: sizes.window?.width, style: .columns)
            let drag = try await drag(hosted, list: list, through: [Self.wide.width, 740, Self.wide.width], step: 8, tile: tile, places: &places)
            #expect(styleChanges(in: drag.frames, from: first) == 1, "\(changes(in: drag.frames, from: first))")
            #expect(drag.frames.last?.style == .grouped, "Columns waited for the end")
            #expect(drag.frames.last?.window == .wide, "the sidebar came back as the window crossed")
            #expect(drag.letGoStyle == .columns, "the end settles it")
            let atBottom = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return list.scrollDriver == .idle && list.isPinnedToBottom && list.metrics.map(ScrollPinning.isAtBottom) == true
            }
            #expect(atBottom, "still at the newest line after the let-go's restyle")
            print("SizeSwitchHostedTests: \(Self.rows) rows, 1180 to 740 to 1180 pt in one drag with the member list: \(changes(in: drag.frames, from: first).joined(separator: "; ")); let go to Columns \(Int(drag.letGo)) ms (indicative only)")
        }

        /// 1,000 rows in Columns at the newest line, the window size's card
        /// showing at 680 points (Modern), and the edge dragged back out to
        /// 1180, 4 points a frame, as one drag: Columns comes back mid-drag,
        /// and the card goes with it (#144), a frame or more after the
        /// restyle, fading out and then taken away, which changes the room
        /// after the newest message. That last part is the pass a drag
        /// didn't have before (the card went after the let-go): it's never
        /// the restyle's frame, nor the frame after it.
        ///
        /// Prints how long the main thread stalled in the restyle's frame,
        /// as the card began to fade, as it went, and in the drag's other
        /// frames: indicative only.
        @Test func aDragBackToColumnsTakesTheCardWithIt() async throws {
            let hosted = try await host(sizesOn: true) { app in app.notices.windowAppeared(at: .distantPast) }
            defer { hosted.close() }
            let sizes = hosted.uiState.windowSizes
            let tile = hosted.app.activeTileID
            let settings = hosted.app.settings
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                sizes.tiles[tile] != nil && sizes.window != nil
            })
            let list = try #require(list(in: hosted))
            try await resize(hosted, to: CGSize(width: 680, height: Self.wide.height))
            NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            #expect(await RunningDeadline.wait(timeout: .seconds(15), every: .milliseconds(30)) {
                hosted.app.notices.shown?.isSizeSwitch == true
            }, "the card, at 680 points")
            _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return list.isPinnedToBottom && list.scrollDriver == .idle
            }
            try await Task.sleep(for: .milliseconds(500))

            struct Frame {
                var stall: Double
                var style: ChatLayout?
                var leaving: Bool
                var shown: Bool
            }
            let window = hosted.window
            let clock = ContinuousClock()
            var frames: [Frame] = []
            NotificationCenter.default.post(name: NSWindow.willStartLiveResizeNotification, object: window)
            for width in stride(from: 684.0, through: Self.wide.width, by: 4) {
                let start = clock.now
                window.setFrame(CGRect(origin: window.frame.origin, size: CGSize(width: width, height: Self.wide.height)), display: true)
                window.contentView?.layoutSubtreeIfNeeded()
                var longest = clock.now - start
                var last = clock.now
                repeat {
                    try await Task.sleep(for: .milliseconds(1))
                    let now = clock.now
                    longest = max(longest, now - last)
                    last = now
                } while clock.now < start + .milliseconds(16)
                frames.append(Frame(
                    stall: Self.ms(longest), style: sizes.shownLayout(in: tile, settings: settings),
                    leaving: hosted.app.notices.leaving != nil, shown: hosted.app.notices.shown != nil
                ))
            }
            let wasLive = sizes.isLive
            NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: window)

            let restyle = try #require(frames.firstIndex { $0.style == .columns }, "Columns back mid-drag")
            let fades = try #require(frames.firstIndex { $0.leaving }, "the card faded mid-drag")
            let gone = try #require(frames.firstIndex { !$0.shown }, "the card went mid-drag")
            #expect(wasLive)
            #expect(fades > restyle, "not in the restyle's frame")
            #expect(gone > restyle + 1, "nor in the frame after it")
            // The frames that changed nothing, nor followed a change.
            let busy = Set([restyle, restyle + 1, fades, fades + 1, gone, gone + 1])
            let quiet = frames.indices.filter { !busy.contains($0) }.map { frames[$0].stall }.sorted()
            func worst(_ index: Int) -> Int { Int(max(frames[index].stall, index + 1 < frames.count ? frames[index + 1].stall : 0)) }
            print("SizeSwitchHostedCard: \(Self.rows) rows, 680 to 1180 pt at the newest line with the card: Columns back at frame \(restyle) (\(worst(restyle)) ms); the card fading from frame \(fades) (\(worst(fades)) ms) and gone at frame \(gone) (\(worst(gone)) ms); frames otherwise median \(Int(quiet[quiet.count / 2])) ms, longest \(Int(quiet.last ?? 0)) ms, of \(frames.count)")
        }

        /// Up the conversation, a drag that changes no style holds the row
        /// being read at the top, frame after frame, and lets go of it once
        /// it's over: the row is still there, and the list holds where it
        /// is (`MessageListView.dragChanged`). At the newest line, a drag
        /// holds no row, nor on macOS 26
        /// (`MessageListController.holdsRowsThroughDrags`).
        @Test func aDragHoldsTheRowBeingRead() async throws {
            let hosted = try await host(sizesOn: true)
            defer { hosted.close() }
            let sizes = hosted.uiState.windowSizes
            let tile = hosted.app.activeTileID
            #expect(await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) {
                sizes.tiles[tile] != nil && sizes.window != nil
            })
            let list = try #require(list(in: hosted))
            _ = await RunningDeadline.wait(timeout: .seconds(30), every: .milliseconds(30)) { list.isPinnedToBottom && list.scrollDriver == .idle }
            var places: [String] = []
            var heldAtTheNewestLine = false
            _ = try await drag(hosted, list: list, through: [Self.wide.width, 1100], step: 8, tile: tile, places: &places) {
                if list.dragHeldRow != nil { heldAtTheNewestLine = true }
            }
            #expect(!heldAtTheNewestLine, "at the newest line, the list follows it")

            try await scrollUp(list, in: hosted)
            try await Task.sleep(for: .milliseconds(500))
            let reading = try #require(list.topVisibleID)
            var held: DisplayItemID?
            var checks = 0
            var slips = 0
            let drag = try await drag(hosted, list: list, through: [1100, 960, Self.wide.width], step: 8, tile: tile, places: &places) {
                if held == nil { held = list.dragHeldRow }
                guard let row = list.dragHeldRow, list.landingRow == row, let frame = list.landingRowFrame, let metrics = list.metrics else { return }
                checks += 1
                if abs(frame.minY - metrics.visibleMinY) > 1 { slips += 1 }
            }
            #expect(drag.frames.allSatisfy { $0.style == .columns }, "nothing restyled")
            guard MessageListController.holdsRowsThroughDrags else {
                // macOS 26: the drag keeps its offset, as in 2.6.
                #expect(held == nil, "no row held on macOS 26")
                return
            }
            #expect(held == reading, "the drag held the row being read")
            // SwiftUI misplaces a held row now and then; the list holds it
            // again on the next turn.
            #expect(checks > 20 && slips * 4 <= checks, "the row stayed at the top: off it in \(slips) of \(checks) looks")
            let letGo = await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(20)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return list.dragHeldRow == nil && list.landingRow == nil && list.scrollDriver == .idle
            }
            #expect(letGo, "the row let go once the drag was over")
            let fromTop = await Self.distanceFromTop(of: reading, in: list, hosted: hosted)
            #expect(fromTop.map { abs($0) <= 1 } == true, "the row being read still at the top, by its frame: \(fromTop.map { "\(Int($0)) pt from it" } ?? "not laid out")")
            #expect(!list.isPinnedToBottom)
            print("SizeSwitchHostedTests: a drag up the conversation held the row being read; off the top in \(slips) of \(checks) looks")
        }
    }
}
