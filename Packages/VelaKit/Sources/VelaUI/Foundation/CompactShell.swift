// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

/// The panel sliding over the conversation in a compact layout.
enum CompactPanel: Equatable {
    /// Networks and channels, from the leading edge.
    case sidebar
    /// The channel's members, from the trailing edge.
    case members
}

/// What the shared views do differently in a compact layout: on iPhone, or
/// in an iPad window too narrow for the Mac's panes (`MobileRootView`).
/// There the sidebar and the member list slide over the conversation
/// instead of sitting beside it. Nil on the Mac and in iPad's regular
/// layout.
struct CompactShell {
    /// The header starts with a button that shows the sidebar.
    var showsSidebarButton: Bool
    /// The header has a members button (`navigation.panelButtons`).
    var showsMembersButton: Bool
    var toggleSidebar: @MainActor () -> Void
    /// Shows or hides the members panel. The member list's setting
    /// (`memberList.visible`) is the Mac's and the iPad's: it syncs, and a
    /// panel that covers the conversation shouldn't open by itself.
    var toggleMembers: @MainActor () -> Void
}

extension EnvironmentValues {
    @Entry var compactShell: CompactShell? = nil
}
