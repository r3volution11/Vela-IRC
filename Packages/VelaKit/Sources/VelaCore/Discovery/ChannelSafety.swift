// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// What Find Channels and Discover leave out: channels for adults (by the
/// words in their names and topics), ones with too few people, and ones
/// you hid. Networks don't label channels, so this is a filter, not a
/// guarantee; Report and Hide cover what it misses.
nonisolated public enum ChannelSafety {
    /// Whole words that mark a channel for adults.
    static let adultWords: Set<String> = [
        "nsfw", "porn", "porno", "xxx", "sex", "sexy", "sexual", "hentai", "nude", "nudes", "naked",
        "erotic", "erotica", "fetish", "fetishes", "bdsm", "kink", "kinky", "milf", "lewd", "horny",
        "onlyfans", "camgirl", "camgirls", "escort", "escorts", "hookup", "hookups", "swingers",
        "swinger", "incest", "yiff", "pedo", "loli", "shota", "18plus", "adult", "adults", "xxxx",
        "cybersex", "sexting", "dating", "singles", "stripper", "boobs", "tits", "cock",
        "pussy", "orgy", "gangbang", "rape",
    ]

    /// Pieces that mark a word for adults wherever they appear in it
    /// ("pornhub", "hentaihaven").
    static let adultFragments = ["porn", "hentai", "nsfw", "xxx", "fetish", "bdsm", "erotic", "onlyfans", "cybersex"]

    /// Whether a channel's name or topic is for adults.
    public static func isForAdults(name: String, topic: String) -> Bool {
        let text = (name + " " + topic).lowercased()
        // "18+" and "+18" before splitting drops the "+".
        if text.contains("18+") || text.contains("+18") { return true }
        let words = text.split { !$0.isLetter && !$0.isNumber }
        for word in words {
            if adultWords.contains(String(word)) { return true }
            if adultFragments.contains(where: { word.contains($0) }) { return true }
        }
        return false
    }

    /// Whether `channel` shows, with these settings.
    public static func allows(
        _ channel: DiscoveredChannel,
        showAdult: Bool,
        minimumPeople: Int,
        hidden: Set<String>
    ) -> Bool {
        if hidden.contains(channel.id) { return false }
        if let users = channel.users, users < minimumPeople { return false }
        if !showAdult, isForAdults(name: channel.name, topic: channel.topic) { return false }
        return true
    }
}

/// Discover's topics: each is a search of erkstats.info for its words, so
/// what shows is what networks themselves say about their channels. Vela
/// picks no channels.
nonisolated public struct DiscoveryTopic: Sendable, Hashable, Identifiable {
    public let id: String
    public let title: String
    /// An SF Symbol.
    public let symbol: String
    /// What's searched for.
    public let terms: [String]

    public static let all: [DiscoveryTopic] = [
        DiscoveryTopic(id: "programming", title: "Programming", symbol: "chevron.left.forwardslash.chevron.right", terms: ["programming", "coding"]),
        DiscoveryTopic(id: "linux", title: "Linux and Unix", symbol: "terminal", terms: ["linux", "bsd"]),
        DiscoveryTopic(id: "opensource", title: "Open Source", symbol: "shippingbox", terms: ["open source", "foss"]),
        DiscoveryTopic(id: "apple", title: "Apple", symbol: "apple.logo", terms: ["apple", "macos"]),
        DiscoveryTopic(id: "security", title: "Security", symbol: "lock.shield", terms: ["security", "privacy"]),
        DiscoveryTopic(id: "science", title: "Science and Math", symbol: "atom", terms: ["science", "math"]),
        DiscoveryTopic(id: "electronics", title: "Electronics and Radio", symbol: "cpu", terms: ["electronics", "ham radio"]),
        DiscoveryTopic(id: "gaming", title: "Gaming", symbol: "gamecontroller", terms: ["gaming", "games"]),
        DiscoveryTopic(id: "music", title: "Music", symbol: "music.note", terms: ["music"]),
        DiscoveryTopic(id: "anime", title: "Anime and Manga", symbol: "sparkles.tv", terms: ["anime", "manga"]),
        DiscoveryTopic(id: "books", title: "Books and Writing", symbol: "book", terms: ["books", "writing"]),
        DiscoveryTopic(id: "chat", title: "Chat", symbol: "bubble.left.and.bubble.right", terms: ["chat", "social"]),
        DiscoveryTopic(id: "help", title: "IRC Help", symbol: "questionmark.circle", terms: ["irc help"]),
    ]

    public init(id: String, title: String, symbol: String, terms: [String]) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.terms = terms
    }
}
