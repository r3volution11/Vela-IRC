// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIRC
import VelaStore
import VelaTheme

/// How the row of buttons at the top of a menu looks on iPhone and iPad.
/// A prototype's switch (`-VelaMenuRow`), for the review pictures; it goes
/// once a look is picked.
enum MenuRowLook: String {
    case labeled, icons, none

    static let current = MenuRowLook(rawValue: UserDefaults.standard.string(forKey: "VelaMenuRow") ?? "") ?? .labeled
}

/// The most used items of a menu: on iPhone and iPad a row of buttons at
/// the top, near the finger; on the Mac, the first items in the list.
struct MenuTopRow<Items: View>: View {
    @ViewBuilder let items: Items

    var body: some View {
        #if os(iOS)
        switch MenuRowLook.current {
        case .labeled: ControlGroup { items }.controlGroupStyle(.menu)
        case .icons: ControlGroup { items }.controlGroupStyle(.compactMenu)
        case .none: items
        }
        #else
        items
        #endif
        Divider()
    }
}

/// Context-menu items for a buffer, shared by the sidebar, rail, tabs and
/// title bar. In every menu the order is the same: the most used, opening,
/// sharing, options, then leaving and removing.
struct BufferContextMenuItems: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    let buffer: BufferModel
    let session: NetworkSession
    /// In the title bar, for the open conversation: nothing about its place
    /// in the list.
    var isOpenConversation = false
    var part = Part.all

    /// The title bar's menu on iPhone and iPad has the top row at its top
    /// and the rest in a submenu, with the app's own items between them.
    enum Part { case all, topRow, rest }

    var body: some View {
        switch buffer.kind {
        case .server:
            if part != .topRow { ServerContextMenuItems(session: session) }
        case .channel, .query:
            if part != .rest { topRow }
            if part != .topRow { rest }
        }
    }

    private var topRow: some View {
            MenuTopRow {
                // Always there, so the buttons beside it keep their places.
                Button("Mark as Read", systemImage: "envelope.open") { session.markRead(buffer) }
                    .disabled(buffer.unreadCount == 0 && buffer.highlightCount == 0)
                Button(buffer.isMuted ? "Unmute" : "Mute", systemImage: buffer.isMuted ? "bell" : "bell.slash") {
                    session.setMuted(!buffer.isMuted, for: buffer)
                }
                CatchUpBufferMenuItems(buffer: buffer, session: session)
            }
    }

    @ViewBuilder
    private var rest: some View {
            OpenInNewTileMenuItem(buffer: buffer)
            RecapBufferMenuItems(buffer: buffer)
            if buffer.kind == .query {
                Button("Whois \(buffer.name)", systemImage: "person.crop.circle.badge.questionmark") {
                    session.submit("/whois \(buffer.name)", in: buffer)
                }
                .disabled(!session.isConnected)
            }
            if buffer.kind == .channel {
                Divider()
                ChannelLinkMenuItems(buffer: buffer, session: session)
            }
            Divider()
            Menu("Options", systemImage: "slider.horizontal.3") {
                let mediaOn = app.isMediaEnabled(for: buffer.id)
                Toggle("Inline Media", isOn: Binding(
                    get: { mediaOn },
                    set: { app.setMediaEnabled($0, for: buffer.id) }
                ))
                CommandMenuToggle(VelaCommandCatalog.blurCommand(app: app, bufferID: buffer.id))
                TranslationBufferMenuItems(buffer: buffer)
                ChatLogBufferMenuItems(buffer: buffer)
            }
            #if os(iOS)
            if !isOpenConversation {
                BufferMoveMenuItems(buffer: buffer, session: session)
            }
            #endif
            Divider()
            if buffer.kind == .channel {
                // Leave keeps it in the list, dimmed (through a bouncer, it
                // stays on the bouncer, detached); Hide takes a detached
                // channel out of the list; Remove takes it out everywhere.
                if session.isIn(buffer) {
                    Button("Leave Channel", systemImage: "rectangle.portrait.and.arrow.right") {
                        ChannelActions.leave(buffer, app: app, uiState: uiState)
                    }
                } else {
                    Button("Join Channel", systemImage: "arrow.right.circle") { ChannelActions.join(buffer, app: app) }
                        .disabled(!session.isConnected)
                    if session.canHide(buffer) {
                        Button("Hide Channel", systemImage: "eye.slash") { ChannelActions.hide(buffer, app: app) }
                    }
                }
                Button("Remove Channel…", systemImage: "trash", role: .destructive) {
                    ChannelActions.remove(buffer, app: app, uiState: uiState)
                }
            } else {
                Button("Close Conversation", systemImage: "xmark") { app.close(buffer) }
            }
    }
}

/// Copy Link, and Share… on iPhone and iPad, for a channel's link
/// (`https://velairc.app/join/?server=…&channel=…`, ``JoinLink``), in a
/// channel's menus: the sidebar's, the tabs', the title bar's, and
/// Discover's and Find Channels'. Nothing where there's no link to give
/// (``JoinLink/link(for:on:app:)``: never a bouncer's address, never
/// without TLS). The link is made as the menu opens, not for every row.
struct ChannelLinkMenuItems: View {
    @Environment(AppModel.self) private var app
    private let link: @MainActor (AppModel) -> JoinLink?
    /// "#vela on Libera.Chat", for the share sheet.
    private let title: String

    /// One of your channels.
    init(buffer: BufferModel, session: NetworkSession) {
        let name = buffer.name
        link = { app in JoinLink.link(for: name, on: session, app: app) }
        title = "\(name) on \(session.displayName)"
    }

    /// A channel Discover or Find Channels found.
    init(channel: DiscoveredChannel) {
        link = { app in app.discovery.joinLink(for: channel) }
        title = "\(channel.name) on \(channel.network.name)"
    }

    var body: some View {
        if let url = link(app)?.url {
            Button("Copy Link", systemImage: "link") { Platform.copy(url.absoluteString) }
            #if os(iOS)
            ShareLink(item: url, preview: SharePreview(title)) { Label("Share…", systemImage: "square.and.arrow.up") }
            #endif
        }
    }
}

/// Context-menu items for a network.
struct ServerContextMenuItems: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.openWindow) private var openWindow
    @Environment(\.reducesMotion) private var reduceMotion
    let session: NetworkSession

    var body: some View {
        MenuTopRow {
            if session.connectionState == .disconnected {
                Button("Connect", systemImage: "bolt") { session.connect() }
            } else {
                Button("Disconnect", systemImage: "bolt.slash") { session.disconnect() }
                Button("Reconnect", systemImage: "arrow.clockwise") { session.reconnect() }
            }
            // Short, to fit under its symbol by touch.
            Button(Platform.isMac ? "Find Channels…" : "Channels…", systemImage: "safari") { uiState.joinChannelNetwork = session.id }
                .disabled(!session.isConnected || session.isBouncerControl)
        }
        Button("All Channels on \(session.displayName)…", systemImage: "list.bullet") {
            ChannelListActions.open(session.id, uiState: uiState, openWindow: openWindow)
        }
        .disabled(!session.isConnected || session.isBouncerControl)
        RecapNetworkMenuItems(session: session)
        Divider()
        Menu("Options", systemImage: "slider.horizontal.3") {
            let mediaOn = app.isMediaEnabled(forNetwork: session.id)
            Toggle("Inline Media on This Network", isOn: Binding(
                get: { mediaOn },
                set: { app.setMediaEnabled($0, forNetwork: session.id) }
            ))
            CommandMenuToggle(VelaCommandCatalog.networkBlurCommand(app: app, networkID: session.id))
            TranslationNetworkMenuItems(session: session)
            ChatLogNetworkMenuItems(session: session)
        }
        // Channels and conversations you've dragged around, back in order.
        Button("Sort Channels A–Z", systemImage: "arrow.up.arrow.down") {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
                session.sortBuffersAlphabetically()
            }
        }
        .disabled(session.isBufferOrderAlphabetical)
        #if os(iOS)
        NetworkMoveMenuItems(session: session)
        #endif
        Divider()
        Button("Edit Network…", systemImage: "pencil") {
            uiState.networkEditor = .existing(session.config.parentNetworkID ?? session.id)
        }
        Button("Remove Network…", systemImage: "trash", role: .destructive) {
            uiState.networkPendingRemoval = session.config.parentNetworkID ?? session.id
        }
    }
}

#if os(iOS)
/// Move Up and Move Down (Left and Right with tabs), on iPhone and iPad:
/// a finger's drag scrolls the list rather than moving what it's on, so a
/// channel or conversation moves from its menu.
private struct BufferMoveMenuItems: View {
    @Environment(AppModel.self) private var app
    @Environment(\.chatStyle) private var style
    @Environment(\.reducesMotion) private var reduceMotion
    let buffer: BufferModel
    let session: NetworkSession

    var body: some View {
        let siblings = session.bufferSiblings(of: buffer)
        if siblings.count > 1, let index = siblings.firstIndex(where: { $0.id == buffer.id }) {
            let tabs = style.navigationStyle == .tabs
            Menu("Move", systemImage: "arrow.up.and.down") {
                Button(tabs ? "Move Left" : "Move Up", systemImage: tabs ? "arrow.left" : "arrow.up") { move(by: -1) }
                    .disabled(index == 0)
                Button(tabs ? "Move Right" : "Move Down", systemImage: tabs ? "arrow.right" : "arrow.down") { move(by: 1) }
                    .disabled(index == siblings.count - 1)
            }
        }
    }

    private func move(by offset: Int) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
            session.moveBuffer(buffer, by: offset)
        }
    }
}

/// Move Network Up and Down (Left and Right with tabs), as for channels.
private struct NetworkMoveMenuItems: View {
    @Environment(AppModel.self) private var app
    @Environment(\.chatStyle) private var style
    @Environment(\.reducesMotion) private var reduceMotion
    let session: NetworkSession

    var body: some View {
        let siblings = app.networkSiblings(of: session.id)
        if siblings.count > 1, let index = siblings.firstIndex(where: { $0.id == session.id }) {
            let tabs = style.navigationStyle == .tabs
            Menu("Move", systemImage: "arrow.up.and.down") {
                Button(tabs ? "Move Network Left" : "Move Network Up", systemImage: tabs ? "arrow.left" : "arrow.up") { move(by: -1) }
                    .disabled(index == 0)
                Button(tabs ? "Move Network Right" : "Move Network Down", systemImage: tabs ? "arrow.right" : "arrow.down") { move(by: 1) }
                    .disabled(index == siblings.count - 1)
            }
        }
    }

    private func move(by offset: Int) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
            app.moveNetwork(session.id, by: offset)
        }
    }
}
#endif

