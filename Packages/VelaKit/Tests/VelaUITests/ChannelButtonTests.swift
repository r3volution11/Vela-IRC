// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Foundation
import SwiftUI
import Testing
@testable import VelaCore
import VelaStore
import VelaTestKit
import VelaTheme
@testable import VelaUI

private struct WaitedTooLong: Error {}

/// Waits for `condition`, counting only time this test could run
/// (`RunningDeadline`).
@MainActor
private func waitUntil(timeout: Duration = .seconds(10), _ condition: () -> Bool) async throws {
    guard await RunningDeadline.wait(timeout: timeout, every: .milliseconds(20), until: condition) else {
        throw WaitedTooLong()
    }
}

/// What a channel's buttons asked of the screen they're on.
@MainActor
private final class AskedActions {
    var quickConnect: [DiscoveredChannel] = []
    var reported: [DiscoveredChannel] = []

    var actions: ChannelBrowserActions {
        ChannelBrowserActions(report: { self.reported.append($0) }, quickConnect: { self.quickConnect.append($0) })
    }
}

extension LinkSelectionTests {
    /// A channel in Discover, Find Channels and the welcome screen is one
    /// button that joins it (no Join buttons), and the Mac's channel list
    /// window joins on a double-click or Return. Hosted in offscreen
    /// windows and driven as VoiceOver, the pointer and the keyboard would.
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Channels as buttons, hosted", .serialized)
    struct ChannelButtonHostedTests {
        private final class Hosted {
            let window: NSWindow
            init(window: NSWindow) { self.window = window }
            func close() {
                window.orderOut(nil)
                window.contentView = nil
            }
        }

        private func host(_ view: some View, app: AppModel, size: CGSize) async throws -> Hosted {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let content = view
                .velaEnvironment(
                    app: app,
                    themeStore: ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes")),
                    uiState: UIState(),
                    services: SceneServices(intelligence: .demo(), updates: AppUpdates(updater: DemoUpdater())),
                    isPrimary: false
                )
                .frame(width: size.width, height: size.height)
            let window = NSWindow(
                contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size),
                styleMask: [.borderless], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: content)
            try await settle(window)
            return Hosted(window: window)
        }

        private func settle(_ window: NSWindow) async throws {
            try await Task.sleep(for: .milliseconds(150))
            window.contentView?.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(40))
        }

        /// Every accessibility element under `window`, in VoiceOver's
        /// order, with VoiceOver's view of SwiftUI turned on while it looks.
        private func elements(in window: NSWindow) -> [AnyObject] {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            var found: [AnyObject] = []
            func walk(_ object: AnyObject, depth: Int) {
                guard depth < 40 else { return }
                found.append(object)
                for child in (object.accessibilityChildren?() ?? nil) ?? [] {
                    walk(child as AnyObject, depth: depth + 1)
                }
            }
            walk(window, depth: 0)
            return found
        }

        private func element(labeled label: String, in window: NSWindow) -> AnyObject? {
            elements(in: window).first { ($0.accessibilityLabel?() ?? nil) == label }
        }

        /// The labels and values VoiceOver reads, in order.
        private func texts(in window: NSWindow) -> [String] {
            elements(in: window).flatMap { object -> [String] in
                let label = (object.accessibilityLabel?() ?? nil) ?? ""
                let raw: Any?? = object.accessibilityValue?()
                let value = (raw ?? nil) as? String ?? ((raw ?? nil) as? NSAttributedString)?.string ?? ""
                return [label, value].filter { !$0.isEmpty }
            }
        }

        private func role(of object: AnyObject?) -> NSAccessibility.Role? {
            object?.accessibilityRole?() ?? nil
        }

        private func hint(of object: AnyObject?) -> String? {
            object?.accessibilityHelp?() ?? nil
        }

        private func value(of object: AnyObject?) -> String? {
            let raw: Any?? = object?.accessibilityValue?()
            return (raw ?? nil) as? String
        }

        private func actionNames(of object: AnyObject?) -> [String] {
            ((object?.accessibilityCustomActions?() ?? nil) ?? []).map(\.name)
        }

        /// What VoiceOver calls a channel's row or card.
        private func label(_ channel: DiscoveredChannel, showsNetwork: Bool = true) -> String {
            "\(channel.name), \(channelSubtitle(channel, showsNetwork: showsNetwork))"
        }

        /// Demo mode's networks, with Libera.Chat and OFTC added and
        /// nothing in the way of joining.
        private func demoApp(networks: Bool = true) async -> AppModel {
            let app = AppModel.demo(networks: networks, selectsChannel: networks)
            await app.ready()
            app.actionClock = ActionClock(now: { .zero }, sleep: { _ in })
            return app
        }

        private func channel(_ spec: String) throws -> DiscoveredChannel {
            try #require(ChannelDiscovery.demoChannel(spec))
        }

        // MARK: Cards and rows

        @Test func aCardOnANetworkYouHaveJoinsItAndOpensIt() async throws {
            let app = await demoApp()
            let linux = try channel("#linux")
            #expect(!app.discovery.isJoined(linux))
            let asked = AskedActions()
            let hosted = try await host(
                ChannelCard(channel: linux).environment(\.channelBrowserActions, asked.actions).padding(),
                app: app, size: CGSize(width: 320, height: 200)
            )
            defer { hosted.close() }
            #expect(element(labeled: "Join", in: hosted.window) == nil, "no Join button")
            let card = try #require(element(labeled: label(linux), in: hosted.window), "one element, named for the channel, its network and people")
            #expect(role(of: card) == .button)
            #expect(hint(of: card) == "Joins the channel.")
            #expect(value(of: card) == linux.topic)
            #expect(card.accessibilityPerformPress?() == true)
            try await waitUntil { app.selectedBuffer?.name == "#linux" }
            #expect(app.selectedBuffer?.isJoined == true)
            #expect(asked.quickConnect.isEmpty)

            // In it now: it says so, in words, and opens it.
            try await waitUntil { hint(of: element(labeled: label(linux), in: hosted.window)) == "Opens the channel." }
            let joined = element(labeled: label(linux), in: hosted.window)
            #expect(value(of: joined) == "Joined. \(linux.topic)")
        }

        @Test func aCardOnANetworkYouHaventOpensQuickConnect() async throws {
            let app = await demoApp(networks: false)
            let programming = try channel("##programming")
            let asked = AskedActions()
            let hosted = try await host(
                ChannelCard(channel: programming).environment(\.channelBrowserActions, asked.actions).padding(),
                app: app, size: CGSize(width: 320, height: 200)
            )
            defer { hosted.close() }
            #expect(element(labeled: "Add Libera.Chat and join ##programming", in: hosted.window) == nil, "no Join button")
            let card = try #require(element(labeled: label(programming), in: hosted.window))
            #expect(role(of: card) == .button)
            #expect(hint(of: card) == "Opens Quick Connect to add Libera.Chat and join it.")
            #expect(card.accessibilityPerformPress?() == true)
            try await waitUntil { asked.quickConnect.map(\.id) == [programming.id] }
            #expect(app.sessions.isEmpty, "Quick Connect asks first: nothing's added")
        }

        @Test func aRowIsOneButtonWithTheMenusActions() async throws {
            let app = await demoApp()
            let python = try channel("#python")
            let asked = AskedActions()
            let hosted = try await host(
                ChannelRow(channel: python).environment(\.channelBrowserActions, asked.actions),
                app: app, size: CGSize(width: 560, height: 80)
            )
            defer { hosted.close() }
            let row = try #require(element(labeled: label(python), in: hosted.window))
            #expect(role(of: row) == .button)
            #expect(hint(of: row) == "Joins the channel.")
            // What its right-click menu has besides Join, for VoiceOver
            // (erkstats.info's page needs the network's id there, which
            // the demo's have none of).
            let actions = actionNames(of: row)
            for name in ["Copy Link", "Hide This Channel", "Report…"] {
                #expect(actions.contains(name), "\(name) in \(actions)")
            }
            #expect(!texts(in: hosted.window).contains("Join"), "no Join button")
        }

        @Test func findChannelsHasNoJoinButtons() async throws {
            let app = await demoApp()
            let libera = try #require(app.sessions.first { $0.displayName == "Libera.Chat" })
            let hosted = try await host(FindChannelsSheet(networkID: libera.id).channelBrowserDialogs(), app: app, size: CGSize(width: 700, height: 640))
            defer { hosted.close() }
            let linux = try channel("#linux")
            try await waitUntil { self.element(labeled: self.label(linux), in: hosted.window) != nil }
            let all = elements(in: hosted.window)
            // Join by Name… stays: it joins a channel you name.
            let joins = all.filter { element in
                let name = (element.accessibilityLabel?() ?? nil) ?? ""
                return role(of: element) == .button && name != "Join by Name…" && (name == "Join" || name.hasPrefix("Join ") || name.hasSuffix("and Join…"))
            }
            #expect(joins.isEmpty, "\(joins.compactMap { $0.accessibilityLabel?() ?? nil })")
            #expect(role(of: element(labeled: label(linux), in: hosted.window)) == .button)
        }

        // MARK: The Mac's channel list window

        /// The table under `view`.
        private func table(in view: NSView) -> NSTableView? {
            if let table = view as? NSTableView { return table }
            for child in view.subviews {
                if let found = table(in: child) { return found }
            }
            return nil
        }

        private func keyDown(_ characters: String, keyCode: UInt16, in window: NSWindow) throws -> NSEvent {
            try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: keyCode
            ))
        }

        @Test func theChannelListSelectsAChannelAndJoinsItOnReturn() async throws {
            let app = await demoApp()
            let libera = try #require(app.sessions.first { $0.displayName == "Libera.Chat" })
            let hosted = try await host(NetworkChannelsView(networkID: libera.id), app: app, size: CGSize(width: 1000, height: 700))
            defer { hosted.close() }
            let content = try #require(hosted.window.contentView)
            var found: NSTableView?
            try await waitUntil {
                found = self.table(in: content)
                return (found?.numberOfRows ?? 0) > 2
            }
            let table = try #require(found)
            #expect(texts(in: hosted.window).contains("Select a channel to see its topic. Double-click one, or press Return, to join it."))
            #expect(element(labeled: "Join #linux", in: hosted.window) == nil, "Join only for a selected channel")
            // Double-clicks reach the same primary action as Return.
            #expect(table.doubleAction != nil)
            let before = app.selectedBuffer?.name

            // Selected (busiest first: #linux), it shows its Join beside the
            // list, and joins nothing yet.
            table.selectRowIndexes([0], byExtendingSelection: false)
            try await waitUntil { self.element(labeled: "Join #linux", in: hosted.window) != nil }
            try await Task.sleep(for: .milliseconds(300))
            #expect(app.selectedBuffer?.name == before, "selecting only selects")

            // Return joins the selected channel, and Join says Joined.
            #expect(hosted.window.makeFirstResponder(table))
            let returnKey = try keyDown("\r", keyCode: 36, in: hosted.window)
            withKeyboardModifiers([]) { hosted.window.sendEvent(returnKey) }
            try await waitUntil { app.selectedBuffer?.name == "#linux" }
            #expect(app.selectedBuffer?.isJoined == true)
            try await waitUntil { self.texts(in: hosted.window).contains("Joined") }
            #expect(element(labeled: "Join #linux", in: hosted.window) == nil)
        }
    }
}
