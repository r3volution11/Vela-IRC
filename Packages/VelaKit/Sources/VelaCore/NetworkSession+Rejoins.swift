// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

// MARK: - Rejoining quietly

/// When Vela joins a channel again by itself, the channel stays quiet: a
/// reconnect (after a dropped connection, sleep, or the background on
/// iPhone and iPad), a bouncer joining you into its channels as you
/// connect, or launching with the channel in your list. There's no line
/// for your own join, the topic shows only when it isn't the one Vela knew
/// (``BufferModel/topic``, kept for as long as Vela runs), and the
/// connection's ups and downs are in the network's console, not in each
/// channel. A channel you join yourself (`/join`, Join Channel, a link,
/// Find Channels, Quick Connect) shows its join as before, and so does a
/// channel new to Vela, such as one a bouncer has that Vela never saw.
///
/// What a reconnect missed is fetched where it can be: by a bouncer, or a
/// server with chat history (NetworkSession+CatchUp.swift). Where it
/// can't, each channel Vela was in says how long it was away, once, as
/// it's rejoined: "Reconnected after 2 minutes; messages from then may be
/// missing". A launch isn't a reconnect, so it says nothing.
///
/// Which channels are rejoined quietly is worked out from what Vela
/// already tracks, as the connection registers (``noteQuietRejoins(_:)``):
/// the channels it joins by itself (`autoRejoin`, not detached), or that a
/// bouncer joins it into, less the ones you asked to join while
/// disconnected (`pendingJoins`).
extension NetworkSession {
    /// The connection ended. One that had registered remembers which
    /// channels it was in, and when it ended (``lostAt``). A channel still
    /// waiting to be joined again from an earlier connection keeps its
    /// earlier time: it has missed everything since. A try that never
    /// registered changes nothing. Nothing is rejoined until the next
    /// connection registers.
    ///
    /// One kept open while iOS suspended Vela, and not checked since,
    /// ended at some point after the suspension: Vela only hears so as it
    /// thaws. When the server let it go isn't known, so the time is when
    /// Vela was suspended (``suspendedAt``), the most that can be missing.
    func connectionEnded(wasRegistered: Bool) {
        if wasRegistered {
            let now = gapClock()
            let ended = keptThroughSuspension ? (suspendedAt ?? now) : now
            for channel in channels where channel.isJoined && lostAt[channel.id.foldedName] == nil {
                lostAt[channel.id.foldedName] = ended
            }
        }
        quietRejoins = []
        quietJoinTopics = []
    }

    /// As the connection registers: `names` are the channels Vela joins by
    /// itself (on a bouncer, the ones it expects the bouncer to join it
    /// into). Those already in your list are rejoined quietly, and so are
    /// channels whose detach was just sent to the bouncer, which may join
    /// Vela into them first. Channels you asked to join while disconnected
    /// show their join.
    func noteQuietRejoins(_ names: [String]) {
        var quiet = Set(names.lazy.map(fold).filter { self.bufferIndex[$0]?.kind == .channel })
        quiet.formUnion(detachRequests.keys.lazy.filter { self.bufferIndex[$0]?.kind == .channel })
        quiet.subtract(pendingJoins)
        quietRejoins = quiet
    }

    /// Your own JOIN of `buffer` arrived, live. Returns whether it's a
    /// quiet rejoin, adding the note about what may be missing where it's
    /// due. Its topic, next, shows only if it changed.
    func noteOwnJoin(_ buffer: BufferModel) -> Bool {
        let folded = buffer.id.foldedName
        let lost = lostAt.removeValue(forKey: folded)
        guard quietRejoins.remove(folded) != nil else { return false }
        quietJoinTopics.insert(folded)
        if let lost, !fetchesWhatWasMissed {
            info(Self.reconnectedNote(after: gapClock().timeIntervalSince(lost)), in: buffer)
        }
        return true
    }

    /// Whether a reconnect gets what was said meanwhile: from a bouncer
    /// (soju, or ZNC's playback) or the server's chat history.
    var fetchesWhatWasMissed: Bool {
        isBouncer || supportsChatHistory
    }

    /// "Reconnected after 2 minutes; messages from then may be missing".
    nonisolated static func reconnectedNote(after seconds: TimeInterval) -> String {
        "Reconnected after \(spokenSpan(seconds)); messages from then may be missing"
    }

    /// `seconds` in words: "less than a minute", "1 minute", "2 hours and
    /// 5 minutes", "3 days and 4 hours".
    nonisolated static func spokenSpan(_ seconds: TimeInterval) -> String {
        guard seconds >= 60 else { return "less than a minute" }
        func count(_ number: Int, _ unit: String) -> String { "\(number) \(unit)\(number == 1 ? "" : "s")" }
        func both(_ big: String, _ small: Int, _ unit: String) -> String {
            small == 0 ? big : "\(big) and \(count(small, unit))"
        }
        let minutes = Int((seconds / 60).rounded())
        if minutes < 60 { return count(minutes, "minute") }
        let hours = minutes / 60
        if hours < 24 { return both(count(hours, "hour"), minutes % 60, "minute") }
        return both(count(hours / 24, "day"), hours % 24, "hour")
    }
}
