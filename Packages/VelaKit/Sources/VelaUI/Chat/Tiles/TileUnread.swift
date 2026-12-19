// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaTheme

// What's new in a tile out of sight. A tile folded away is off screen, so
// its new lines count as unread (`AppModel.setTilesFolded`): on iPhone the
// one folded to its header while the keyboard is up, and on every device
// the ones the window hides when the tiles fold to one (`TileFit`). The
// folded header says so in its topic's place ("3 new · 1 mention"), and
// the "1 of 2" control with a dot, or an "@" for a mention.
//
// As in the sidebar, mentions break through muting and plain unread lines
// don't: a muted conversation's new lines count only when they mention
// you.

/// What's new in one tile's conversation while it's out of sight.
nonisolated struct TileUnread: Equatable, Sendable {
    /// New lines, the mentions among them.
    var unread: Int
    /// Lines that mention you (in a private conversation, every message).
    var mentions: Int

    static let none = TileUnread(unread: 0, mentions: 0)

    init(unread: Int, mentions: Int) {
        self.unread = unread
        self.mentions = mentions
    }

    /// `buffer`'s counts, a muted one's mentions only.
    @MainActor
    init(buffer: BufferModel) {
        self.init(unread: buffer.isMuted ? 0 : buffer.unreadCount, mentions: buffer.highlightCount)
    }

    var isEmpty: Bool { unread == 0 && mentions == 0 }

    /// In a folded header, in the topic's place: "3 new · 1 mention", "1
    /// new", or (muted) "1 mention"; nil with nothing new, for the topic.
    var summary: String? {
        var parts: [String] = []
        if unread > 0 { parts.append("\(unread) new") }
        if mentions > 0 { parts.append(StatusAnnouncement.count(mentions, "mention", "mentions")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// For VoiceOver: "1 mention, 3 unread", "1 unread"; empty with
    /// nothing new.
    var spoken: String {
        var parts: [String] = []
        if mentions > 0 { parts.append(StatusAnnouncement.count(mentions, "mention", "mentions")) }
        if unread > 0 { parts.append("\(unread) unread") }
        return parts.joined(separator: ", ")
    }
}

/// The tiles the window hides while it shows one (`TileContext.isFolded`),
/// and what's new in them: what the "1 of 2" control shows and says.
nonisolated struct HiddenTilesUnread: Equatable, Sendable {
    struct Tile: Equatable, Sendable {
        /// "#swift", as the tiles' menu names it (`TileNames`).
        var name: String
        var unread: TileUnread
    }

    /// Each hidden tile with something new, in reading order.
    var tiles: [Tile]

    init(tiles: [Tile]) {
        self.tiles = tiles.filter { !$0.unread.isEmpty }
    }

    /// The tiles of `app`'s group other than the active one.
    @MainActor
    init(app: AppModel) {
        var tiles: [Tile] = []
        if let group = app.tileGroup {
            for tile in group.layout.tiles where tile.id != group.layout.activeTileID {
                guard let id = tile.bufferID, let session = app.session(for: id.networkID), let buffer = session.buffer(id: id) else { continue }
                tiles.append(Tile(name: BufferTitle.title(for: buffer, in: session), unread: TileUnread(buffer: buffer)))
            }
        }
        self.init(tiles: tiles)
    }

    /// The control's sign: a dot for new lines, an "@" for a mention.
    enum Sign: Equatable, Sendable {
        case none, unread, mention
    }

    var sign: Sign {
        if tiles.contains(where: { $0.unread.mentions > 0 }) { return .mention }
        return tiles.isEmpty ? .none : .unread
    }

    /// For VoiceOver: "#swift: 1 mention, 3 unread; #rust: 2 unread";
    /// empty with nothing new.
    var spoken: String {
        tiles.map { "\($0.name): \($0.unread.spoken)" }.joined(separator: "; ")
    }
}

/// Inside the "1 of 2" control, after its words: a dot while a hidden tile
/// has new lines, or a bold "@" in the mention color while one mentions
/// you, so the two differ by shape, not only by color. Drawn only: the
/// control says it in words (`FoldedTilesButton`).
struct HiddenTilesSignView: View {
    @Environment(\.theme) private var theme
    let sign: HiddenTilesUnread.Sign

    var body: some View {
        switch sign {
        case .mention:
            // The control's text size, capped as it is.
            MentionMark(key: ThemeKey.sidebarHighlightBadgeBackground, size: min(Platform.uiSize(11), 20))
        case .unread:
            Circle()
                .fill(theme[ThemeKey.sidebarUnreadForeground])
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
        case .none:
            EmptyView()
        }
    }
}
