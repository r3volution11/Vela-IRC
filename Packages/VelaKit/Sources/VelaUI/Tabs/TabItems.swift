// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIRC
import VelaTheme

/// Row-level state a tab needs to draw itself.
struct TabContext {
    var metrics: TabMetrics
    var palette: TabPalette
    var appearance: TabAppearance
    var selection: Namespace.ID
    var isSelected: Bool
    var isHovered: Bool
    var isFocused: Bool
    var showsSeparator: Bool
    /// Being dragged: drawn picked up, over the tabs it passes.
    var isLifted = false
}

// MARK: Channel row

/// A server-console, channel or query tab in the second row.
///
/// A channel or query tab starts with its glyph (`#`, `##` or an avatar)
/// in a fixed slot, like a browser tab's icon. Pointing at the slot turns
/// the glyph into a ×, and only the slot closes the tab: a click anywhere
/// else on it selects it. Middle-click, the context menu and VoiceOver's
/// Close action close it too.
///
/// When the strip trims the tab so its name would be cut, the glyph gives
/// way and the name starts in its place (`navigation.hidePrefixWhenCut`,
/// `TabLabelLayout`). The slot still closes the tab, its × drawn over the
/// name; a tap without a pointer there selects it instead.
struct ChannelTab: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(\.differentiatesWithoutColor) private var differentiatesWithoutColor
    @Environment(\.increasesContrast) private var increasesContrast
    /// Only in tests (`TabFitHostedTests`).
    @Environment(\.tabStripProbe) private var probe
    let buffer: BufferModel
    let session: NetworkSession
    let context: TabContext
    /// Show the network name on the server-console tab (when there's no server row).
    let showsNetworkName: Bool
    /// 1-based ⌘-number, for the tooltip.
    let shortcutNumber: Int?
    let focus: FocusState<TabKey?>.Binding
    /// Drag-to-reorder; nil for the server console, which stays first.
    let reorder: TabReorder<BufferID>?
    let onSelect: () -> Void
    let onClose: () -> Void
    let onHover: (Bool) -> Void
    /// What the × does, for VoiceOver and its tooltip ("Remove Channel",
    /// "Leave Channel", "Hide Channel"…; see `TabDescriptions.closeAction`).
    var closeTitle = "Close"
    /// In the tiles' row (`TileTabRow`): the tile this tab is. Its × is
    /// Close Tile (a console's too), and its menu starts with the tile's.
    var tileID: TileID?
    /// In the tiles' row, when they span networks: the network, after the
    /// name ("#vela · Libera.Chat").
    var networkSuffix: String?
    /// A channel whose name differs from another's only in its prefix
    /// (`#linux`, `##linux`): its glyph stays even when the name is cut.
    var keepsGlyph = false

    /// The pointer is on the close slot: the glyph gives way to its ×.
    @State private var isSlotHovered = false
    /// The glyph gave way to the name (`TabLabelLayout`), so the slot is
    /// over the name's first letters.
    @State private var isGlyphHidden = false

    private var metrics: TabMetrics { context.metrics }
    private var palette: TabPalette { context.palette }
    private var isServer: Bool { buffer.kind == .server }
    private var isClosable: Bool { !isServer || tileID != nil }
    private var unread: Int { buffer.isMuted ? 0 : buffer.unreadCount }
    /// The full name, for VoiceOver and the tooltip.
    private var title: String { BufferTitle.title(for: buffer, in: session) }
    private var isIconOnly: Bool { isServer && !showsNetworkName && tileID == nil }

    /// What the tab shows: a channel's type prefix moves into the slot.
    private var displayName: (glyph: String, title: String) {
        let suffix = networkSuffix.map { " · \($0)" } ?? ""
        guard buffer.kind == .channel else { return ("", title + suffix) }
        let split = session.splitChannelPrefix(buffer.name, maxLength: 2)
        return (split.prefix.isEmpty ? "#" : split.prefix, (split.prefix.isEmpty ? buffer.name : split.name) + suffix)
    }

    /// A parted channel, or any tab of a network that isn't connected:
    /// italic with Differentiate Without Color, as in the sidebar.
    private var isInactive: Bool {
        !session.isConnected || (buffer.kind == .channel && !buffer.isJoined)
    }

    private var isDimmed: Bool {
        if !session.isConnected { return true }
        switch buffer.kind {
        case .server: return false
        case .channel: return !buffer.isJoined || buffer.isMuted
        case .query: return buffer.isMuted
        }
    }

    private var badge: (count: Int, isHighlight: Bool)? {
        guard style.tabsShowUnreadBadges else { return nil }
        if buffer.highlightCount > 0 { return (buffer.highlightCount, true) }
        if unread > 0 { return (unread, false) }
        return nil
    }

    private var textKey: String {
        if context.isSelected { return palette.selectedText }
        if isDimmed { return palette.dimText }
        if buffer.highlightCount > 0 { return palette.highlightText }
        if unread > 0 { return palette.unreadText }
        return palette.text
    }

    private var isEmphasized: Bool { buffer.highlightCount > 0 || unread > 0 }

    var body: some View {
        #if VELA_BENCH
        let _ = BenchCounters.channelTabBodies += 1
        #endif
        let name = displayName
        let slotInsets = isClosable ? metrics.closeSlotInsets(glyphWidth: glyphWidth(name.glyph)) : nil

        Button(action: onSelect) { label(name, slotInsets: slotInsets) }
            .buttonStyle(TabButtonStyle())
            .focusEffectDisabled()
            .focused(focus, equals: .buffer(buffer.id))
            .accessibilityLabel(isServer ? "\(session.displayName) server console" : title)
            .accessibilityValue(TabDescriptions.bufferValue(buffer, in: session))
            .accessibilityHint(TabDescriptions.bufferKind(buffer))
            .accessibilityAddTraits(context.isSelected ? .isSelected : [])
            .accessibilityActions {
                if isClosable {
                    Button(closeTitle, action: onClose)
                }
            }
            .tabMoveActions(reorder)
            // The label starts drags; the close slot over it doesn't.
            .tabDragHandle(reorder)
            .overlay(alignment: .leading) {
                if let slotInsets, style.tabsShowCloseButtons {
                    closeSlot
                        .padding(.leading, slotInsets.leading)
                }
            }
            .background { chrome }
            .devTag(
                isServer ? "Console tab" : "Tab",
                tokens: [
                    textKey,
                    context.isSelected ? palette.selectedFill : context.isHovered ? palette.hoverFill : palette.background,
                    context.isSelected ? palette.indicator : nil,
                    palette.separator,
                ].compactMap { $0 },
                font: .system(size: metrics.fontSize, weight: titleWeight)
            )
            .overlay(alignment: .trailing) {
                TabSeparator(key: palette.separator, height: (metrics.height * 0.45).rounded())
                    .offset(x: (metrics.gap + 1) / 2)
                    .opacity(context.showsSeparator ? 1 : 0)
            }
            .overlay { focusRing }
            .onHover(perform: onHover)
            .animation(.easeOut(duration: 0.12), value: context.isHovered)
            .animation(.easeOut(duration: 0.12), value: context.isLifted)
            .contextMenu {
                if let tileID {
                    TileMenuItems(tile: tileID)
                    Divider()
                }
                BufferContextMenuItems(buffer: buffer, session: session)
            }
            .help(helpText)
    }

    /// `slotInsets`: room for the close slot (drawn over the label, so its
    /// clicks are its own), or nil for the server console, which has none.
    ///
    /// Never wider than its content, and given less (the row is short of
    /// room), only the title gives way: it fades out where it's cut.
    private func label(_ name: (glyph: String, title: String), slotInsets: (leading: CGFloat, trailing: CGFloat)?) -> some View {
        let padding = isIconOnly ? metrics.horizontalPadding * 0.8 : metrics.horizontalPadding
        let leading = slotInsets.map { $0.leading + metrics.closeSlot + $0.trailing } ?? padding
        let dropsGlyph = style.hidesPrefixWhenCut && !keepsGlyph
        return TabLabelLayout(
            leading: leading,
            trailing: padding,
            spacing: metrics.spacing,
            // Short names leave the extra width after the title, keeping the
            // close slot at the leading edge and the middle of the tab for selecting.
            minWidth: isIconOnly ? metrics.height * 1.25 : metrics.minWidth,
            centers: isIconOnly,
            glyph: slotInsets.map {
                // Given way, the name starts at the tab's padding.
                TabLabelLayout.GlyphSlot(inset: $0.leading, size: metrics.closeSlot, reclaim: dropsGlyph ? max(0, leading - padding) : 0)
            }
        ) {
            if slotInsets != nil {
                ConversationGlyphBox { glyph(name.glyph) }
                    .opacity(glyphOpacity)
                    .animation(.easeOut(duration: 0.1), value: isSlotHovered)
                    .animation(.easeOut(duration: 0.12), value: context.isHovered)
                    .accessibilityHidden(true)
                    .onGeometryChange(for: Bool.self) { $0.size.width < 1 } action: { hidden in
                        isGlyphHidden = hidden
                        probe?.hiddenGlyphs[name.title] = hidden
                    }
                    .tabLabelGlyph()
            }
            if isServer, tileID == nil {
                Image(systemName: "server.rack")
                    .font(.system(size: max(9, metrics.fontSize - 1), weight: .medium))
                    .foregroundStyle(theme[textKey])
                    .accessibilityHidden(true)
            }
            if !isIconOnly {
                // Reserves its semibold width, so tabs don't change size
                // when their unread state changes.
                TabTitle(
                    text: name.title,
                    fontSize: metrics.fontSize,
                    weight: titleWeight,
                    color: theme[textKey],
                    maxWidth: metrics.maxLabelWidth,
                    fadeLength: metrics.titleFade,
                    italic: TabInactiveMark.isItalic(isInactive: isInactive, differentiatesWithoutColor: differentiatesWithoutColor)
                )
                .tabLabelTitle()
            }
            if buffer.isMuted {
                Image(systemName: "bell.slash.fill")
                    .font(.system(size: max(8, metrics.fontSize - 3)))
                    .foregroundStyle(theme[palette.dimText])
                    .accessibilityHidden(true)
            }
            if let badge {
                UnreadBadge(count: badge.count, isHighlight: badge.isHighlight, fontSize: metrics.badgeFontSize)
            } else if TabMentionMark.isShown(highlights: buffer.highlightCount, showsBadges: style.tabsShowUnreadBadges, differentiatesWithoutColor: differentiatesWithoutColor) {
                MentionMark(key: context.isSelected ? palette.selectedText : palette.highlightText, size: max(8, metrics.fontSize - 2))
            }
        }
        .frame(height: metrics.height)
        .contentShape(Rectangle())
    }

    private var titleWeight: Font.Weight { isEmphasized || context.isSelected ? .semibold : .regular }

    private func glyphWidth(_ glyph: String) -> CGFloat {
        buffer.kind == .channel ? metrics.channelGlyphWidth(glyph) : metrics.iconSize + 1
    }

    /// The glyph in the slot: dimmed a little while the pointer is on the
    /// tab, and gone while it's on the slot, for the ×. With close buttons
    /// off it never changes.
    private var glyphOpacity: Double {
        guard style.tabsShowCloseButtons else { return 1 }
        if isSlotHovered { return 0 }
        return context.isHovered ? 0.55 : 1
    }

    @ViewBuilder
    private func glyph(_ glyph: String) -> some View {
        if buffer.kind == .query {
            AvatarView(nick: buffer.name, size: metrics.iconSize + 1)
                .opacity(isDimmed && !context.isSelected ? ContrastStrength.secondaryOpacity(0.55, increasesContrast: increasesContrast) : 1)
        } else if isServer {
            // A console in the tiles' row, whose × closes the tile.
            Image(systemName: "server.rack")
                .font(.system(size: max(9, metrics.fontSize - 1), weight: .medium))
                .foregroundStyle(theme[textKey])
        } else {
            Text(glyph)
                .font(.system(size: metrics.fontSize, weight: titleWeight))
                .foregroundStyle(theme[textKey])
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var closeSlot: some View {
        TabCloseSlot(
            size: metrics.closeSlot,
            isHovering: $isSlotHovered,
            foreground: context.isSelected ? palette.selectedText : palette.unreadText,
            // Over the name when the glyph gave way: the × hides the
            // letters under it. Only an unselected tab is ever trimmed.
            backing: context.isSelected ? nil : palette.liftBacking + [palette.hoverFill],
            help: closeTitle,
            select: onSelect
        ) {
            // A tap where the glyph was, with no pointer to show the ×
            // first, is on the name: it selects.
            if isGlyphHidden && !isSlotHovered { onSelect() } else { onClose() }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var chrome: some View {
        switch context.appearance {
        case .attached(let edge):
            // A selected attached tab stays joined to the conversation
            // while dragged along it, so it isn't lifted off it.
            if context.isSelected {
                AttachedSelectionChrome(edge: edge, metrics: metrics, palette: palette)
                    .matchedGeometryEffect(id: "selected-tab", in: context.selection)
            } else if context.isHovered || context.isLifted {
                FloatingTabFill(key: palette.hoverFill, radius: style.tabCornerRadius(forHeight: metrics.height - 6), liftBacking: liftBacking)
                    .padding(.vertical, 3)
                    .padding(.horizontal, 2)
            }
        case .floating:
            if context.isSelected {
                FloatingTabFill(key: palette.selectedFill, radius: metrics.radius, liftBacking: liftBacking)
                    .matchedGeometryEffect(id: "selected-tab", in: context.selection)
            } else if context.isHovered || context.isLifted {
                FloatingTabFill(key: palette.hoverFill, radius: metrics.radius, liftBacking: liftBacking)
            }
        }
    }

    private var liftBacking: [String]? { context.isLifted ? palette.liftBacking : nil }

    @ViewBuilder
    private var focusRing: some View {
        if context.isFocused {
            RoundedRectangle(cornerRadius: metrics.radius, style: .continuous)
                .strokeBorder(theme[ThemeKey.focusBorder], lineWidth: ContrastStrength.lineWidth(2, increasesContrast: increasesContrast))
                .allowsHitTesting(false)
        }
    }

    private var helpText: String {
        var text = isServer ? "\(session.displayName) — server console" : title
        let activity = TabDescriptions.activity(unread: unread, highlights: buffer.highlightCount)
        if !activity.isEmpty { text += " — " + activity.joined(separator: ", ") }
        if let shortcutNumber { text += "  ⌘\(shortcutNumber)" }
        return text
    }
}

// MARK: Server row

/// One network in the first row (or the title bar's segmented group).
struct ServerTab: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(\.differentiatesWithoutColor) private var differentiatesWithoutColor
    @Environment(\.increasesContrast) private var increasesContrast
    let session: NetworkSession
    let context: TabContext
    let focus: FocusState<TabKey?>.Binding
    let reorder: TabReorder<UUID>?
    let onSelect: () -> Void
    let onHover: (Bool) -> Void

    private var metrics: TabMetrics { context.metrics }
    private var palette: TabPalette { context.palette }
    private var highlights: Int { session.totalHighlights }
    private var unread: Int { session.totalUnread }
    private var isOffline: Bool { session.connectionState == .disconnected }

    private var textKey: String {
        if context.isSelected { return palette.selectedText }
        if isOffline { return palette.dimText }
        if highlights > 0 { return palette.highlightText }
        if unread > 0 { return palette.unreadText }
        return palette.text
    }

    var body: some View {
        Button(action: onSelect) { label }
            .buttonStyle(TabButtonStyle())
            .focusEffectDisabled()
            .focused(focus, equals: .network(session.id))
            .accessibilityLabel(session.displayName)
            .accessibilityValue(accessibilityValue)
            .accessibilityHint("Network. Shows its channels.")
            .accessibilityAddTraits(context.isSelected ? .isSelected : [])
            .tabMoveActions(reorder)
            .tabDragHandle(reorder)
            .background { chrome }
            .devTag(
                "Network tab",
                tokens: [
                    textKey,
                    context.isSelected ? palette.selectedFill : context.isHovered ? palette.hoverFill : palette.background,
                    palette.separator,
                ],
                font: .system(size: metrics.fontSize, weight: context.isSelected || highlights > 0 || unread > 0 ? .semibold : .medium)
            )
            .overlay(alignment: .trailing) {
                TabSeparator(key: palette.separator, height: (metrics.height * 0.45).rounded())
                    .offset(x: (metrics.gap + 1) / 2)
                    .opacity(context.showsSeparator ? 1 : 0)
            }
            .overlay {
                if context.isFocused {
                    RoundedRectangle(cornerRadius: metrics.radius, style: .continuous)
                        .strokeBorder(theme[ThemeKey.focusBorder], lineWidth: ContrastStrength.lineWidth(2, increasesContrast: increasesContrast))
                        .allowsHitTesting(false)
                }
            }
            .onHover(perform: onHover)
            .animation(.easeOut(duration: 0.12), value: context.isHovered)
            .animation(.easeOut(duration: 0.12), value: context.isLifted)
            .contextMenu { ServerContextMenuItems(session: session) }
            .help(helpText)
    }

    /// Never wider than its content; given less (a strip row short of
    /// room), the name fades out where it's cut.
    private var label: some View {
        TabLabelLayout(leading: metrics.horizontalPadding, trailing: metrics.horizontalPadding, spacing: metrics.spacing) {
            ConnectionDot(state: session.connectionState, size: max(5, (metrics.height * 0.24).rounded()), offlineKey: palette.dimText)
            // Reserves its semibold width, so selecting a network doesn't
            // change its tab's width.
            TabTitle(
                text: session.displayName,
                fontSize: metrics.fontSize,
                weight: context.isSelected || highlights > 0 || unread > 0 ? .semibold : .medium,
                color: theme[textKey],
                maxWidth: metrics.maxLabelWidth,
                fadeLength: metrics.titleFade,
                italic: TabInactiveMark.isItalic(isInactive: isOffline, differentiatesWithoutColor: differentiatesWithoutColor)
            )
            .tabLabelTitle()
            if style.tabsShowUnreadBadges, highlights > 0 || unread > 0 {
                UnreadBadge(
                    count: highlights > 0 ? highlights : unread,
                    isHighlight: highlights > 0,
                    fontSize: metrics.badgeFontSize
                )
            } else if TabMentionMark.isShown(highlights: highlights, showsBadges: style.tabsShowUnreadBadges, differentiatesWithoutColor: differentiatesWithoutColor) {
                MentionMark(key: context.isSelected ? palette.selectedText : palette.highlightText, size: max(8, metrics.fontSize - 2))
            }
        }
        .frame(height: metrics.height)
        .contentShape(Rectangle())
        // An offline network's name is drawn in the dim color itself
        // (`tab.inactiveForeground`, which `ThemeAudit` checks on the
        // network row and in the title bar's group), never faded further:
        // the audit measures the color as it is, and a fade on top took
        // names under the contrast dim text keeps. The hollow dot says it's
        // offline, so color isn't the only sign.
    }

    @ViewBuilder
    private var chrome: some View {
        let liftBacking = context.isLifted ? palette.liftBacking : nil
        if context.isSelected {
            FloatingTabFill(key: palette.selectedFill, radius: metrics.radius, liftBacking: liftBacking)
                .matchedGeometryEffect(id: "selected-network", in: context.selection)
        } else if context.isHovered || context.isLifted {
            FloatingTabFill(key: palette.hoverFill, radius: metrics.radius, liftBacking: liftBacking)
        }
    }

    private var accessibilityValue: String {
        ([TabDescriptions.connection(session.connectionState)]
            + TabDescriptions.activity(unread: unread, highlights: highlights))
            .joined(separator: ", ")
    }

    private var helpText: String {
        var text = "\(session.displayName) — \(TabDescriptions.connection(session.connectionState))"
        let activity = TabDescriptions.activity(unread: unread, highlights: highlights)
        if !activity.isEmpty { text += ", " + activity.joined(separator: ", ") }
        return text
    }
}

/// The "@" a tab shows for mentions when unread badges are off
/// (`tabs.showUnreadBadges`) and Differentiate Without Color is on: the
/// title of a tab with mentions and one with unread messages are both
/// semibold, and only their colors would tell them apart. With badges on,
/// the badge's own "@" does it.
nonisolated enum TabMentionMark {
    static func isShown(highlights: Int, showsBadges: Bool, differentiatesWithoutColor: Bool) -> Bool {
        highlights > 0 && !showsBadges && differentiatesWithoutColor
    }
}

/// A parted channel's tab and an offline network's tab show it with a
/// dimmer title; with Differentiate Without Color the title is italic too,
/// as the sidebar always draws them, so the state isn't told by color alone.
nonisolated enum TabInactiveMark {
    static func isItalic(isInactive: Bool, differentiatesWithoutColor: Bool) -> Bool {
        isInactive && differentiatesWithoutColor
    }
}

/// Connection state: a filled dot when connected, pulsing while connecting
/// (half a dot with Reduce Motion or Differentiate Without Color; see
/// `ConnectionMark`), a hollow ring when offline.
struct ConnectionDot: View {
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.differentiatesWithoutColor) private var differentiatesWithoutColor
    let state: IRCConnectionState
    let size: CGFloat
    let offlineKey: String

    var body: some View {
        ConnectionMarkView(
            mark: ConnectionMark(state, reducesMotion: reduceMotion, differentiatesWithoutColor: differentiatesWithoutColor),
            color: theme[state == .disconnected ? offlineKey : ConnectionIndicator.colorKey(for: state)],
            size: size,
            lineWidth: 1.25
        )
    }
}

// MARK: Row controls

/// The close button at the start of a channel or query tab, over the slot
/// that holds its glyph (`TabLabelLayout`). With the pointer over the slot
/// (and only the slot) the tab hides its glyph and this draws a ×; anywhere
/// else on the tab just dims the glyph a little, so passing over tabs
/// never puts a × under the pointer.
///
/// Its hover state is the tab's (`isHovering`): pointing at it redraws the
/// one tab, not the row. With close buttons off (`tabs.showCloseButtons`)
/// the tab has none, and clicks on its glyph select it.
struct TabCloseSlot: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    let size: CGFloat
    @Binding var isHovering: Bool
    /// Token for the ×: the tab's strongest text color, so it reads on the
    /// tab's fill in every theme.
    let foreground: String
    /// What the tab draws under the slot while it's pointed at, bottom
    /// layer first, to draw the × on: it hides a name that has taken the
    /// glyph's place. Nil draws the × on whatever is there.
    var backing: [String]?
    /// The ×'s tooltip: what it does.
    var help = "Close Tab"
    /// A tap with no pointer on the slot, so no × to see: a finger on the
    /// tab's # or avatar selects the tab, like one anywhere else on it
    /// (#308). It asked to leave the channel, and closed a private
    /// conversation outright.
    let select: () -> Void
    let action: () -> Void

    var body: some View {
        Button(action: press) {
            ZStack {
                if isHovering {
                    closeMark
                }
            }
            .frame(width: size, height: size)
            .contentShape(Rectangle())
        }
        .buttonStyle(TabButtonStyle())
        // One keyboard stop per tab: the tab, whose menu and actions close it.
        .focusable(false)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.1), value: isHovering)
        .help(help)
    }

    private func press() {
        #if os(iOS)
        if !isHovering { return select() }
        #endif
        action()
    }

    private var closeMark: some View {
        let color = theme[foreground]
        let shape = RoundedRectangle(cornerRadius: max(3, TabMetrics.radius(style, forHeight: size)), style: .continuous)
        return Image(systemName: "xmark")
            .font(.system(size: (size * 0.46).rounded(), weight: .bold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background {
                ZStack {
                    if let backing {
                        ForEach(Array(backing.enumerated()), id: \.offset) { _, key in
                            shape.fill(theme[key])
                        }
                    }
                    shape.fill(color.opacity(theme.kind == .dark ? 0.18 : 0.12))
                }
            }
            .transition(.opacity)
    }
}

/// The "+" at the end of the channel row.
struct TabAddMenu: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    let session: NetworkSession?
    let height: CGFloat
    let palette: TabPalette

    @State private var hovering = false

    var body: some View {
        Menu {
            Button("Find Channels…") {
                if let session { uiState.joinChannelNetwork = session.id }
            }
            .disabled(session.map { !$0.isConnected || $0.isBouncerControl } ?? true)
            Button("Discover") { DiscoverActions.show(app: app, uiState: uiState) }
            Button("Add Network…") { uiState.networkEditor = .new }
        } label: {
            TabToolLabel(
                systemImage: "plus",
                size: (height * 0.82).rounded(),
                foreground: palette.text,
                hoverFill: palette.hoverFill,
                isHovering: hovering
            )
        }
        .menuStyle(.button)
        .buttonStyle(TabButtonStyle())
        .menuIndicator(.hidden)
        .fixedSize()
        .tabToolButton(size: (height * 0.82).rounded(), title: "New Tab", systemImage: "plus")
        .onHover { hovering = $0 }
        .help("Join a channel or add a network")
        .accessibilityLabel("New Tab")
        // One for each network's row of tabs, and one for a tab stack's.
        .pressOpensMenu(identifier: "tab-add-menu-\(session.map { "\($0.id)" } ?? "stack")")
    }
}

/// The "+" at the end of the server row.
struct TabAddNetworkButton: View {
    @Environment(UIState.self) private var uiState
    let height: CGFloat
    let palette: TabPalette

    @State private var hovering = false

    var body: some View {
        Button { uiState.networkEditor = .new } label: {
            TabToolLabel(
                systemImage: "plus",
                size: (height * 0.9).rounded(),
                foreground: palette.text,
                hoverFill: palette.hoverFill,
                isHovering: hovering
            )
        }
        .buttonStyle(TabButtonStyle())
        .tabToolButton(size: (height * 0.9).rounded(), title: "Add Network", systemImage: "plus")
        .onHover { hovering = $0 }
        .help("Add Network…")
        .accessibilityLabel("Add Network")
    }
}

/// » menu listing every tab of a row that overflows.
struct TabOverflowMenu<Items: View>: View {
    let height: CGFloat
    let palette: TabPalette
    let accessibilityLabel: String
    @ViewBuilder let items: () -> Items

    @State private var hovering = false

    var body: some View {
        Menu(content: items) {
            TabToolLabel(
                systemImage: "chevron.right.2",
                size: (height * 0.82).rounded(),
                foreground: palette.text,
                hoverFill: palette.hoverFill,
                isHovering: hovering
            )
        }
        .menuStyle(.button)
        .buttonStyle(TabButtonStyle())
        .menuIndicator(.hidden)
        .fixedSize()
        .tabToolButton(size: (height * 0.82).rounded(), title: accessibilityLabel, systemImage: "chevron.right.2")
        .onHover { hovering = $0 }
        .help(accessibilityLabel)
        .accessibilityLabel(accessibilityLabel)
        // Named for its row ("All Tabs on Libera.Chat", "All Networks").
        .pressOpensMenu(identifier: "tab-overflow-menu-\(accessibilityLabel)")
    }
}
