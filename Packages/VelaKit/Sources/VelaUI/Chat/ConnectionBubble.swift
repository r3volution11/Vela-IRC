// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIRC
import VelaTheme

/// What the connection bubble shows for the open conversation's network:
/// connecting, offline (until it's back or closed), or a moment of
/// "Connected" when it comes back.
nonisolated struct ConnectionBubbleModel: Equatable {
    enum Kind: Equatable {
        case connecting
        case offline
        case connected
    }

    private(set) var kind: Kind?
    /// The state seen last; nil before the first.
    private var last: IRCConnectionState?
    /// Offline, and closed: it stays closed until the network connects
    /// again.
    private var offlineClosed = false

    /// The network's state as it's seen; the first time, as it is when
    /// the conversation opens.
    mutating func observe(_ state: IRCConnectionState) {
        defer { last = state }
        switch state {
        case .connecting, .registering:
            offlineClosed = false
            kind = .connecting
        case .disconnected:
            kind = offlineClosed ? nil : .offline
        case .connected:
            // Only for a network seen coming back, not one that already was.
            if let last, last != .connected {
                kind = .connected
            } else {
                kind = nil
            }
        }
    }

    /// The bubble's close button.
    mutating func close() {
        if kind == .offline { offlineClosed = true }
        kind = nil
    }

    /// "Connected" has been shown long enough.
    mutating func connectedShown() {
        if kind == .connected { kind = nil }
    }
}

/// The open conversation's network connecting, offline or back, as a
/// bubble over the top of the messages: Vela's notice capsule, in the
/// popover's colors. On every device, in place of a badge beside the title,
/// which a phone's title bar has no room for. VoiceOver hears the same
/// changes from `ConnectionAnnouncements`, so the bubble says nothing
/// itself.
///
/// Offline because the network didn't accept the login, or because its
/// password isn't on this device (`NetworkSession.stoppedAtLogin`), it
/// says so, with Edit Network… to correct it in place of Reconnect: Vela
/// won't connect without logging in.
struct ConnectionBubble: View {
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(UIState.self) private var uiState
    let session: NetworkSession

    @State private var model = ConnectionBubbleModel()

    /// How long "Connected" stays.
    static let connectedDuration: Duration = .seconds(2)

    var body: some View {
        ZStack(alignment: .top) {
            if let kind = model.kind {
                bubble(kind)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: model.kind)
        .onChange(of: session.connectionState, initial: true) { _, state in
            model.observe(state)
        }
        .task(id: model.kind) {
            guard model.kind == .connected else { return }
            try? await Task.sleep(for: Self.connectedDuration)
            model.connectedShown()
        }
    }

    /// The symbol and words, then the action and the close button: in a
    /// row, or at the accessibility text sizes (where the words take more
    /// than a line) the words first, wrapping a word at a time, and the
    /// buttons under them.
    private func bubble(_ kind: ConnectionBubbleModel.Kind) -> some View {
        let stacks = typeSize.isAccessibilitySize
        let layout = stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 8))
        let shape = CapsuleOrRounded(isRounded: stacks)
        return layout {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                lead(kind)
            }
            if kind == .offline {
                HStack(spacing: 8) {
                    offlineActions
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, stacks ? 10 : 8)
        .background(shape.fill(theme[ThemeKey.popoverBackground]))
        .overlay(shape.strokeBorder(theme[ThemeKey.popoverBorder], lineWidth: 1))
        .devTag("Connection bubble", tokens: [ThemeKey.popoverBackground, ThemeKey.popoverForeground, ThemeKey.popoverBorder])
        .padding(.top, 10)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func lead(_ kind: ConnectionBubbleModel.Kind) -> some View {
        switch kind {
        case .connecting:
            ProgressView()
                .controlSize(.small)
                .tint(theme[ThemeKey.popoverForeground])
                .accessibilityHidden(true)
            message("Connecting to \(session.displayName)…")
        case .offline:
            if let refusal = session.stoppedAtLogin {
                Image(systemName: refusal.isPasswordMissing ? "key.fill" : "person.crop.circle.badge.exclamationmark")
                    .font(.ui(size: 12, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.statusError])
                    .accessibilityHidden(true)
                message(refusal.summary(network: session.displayName))
            } else {
                Image(systemName: "bolt.horizontal.circle")
                    .font(.ui(size: 12, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.statusError])
                    .accessibilityHidden(true)
                message("\(session.displayName) is offline")
            }
        case .connected:
            Image(systemName: "checkmark.circle.fill")
                .font(.ui(size: 12, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.statusSuccess])
                .accessibilityHidden(true)
            message("Connected to \(session.displayName)")
        }
    }

    /// Offline: Reconnect (or Edit Network… after a refused login), and ×.
    @ViewBuilder
    private var offlineActions: some View {
        if let refusal = session.stoppedAtLogin {
            action("Edit Network…", hint: refusal.isPasswordMissing
                ? "Opens \(session.displayName)'s settings, to enter the password"
                : "Opens \(session.displayName)'s settings, to correct the login") {
                uiState.networkEditor = .existing(session.config.parentNetworkID ?? session.id)
            }
        } else {
            action("Reconnect", hint: "Connects to \(session.displayName) again") {
                session.reconnect()
            }
        }
        if typeSize.isAccessibilitySize { Spacer(minLength: 0) }
        Button {
            model.close()
        } label: {
            Image(systemName: "xmark")
                .font(.ui(size: 10, weight: .bold))
                .foregroundStyle(theme[ThemeKey.popoverForeground])
                .frame(width: 16, height: 16)
                .touchTargetInset(14, edges: .all)
        }
        .buttonStyle(.plain)
        .touchTargetOutset(14, edges: .all)
        .help("Close")
        .accessibilityLabel("Close")
    }

    /// The bubble's one action, as a link-like button in the accent color.
    private func action(_ title: String, hint: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title)
                .font(.ui(size: 12, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.accentText])
                .fixedSize()
                .touchTargetInset(10)
        }
        .buttonStyle(.plain)
        .touchTargetOutset(10)
        .accessibilityHint(hint)
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.ui(size: 12))
            .foregroundStyle(theme[ThemeKey.popoverForeground])
            .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            .fixedSize(horizontal: false, vertical: true)
    }
}
