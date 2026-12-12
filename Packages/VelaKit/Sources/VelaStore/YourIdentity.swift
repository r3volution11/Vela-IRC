// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Your Nickname (Settings → Networks, `identity.*`): the nickname, backups,
/// username and real name every network uses unless it sets its own. A
/// network's own fields, left empty, mean these. Synced by iCloud sync
/// with the other connection settings.
public struct YourIdentity: Equatable, Sendable {
    public var nick: String
    public var alternateNicks: [String]
    public var username: String
    public var realName: String

    public init(nick: String = "", alternateNicks: [String] = [], username: String = "", realName: String = "") {
        self.nick = nick
        self.alternateNicks = alternateNicks
        self.username = username
        self.realName = realName
    }

    @MainActor
    public init(settings: SettingsStore) {
        self.init(
            nick: settings[.identityNick].trimmingCharacters(in: .whitespaces),
            alternateNicks: settings[.identityAlternateNicks].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
            username: settings[.identityUsername].trimmingCharacters(in: .whitespaces),
            realName: settings[.identityRealName].trimmingCharacters(in: .whitespaces)
        )
    }

    /// Whether a nickname is set.
    public var hasNick: Bool { !nick.isEmpty }

    /// Writes it to `settings`, blanks and repeats left out.
    @MainActor
    public func save(to settings: SettingsStore) {
        let nick = nick.trimmingCharacters(in: .whitespaces)
        settings[.identityNick] = nick
        var seen: Set<String> = [nick.lowercased()]
        settings[.identityAlternateNicks] = alternateNicks
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        settings[.identityUsername] = username.trimmingCharacters(in: .whitespaces)
        settings[.identityRealName] = realName.trimmingCharacters(in: .whitespaces)
    }

    /// A nickname given while Your Nickname is empty (Quick Connect, a
    /// first network added directly): it becomes Your Nickname, so someone
    /// who skipped Choose a Nickname has one without visiting Settings.
    /// Nothing else changes, and one already set stays. Returns whether it
    /// was kept.
    @MainActor
    @discardableResult
    public static func keepFirst(nick: String, settings: SettingsStore) -> Bool {
        let nick = nick.trimmingCharacters(in: .whitespaces)
        guard !nick.isEmpty, settings[.identityNick].trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        settings[.identityNick] = nick
        return true
    }

    /// What `network` connects with: its own nickname, backups, username
    /// and real name, or these where it leaves them empty. Backups come
    /// with the nickname: a network with its own nickname keeps its own
    /// (perhaps none). With neither, `fallbackNick`.
    public func resolve(_ network: NetworkConfig, fallbackNick: String) -> (nick: String, alternateNicks: [String], username: String, realName: String) {
        let own = network.nick.trimmingCharacters(in: .whitespaces)
        let followsIdentity = own.isEmpty
        let nick = followsIdentity ? (self.nick.isEmpty ? fallbackNick : self.nick) : own
        let alternates = followsIdentity ? alternateNicks : network.alternateNicks
        let username = !network.username.isEmpty ? network.username : (!self.username.isEmpty ? self.username : nick)
        let realName = !network.realname.isEmpty ? network.realname : (!self.realName.isEmpty ? self.realName : nick)
        return (nick, alternates, username, realName)
    }
}
