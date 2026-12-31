// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaFoundation
import VelaIRC
import VelaStore

/// Sample networks, channels and conversations shown in demo mode
/// (`-VelaDemoMode YES`) and SwiftUI previews. Nothing connects, and
/// nothing is fetched: the pictures, GIFs, videos and link cards its lines
/// link to are bundled with the app (VelaUI's `DemoMedia`). Times count
/// back from now, or from the time `--demo-clock` gives (`DemoClock`).
enum DemoContent {
    /// Your nick in the demo.
    static let nick = "doug"

    /// Adds the sample networks, selecting #vela unless `selectsChannel` is
    /// false. `busy` (`--demo-busy`) adds more networks, channels and
    /// private conversations than fit (`populateBusy(libera:)`); without
    /// it, the demo is as the website's screenshots and clips show it.
    static func populate(_ app: AppModel, selectsChannel: Bool = true, busy: Bool = false) {
        let libera = makeSession(name: "Libera.Chat", host: "irc.libera.chat", nick: "doug")
        let oftc = makeSession(name: "OFTC", host: "irc.oftc.net", nick: "doug")
        // "vela" is a highlight word there (Activity's word mention).
        let soju = makeSession(name: "Ergo Testnet", host: "testnet.ergo.chat", nick: "doug", highlightWords: ["vela"])

        populateLibera(libera)
        populateOFTC(oftc)
        populateErgo(soju)
        oftc.connectionState = .disconnected
        let busyContent = busy ? populateBusy(libera: libera) : (sessions: [], mentions: [])
        populateActivity(app, libera: libera, oftc: oftc, ergo: soju, more: busyContent.mentions)

        app.installDemoSessions([libera, oftc, soju] + busyContent.sessions, selectsChannel: selectsChannel)
        applyDemoMediaSettings(app, libera: libera)
    }

    /// Quick Connect in demo mode (tests, screenshots, the App Store's
    /// videos): nothing connects. Adds the demo's own network of that name
    /// with its sample content (a bare one for a network the demo doesn't
    /// have), "connects" and "joins" at a pace a video can follow, and
    /// selects the channel, with sample people and lines in it. With an
    /// `account`, the console says it logged in.
    static func quickConnect(
        _ channel: DiscoveredChannel,
        network: DiscoveryNetwork,
        nick: String,
        account: String? = nil,
        app: AppModel,
        progress: (ChannelDiscovery.JoinStep) -> Void
    ) async -> BufferModel {
        let session = await quickConnect(to: network, nick: nick, account: account, app: app, progress: progress)
        progress(.joining)
        try? await app.actionClock.sleep(.milliseconds(600))
        let buffer = session.buffer(named: channel.name) ?? joinedChannel(channel, in: session, nick: nick)
        buffer.isJoined = true
        app.select(buffer)
        return buffer
    }

    /// Quick Connect without a channel in demo mode (an `irc://` link to a
    /// network): adds the demo's own network of that name (a bare one for
    /// a network the demo doesn't have) and "connects" it, at a pace a
    /// video can follow. Nothing connects.
    static func quickConnect(
        to network: DiscoveryNetwork,
        nick: String,
        account: String? = nil,
        app: AppModel,
        progress: (ChannelDiscovery.JoinStep) -> Void
    ) async -> NetworkSession {
        progress(.connecting)
        let session = makeSession(name: network.name, host: network.host, nick: nick)
        session.connectionState = .connecting
        app.addDemoSession(session)
        try? await app.actionClock.sleep(.milliseconds(900))
        switch ChannelDiscovery.normalized(network.name) {
        case "liberachat": populateLibera(session)
        case "oftc": populateOFTC(session)
        case "ergotestnet": populateErgo(session)
        default:
            console(session, "Connected as \(nick)")
            console(session, "Welcome to the \(network.name) IRC network, \(nick)")
        }
        if let account {
            console(session, "Authenticated as \(account) — SASL authentication successful")
        }
        session.connectionState = .connected
        return session
    }

    /// A channel just joined in demo mode: its topic, a few people, and a
    /// welcome.
    private static func joinedChannel(_ channel: DiscoveredChannel, in session: NetworkSession, nick: String) -> BufferModel {
        let buffer = session.ensureBuffer(name: channel.name, kind: .channel, persist: false)
        buffer.topic = channel.topic.isEmpty ? nil : channel.topic
        members([
            ("@", "ChanServ"), ("@", "marisol"), ("+", "kenji"), ("", "ada"), ("", "priya"),
            ("", "theo"), ("", "wren"), ("", nick),
        ], in: buffer, session: session)
        buffer.insertSorted([
            say("ada", "morning, everyone", 6),
            say("kenji", "morning ada", 5),
            event(.join, nick, "\(nick) (\(nick)@user/\(nick)) joined \(channel.name)", 0.2),
            say("priya", "welcome, \(nick)! ask away, someone's usually around", 0.1),
        ])
        return buffer
    }

    /// Activity (the bell): the demo's mentions, which never went through
    /// a session. #vela's is read (you answered it); #ergo's reply to you
    /// and #debian's newest mention are unread, the only unread lines
    /// there, each counted in its channel's mention badge. Out of the way
    /// of the screenshots: #ergo and #debian aren't shown in any. `more` are
    /// the busy demo's (`--demo-busy`).
    private static func populateActivity(_ app: AppModel, libera: NetworkSession, oftc: NetworkSession, ergo: NetworkSession, more: [ActivityEntry] = []) {
        func entry(_ session: NetworkSession, _ channel: String, _ msgid: String, _ reason: ActivityReason, word: String? = nil, read: Bool) -> ActivityEntry? {
            guard let buffer = session.buffer(named: channel), let line = buffer.line(withMsgid: msgid) else { return nil }
            var entry = ActivityEntry(line: line, in: buffer, networkName: session.displayName, reason: reason, matchedWord: word)
            entry.isRead = read
            return entry
        }
        app.activity.load([
            entry(libera, "#vela", "demo-highlight", .nick, read: true),
            entry(ergo, "#ergo", "demo-ergo-reply", .reply, read: false),
            entry(ergo, "#ergo", "demo-ergo-word", .word, word: "Vela", read: true),
            entry(oftc, "#debian", "demo-debian-mention", .nick, read: false),
            entry(oftc, "#debian", "demo-debian-thanks", .nick, read: true),
        ].compactMap { $0 } + more)
    }

    /// Demo-only media settings (written to the demo's throwaway settings
    /// file; `--set` can still override them): a site rule that blocks
    /// `blocked.example`, linked in #media, and #vela-offtopic blurred.
    /// `nsfw.example`, also linked in #media, is a demo-only adult domain
    /// (`AppModel.previewContext(for:)`).
    private static func applyDemoMediaSettings(_ app: AppModel, libera: NetworkSession) {
        app.settings[.mediaSiteRules] = ["blocked.example": .string("block")]
        if let offtopic = libera.buffer(named: "#vela-offtopic") {
            app.settings[.mediaBlurredBuffers] = [offtopic.id.description]
            // Its Spanish, Japanese and German lines show translations.
            app.settings[.translationAutoTranslate] = [offtopic.id.description]
        }
    }

    static func makeSession(name: String, host: String, nick: String, highlightWords: [String] = []) -> NetworkSession {
        var config = NetworkConfig(name: name, host: host, nick: nick)
        config.highlightWords = highlightWords
        let session = NetworkSession(config: config, database: nil)
        session.connectionState = .connected
        session.echoesWithoutServer = true
        session.nick = nick
        session.capabilities = ["server-time", "message-tags", "echo-message", "batch", "draft/chathistory", "away-notify", "draft/message-redaction"]
        var support = ISupport()
        support.apply(["PREFIX=(qaohv)~&@%+", "CHANTYPES=#", "NETWORK=\(name)", "CASEMAPPING=rfc1459"])
        session.isupport = support
        session.receivesTyping = session.supportsTyping
        return session
    }

    /// Counted back from the demo's clock (`--demo-clock`, `DemoClock`),
    /// read for each line, so lines given the same minute keep their order.
    static func time(_ minutesAgo: Double) -> Date {
        DemoClock.now.addingTimeInterval(-minutesAgo * 60)
    }

    /// Minutes back from the demo's clock to `hour`:`minute` on the day
    /// before its today, whatever the time: for history from last night,
    /// under its own date line.
    static func minutesAgo(yesterdayAt hour: Int, _ minute: Int) -> Double {
        let calendar = Calendar.current
        let now = DemoClock.now
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)),
              let then = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: yesterday)
        else { return 24 * 60 }
        return now.timeIntervalSince(then) / 60
    }

    /// A line in the network's console, at the demo's time.
    static func console(_ session: NetworkSession, _ text: String, kind: ChatLineKind = .info) {
        session.add(ChatLine(time: DemoClock.now, kind: kind, text: text), to: session.serverBuffer)
    }

    static func say(
        _ nick: String,
        _ text: String,
        _ minutesAgo: Double,
        kind: ChatLineKind = .message,
        msgid: String? = nil,
        isSelf: Bool = false,
        highlight: Bool = false,
        replyTo: String? = nil
    ) -> ChatLine {
        ChatLine(
            msgid: msgid ?? UUID().uuidString,
            time: time(minutesAgo),
            kind: kind,
            nick: nick,
            userHost: "\(nick)@user/\(nick)",
            text: text,
            isSelf: isSelf,
            isHighlight: highlight,
            replyTo: replyTo,
            isHistory: true
        )
    }

    static func event(_ kind: ChatLineKind, _ nick: String, _ text: String, _ minutesAgo: Double) -> ChatLine {
        ChatLine(time: time(minutesAgo), kind: kind, nick: nick, userHost: "\(nick)@user/\(nick)", text: text, isHistory: true)
    }

    /// `names`' members, with their prefixes; `accounts`, by nick, are
    /// the ones logged in (the custom layout's `{account}`).
    static func members(_ names: [(String, String)], accounts: [String: String] = [:], in buffer: BufferModel, session: NetworkSession) {
        var map: [String: Member] = [:]
        for (prefix, nick) in names {
            map[session.fold(nick)] = Member(nick: nick, prefixes: prefix, userHost: "\(nick)@user/\(nick)", account: accounts[nick], isAway: nick.hasSuffix("_away"))
        }
        buffer.replaceMembers(map)
        buffer.isJoined = true
    }

    private static func populateLibera(_ session: NetworkSession) {
        console(session, "Connected as doug")
        console(session, "Welcome to the Libera.Chat Internet Relay Chat Network doug")
        console(session, "- Libera.Chat is a free and open source community.", kind: .motd)

        let vela = session.ensureBuffer(name: "#vela", kind: .channel, persist: false)
        vela.topic = "Vela, IRC for Mac, iPhone and iPad · https://velairc.app · bugs and ideas welcome · be kind"
        vela.topicSetBy = "doug"
        members([
            ("~", "doug"), ("@", "marisol"), ("@", "kenji"), ("+", "ada"), ("+", "theo"),
            ("", "priya"), ("", "lukas"), ("", "nadia"), ("", "oskar_away"), ("", "wren"),
        ], accounts: [
            // Logged in to services, some under another name; the rest
            // aren't, as on any network.
            "doug": "doug", "marisol": "marisol", "kenji": "kenji", "ada": "ada", "theo": "theodore", "wren": "wren",
        ], in: vela, session: session)

        let lines: [ChatLine] = [
            event(.join, "priya", "priya (priya@user/priya) joined #vela", 182),
            say("marisol", "morning all ☕", 180),
            say("kenji", "o/ — the new theme engine landed on main last night", 179),
            say("kenji", "every surface reads from tokens now, even the title bar", 179),
            say("ada", "Palenight looks *so* good with the grouped layout", 176, msgid: "demo-ada-1"),
            event(.join, "lukas", "lukas (lukas@user/lukas) joined #vela", 170),
            event(.join, "nadia", "nadia (nadia@user/nadia) joined #vela", 169),
            event(.part, "wren", "wren left #vela (brb)", 168),
            event(.join, "wren", "wren (wren@user/wren) joined #vela", 166),
            say("theo", "here's the reference shot I was talking about, plankton bloom in the Barents Sea", 62),
            say("theo", "https://img.example.net/t/barents-bloom.jpg", 62, msgid: "demo-theo-img"),
            say("priya", "gorgeous. that's the vibe for the Ocean theme", 60, replyTo: "demo-theo-img"),
            say("doug", "updated the IRCv3 page on the site with chathistory notes → https://velairc.app/reference/ircv3", 45, msgid: "demo-doug-link", isSelf: true),
            say("lukas", "nice, chathistory + reactions are the big ones for me", 44),
            say("wren", "rail PR is up, here's a quick capture of it getting narrow https://wren.example.net/clips/rail-narrow.mp4", 30, msgid: "demo-video"),
            say("kenji", "smooth. nothing jumps when the window gets small", 29, replyTo: "demo-video"),
            say("ada", "me waiting for the next beta https://ada.example.org/gifs/moon-phases.gif", 20, msgid: "demo-gif"),
            say("nadia", "reads the release notes", 12, kind: .action),
            say("wren", "doug: can you review the sidebar rail PR when you get a sec?", 6, msgid: "demo-highlight", highlight: true),
            say("doug", "on it 👍", 5, isSelf: true),
            say("theo", "good read on picking night palettes, the part about keeping blues from going grey is spot on https://notes.example.org/2026/12/night-palettes", 2),
        ]
        vela.insertSorted(lines)
        vela.setReaction(msgid: "demo-ada-1", nick: "theo", emoji: "💜", active: true)
        vela.setReaction(msgid: "demo-ada-1", nick: "priya", emoji: "💜", active: true)
        vela.setReaction(msgid: "demo-ada-1", nick: "doug", emoji: "💜", active: true)
        vela.setReaction(msgid: "demo-theo-img", nick: "lukas", emoji: "🌊", active: true)
        vela.setReaction(msgid: "demo-video", nick: "ada", emoji: "👀", active: true)
        vela.setReaction(msgid: "demo-video", nick: "marisol", emoji: "👀", active: true)
        vela.setReaction(msgid: "demo-gif", nick: "kenji", emoji: "😂", active: true)
        // On the real clock, as typing expires by it (not `DemoClock`).
        vela.typingExpiry = ["lukas": Date().addingTimeInterval(3600)]
        vela.refreshTyping()

        let swift = session.ensureBuffer(name: "#swift", kind: .channel, persist: false)
        swift.topic = "Swift programming language · Be kind · Don't ask to ask, just ask"
        members([("@", "ChanServ"), ("@", "jorge"), ("+", "mina"), ("", "doug"), ("", "felix"), ("", "hana")], in: swift, session: session)
        swift.insertSorted([
            say("felix", "is there a way to make a struct nonisolated when the module defaults to MainActor?", 40),
            say("mina", "yep, `nonisolated struct Foo {}` works since 6.2", 39),
            say("felix", "oh perfect, thanks", 38),
            say("hana", "SE-0466 has all the details", 37),
        ])
        swift.unreadCount = 4

        // #macdev's two unread lines are GIFs (the website's media-gifs
        // screenshot): a launch from the welcome scene's valley, and a day
        // of Earth from NASA's EPIC camera. Both are bundled (`DemoMedia`).
        let macdev = session.ensureBuffer(name: "#macdev", kind: .channel, persist: false)
        macdev.topic = "macOS development"
        members([("@", "sam"), ("", "doug"), ("", "irene")], in: macdev, session: session)
        macdev.insertSorted([
            say("irene", "anyone else seeing the new Liquid Glass sidebar fight custom backgrounds?", 90),
            say("sam", "use your own split view if you want full control over the chrome", 88),
            say("irene", "did that. the rewrite ships tonight https://img.example.net/i/liftoff.gif", 12),
            say("sam", "nice. now it can have a background like this https://img.example.net/s/earth-day.gif", 9),
        ])
        macdev.unreadCount = 2
        macdev.highlightCount = 0

        populateMedia(session)

        let query = session.ensureBuffer(name: "marisol", kind: .query, persist: false)
        query.insertSorted([
            say("marisol", "hey! do you have a minute to look at the theme credits doc?", 15),
            say("doug", "sure, sending notes in a bit", 14, isSelf: true),
            say("marisol", "thank you 🙏", 13),
        ])
        query.unreadCount = 1
        query.highlightCount = 1
    }

    /// #media shows each kind of preview: a video player, an adult site's
    /// chip, a blocked site's chip (`applyDemoMediaSettings`) and, last so
    /// it's in view, a link card.
    /// #vela-offtopic is blurred, so its photo shows blurred until clicked.
    /// The video, the article and the photo are bundled (`DemoMedia`).
    private static func populateMedia(_ session: NetworkSession) {
        let media = session.ensureBuffer(name: "#media", kind: .channel, persist: false)
        media.topic = "Photos, video and anything worth a look · keep it SFW"
        media.topicSetBy = "kenji"
        members([
            ("~", "doug"), ("@", "kenji"), ("+", "ada"), ("+", "theo"),
            ("", "marisol"), ("", "nadia"), ("", "wren"),
        ], in: media, session: session)
        media.insertSorted([
            event(.join, "nadia", "nadia (nadia@user/nadia) joined #media", 75),
            say("kenji", "photo thread's open, post something you made or saw this week", 52),
            say("ada", "made a moving version of my valley wallpaper, finally https://ada.example.org/wallpapers/valley-morning.mp4", 48, msgid: "demo-media-video"),
            say("kenji", "the kayak drifting through is a nice touch", 47, replyTo: "demo-media-video"),
            say("wren", "a random nick just PMed me this, no idea what it is https://nsfw.example/gallery/2291", 30),
            say("doug", "don't open it, that nick's been PMing everyone all morning", 29, isSelf: true),
            say("kenji", "and the spam domain from yesterday is back https://blocked.example/free-gift-card", 14),
            say("doug", "reported both to network staff", 13, isSelf: true),
            say("theo", "something nicer: the sun's been busy https://news.example.com/science/2026/12/sun-filament", 6, msgid: "demo-media-card"),
            say("marisol", "aurora watch tonight then 👀", 5),
        ])
        media.setReaction(msgid: "demo-media-card", nick: "nadia", emoji: "🔭", active: true)
        media.setReaction(msgid: "demo-media-card", nick: "ada", emoji: "🔭", active: true)
        media.setReaction(msgid: "demo-media-video", nick: "wren", emoji: "😍", active: true)

        let offtopic = session.ensureBuffer(name: "#vela-offtopic", kind: .channel, persist: false)
        offtopic.topic = "Off-topic chat for #vela · be nice"
        members([("@", "marisol"), ("", "doug"), ("", "kenji"), ("", "lukas"), ("", "priya"), ("", "wren")], in: offtopic, session: session)
        // The Spanish, Japanese and German lines are translated automatically
        // (`applyDemoMediaSettings`), with canned translations
        // (`CannedTranslator.demo()`, which must match them exactly).
        offtopic.insertSorted([
            event(.join, "lukas", "lukas (lukas@user/lukas) joined #vela-offtopic", 70),
            say("wren", "is it just me or is everyone in #vela talking about themes today", 66),
            say("marisol", "it's theme week, every week", 65),
            say("priya", "anyone else up late for the geomagnetic storm alerts?", 54),
            say("lukas", "clouds here. the space station had a better view https://img.example.net/l/aurora-st-lawrence.jpg", 52),
            say("wren", "ok I need to move north", 50),
            say("priya", "the colours on that one 😍", 49),
            say("marisol", "¡Qué envidia! Aquí en Madrid el cielo estaba despejado, pero no se veía nada.", 46),
            say("kenji", "北海道でもオーロラが見えたらしいよ。写真を撮りに行けばよかったな。", 44),
            say("lukas", "Bei uns in Hamburg war es leider die ganze Nacht bewölkt.", 41),
            say("wren", "this channel went international overnight 🌍", 38),
        ])
    }

    private static func populateOFTC(_ session: NetworkSession) {
        console(session, "Disconnected: Connection reset by peer")
        let debian = session.ensureBuffer(name: "#debian", kind: .channel, persist: false)
        debian.topic = "Debian GNU/Linux support"
        // Two mentions for Activity: one read, and one since.
        debian.insertSorted([
            say("rafael", "apt full-upgrade went smoothly on trixie", 300),
            say("bea", "nice — any issues with the new kernel?", 298),
            say("doug", "none here. I kept notes on the upgrade, happy to share", 297, isSelf: true),
            say("bea", "doug: yes please, that would save me an evening", 295, msgid: "demo-debian-thanks", highlight: true),
            say("rafael", "doug: did those upgrade notes ever make it to the wiki? the release team is asking", 240,
                msgid: "demo-debian-mention", highlight: true),
        ])
        debian.lastReadAt = time(250)
        debian.unreadCount = 1
        debian.highlightCount = 1
    }

    private static func populateErgo(_ session: NetworkSession) {
        console(session, "Connected as doug")
        let ergo = session.ensureBuffer(name: "#ergo", kind: .channel, persist: false)
        ergo.topic = "Ergo IRCd · IRCv3 testing ground"
        members([("@", "slingamn"), ("", "doug"), ("", "kenji"), ("", "lukas"), ("", "tester")], in: ergo, session: session)
        // History from last night, under its own date line (chathistory),
        // all read: kenji's bot trying reactions, and lukas asking about
        // multiline, which slingamn answers this morning in a reply, before
        // tester's first time. Activity: "Vela" is a highlight word here
        // (read), and slingamn's answer to you replies to your question
        // (unread).
        ergo.insertSorted([
            say("kenji", "my bot can read reactions now. somebody react to this?", minutesAgo(yesterdayAt: 21, 47), msgid: "demo-ergo-bot"),
            say("kenji", "got both, with the msgid they point at", minutesAgo(yesterdayAt: 21, 48)),
            say("lukas", "is draft/multiline on here? long pastes still come through as separate lines for me",
                minutesAgo(yesterdayAt: 22, 4), msgid: "demo-ergo-multiline"),
            say("slingamn", "it is, your client has to ask for the cap first", 149, replyTo: "demo-ergo-multiline"),
            say("tester", "first time on the testnet with Vela, and chathistory just works", 95, msgid: "demo-ergo-word", highlight: true),
            say("tester", "testing \u{02}bold\u{02}, \u{1D}italic\u{1D}, \u{1F}underline\u{1F} and \u{03}04red\u{03} \u{03}09,01green on black\u{03} formatting", 50),
            say("tester", "\u{11}monospace code()\u{11} and \u{1E}strikethrough\u{1E}", 49),
            say("slingamn", "reactions and typing indicators work here", 48, msgid: "demo-ergo-1"),
            say("doug", "does chathistory send the reactions back too, or only the messages?", 32, msgid: "demo-ergo-doug", isSelf: true),
            say("slingamn", "both: the TAGMSGs come back in the same batch", 31, msgid: "demo-ergo-reply", highlight: true,
                replyTo: "demo-ergo-doug"),
        ])
        ergo.setReaction(msgid: "demo-ergo-bot", nick: "lukas", emoji: "👍", active: true)
        ergo.setReaction(msgid: "demo-ergo-bot", nick: "slingamn", emoji: "🙌", active: true)
        ergo.setReaction(msgid: "demo-ergo-1", nick: "doug", emoji: "🎉", active: true)
        ergo.lastReadAt = time(40)
        ergo.unreadCount = 1
        ergo.highlightCount = 1
    }
}

extension AppModel {
    /// Demo mode's `--nick-taken`: Libera.Chat asking for another nickname,
    /// both of its own taken, as a network does when every nickname it has
    /// is taken as it connects; with its console open unless
    /// `selectsConsole` is false (a `--select` chose another conversation).
    public func showNickRequestForDemo(selectsConsole: Bool = true) {
        guard isDemo, let libera = sessions.first(where: { $0.displayName == "Libera.Chat" }) else { return }
        let request = IRCNickRequest(
            rejected: "dougie", code: "433", serverReason: "Nickname is already in use",
            tried: [DemoContent.nick, "dougie"], suggestion: DemoContent.nick + "_"
        )
        libera.connectionState = .registering
        libera.nickRequest = request
        libera.add(ChatLine(time: DemoClock.now, kind: .error, text: NickPrompt.explanation(request, network: libera.displayName)), to: libera.serverBuffer)
        if selectsConsole { select(libera.serverBuffer) }
    }

    /// Demo mode's `--format-samples`: a notice and a message from a long
    /// nick in the conversation that's open, among its last lines, for
    /// pictures of the custom layout's formats (#vela has messages, an
    /// action and a mention of you already).
    public func addFormatSamplesForDemo() {
        guard isDemo, let buffer = selectedBuffer else { return }
        let now = DemoClock.now
        buffer.insertSorted([
            ChatLine(
                msgid: "demo-format-notice", time: now.addingTimeInterval(-4.5 * 60), kind: .notice,
                nick: "ChanServ", userHost: "ChanServ@services.libera.chat",
                text: "[\(buffer.name)] Welcome! Be kind, and the topic has the links.", isHistory: true
            ),
            ChatLine(
                msgid: "demo-format-long", time: now.addingTimeInterval(-3.5 * 60), kind: .message,
                nick: "a_rather_long_nickname", userHost: "a_rather_long_nickname@user/a_rather_long_nickname",
                text: "a long nick and a longer message, so you can see how the format sits beside a name like this one and where the text goes when it wraps past the edge",
                isHistory: true
            ),
        ])
    }

    /// Demo mode's `--columns-samples`: oskar_away saying something and
    /// felix joining, near the end of the selected conversation, so Columns
    /// on a small screen shows a nick cut short ("oskar…") and an event's
    /// time (#113's pictures).
    public func addColumnsSamplesForDemo() {
        guard isDemo, let buffer = selectedBuffer else { return }
        let now = DemoClock.now
        buffer.insertSorted([
            ChatLine(
                msgid: "demo-columns-long-nick", time: now.addingTimeInterval(-4 * 60), kind: .message,
                nick: "oskar_away", userHost: "oskar_away@user/oskar_away",
                text: "back. the Columns layout fits my phone now", isHistory: true
            ),
            ChatLine(
                time: now.addingTimeInterval(-1 * 60), kind: .join,
                nick: "felix", userHost: "felix@user/felix",
                text: "felix (felix@user/felix) joined \(buffer.name)", isHistory: true
            ),
        ])
    }
}
