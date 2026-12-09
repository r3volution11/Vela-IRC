// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

// Ignoring someone (Block) and hiding messages, on one network. What
// someone you ignore says never arrives (`handleChat`, `handleTagMessage`);
// what they said before stays, left out of the list, so unignoring brings
// it back. See MessageHiding.swift.

extension SessionHost {
    public var lineHiding: LineHiding { .none }
    public func session(_ session: NetworkSession, didIgnore hiding: LineHiding) {}
}

extension NetworkSession {
    /// What's hidden in `buffer`: the network's ignore masks; in channels
    /// and private conversations, the word filter and the messages hidden by
    /// hand too (from the host, ``SessionHost/lineHiding``).
    public func lineHiding(for buffer: BufferModel) -> LineHiding {
        var hiding = buffer.kind == .server ? LineHiding.none : (host?.lineHiding ?? .none)
        hiding.ignore = ignoreMatcher
        return hiding
    }

    /// Whether `line` in `buffer` is from someone you ignore, or hidden by a
    /// word or by hand: left out of notifications, Activity, Catch Me Up,
    /// Recap and anything sent to an AI provider.
    public func excludes(_ line: ChatLine, in buffer: BufferModel) -> Bool {
        lineHiding(for: buffer).excludes(line)
    }

    /// Someone was just ignored (`previous` were the masks before): what
    /// they're typing goes, the unread lines they sent stop counting, and
    /// the host takes their mentions out of Activity.
    func ignoredSomeone(previous: IgnoreMatcher) {
        let now = LineHiding(ignore: ignoreMatcher)
        let before = LineHiding(ignore: previous)
        let elsewhere = host?.lineHiding ?? .none
        var changed = false
        for buffer in allBuffers {
            for nick in buffer.typingNicks where now.isIgnored(nick: nick, userHost: knownUserHost(of: nick)) {
                buffer.clearTyping(nick: nick)
            }
            // Lines hidden already were never counted.
            let hidden = buffer.kind == .server ? LineHiding.none : elsewhere
            if discountUnread(in: buffer, where: { now.isIgnored($0) && !before.isIgnored($0) && !hidden.isHidden($0) }) {
                changed = true
            }
        }
        if changed { host?.sessionDidChangeUnreadCounts(self) }
        host?.session(self, didIgnore: now)
    }

    /// More is hidden everywhere than before (a word added to the filter, a
    /// message hidden by hand): unread lines it hides stop counting.
    public func hidingDidGrow(from previous: LineHiding, to current: LineHiding) {
        guard !current.isEmpty else { return }
        var changed = false
        for buffer in buffers {
            let ignored = LineHiding(ignore: ignoreMatcher)
            if discountUnread(in: buffer, where: { current.isHidden($0) && !previous.isHidden($0) && !ignored.isIgnored($0) }) {
                changed = true
            }
        }
        if changed { host?.sessionDidChangeUnreadCounts(self) }
    }

    /// Takes the unread lines `hides` picks out of `buffer`'s counts, as
    /// ``markRead(_:upTo:)`` counts them: from others, after the read
    /// position (replayed ones only once there is one). True when a count
    /// changed.
    func discountUnread(in buffer: BufferModel, where hides: (ChatLine) -> Bool) -> Bool {
        guard buffer.unreadCount > 0 || buffer.highlightCount > 0 else { return false }
        let readTo = buffer.lastReadAt ?? .distantPast
        let countsHistory = buffer.lastReadAt != nil
        var unread = 0
        var highlights = 0
        // Lines are in time order: count back to the read position.
        for line in buffer.lines.reversed() {
            guard line.time > readTo else { break }
            guard !line.isHistory || countsHistory, !line.isSelf, line.kind.isConversation, hides(line) else { continue }
            unread += 1
            if line.isHighlight || (buffer.kind == .query && line.kind != .notice) { highlights += 1 }
        }
        guard unread > 0 else { return false }
        buffer.unreadCount = max(0, buffer.unreadCount - unread)
        buffer.highlightCount = max(0, buffer.highlightCount - highlights)
        persistBuffer(buffer)
        return true
    }
}
