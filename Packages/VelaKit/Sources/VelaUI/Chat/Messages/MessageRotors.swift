// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIRC
import VelaMedia

// VoiceOver's rotors in the messages: Messages, Mentions and Links, to go
// from one to the next without stepping through everything between.
//
// Reading the list, they're SwiftUI rotors on it (`MessageListRotors`),
// their entries tied to each message's element by its line's id
// (`messageRotorEntry(_:in:)`), so VoiceOver can go to a row the lazy
// stack hasn't built: the entry first scrolls it into view. With the
// messages' keyboard focus (⌥⌘2), the same rotors on the focused view move
// the keyboard's selection instead (`MessageKeyView`).
//
// What's in them is worked out from the display items only when VoiceOver
// asks, and kept until the lines change (`MessageListController
// .rotorEntries(_:)`): nothing per row, nothing while scrolling.

/// One of the messages' rotors, and which rows it goes to.
enum MessageRotor: CaseIterable, Sendable {
    case messages, mentions, links

    var name: String {
        switch self {
        case .messages: "Messages"
        case .mentions: "Mentions"
        case .links: "Links"
        }
    }

    /// Whether VoiceOver's rotor of this kind stops at `line`.
    func includes(_ line: ChatLine) -> Bool {
        switch self {
        case .messages: line.kind.isConversation
        case .mentions: line.isHighlight && !line.isSelf
        case .links: !line.isRedacted && Self.hasLinks(line)
        }
    }

    /// Whether `line` has a web link: a quick look for "://" or "www."
    /// first, as most lines have none.
    static func hasLinks(_ line: ChatLine) -> Bool {
        guard mayContainLinks(line.text) else { return false }
        return !LinkDetector.links(in: IRCFormatting.strip(line.text)).isEmpty
    }

    /// Formatting codes can split "://" or "www.", so a line with any is
    /// looked at without them.
    private static func mayContainLinks(_ text: String) -> Bool {
        if LinkDetector.mayContainLinks(text) { return true }
        return text.utf8.contains { $0 < 0x20 } && LinkDetector.mayContainLinks(IRCFormatting.strip(text))
    }

    /// What the rotor lists for `line` (VoiceOver's rotor menu on the Mac
    /// shows it, and filters by it): "alice: hello", or for links, "alice:
    /// example.com/build". The message itself says the rest.
    func label(for line: ChatLine) -> String {
        let text = IRCFormatting.strip(line.text)
        let said: String
        if line.isRedacted {
            said = "Message deleted"
        } else if self == .links {
            said = LinkDetector.links(in: text).map { LinkMenuTitle.title(for: $0.url) }.joined(separator: ", ")
        } else {
            said = text.count > Self.maxLabelLength ? String(text.prefix(Self.maxLabelLength)) + "…" : text
        }
        guard line.kind.isConversation, let nick = line.nick, !nick.isEmpty else { return said }
        if line.kind == .action, self != .links, !line.isRedacted { return "\(nick) \(said)" }
        return "\(nick): \(said)"
    }

    static let maxLabelLength = 120

    /// Whether the rotor stops at `item`: a hidden message only for
    /// Messages, where it's named as hidden, never by what it says.
    func includes(_ item: LineItem) -> Bool {
        guard item.isHidden else { return includes(item.line) }
        return self == .messages && item.line.kind.isConversation
    }

    /// What the rotor lists for `item`: a hidden message by its sender only.
    func label(for item: LineItem) -> String {
        item.isHidden ? HiddenMessageRow.label(for: item.line) : label(for: item.line)
    }

    /// One stop: a line's id (what its element is tied to) and its label.
    struct Entry: Identifiable, Equatable, Sendable {
        var id: UUID
        var label: String
    }

    /// The rows this rotor stops at, oldest first.
    func entries(in items: DisplayItems) -> [Entry] {
        items.compactMap { item in
            guard case .line(let lineItem) = item, includes(lineItem) else { return nil }
            return Entry(id: lineItem.line.id, label: label(for: lineItem))
        }
    }

    /// Where this rotor goes from the row at `index`: the next of its rows
    /// (the previous, unless `forward`); from the end it's going away from
    /// with no `index`. `filter`: only rows whose label has it in it (the
    /// Mac's rotor menu, as it's typed). `messagesOnly`: not events (a
    /// topic's link), which the keyboard doesn't select. Nil when there's
    /// none.
    func next(from index: Int?, forward: Bool, in items: DisplayItems, filter: String? = nil, messagesOnly: Bool = false) -> Int? {
        let filter = filter.flatMap { $0.isEmpty ? nil : $0 }
        var current = index ?? (forward ? items.startIndex - 1 : items.endIndex)
        while true {
            current += forward ? 1 : -1
            guard items.indices.contains(current) else { return nil }
            guard case .line(let lineItem) = items[current], includes(lineItem),
                  !messagesOnly || lineItem.line.kind.isConversation else { continue }
            if let filter, label(for: lineItem).range(of: filter, options: [.caseInsensitive, .diacriticInsensitive]) == nil {
                continue
            }
            return current
        }
    }
}

extension MessageListController {
    /// `rotor`'s entries for the list as it is, worked out when VoiceOver
    /// asks and kept until the lines or the items change.
    func rotorEntries(_ rotor: MessageRotor) -> [MessageRotor.Entry] {
        let items = displayCache.items
        let key = RotorKey(linesRevision: buffer.linesRevision, itemCount: items.count, lastID: items.lastID, rebuilds: displayCache.rebuildCount)
        if let cached = rotorCache[rotor], cached.key == key { return cached.entries }
        let entries = rotor.entries(in: items)
        rotorCache[rotor] = (key, entries)
        rotorEntriesMade += 1
        return entries
    }
}

/// What the list's rotors were worked out for.
struct RotorKey: Equatable {
    var linesRevision: Int
    var itemCount: Int
    var lastID: DisplayItemID?
    /// The list was built again (what's hidden changed, say).
    var rebuilds = 0
}

extension EnvironmentValues {
    /// Ties each message's VoiceOver element to the list's rotors (set by
    /// the message list for its rows).
    @Entry var messageRotorNamespace: Namespace.ID?
}

extension View {
    /// Ties this line's VoiceOver element to the list's rotors, which find
    /// it by `id` even before the lazy stack has built it.
    @ViewBuilder
    func messageRotorEntry(_ id: UUID, in namespace: Namespace.ID?) -> some View {
        if let namespace {
            accessibilityRotorEntry(id: id, in: namespace)
        } else {
            self
        }
    }
}

/// The message list's Messages, Mentions and Links rotors (VoiceOver's own
/// Links rotor, here going from message to message). Their entries are
/// worked out when VoiceOver asks (`rotorEntries(_:)`). Before going to
/// one, `reveal` scrolls its row into view when it isn't.
struct MessageListRotors: ViewModifier {
    let controller: MessageListController
    let namespace: Namespace.ID
    let reveal: (UUID) -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityRotor(MessageRotor.messages.name) { entries(.messages) }
            .accessibilityRotor(MessageRotor.mentions.name) { entries(.mentions) }
            .accessibilityRotor(.links) { entries(.links) }
    }

    @AccessibilityRotorContentBuilder
    private func entries(_ rotor: MessageRotor) -> some AccessibilityRotorContent {
        ForEach(controller.rotorEntries(rotor)) { entry in
            AccessibilityRotorEntry(Text(verbatim: entry.label), id: entry.id, in: namespace) {
                reveal(entry.id)
            }
        }
    }
}
