// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

// MARK: - Search

/// What Find Channels, Discover and the welcome screen are showing: your
/// networks' channels, searched on the device as you type, and channels
/// across IRC from erkstats.info, asked for once typing pauses.
///
/// Find Channels and Discover load as they open (``start()``): opening
/// them asks. The welcome screen asks nothing until you do: a search, a
/// topic, or Show Popular Channels (``showsPopular``).
@MainActor
@Observable
final class ChannelSearchModel {
    enum Scope: Hashable {
        case all
        case network(UUID)
        /// Only networks you haven't added (erkstats.info).
        case others
    }

    var query = "" {
        didSet { if query != oldValue { search() } }
    }
    var scope: Scope = .all {
        didSet { if scope != oldValue { search(waits: false) } }
    }
    /// Discover's topic, when one is chosen and nothing is typed.
    var topic: DiscoveryTopic? {
        didSet { if topic != oldValue { search(waits: false) } }
    }
    /// Whether the busiest channels across IRC show when nothing is typed
    /// and no topic is chosen. On from the start for Find Channels and
    /// Discover; the welcome screen turns it on with Show Popular Channels.
    var showsPopular: Bool {
        didSet { if showsPopular != oldValue { search(waits: false) } }
    }

    private(set) var yours: [DiscoveredChannel] = []
    private(set) var others: [DiscoveredChannel] = []
    private(set) var isSearchingOthers = false
    private(set) var othersProblem: String?

    @ObservationIgnored let discovery: ChannelDiscovery
    @ObservationIgnored private var task: Task<Void, Never>?

    /// - Parameter waitsToBeAsked: Nothing loads until you search, choose
    ///   a topic or ask for popular channels (the welcome screen, where
    ///   opening Vela mustn't reach erkstats.info).
    init(discovery: ChannelDiscovery, waitsToBeAsked: Bool = false) {
        self.discovery = discovery
        self.showsPopular = !waitsToBeAsked
    }

    var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Whether something was asked for: a search, a topic, or popular
    /// channels. Until then the welcome screen shows no results.
    var hasRequest: Bool { !trimmedQuery.isEmpty || topic != nil || showsPopular }

    /// Asks your networks for their lists (once each) and shows what's
    /// there.
    func start() {
        discovery.loadLists()
        search(waits: false)
    }

    /// Searches your networks' lists again (a list arrived).
    func refreshYours() {
        let text = topic == nil ? trimmedQuery : ""
        switch scope {
        case .all: yours = discovery.searchLists(text)
        case .network(let id): yours = discovery.searchLists(text, in: id)
        case .others: yours = []
        }
        if topic != nil, trimmedQuery.isEmpty { yours = [] }
    }

    private func search(waits: Bool = true) {
        refreshYours()
        task?.cancel()
        if case .network = scope {
            others = []
            isSearchingOthers = false
            return
        }
        guard discovery.searchesOtherNetworks else {
            others = []
            othersProblem = nil
            return
        }
        let text = trimmedQuery
        let topic = topic
        // Nothing to search for, and popular channels weren't asked for.
        guard text.count >= 2 || topic != nil || showsPopular else {
            others = []
            othersProblem = nil
            isSearchingOthers = false
            return
        }
        task = Task { [weak self] in
            if waits { try? await Task.sleep(for: .milliseconds(350)) }
            guard let self, !Task.isCancelled else { return }
            self.isSearchingOthers = true
            do {
                let found: [DiscoveredChannel]
                if text.count >= 2 {
                    found = try await self.discovery.searchOtherNetworks(text)
                } else if let topic {
                    found = try await self.discovery.channels(about: topic)
                } else {
                    found = try await self.discovery.largestChannels()
                }
                guard !Task.isCancelled else { return }
                self.others = found
                self.othersProblem = nil
            } catch {
                guard !Task.isCancelled else { return }
                self.others = []
                self.othersProblem = error.localizedDescription
            }
            self.isSearchingOthers = false
        }
    }
}

/// A search field for channels: a magnifying glass and a field, in the
/// message box's colors. `isLarge` is Discover's and the welcome screen's.
struct ChannelSearchField: View {
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @CompactWidth private var isCompactWidth
    @Binding var text: String
    /// The field's name, to VoiceOver too, and what it shows empty.
    var placeholder: String
    /// What it shows empty where `placeholder` wouldn't fit: an iPhone's
    /// width. At the largest text sizes it says just "Search".
    var shortPlaceholder: String?
    var isLarge = false
    var takesFocus = false
    @FocusState private var focused: Bool

    /// The placeholder that fits: cut off, it would read as broken.
    private var shownPlaceholder: String {
        if dynamicTypeSize.isAccessibilitySize, shortPlaceholder != nil { return "Search" }
        return isCompactWidth ? shortPlaceholder ?? placeholder : placeholder
    }

    var body: some View {
        let height: CGFloat = isLarge ? 50 : (Platform.isMac ? 34 : 40)
        HStack(spacing: 10) {
            // Decoration, hidden from VoiceOver: it keeps a size that leaves
            // the field room at the largest text sizes.
            Image(systemName: "magnifyingglass")
                .font(.ui(size: isLarge ? 18 : 14, upTo: isLarge ? 26 : 20, weight: .medium))
                .foregroundStyle(theme[ThemeKey.inputIconForeground])
                .accessibilityHidden(true)
            TextField(placeholder, text: $text, prompt: Text(shownPlaceholder).foregroundStyle(theme[ThemeKey.inputPlaceholder]))
                .textFieldStyle(.plain)
                .font(.ui(size: isLarge ? 17 : 14))
                .foregroundStyle(theme[ThemeKey.inputForeground])
                .focused($focused)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                #endif
                .accessibilityLabel(placeholder)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(theme[ThemeKey.inputIconForeground])
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear the search")
            }
        }
        .padding(.horizontal, isLarge ? 20 : 12)
        #if os(iOS)
        // Taller with its text at larger text sizes (`Font.ui`).
        .padding(.vertical, 8)
        .frame(minHeight: height)
        #else
        .frame(height: height)
        #endif
        .background(theme[ThemeKey.inputBackground], in: RoundedRectangle(cornerRadius: isLarge ? height / 2 : 9))
        .overlay {
            RoundedRectangle(cornerRadius: isLarge ? height / 2 : 9)
                .strokeBorder(focused ? theme[ThemeKey.inputFocusBorder] : theme[ThemeKey.inputBorder], lineWidth: focused ? 2 : 1)
        }
        .shadow(color: .black.opacity(isLarge ? 0.18 : 0), radius: 14, y: 6)
        .onAppear { if takesFocus { focused = true } }
    }
}

// MARK: - A channel

/// A channel's colored tile: its initials on its own color from the
/// theme's nick palette, the same on every device.
struct ChannelTile: View {
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    let name: String
    var size: CGFloat = 36

    var body: some View {
        let color = theme.nickColor(for: name).color
        Text(RailLabel.initials(for: name))
            .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(colorScheme == .dark ? 0.2 : 0.14), in: RoundedRectangle(cornerRadius: size * 0.26))
            .overlay(RoundedRectangle(cornerRadius: size * 0.26).strokeBorder(color.opacity(0.35), lineWidth: 1))
            .accessibilityHidden(true)
    }
}

/// "Libera.Chat · 1,317 people".
func channelSubtitle(_ channel: DiscoveredChannel, showsNetwork: Bool = true) -> String {
    var parts: [String] = []
    if showsNetwork { parts.append(channel.network.name) }
    if let users = channel.users { parts.append(users == 1 ? "1 person" : "\(users.formatted()) people") }
    return parts.joined(separator: " · ")
}

/// Join, Joined, or Add <network> and Join.
struct ChannelJoinButton: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.channelBrowserActions) private var actions
    @Environment(\.theme) private var theme
    let channel: DiscoveredChannel
    var compact = false

    var body: some View {
        if app.discovery.isJoined(channel) {
            Label("Joined", systemImage: "checkmark")
                .font(.ui(size: 12.5))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .labelStyle(.titleAndIcon)
        } else {
            let isNew = app.discovery.session(for: channel.network) == nil
            // A new network opens Quick Connect first, hence the "…".
            Button(isNew ? (compact ? "Join…" : "Add \(channel.network.name) and Join…") : "Join") {
                ChannelJoining.join(channel, app: app, uiState: uiState, actions: actions)
            }
            .buttonStyle(ThemedButtonStyle(prominent: !isNew))
            .help(isNew ? "Adds \(channel.network.name) (\(channel.network.host)) to your networks and joins \(channel.name)" : "Joins \(channel.name) on \(channel.network.name)")
            .accessibilityLabel(isNew ? "Add \(channel.network.name) and join \(channel.name)" : "Join \(channel.name)")
        }
    }
}

/// One channel in a list: its tile, name, network and people, topic, and
/// Join.
struct ChannelRow: View {
    @Environment(\.theme) private var theme
    let channel: DiscoveredChannel
    var showsNetwork = true
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            ChannelTile(name: channel.name, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                // The network and people beside the name where there's
                // room, under it on an iPhone.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        name
                        subtitle
                    }
                    .fixedSize()
                    VStack(alignment: .leading, spacing: 1) {
                        name
                        subtitle
                    }
                }
                if !channel.topic.isEmpty {
                    Text(channel.topic)
                        .font(.ui(size: 12.5))
                        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                        .lineLimit(Platform.isMac ? 1 : 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ChannelJoinButton(channel: channel, compact: !Platform.isMac)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(hovering ? theme[ThemeKey.sidebarHoverBackground] : .clear, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .contextMenu { ChannelMenuItems(channel: channel) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(channel.name), \(channelSubtitle(channel, showsNetwork: showsNetwork)). \(channel.topic)")
    }

    private var name: some View {
        Text(channel.name)
            .font(.ui(size: 14, weight: .semibold))
            .foregroundStyle(theme[ThemeKey.chatForeground])
            .lineLimit(1, largeText: 2)
    }

    private var subtitle: some View {
        Text(channelSubtitle(channel, showsNetwork: showsNetwork))
            .font(.ui(size: 12))
            .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
            .lineLimit(1, largeText: 3)
    }
}

/// A channel as a card, for Discover's grids.
struct ChannelCard: View {
    @Environment(\.theme) private var theme
    let channel: DiscoveredChannel
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ChannelTile(name: channel.name, size: 38)
                VStack(alignment: .leading, spacing: 1) {
                    Text(channel.name)
                        .font(.ui(size: 14.5, weight: .semibold))
                        .foregroundStyle(theme[ThemeKey.chatForeground])
                        .lineLimit(1, largeText: 2)
                    Text(channelSubtitle(channel))
                        .font(.ui(size: 11.5))
                        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                        .lineLimit(1, largeText: 3)
                }
            }
            Text(channel.topic.isEmpty ? "No topic" : channel.topic)
                .font(.ui(size: 12.5))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground].opacity(channel.topic.isEmpty ? 0.7 : 1))
                .lineLimit(2, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            ChannelJoinButton(channel: channel, compact: true)
        }
        .padding(14)
        .background(theme[ThemeKey.popoverBackground], in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(hovering ? theme[ThemeKey.accent].opacity(0.6) : theme[ThemeKey.popoverBorder], lineWidth: 1)
        }
        .onHover { hovering = $0 }
        .contextMenu { ChannelMenuItems(channel: channel) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(channel.name), \(channelSubtitle(channel))")
    }
}

/// Join, Copy Link (and Share… on iPhone and iPad), Hide and Report…,
/// for a channel's menu.
struct ChannelMenuItems: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.channelBrowserActions) private var actions
    @Environment(\.openURL) private var openURL
    let channel: DiscoveredChannel

    var body: some View {
        if !app.discovery.isJoined(channel) {
            Button(app.discovery.session(for: channel.network) == nil ? "Add \(channel.network.name) and Join…" : "Join \(channel.name)") {
                ChannelJoining.join(channel, app: app, uiState: uiState, actions: actions)
            }
            Divider()
        }
        ChannelLinkMenuItems(channel: channel)
        if channel.source == .erkstats, let page = ChannelJoining.erkstatsPage(for: channel) {
            Button("Show on erkstats.info") { openURL(page) }
        }
        Divider()
        Button("Hide This Channel") { app.discovery.hide(channel) }
        Button("Report…") { actions?.report(channel) }
    }
}

// MARK: - Joining and reporting

@MainActor
enum ChannelJoining {
    /// Joins `channel` on a network you've added, and opens it. On a
    /// network you haven't, Quick Connect asks how to join first (the
    /// screen's `actions`).
    static func join(_ channel: DiscoveredChannel, app: AppModel, uiState: UIState, actions: ChannelBrowserActions?) {
        if app.discovery.session(for: channel.network) == nil, let actions {
            actions.quickConnect(channel)
            return
        }
        Task {
            do {
                try await app.discovery.join(channel)
                uiState.showsDiscover = false
            } catch {
                uiState.automationNotice = AutomationNotice(message: "Couldn't join \(channel.name): \(error.localizedDescription)")
            }
        }
    }

    /// The channel's page on erkstats.info.
    static func erkstatsPage(for channel: DiscoveredChannel) -> URL? {
        guard let slug = channel.network.slug else { return nil }
        var components = URLComponents(url: ErkstatsClient.website, resolvingAgainstBaseURL: false)
        components?.path = "/channel/\(slug)/"
        components?.fragment = String(channel.name.dropFirst())
        return components?.url
    }
}

/// What a channel's buttons and menus ask of the screen they're on: the
/// report dialog and Quick Connect. Each screen (the welcome screen,
/// Discover, Find Channels, a network's channels) shows its own, so a
/// dialog never has to come from under a sheet.
struct ChannelBrowserActions {
    var report: @MainActor (DiscoveredChannel) -> Void
    /// Joining a channel on a network you haven't added.
    var quickConnect: @MainActor (DiscoveredChannel) -> Void
}

extension EnvironmentValues {
    @Entry var channelBrowserActions: ChannelBrowserActions? = nil
}

/// A channel Quick Connect is open for, with what's typed in it and where
/// it's got to (its model, which outlives the sheet's view).
struct QuickConnectRequest: Identifiable, Equatable {
    let id = UUID()
    let model: QuickConnectModel

    /// - Parameter showsLogin: Whether its login starts open (demo mode);
    ///   nil for the network's own default.
    init(channel: DiscoveredChannel, showsLogin: Bool? = nil) {
        model = QuickConnectModel(channel: channel, showsLogin: showsLogin)
    }

    /// For a link's offer: a channel, the network alone or a person.
    init(offer: QuickConnectOffer) {
        model = QuickConnectModel(offer: offer)
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
}

/// Quick Connect and the report dialog, for one screen.
///
/// On iPhone and iPad, it has to be outside what a new text size builds
/// again: that would close Quick Connect. So the welcome screen and
/// Discover use the window's (`MobileRootView`), and Find Channels has its
/// own around its sheet's content (`MainWindowSupport`). Quick Connect's
/// own content is built again (it follows the size itself) and keeps its
/// state in the request's model.
///
/// The window's own (`takesLinks`: `MobileRootView`'s, and on the Mac
/// `MainWindowView`'s) also opens Quick Connect for links
/// (``UIState/linkQuickConnect``), in place of one it has open. A sheet
/// with something typed in it keeps it waiting until it's closed
/// (``UIState/isShowingSheetWithWork``): only one sheet shows at a time.
/// And it opens the channel lists links ask for
/// (``UIState/linkChannelList``): an `ircs://` link to a network, or
/// Quick Connect for one once it's connected.
struct ChannelBrowserDialogs: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.openURL) private var openURL
    @Environment(\.openWindow) private var openWindow
    var takesLinks = false
    @State private var quickConnect: QuickConnectRequest?
    @State private var reporting: DiscoveredChannel?
    /// iPhone and iPad: the channel list to show once Quick Connect's sheet
    /// has gone.
    @State private var channelListAfterQuickConnect: UUID?

    /// Quick Connect, while nothing else the window shows is in its way.
    private var shownQuickConnect: Binding<QuickConnectRequest?> {
        Binding(
            get: { takesLinks && uiState.isShowingSheetWithWork ? nil : quickConnect },
            set: { quickConnect = $0 }
        )
    }

    func body(content: Content) -> some View {
        content
            .environment(\.channelBrowserActions, ChannelBrowserActions(
                report: { reporting = $0 },
                quickConnect: { quickConnect = QuickConnectRequest(channel: $0) }
            ))
            .sheet(item: shownQuickConnect, onDismiss: quickConnectDismissed) { request in
                // A sheet is outside the window `MobileRootView` lays out
                // again for a new text size: it follows the size itself.
                QuickConnectSheet(model: request.model)
                    .rebuildsForTextSize()
            }
            // Quick Connect gone for good (closed, or its screen went): a
            // join it had under way stops.
            .onChange(of: quickConnect) { old, new in
                if let old, old != new { old.model.stop() }
            }
            .onDisappear { quickConnect?.model.stop() }
            // Demo mode's --quick-connect: the first screen to show takes it.
            .onAppear {
                if let channel = uiState.demoQuickConnect {
                    uiState.demoQuickConnect = nil
                    quickConnect = QuickConnectRequest(channel: channel, showsLogin: uiState.demoQuickConnectShowsLogin)
                }
            }
            // A link's, for the window's (one that launched Vela is waiting
            // as the window appears).
            .onChange(of: uiState.linkQuickConnect, initial: true) { _, offer in
                guard takesLinks, let offer else { return }
                uiState.linkQuickConnect = nil
                quickConnect = QuickConnectRequest(offer: offer)
            }
            .onChange(of: uiState.linkChannelList, initial: true) { _, networkID in
                guard takesLinks, let networkID else { return }
                uiState.linkChannelList = nil
                openChannelList(networkID)
            }
            .confirmationDialog(
                "Report \(reporting?.name ?? "this channel")?",
                isPresented: Binding(get: { reporting != nil }, set: { if !$0 { reporting = nil } }),
                titleVisibility: .visible,
                presenting: reporting
            ) { channel in
                if let website = channel.network.website {
                    Button("Open \(channel.network.name)'s Website") {
                        openURL(website)
                        app.discovery.hide(channel)
                    }
                }
                Button("Hide This Channel") { app.discovery.hide(channel) }
                Button("Cancel", role: .cancel) {}
            } message: { channel in
                Text("Vela doesn't run IRC networks: \(channel.network.name)'s staff look after its channels, and its website or help channel says how to reach them. Vela hides the channel for you either way.")
            }
    }

    /// A network's channel list: a window on the Mac. On iPhone and iPad a
    /// sheet, which waits for Quick Connect's to have gone (it asked for
    /// the list as it closed): only one sheet shows at a time.
    private func openChannelList(_ networkID: UUID) {
        #if !os(macOS)
        if quickConnect != nil {
            channelListAfterQuickConnect = networkID
            return
        }
        #endif
        ChannelListActions.open(networkID, uiState: uiState, openWindow: openWindow)
    }

    /// Quick Connect has gone: the channel list it asked for, if any.
    private func quickConnectDismissed() {
        guard let networkID = channelListAfterQuickConnect else { return }
        channelListAfterQuickConnect = nil
        ChannelListActions.open(networkID, uiState: uiState, openWindow: openWindow)
    }
}

extension View {
    /// Quick Connect and Report for a screen's channels; with `takesLinks`,
    /// for channel links too (the window's own).
    func channelBrowserDialogs(takesLinks: Bool = false) -> some View {
        modifier(ChannelBrowserDialogs(takesLinks: takesLinks))
    }
}
