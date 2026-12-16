// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import VelaCore

@MainActor
enum DiscoverActions {
    /// Shows Discover in place of the conversation.
    static func show(app: AppModel, uiState: UIState) {
        if let selected = app.selectedBufferID { uiState.discoverReturnBufferID = selected }
        app.clearSelection()
        uiState.showsDiscover = true
        #if !os(macOS)
        uiState.compactPanel = nil
        #endif
    }

    /// Whether Discover is in the conversation's place: from when it's
    /// shown until a conversation is chosen.
    static func isShowing(app: AppModel, uiState: UIState) -> Bool {
        uiState.showsDiscover && app.selectedBufferID == nil
    }
}
