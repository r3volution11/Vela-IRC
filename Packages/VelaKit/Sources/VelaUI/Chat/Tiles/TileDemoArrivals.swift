// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if DEBUG
import Foundation
import VelaCore

/// `--demo-arrivals <seconds apart>`, in demo mode in Debug builds (Vela
/// Dev, the UI tests): once per launch, three lines from others arrive in
/// a tile out of sight, so its unread sign shows (`TileUnread`). The tile
/// is the one folded to its header while an iPhone's keyboard is up, or
/// the first the window hides while the tiles are folded to one. A plain
/// line, one that mentions you, and another plain one, `seconds` apart,
/// after a moment's pause; `0` brings them together. For screenshots and
/// the iPhone's tile tests.
@MainActor
enum TileDemoArrivals {
    /// The seconds between lines, from the launch arguments; nil without
    /// `--demo-arrivals`.
    static let gap: Double? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "--demo-arrivals"), arguments.indices.contains(index + 1) else { return nil }
        return Double(arguments[index + 1])
    }()

    private static var delivered = false

    /// The lines, into tile `id`'s conversation, the first time a tile is
    /// out of sight.
    static func deliver(to id: TileID?, in app: AppModel) async {
        guard let gap, app.isDemo, !delivered, let id,
              let bufferID = app.tileGroup?.layout.tile(id)?.bufferID,
              let session = app.session(for: bufferID.networkID), let buffer = session.buffer(id: bufferID) else { return }
        let lines: [(nick: String, text: String, isHighlight: Bool)] = [
            ("ada", "pushed the fix for the tile dividers", false),
            ("wren", "\(session.nick): could you look at the folded header when you have a minute?", true),
            ("kenji", "nice, the keyboard animation is smooth now", false),
        ]
        // Once the tile has folded, and the screen says so. A tile back in
        // sight first (the task cancelled) waits for the next one.
        try? await Task.sleep(for: .seconds(max(gap, 0.6)))
        guard !Task.isCancelled else { return }
        delivered = true
        for (number, line) in lines.enumerated() {
            if number > 0, gap > 0 { try? await Task.sleep(for: .seconds(gap)) }
            guard !Task.isCancelled, app.tileGroup?.layout.tile(id)?.bufferID == bufferID else { return }
            ScrollBenchmarkContent.deliver(line.text, from: line.nick, to: buffer, in: session, isHighlight: line.isHighlight)
        }
    }
}
#endif
