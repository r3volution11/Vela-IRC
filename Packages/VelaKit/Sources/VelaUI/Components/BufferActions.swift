// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIRC
import VelaStore
import VelaTheme

/// Context-menu items for a buffer, shared by the sidebar, rail and tabs.
struct BufferContextMenuItems: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    let buffer: BufferModel
    let session: NetworkSession

    var body: some View {
        switch buffer.kind {
        case .server:
            ServerContextMenuItems(session: session)
        case .channel, .query:
            if buffer.unreadCount > 0 || buffer.highlightCount > 0 {
                Button("Mark as Read") { session.markRead(buffer) }
            }
            Button(buffer.isMuted ? "Unmute" : "Mute") { session.setMuted(!buffer.isMuted, for: buffer) }
            let mediaOn = app.isMediaEnabled(for: buffer.id)
            Button(mediaOn ? "Disable Inline Media" : "Enable Inline Media") {
                app.setMediaEnabled(!mediaOn, for: buffer.id)
            }
            CommandMenuToggle(VelaCommandCatalog.blurCommand(app: app, bufferID: buffer.id))
            TranslationBufferMenuItems(buffer: buffer)
            ChatLogBufferMenuItems(buffer: buffer)
            CatchUpBufferMenuItems(buffer: buffer, session: session)
            RecapBufferMenuItems(buffer: buffer)
            #if os(iOS)
            BufferMoveMenuItems(buffer: buffer, session: session)
            #endif
            Divider()
            if buffer.kind == .channel {
                // Leave keeps it in the list, dimmed (through a bouncer, it
                // stays on the bouncer, detached); Hide takes a detached
                // channel out of the list; Remove takes it out everywhere.
                if session.isIn(buffer) {
                    Button("Leave Channel") { ChannelActions.leave(buffer, app: app, uiState: uiState) }
                } else {
                    Button("Join Channel") { ChannelActions.join(buffer, app: app) }
                        .disabled(!session.isConnected)
                    if session.canHide(buffer) {
                        Button("Hide Channel") { ChannelActions.hide(buffer, app: app) }
                    }
                }
                Button("Remove Channel…") { ChannelActions.remove(buffer, app: app, uiState: uiState) }
            } else {
                Button("Whois \(buffer.name)") { session.submit("/whois \(buffer.name)", in: buffer) }
                    .disabled(!session.isConnected)
                Button("Close Conversation") { app.close(buffer) }
            }
        }
    }
}

/// Context-menu items for a network.
struct ServerContextMenuItems: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let session: NetworkSession

    var body: some View {
        if session.connectionState == .disconnected {
            Button("Connect") { session.connect() }
        } else {
            Button("Disconnect") { session.disconnect() }
            Button("Reconnect") { session.reconnect() }
        }
        Button("Join Channel…") { uiState.joinChannelNetwork = session.id }
            .disabled(!session.isConnected || session.isBouncerControl)
        // Channels and conversations you've dragged around, back in order.
        Button("Sort Channels A–Z") {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
                session.sortBuffersAlphabetically()
            }
        }
        .disabled(session.isBufferOrderAlphabetical)
        let mediaOn = app.isMediaEnabled(forNetwork: session.id)
        Button(mediaOn ? "Disable Inline Media on This Network" : "Enable Inline Media on This Network") {
            app.setMediaEnabled(!mediaOn, forNetwork: session.id)
        }
        CommandMenuToggle(VelaCommandCatalog.networkBlurCommand(app: app, networkID: session.id))
        TranslationNetworkMenuItems(session: session)
        ChatLogNetworkMenuItems(session: session)
        RecapNetworkMenuItems(session: session)
        #if os(iOS)
        NetworkMoveMenuItems(session: session)
        #endif
        Divider()
        Button("Edit Network…") {
            uiState.networkEditor = .existing(session.config.parentNetworkID ?? session.id)
        }
        Button("Remove Network…", role: .destructive) {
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let buffer: BufferModel
    let session: NetworkSession

    var body: some View {
        let siblings = session.bufferSiblings(of: buffer)
        if siblings.count > 1, let index = siblings.firstIndex(where: { $0.id == buffer.id }) {
            let tabs = app.settings[.navigationStyle] == .tabs
            Divider()
            Button(tabs ? "Move Left" : "Move Up", systemImage: tabs ? "arrow.left" : "arrow.up") { move(by: -1) }
                .disabled(index == 0)
            Button(tabs ? "Move Right" : "Move Down", systemImage: tabs ? "arrow.right" : "arrow.down") { move(by: 1) }
                .disabled(index == siblings.count - 1)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let session: NetworkSession

    var body: some View {
        let siblings = app.networkSiblings(of: session.id)
        if siblings.count > 1, let index = siblings.firstIndex(where: { $0.id == session.id }) {
            let tabs = app.settings[.navigationStyle] == .tabs
            Divider()
            Button(tabs ? "Move Network Left" : "Move Network Up", systemImage: tabs ? "arrow.left" : "arrow.up") { move(by: -1) }
                .disabled(index == 0)
            Button(tabs ? "Move Network Right" : "Move Network Down", systemImage: tabs ? "arrow.right" : "arrow.down") { move(by: 1) }
                .disabled(index == siblings.count - 1)
        }
    }

    private func move(by offset: Int) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) {
            app.moveNetwork(session.id, by: offset)
        }
    }
}
#endif

/// Small sheet asking for a channel name (and optional key) to join.
struct JoinChannelSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let networkID: UUID

    @State private var channel = "#"
    @State private var key = ""

    var body: some View {
        let session = app.session(for: networkID)
        VStack(alignment: .leading, spacing: 14) {
            Text("Join a Channel on \(session?.displayName ?? "network")")
                .font(.ui(size: 15, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.popoverForeground])
            TextField("Channel", text: $channel)
                .textFieldStyle(.roundedBorder)
                .onSubmit(join)
            SecureField("Key (optional)", text: $key)
                .textFieldStyle(.roundedBorder)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(ThemedButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Join", action: join)
                    .buttonStyle(ThemedButtonStyle(prominent: true))
                    .keyboardShortcut(.defaultAction)
                    .disabled(normalized.count < 2)
            }
        }
        .padding(20)
        .presentationWidth(380)
        .background(theme[ThemeKey.popoverBackground])
        // Filled in by a vela://join link: you still press Join.
        .onAppear {
            if let prefill = uiState.joinChannelPrefill {
                channel = prefill
                uiState.joinChannelPrefill = nil
            }
        }
    }

    private var normalized: String {
        let trimmed = channel.trimmingCharacters(in: .whitespaces)
        guard let session = app.session(for: networkID) else { return trimmed }
        if let first = trimmed.first, session.isupport.channelTypes.contains(first) { return trimmed }
        return "#" + trimmed
    }

    private func join() {
        guard normalized.count >= 2, let session = app.session(for: networkID) else { return }
        let command = key.isEmpty ? "/join \(normalized)" : "/join \(normalized) \(key)"
        session.submit(command, in: session.serverBuffer)
        dismiss()
    }
}
