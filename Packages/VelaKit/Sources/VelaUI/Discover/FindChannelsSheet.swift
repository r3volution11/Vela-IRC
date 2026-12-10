// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaFoundation
import VelaCore
import VelaStore
import VelaTheme

/// Find Channels (⌘J, and every Join Channel… in Vela): search your
/// networks' channels and, through erkstats.info, channels across IRC;
/// or join one by name.
struct FindChannelsSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    /// The network Join by Name starts on.
    let networkID: UUID

    @State private var model: ChannelSearchModel?
    @State private var byName = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text(byName ? "Join a Channel" : "Find Channels")
                    .font(.ui(size: 18, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.popoverForeground])
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(byName ? "Search Channels" : "Join by Name…") { byName.toggle() }
                    .buttonStyle(ThemedButtonStyle())
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 12)

            if byName {
                JoinByNameForm(networkID: networkID) { dismiss() }
                    .padding(.horizontal, 20)
                Spacer(minLength: 0)
            } else if let model {
                FindChannelsResults(model: model)
            }

            footer
        }
        #if os(macOS)
        .frame(width: 700, height: 640)
        #endif
        .background(theme[ThemeKey.popoverBackground])
        .onAppear {
            if model == nil {
                let model = ChannelSearchModel(discovery: app.discovery)
                self.model = model
                model.start()
            }
            // A vela://join or irc:// link fills in the name (and an irc://
            // link's key); you still press Join.
            if uiState.joinChannelPrefill != nil { byName = true }
        }
        .onChange(of: app.discovery.listRevision) { model?.refreshYours() }
        // Joining shows the channel (or the new network): the sheet's done.
        .onChange(of: app.selectedBufferID) { dismiss() }
        // Quick Connect and Report come from whoever shows it, around it
        // (`.channelBrowserDialogs()`): on iPhone and iPad, outside what a
        // new text size builds again.
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Image(systemName: "shield")
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .accessibilityHidden(true)
            Text(filterNote)
                .font(.ui(size: 12))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Done") { dismiss() }
                .buttonStyle(ThemedButtonStyle(prominent: true))
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Rectangle().fill(theme[ThemeKey.popoverBorder]).frame(height: 1) }
    }

    private var filterNote: String {
        let minimum = app.settings[.discoverMinimumPeople]
        let adults = app.settings[.discoverShowAdultChannels] ? nil : "channels for adults"
        let small = minimum > 1 ? "ones with fewer than \(minimum) people" : nil
        let parts = [adults, small].compactMap { $0 }
        guard !parts.isEmpty else { return "Every channel shows. Change it in Settings → Networks." }
        let hidden = parts.joined(separator: " and ")
        return hidden.prefix(1).uppercased() + hidden.dropFirst() + " are hidden. Change it in Settings → Networks."
    }
}

/// The results: scope chips, your networks, other networks.
private struct FindChannelsResults: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Bindable var model: ChannelSearchModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // On iPhone and iPad the keyboard waits for a tap, so what's
            // there shows first.
            ChannelSearchField(text: $model.query, placeholder: "Search channels and topics", takesFocus: Platform.isMac)
                .padding(.horizontal, 20)
            scopes
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    yourSection
                    othersSection
                    if model.yours.isEmpty, model.others.isEmpty, !model.isSearchingOthers, !isLoadingLists, !model.trimmedQuery.isEmpty {
                        Text("No channels match “\(model.trimmedQuery)”.")
                            .font(.ui(size: 13))
                            .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                            .padding(20)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 12)
            }
        }
    }

    private var isLoadingLists: Bool {
        app.discovery.searchableSessions.contains { app.discovery.lists[$0.id]?.isLoading == true }
    }

    private var scopes: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("All", .all)
                ForEach(app.discovery.searchableSessions, id: \.id) { session in
                    chip(session.displayName, .network(session.id))
                }
                if app.discovery.searchesOtherNetworks {
                    chip("Other Networks", .others)
                }
            }
            .padding(.horizontal, 20)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Where to look")
    }

    private func chip(_ title: String, _ scope: ChannelSearchModel.Scope) -> some View {
        let selected = model.scope == scope
        return Button(title) { model.scope = scope }
            .font(.ui(size: 12.5, weight: selected ? .semibold : .regular))
            .foregroundStyle(selected ? theme[ThemeKey.buttonForeground] : theme[ThemeKey.popoverForeground])
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(selected ? theme[ThemeKey.buttonBackground] : theme[ThemeKey.buttonSecondaryBackground], in: Capsule())
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var yourSection: some View {
        if model.scope != .others {
            sectionHeader(
                model.trimmedQuery.isEmpty ? "Busiest on Your Networks" : "On Your Networks",
                detail: "names and topics, searched on this \(DeviceWords.device)"
            )
            ForEach(app.discovery.searchableSessions, id: \.id) { session in
                if let list = app.discovery.lists[session.id] {
                    if list.isLoading {
                        status("Getting \(session.displayName)'s channels…\(list.loaded > 0 ? " \(list.loaded.formatted())" : "")", spinner: true)
                    } else if let problem = list.problem, list.channels.isEmpty {
                        status(problem)
                    }
                }
            }
            if app.discovery.searchableSessions.isEmpty {
                status("None of your networks is connected.")
            }
            ForEach(model.yours.prefix(model.trimmedQuery.isEmpty ? 12 : 60)) { channel in
                ChannelRow(channel: channel)
            }
        }
    }

    @ViewBuilder
    private var othersSection: some View {
        if app.discovery.searchesOtherNetworks, model.scope == .all || model.scope == .others {
            sectionHeader(model.trimmedQuery.count >= 2 ? "Other Networks" : "Largest on IRC", detail: "through erkstats.info")
            Text("erkstats.info gets only what you type here: never your nick, your networks or your messages.")
                .font(.ui(size: 12))
                .foregroundStyle(theme[ThemeKey.popoverForeground].opacity(0.85))
                .padding(.horizontal, 12)
                .padding(.bottom, 4)
            if model.isSearchingOthers, model.others.isEmpty {
                status("Searching…", spinner: true)
            } else if let problem = model.othersProblem {
                status(problem)
            }
            ForEach(model.others) { channel in
                ChannelRow(channel: channel)
            }
        }
    }

    private func sectionHeader(_ title: String, detail: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                Text(title.uppercased())
                    .font(.ui(size: 11.5, weight: .semibold))
                    .tracking(0.5)
                Text("· \(detail)")
                    .font(.ui(size: 11.5))
            }
            .fixedSize()
            VStack(alignment: .leading, spacing: 2) {
                Text(title.uppercased())
                    .font(.ui(size: 11.5, weight: .semibold))
                    .tracking(0.5)
                Text(detail)
                    .font(.ui(size: 11.5))
            }
        }
        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .padding(.bottom, 4)
        .accessibilityAddTraits(.isHeader)
    }

    private func status(_ text: String, spinner: Bool = false) -> some View {
        HStack(spacing: 8) {
            if spinner { ProgressView().controlSize(.small) }
            Text(text)
                .font(.ui(size: 12.5))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }
}

/// A channel by its name, with an optional key, on one of your networks:
/// what Join Channel… did before Find Channels.
private struct JoinByNameForm: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    let networkID: UUID
    let done: () -> Void

    @State private var network: UUID?
    @State private var channel = "#"
    @State private var key = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if app.discovery.searchableSessions.count > 1 {
                Picker("Network", selection: Binding(get: { network ?? networkID }, set: { network = $0 })) {
                    ForEach(app.discovery.searchableSessions, id: \.id) { session in
                        Text(session.displayName).tag(session.id)
                    }
                }
                .fixedSize()
            }
            ThemedTextField("Channel", text: $channel, accessibilityName: "Channel", onSubmit: join)
            ThemedTextField("Key (optional)", text: $key, isSecure: true, accessibilityName: "Key")
            HStack {
                Spacer()
                Button("Join", action: join)
                    .buttonStyle(ThemedButtonStyle(prominent: true))
                    .keyboardShortcut(.defaultAction)
                    .disabled(channel.trimmingCharacters(in: .whitespaces).count < 2)
            }
        }
        .onAppear {
            if let prefill = uiState.joinChannelPrefill {
                channel = prefill
                uiState.joinChannelPrefill = nil
            }
            // An irc:// link's key, filled in with its channel.
            if let prefill = uiState.joinChannelKeyPrefill {
                key = prefill
                uiState.joinChannelKeyPrefill = nil
            }
        }
    }

    private func join() {
        let target = network ?? networkID
        let name = channel
        let key = key.isEmpty ? nil : key
        Task {
            if let buffer = try? await app.join(name, on: target, key: key) { app.select(buffer) }
        }
        done()
    }
}
