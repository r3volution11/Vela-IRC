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

/// What Discover's list of channels across IRC (Largest on IRC, a topic's)
/// shows between one answer and the next: what it showed before, or what's
/// already known, and never "Nothing here yet" unless there's nothing.
@MainActor
@Suite("Discover's lists between searches")
struct DiscoverSearchTests {
    /// Discover's section says "Nothing here yet." when it has no channels
    /// and isn't loading any (`DiscoverContent.section`).
    private func saysNothingHereYet(_ model: ChannelSearchModel) -> Bool {
        model.others.isEmpty && !model.isSearchingOthers
    }

    /// Discover, opened and loaded: the busiest channels across IRC. Keep
    /// the app while the model's in use: discovery holds it weakly, and
    /// without it searches nothing beyond your networks.
    private func openedDiscover() async throws -> (AppModel, CountingChannelSearch, ChannelSearchModel) {
        let app = AppModel.demo()
        let erkstats = CountingChannelSearch()
        app.discovery.service = erkstats
        let model = ChannelSearchModel(discovery: app.discovery)
        model.start()
        try await waitUntil { !model.isSearchingOthers && !model.others.isEmpty }
        return (app, erkstats, model)
    }

    /// Seen recording the site's clips: cleared, the search left "Nothing
    /// here yet." under Largest on IRC for the search's 350 ms wait.
    @Test func clearingTheSearchShowsTheLargestChannelsAtOnce() async throws {
        let (app, erkstats, model) = try await openedDiscover()
        defer { withExtendedLifetime(app) {} }
        let largest = model.others.map(\.id)

        model.query = "python"
        try await waitUntil { erkstats.calls.last == "search python" && !model.isSearchingOthers }
        // Libera.Chat is one of the demo's networks: its #python comes
        // from its own list, so erkstats.info's answer has nothing left.
        #expect(model.others.isEmpty)

        model.query = ""
        #expect(model.others.map(\.id) == largest, "the busiest channels, as before the search")
        #expect(!model.isSearchingOthers)
        #expect(!saysNothingHereYet(model))
        // Known already, so not asked for again.
        #expect(erkstats.calls == ["largest", "search python"])
    }

    /// The × in the field, after a search that found channels: the busiest
    /// channels again, not the search's under Largest on IRC.
    @Test func clearingASearchThatFoundChannelsShowsTheLargestAtOnce() async throws {
        let (app, erkstats, model) = try await openedDiscover()
        defer { withExtendedLifetime(app) {} }
        let largest = model.others.map(\.id)

        model.query = "swift"
        try await waitUntil { erkstats.calls.last == "search swift" && !model.isSearchingOthers }
        // hackint's #swift: hackint isn't one of the demo's networks.
        #expect(!model.others.isEmpty)
        #expect(model.others.map(\.id) != largest)

        model.query = ""
        #expect(model.others.map(\.id) == largest)
        #expect(!model.isSearchingOthers)
    }

    /// Opening Discover: it's loading from the start, with no moment of
    /// "Nothing here yet." before erkstats.info is asked. Opened again
    /// (it's built again each time it shows), what's known shows at once.
    @Test func openingDiscoverNeverSaysNothingHereYet() async throws {
        let app = AppModel.demo()
        let erkstats = CountingChannelSearch()
        app.discovery.service = erkstats
        defer { withExtendedLifetime(app) {} }
        let model = ChannelSearchModel(discovery: app.discovery)
        model.start()
        #expect(!saysNothingHereYet(model))
        #expect(model.isSearchingOthers)
        try await waitUntil { !model.isSearchingOthers }
        #expect(!model.others.isEmpty)

        let again = ChannelSearchModel(discovery: app.discovery)
        again.start()
        #expect(again.others.map(\.id) == model.others.map(\.id))
        #expect(!again.isSearchingOthers)
        #expect(erkstats.calls == ["largest"])
    }

    /// Topics, Discover's sections: one chosen again shows its channels at
    /// once, and choosing it off shows the busiest channels at once.
    @Test func topicsShowWhatsKnownAtOnce() async throws {
        let (app, erkstats, model) = try await openedDiscover()
        defer { withExtendedLifetime(app) {} }
        let largest = model.others.map(\.id)
        let programming = try #require(DiscoveryTopic.all.first { $0.id == "programming" })
        let linux = try #require(DiscoveryTopic.all.first { $0.id == "linux" })

        model.topic = programming
        #expect(!saysNothingHereYet(model))
        try await waitUntil { !model.isSearchingOthers }
        let programmingChannels = model.others.map(\.id)
        #expect(!programmingChannels.isEmpty)

        model.topic = linux
        #expect(!saysNothingHereYet(model))
        try await waitUntil { !model.isSearchingOthers }
        #expect(model.others.map(\.id) != programmingChannels)

        let asked = erkstats.calls
        model.topic = programming
        #expect(model.others.map(\.id) == programmingChannels)
        #expect(!model.isSearchingOthers)

        model.topic = nil
        #expect(model.others.map(\.id) == largest)
        #expect(!model.isSearchingOthers)
        #expect(erkstats.calls == asked, "nothing asked again")
    }

    /// Find Channels' networks: from one of yours back to All, the
    /// channels across IRC show at once, with a search too.
    @Test func goingBackToAllNetworksShowsWhatsKnownAtOnce() async throws {
        let (app, erkstats, model) = try await openedDiscover()
        defer { withExtendedLifetime(app) {} }
        let largest = model.others.map(\.id)
        let network = try #require(app.discovery.searchableSessions.first)

        model.scope = .network(network.id)
        #expect(model.others.isEmpty)
        model.scope = .all
        #expect(model.others.map(\.id) == largest)
        #expect(!model.isSearchingOthers)

        model.query = "swift"
        try await waitUntil { erkstats.calls.last == "search swift" && !model.isSearchingOthers }
        let swift = model.others.map(\.id)
        model.scope = .network(network.id)
        model.scope = .all
        #expect(model.others.map(\.id) == swift)
        #expect(!model.isSearchingOthers)
    }

    /// Typing still waits for a pause before asking: what's typed isn't
    /// shown from what's known, so results don't jump as letters go in.
    @Test func typingStillWaitsForAPause() async throws {
        let (app, erkstats, model) = try await openedDiscover()
        defer { withExtendedLifetime(app) {} }
        let largest = model.others.map(\.id)
        model.query = "swift"
        try await waitUntil { erkstats.calls.last == "search swift" && !model.isSearchingOthers }
        model.query = ""
        model.query = "swift"
        #expect(model.others.map(\.id) == largest, "the busiest channels until typing pauses")
        try await waitUntil { model.others.map(\.id) != largest }
    }

    /// The welcome screen says what was found (VoiceOver) for every answer,
    /// one that was known already too.
    @Test func everyAnswerCounts() async throws {
        let (app, _, model) = try await openedDiscover()
        defer { withExtendedLifetime(app) {} }
        let programming = try #require(DiscoveryTopic.all.first { $0.id == "programming" })
        let answered = model.answers
        model.topic = programming
        try await waitUntil { model.answers == answered + 1 }
        model.topic = nil
        #expect(model.answers == answered + 2, "the busiest channels, known already")
    }
}

extension LinkSelectionTests {
    /// Discover itself, hosted in an offscreen window and sampled as it
    /// draws: Largest on IRC never says "Nothing here yet." as it opens or
    /// as the field's × clears a search (the clips showed it for the
    /// search's 350 ms wait).
    ///
    /// Nested in the serialized `LinkSelectionTests` with the other suites
    /// that use offscreen windows.
    @MainActor
    @Suite("Discover, hosted", .serialized)
    struct DiscoverHostedTests {
        private static let nothingYet = "Nothing here yet."
        private static let largest = "Largest on IRC"
        /// The busiest channel's card, as VoiceOver names it.
        private static let linux = "#linux, Libera.Chat · 2,374 people"

        /// The labels and values VoiceOver reads under `window` (a plain
        /// text's words are its value).
        private func texts(in window: NSWindow) -> Set<String> {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            var found = Set<String>()
            func walk(_ object: AnyObject, depth: Int) {
                guard depth < 40 else { return }
                if let label = object.accessibilityLabel?() ?? nil, !label.isEmpty { found.insert(label) }
                let raw: Any?? = object.accessibilityValue?()
                if let value = (raw ?? nil) as? String ?? ((raw ?? nil) as? NSAttributedString)?.string, !value.isEmpty { found.insert(value) }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] {
                    walk(child as AnyObject, depth: depth + 1)
                }
            }
            walk(window, depth: 0)
            return found
        }

        private func element(labeled label: String, in window: NSWindow) -> AnyObject? {
            EnhancedAccessibility.begin()
            defer { EnhancedAccessibility.end() }
            func walk(_ object: AnyObject, depth: Int) -> AnyObject? {
                if (object.accessibilityLabel?() ?? nil) == label { return object }
                guard depth < 40 else { return nil }
                for child in (object.accessibilityChildren?() ?? nil) ?? [] {
                    if let found = walk(child as AnyObject, depth: depth + 1) { return found }
                }
                return nil
            }
            return walk(window, depth: 0)
        }

        private func textField(in view: NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.isEditable { return field }
            for child in view.subviews {
                if let found = textField(in: child) { return found }
            }
            return nil
        }

        /// What it shows on each turn for `duration`.
        private func samples(of window: NSWindow, for duration: Duration) async throws -> [Set<String>] {
            var shown: [Set<String>] = []
            let start = ContinuousClock.now
            while ContinuousClock.now - start < duration {
                try await Task.sleep(for: .milliseconds(10))
                window.contentView?.layoutSubtreeIfNeeded()
                shown.append(texts(in: window))
            }
            return shown
        }

        @Test func largestOnIRCNeverSaysNothingHereYet() async throws {
            let app = AppModel.demo()
            await app.ready()
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let size = CGSize(width: 1100, height: 900)
            let host = NSHostingView(rootView: DiscoverPage()
                .velaEnvironment(
                    app: app,
                    themeStore: ThemeStore(userThemesDirectory: root.appendingPathComponent("Themes")),
                    uiState: UIState(),
                    services: SceneServices(intelligence: .demo(), updates: AppUpdates(updater: DemoUpdater())),
                    isPrimary: false
                )
                .frame(width: size.width, height: size.height))
            let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -9000, y: -9000), size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            defer {
                window.orderOut(nil)
                window.contentView = nil
            }

            // Opening, from its first layout.
            let opening = try await samples(of: window, for: .milliseconds(500))
            #expect(!opening.contains { $0.contains(Self.nothingYet) }, "as it opened")
            try await waitUntil { self.texts(in: window).contains(Self.linux) }

            // A search for what only one of the demo's networks has, so
            // nothing's left from across IRC: what the clip searched.
            let field = try #require(textField(in: host))
            #expect(window.makeFirstResponder(field))
            let editor = try #require(field.currentEditor() as? NSTextView)
            editor.insertText("python", replacementRange: editor.selectedRange())
            // Searched once typing pauses: the busiest channels go, and only
            // Libera.Chat's own #python is left.
            try await waitUntil {
                let shown = self.texts(in: window)
                return shown.contains("Channels About “python”") && !shown.contains(Self.linux)
            }

            // Cleared with its ×: the busiest channels, at once.
            let clear = try #require(element(labeled: "Clear the search", in: window))
            #expect(clear.accessibilityPerformPress?() == true)
            let cleared = try await samples(of: window, for: .milliseconds(700))
            #expect(cleared.contains { $0.contains(Self.largest) }, "cleared")
            #expect(!cleared.contains { $0.contains(Self.nothingYet) }, "as the search was cleared")
            try await waitUntil { self.texts(in: window).contains(Self.linux) }
            withExtendedLifetime(app) {}
        }
    }
}
