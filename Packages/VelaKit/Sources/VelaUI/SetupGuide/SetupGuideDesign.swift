// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaStore

/// The looks of the setup guide, the welcome screen's results and the
/// empty sidebar that are still being chosen, each built as a real
/// alternative. Demo mode picks one with a launch argument, so each can be
/// rendered (`scripts/demo-screenshot.sh`, the iOS Simulator):
///
///     --welcome-results a1|a2|a3     where search results go (`Results`)
///     --setup-guide-style pages|sheet|split
///                                    the guide's container (`Container`)
///     --empty-sidebar list|card      the sidebar with no networks (`EmptySidebar`)
///     --setup-guide start|theme|layout|text|sidebar|connect|done
///                                    opens the guide on that page
///     --setup-guide-offer            the offer to Vela 1 upgraders
///
/// Outside demo mode each is its first case until one is picked.
struct SetupGuideDesign: Equatable {
    /// Where the welcome screen's (and the guide's Connect page's) channels
    /// go once a topic or a search asks for them.
    enum Results: String, CaseIterable {
        /// A1: while there are results, they sit right under the search box
        /// and the topics move below them.
        case a1
        /// A2: the topics are one row that scrolls sideways, so the
        /// results are always right under it.
        case a2
        /// A3: as before 2.0, but a topic or a submitted search scrolls the
        /// results' heading to the top (never while someone types).
        case a3
    }

    /// What holds the guide.
    enum Container: String, CaseIterable {
        /// B1: the guide is the welcome screen, a page at a time in the
        /// main pane, under a band of the welcome scene with the page's
        /// title, with Back, progress and Next at the bottom. Full screen
        /// on iPhone; a column in the conversation's place on iPad and Mac.
        case pages
        /// B2: the welcome screen stays, and the guide opens over it in a
        /// sheet (full height on iPhone; about 720 × 600 on iPad and Mac).
        case sheet
        /// B3: as Pages, but on iPad and Mac the steps and the page's
        /// controls are a column at the left, beside a large live preview;
        /// on iPhone the preview sits above the controls.
        case split
    }

    /// What the sidebar shows with no networks.
    enum EmptySidebar: String, CaseIterable {
        /// C1: Get Started rows, drawn like the sidebar's own.
        case list
        /// C2: a card: "No networks yet", Set Up Vela and two links.
        case card
    }

    var results: Results = .a1
    var container: Container = .pages
    var emptySidebar: EmptySidebar = .list

    /// The looks this run uses: the demo's arguments, or the defaults.
    static let current = SetupGuideDesign(arguments: ProcessInfo.processInfo.arguments)

    init(results: Results = .a1, container: Container = .pages, emptySidebar: EmptySidebar = .list) {
        self.results = results
        self.container = container
        self.emptySidebar = emptySidebar
    }

    /// Reads the demo's arguments; without `--demo`, the defaults.
    init(arguments: [String]) {
        guard arguments.contains("--demo") else { return }
        func value(_ flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
            return arguments[index + 1].lowercased()
        }
        if let results = value("--welcome-results").flatMap(Results.init(rawValue:)) { self.results = results }
        if let container = value("--setup-guide-style").flatMap(Container.init(rawValue:)) { self.container = container }
        if let sidebar = value("--empty-sidebar").flatMap(EmptySidebar.init(rawValue:)) { self.emptySidebar = sidebar }
    }

    /// Demo mode's `--setup-guide <page>`: the page the guide opens on.
    static func demoStep(from arguments: [String]) -> SetupGuideStep? {
        guard arguments.contains("--demo"), let index = arguments.firstIndex(of: "--setup-guide"), arguments.indices.contains(index + 1) else { return nil }
        return SetupGuideStep(rawValue: arguments[index + 1].lowercased())
    }
}
