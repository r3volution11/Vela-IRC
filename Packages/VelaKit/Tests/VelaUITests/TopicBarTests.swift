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

/// The topic floating over the messages, with tabs in the title bar.
@MainActor
@Suite("Topic bar")
struct TopicBarTests {
    @Test func itsOnlyForChannelsWithTabsInTheTitleBar() {
        #expect(TopicBarLook.isOffered(isOn: true, kind: .channel, tabsInTitleBar: true))
        #expect(!TopicBarLook.isOffered(isOn: false, kind: .channel, tabsInTitleBar: true))
        #expect(!TopicBarLook.isOffered(isOn: true, kind: .channel, tabsInTitleBar: false))
        #expect(!TopicBarLook.isOffered(isOn: true, kind: .query, tabsInTitleBar: true))
        #expect(!TopicBarLook.isOffered(isOn: true, kind: .server, tabsInTitleBar: true))
    }

    @Test func itsSolidWithReduceTransparencyOrIncreaseContrast() {
        #expect(TopicBarLook.opacity(0.4, reduceTransparency: false, increasesContrast: false) == 0.4)
        #expect(TopicBarLook.opacity(0.4, reduceTransparency: true, increasesContrast: false) == 1)
        #expect(TopicBarLook.opacity(0.4, reduceTransparency: false, increasesContrast: true) == 1)
        #expect(TopicBarLook.opacity(7, reduceTransparency: false, increasesContrast: false) == 1)
        // Nothing to blur behind a solid bar.
        #expect(TopicBarLook.blur(0.5, opacity: 1) == 0)
        #expect(TopicBarLook.blur(0.5, opacity: 0.65) == 0.5)
    }

    @Test func aSelectedMessageOrLeavingTheNewestLinePutsItAway() {
        let model = TopicBarModel()
        #expect(model.listIsAtRest)
        model.listChanged(isAtNewest: true, hasSelection: true)
        #expect(!model.listIsAtRest)
        model.listChanged(isAtNewest: false, hasSelection: false)
        #expect(!model.listIsAtRest)
        model.listChanged(isAtNewest: true, hasSelection: false)
        #expect(model.listIsAtRest)
    }
}

extension LinkSelectionTests {
    /// The real list tells the bar as it's scrolled up and back. Hosted as
    /// in the tile (`TileView`), in an offscreen window.
    @MainActor
    @Suite("Topic bar over the message list", .serialized)
    struct TopicBarHostedTests {
        private struct Pane: View {
            let buffer: BufferModel
            let session: NetworkSession
            let model: TopicBarModel
            let link: MessageListLink

            var body: some View {
                MessageListView(buffer: buffer, session: session)
                    .overlay(alignment: .top) { TopicBar(buffer: buffer, session: session, model: model) }
                    .environment(\.topicBar, model)
                    .modifier(TopicRoom(model: model))
                    .environment(\.messageListLink, link)
            }
        }

        private func waitUntil(_ what: Comment, _ condition: () -> Bool) async throws {
            var deadline = RunningDeadline(.seconds(30))
            while !condition(), deadline.hasTimeLeft() { try await Task.sleep(for: .milliseconds(50)) }
            #expect(condition(), what)
        }

        @Test func scrollingUpPutsItAwayAndComingBackBringsItBack() async throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("VelaTopicBar-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let app = AppModel(
                settings: SettingsStore(fileURL: root.appendingPathComponent("settings.json"), watchForChanges: false),
                networkStore: NetworkConfigStore(fileURL: root.appendingPathComponent("networks.json")),
                database: nil,
                isDemo: true
            )
            DemoContent.populate(app)
            app.settings[.mediaAutoLoad] = false
            let session = try #require(app.sessions.first)
            let buffer = try #require(session.buffer(named: "#vela"))
            app.select(buffer)
            let model = TopicBarModel()
            let link = MessageListLink()
            let view = Pane(buffer: buffer, session: session, model: model, link: link)
                .velaEnvironment(
                    app: app, themeStore: ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes")),
                    uiState: UIState(), services: SceneServices(intelligence: .demo()), isPrimary: false
                )
                .frame(width: 600, height: 320)
            let window = NSWindow(
                contentRect: CGRect(x: -9000, y: -9000, width: 600, height: 320),
                styleMask: [.titled], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: view)
            window.orderFrontRegardless()
            defer {
                window.orderOut(nil)
                window.contentView = nil
            }

            try await waitUntil("the bar is laid out") { model.height > 0 }
            // Settled at the newest line.
            try await Task.sleep(for: .milliseconds(500))
            #expect(model.listIsAtRest)
            let height = model.height

            link.scroll(.pageUp, in: buffer.id)
            try await waitUntil("a page up puts the topic away") { !model.listIsAtRest }
            // The room for it stays, so nothing jumps.
            #expect(model.height == height)

            link.scroll(.present, in: buffer.id)
            try await waitUntil("back at the newest line, it's back") { model.listIsAtRest }
        }
    }
}
