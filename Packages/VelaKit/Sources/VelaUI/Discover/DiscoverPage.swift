// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// Discover, in place of a conversation (the compass beside the sidebar's
/// toggle, or under it on the rail): "What are you into?", a search across IRC, topics, and
/// the largest channels on IRC and your networks. Public information
/// only: erkstats.info and your networks' own lists.
struct DiscoverPage: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.compactShell) private var compactShell
    @Environment(\.chatStyle) private var style
    @Environment(\.openWindow) private var openWindow
    @CompactWidth private var isCompactWidth

    @State private var model: ChannelSearchModel?
    /// With tabs on top, the tabs, between the header and Discover: they
    /// stay, as the sidebar does beside Discover, and a tap on one leaves.
    var belowHeader: AnyView? = nil

    var body: some View {
        VStack(spacing: 0) {
            header
            if let belowHeader { belowHeader }
            if let model {
                DiscoverContent(model: model, isCompact: isCompactWidth) { session in
                    ChannelListActions.open(session.id, uiState: uiState, openWindow: openWindow)
                }
            } else {
                Spacer()
            }
        }
        .onAppear {
            if model == nil {
                // Opening Discover asks for it: it loads at once.
                let model = ChannelSearchModel(discovery: app.discovery)
                if let topic = uiState.takeDemoTopic() { model.topic = topic }
                self.model = model
                model.start()
            }
        }
        .onChange(of: app.discovery.listRevision) { model?.refreshYours() }
        // On iPhone and iPad the window has them (`MobileRootView`),
        // outside what a new text size builds again, which would close
        // Quick Connect.
        #if os(macOS)
        .channelBrowserDialogs()
        #endif
    }

    private var header: some View {
        HStack(spacing: 8) {
            if let compactShell, compactShell.showsSidebarButton {
                IconButton(systemImage: "sidebar.leading", help: "Networks and Channels", accessibilityLabel: "Show Networks and Channels") {
                    compactShell.toggleSidebar()
                }
            }
            // In Focus, with no tabs or sidebar to go back by.
            if style.navigationStyle == .focus {
                DiscoverBackButton()
            }
            Label("Discover", systemImage: "safari")
                .font(.ui(size: 14, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.titleBarForeground])
                // At the largest text sizes, smaller rather than broken
                // mid-word between the header's buttons.
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            HStack(spacing: 2) {
                if !app.sessions.isEmpty { ActivityButton() }
                // Without a sidebar (tabs, Focus), Settings' gear.
                if HeaderSettingsButton.isShown(for: style) { HeaderSettingsButton() }
            }
        }
        .padding(.horizontal, 12)
        // In an iPad window, beside iPadOS's window controls.
        .leavesRoomForWindowControls()
        // Taller with the title at larger text sizes on iPhone and iPad.
        .padding(.vertical, 6)
        .frame(minHeight: 52)
        .windowTitleBarArea()
    }
}

private struct DiscoverContent: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(\.openURL) private var openURL
    @Bindable var model: ChannelSearchModel
    let isCompact: Bool
    let showAllChannels: (NetworkSession) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                hero
                topics
                results
            }
            .padding(.horizontal, isCompact ? 16 : 32)
            .padding(.vertical, isCompact ? 16 : 30)
            .frame(maxWidth: 1080)
            .frame(maxWidth: .infinity)
        }
    }

    private var hero: some View {
        VStack(spacing: 14) {
            Text("What are you into?")
                .font(.ui(size: isCompact ? 26 : 30, weight: .bold))
                .foregroundStyle(theme[ThemeKey.chatForeground])
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            DiscoverSearchBox(model: model)
        }
        .padding(.top, isCompact ? 4 : 12)
    }

    private var topics: some View {
        DiscoverTopicChips(model: model)
    }

    @ViewBuilder
    private var results: some View {
        if !model.trimmedQuery.isEmpty {
            let mine = Set(model.yours.map(\.id))
            let combined = model.yours + model.others.filter { !mine.contains($0.id) }
            section("Channels About “\(model.trimmedQuery)”", detail: nil, channels: combined, loading: model.isSearchingOthers)
        } else if let topic = model.topic {
            section(topic.title, detail: "what networks say about their channels, through erkstats.info", channels: model.others, loading: model.isSearchingOthers)
        } else {
            if app.discovery.searchesOtherNetworks {
                section("Largest on IRC", detail: "right now, across the biggest networks", channels: Array(model.others.prefix(isCompact ? 6 : 12)), loading: model.isSearchingOthers)
            }
            section("Busiest on Your Networks", detail: nil, channels: Array(model.yours.prefix(isCompact ? 6 : 8)), loading: isLoadingLists)
            allChannelsLinks
        }
        if let problem = model.othersProblem {
            Text(problem)
                .font(.ui(size: 12.5))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
        }
    }

    private var isLoadingLists: Bool {
        app.discovery.searchableSessions.contains { app.discovery.lists[$0.id]?.isLoading == true }
    }

    private func section(_ title: String, detail: String?, channels: [DiscoveredChannel], loading: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(title)
                    .font(.ui(size: 16, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.chatForeground])
                    .accessibilityAddTraits(.isHeader)
                if let detail {
                    Text(detail)
                        .font(.ui(size: 12))
                        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                        .lineLimit(1, largeText: 3)
                }
                if loading { ProgressView().controlSize(.small) }
            }
            if channels.isEmpty, !loading {
                Text("Nothing here yet.")
                    .font(.ui(size: 12.5))
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
            } else {
                ChannelCardGrid(channels: channels, isCompact: isCompact)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var allChannelsLinks: some View {
        let sessions = app.discovery.searchableSessions
        if !sessions.isEmpty {
            ChipFlowLayout(spacing: 16, lineSpacing: 8, centered: false) {
                ForEach(sessions, id: \.id) { session in
                    Button("All Channels on \(session.displayName)") { showAllChannels(session) }
                        .buttonStyle(.plain)
                        .font(.ui(size: 13))
                        .foregroundStyle(theme[ThemeKey.accentText])
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Shared with the welcome screen

/// "What are you into?"'s search field, and what it searches: Discover's,
/// and the welcome screen's (Find Your People).
struct DiscoverSearchBox: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Bindable var model: ChannelSearchModel
    /// Return in the field: the welcome screen's results scroll into view.
    var onSubmit: (() -> Void)?

    /// The field's placeholder, which is also its name to VoiceOver.
    static let placeholder = "Rust, retro computing, jazz, Debian, chess…"
    /// What it shows on an iPhone's width, where the whole one won't fit.
    static let shortPlaceholder = "Rust, jazz, Debian, chess…"

    var body: some View {
        VStack(spacing: 14) {
            ChannelSearchField(text: $model.query, placeholder: Self.placeholder, shortPlaceholder: Self.shortPlaceholder, isLarge: true, onSubmit: onSubmit)
                .frame(maxWidth: 600)
                .onChange(of: model.query) { _, query in if !query.isEmpty { model.topic = nil } }
            DiscoverSearchNote()
        }
    }
}

/// What the search reaches: erkstats.info (and only what you type), and
/// your networks' own lists.
struct DiscoverSearchNote: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            if app.discovery.searchesOtherNetworks {
                Text("Channels across IRC, counted by [erkstats.info](https://erkstats.info), which gets only what you type, and your networks' own lists.")
            } else {
                Text("Searching your networks only. Settings → Networks can add channels across IRC, through erkstats.info.")
            }
        }
        .font(.ui(size: 12))
        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
        .tint(theme[ThemeKey.accentText])
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Discover's topics as chips, each a search of erkstats.info for its
/// words; choosing one again clears it.
struct DiscoverTopicChips: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Bindable var model: ChannelSearchModel

    var body: some View {
        ChipFlowLayout(spacing: 8, lineSpacing: 8) { chips }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Topics")
    }

    private var chips: some View {
        ForEach(DiscoveryTopic.all) { topic in
            let selected = model.topic == topic && model.trimmedQuery.isEmpty
            Button {
                model.query = ""
                model.topic = selected ? nil : topic
            } label: {
                Label(topic.title, systemImage: topic.symbol)
                    .font(.ui(size: 13, weight: selected ? .semibold : .regular))
                    .foregroundStyle(selected ? theme[ThemeKey.buttonForeground] : theme[ThemeKey.chatForeground])
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(selected ? theme[ThemeKey.buttonBackground] : theme[ThemeKey.popoverBackground], in: Capsule())
                    .overlay(Capsule().strokeBorder(selected ? .clear : theme[ThemeKey.popoverBorder], lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .disabled(!app.discovery.searchesOtherNetworks)
        }
    }
}

/// Channels as cards, in as many columns as fit.
struct ChannelCardGrid: View {
    let channels: [DiscoveredChannel]
    let isCompact: Bool

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: isCompact ? 280 : 220), spacing: 12)], alignment: .leading, spacing: 12) {
            ForEach(channels) { channel in
                ChannelCard(channel: channel)
            }
        }
    }
}

/// Wraps items onto lines, centered (or from the leading edge).
nonisolated struct ChipFlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8
    var centered = true

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (frames, _) = arrange(width: bounds.width, subviews: subviews)
        for (subview, frame) in zip(subviews, frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var lines: [[(Int, CGSize)]] = [[]]
        var lineWidth: CGFloat = 0
        for (index, subview) in subviews.enumerated() {
            var size = subview.sizeThatFits(.unspecified)
            // Wider than a line by itself (a long topic at the largest text
            // sizes): as wide as the line, its text wrapping, rather than
            // running off the screen.
            if width.isFinite, size.width > width {
                size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
            }
            let needed = lines[lines.count - 1].isEmpty ? size.width : lineWidth + spacing + size.width
            if needed > width, !lines[lines.count - 1].isEmpty {
                lines.append([(index, size)])
                lineWidth = size.width
            } else {
                lines[lines.count - 1].append((index, size))
                lineWidth = needed
            }
        }
        var frames = Array(repeating: CGRect.zero, count: subviews.count)
        var y: CGFloat = 0
        var widest: CGFloat = 0
        for line in lines where !line.isEmpty {
            let total = line.map(\.1.width).reduce(0, +) + spacing * CGFloat(line.count - 1)
            let height = line.map(\.1.height).max() ?? 0
            var x = centered && width.isFinite ? max(0, (width - total) / 2) : 0
            for (index, size) in line {
                frames[index] = CGRect(x: x, y: y + (height - size.height) / 2, width: size.width, height: size.height)
                x += size.width + spacing
            }
            widest = max(widest, total)
            y += height + lineSpacing
        }
        return (frames, CGSize(width: width.isFinite ? width : widest, height: max(0, y - lineSpacing)))
    }
}
