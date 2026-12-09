// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// What a nickname can be, for the network editor and Quick Connect: what
/// every network refuses. A network may refuse more (a longer nick, one
/// that's taken); its server says so when connecting.
nonisolated public enum Nickname {
    /// What's wrong with `nick`, in a sentence; nil when it's fine.
    public static func problem(_ nick: String) -> String? {
        let nick = nick.trimmingCharacters(in: .whitespaces)
        guard let first = nick.first else { return "Choose a nickname." }
        if nick.contains(where: { $0.isWhitespace || ",*?!@".contains($0) }) {
            return "Nicknames can't contain spaces or , * ? ! @"
        }
        if first.isNumber || "-#&:$".contains(first) {
            return "Nicknames can't start with a digit or - # & : $"
        }
        return nil
    }
}
