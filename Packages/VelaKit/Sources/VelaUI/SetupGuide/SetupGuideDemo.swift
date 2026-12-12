// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaStore

/// Demo mode's arguments for the setup guide and the nickname, to render
/// them (`scripts/demo-screenshot.sh`, the iOS Simulator):
///
///     --setup-guide nick|theme|layout|text|sidebar
///                                    the guide open on that page (nick as
///                                    the first launch has it)
///     --nick-filled                  Choose a Nickname filled in, with two
///                                    backups
///     --nick-advanced                its Advanced (username, real name) open
///     --nick-focus                   its nickname field focused (the keyboard up)
///     --nick-taken                   Libera.Chat asking for another nickname
///     --welcome-search rust          the welcome screen's search, typed
///     --setup-guide-offer            the offer to Vela 1 upgraders
enum SetupGuideDemo {
    /// `--setup-guide <page>`: the page the guide opens on.
    static func step(from arguments: [String]) -> SetupGuideStep? {
        guard arguments.contains("--demo"), let index = arguments.firstIndex(of: "--setup-guide"), arguments.indices.contains(index + 1) else { return nil }
        return SetupGuideStep(rawValue: arguments[index + 1].lowercased())
    }
}
