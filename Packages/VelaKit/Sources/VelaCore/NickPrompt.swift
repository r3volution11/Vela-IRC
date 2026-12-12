// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaIRC

/// The words for a network that needs another nickname
/// (``NetworkSession/nickRequest``), in the console and the prompt.
nonisolated public enum NickPrompt {
    /// "doug, dougie and dg are taken on Libera.Chat."
    public static func headline(_ request: IRCNickRequest, network: String) -> String {
        guard request.isInUse else {
            return "\(network) doesn't allow the nickname \(request.rejected)."
        }
        let names = list(request.tried)
        return request.tried.count > 1 ? "\(names) are taken on \(network)." : "\(names) is taken on \(network)."
    }

    /// The console's line: the headline, the server's words, and what to do.
    public static func explanation(_ request: IRCNickRequest, network: String) -> String {
        "\(headline(request, network: network)) (\(request.serverReason)) Choose another nickname to finish connecting."
    }

    /// "doug", "doug and dougie", "doug, dougie and dg".
    static func list(_ names: [String]) -> String {
        switch names.count {
        case 0: ""
        case 1: names[0]
        case 2: "\(names[0]) and \(names[1])"
        default: names.dropLast().joined(separator: ", ") + " and " + (names.last ?? "")
        }
    }
}
