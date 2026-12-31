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
    /// The window size's card, in the hosted main window with the window
    /// sizes on: Columns in a conversation too narrow for it shows Modern,
    /// and a moment later the card says so, docked above the message box.
    /// Keep Columns brings Columns back at once and remembers it for the
    /// size; × keeps Modern; unanswered it goes by itself, except while
    /// VoiceOver is on, and never during a drag. It never comes during a
    /// drag either, but it goes with Columns, fading, a frame or more
    /// after the restyle that brought Columns back, mid-drag too; never in
    /// the turn the layout changes. With tiles, it goes in the tile it's
    /// about when that's the active one.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("The window size's card, hosted", .serialized)
    struct SizeCardHostedTests {
        static let line = "Messages are in Modern here: Columns needs a wider window."
        /// A Narrow conversation beside the sidebar.
        static let narrow = CGSize(width: 680, height: 700)

        private func host(
            size: CGSize = Self.narrow, reduceMotion: Bool? = true, configure: @escaping (AppModel) -> Void = { _ in }
        ) async throws -> KeyboardHostedWindow {
            try await KeyboardHostedWindow.show(size: size, configure: { app in
                app.settings[.chatLayout] = .columns
                app.settings[.memberListVisible] = false
                app.notices.windowAppeared(at: .distantPast)
                configure(app)
            }, reduceMotion: reduceMotion, resizable: true, windowSizes: WindowSizes(isActive: true))
        }

        /// Each element's frame by what VoiceOver reads: its label, or a
        /// text's value (the Mac's static texts carry their words there).
        private func frames(_ hosted: KeyboardHostedWindow) -> [String: CGRect] {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            var frames: [String: CGRect] = [:]
            func visit(_ object: AnyObject, depth: Int) {
                guard depth < 60 else { return }
                let frame = hosted.window.convertFromScreen(object.accessibilityFrame?() ?? .zero)
                if let label = object.accessibilityLabel?() ?? nil, !label.isEmpty, frames[label] == nil { frames[label] = frame }
                if let element = object as? NSObject, let value = element.value(forKey: "accessibilityValue") as? String, !value.isEmpty, frames[value] == nil {
                    frames[value] = frame
                }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] { visit(child as AnyObject, depth: depth + 1) }
            }
            visit(hosted.window, depth: 0)
            return frames
        }

        private func showsCard(_ hosted: KeyboardHostedWindow) -> Bool {
            frames(hosted)[Self.line] != nil
        }

        private func composerFrame(_ hosted: KeyboardHostedWindow) throws -> CGRect {
            let composer = try #require(KeyboardHostedWindow.findAll(in: hosted.host) { $0 is ComposerNSTextView }.first)
            return composer.convert(composer.bounds, to: nil)
        }

        private func shownLayout(_ hosted: KeyboardHostedWindow) -> ChatLayout? {
            hosted.uiState.windowSizes.shownLayout(in: hosted.app.activeTileID, settings: hosted.app.settings)
        }

        private static let offer = WindowNotice.sizeSwitch(SizeSwitchOffer(size: .narrow, own: .columns, shown: .grouped))

        /// Docked above the message box (the conversation is under 560
        /// points), a second after the switch. Keep Columns brings Columns
        /// back in the same moment, and remembers it for Narrow windows.
        @Test func keepColumnsBringsColumnsBack() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { showsCard(hosted) }, "the card")
            #expect(shownLayout(hosted) == .grouped)
            #expect(hosted.app.notices.shown == Self.offer)
            let frames = frames(hosted)
            let line = try #require(frames[Self.line])
            let keep = try #require(frames["Keep Columns"], "\(frames.keys.sorted())")
            #expect(frames["Layout Settings…"] != nil)
            #expect(frames["Close"] != nil)
            let composer = try composerFrame(hosted)
            #expect(keep.minY > composer.maxY, "above the message box: \(keep), \(composer)")
            #expect(line.minX < composer.minX + 50, "docked, from the conversation's leading edge: \(line), \(composer)")

            try await hosted.click("Keep Columns")
            #expect(hosted.app.settings[.chatLayoutBySize(.narrow)] == .columns)
            #expect(shownLayout(hosted) == .columns, "Columns, at once")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { !showsCard(hosted) }, "answered")
            #expect(hosted.app.notices.isAnswered(Self.offer))
            // Answered for this size: it doesn't come back.
            #expect(WindowNoticeCandidates.sizeSwitch(app: hosted.app, sizes: hosted.uiState.windowSizes) == nil)
        }

        /// Fit layouts to the window turned off with the card showing:
        /// Columns is back at once, and the card, no longer applying, fades
        /// out as it does when Columns comes back by itself, nothing
        /// answered. On again, Modern is back, and the card can come again.
        @Test func turningTheSwitchOffTakesTheCardAway() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            let sizes = hosted.uiState.windowSizes
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { showsCard(hosted) }, "the card")
            hosted.app.settings[.navigationFitToWindowSize] = false
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return !sizes.isActive && sizes.tiles.isEmpty
            }, "Columns, at once")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) {
                hosted.app.notices.leaving == Self.offer || hosted.app.notices.shown == nil
            }, "leaving, as when Columns comes back")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { hosted.app.notices.shown == nil && !showsCard(hosted) }, "gone")
            #expect(!hosted.app.notices.isAnswered(Self.offer), "not answered")
            #expect(hosted.app.settings[.chatLayoutBySize(.narrow)] == .automatic)
            #expect(WindowNoticeCandidates.sizeSwitch(app: hosted.app, sizes: sizes) == nil, "nothing to offer while off")

            hosted.app.settings[.navigationFitToWindowSize] = true
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) {
                hosted.window.contentView?.layoutSubtreeIfNeeded()
                return shownLayout(hosted) == .grouped
            }, "Modern again")
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { showsCard(hosted) }, "the card again: it was never answered")
        }

        /// × keeps Modern, and the card for good for this size.
        @Test func closeKeepsModern() async throws {
            let hosted = try await host()
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { showsCard(hosted) }, "the card")
            try await hosted.click("Close")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { !showsCard(hosted) }, "closed")
            #expect(hosted.app.notices.isAnswered(Self.offer))
            #expect(hosted.app.settings[.chatLayoutBySize(.narrow)] == .automatic)
            #expect(shownLayout(hosted) == .grouped)
        }

        /// Unanswered, it goes by itself, keeping Modern: the first time
        /// nothing is answered, only noted.
        @Test func theCardGoesByItself() async throws {
            SizeSwitchCardTimer.scale = 0.1
            defer { SizeSwitchCardTimer.scale = 1 }
            let hosted = try await host()
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { showsCard(hosted) }, "the card")
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { hosted.app.notices.shown == nil && !showsCard(hosted) }, "gone by itself")
            #expect(shownLayout(hosted) == .grouped)
            #expect(!hosted.app.launchRecord.isNoticeAnswered(Self.offer.answerID))
            #expect(hosted.app.launchRecord.event("windowSize.messageStyle.narrow.columns.timedOut") != nil)
        }

        /// With VoiceOver on, finding it takes as long as it takes: it
        /// stays until it's answered.
        @Test func theCardStaysWithVoiceOver() async throws {
            SizeSwitchCardTimer.scale = 0.1
            SizeSwitchCardTimer.assumesAssistive = true
            defer {
                SizeSwitchCardTimer.scale = 1
                SizeSwitchCardTimer.assumesAssistive = false
            }
            let hosted = try await host()
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { showsCard(hosted) }, "the card")
            // Three times as long as it would show without VoiceOver.
            try await Task.sleep(for: SizeSwitchCardTimer.duration * 0.3)
            #expect(hosted.app.notices.shown == Self.offer, "still there")
            #expect(showsCard(hosted))
        }

        /// A size chosen for Narrow (here Modern) is the person's own
        /// choice: no card.
        @Test func noCardForAChoiceMadeForTheSize() async throws {
            let hosted = try await host { app in app.settings[.chatLayoutBySize(.narrow)] = .grouped }
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { shownLayout(hosted) == .grouped })
            #expect(WindowNoticeCandidates.sizeSwitch(app: hosted.app, sizes: hosted.uiState.windowSizes) == nil)
        }

        /// Two Narrow tiles: the card goes in the active one, and follows
        /// it as another becomes active.
        @Test func theCardGoesInTheActiveTile() async throws {
            let hosted = try await host(size: CGSize(width: 1180, height: 760)) { app in
                let session = app.sessions.first { $0.displayName == "Libera.Chat" }!
                app.select(session.buffer(named: "#vela")!)
                app.split(.trailing, showing: session.buffer(named: "#swift")!)
                app.activateTile(number: 1)
            }
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { showsCard(hosted) }, "the card")
            let middle = hosted.window.contentView!.bounds.midX
            let first = try #require(frames(hosted)[Self.line])
            #expect(first.maxX < middle, "in the first tile: \(first)")
            #expect(hosted.app.notices.sizeCardTile == hosted.app.activeTileID)

            hosted.app.activateTile(number: 2)
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) {
                (frames(hosted)[Self.line]?.minX ?? 0) > middle
            }, "moved to the second tile")
            #expect(hosted.app.notices.shown == Self.offer, "the same card, not answered")
        }

        // MARK: Through a drag

        /// The window's edge dragged to `width` points, `steps` frames, as a
        /// hand's live resize that isn't let go; `watch` looks at each turn.
        private func dragEdge(_ hosted: KeyboardHostedWindow, to width: Double, steps: Int = 30, watch: () -> Void = {}) async throws {
            let window = hosted.window
            let start = window.frame.width
            for step in 1...steps {
                let now = (start + (width - start) * Double(step) / Double(steps)).rounded()
                window.setFrame(CGRect(origin: window.frame.origin, size: CGSize(width: now, height: window.frame.height)), display: true)
                window.contentView?.layoutSubtreeIfNeeded()
                let clock = ContinuousClock()
                let end = clock.now + .milliseconds(16)
                repeat {
                    try await Task.sleep(for: .milliseconds(1))
                    watch()
                } while clock.now < end
            }
        }

        /// What changed at each turn: the sizes' commits (with the style
        /// each left the conversation in), the card shown and the card
        /// leaving. Each is seen at a look, which numbers the turns, and
        /// dated when the app made it: Observation tells of a change as
        /// it's made, in its own turn. A main thread that stalls before
        /// the next look delays the look, not the date, so a gap between
        /// two changes is the app's, never the test's (#255).
        @MainActor
        private final class Turns {
            private(set) var commits: [(turn: Int, at: ContinuousClock.Instant, style: ChatLayout?)] = []
            private(set) var cards: [(turn: Int, at: ContinuousClock.Instant, shown: WindowNotice?)] = []
            private(set) var leavings: [(turn: Int, at: ContinuousClock.Instant)] = []
            private var turn = 0
            private var commitID: Int
            private var shown: WindowNotice?
            private var leaving: WindowNotice?
            private let hosted: KeyboardHostedWindow

            private enum Watched: CaseIterable { case commit, shown, leaving }
            /// When each last changed since the last look, as the app changed it.
            private var changed: [Watched: ContinuousClock.Instant] = [:]

            init(_ hosted: KeyboardHostedWindow) {
                self.hosted = hosted
                commitID = hosted.uiState.windowSizes.commitID
                shown = hosted.app.notices.shown
                leaving = hosted.app.notices.leaving
                for watched in Watched.allCases { watch(watched) }
            }

            /// Dates each change to `watched`: Observation calls `onChange`
            /// in the change itself (its willSet), on the main thread, and
            /// it's watched again once that change is done.
            private func watch(_ watched: Watched) {
                let sizes = hosted.uiState.windowSizes
                let notices = hosted.app.notices
                withObservationTracking {
                    switch watched {
                    case .commit: _ = sizes.commitID
                    case .shown: _ = notices.shown
                    case .leaving: _ = notices.leaving
                    }
                } onChange: { [weak self] in
                    let at = ContinuousClock.now
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.changed[watched] = at
                        Task { @MainActor [weak self] in self?.watch(watched) }
                    }
                }
            }

            func look() {
                turn += 1
                let now = ContinuousClock.now
                var dated: [Watched: ContinuousClock.Instant] = [:]
                for watched in Watched.allCases { dated[watched] = changed.removeValue(forKey: watched) }
                /// When the change this look sees was made.
                func date(_ watched: Watched) -> ContinuousClock.Instant {
                    guard let at = dated[watched] else {
                        Issue.record("a change to \(watched) Observation didn't tell of")
                        return now
                    }
                    return at
                }
                let sizes = hosted.uiState.windowSizes
                if sizes.commitID != commitID {
                    commitID = sizes.commitID
                    commits.append((turn, date(.commit), sizes.shownLayout(in: hosted.app.activeTileID, settings: hosted.app.settings)))
                }
                if hosted.app.notices.shown != shown {
                    shown = hosted.app.notices.shown
                    cards.append((turn, date(.shown), shown))
                }
                if hosted.app.notices.leaving != leaving {
                    leaving = hosted.app.notices.leaving
                    if leaving != nil { leavings.append((turn, date(.leaving))) }
                }
            }

            /// The commit that brought Columns back.
            var columnsBack: (turn: Int, at: ContinuousClock.Instant, style: ChatLayout?)? {
                commits.first { $0.style == .columns }
            }

            /// Each card's coming or going: never in a turn that committed
            /// a size, and at least a frame after the last commit.
            func cardsKeptApart() -> [String] {
                cards.compactMap { card in
                    guard let last = commits.last(where: { $0.turn <= card.turn }) else { return nil }
                    let gap = card.at - last.at
                    if last.turn == card.turn { return "the card \(card.shown == nil ? "went" : "came") in a commit's turn" }
                    if gap < .milliseconds(15) { return "the card \(card.shown == nil ? "went" : "came") \(gap) after a commit" }
                    return nil
                }
            }
        }

        /// Shown, then the window dragged wider without letting go: the
        /// messages go back to Columns mid-drag, and the card goes with
        /// them (#144, the maintainer's decision of Dec 26). It starts to
        /// fade a frame or more after the restyle that brought Columns
        /// back, and goes once it has faded, never in a commit's turn, all
        /// while the edge is still held; unanswered, and not timed out.
        /// With Reduce Motion the same, since it only fades.
        @Test(arguments: [true, false])
        func theCardGoesWithColumnsMidDrag(reduceMotion: Bool) async throws {
            let hosted = try await host(reduceMotion: reduceMotion)
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { showsCard(hosted) }, "the card")
            let turns = Turns(hosted)
            NotificationCenter.default.post(name: NSWindow.willStartLiveResizeNotification, object: hosted.window)
            try await dragEdge(hosted, to: 1180, watch: turns.look)
            #expect(shownLayout(hosted) == .columns, "Columns again, mid-drag")
            // Still held: it goes all the same.
            #expect(await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(1)) {
                turns.look()
                return hosted.app.notices.shown == nil
            }, "gone while the edge is held")
            #expect(hosted.uiState.windowSizes.isLive, "before the drag ends")
            #expect(await RunningDeadline.wait(timeout: .seconds(5)) { !showsCard(hosted) })

            let back = try #require(turns.columnsBack, "the commit that brought Columns back")
            let leaving = try #require(turns.leavings.first, "it faded out first")
            #expect(turns.leavings.count == 1)
            #expect(leaving.turn > back.turn, "not in the restyle's turn")
            #expect(leaving.at - back.at >= .milliseconds(15), "a frame or more after the restyle: \(leaving.at - back.at)")
            let gone = try #require(turns.cards.last { $0.shown == nil })
            #expect(gone.at - leaving.at >= SizeSwitchCardTimer.fade * 0.95, "once it had faded: \(gone.at - leaving.at)")
            #expect(turns.cards.count == 1, "it only went")
            #expect(turns.cardsKeptApart().isEmpty, "\(turns.cardsKeptApart())")
            print("SizeCardHostedTests: Reduce Motion \(reduceMotion ? "on" : "off"): Columns back mid-drag; the card faded from \(leaving.at - back.at) after and was gone \(gone.at - back.at) after")

            NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { hosted.uiState.windowSizes.isSettled })
            #expect(hosted.app.notices.shown == nil, "it doesn't come back with Columns")
            #expect(!hosted.app.notices.isAnswered(Self.offer), "gone, not answered")
            #expect(hosted.app.launchRecord.event("windowSize.messageStyle.narrow.columns.timedOut") == nil, "nor timed out")
        }

        /// With VoiceOver or Switch Control on, the drag's restyles wait for
        /// its end, and the card stays through it, its words still true;
        /// let go, Columns comes back and the card goes a frame or more
        /// after that, fading as it does otherwise.
        @Test func withVoiceOverTheCardGoesOnceColumnsIsBackAtTheEnd() async throws {
            SizeSwitchCardTimer.assumesAssistive = true
            defer { SizeSwitchCardTimer.assumesAssistive = false }
            let hosted = try await host()
            defer { hosted.close() }
            hosted.uiState.windowSizes.restylesWaitForTheEnd = { true }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { showsCard(hosted) }, "the card")
            let turns = Turns(hosted)
            NotificationCenter.default.post(name: NSWindow.willStartLiveResizeNotification, object: hosted.window)
            try await dragEdge(hosted, to: 1180, watch: turns.look)
            for _ in 0..<30 {
                try await Task.sleep(for: .milliseconds(20))
                turns.look()
            }
            #expect(shownLayout(hosted) == .grouped, "Modern until the drag ends")
            #expect(hosted.app.notices.shown == Self.offer, "the card too")
            #expect(hosted.app.notices.leaving == nil)

            NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            #expect(await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(1)) {
                turns.look()
                return hosted.app.notices.shown == nil
            }, "gone once Columns is back")
            #expect(shownLayout(hosted) == .columns)
            let back = try #require(turns.columnsBack)
            let leaving = try #require(turns.leavings.first)
            #expect(leaving.at - back.at >= .milliseconds(15), "a frame or more after the restyle: \(leaving.at - back.at)")
            #expect(turns.cardsKeptApart().isEmpty, "\(turns.cardsKeptApart())")
            #expect(!hosted.app.notices.isAnswered(Self.offer))
        }

        /// Dragged narrower, from Columns to Modern mid-drag, and held there
        /// longer than the card waits: no card until it's let go, and then
        /// after its moment, never in a commit's turn.
        @Test func noCardComesDuringADrag() async throws {
            let hosted = try await host(size: CGSize(width: 1180, height: 700))
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { shownLayout(hosted) == .columns })
            let turns = Turns(hosted)
            NotificationCenter.default.post(name: NSWindow.willStartLiveResizeNotification, object: hosted.window)
            try await dragEdge(hosted, to: Self.narrow.width, watch: turns.look)
            #expect(shownLayout(hosted) == .grouped, "Modern, mid-drag")
            let held = ContinuousClock.now
            while ContinuousClock.now < held + .seconds(WindowNotices.sizeSwitchSettle * 2.5) {
                try await Task.sleep(for: .milliseconds(20))
                turns.look()
            }
            #expect(hosted.app.notices.shown == nil, "no card while the edge is held")
            let letGo = ContinuousClock.now
            NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            #expect(await RunningDeadline.wait(timeout: .seconds(10), every: .milliseconds(1)) {
                turns.look()
                return hosted.app.notices.shown == Self.offer
            }, "the card, once it's let go")
            #expect(ContinuousClock.now - letGo >= .seconds(WindowNotices.sizeSwitchSettle), "after its moment")
            #expect(turns.cardsKeptApart().isEmpty, "\(turns.cardsKeptApart())")
        }

        /// Its time up while the window's edge is held: it waits for the
        /// drag to end, and a moment more, as after a hold.
        @Test func theCardsTimeWaitsForADrag() async throws {
            SizeSwitchCardTimer.scale = 0.05
            defer { SizeSwitchCardTimer.scale = 1 }
            let hosted = try await host()
            defer { hosted.close() }
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { showsCard(hosted) }, "the card")
            NotificationCenter.default.post(name: NSWindow.willStartLiveResizeNotification, object: hosted.window)
            try await dragEdge(hosted, to: Self.narrow.width + 12, steps: 4)
            // Three times its time, held.
            try await Task.sleep(for: SizeSwitchCardTimer.duration * 0.15)
            #expect(hosted.app.notices.shown == Self.offer, "still there while the edge is held")
            let letGo = ContinuousClock.now
            NotificationCenter.default.post(name: NSWindow.didEndLiveResizeNotification, object: hosted.window)
            #expect(await RunningDeadline.wait(timeout: .seconds(10)) { hosted.app.notices.shown == nil }, "gone by itself, after")
            #expect(ContinuousClock.now - letGo >= SizeSwitchCardTimer.afterDrag, "a moment after the drag")
            #expect(hosted.app.launchRecord.event("windowSize.messageStyle.narrow.columns.timedOut") != nil)
        }

        /// Each card's safe choice, which VoiceOver's escape and Esc pick:
        /// the size card's ×.
        @Test func theSizeCardsSafeChoiceIsClose() {
            let actions = WindowNoticeActions(app: .demo(), uiState: UIState())
            #expect(actions.safeChoice(Self.offer).title == "Close")
            #expect(actions.close(Self.offer)?.hint == "Keeps Modern in windows this size.")
            #expect(actions.primary(Self.offer).title == "Keep Columns")
            #expect(actions.secondary(Self.offer).title == "Layout Settings…")
            #expect(actions.close(.setupOffer) == nil)
        }
    }
}
