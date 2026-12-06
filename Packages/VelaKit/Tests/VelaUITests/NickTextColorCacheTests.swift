// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI
import Testing
@testable import VelaCore
import VelaFoundation
import VelaIRC
import VelaStore
@testable import VelaTheme
@testable import VelaUI

/// Rendered texts follow who's here: someone joining, leaving or changing
/// nick re-renders the lines that mention them, and only those; a theme
/// switch re-renders everything.
@MainActor
@Suite("Nick colors in text stay current")
struct NickTextColorCacheTests {
    private func makeChannel(names: String = "@doug alice bob") -> (NetworkSession, BufferModel) {
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        session.nick = "doug"
        session.connectionState = .connected
        feed(session, ":doug!d@host JOIN #vela", ":irc.test 353 doug = #vela :\(names)", ":irc.test 366 doug #vela :End")
        return (session, session.buffer(named: "#vela")!)
    }

    private func feed(_ session: NetworkSession, _ lines: String...) {
        for line in lines { session.handle(.message(IRCMessage(line: line)!, batch: nil)) }
    }

    /// What the list does on each update.
    @discardableResult
    private func prepare(_ controller: MessageListController, theme: ResolvedTheme = .fallbackDark, colorsNicks: Bool = true) -> Int {
        controller.prepareText(
            palette: MessageTextPalette.cached(theme: theme, style: ChatStyle()),
            options: MessageTextOptions(
                renderFormatting: true, selfNick: controller.session.nick, channelTypes: ["#"],
                colorsNicks: colorsNicks, caseMapping: controller.session.isupport.caseMapping
            ),
            nickChangeCount: controller.buffer.nickChangeCount
        )
    }

    private func color(of word: String, in rendered: RenderedText) -> Color? {
        guard let range = rendered.attributed.range(of: word) else { return nil }
        return rendered.attributed[range].runs.first?.foregroundColor ?? nil
    }

    private func item(_ line: ChatLine) -> DisplayItem {
        .line(LineItem(line: line, isContinuation: false, reply: nil))
    }

    @Test func joinsPartsAndNickChangesReRenderOnlyTheLinesMentioningThem() {
        let (session, channel) = makeChannel()
        let controller = MessageListController(buffer: channel, session: session)
        let theme = ResolvedTheme.fallbackDark
        let welcome = ChatLine(kind: .message, nick: "alice", text: "carol, welcome!")
        let lunch = ChatLine(kind: .message, nick: "bob", text: "alice: lunch?")
        let build = ChatLine(kind: .message, nick: "alice", text: "the build is green")
        let knows = ChatLine(kind: .message, nick: "alice", text: "bob knows")

        let generation = prepare(controller)
        for line in [welcome, lunch, build, knows] { _ = controller.textCache.rendered(line) }
        #expect(color(of: "carol", in: controller.textCache.rendered(welcome)) == nil)
        #expect(color(of: "alice", in: controller.textCache.rendered(lunch)) == theme.nickColor(for: "alice").color)

        // carol joins: her welcome renders again, nothing else does.
        feed(session, ":carol!c@host JOIN #vela")
        #expect(prepare(controller) == generation)
        #expect(controller.textCache.count == 3)
        #expect(controller.textStamp(for: item(welcome)) != 0)
        #expect([lunch, build, knows].allSatisfy { controller.textStamp(for: item($0)) == 0 })
        #expect(color(of: "carol", in: controller.textCache.rendered(welcome)) == theme.nickColor(for: "carol").color)
        // Only that row runs again.
        #expect(DisplayItemRow(item: item(welcome), textGeneration: generation, textStamp: 0)
            != DisplayItemRow(item: item(welcome), textGeneration: generation, textStamp: controller.textStamp(for: item(welcome))))

        // alice leaves: the line mentioning her loses her color.
        feed(session, ":alice!a@host PART #vela")
        prepare(controller)
        #expect(controller.textStamp(for: item(lunch)) != 0)
        #expect(controller.textStamp(for: item(knows)) == 0)
        #expect(color(of: "alice", in: controller.textCache.rendered(lunch)) == nil)

        // bob becomes robert: "bob" is no one now.
        let before = controller.textStamp(for: item(welcome))
        feed(session, ":bob!b@host NICK robert")
        prepare(controller)
        #expect(controller.textStamp(for: item(knows)) != 0)
        #expect(controller.textStamp(for: item(welcome)) == before)
        #expect(color(of: "bob", in: controller.textCache.rendered(knows)) == nil)
        let robert = ChatLine(kind: .message, nick: "carol", text: "hi robert")
        #expect(color(of: "robert", in: controller.textCache.rendered(robert)) == theme.nickColor(for: "robert").color)
        #expect(prepare(controller) == generation)
    }

    /// With shades (`chat.nickColorSource`), someone already here moved onto
    /// a shade by a join is shown in it everywhere: where they're
    /// mentioned, their own lines (every row runs again once) and the
    /// member list. Off, they keep the theme's color.
    @Test func withShadesAJoinThatMovesSomeoneReRendersThem() {
        var theme = ResolvedTheme.fallbackDark
        theme.usesNickShades = true
        let geometry = theme.nickPaletteGeometry
        let index = theme.nickShades.firstIndex { !$0.isEmpty }!
        let same = Array((0...).lazy.map { "user\($0)" }.filter { NickColors.index(for: $0, palette: geometry) == index }.prefix(2)).sorted()
        let (first, second) = (same[0], same[1])
        let (session, channel) = makeChannel(names: "@doug \(second)")
        let controller = MessageListController(buffer: channel, session: session)
        let mention = ChatLine(kind: .message, nick: "doug", text: "ask \(second) about it")

        let generation = prepare(controller, theme: theme)
        #expect(color(of: second, in: controller.textCache.rendered(mention)) == theme.nickColor(at: index).color)
        #expect(theme.nickColor(for: second, in: channel) == theme.nickColor(at: index))

        // first sorts ahead of second on the same color: second moves to a shade.
        feed(session, ":\(first)!u@host JOIN #vela")
        let shade = theme.nickShades[index][0]
        #expect(prepare(controller, theme: theme) != generation)
        #expect(color(of: second, in: controller.textCache.rendered(mention)) == shade.color)
        #expect(theme.nickColor(for: second, in: channel) == shade)
        #expect(theme.memberListNickColor(Member(nick: second), isSelf: false, colorNicks: true, in: channel) == shade.color)
        #expect(theme.nickColor(for: first, in: channel) == theme.nickColor(at: index))

        // Theme's colors only: both have the theme's color.
        theme.usesNickShades = false
        #expect(theme.nickColor(for: second, in: channel) == theme.nickColor(at: index))
    }

    @Test func modesAndAwayDoNotReRenderAnything() {
        let (session, channel) = makeChannel()
        let controller = MessageListController(buffer: channel, session: session)
        let lunch = ChatLine(kind: .message, nick: "bob", text: "alice: lunch?")
        prepare(controller)
        _ = controller.textCache.rendered(lunch)
        feed(session, ":doug!d@host MODE #vela +o alice", ":alice!a@host AWAY :lunch")
        prepare(controller)
        #expect(controller.textCache.count == 1)
        #expect(controller.textStamp(for: item(lunch)) == 0)
    }

    @Test func aThemeSwitchReRendersEveryNick() {
        let (session, channel) = makeChannel()
        let controller = MessageListController(buffer: channel, session: session)
        let lunch = ChatLine(kind: .message, nick: "bob", text: "alice: lunch?")
        let dark = prepare(controller, theme: .fallbackDark)
        #expect(color(of: "alice", in: controller.textCache.rendered(lunch)) == ResolvedTheme.fallbackDark.nickColor(for: "alice").color)
        let light = prepare(controller, theme: .fallbackLight)
        #expect(light != dark)
        #expect(controller.textCache.count == 0)
        #expect(color(of: "alice", in: controller.textCache.rendered(lunch)) == ResolvedTheme.fallbackLight.nickColor(for: "alice").color)
    }

    /// A theme whose nick palette changes but nothing else the text uses
    /// still re-renders: the palette carries the nick colors.
    @Test func aNewNickPaletteAloneReRenders() {
        let base = ResolvedTheme.fallbackDark
        let shifted = ResolvedTheme(
            id: base.id, name: base.name, kind: base.kind, vibrancy: base.vibrancy, colors: base.colors,
            nickColors: Array(base.nickColors.reversed()), ircColors: base.ircColors
        )
        #expect(MessageTextPalette(theme: base, style: ChatStyle()) != MessageTextPalette(theme: shifted, style: ChatStyle()))
    }

    @Test func aBurstStartsOverOnce() {
        let (session, channel) = makeChannel()
        let controller = MessageListController(buffer: channel, session: session)
        let lunch = ChatLine(kind: .message, nick: "bob", text: "alice: lunch?")
        let generation = prepare(controller)
        _ = controller.textCache.rendered(lunch)
        // A netsplit heals: a hundred people rejoin before the list updates.
        for index in 0..<100 { feed(session, ":user\(index)!u@host JOIN #vela") }
        #expect(prepare(controller) == generation + 1)
        #expect(controller.textCache.count == 0)
        #expect(prepare(controller) == generation + 1)
    }

    @Test func withTheSettingOffNothingIsColoredOrDropped() {
        let (session, channel) = makeChannel()
        let controller = MessageListController(buffer: channel, session: session)
        let welcome = ChatLine(kind: .message, nick: "alice", text: "carol, welcome! bob says hi")
        prepare(controller, colorsNicks: false)
        #expect(color(of: "bob", in: controller.textCache.rendered(welcome)) == nil)
        feed(session, ":carol!c@host JOIN #vela")
        prepare(controller, colorsNicks: false)
        #expect(controller.textCache.count == 1)
        #expect(controller.textStamp(for: item(welcome)) == 0)
    }

    @Test func eventLinesKeepTheirLook() {
        let (session, channel) = makeChannel()
        let controller = MessageListController(buffer: channel, session: session)
        prepare(controller)
        let topic = ChatLine(kind: .topic, nick: "alice", text: "alice changed the topic to: ask bob")
        #expect(color(of: "bob", in: controller.textCache.rendered(topic)) == nil)
    }

    @Test func aConversationColorsThePersonItsWith() {
        let (session, _) = makeChannel()
        let query = session.ensureBuffer(name: "alice", kind: .query, persist: false)
        let controller = MessageListController(buffer: query, session: session)
        prepare(controller)
        let line = ChatLine(kind: .message, nick: "alice", text: "ALICE here, bob says hi")
        let rendered = controller.textCache.rendered(line)
        #expect(color(of: "ALICE", in: rendered) == ResolvedTheme.fallbackDark.nickColor(for: "alice").color)
        #expect(color(of: "bob", in: rendered) == nil)
        // The server buffer has nobody to color.
        let server = MessageListController(buffer: session.serverBuffer, session: session)
        #expect(server.nickColorChoice(word: "alice", folded: "alice", geometry: ResolvedTheme.fallbackDark.nickPaletteGeometry, usesShades: false) == nil)
    }
}

/// Your own nick has one color everywhere, and nobody else gets one like it.
@MainActor
@Suite("Your own nick's color")
struct SelfNickColorTests {
    @Test func theSameInTheMemberListAndMessages() {
        let theme = ResolvedTheme.fallbackDark
        let me = Member(nick: "r3volution11")
        for colorNicks in [true, false] {
            let header = theme.nickDisplayColor("r3volution11", isSelf: true, colorNicks: colorNicks, in: nil)
            #expect(header == theme[ThemeKey.chatSelfNick])
            #expect(theme.memberListNickColor(me, isSelf: true, colorNicks: colorNicks, in: nil) == header)
        }
        // Someone else matches their messages too.
        let channel = BufferModel(id: BufferID(networkID: UUID(), foldedName: "#vela"), name: "#vela", kind: .channel)
        let other = Member(nick: "Templarian")
        #expect(theme.memberListNickColor(other, isSelf: false, colorNicks: true, in: channel)
            == theme.nickDisplayColor("Templarian", isSelf: false, colorNicks: true, in: channel))
    }

    /// The report: in Palenight, with seven people in a channel, your nick
    /// (r3volution11) and Templarian's looked the same in the chat, while
    /// the member list showed them in two blues. Palenight's self color
    /// (#C792EA) is in its nick palette, beside #A9B4FF and #82AAFF; a blue
    /// accent makes the self color a blue like #82AAFF itself.
    @Test func thePalenightChannelFromTheReport() throws {
        let palenight = ResolvedTheme.fallbackDark
        let blue: ThemeColor = try #require(ThemeColor(hex: "#82AAFF"))
        var blueColors = palenight.colors
        blueColors[ThemeKey.chatSelfNick] = blue
        let blueSelf = ResolvedTheme(
            id: palenight.id, name: palenight.name, kind: palenight.kind, vibrancy: palenight.vibrancy,
            colors: blueColors, nickColors: palenight.nickColors, ircColors: palenight.ircColors
        )
        let others = ["Templarian", "jeebz", "tomf", "xmn", "kenji", "ada"]
        for theme in [palenight, blueSelf] {
            let session = NetworkSession(config: NetworkConfig(name: "Libera", host: "irc.test", nick: "r3volution11"), database: nil)
            session.nick = "r3volution11"
            session.connectionState = .connected
            let joining = [
                ":r3volution11!u@host JOIN #vela",
                ":irc.test 353 r3volution11 = #vela :@r3volution11 \(others.joined(separator: " "))",
                ":irc.test 366 r3volution11 #vela :End",
            ]
            let talking = others.map { ":\($0)!u@host PRIVMSG #vela :hello" } + [":r3volution11!u@host PRIVMSG #vela :hi all"]
            for line in joining + talking {
                session.handle(.message(IRCMessage(line: line)!, batch: nil))
            }
            let channel = try #require(session.buffer(named: "#vela"))
            #expect(channel.memberCount == 7)
            let me = theme.color(ThemeKey.chatSelfNick)
            for nick in others {
                let color = theme.nickColor(for: nick)
                #expect(color.distance(to: me) >= NickPaletteGeometry.oklabSimilar, "self \(me.hex): \(nick) is \(color.hex)")
                // The member list agrees with the chat.
                #expect(theme.memberListNickColor(Member(nick: nick), isSelf: false, colorNicks: true, in: channel) == color.color)
            }
            // Everyone talking has a color of their own.
            #expect(theme.memberListNickColor(Member(nick: "r3volution11"), isSelf: true, colorNicks: true, in: channel)
                == theme.nickDisplayColor("r3volution11", isSelf: true, colorNicks: true, in: channel))
        }
    }

    /// A mention of you in someone's message is in your nick color, as on
    /// your own messages and in the member list, in every built-in theme.
    @Test func mentionsOfYouAreInYourNickColor() throws {
        for (id, definition) in ThemeLoader.builtInDefinitions {
            let theme = try ThemeResolver.resolve(definition, id: id, includeLoader: { try ThemeLoader.builtInDefinition(named: $0) }, overrides: .none)
            let me = theme[ThemeKey.chatSelfNick]
            let palette = MessageTextPalette(theme: theme, style: ChatStyle())
            #expect(palette.mention == me, "\(id)")
            let rendered = MessageTextRenderer.render(
                "Doug: lunch?", palette: palette,
                options: MessageTextOptions(renderFormatting: true, selfNick: "doug", channelTypes: ["#"], colorsNicks: true, caseMapping: .rfc1459),
                highlightMentions: true, nicks: { _, _ in NickColorChoice(index: 0, clashRank: 0) }
            )
            let range = try #require(rendered.attributed.range(of: "Doug"))
            #expect(rendered.attributed[range].runs.first?.foregroundColor == me, "\(id)")
            #expect(theme.nickDisplayColor("doug", isSelf: true, colorNicks: true, in: nil) == me)
            #expect(theme.memberListNickColor(Member(nick: "doug"), isSelf: true, colorNicks: true, in: nil) == me)
        }
    }

    /// A recap naming you (a topic's people, who'll do what) uses your nick
    /// color; anyone else is in their color in that conversation.
    @Test func aRecapNamesYouInYourColor() {
        let theme = ResolvedTheme.fallbackDark
        let session = NetworkSession(config: NetworkConfig(name: "Test", host: "irc.test", nick: "doug"), database: nil)
        session.nick = "doug"
        let channel = BufferModel(id: BufferID(networkID: UUID(), foldedName: "#vela"), name: "#vela", kind: .channel)
        #expect(theme.recapNickColor("Doug", colorNicks: true, in: (session, channel)) == theme[ThemeKey.chatSelfNick])
        #expect(theme.recapNickColor("doug", colorNicks: false, in: (session, channel)) == theme[ThemeKey.chatSelfNick])
        #expect(theme.recapNickColor("alice", colorNicks: true, in: (session, channel))
            == theme.nickDisplayColor("alice", isSelf: false, colorNicks: true, in: channel))
    }

    @Test func nickColorsInTextNeverLookLikeYou() {
        let theme = ResolvedTheme.fallbackDark
        let palette = MessageTextPalette(theme: theme, style: ChatStyle())
        let me = theme.color(ThemeKey.chatSelfNick)
        #expect(!theme.nickPaletteGeometry.reserved.isEmpty)
        for index in theme.nickPaletteGeometry.available {
            #expect(palette.nickColor(at: index) == theme.nickPalette[index].color)
            #expect(theme.nickPalette[index].distance(to: me) >= NickPaletteGeometry.oklabSimilar)
        }
    }
}
