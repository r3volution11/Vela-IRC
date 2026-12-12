// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaStore

/// The look of Find Your People still being chosen (the welcome screen's
/// and the setup guide's), built as real alternatives. Demo mode picks one
/// with a launch argument, so each can be rendered
/// (`scripts/demo-screenshot.sh`, the iOS Simulator):
///
///     --welcome-results r1|r2|r3     how it makes room for results (`Results`)
///     --welcome-search rust          its search, typed (the field focused)
///     --setup-guide start|theme|layout|text|sidebar|connect|done
///                                    opens the guide on that page
///     --setup-guide-offer            the offer to Vela 1 upgraders
///
/// Outside demo mode it's the first case until one is picked.
struct SetupGuideDesign: Equatable {
    /// How Find Your People makes room for results. In each, starting a
    /// search (or picking a topic, shown as a token in the search box)
    /// fades the topics away and brings the results in where they were;
    /// clearing it brings the topics and the illustration back.
    enum Results: String, CaseIterable {
        /// R1, Collapse to a Band: the illustration shrinks into a slim
        /// band (its moon or sun and the horizon still showing), the title
        /// shrinks into it, and the search box sits right under it.
        case r1
        /// R2, Search to the Top: the illustration and the title slide up
        /// out of view, and the search box docks at the top with Cancel.
        case r2
        /// R3, Scene Behind the Results: the illustration stays as a dimmed,
        /// softened backdrop, the title fades, and the search box rises to
        /// the top over it, the results on cards over the scene.
        case r3
    }

    var results: Results = .r1

    /// The look this run uses: the demo's argument, or the default.
    static let current = SetupGuideDesign(arguments: ProcessInfo.processInfo.arguments)

    init(results: Results = .r1) {
        self.results = results
    }

    /// Reads the demo's arguments; without `--demo`, the default.
    init(arguments: [String]) {
        guard arguments.contains("--demo"),
              let index = arguments.firstIndex(of: "--welcome-results"), arguments.indices.contains(index + 1),
              let results = Results(rawValue: arguments[index + 1].lowercased())
        else { return }
        self.results = results
    }

    /// Demo mode's `--setup-guide <page>`: the page the guide opens on.
    static func demoStep(from arguments: [String]) -> SetupGuideStep? {
        guard arguments.contains("--demo"), let index = arguments.firstIndex(of: "--setup-guide"), arguments.indices.contains(index + 1) else { return nil }
        return SetupGuideStep(rawValue: arguments[index + 1].lowercased())
    }
}
