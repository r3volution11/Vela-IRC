// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import UniformTypeIdentifiers
import VelaCore
import VelaIRC
import VelaStore
import VelaTheme
import VelaFoundation

/// Configured networks with live status; add, edit, remove and reorder them.
struct NetworksPane: View {
    @Environment(AppModel.self) private var app
    /// On an iPhone's width the buttons under the list wrap onto a second
    /// line rather than widen the page.
    @CompactWidth private var isCompactWidth
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reduceMotion

    @State private var selection: UUID?
    @State private var editorTarget: NetworkEditorTarget?
    @State private var pendingRemoval: UUID?
    @State private var reorder = ReorderController<UUID>(axis: .vertical, coordinateSpace: "settings.networks")
    #if os(iOS)
    /// Touch and hold a network, then drag it: the order changes in place.
    @State private var touchReorder = NetworkTouchReorder()
    /// The list's height, which keeps a dragged network inside it.
    @State private var listHeight: CGFloat = 0
    #endif

    var body: some View {
        let groups = networkGroups
        let entries = groups.flatMap { [$0.network] + $0.children }
        @Bindable var settings = app.settings
        SettingsPage(
            "Networks",
            subtitle: "The IRC networks and bouncers Vela connects to. Passwords, channel keys and certificates are kept in your Keychain.",
            pane: .networks
        ) {
            YourIdentitySection()

            SettingsSection(footer: Self.listFooter) {
                if groups.isEmpty {
                    emptyState
                } else {
                    networkList(groups)
                }
                toolbar(entries: entries)
            }

            SettingsSection("Connection") {
                SettingsToggle(
                    "Reconnect automatically",
                    detail: Platform.isMac ? "Retry after a dropped connection, and after your Mac wakes." : "Retry after a dropped connection, and when you come back to Vela.",
                    isOn: $settings[.connectionAutoReconnect]
                )
                #if os(iOS)
                SettingsToggle(
                    "Keep connections open in the background",
                    detail: "Stay in your channels while Vela is in the background, and carry on where you left off when you come back. Until a server notices you're away, people see you as there; then you leave with a ping timeout. Off, Vela quits every network after 25 seconds.",
                    isOn: $settings[.connectionKeepOpenInBackground]
                )
                #endif
            }

            SettingsSection(
                "Channels",
                footer: "A tab's × leaves and removes a channel. Through a bouncer, it leaves the channel only in Vela: the bouncer stays in it, detached, and a second × hides it. /part and /close never ask."
            ) {
                SettingsToggle(
                    "Ask before leaving a channel",
                    detail: "A channel you leave stays in the list, dimmed, so you can join it again. Through a bouncer, the bouncer stays in it and keeps its history.",
                    isOn: $settings[.channelsConfirmLeave]
                )
                SettingsToggle(
                    "Ask before removing a channel",
                    detail: "Removing takes it out of the list and off the network's auto-join list, and your bouncer forgets it. \(ChannelActions.bringsBackRemoved)",
                    isOn: $settings[.channelsConfirmRemove]
                )
                SettingsToggle(
                    "Closing a channel removes it from the bouncer",
                    detail: Platform.isMac
                        ? "Through ZNC or soju, a tab's × and middle-click remove the channel, so the bouncer leaves it too, instead of keeping it there, detached."
                        : "Through ZNC or soju, a tab's × and ⌘W remove the channel, so the bouncer leaves it too, instead of keeping it there, detached.",
                    isOn: $settings[.channelsBouncerCloseRemoves]
                )
            }

            FindingChannelsSection()

            SettingsSection(
                "Moderation",
                footer: "Used by Kick, Ban and Quiet in the user menu, and by /kick, /ban, /kickban and /quiet. Kick with Reason… lets you change the reason each time."
            ) {
                SettingsMenuRow(
                    title: "Ban mask",
                    detail: "What a ban or quiet matches. If Vela doesn't know someone's host, it asks the server first.",
                    selection: $settings[.moderationBanMask],
                    options: BanMaskStyle.allCases.map { ($0, SettingsMetadata.enumLabel($0.rawValue)) }
                )
                SettingsRow("Kick reason", detail: "Leave it empty to give no reason.", labelsControl: true) {
                    ThemedTextField("No reason", text: $settings[.moderationKickReason], typing: .prose, accessibilityName: "Kick reason")
                        .frame(width: 220)
                }
            }
        }
        .sheet(item: $editorTarget) { target in
            NetworkEditorView(target: target)
                .sheetCorners()
                .takesKeysFromBehind()
        }
        .confirmationDialog(
            "Remove “\(removalName)”?",
            isPresented: Binding(
                get: { pendingRemoval != nil },
                set: { if !$0 { pendingRemoval = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Remove Network", role: .destructive) {
                if let id = pendingRemoval {
                    app.removeNetwork(id: id)
                    if selection == id { selection = nil }
                }
                pendingRemoval = nil
            }
        } message: {
            Text("Its settings, saved passwords and message history on this \(DeviceWords.device) will be deleted, along with any networks it provides.")
        }
    }

    /// Top-level networks in the order the sidebar and tabs show them, each
    /// with its bouncer networks. Saved networks without a session (before
    /// Vela has started them) follow in their saved order; sessions without
    /// a saved config (demo mode) are included too. Bouncer networks whose
    /// bouncer is gone come last, on their own.
    private var networkGroups: [NetworkGroup] {
        var configs = app.networkStore.networks
        let saved = Set(configs.map(\.id))
        configs += app.sessions.map(\.config).filter { !saved.contains($0.id) }
        let running = app.sessions.count
        let position = Dictionary(app.sessions.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = configs.enumerated()
            .sorted { (position[$0.element.id] ?? running + $0.offset) < (position[$1.element.id] ?? running + $1.offset) }
            .map(\.element)
        let parents = ordered.filter { $0.parentNetworkID == nil }
        let parentIDs = Set(parents.map(\.id))
        let orphans = ordered.filter { config in
            guard let parent = config.parentNetworkID else { return false }
            return !parentIDs.contains(parent)
        }
        return parents.map { parent in
            NetworkGroup(network: parent, children: ordered.filter { $0.parentNetworkID == parent.id })
        } + orphans.map { NetworkGroup(network: $0) }
    }

    private var removalName: String {
        guard let id = pendingRemoval else { return "network" }
        let config = networkGroups.lazy.flatMap { [$0.network] + $0.children }.first { $0.id == id }
        return config?.name ?? "network"
    }

    // MARK: List

    /// One block per top-level network, so a bouncer drags with its
    /// networks. The card's hairlines would stay put while rows slide, so
    /// each row draws the line above it instead.
    private func networkList(_ groups: [NetworkGroup]) -> some View {
        #if os(iOS)
        let groups = touchReorder.arranged(groups, id: \.id)
        #endif
        return VStack(spacing: 0) {
            ForEach(groups) { group in
                groupView(group, isFirst: group.id == groups.first?.id)
            }
        }
        .coordinateSpace(.named(reorder.coordinateSpace))
        #if os(iOS)
        // The network being dragged, under the finger, above its gap.
        .overlay(alignment: .top) {
            if let lifted = touchReorder.lifted, let dragged = touchReorder.dragged,
               let configs = draggedConfigs(dragged, in: groups) {
                liftedNetwork(configs)
                    .offset(y: min(max(0, lifted.top), max(0, listHeight - lifted.height)))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        // The whole list is the drop target, so the finger's place is in
        // the coordinates the rows' frames are in: all of it, the gap the
        // dragged network leaves included (a hidden view takes no drops,
        // and the drag would leave the list each time it opened one).
        .contentShape(Rectangle())
        .onDrop(of: [.plainText], delegate: NetworkReorderDropDelegate(
            drag: touchReorder, frames: reorder, reduceMotion: reduceMotion
        ) { id, index in
            app.moveNetwork(id, toIndex: index)
        })
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
        #endif
    }

    private func groupView(_ group: NetworkGroup, isFirst: Bool) -> some View {
        // Orphaned bouncer networks have no place among the top level.
        let siblings = group.isOrphan ? [] : app.networkSiblings(of: group.id).map(\.id)
        let lifted = reorder.isDragging(group.id)
        #if os(iOS)
        let children = touchReorder.arranged(group.children, id: \.id)
        #else
        let children = group.children
        #endif
        return VStack(spacing: 0) {
            row(for: group.network, siblings: siblings)
                // Dragged by its own row; its bouncer networks' rows are
                // their own handles (handles can't nest).
                .reorderHandle(group.id, siblings: siblings, in: reorder, isEnabled: !group.isOrphan) { id, index in
                    app.moveNetwork(id, toIndex: index)
                }
                #if os(iOS)
                .touchReorderable(group.id, siblings: siblings, drag: touchReorder)
                #endif
            ForEach(children) { child in
                childRow(child)
            }
        }
        .overlay(alignment: .top) { RowHairline(isHidden: isFirst || lifted) }
        .modifier(DragLift(isActive: lifted))
        #if os(iOS)
        // The bouncer and its networks leave a gap where they'd drop.
        .opacity(touchReorder.isGap(group.id) ? 0 : 1)
        #endif
        // The whole block moves, so the bouncer's networks come along.
        .reorderPart(of: group.id, in: reorder, part: "block")
    }

    private func childRow(_ config: NetworkConfig) -> some View {
        let siblings = app.networkSiblings(of: config.id).map(\.id)
        let lifted = reorder.isDragging(config.id)
        return row(for: config, siblings: siblings)
            #if os(iOS)
            .touchReorderable(config.id, siblings: siblings, drag: touchReorder)
            #endif
            .overlay(alignment: .top) { RowHairline(isHidden: lifted) }
            .modifier(DragLift(isActive: lifted))
            #if os(iOS)
            .opacity(touchReorder.isGap(config.id) ? 0 : 1)
            #endif
            .reorderable(config.id, siblings: siblings, in: reorder) { id, index in
                app.moveNetwork(id, toIndex: index)
            }
    }

    /// A network's row, with Move Up and Move Down for VoiceOver and Full
    /// Keyboard Access (and in its menu on iPhone and iPad) when it has
    /// `siblings` to move among.
    private func row(for config: NetworkConfig, siblings: [UUID]) -> some View {
        let index = siblings.firstIndex(of: config.id)
        return NetworkRow(
            config: config,
            session: app.session(for: config.id),
            isSelected: selection == config.id,
            moves: index.map { NetworkRowMoves(index: $0, count: siblings.count) { move(config.id, by: $0) } },
            select: { selection = config.id },
            edit: { editorTarget = .existing(config.id) },
            remove: { pendingRemoval = config.id }
        )
        .accessibilityMoveActions(axis: .vertical, index: index ?? 0, count: index == nil ? 0 : siblings.count) {
            move(config.id, by: $0)
        }
    }

    #if os(iOS)
    /// The network `id` and, for a bouncer, its networks, as the list shows
    /// them during a drag.
    private func draggedConfigs(_ id: UUID, in groups: [NetworkGroup]) -> [NetworkConfig]? {
        if let group = groups.first(where: { $0.id == id }) {
            return [group.network] + touchReorder.arranged(group.children, id: \.id)
        }
        return groups.lazy.flatMap(\.children).first { $0.id == id }.map { [$0] }
    }

    /// A dragged network under the finger: its row (a bouncer's with its
    /// networks under it) lifted off the card, as the Mac draws one.
    private func liftedNetwork(_ configs: [NetworkConfig]) -> some View {
        VStack(spacing: 0) {
            ForEach(configs) { config in
                if config.id != configs.first?.id {
                    SettingsHairline().padding(.leading, 14)
                }
                NetworkRow(
                    config: config,
                    session: app.session(for: config.id),
                    isSelected: selection == config.id,
                    moves: nil,
                    select: {},
                    edit: {},
                    remove: {}
                )
            }
        }
        .modifier(TouchLift())
    }
    #endif

    /// Move Up/Down for VoiceOver and Full Keyboard Access.
    private func move(_ id: UUID, by offset: Int) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
            app.moveNetwork(id, by: offset)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "network")
                .font(.ui(size: 30, weight: .light))
                .foregroundStyle(theme[ThemeKey.accent])
                .accessibilityHidden(true)
            Text("No Networks Yet")
                .font(.ui(size: 14, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.settingsForeground])
            Text("Add an IRC network such as Libera.Chat, or a soju or ZNC bouncer.")
                .font(.ui(size: 12))
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }

    #if os(macOS)
    private static let listFooter = "Double-click a network to edit it, or drag it to change the order. Control-click a network for more. Networks provided by a soju bouncer appear under their bouncer, follow its connection settings and move with it."
    #else
    private static let listFooter = "Double-tap a network to edit it, or touch and hold it for more. To change the order, touch and hold a network, then drag it. Networks provided by a soju bouncer appear under their bouncer, follow its connection settings and move with it."
    #endif

    private func toolbar(entries: [NetworkConfig]) -> some View {
        let selected = entries.first { $0.id == selection }
        let session = selected.flatMap { app.session(for: $0.id) }
        let layout = isCompactWidth
            ? AnyLayout(FlowLayout(spacing: 8, lineSpacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            // Text only, like Edit… and Remove… beside it.
            Button("Add Network…") {
                editorTarget = .new
            }
            .buttonStyle(ThemedButtonStyle(prominent: true))
            // On one line each, however narrow the pane.
            .fixedSize()
            Button("Edit…") {
                if let selected { editorTarget = .existing(selected.id) }
            }
            .buttonStyle(ThemedButtonStyle())
            .fixedSize()
            .themedDisabled(selected == nil)
            Button("Remove…") {
                pendingRemoval = selected?.id
            }
            .buttonStyle(ThemedButtonStyle())
            .fixedSize()
            .themedDisabled(selected == nil || selected?.isBouncerChild == true)
            .help(selected?.isBouncerChild == true ? "Networks provided by a bouncer are managed by the bouncer." : "Remove the selected network")
            if !isCompactWidth {
                Spacer()
            }
            if let session {
                if session.connectionState == .disconnected {
                    Button("Connect") { session.connect() }
                        .buttonStyle(ThemedButtonStyle())
                        .fixedSize()
                } else {
                    Button("Disconnect") { session.disconnect() }
                        .buttonStyle(ThemedButtonStyle())
                        .fixedSize()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
    }
}

/// A top-level network and the bouncer networks listed under it.
private struct NetworkGroup: Identifiable {
    let network: NetworkConfig
    var children: [NetworkConfig] = []

    var id: UUID { network.id }
    /// A bouncer network whose bouncer is gone, listed on its own.
    var isOrphan: Bool { network.parentNetworkID != nil }
}

/// The hairline above a row. Hidden rather than removed, so rows keep
/// their identity (and a drag in progress) when it comes and goes.
private struct RowHairline: View {
    let isHidden: Bool

    var body: some View {
        SettingsHairline()
            .padding(.leading, 14)
            .opacity(isHidden ? 0 : 1)
            .allowsHitTesting(false)
    }
}

/// Lifts a dragged row (or a bouncer with its networks) off the card, so
/// it reads clearly above the rows sliding beneath it.
private struct DragLift: ViewModifier {
    @Environment(\.theme) private var theme
    let isActive: Bool

    func body(content: Content) -> some View {
        content.background {
            if isActive {
                let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
                shape
                    .fill(theme[ThemeKey.settingsControlBackground])
                    .overlay(shape.strokeBorder(theme[ThemeKey.settingsBorder]))
                    .shadow(color: shadowColor, radius: 8, y: 3)
            }
        }
    }

    private var shadowColor: Color {
        DragLift.shadowColor(theme)
    }

    static func shadowColor(_ theme: ResolvedTheme) -> Color {
        theme.kind == .dark
            ? theme[ThemeKey.settingsBackground].opacity(0.6)
            : theme[ThemeKey.settingsBorder]
    }
}

#if os(iOS)
/// A network dragged by touch, under the finger: a card of its own, with
/// the rows' rounded corners (`NetworkRow`'s background), its border on top
/// and a shadow, a little bigger, as iOS lifts what it drags.
private struct TouchLift: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        content
            .background(theme[ThemeKey.settingsControlBackground], in: shape)
            .overlay(shape.strokeBorder(theme[ThemeKey.settingsBorder]))
            .shadow(color: DragLift.shadowColor(theme), radius: 12, y: 4)
            .scaleEffect(1.02)
    }
}
#endif

/// Where a network is among those it moves with, and how to move it one
/// place: its menu's Move Network Up and Down on iPhone and iPad.
private struct NetworkRowMoves {
    let index: Int
    let count: Int
    let move: (Int) -> Void
}

/// One network: status, name, server and nick.
private struct NetworkRow: View {
    @Environment(\.theme) private var theme
    @LargeText private var isLargeText
    let config: NetworkConfig
    let session: NetworkSession?
    let isSelected: Bool
    let moves: NetworkRowMoves?
    let select: () -> Void
    let edit: () -> Void
    let remove: () -> Void

    var body: some View {
        let status = Self.status(of: session)
        HStack(spacing: 10) {
            if config.isBouncerChild {
                Image(systemName: "arrow.turn.down.right")
                    .font(.ui(size: 11, weight: .medium))
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    .padding(.leading, 6)
                    .accessibilityHidden(true)
            }
            Circle()
                .fill(theme[status.colorKey])
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(config.name.isEmpty ? config.host : config.name)
                        .font(.ui(size: 13, weight: .medium))
                        .foregroundStyle(theme[ThemeKey.settingsForeground])
                    if !config.isBouncerChild, config.bouncerKind != .none {
                        SettingsPill(text: config.bouncerKind == .soju ? "soju" : "ZNC")
                    }
                    if !config.autoConnect {
                        SettingsPill(text: "Manual")
                    }
                }
                Text(subtitle)
                    .font(.ui(size: 11.5))
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    .lineLimit(1, largeText: 3)
                    .truncationMode(.middle)
                // Under the address at the accessibility text sizes on
                // iPhone and iPad, rather than squeezing it to a few letters.
                if isLargeText { statusLabel(status) }
            }
            Spacer(minLength: 8)
            if !isLargeText { statusLabel(status) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .settingsRowHighlight(isSelected ? theme[ThemeKey.accent].opacity(0.15) : nil)
        #if os(iOS)
        // The card's own color, rounded as it is: unseen on the card, but
        // what a touch and hold lifts is a card, not the row's text on the
        // system's white or black.
        .background(theme[ThemeKey.settingsControlBackground], in: Self.liftShape)
        .contentShape(.contextMenuPreview, Self.liftShape)
        #endif
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            select()
            edit()
        }
        .onTapGesture(count: 1, perform: select)
        .contextMenu { menu }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(config.name.isEmpty ? config.host : config.name), \(status.spoken)")
        .accessibilityValue(subtitle)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { select() }
        .accessibilityAction(named: "Edit", edit)
    }

    #if os(iOS)
    private static let liftShape = RoundedRectangle(cornerRadius: 10, style: .continuous)
    #endif

    /// Touch and hold (or right-click): Edit Network… first, as the Edit…
    /// button under the list, then the sidebar's network items, in its
    /// words.
    @ViewBuilder
    private var menu: some View {
        Button("Edit Network…", action: edit)
        if let session {
            Divider()
            if session.connectionState == .disconnected {
                Button("Connect") { session.connect() }
            } else {
                Button("Disconnect") { session.disconnect() }
                Button("Reconnect") { session.reconnect() }
            }
        }
        #if os(iOS)
        if let moves, moves.count > 1 {
            Divider()
            Button("Move Network Up", systemImage: "arrow.up") { moves.move(-1) }
                .disabled(moves.index == 0)
            Button("Move Network Down", systemImage: "arrow.down") { moves.move(1) }
                .disabled(moves.index == moves.count - 1)
        }
        #endif
        if !config.isBouncerChild {
            Divider()
            Button("Remove Network…", role: .destructive, action: remove)
        }
    }

    private func statusLabel(_ status: NetworkRowStatus) -> some View {
        HStack(spacing: 4) {
            if status.isError {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.ui(size: 10.5, weight: .medium))
                    .accessibilityHidden(true)
            }
            Text(status.text)
                .font(.ui(size: 11.5, weight: .medium))
        }
        .foregroundStyle(theme[status.colorKey])
        .help(session?.lastError ?? status.text)
    }

    private var subtitle: String {
        if config.isBouncerChild {
            return "Provided by bouncer · \(config.nick)"
        }
        var parts = ["\(config.host):\(config.port)"]
        parts.append(config.useTLS ? "TLS" : "Unencrypted")
        if !config.nick.isEmpty { parts.append(config.nick) }
        return parts.joined(separator: " · ")
    }

    static func status(of session: NetworkSession?) -> NetworkRowStatus {
        NetworkRowStatus(state: session?.connectionState, lastError: session?.lastError)
    }
}

/// A network's status in Settings → Networks: the word, its color, and
/// whether the network stopped on an error. Disconnected with an error and
/// without one say the same word, so the error gets a warning symbol as
/// well as its color, and VoiceOver says the error.
nonisolated struct NetworkRowStatus: Equatable {
    var text: String
    var colorKey: String
    var isError = false
    /// The error, spoken after the status.
    var error: String?

    /// `state` nil: no session yet ("Not connected").
    init(state: IRCConnectionState?, lastError: String?) {
        switch state {
        case nil:
            (text, colorKey) = ("Not connected", ThemeKey.settingsSecondaryForeground)
        case .connected:
            (text, colorKey) = ("Connected", ThemeKey.statusSuccess)
        case .connecting, .registering:
            (text, colorKey) = ("Connecting…", ThemeKey.statusWarning)
        case .disconnected:
            text = "Disconnected"
            colorKey = lastError == nil ? ThemeKey.settingsSecondaryForeground : ThemeKey.statusError
            isError = lastError != nil
            error = lastError
        }
    }

    /// What VoiceOver says after the network's name: "Disconnected, error:
    /// Connection refused".
    var spoken: String {
        guard isError else { return text }
        guard let error, !error.isEmpty else { return "\(text), error" }
        return "\(text), error: \(error)"
    }
}

/// Settings → Networks → Your Nickname (`identity.*`): the nickname, backups
/// and, behind Advanced, the username and real name every network uses
/// unless its own settings give it others. Synced by iCloud sync with the
/// connection settings.
struct YourIdentitySection: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @State private var showsAdvanced = false

    var body: some View {
        @Bindable var settings = app.settings
        let nick = settings[.identityNick].trimmingCharacters(in: .whitespaces)
        SettingsSection(
            "Your Nickname",
            footer: "Every network uses these unless its own settings give it others. With iCloud sync, your other devices use them too."
        ) {
            SettingsRow("Nickname", detail: nick.isEmpty ? "None yet: a network you add asks for one." : nil, labelsControl: true) {
                VStack(alignment: .trailing, spacing: 4) {
                    ThemedTextField("Choose a nickname", text: $settings[.identityNick], monospaced: true, accessibilityName: "Your nickname")
                        .frame(maxWidth: Platform.isMac ? 220 : .infinity)
                    if !nick.isEmpty, let problem = Nickname.problem(nick) {
                        NickProblem(text: problem)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Backups")
                    .font(.ui(size: 13))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                    .padding(.horizontal, 14)
                    .padding(.top, 9)
                Text("Tried in order when your nickname is taken as Vela connects. When they're all taken too, Vela asks, offering your nickname with \u{201C}_\u{201D} added.")
                    .font(.ui(size: 11.5))
                    .settingsNoteForeground()
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                StringListEditor(
                    items: $settings[.identityAlternateNicks],
                    placeholder: "Add a backup nickname",
                    itemName: "backup nickname",
                    emptyMessage: "No backups yet.",
                    normalize: { text in
                        let backup = text.trimmingCharacters(in: .whitespaces)
                        return backup.isEmpty || Nickname.problem(backup) != nil ? nil : backup
                    }
                )
            }
            Button {
                showsAdvanced.toggle()
            } label: {
                HStack(spacing: 6) {
                    Text("Advanced")
                    Image(systemName: "chevron.right")
                        .font(.ui(size: 10, weight: .semibold))
                        .rotationEffect(.degrees(showsAdvanced ? 90 : 0))
                    Spacer(minLength: 0)
                }
                .font(.ui(size: 12.5, weight: .medium))
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                .padding(.horizontal, 14)
                .frame(minHeight: Platform.isMac ? 32 : 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Advanced")
            .accessibilityValue(showsAdvanced ? "Expanded" : "Collapsed")
            .accessibilityHint("Your username and real name.")
            if showsAdvanced {
                SettingsRow("Username", detail: "The ident networks see. Empty: made from your nickname.", labelsControl: true) {
                    ThemedTextField(nick.isEmpty ? "username" : IRCUsername.derived(from: nick), text: $settings[.identityUsername], monospaced: true, accessibilityName: "Username")
                        .frame(maxWidth: Platform.isMac ? 220 : .infinity)
                }
                SettingsRow("Real name", detail: "Shown in /whois. Empty: your nickname.", labelsControl: true) {
                    ThemedTextField(nick.isEmpty ? "Your Name" : nick, text: $settings[.identityRealName], accessibilityName: "Real name")
                        .frame(maxWidth: Platform.isMac ? 220 : .infinity)
                }
            }
        }
        .onAppear {
            showsAdvanced = !settings[.identityUsername].isEmpty || !settings[.identityRealName].isEmpty
        }
    }
}
