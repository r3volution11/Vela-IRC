// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Observation
import SwiftUI
import Testing
@testable import VelaCore
import VelaIntelligence
import VelaIRC
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

extension LinkSelectionTests {
    /// A conversation shorter than its list sits at the bottom of it, the
    /// newest line just above the message box (`.defaultScrollAnchor(.bottom,
    /// for: .alignment)`; AppKit's clip view holds the room above as an
    /// inset). It stays there when the list is drawn again with nothing new
    /// in it: its parent drawn again, its own body run again, the window
    /// resized, someone typing, a line elsewhere, the window going inactive
    /// and back, and the nickname card coming above the message box and
    /// going.
    ///
    /// Seen in a tile, on the tiles branch: a short conversation's list
    /// jumped from its bottom to its top as its tile was drawn again. None
    /// of these moved it here. They're kept so the list's code that tiles
    /// bring is held to them too.
    ///
    /// The column is hosted as in the window (`ChatColumnView`) in an
    /// offscreen window; where the newest line is, by its mention bar, is
    /// read from a render of the list.
    @MainActor
    @Suite("A short conversation stays at the bottom", .serialized)
    struct ShortListTests {
        /// Drawn again on each tick, with nothing different in it.
        @Observable final class Tick {
            var value = 0
        }

        private struct Parent: View {
            let tick: Tick

            var body: some View {
                let _ = tick.value
                ChatColumnView()
            }
        }

        private final class Hosted {
            let app: AppModel
            let session: NetworkSession
            let buffer: BufferModel
            let other: BufferModel
            let window: NSWindow
            let host: NSView
            let tick: Tick
            let mentionColor: NSColor

            init(app: AppModel, session: NetworkSession, buffer: BufferModel, other: BufferModel, window: NSWindow, host: NSView, tick: Tick, mentionColor: NSColor) {
                self.app = app
                self.session = session
                self.buffer = buffer
                self.other = other
                self.window = window
                self.host = host
                self.tick = tick
                self.mentionColor = mentionColor
            }

            func close() {
                window.orderOut(nil)
                window.contentView = nil
            }
        }

        private static var lineNumber = 0

        private static func line(_ nick: String, _ text: String, at time: Date, isHighlight: Bool = false) -> ChatLine {
            lineNumber += 1
            return ChatLine(msgid: "short-\(lineNumber)", time: time, kind: .message, nick: nick, userHost: "\(nick)@user/\(nick)", text: text, isHighlight: isHighlight, isHistory: true)
        }

        /// A channel of a few lines, the newest a mention; with `unread`,
        /// the last three unread, so it opens at the New line. With
        /// `console`, the network's console instead, a mention its newest
        /// line.
        private func host(unread: Bool = false, console: Bool = false) throws -> Hosted {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("VelaShortList-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let app = AppModel(
                settings: SettingsStore(fileURL: root.appendingPathComponent("settings.json")),
                networkStore: NetworkConfigStore(fileURL: root.appendingPathComponent("networks.json")),
                database: nil,
                isDemo: true
            )
            DemoContent.populate(app)
            app.settings.apply(.focus)
            let session = try #require(app.sessions.first)
            let buffer = session.ensureBuffer(name: "##short", kind: .channel, persist: false)
            buffer.isJoined = true
            let start = Date().addingTimeInterval(-600)
            buffer.insertSorted((0..<4).map { index in
                Self.line(["ann", "bob"][index % 2], "message number \(index)", at: start.addingTimeInterval(Double(index) * 30))
            })
            buffer.insertSorted([Self.line("gus", "doug: the newest line", at: start.addingTimeInterval(120), isHighlight: true)])
            if unread { buffer.unreadMarkerAfter = start.addingTimeInterval(59) }
            let other = session.ensureBuffer(name: "##other", kind: .channel, persist: false)
            if console {
                session.serverBuffer.insertSorted([Self.line("gus", "doug: the newest line", at: Date(), isHighlight: true)])
                app.select(session.serverBuffer)
            } else {
                app.select(buffer)
            }

            let size = CGSize(width: 900, height: 640)
            let themeStore = ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes"))
            let tick = Tick()
            let view = Parent(tick: tick)
                .velaEnvironment(app: app, themeStore: themeStore, uiState: UIState(), services: SceneServices(intelligence: .demo()), isPrimary: false)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            let host = NSHostingView(rootView: view)
            host.sizingOptions = []
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            let mentionColor = try #require(themeStore.current.color(ThemeKey.chatHighlightBorder).nsColor.usingColorSpace(.sRGB))
            return Hosted(app: app, session: session, buffer: buffer, other: other, window: window, host: host, tick: tick, mentionColor: mentionColor)
        }

        private static func findAll(in view: NSView, where matches: (NSView) -> Bool) -> [NSView] {
            (matches(view) ? [view] : []) + view.subviews.flatMap { findAll(in: $0, where: matches) }
        }

        /// The room between the newest line (the lowest mention bar at the
        /// rows' leading edge) and the list's bottom edge, as drawn; nil
        /// when it isn't in view.
        private func gapBelowTheNewestLine(_ hosted: Hosted) throws -> CGFloat? {
            hosted.host.layoutSubtreeIfNeeded()
            let scrollViews = Self.findAll(in: hosted.host) { $0 is NSScrollView }.compactMap { $0 as? NSScrollView }
            let list = try #require(scrollViews.max { $0.frame.height < $1.frame.height })
            var strip = list.bounds
            strip.size.width = 4
            let rep = try #require(list.bitmapImageRepForCachingDisplay(in: strip))
            list.cacheDisplay(in: strip, to: rep)
            let scale = CGFloat(rep.pixelsHigh) / strip.height
            let mention = hosted.mentionColor
            var lowest: Int?
            for y in 0..<rep.pixelsHigh {
                for x in 0..<rep.pixelsWide {
                    guard let pixel = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                    // The bar draws a little lighter than its token.
                    let difference = abs(pixel.redComponent - mention.redComponent) + abs(pixel.greenComponent - mention.greenComponent) + abs(pixel.blueComponent - mention.blueComponent)
                    if difference < 0.5 { lowest = y }
                }
            }
            return lowest.map { list.bounds.height - CGFloat($0 + 1) / scale }
        }

        /// The gap below the newest line once it's back to `resting`, or
        /// what it is after `seconds` (counted in running time, for CI's
        /// slow runner). A list that went to its top shows the gap of the
        /// whole empty room, and stays that way.
        private func settledGap(_ hosted: Hosted, at resting: CGFloat, within seconds: Double = 8) async throws -> CGFloat? {
            var deadline = RunningDeadline(.seconds(seconds))
            try await Task.sleep(for: .milliseconds(200))
            var gap = try gapBelowTheNewestLine(hosted)
            while gap.map({ abs($0 - resting) > 1 }) ?? true, deadline.hasTimeLeft() {
                try await Task.sleep(for: .milliseconds(50))
                gap = try gapBelowTheNewestLine(hosted)
            }
            return gap
        }

        /// The gap below the newest line once the list has opened, near the
        /// bottom with the room above it empty.
        private func opened(_ hosted: Hosted) async throws -> CGFloat {
            var deadline = RunningDeadline(.seconds(10))
            try await Task.sleep(for: .milliseconds(500))
            var gap = try gapBelowTheNewestLine(hosted)
            while (gap ?? .infinity) > 80, deadline.hasTimeLeft() {
                try await Task.sleep(for: .milliseconds(100))
                gap = try gapBelowTheNewestLine(hosted)
            }
            return try #require(gap, "the newest line in view")
        }

        private func expectAtTheBottom(_ hosted: Hosted, _ resting: CGFloat, _ step: String) async throws {
            let gap = try await settledGap(hosted, at: resting)
            #expect(gap.map { abs($0 - resting) <= 1 } == true, "\(step): the newest line \(gap.map { "\($0) pt" } ?? "out of view") above the list's bottom, not \(resting) pt")
        }

        nonisolated struct Opening: CustomStringConvertible, Sendable {
            var unread: Bool
            var description: String { unread ? "opened at the New line" : "nothing unread" }
        }

        @Test(arguments: [Opening(unread: false), Opening(unread: true)])
        func staysAtTheBottomAsItsDrawnAgain(_ opening: Opening) async throws {
            let hosted = try host(unread: opening.unread)
            defer { hosted.close() }
            let resting = try await opened(hosted)
            #expect(resting <= 80, "\(opening): the newest line near the bottom, \(resting) pt above it")

            for _ in 1...3 { hosted.tick.value += 1 }
            try await expectAtTheBottom(hosted, resting, "\(opening), its parent drawn again")

            // The list's own body runs again, with nothing new to draw.
            hosted.app.settings[.chatOpenAt] = .newest
            try await expectAtTheBottom(hosted, resting, "\(opening), Open at newest")
            hosted.app.settings[.chatOpenAt] = .firstUnread
            try await expectAtTheBottom(hosted, resting, "\(opening), Open at first unread")

            var frame = hosted.window.frame
            for (width, height, step) in [(0.0, -80.0, "shorter"), (0.0, 80.0, "taller again"), (-200.0, 0.0, "narrower"), (200.0, 0.0, "wider again")] {
                frame.size.width += width
                frame.size.height += height
                hosted.window.setFrame(frame, display: true)
                try await expectAtTheBottom(hosted, resting, "\(opening), the window \(step)")
            }

            hosted.buffer.updateTyping(nick: "ann", state: .active)
            try await Task.sleep(for: .milliseconds(400))
            hosted.tick.value += 1
            hosted.buffer.updateTyping(nick: "ann", state: .done)
            try await expectAtTheBottom(hosted, resting, "\(opening), someone typing, then not")

            hosted.session.add(Self.line("eve", "elsewhere", at: Date()), to: hosted.other)
            try await expectAtTheBottom(hosted, resting, "\(opening), a line in another conversation")

            hosted.app.isWindowActive = false
            hosted.app.isWindowActive = true
            try await expectAtTheBottom(hosted, resting, "\(opening), the window inactive and back")
        }

        /// The console, short, as the nickname card comes above its message
        /// box and goes: the list gets shorter, then taller again.
        @Test func staysAtTheBottomAsTheNicknameCardComesAndGoes() async throws {
            let hosted = try host(console: true)
            defer { hosted.close() }
            let resting = try await opened(hosted)
            let request = IRCNickRequest(rejected: "dougie", code: "433", serverReason: "Nickname is already in use", tried: ["doug", "dougie"], suggestion: "doug_")
            for round in 1...2 {
                hosted.session.nickRequest = request
                try await expectAtTheBottom(hosted, resting, "with the card (\(round))")
                hosted.tick.value += 1
                try await expectAtTheBottom(hosted, resting, "with the card, drawn again (\(round))")
                hosted.session.nickRequest = nil
                try await expectAtTheBottom(hosted, resting, "without the card (\(round))")
            }
        }

        /// A conversation outgrowing the stack that lays out every row
        /// (`ListStackChoice`), a line at a time: each line that arrives
        /// lands right above the message box, the one that brings in the
        /// lazy stack too. And back, with half the lines hidden at once
        /// (someone ignored). On macOS 27 and later, which keep the lazy
        /// stack, the whole one is turned on for this: the first line
        /// arriving brings it in.
        @Test func staysAtTheBottomAsItChangesStacks() async throws {
            let hosted = try host()
            defer { hosted.close() }
            let resting = try await opened(hosted)
            let controller = try #require(
                Self.findAll(in: hosted.host) { $0 is MessageKeyView }
                    .compactMap { ($0 as? MessageKeyView)?.handler?.controller }
                    .first { $0.buffer === hosted.buffer }
            )
            controller.laysOutShortConversationsWhole = true

            // Each a mention, so its bar marks the newest line; from two
            // people in turn, so each is a row of its own.
            let start = Date().addingTimeInterval(-300)
            var added = 0
            var linesAfterTheSwap = 0
            while linesAfterTheSwap < 4, added < 80 {
                let nick = ["ann", "bob"][added % 2]
                hosted.session.add(Self.line(nick, "doug: line \(added)", at: start.addingTimeInterval(Double(added)), isHighlight: true), to: hosted.buffer)
                added += 1
                try await expectAtTheBottom(hosted, resting, "line \(added), \(controller.laysOutEveryRow ? "every row laid out" : "the lazy stack")")
                if !controller.laysOutEveryRow { linesAfterTheSwap += 1 }
            }
            #expect(!controller.laysOutEveryRow, "the lazy stack after \(added) lines")

            // The newest line is ann's: bob's go, which takes the
            // conversation back under the lazy stack's threshold.
            if (added - 1) % 2 == 1 {
                hosted.session.add(Self.line("ann", "doug: line \(added)", at: start.addingTimeInterval(Double(added)), isHighlight: true), to: hosted.buffer)
                added += 1
                try await expectAtTheBottom(hosted, resting, "line \(added)")
            }
            hosted.session.ignoreMatcher = IgnoreMatcher(masks: ["bob!*@*"])
            try await expectAtTheBottom(hosted, resting, "bob ignored")
            #expect(controller.laysOutEveryRow, "every row laid out again, with bob's lines hidden")
            hosted.session.add(Self.line("ann", "doug: one more", at: start.addingTimeInterval(Double(added)), isHighlight: true), to: hosted.buffer)
            try await expectAtTheBottom(hosted, resting, "a line after bob's went")
        }
    }
}
