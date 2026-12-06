// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Testing
@testable import VelaUI

/// The network editor's port field keeps digits only.
@MainActor
struct NetworkDraftPortTests {
    @Test func keepsDigits() {
        #expect(NetworkDraft.portText("6697") == "6697")
        #expect(NetworkDraft.portText("") == "")
    }

    @Test func dropsEverythingElse() {
        #expect(NetworkDraft.portText("+6697") == "6697")
        #expect(NetworkDraft.portText(" 66 97 ") == "6697")
        #expect(NetworkDraft.portText("port: 6667") == "6667")
        // Digits from other scripts aren't port numbers.
        #expect(NetworkDraft.portText("٦٦٩٧") == "")
    }

    @Test func atMostFiveDigits() {
        #expect(NetworkDraft.portText("665536") == "66553")
    }
}
