// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaIRC

// IRCv3 read markers (`draft/read-marker`), so every client on the same
// account agrees on what's read: the Mac and the iPhone through soju or
// Ergo, and other clients that support it.
//
// - Reading a channel or a conversation here (`markRead`) tells the server
//   how far, with `MARKREAD <target> timestamp=…`: on switching away, on
//   leaving the window, and every few seconds while lines arrive in the
//   one on screen (`keepReadMarkerCurrent(for:)`).
// - The server tells every client of the account when the marker moves,
//   and sends a channel's after joining it. A marker past where Vela has
//   read clears what's unread up to it, as reading it here would (Activity
//   too), without sending it back.
// - Private conversations have no join, so Vela asks for theirs once
//   connected (`MARKREAD <nick>`).
//
// The marker only ever moves forward, on the server and here.
extension NetworkSession {
    public var supportsReadMarkers: Bool { supports("draft/read-marker") }

    /// `MARKREAD <target> timestamp=<time>` or `timestamp=*` (no marker).
    func handleReadMarker(_ message: IRCMessage) {
        guard let target = message.param(0), let value = message.param(1), value.hasPrefix("timestamp=") else { return }
        let stamp = String(value.dropFirst("timestamp=".count))
        guard stamp != "*", let time = IRCTime.parse(stamp) else { return }
        let folded = fold(target)
        serverReadMarkers[folded] = max(serverReadMarkers[folded] ?? .distantPast, time)
        guard let buffer = bufferIndex[folded], time > (buffer.lastReadAt ?? .distantPast) else { return }
        // Recounts what's unread after it; the marker is already the
        // server's, so nothing goes back.
        markRead(buffer, upTo: time)
    }

    /// Tells the server `buffer` was read up to `time`, unless it already
    /// has that far or further.
    func sendReadMarker(for buffer: BufferModel, upTo time: Date) {
        guard supportsReadMarkers, isConnected, buffer.kind != .server, !isBouncerControl else { return }
        let folded = buffer.id.foldedName
        guard time > (serverReadMarkers[folded] ?? .distantPast) else { return }
        serverReadMarkers[folded] = time
        sendRaw("MARKREAD \(buffer.name) timestamp=\(IRCTime.format(time))")
    }

    /// How long lines arriving in the conversation on screen wait before
    /// they're marked read on the server: one update for a busy stretch.
    /// (Tests shorten it.)
    static var readMarkerInterval: Duration = .seconds(10)

    /// A line arrived in `buffer` while it's on screen: within
    /// `readMarkerInterval`, if it's still on screen, it's read up to the
    /// newest line, here and on the server, so another device doesn't show
    /// what you're reading here as unread. Only with read markers: without
    /// them nothing else would hear.
    func keepReadMarkerCurrent(for buffer: BufferModel) {
        guard supportsReadMarkers, pendingReadMarkers.insert(buffer.id.foldedName).inserted else { return }
        let id = buffer.id
        Task { [weak self] in
            try? await Task.sleep(for: Self.readMarkerInterval)
            guard let self else { return }
            self.pendingReadMarkers.remove(id.foldedName)
            guard self.host?.isBufferVisible(id) ?? false, let buffer = self.buffer(id: id) else { return }
            self.markRead(buffer)
        }
    }

    /// Once connected: asks for the markers of private conversations, which
    /// no JOIN brings.
    func requestReadMarkers() {
        guard supportsReadMarkers, !isBouncerControl else { return }
        for query in queries { sendRaw("MARKREAD \(query.name)") }
    }
}
