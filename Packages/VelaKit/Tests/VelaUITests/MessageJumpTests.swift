// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaStore
@testable import VelaUI

/// Showing a message (Activity, Spotlight, search, Recap): a line is found
/// by its id, or by its msgid when it came back from a bouncer with a new id.
@MainActor
@Suite("Jumping to a message")
struct MessageJumpTests {
    private let session = NetworkSession(config: NetworkConfig(name: "Libera", host: "irc.test", nick: "doug"), database: nil)
    private let buffer = BufferModel(id: BufferID(networkID: UUID(), foldedName: "#vela"), name: "#vela", kind: .channel)

    private func lines() -> [ChatLine] {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        return (0..<5).map { ChatLine(msgid: "m\($0)", time: start.addingTimeInterval(Double($0) * 60), kind: .message, nick: "wren", text: "line \($0)") }
    }

    @Test func aLineIsFoundByItsIdThenByItsMsgid() {
        let lines = lines()
        buffer.lines = lines
        // By id.
        #expect(MessageJump.loadedLineID(for: LineReference(id: lines[2].id, time: lines[2].time), in: buffer) == lines[2].id)
        // A replayed line has a new id: found by its msgid.
        let replayed = LineReference(id: UUID(), time: lines[3].time, msgid: "m3")
        #expect(MessageJump.loadedLineID(for: replayed, in: buffer) == lines[3].id)
        // The id wins over the msgid.
        #expect(MessageJump.loadedLineID(for: LineReference(id: lines[1].id, time: lines[1].time, msgid: "m4"), in: buffer) == lines[1].id)
        // Neither here.
        #expect(MessageJump.loadedLineID(for: LineReference(id: UUID(), time: lines[0].time, msgid: "gone"), in: buffer) == nil)
        #expect(MessageJump.loadedLineID(for: LineReference(id: UUID(), time: lines[0].time), in: buffer) == nil)
    }

    @Test func theJumpScrollsToTheLineFound() async throws {
        let lines = lines()
        buffer.lines = lines
        let uiState = UIState()
        MessageJump.jump(to: LineReference(id: UUID(), time: lines[4].time, msgid: "m4"), in: buffer, session: session, uiState: uiState)
        #expect(uiState.scrollTarget == lines[4].id)
        MessageJump.jump(to: LineReference(id: lines[0].id, time: lines[0].time), in: buffer, session: session, uiState: uiState)
        #expect(uiState.scrollTarget == lines[0].id)
        // Not here and no more history: the target stays where it was.
        MessageJump.jump(to: LineReference(id: UUID(), time: lines[0].time, msgid: "gone"), in: buffer, session: session, uiState: uiState)
        try await Task.sleep(for: .milliseconds(50))
        #expect(uiState.scrollTarget == lines[0].id)
    }
}
