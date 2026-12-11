// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// A network's channel list shown as a sheet on iPhone and iPad.
struct ChannelListPresentation: Identifiable {
    let id = UUID()
    var networkID: UUID
}

@MainActor
enum ChannelListActions {
    /// All Channels on a network: a window on the Mac, a sheet on iPhone
    /// and iPad.
    static func open(_ networkID: UUID, uiState: UIState, openWindow: OpenWindowAction) {
        #if os(macOS)
        openWindow(id: WindowID.channelList, value: networkID)
        #else
        uiState.channelList = ChannelListPresentation(networkID: networkID)
        #endif
    }
}

extension DiscoveredChannel {
    /// People, for sorting (unknown counts last).
    nonisolated var people: Int { users ?? -1 }
}

/// Every channel on one of your networks, as it lists them (LIST): filter
/// by name or topic, sort by people or name, and join.
///
/// - **On iPhone and iPad,** a sheet whose rows are buttons: a tap joins
///   the channel (`ChannelRow`), and the sheet closes on it.
/// - **On the Mac,** a window with a table, as Finder lists files: a
///   click selects a channel and shows its topic beside the list, with
///   **Join**; a double-click or Return joins it.
struct NetworkChannelsView: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let networkID: UUID
    /// A channel to select once the list has it, by name (a Mac snapshot's
    /// `--channel-list-select`).
    var initialSelection: String? = nil

    @State private var filter = ""
    @State private var rows: [DiscoveredChannel] = []
    @State private var hiddenCount = 0
    @State private var sortOrder = [KeyPathComparator(\DiscoveredChannel.people, order: .reverse)]
    @State private var selection: DiscoveredChannel.ID?

    private var session: NetworkSession? { app.session(for: networkID) }
    private var list: NetworkChannelList? { app.discovery.lists[networkID] }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(theme[ThemeKey.titleBarBorder]).frame(height: 1)
            content
        }
        .background(theme[ThemeKey.chatBackground])
        #if os(macOS)
        .frame(minWidth: 760, idealWidth: 1000, minHeight: 460, idealHeight: 700)
        #endif
        .onAppear {
            if let session { app.discovery.loadList(for: session) }
            refresh()
        }
        .onChange(of: list?.fetchedAt) { refresh() }
        .onChange(of: filter) { refresh() }
        .onChange(of: sortOrder) { refresh() }
        .onChange(of: app.settings[.discoverHiddenChannels]) { refresh() }
        .onChange(of: app.settings[.discoverShowAdultChannels]) { refresh() }
        .onChange(of: app.settings[.discoverMinimumPeople]) { refresh() }
        #if os(iOS)
        // Joining shows the channel: the sheet's done, as Find Channels is.
        .onChange(of: app.selectedBufferID) { dismiss() }
        #endif
        .channelBrowserDialogs()
    }

    private var title: String { "Channels on \(session?.displayName ?? "this network")" }

    #if os(iOS)
    /// An iPhone's width: the header in rows rather than one.
    @CompactWidth private var isCompactWidth
    /// The accessibility text sizes.
    @LargeText private var isLargeText
    #endif

    @ViewBuilder
    private var header: some View {
        #if os(macOS)
        wideHeader
        #else
        Group {
            if isCompactWidth || isLargeText {
                stackedHeader
            } else {
                wideHeader
            }
        }
        .background(theme[ThemeKey.titleBarBackground])
        #endif
    }

    /// The title, the filter, the count and the buttons in a row: the
    /// Mac's window, and an iPad with room.
    private var wideHeader: some View {
        HStack(spacing: 12) {
            titleText
                #if os(iOS)
                .lineLimit(1)
                .layoutPriority(1)
                #endif
            ChannelSearchField(text: $filter, placeholder: "Filter by name or topic")
                .frame(maxWidth: 300)
            Spacer(minLength: 8)
            statusText
                .lineLimit(1)
            refreshButton
            #if !os(macOS)
            doneButton
            #endif
        }
        .padding(.horizontal, 16)
        #if os(iOS)
        .padding(.top, Self.sheetTopInset)
        .padding(.bottom, 10)
        #else
        .padding(.vertical, 10)
        #endif
        #if os(macOS)
        .padding(.leading, 70)
        .background(theme[ThemeKey.titleBarBackground])
        .background(ThemedWindowConfigurator(theme: theme, backgroundKey: ThemeKey.titleBarBackground, title: title, tallTitleBar: true))
        #endif
    }

    #if os(iOS)
    /// On an iPhone, or at the accessibility text sizes: the title with
    /// Done, as a sheet's bar has them, then the filter with Refresh, then
    /// the count. The buttons keep their size; the title gets the rest of
    /// the row, cut short at the end if a network's name is that long
    /// (VoiceOver reads it whole). At the largest sizes the buttons take a
    /// row of their own above the title, which wraps by whole words.
    private var stackedHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isLargeText {
                HStack(spacing: 10) {
                    Spacer(minLength: 0)
                    refreshButton
                    doneButton
                }
                titleText
                    .fixedSize(horizontal: false, vertical: true)
                ChannelSearchField(text: $filter, placeholder: "Filter by name or topic")
                    .frame(maxWidth: .infinity)
            } else {
                HStack(alignment: .center, spacing: 10) {
                    titleText
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    doneButton
                }
                HStack(spacing: 10) {
                    ChannelSearchField(text: $filter, placeholder: "Filter by name or topic")
                        .frame(maxWidth: .infinity)
                    refreshButton
                }
            }
            if !status.isEmpty {
                statusText
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, Self.sheetTopInset)
        .padding(.bottom, 10)
    }

    /// Room above the title and Done, so they sit clear of the sheet's
    /// rounded top corners rather than tucked into them.
    private static let sheetTopInset: CGFloat = 20

    private var doneButton: some View {
        Button("Done") { dismiss() }
            .buttonStyle(ThemedButtonStyle(prominent: true))
            .fixedSize()
    }
    #endif

    private var titleText: some View {
        Text(title)
            .font(.ui(size: 15, weight: .semibold))
            .foregroundStyle(theme[ThemeKey.titleBarForeground])
            .accessibilityAddTraits(.isHeader)
    }

    private var statusText: some View {
        Text(status)
            .font(.ui(size: 12))
            .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
    }

    private var refreshButton: some View {
        Button("Refresh") {
            if let session { app.discovery.loadList(for: session, force: true) }
        }
        .buttonStyle(ThemedButtonStyle())
        .disabled(list?.isLoading ?? true)
        #if os(iOS)
        .fixedSize()
        #endif
    }

    private var status: String {
        guard let list else { return "" }
        if list.isLoading { return "Getting channels… \(list.loaded.formatted())" }
        var parts = ["\(rows.count.formatted()) channels"]
        if hiddenCount > 0 { parts.append("\(hiddenCount.formatted()) hidden by the filter") }
        if let fetched = list.fetchedAt { parts.append("listed \(fetched.formatted(.relative(presentation: .named)))") }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    private var content: some View {
        if let list, list.isLoading, list.channels.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                Text("Getting \(session?.displayName ?? "the network")'s channels…\(list.loaded > 0 ? " \(list.loaded.formatted())" : "")")
                    .font(.ui(size: 13))
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                Text("Big networks take a few seconds; some make you wait a minute after you connect.")
                    .font(.ui(size: 12))
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let problem = list?.problem, list?.channels.isEmpty ?? true {
            VStack(spacing: 12) {
                Text(problem)
                    .font(.ui(size: 13))
                    .foregroundStyle(theme[ThemeKey.chatForeground])
                    .multilineTextAlignment(.center)
                Button("Try Again") {
                    if let session { app.discovery.loadList(for: session, force: true) }
                }
                .buttonStyle(ThemedButtonStyle(prominent: true))
            }
            .padding(30)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            #if os(macOS)
            HStack(spacing: 0) {
                table
                Rectangle().fill(theme[ThemeKey.titleBarBorder]).frame(width: 1)
                ChannelDetailPanel(channel: rows.first { $0.id == selection })
                    .frame(width: 300)
            }
            #else
            List(rows) { channel in
                ChannelRow(channel: channel, showsNetwork: false)
                    .listRowBackground(theme[ThemeKey.chatBackground])
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            #endif
        }
    }

    #if os(macOS)
    private var table: some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Channel", value: \.name) { channel in
                Text(channel.name)
                    .font(.ui(size: 13, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.chatForeground])
            }
            .width(min: 140, ideal: 200)
            TableColumn("People", value: \.people) { channel in
                Text(channel.users.map { $0.formatted() } ?? "")
                    .font(.ui(size: 13).monospacedDigit())
                    .foregroundStyle(theme[ThemeKey.chatForeground])
            }
            .width(min: 60, ideal: 80, max: 100)
            TableColumn("Topic", value: \.topic) { channel in
                Text(channel.topic)
                    .font(.ui(size: 12.5))
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                    .lineLimit(1)
                    .help(channel.topic)
            }
        }
        .scrollContentBackground(.hidden)
        // The theme's background, not the system's stripes.
        .alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: DiscoveredChannel.ID.self) { ids in
            if let id = ids.first, let channel = rows.first(where: { $0.id == id }) {
                ChannelMenuItems(channel: channel)
            }
        } primaryAction: { ids in
            // A double-click, or Return: joins it, as Join does.
            if let id = ids.first, let channel = rows.first(where: { $0.id == id }) {
                selection = channel.id
                join(channel)
            }
        }
        .accessibilityHint("Double-click a channel, or press Return, to join it.")
    }

    /// Joins `channel` (or opens it), as the detail pane's Join does. It's
    /// on this network, which you've added: never Quick Connect.
    private func join(_ channel: DiscoveredChannel) {
        ChannelJoining.join(channel, app: app, uiState: uiState, actions: nil)
    }
    #endif

    /// The list's channels the filter allows, matching what's typed, in
    /// the chosen order: done when something changes, not on every draw
    /// (a big network lists thousands).
    private func refresh() {
        guard let session, let list else { rows = []; return }
        let network = app.discovery.discoveryNetwork(for: session)
        let text = filter.trimmingCharacters(in: .whitespaces).lowercased()
        let all = list.channels.lazy
            .filter { text.isEmpty || $0.name.lowercased().contains(text) || $0.topic.lowercased().contains(text) }
            .map { DiscoveredChannel(name: $0.name, network: network, users: $0.users, topic: $0.topic, source: .network(session.id)) }
        let matching = Array(all)
        let allowed = app.discovery.filtered(matching)
        hiddenCount = matching.count - allowed.count
        rows = allowed.sorted(using: sortOrder)
        if let initialSelection, selection == nil,
           let row = rows.first(where: { $0.name.caseInsensitiveCompare(initialSelection) == .orderedSame }) {
            selection = row.id
        }
    }
}

/// The selected channel, beside the Mac's table.
private struct ChannelDetailPanel: View {
    @Environment(AppModel.self) private var app
    @Environment(\.channelBrowserActions) private var actions
    @Environment(\.theme) private var theme
    let channel: DiscoveredChannel?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let channel {
                HStack(spacing: 12) {
                    ChannelTile(name: channel.name, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(channel.name)
                            .font(.ui(size: 17, weight: .semibold))
                            .foregroundStyle(theme[ThemeKey.chatForeground])
                            .textSelection(.enabled)
                        Text(channelSubtitle(channel))
                            .font(.ui(size: 12))
                            .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                    }
                }
                ScrollView {
                    Text(channel.topic.isEmpty ? "No topic." : channel.topic)
                        .font(.ui(size: 13))
                        .foregroundStyle(theme[ThemeKey.chatForeground])
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 220)
                // The one Join left: a click in the table selects, and a
                // double-click (or Return) is no button to see.
                ChannelJoinButton(channel: channel)
                if let link = app.discovery.joinLink(for: channel) {
                    Button("Copy Link") { Platform.copy(link.url.absoluteString) }
                        .buttonStyle(ThemedButtonStyle())
                        .help(link.url.absoluteString)
                    #if os(iOS)
                    ShareLink("Share…", item: link.url, preview: SharePreview("\(channel.name) on \(channel.network.name)"))
                        .buttonStyle(ThemedButtonStyle())
                    #endif
                }
                Spacer()
                HStack(spacing: 16) {
                    Button("Hide This Channel") { app.discovery.hide(channel) }
                    Button("Report…") { actions?.report(channel) }
                }
                .buttonStyle(.plain)
                .font(.ui(size: 12.5))
                .foregroundStyle(theme[ThemeKey.accentText])
            } else {
                Spacer()
                Text("Select a channel to see its topic. Double-click one, or press Return, to join it.")
                    .font(.ui(size: 13))
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                Spacer()
            }
            Text("The list comes from the network itself, and Vela keeps it for this session.")
                .font(.ui(size: 11.5))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
        }
        .padding(18)
        .background(theme[ThemeKey.memberListBackground])
    }
}
