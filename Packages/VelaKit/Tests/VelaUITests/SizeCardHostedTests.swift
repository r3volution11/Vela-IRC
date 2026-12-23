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
    /// VoiceOver is on. With tiles, it goes in the tile it's about when
    /// that's the active one.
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
