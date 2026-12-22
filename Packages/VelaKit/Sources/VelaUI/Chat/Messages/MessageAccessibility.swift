// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaIntelligence
import VelaIRC

// VoiceOver and the messages.
//
// Each message is one element, read as one item: who said it, what they
// said, then what goes with it (that it mentions you, the message it
// replies to, its translation, its reactions) and last, while times are
// shown, when. While VoiceOver runs, the reply quote, the translation and
// the reaction chips under the text are left out of what it reads, so a
// swipe goes from one message to the next; what they do is in the
// message's actions ("Show Original Message", "Remove 👍", "Translate
// Again"). Link previews stay elements of their own, after the message:
// they have their own pictures, players and descriptions.
//
// The label is made once per line and again only when something it says
// changes (`MessageListController.accessibilityLabel(_:for:make:)`): rows
// ask for it every time they're built, VoiceOver or not.
//
// On the Mac, VO-Shift-M on a message opens the row's right-click menu:
// SwiftUI shows it for the message's element as it is.

/// Everything VoiceOver says about a line, and the words it comes to
/// (`label`). Equatable, so a row's label is made again only when one of
/// these changes.
nonisolated struct MessageAccessibility: Equatable, Sendable {
    /// A translation showing under a message.
    enum Translation: Equatable, Sendable {
        case translating(from: Locale.Language)
        case translated(String, from: Locale.Language)
        case failed(from: Locale.Language)
    }

    var kind: ChatLineKind
    var nick: String?
    var isSelf = false
    /// The line's text as it came (formatting and all); nil once the
    /// message is deleted.
    var text: String?
    /// Events: the `(user@host)` in a join, shown but not said.
    var userHost: String?
    var isHighlight = false
    var reply: ReplyTarget?
    var translation: Translation?
    var reactions: [ReactionSummary] = []
    /// Your nick, said as "you" among who reacted. Only with reactions.
    var selfNick = ""
    /// When it was sent, while times are shown; nil otherwise.
    var time: Date?
    /// The sender's status in the channel as a word ("operator"), while
    /// the custom layout's format shows `{mode}`: said after their name, as
    /// the member list says it, never its symbol ("@" would be "at").
    var rank: String?
    /// The account they're logged in to, while the format shows
    /// `{account}`: said after what goes with the message, before the time.
    var account: String?

    /// `line` with nothing around it: no reply, translation or reactions.
    init(line: ChatLine, showsTime: Bool) {
        kind = line.kind
        nick = line.nick
        isSelf = line.isSelf
        text = line.isRedacted ? nil : line.text
        userHost = line.kind.isConversation ? nil : line.userHost
        isHighlight = line.isHighlight
        time = showsTime ? line.time : nil
    }

    var label: String {
        guard kind.isConversation else {
            return Self.eventLabel(text: text ?? "", userHost: userHost, time: time)
        }
        var parts = [said]
        if isHighlight, !isSelf { parts.append("mentions you") }
        if let reply { parts.append(Self.replyPhrase(reply)) }
        if let translation { parts.append(Self.translationPhrase(translation)) }
        if let reactions = Self.reactionsPhrase(reactions, selfNick: selfNick) { parts.append(reactions) }
        if let account, !account.isEmpty { parts.append("logged in as \(account)") }
        if let time { parts.append(Self.spokenTime(time)) }
        return parts.joined(separator: ", ")
    }

    /// Who said what: "alice, hello", "You, hello", "alice waves",
    /// "Notice from alice, hello", "alice, message deleted". With a rank,
    /// it follows the name: "alice, operator, hello", "alice, operator,
    /// waves".
    private var said: String {
        let who = isSelf ? "You" : (nick ?? "")
        let rank = self.rank.map { ", \($0)" } ?? ""
        guard let text else { return who.isEmpty ? "Message deleted" : "\(who)\(rank), message deleted" }
        let plain = IRCFormatting.strip(text)
        switch kind {
        case .action:
            // The nick is part of the sentence ("alice waves"), yours too.
            guard let nick, !nick.isEmpty else { return plain }
            return rank.isEmpty ? "\(nick) \(plain)" : "\(nick)\(rank), \(plain)"
        case .notice:
            guard !who.isEmpty else { return "Notice, \(plain)" }
            return "Notice from \(isSelf ? "you" : who)\(rank), \(plain)"
        default:
            return who.isEmpty ? plain : "\(who)\(rank), \(plain)"
        }
    }

    // MARK: Pieces

    /// "replying to bob: did the build pass?", "replying to you: …",
    /// "replying to bob's deleted message", "replying to an earlier
    /// message".
    static func replyPhrase(_ reply: ReplyTarget) -> String {
        guard case .resolved(let parent) = reply else { return "replying to an earlier message" }
        let who = parent.isSelf ? "you" : (parent.nick ?? "someone")
        if parent.isRedacted { return parent.isSelf ? "replying to your deleted message" : "replying to \(who)'s deleted message" }
        let text = IRCFormatting.strip(parent.text)
        let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text
        if parent.kind == .action, let nick = parent.nick { return "replying to \(nick) \(firstLine)" }
        return "replying to \(who): \(firstLine)"
    }

    static func translationPhrase(_ translation: Translation) -> String {
        switch translation {
        case .translating(let source): "translating from \(source.translationDisplayName())"
        case .translated(let text, let source): "translated from \(source.translationDisplayName()): \(text)"
        case .failed(let source): "couldn't translate from \(source.translationDisplayName())"
        }
    }

    /// "1 reaction: 👍 from bob", "3 reactions: 👍 from you and alice;
    /// 🎉 from bob"; nil without any.
    static func reactionsPhrase(_ reactions: [ReactionSummary], selfNick: String) -> String? {
        let reactions = reactions.filter { !$0.nicks.isEmpty }
        guard !reactions.isEmpty else { return nil }
        let count = reactions.reduce(0) { $0 + $1.nicks.count }
        let each = reactions.map { "\($0.emoji) from \(people($0.nicks, selfNick: selfNick))" }
        return "\(count) \(count == 1 ? "reaction" : "reactions"): \(each.joined(separator: "; "))"
    }

    /// "you", "alice and you", "you, alice and bob", "alice, bob, carol and
    /// 2 others": you first, then up to three in all by name.
    static func people(_ nicks: [String], selfNick: String) -> String {
        var names = nicks
        if !selfNick.isEmpty, let mine = names.firstIndex(where: { $0.caseInsensitiveCompare(selfNick) == .orderedSame }) {
            names.remove(at: mine)
            names.insert("you", at: 0)
        }
        let shown = Array(names.prefix(3))
        let others = names.count - shown.count
        if others > 0 { return shown.joined(separator: ", ") + " and \(others) \(others == 1 ? "other" : "others")" }
        guard shown.count > 1 else { return shown.first ?? "" }
        return shown.dropLast().joined(separator: ", ") + " and " + shown[shown.count - 1]
    }

    /// An event as said: its text without a join's `(user@host)`, then the
    /// time. "dee joined #vela, 10:42 AM".
    static func eventLabel(text: String, userHost: String?, time: Date?) -> String {
        var said = IRCFormatting.strip(text)
        if let userHost, !userHost.isEmpty, let range = said.range(of: " (\(userHost))") {
            said.removeSubrange(range)
        }
        guard let time else { return said }
        return "\(said), \(spokenTime(time))"
    }

    /// The time as the system says it ("10:42 AM"), whatever format the
    /// list shows: seconds and brackets are noise read aloud.
    static func spokenTime(_ time: Date) -> String {
        time.formatted(date: .omitted, time: .shortened)
    }
}

// MARK: Labels for rows

extension MessageListController {
    /// What VoiceOver says about `item`'s message: the line, what it
    /// replies to, `translation` (when it's showing) and its reactions.
    /// Reading the reactions makes whoever asks depend on them, so only a
    /// view of its own asks (`MessageAccessibilityModifier`), not the row.
    func accessibility(for item: LineItem, translation: LineTranslationState?, showsTime: Bool, sender: MessageSender = .unknown) -> MessageAccessibility {
        let line = item.line
        var description = MessageAccessibility(line: line, showsTime: showsTime)
        description.rank = sender.rank
        description.account = sender.account
        guard !line.isRedacted else { return description }
        description.reply = item.reply
        switch translation {
        case .translating(let source): description.translation = .translating(from: source)
        case .translated(let text, let source): description.translation = .translated(text, from: source)
        case .failed(_, let source): description.translation = .failed(from: source)
        case .hidden, nil: break
        }
        if canReact(to: line) {
            description.reactions = buffer.reactions(for: line.msgid)
            if !description.reactions.isEmpty { description.selfNick = session.nick }
        }
        return description
    }

    /// `item`'s label, made once until something it says changes.
    func accessibilityLabel(for item: LineItem, translation: LineTranslationState?, showsTime: Bool, sender: MessageSender = .unknown) -> String {
        accessibilityLabel(accessibility(for: item, translation: translation, showsTime: showsTime, sender: sender), for: item.line.id)
    }

    /// Shows the message `parent` that a reply quotes, as clicking the
    /// quote does, and says what it is: VoiceOver stays on the reply.
    func showOriginal(_ parent: ChatLine, uiState: UIState, showsTime: Bool) {
        uiState.jump(to: parent.id, in: buffer.id)
        KeyboardAnnouncement.post("Original message: \(MessageAccessibility(line: parent, showsTime: showsTime).label)")
    }
}

// MARK: The message's element

extension View {
    /// Makes the message's text (with its name, in the Modern layout) the
    /// one VoiceOver element for the message, with everything its menus
    /// offer as actions (`MessageAccessibility`).
    func messageAccessibility(item: LineItem, rendered: RenderedText?, sender: MessageSender = .unknown) -> some View {
        modifier(MessageAccessibilityModifier(item: item, rendered: rendered, sender: sender))
    }
}

/// A view of its own, so that only it runs again when the message's
/// reactions or translation change, never the row.
private struct MessageAccessibilityModifier: ViewModifier {
    @Environment(MessageListController.self) private var controller
    @Environment(TranslationStore.self) private var translations
    @Environment(\.chatStyle) private var style
    @Environment(\.messageRotorNamespace) private var rotorNamespace
    let item: LineItem
    let rendered: RenderedText?
    /// The custom layout's `{mode}` and `{account}`, when its format shows
    /// them (`MessageListController.sender(of:)`).
    let sender: MessageSender

    func body(content: Content) -> some View {
        let line = item.line
        let label = controller.accessibilityLabel(for: item, translation: translations.state(for: line.id), showsTime: style.showTimestamps, sender: sender)
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityAddTraits(.isStaticText)
            .accessibilityActions {
                MessageAccessibilityActions(item: item, rendered: rendered)
            }
            .messageRotorEntry(line.id, in: rotorNamespace)
    }
}

/// A message's VoiceOver actions (`MessageAccessibility.actions(_:)`), and
/// what they do. Built with every row while an accessibility client runs,
/// so working them out is lookups, never a search or a rendering.
private struct MessageAccessibilityActions: View {
    @Environment(MessageListController.self) private var controller
    @Environment(UIState.self) private var uiState
    @Environment(AppModel.self) private var app
    @Environment(TranslationStore.self) private var translations
    @Environment(\.translationContext) private var translationContext
    @Environment(\.chatStyle) private var style
    @Environment(\.openReactionPicker) private var openReactionPicker
    @Environment(\.openURL) private var openURL
    @Environment(\.tileID) private var tileID
    let item: LineItem
    let rendered: RenderedText?

    var body: some View {
        // SwiftUI hands VoiceOver the actions last first (the hosted tests
        // check the order on the Mac), so they're given in reverse. Each
        // is its own id: offsets would shift as reactions come and go.
        let actions = MessageAccessibility.actions(context)
        ForEach(actions.reversed(), id: \.self) { action in
            Button(action.name) { perform(action) }
        }
    }

    private var context: MessageActionContext {
        let line = item.line
        var context = MessageActionContext(nick: line.nick, isSelf: line.isSelf, isRedacted: line.isRedacted)
        context.canReply = controller.canReply(to: line)
        if controller.canReact(to: line) {
            context.canReact = true
            context.opensReactionPicker = openReactionPicker != nil
            context.reactions = controller.buffer.reactions(for: line.msgid)
            context.frequentReactions = EmojiRecents.frequent(count: MessageAccessibility.quickReactions)
        }
        if case .resolved = item.reply { context.repliesToLoadedMessage = true }
        context.translation = translations.voiceOverOffer(for: line, context: translationContext)
        if let rendered {
            // An IRC link by what it opens ("Open #linux on Libera.Chat"),
            // not its address read out character by character.
            context.links = rendered.linkRuns.map { ($0.url, LinkMenuTitle.isIRC($0.url) ? LinkMenuTitle.title(for: $0.url) : $0.title) }
            context.webLinks = rendered.links
        }
        context.isConnected = controller.session.isConnected
        context.canDelete = controller.canDelete(line)
        context.canReport = controller.canReport(line)
        #if os(iOS)
        context.selectsText = true
        context.sharesLinks = true
        #endif
        return context
    }

    private func perform(_ action: MessageAccessibilityAction) {
        let line = item.line
        // One that opens, sends or types somewhere does it from the
        // message's tile, as a click there makes it the active one first:
        // VoiceOver's and Voice Control's come without a click.
        if action.actsFromItsTile { TileActions.activateTile(showing: controller.buffer.id, app: app) }
        switch action {
        case .reply:
            controller.reply(to: line, uiState: uiState, tile: tileID)
        case .react(let emoji):
            controller.addReaction(emoji, to: line)
        case .removeReaction(let emoji):
            controller.toggleReaction(emoji, on: line)
        case .addReaction:
            openReactionPicker?.open()
        case .showOriginal:
            if case .resolved(let parent) = item.reply {
                controller.showOriginal(parent, uiState: uiState, showsTime: style.showTimestamps)
            }
        case .translate:
            if let translationContext {
                translations.translateForVoiceOver(line, in: controller.buffer, context: translationContext)
            }
        case .translateAgain:
            if let translationContext {
                translations.translateAgain(line, in: controller.buffer, context: translationContext)
            }
        case .hideTranslation:
            translations.hide(line.id)
        case .copyText:
            controller.copyText(of: line)
        case .selectText:
            #if os(iOS)
            controller.selectingText = line
            #endif
        case .openLink(let url, _):
            openURL(url)
        case .copyLink(let url, _):
            controller.copyToPasteboard(url.absoluteString)
        case .shareLink(let url, _):
            #if os(iOS)
            LinkSharing.share(url)
            #endif
        case .copyNick(let nick):
            controller.copyToPasteboard(nick)
        case .message(let nick):
            controller.message(nick)
        case .whois(let nick):
            controller.whois(nick)
        case .userActions(let nick):
            showUserActions(nick: nick, line: line)
        case .report:
            controller.report(line, uiState: uiState)
        case .hideMessagesLike:
            controller.hideMessagesLike(line, uiState: uiState)
        case .delete:
            controller.confirmDelete(line)
        }
    }

    /// Everything you can do to the sender: on the Mac their menu, as U
    /// opens it from the keyboard; on iPhone and iPad the same items listed
    /// in the palette, as there a menu can't be opened from code.
    private func showUserActions(nick: String, line: ChatLine) {
        #if os(macOS)
        controller.openMenuForVoiceOver(.userMenu, at: .line(line.id))
        #else
        let actions = UserMenuActions(app: app, uiState: uiState, session: controller.session, buffer: controller.buffer)
        let items = actions.paletteActions(for: actions.target(nick: nick, userHost: line.userHost))
        guard !items.isEmpty else { return }
        uiState.commandPalette = .actions(PaletteActions(title: nick, items: items, returnsFocusTo: .messageBox))
        #endif
    }
}

// MARK: The actions

/// One of a message's VoiceOver actions.
nonisolated enum MessageAccessibilityAction: Hashable, Sendable {
    case reply
    case react(String)
    case removeReaction(String)
    case addReaction
    case showOriginal
    case translate
    case translateAgain(failed: Bool)
    case hideTranslation
    case copyText
    case selectText
    case openLink(URL, title: String)
    /// `title` names the link among several.
    case copyLink(URL, title: String?)
    case shareLink(URL, title: String?)
    case copyNick(String)
    case message(String)
    case whois(String)
    case userActions(String)
    case report
    case hideMessagesLike
    case delete

    /// Whether it opens a conversation, sends, or ends in a message box
    /// or a sheet, and so is done from the message's tile, made the active
    /// one first. The rest act on the message where it is.
    var actsFromItsTile: Bool {
        switch self {
        case .reply, .openLink, .message, .whois, .userActions, .report, .hideMessagesLike, .selectText: true
        case .react, .removeReaction, .addReaction, .showOriginal, .translate, .translateAgain, .hideTranslation,
             .copyText, .copyLink, .shareLink, .copyNick, .delete: false
        }
    }

    var name: String {
        switch self {
        case .reply: "Reply"
        case .react(let emoji): "React with \(emoji)"
        case .removeReaction(let emoji): "Remove \(emoji)"
        case .addReaction: "Add Reaction"
        case .showOriginal: "Show Original Message"
        case .translate: "Translate"
        case .translateAgain(let failed): failed ? "Try Again" : "Translate Again"
        case .hideTranslation: "Hide Translation"
        case .copyText: "Copy Text"
        case .selectText: "Select Text"
        case .openLink(_, let title): "Open \(title)"
        case .copyLink(_, let title): title.map { "Copy Link \($0)" } ?? "Copy Link"
        case .shareLink(_, let title): title.map { "Share Link \($0)…" } ?? "Share Link…"
        case .copyNick: "Copy Nick"
        case .message(let nick): "Message \(nick)"
        case .whois(let nick): "Whois \(nick)"
        case .userActions(let nick): "Actions for \(nick)…"
        case .report: "Report Message…"
        case .hideMessagesLike: "Hide Messages Like This…"
        case .delete: "Delete Message"
        }
    }
}

/// What a message's VoiceOver actions depend on.
nonisolated struct MessageActionContext: Sendable {
    /// Where the message's translation is, for its actions.
    enum Translation: Equatable, Sendable {
        /// Nothing to offer: no translation here, the same language, or
        /// someone's own message.
        case none
        case offered
        case translating
        case translated
        case failed
    }

    var nick: String?
    var isSelf = false
    var isRedacted = false
    var canReply = false
    var canReact = false
    /// The row can open its reaction picker.
    var opensReactionPicker = false
    var reactions: [ReactionSummary] = []
    /// Your most used reactions (`EmojiRecents`).
    var frequentReactions: [String] = []
    var repliesToLoadedMessage = false
    var translation = Translation.none
    /// The text's links, channel names too, and what each shows.
    var links: [(url: URL, title: String)] = []
    /// Its web links, which can be copied and shared.
    var webLinks: [URL] = []
    var isConnected = false
    var canDelete = false
    /// Someone else's message: Report Message… and Hide Messages Like This….
    var canReport = false
    /// iPhone and iPad: Select Text (the Mac's text selects in place) and
    /// Share Link.
    var selectsText = false
    var sharesLinks = false
}

extension MessageAccessibility {
    /// A message's VoiceOver actions: what its menus and hover toolbar
    /// offer, most used first: replying and reacting, the message it
    /// replies to, its translation, copying, its links, its sender.
    static func actions(_ context: MessageActionContext) -> [MessageAccessibilityAction] {
        var actions: [MessageAccessibilityAction] = []
        if context.canReply { actions.append(.reply) }
        if context.canReact {
            actions += reactionActions(existing: context.reactions, frequent: context.frequentReactions)
            if context.opensReactionPicker { actions.append(.addReaction) }
        }
        if context.repliesToLoadedMessage, !context.isRedacted { actions.append(.showOriginal) }
        switch context.translation {
        case .none: break
        case .offered: actions.append(.translate)
        case .translating: actions.append(.hideTranslation)
        case .translated: actions += [.translateAgain(failed: false), .hideTranslation]
        case .failed: actions += [.translateAgain(failed: true), .hideTranslation]
        }
        if !context.isRedacted {
            actions.append(.copyText)
            if context.selectsText { actions.append(.selectText) }
            actions += context.links.map { .openLink($0.url, title: $0.title) }
            let several = context.webLinks.count > 1
            for link in context.webLinks {
                let title = several ? LinkMenuTitle.title(for: link) : nil
                actions.append(.copyLink(link, title: title))
                if context.sharesLinks { actions.append(.shareLink(link, title: title)) }
            }
        }
        if let nick = context.nick, !nick.isEmpty {
            actions.append(.copyNick(nick))
            if !context.isSelf {
                actions.append(.message(nick))
                if context.isConnected { actions.append(.whois(nick)) }
            }
            actions.append(.userActions(nick))
        }
        if context.canReport { actions += [.report, .hideMessagesLike] }
        if context.canDelete { actions.append(.delete) }
        // A link posted twice is opened, copied and shared once.
        var seen: Set<MessageAccessibilityAction> = []
        return actions.filter { seen.insert($0).inserted }
    }

    /// The reactions a message offers: its existing ones (yours to remove,
    /// the others' to add yours to), then your most used ones that aren't
    /// there yet.
    static func reactionActions(existing: [ReactionSummary], frequent: [String]) -> [MessageAccessibilityAction] {
        var actions: [MessageAccessibilityAction] = []
        var offered: Set<String> = []
        for reaction in existing where !reaction.nicks.isEmpty && offered.insert(reaction.emoji).inserted {
            actions.append(reaction.includesSelf ? .removeReaction(reaction.emoji) : .react(reaction.emoji))
        }
        for emoji in frequent where offered.insert(emoji).inserted {
            actions.append(.react(emoji))
        }
        return actions
    }

    /// How many of your most used reactions a message offers VoiceOver, as
    /// many as its hover toolbar shows.
    static let quickReactions = 3
}

#if os(iOS)
/// The share sheet for a link, from the front window: for VoiceOver's
/// Share Link, which has no view of its own to present from.
@MainActor
enum LinkSharing {
    static func share(_ link: URL) {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        guard var presenter = window?.rootViewController else { return }
        while let presented = presenter.presentedViewController { presenter = presented }
        let sheet = UIActivityViewController(activityItems: [link], applicationActivities: nil)
        if let popover = sheet.popoverPresentationController, let view = presenter.view {
            // iPad: from the middle of the window, as there's no button.
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        presenter.present(sheet, animated: true)
    }
}
#endif

// MARK: The sender's actions as a list

extension UserMenuActions {
    /// `target`'s user menu as things to choose from in the palette (its
    /// actions mode), a submenu's items named after it ("Ignore ›
    /// Messages"), leaving out what's turned off.
    func paletteActions(for target: UserMenuTarget) -> [PaletteAction] {
        let menu = menu(for: [target])
        var items: [PaletteAction] = []
        func add(_ entries: [UserMenuEntry], prefix: String?) {
            for entry in entries {
                switch entry {
                case .item(let item):
                    guard item.isEnabled else { continue }
                    let title = prefix.map { "\($0) › \(item.title)" } ?? item.title
                    items.append(PaletteAction(id: "user-\(items.count)", title: title, systemImage: item.systemImage, isDestructive: item.isDestructive) {
                        perform(item.action, on: [target])
                    })
                case .submenu(let title, _, let entries):
                    add(entries, prefix: prefix.map { "\($0) › \(title)" } ?? title)
                }
            }
        }
        for section in menu.sections { add(section, prefix: nil) }
        return items
    }
}

// MARK: Hidden while VoiceOver reads the message

extension View {
    /// Leaves a part of a message (its reply quote, translation, reaction
    /// chips) out of what VoiceOver reads: the message says it and has its
    /// actions. Other assistive technologies, such as Voice Control and
    /// Switch Control, still reach it on its own.
    func foldedIntoMessageForVoiceOver() -> some View {
        modifier(FoldedForVoiceOver())
    }
}

private struct FoldedForVoiceOver: ViewModifier {
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    func body(content: Content) -> some View {
        // `isEnabled`: without VoiceOver, an `.accessibilityHidden(false)`
        // would put the part back in the tree UI tests and Apple's audit
        // read, under a panel or the palette.
        content.accessibilityHidden(true, isEnabled: voiceOver)
    }
}

// MARK: Speaking new mentions

/// `accessibility.announceMentions`: while VoiceOver runs, each new mention
/// in the conversation being read is said as it arrives ("alice: hey doug,
/// the build is green"). Only live lines from others: not history, not a
/// bouncer's playback, not your own. Several at once are said together, up
/// to `maxSpoken`. With tiles, a mention in a tile on screen that isn't the
/// active one names its conversation first ("#swift: alice: hey doug"); the
/// active tile's is said as it always was.
nonisolated enum MentionAnnouncement {
    static let maxSpoken = 3

    /// Whether `line` is a mention to say when it arrives.
    static func isAnnounceable(_ line: ChatLine) -> Bool {
        line.isHighlight && !line.isSelf && !line.isHistory && !line.isRedacted && line.kind.isConversation
    }

    /// What to say for `mentions`, just arrived; nil when nothing is said:
    /// the setting is off, VoiceOver isn't running, or the conversation
    /// isn't the one being read (`isReading`: shown in the front window of
    /// the active app). `conversation`, when given, is said first.
    static func text(
        for mentions: [ChatLine], isOn: Bool, isVoiceOverRunning: Bool, isReading: Bool, conversation: String? = nil
    ) -> String? {
        guard isOn, isVoiceOverRunning, isReading else { return nil }
        let spoken = mentions.filter(isAnnounceable)
        guard !spoken.isEmpty else { return nil }
        var text = ""
        for line in spoken.prefix(maxSpoken) {
            let phrase = self.phrase(for: line)
            if text.isEmpty {
                text = phrase
            } else {
                text += (text.last.map { ".!?…".contains($0) } == true ? " " : ". ") + phrase
            }
        }
        let more = spoken.count - maxSpoken
        if more > 0 { text += ". And \(more) more \(more == 1 ? "mention" : "mentions")" }
        if let conversation { text = "\(conversation): " + text }
        return text
    }

    /// "alice: hey doug", "alice waves at doug".
    static func phrase(for line: ChatLine) -> String {
        let text = IRCFormatting.strip(line.text)
        let nick = line.nick ?? ""
        if line.kind == .action { return nick.isEmpty ? text : "\(nick) \(text)" }
        return nick.isEmpty ? text : "\(nick): \(text)"
    }
}

/// Says each mention once, however many lists show its conversation.
@MainActor
enum MentionAnnouncer {
    /// The mentions said lately, oldest first.
    private static var spoken: [UUID] = []

    /// Says `mentions` (just arrived in a list) when `MentionAnnouncement`
    /// says to, leaving out any another list said already; `conversation`
    /// first, if given (`conversationName(for:in:app:)`).
    static func announce(_ mentions: [ChatLine], isOn: Bool, isReading: Bool, conversation: String? = nil) {
        guard isOn, !mentions.isEmpty else { return }
        let unsaid = mentions.filter { !spoken.contains($0.id) }
        guard let text = MentionAnnouncement.text(
            for: unsaid, isOn: isOn, isVoiceOverRunning: Platform.isVoiceOverRunning, isReading: isReading,
            conversation: conversation
        ) else { return }
        spoken.append(contentsOf: unsaid.map(\.id))
        if spoken.count > 64 { spoken.removeFirst(spoken.count - 64) }
        KeyboardAnnouncement.post(text)
    }

    /// The conversation to name before its mentions: with several tiles on
    /// screen, one that isn't the active tile's ("#swift"), since what's
    /// said isn't from the conversation you're in. Nil for the active
    /// tile's, or with one conversation on screen.
    static func conversationName(for buffer: BufferModel, in session: NetworkSession, app: AppModel) -> String? {
        guard app.shownBufferIDs.count > 1, app.selectedBufferID != buffer.id else { return nil }
        return BufferTitle.title(for: buffer, in: session)
    }
}
