// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaStore

/// Looks still being chosen, each built as a real alternative. Demo mode
/// picks one with a launch argument, so each can be rendered
/// (`scripts/demo-screenshot.sh`, the iOS Simulator):
///
///     --nick-page a|b|c              Your Nickname's look (`NickPage`)
///     --nick-prompt a|b              how a network asks for another
///                                    nickname (`NickPrompt`)
///
/// and, to put things on screen:
///
///     --setup-guide nick|theme|layout|text|sidebar
///                                    the guide open on that page
///     --nick-filled                  Your Nickname filled in, with two backups
///     --nick-advanced                its Advanced (username, real name) open
///     --nick-focus                   its nickname field focused (the keyboard up)
///     --nick-taken                   Libera.Chat asking for another nickname
///     --welcome-search rust          the welcome screen's search, typed
///     --setup-guide-offer            the offer to Vela 1 upgraders
///
/// Outside demo mode each is its first case until one is picked.
struct SetupGuideDesign: Equatable {
    /// How Your Nickname looks.
    enum NickPage: String, CaseIterable {
        /// A: the welcome scene as its band, the nickname and a backup as
        /// fields (Add Another for more), and a line of chat with your
        /// nickname in it.
        case a
        /// B: no scene: a card on the page with your nickname large, in
        /// its own color, over the fields.
        case b
        /// C: the band, the nickname, and the backups as tokens in one
        /// field.
        case c
    }

    /// How a network asks for another nickname when every one is taken.
    enum NickPrompt: String, CaseIterable {
        /// A: a card in the network's console, above its message box.
        case a
        /// B: a bar at the top of every conversation on the network.
        case b
    }

    var nickPage: NickPage = .a
    var nickPrompt: NickPrompt = .a

    /// The looks this run uses: the demo's arguments, or the defaults.
    static let current = SetupGuideDesign(arguments: ProcessInfo.processInfo.arguments)

    init(nickPage: NickPage = .a, nickPrompt: NickPrompt = .a) {
        self.nickPage = nickPage
        self.nickPrompt = nickPrompt
    }

    /// Reads the demo's arguments; without `--demo`, the defaults.
    init(arguments: [String]) {
        guard arguments.contains("--demo") else { return }
        func value(_ flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
            return arguments[index + 1].lowercased()
        }
        if let page = value("--nick-page").flatMap(NickPage.init(rawValue:)) { nickPage = page }
        if let prompt = value("--nick-prompt").flatMap(NickPrompt.init(rawValue:)) { nickPrompt = prompt }
    }

    /// Demo mode's `--setup-guide <page>`: the page the guide opens on.
    static func demoStep(from arguments: [String]) -> SetupGuideStep? {
        guard arguments.contains("--demo"), let index = arguments.firstIndex(of: "--setup-guide"), arguments.indices.contains(index + 1) else { return nil }
        return SetupGuideStep(rawValue: arguments[index + 1].lowercased())
    }
}
