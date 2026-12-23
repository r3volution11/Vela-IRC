// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaIRC

/// `--demo-busy`, given with `--demo`: more networks, channels and private
/// conversations than fit, for tests and checks of rows that overflow (the
/// tabs, the network row, the sidebar). Without it the demo is as it always
/// was, as the website's screenshots and clips need (`DemoBusyTests` holds
/// both).
///
/// - **Libera.Chat**, first and open at launch on #vela as in the plain
///   demo, gets 27 more channels after its own five (32 in all), eight of
///   them named with 25 characters or more, and three more private
///   conversations after marisol's. With tabs on top, its tab row runs
///   well past an iPhone's or an iPad's width, and a Mac window's.
/// - **Three more networks** follow Ergo Testnet, six in all: Starlight
///   Community Network and Andromeda Open Source Collective (long names)
///   and Nebula, with a few channels and a private conversation or two
///   each.
/// - **Unread lines** are spread across them, and four mentions of you,
///   each unread and in Activity: in the middle of Libera.Chat's channels
///   (#accessibility-testing-and-voiceover), at its end (#books and
///   #music-and-late-night-listening-club, the last channel) and on
///   Starlight (#help).
///
/// Each added conversation has a handful of lines and no links, so nothing
/// is fetched and launch stays quick. Nothing connects, as in the rest of
/// the demo; the added networks' hosts are `.example` ones.
extension DemoContent {
    /// A channel or private conversation the busy demo adds: its lines,
    /// oldest first (`nick`'s are yours), of which the last `unread` are
    /// unread. With `mentionsYou`, the last line mentions you: it's
    /// highlighted, unread, and in Activity.
    struct BusyConversation {
        var name: String
        var topic: String?
        var lines: [(nick: String, text: String)]
        var unread = 0
        var mentionsYou = false
    }

    /// A network the busy demo adds after the others.
    struct BusyNetwork {
        var name: String
        var host: String
        var channels: [BusyConversation]
        var queries: [BusyConversation] = []
    }

    /// Adds the busy demo's channels and private conversations to
    /// `libera`, after its own, and makes its other networks. Returns them,
    /// to go after the plain demo's, with Activity's entries for the
    /// mentions of you.
    static func populateBusy(libera: NetworkSession) -> (sessions: [NetworkSession], mentions: [ActivityEntry]) {
        var clock = BusyClock()
        var mentions: [ActivityEntry] = []
        add(busyLiberaChannels + busyLiberaQueries, to: libera, clock: &clock, mentions: &mentions)
        let sessions = busyNetworks.map { network in
            let session = makeSession(name: network.name, host: network.host, nick: nick)
            console(session, "Connected as \(nick)")
            console(session, "Welcome to the \(network.name) IRC network, \(nick)")
            add(network.channels + network.queries, to: session, clock: &clock, mentions: &mentions)
            return session
        }
        return (sessions, mentions)
    }

    /// Spreads the added conversations' times out, each one's newest line
    /// a few minutes older than the one before's, back over a few hours.
    private struct BusyClock {
        private var next: Double = 3

        /// The minutes ago of each of `count` lines, oldest first, two
        /// minutes apart.
        mutating func times(_ count: Int) -> [Double] {
            defer { next += 6 }
            return (0..<count).map { next + Double(count - 1 - $0) * 2 }
        }
    }

    private static func add(_ conversations: [BusyConversation], to session: NetworkSession, clock: inout BusyClock, mentions: inout [ActivityEntry]) {
        for conversation in conversations {
            let isChannel = conversation.name.hasPrefix("#")
            let buffer = session.ensureBuffer(name: conversation.name, kind: isChannel ? .channel : .query, persist: false)
            buffer.topic = conversation.topic
            let times = clock.times(conversation.lines.count)
            let mentionID = "demo-busy-\(session.displayName)-\(conversation.name)"
            let lines = conversation.lines.enumerated().map { index, line in
                let isMention = conversation.mentionsYou && index == conversation.lines.count - 1
                return say(line.nick, line.text, times[index], msgid: isMention ? mentionID : nil, isSelf: line.nick == nick, highlight: isMention)
            }
            if isChannel {
                // Those who spoke, the first an operator, and you.
                var people: [String] = []
                for line in conversation.lines where line.nick != nick && !people.contains(line.nick) { people.append(line.nick) }
                members(people.enumerated().map { ($0.offset == 0 ? "@" : "", $0.element) } + [("", nick)], in: buffer, session: session)
            }
            buffer.insertSorted(lines)
            if conversation.unread > 0 {
                buffer.lastReadAt = lines[lines.count - conversation.unread].time.addingTimeInterval(-30)
                buffer.unreadCount = conversation.unread
                // Every unread line in a private conversation is for you,
                // as marisol's is.
                if !isChannel { buffer.highlightCount = conversation.unread }
            }
            if conversation.mentionsYou, isChannel, let line = lines.last {
                buffer.highlightCount = 1
                mentions.append(ActivityEntry(line: line, in: buffer, networkName: session.displayName, reason: .nick, matchedWord: nil))
            }
        }
    }

    /// After Libera.Chat's #vela, #swift, #macdev, #media and #vela-offtopic.
    static let busyLiberaChannels: [BusyConversation] = [
        BusyConversation(name: "#vela-dev", topic: "Working on Vela · pull requests and reviews · be kind", lines: [
            ("kenji", "the tab row change is ready for another look"),
            ("ada", "looking now"),
            ("doug", "left two small comments, otherwise good to go"),
            ("kenji", "fixed both, thanks"),
        ]),
        BusyConversation(name: "#vela-themes", topic: "Share themes and palettes · run the contrast check before posting", lines: [
            ("theo", "made a palette from the Carina Nebula shot: deep teal and amber"),
            ("priya", "does it pass the contrast check?"),
            ("theo", "all but the dimmed timestamps, nudging those now"),
            ("marisol", "post it when it's done, I want it for the long nights"),
        ], unread: 3),
        BusyConversation(name: "#vela-release-planning-and-roadmap", topic: "What's next for Vela · decisions go in the roadmap", lines: [
            ("marisol", "draft notes for the next release are in the doc"),
            ("doug", "thanks, I'll read them tonight"),
            ("lukas", "can we squeeze in the tab overview polish?"),
        ]),
        BusyConversation(name: "#vela-translations", topic: "Translating the site and help pages · one language per thread", lines: [
            ("nadia", "the German glossary has the new tab terms now"),
            ("lukas", "danke! I'll check the settings pages next"),
        ], unread: 2),
        BusyConversation(name: "#ircv3", topic: "IRCv3 specifications and implementations", lines: [
            ("felix", "which servers do message redaction so far?"),
            ("mina", "Ergo does, and soju passes it through"),
            ("felix", "nice"),
        ]),
        BusyConversation(name: "#ircv3-specification-discussion", topic: "Long-form spec talk · drafts welcome", lines: [
            ("hana", "read markers and chathistory together make catching up across devices so much nicer"),
            ("jorge", "agreed, once more bouncers do both"),
            ("hana", "soju already does, that's what sold me on it"),
        ], unread: 1),
        BusyConversation(name: "#swiftui", topic: "SwiftUI · ask with a small sample", lines: [
            ("irene", "is there a clean way to keep a scroll view's position when the content above it grows?"),
            ("sam", "a scroll position with an anchor, and stable ids"),
            ("irene", "stable ids were the missing piece"),
            ("sam", "they usually are"),
            ("mina", "and watch out for geometry readers in rows, they add up"),
        ], unread: 5),
        BusyConversation(name: "#swift-concurrency-help-and-questions", topic: "Actors, tasks and Sendable · paste the error", lines: [
            ("felix", "Sendable warnings everywhere after turning on Swift 6 mode"),
            ("hana", "start with the types you pass between tasks, the rest follows"),
            ("felix", "down from 40 to 3, thanks"),
        ]),
        BusyConversation(name: "#ios-dev", topic: "iPhone and iPad development", lines: [
            ("jorge", "anyone else testing on the smallest iPhone? the 375-point screens catch everything"),
            ("irene", "always, and at the largest text size"),
        ], unread: 1),
        BusyConversation(name: "#accessibility", topic: "Accessibility in apps and on the web", lines: [
            ("ada", "rotor support for headings in chat would be lovely"),
            ("wren", "headings for the day dividers, maybe?"),
            ("ada", "exactly that"),
        ]),
        BusyConversation(name: "#accessibility-testing-and-voiceover", topic: "Testing with VoiceOver, Switch Control and the keyboard", lines: [
            ("wren", "the tab overview reads well with VoiceOver"),
            ("priya", "and with the keyboard alone?"),
            ("wren", "doug: Tab skips the close buttons there, is that on purpose?"),
        ], unread: 2, mentionsYou: true),
        BusyConversation(name: "#typography", topic: "Type on screens · fonts, sizes and spacing", lines: [
            ("marisol", "a monospaced 12 with a little extra line height is my sweet spot"),
            ("theo", "a narrow one for me, so two tiles fit"),
        ]),
        BusyConversation(name: "#color-science", topic: "OKLab, contrast and color spaces", lines: [
            ("priya", "OKLab lightness is so much easier to reason about than HSL"),
            ("kenji", "and the contrast math gets simpler too"),
            ("priya", "small nudges stay invisible, big ones never do"),
        ], unread: 2),
        BusyConversation(name: "#astronomy", topic: "Look up · clear skies to all", lines: [
            ("theo", "the Vela pulsar spins about 11 times a second"),
            ("nadia", "faster than I expected for something that big"),
            ("theo", "about 20 km across, so not that big really"),
        ]),
        BusyConversation(name: "#astrophotography-beginners-corner", topic: "First scopes, first mounts, first nebulae · no question too small", lines: [
            ("lukas", "first try at the Orion Nebula last night, 30 frames stacked"),
            ("nadia", "how long was each one?"),
            ("lukas", "15 seconds, the mount can't track longer"),
            ("theo", "that's how everyone starts, it only gets better"),
        ], unread: 4),
        BusyConversation(name: "#homelab", topic: "Racks, closets and the one server under the desk", lines: [
            ("sam", "moved the bouncer to the little box in the closet"),
            ("jorge", "soju?"),
            ("sam", "yep, keeping a week of history"),
        ]),
        BusyConversation(name: "#homelab-networking-and-self-hosting", topic: "VLANs, DNS, certificates and the rest", lines: [
            ("rafael", "the certificates renew themselves now, finally"),
            ("bea", "and the bouncer picks them up without a restart?"),
            ("rafael", "after a reload, yes"),
        ], unread: 1),
        BusyConversation(name: "#keyboards", topic: "Keyboards and the people who love them", lines: [
            ("kenji", "the new switches are in, lighter than I thought"),
            ("mina", "linear or tactile?"),
            ("kenji", "linear, 45 grams"),
        ]),
        BusyConversation(name: "#mechanical-keyboard-group-buys-and-builds", topic: "Group buys, build logs and keycap sets", lines: [
            ("mina", "the keycap set finally shipped, eight months later"),
            ("irene", "the waiting is part of the hobby"),
        ]),
        BusyConversation(name: "#retrocomputing", topic: "Old machines, new life", lines: [
            ("oskar", "got an old compact Mac booting again, new capacitors and all"),
            ("felix", "does it still smell like the 80s?"),
            ("oskar", "very much so"),
        ], unread: 3),
        BusyConversation(name: "#rust", topic: "Rust programming · be kind", lines: [
            ("jorge", "async closures are stable, that cleans up so much"),
            ("hana", "finally"),
        ]),
        BusyConversation(name: "#python", topic: "Python help and chat", lines: [
            ("bea", "the new package manager made our CI about four times faster"),
            ("rafael", "same here, the lock file alone was worth it"),
        ], unread: 2),
        BusyConversation(name: "#gamedev", topic: "Making games · show your progress", lines: [
            ("wren", "the jam entry is in: a tiny puzzle game about constellations"),
            ("ada", "can't wait to try it"),
        ]),
        BusyConversation(name: "#photography", topic: "Photos and the gear behind them", lines: [
            ("nadia", "golden hour by the harbor tonight, anyone coming?"),
            ("marisol", "if the clouds stay away"),
        ]),
        BusyConversation(name: "#coffee", topic: "Beans, brewers and the third cup", lines: [
            ("priya", "light roast or dark this morning?"),
            ("kenji", "light, a washed one from Ethiopia"),
            ("marisol", "dark, it's been a long week"),
            ("lukas", "whatever's in the pot ☕"),
            ("theo", "pour-over, always"),
            ("priya", "ok, everyone's order noted"),
        ], unread: 6),
        BusyConversation(name: "#books", topic: "What we're reading", lines: [
            ("hana", "halfway through a history of the telescope, it's wonderful"),
            ("felix", "adding it to the list"),
            ("hana", "doug: you wanted the title of the one about the first star maps, right?"),
        ], unread: 1, mentionsYou: true),
        BusyConversation(name: "#music-and-late-night-listening-club", topic: "Late-night listening · share what's playing", lines: [
            ("wren", "ambient night tonight, long tracks only"),
            ("oskar", "I have a 40-minute one ready"),
            ("wren", "doug: you said you'd bring the synth set, still on?"),
        ], unread: 2, mentionsYou: true),
    ]

    /// After Libera.Chat's marisol.
    static let busyLiberaQueries: [BusyConversation] = [
        BusyConversation(name: "kenji", lines: [
            ("kenji", "got a minute for the release checklist?"),
            ("kenji", "no rush, tomorrow is fine"),
        ], unread: 2),
        BusyConversation(name: "priya", lines: [
            ("priya", "thanks for the theme feedback!"),
            ("doug", "anytime"),
        ]),
        BusyConversation(name: "lukas", lines: [
            ("doug", "did the translations sync?"),
            ("lukas", "they did, all green"),
        ], unread: 1),
    ]

    /// After Ergo Testnet.
    static let busyNetworks: [BusyNetwork] = [
        BusyNetwork(name: "Starlight Community Network", host: "irc.starlight.example", channels: [
            BusyConversation(name: "#lobby", topic: "Welcome to Starlight · say hi", lines: [
                ("ada", "hi all, new here"),
                ("sam", "welcome, ada!"),
            ], unread: 1),
            BusyConversation(name: "#help", topic: "Ask anything about the network", lines: [
                ("felix", "how do I register my nick here?"),
                ("jorge", "doug: you wrote the guide for that, didn't you?"),
            ], unread: 1, mentionsYou: true),
            BusyConversation(name: "#starlight-community-announcements", topic: "Network news · operators only", lines: [
                ("jorge", "maintenance window this Sunday, about an hour"),
            ], unread: 1),
            BusyConversation(name: "#off-topic", topic: "Anything goes, within reason", lines: [
                ("wren", "anyone watching the meteor shower tonight?"),
                ("theo", "if it's clear, yes"),
            ]),
        ], queries: [
            BusyConversation(name: "stellar_cartographer", lines: [
                ("stellar_cartographer", "found the old star charts you asked about"),
            ], unread: 1),
        ]),
        BusyNetwork(name: "Nebula", host: "irc.nebula.example", channels: [
            BusyConversation(name: "#nebula", topic: "Nebula's main channel", lines: [
                ("mina", "quiet day today"),
                ("hana", "the best kind"),
            ]),
            BusyConversation(name: "#dev", topic: "Building things", lines: [
                ("irene", "who broke the build?"),
                ("sam", "me, fixing it now"),
                ("sam", "fixed"),
            ], unread: 3),
            BusyConversation(name: "#night-sky", topic: "Stargazing and dark-sky spots", lines: [
                ("nadia", "the Milky Way's core is up early this month"),
                ("lukas", "time to plan a trip"),
            ]),
        ], queries: [
            BusyConversation(name: "comet", lines: [
                ("comet", "are you around later?"),
            ], unread: 1),
        ]),
        BusyNetwork(name: "Andromeda Open Source Collective", host: "irc.andromeda.example", channels: [
            BusyConversation(name: "#general", topic: "Andromeda's projects · the code of conduct applies", lines: [
                ("bea", "the release candidate is out for testing"),
                ("rafael", "on it"),
            ], unread: 2),
            BusyConversation(name: "#andromeda-infrastructure-and-operations", topic: "Servers, CI and the build farm", lines: [
                ("rafael", "the CI queue is back to normal"),
                ("bea", "thanks for sorting it out"),
            ]),
            BusyConversation(name: "#random", topic: "Everything else", lines: [
                ("oskar", "who's bringing snacks to the meetup?"),
                ("felix", "I'll bring the good cookies"),
            ]),
        ]),
    ]
}
