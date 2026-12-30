// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIRC
import VelaStore
import VelaTheme

/// Shared geometry for the sidebar tree and the collapsed rail.
enum SidebarMetrics {
    /// Height of the window's title strip; kept clear for the traffic lights.
    static let titleStripHeight: CGFloat = 52
    /// Width of the collapsed rail, and the side of a network glyph or
    /// channel tile in it: a pointer's size on the Mac, a finger's on
    /// iPhone and iPad.
    #if os(macOS)
    static let railWidth: CGFloat = 56
    static let railTileSize: CGFloat = 32
    #else
    static let railWidth: CGFloat = 64
    static let railTileSize: CGFloat = 44
    #endif
    /// What a rail tile's contents (initials, avatars, corners) scale by,
    /// from the Mac's 32-point tile.
    static var railTileScale: CGFloat { railTileSize / 32 }
    /// Space above the rail's first tile: room for the traffic lights,
    /// which stack vertically there on the Mac; the title bar's height on
    /// iPhone and iPad.
    #if os(macOS)
    static var railTopHeight: CGFloat { TrafficLightLayout.verticalStackHeight }
    /// How far into the tree's title strip the traffic lights reach, side
    /// by side, with a little room after them.
    static let trafficLightsWidth: CGFloat = 80
    #else
    static let railTopHeight: CGFloat = 52
    #endif
    /// Allowed tree widths (settings `sidebar.width`).
    static let widthRange: ClosedRange<Double> = 110...360
    /// Inset of row backgrounds from the sidebar edges.
    static let outerInset: CGFloat = 8
    /// Padding inside a row, before the icon column.
    static let rowPadding: CGFloat = 6
    /// Width of the leading icon column (`#`, avatars, status dots).
    static let iconColumn: CGFloat = 16
    /// Gap between the icon column and the name.
    static let iconGap: CGFloat = 5
    /// Delay before hovering the rail floats the full tree over the chat.
    static let hoverExpandDelay: Duration = .milliseconds(350)
    /// Grace period before the floating tree closes after the pointer leaves.
    static let hoverCollapseDelay: Duration = .milliseconds(200)
    /// `UserDefaults` key of the networks whose channels are folded away.
    static let collapsedNetworksKey = "Vela.sidebar.collapsedNetworks"
    /// The sidebar's small buttons ("+", collapse): a pointer's size on the
    /// Mac, a finger's on iPhone and iPad.
    #if os(macOS)
    static let iconButtonSize = CGSize(width: 28, height: 24)
    static let footerHeight: CGFloat = 36
    #else
    static let iconButtonSize = CGSize(width: 44, height: 44)
    static let footerHeight: CGFloat = 52
    #endif

    static func clampedWidth(_ width: Double) -> CGFloat {
        CGFloat(min(widthRange.upperBound, max(widthRange.lowerBound, width)))
    }

    static func cornerRadius(forRowHeight height: Double) -> CGFloat {
        CGFloat(min(6, max(3, height / 3.6)))
    }

    /// A network's name above its channels. On the Mac, a row tall (and 2
    /// points more). On iPhone and iPad, where rows are touch points, a
    /// label over its channels rather than a row to aim for: three quarters
    /// of a row, and never under 24 points, so its name fits at the default
    /// text size. Both grow with the larger text sizes, as the rows do.
    static func headerHeight(forRowHeight height: Double) -> CGFloat {
        #if os(macOS)
        CGFloat(height) + 2
        #else
        CGFloat(max(24, (height * 0.75).rounded()))
        #endif
    }

    /// The space above each network. On iPhone and iPad it shrinks with the
    /// rows: a fifth of one, from 4 points.
    static func groupGap(forRowHeight height: Double) -> CGFloat {
        #if os(macOS)
        10
        #else
        CGFloat(max(4, (height * 0.2).rounded()))
        #endif
    }
}

/// Networks folded in the sidebar, stored in `UserDefaults` via `@AppStorage`
/// (view state, not a preference worth a settings.json key).
nonisolated struct NetworkIDSet: RawRepresentable, Equatable, Sendable {
    var ids: Set<UUID>

    init(_ ids: Set<UUID> = []) {
        self.ids = ids
    }

    init?(rawValue: String) {
        ids = Set(rawValue.split(separator: ",").compactMap { UUID(uuidString: String($0)) })
    }

    var rawValue: String {
        ids.map(\.uuidString).sorted().joined(separator: ",")
    }

    func contains(_ id: UUID) -> Bool { ids.contains(id) }

    mutating func toggle(_ id: UUID) {
        if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }
    }
}

/// How a buffer is emphasized in the sidebar and the rail.
struct BufferActivity: Equatable {
    var unread: Int
    var highlights: Int
    var isMuted: Bool
    /// Parted channel, or a network that isn't connected.
    var isInactive: Bool

    init(unread: Int, highlights: Int, isMuted: Bool, isInactive: Bool) {
        self.unread = unread
        self.highlights = highlights
        self.isMuted = isMuted
        self.isInactive = isInactive
    }

    init(buffer: BufferModel, session: NetworkSession) {
        self.init(
            unread: buffer.unreadCount,
            highlights: buffer.highlightCount,
            isMuted: buffer.isMuted,
            isInactive: !session.isConnected || (buffer.kind == .channel && !buffer.isJoined)
        )
    }

    /// Everything hidden under a folded network header.
    init(aggregating buffers: [BufferModel]) {
        self.init(
            unread: buffers.reduce(0) { $0 + ($1.isMuted ? 0 : $1.unreadCount) },
            highlights: buffers.reduce(0) { $0 + $1.highlightCount },
            isMuted: false,
            isInactive: false
        )
    }

    /// A network header or glyph: folded networks summarize their hidden
    /// buffers; otherwise only mentions in the server buffer (e.g. notices
    /// addressed to you) are worth a badge.
    init(headerOf session: NetworkSession, isCollapsed: Bool) {
        if isCollapsed {
            self.init(aggregating: session.sidebarBuffers)
        } else {
            self.init(unread: 0, highlights: 0, isMuted: false, isInactive: false)
        }
        highlights += session.serverBuffer.highlightCount
    }

    /// Mentions break through muting; plain unread messages don't.
    var hasHighlights: Bool { highlights > 0 }
    var hasUnread: Bool { !isMuted && unread > 0 }
    var isEmphasized: Bool { hasHighlights || hasUnread }

    /// The text color token for a row in the tree.
    func foregroundKey(isSelected: Bool) -> String {
        if isSelected { return ThemeKey.sidebarActiveForeground }
        if hasHighlights { return ThemeKey.sidebarHighlightForeground }
        if isInactive { return ThemeKey.sidebarDisconnectedForeground }
        if isMuted { return ThemeKey.sidebarSecondaryForeground }
        if hasUnread { return ThemeKey.sidebarUnreadForeground }
        return ThemeKey.sidebarForeground
    }

    /// Spoken after the buffer name, e.g. "2 mentions, 5 unread, muted".
    var accessibilityDescription: String {
        var parts: [String] = []
        if highlights > 0 { parts.append(highlights == 1 ? "1 mention" : "\(highlights) mentions") }
        if unread > 0 && !isMuted { parts.append("\(unread) unread") }
        if isMuted { parts.append("muted") }
        if isInactive { parts.append("inactive") }
        return parts.joined(separator: ", ")
    }
}

extension NetworkSession {
    /// The network's channels and queries, or nothing for a bouncer control
    /// connection (which only shows its server buffer).
    var sidebarBuffers: [BufferModel] {
        isBouncerControl ? [] : buffers
    }

    /// Spoken/visible connection state.
    var connectionDescription: String {
        switch connectionState {
        case .connected: "connected"
        case .connecting, .registering: "connecting"
        case .disconnected: "disconnected"
        }
    }

    /// Splits a channel name into its type prefix (`#`, `&`…) and the rest.
    /// `maxLength` allows a longer prefix: with 2, `##linux` is `##` and `linux`.
    func splitChannelPrefix(_ name: String, maxLength: Int = 1) -> (prefix: String, name: String) {
        let types = isupport.channelTypes
        let prefix = name.prefix { types.contains($0) || $0 == "#" }.prefix(max(1, maxLength))
        guard !prefix.isEmpty else { return ("", name) }
        let rest = name.dropFirst(prefix.count)
        return (String(prefix), rest.isEmpty ? name : String(rest))
    }

    /// The channels among `buffers` that keep their # wherever a name
    /// doesn't fit (`ConversationGlyph.prefixTwins`). One pass over the
    /// names, for a whole list of rows or tabs.
    func prefixTwins(among buffers: [BufferModel]) -> Set<BufferID> {
        let channels = buffers.filter { $0.kind == .channel }
        guard channels.count > 1 else { return [] }
        let twins = ConversationGlyph.prefixTwins(channels.map(\.name), channelTypes: isupport.channelTypes)
        guard !twins.isEmpty else { return [] }
        return Set(channels.filter { twins.contains($0.name) }.map(\.id))
    }
}

/// When a sidebar row or a tab drops its glyph, a channel's `#` or a
/// private chat's picture, to give its name that room
/// (`navigation.hidePrefixWhenCut`): only when the whole name wouldn't
/// fit with it. Whether it fits is decided where the row is laid out
/// (`SidebarRowLayout`, `TabLabelLayout`), from widths it has anyway.
/// VoiceOver reads the same either way: channels by name, private chats
/// as "Conversation with …".
nonisolated enum ConversationGlyph {
    /// Whether the glyph gives way: the setting is on, the name doesn't
    /// fit with it, and it isn't a channel with a prefix twin.
    static func drops(nameFits: Bool, isEnabled: Bool, keepsGlyph: Bool) -> Bool {
        isEnabled && !keepsGlyph && !nameFits
    }

    /// A channel's name without its type prefix, for comparing:
    /// `##Linux` → `linux`.
    static func bareName(_ name: String, channelTypes: Set<Character>) -> String {
        String(name.drop { channelTypes.contains($0) || $0 == "#" }).lowercased()
    }

    /// The names among a network's `channels` that differ from another's
    /// only in their type prefixes, like `#linux` and `##linux` on
    /// Libera.Chat. Without their #s a tab would show both as `linux`, so
    /// they keep them. Private chats have no prefix and are never twins.
    static func prefixTwins(_ channels: [String], channelTypes: Set<Character>) -> Set<String> {
        var byBareName: [String: [String]] = [:]
        for name in channels {
            byBareName[bareName(name, channelTypes: channelTypes), default: []].append(name)
        }
        return Set(byBareName.values.filter { $0.count > 1 }.joined())
    }
}

/// A sidebar row: its glyph, its name and the marks after it (its
/// activity, and its tile's place), laid out as
/// `HStack(spacing:) { glyph; name; Spacer(minLength:); marks… }` would. With
/// `navigation.hidePrefixWhenCut` on (`dropsGlyphWhenCut`), the glyph
/// gives way, and the name starts in its place, when the whole name
/// wouldn't fit beside it (`ConversationGlyph.drops`). The glyph goes in a
/// `ConversationGlyphBox`, which draws nothing when it's given no room;
/// the marks are optional.
///
/// It's decided in the row's own layout, from the width the row is given
/// and its parts' natural widths. The cache keeps those until the parts
/// change (another name, weight, size or mark), so dragging the sidebar
/// measures nothing again: the name is only placed. One layout, with no
/// spacer, in place of the stack, so a row costs what it did before.
nonisolated struct SidebarRowLayout: Layout {
    /// Between the glyph, the name, the gap and each mark.
    var spacing: CGFloat
    /// The least room between the name and the marks (the spacer's).
    var minGap: CGFloat
    var dropsGlyphWhenCut: Bool

    struct Cache: Equatable {
        var glyph: CGSize
        var name: CGSize
        /// One for each view after the name, in order. A mark with nothing
        /// to show (nothing unread) is zero wide and takes no room.
        var marks: [CGSize]
    }

    /// Where a row `width` wide puts its name, and whether the glyph is
    /// drawn before it.
    struct Placement: Equatable {
        var showsGlyph: Bool
        var nameX: CGFloat
        var nameWidth: CGFloat
    }

    func makeCache(subviews: Subviews) -> Cache {
        Cache(
            glyph: subviews.first?.sizeThatFits(.unspecified) ?? .zero,
            name: subviews.count > 1 ? subviews[1].sizeThatFits(.unspecified) : .zero,
            marks: subviews.dropFirst(2).map { $0.sizeThatFits(.unspecified) }
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let height = max(cache.glyph.height, cache.name.height, cache.marks.map(\.height).max() ?? 0)
        // Like the stack's spacer, it takes any width it's offered.
        guard let width = proposal.width, width.isFinite else {
            return CGSize(width: leading(cache) + cache.name.width + trailing(cache), height: height)
        }
        return CGSize(width: max(width, trailing(cache)), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        guard subviews.count >= 2 else { return }
        let placement = placement(in: bounds.width, cache)
        subviews[0].place(
            at: CGPoint(x: bounds.minX, y: bounds.midY),
            anchor: .leading,
            proposal: placement.showsGlyph ? ProposedViewSize(cache.glyph) : .zero
        )
        subviews[1].place(
            at: CGPoint(x: bounds.minX + placement.nameX, y: bounds.midY),
            anchor: .leading,
            proposal: ProposedViewSize(width: placement.nameWidth, height: nil)
        )
        // The marks from the trailing edge back, `spacing` apart.
        var x = bounds.maxX
        for (subview, mark) in zip(subviews.dropFirst(2), cache.marks).reversed() {
            guard mark.width > 0 else {
                subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: .zero)
                continue
            }
            x -= mark.width
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(mark))
            x -= spacing
        }
    }

    func placement(in width: CGFloat, _ cache: Cache) -> Placement {
        let fits = leading(cache) + cache.name.width + trailing(cache) <= width
        let showsGlyph = !ConversationGlyph.drops(nameFits: fits, isEnabled: dropsGlyphWhenCut, keepsGlyph: false)
        let x = showsGlyph ? leading(cache) : 0
        return Placement(showsGlyph: showsGlyph, nameX: x, nameWidth: max(0, min(cache.name.width, width - trailing(cache) - x)))
    }

    /// The glyph and the gap after it.
    private func leading(_ cache: Cache) -> CGFloat {
        cache.glyph.width + spacing
    }

    /// Everything after the name: the gap, and each mark with the gap
    /// before it.
    private func trailing(_ cache: Cache) -> CGFloat {
        cache.marks.reduce(spacing + minGap) { $1.width > 0 ? $0 + spacing + $1.width : $0 }
    }
}

/// Holds a conversation's glyph where it can give way to the name
/// (`SidebarRowLayout`, `TabLabelLayout`): the glyph, centered in the
/// room it's given, and nothing at all when it's given none. Only an empty
/// box clips: a glyph a little bigger than its slot (a picture at the
/// largest tabs) is drawn whole.
struct ConversationGlyphBox<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .clipShape(ConversationGlyphClip())
    }
}

/// `ConversationGlyphBox`'s clip: everything when the box is empty,
/// nothing otherwise.
nonisolated private struct ConversationGlyphClip: Shape {
    func path(in rect: CGRect) -> Path {
        guard rect.width >= 1, rect.height >= 1 else { return Path() }
        return Path(rect.insetBy(dx: -rect.width, dy: -rect.height))
    }
}

/// Short labels for rail tiles.
enum RailLabel {
    /// One or two letters for a channel tile: `#swift-lang` → `SL`, `#vela` → `Ve`.
    static func initials(for name: String) -> String {
        let trimmed = name.drop { !$0.isLetter && !$0.isNumber }
        let words = trimmed
            .split { $0 == "-" || $0 == "_" || $0 == "." || $0 == " " || $0 == "/" }
            .filter { $0.contains { $0.isLetter || $0.isNumber } }
        if words.count >= 2, let a = words[0].first, let b = words[1].first {
            return (String(a) + String(b)).uppercased()
        }
        let letters = trimmed.filter { $0.isLetter || $0.isNumber }
        guard let first = letters.first else { return String(name.prefix(1)) }
        let second = letters.dropFirst().first.map { String($0).lowercased() } ?? ""
        return String(first).uppercased() + second
    }

    /// The network glyph letter: `Libera.Chat` → `L`.
    static func networkInitial(for name: String) -> String {
        guard let first = name.first(where: { $0.isLetter || $0.isNumber }) else { return "?" }
        return String(first).uppercased()
    }
}

// MARK: - Small shared views

/// How a connection dot draws a network's state: a dot when connected, a
/// ring when offline, and while connecting a dot that pulses.
///
/// The pulse and its amber are all that tell connecting from connected, so
/// with Reduce Motion (no pulse) or Differentiate Without Color it's half
/// a dot in a ring instead: a shape between the two. Half a dot rather
/// than a dashed ring, which on iPhone and iPad means offline (the network
/// rail's tiles).
nonisolated struct ConnectionMark: Equatable, Sendable {
    enum Shape: Equatable, Sendable {
        case dot, halfDot, ring
    }

    var shape: Shape
    var pulses = false

    init(shape: Shape, pulses: Bool = false) {
        self.shape = shape
        self.pulses = pulses
    }

    init(_ state: IRCConnectionState, reducesMotion: Bool, differentiatesWithoutColor: Bool) {
        switch state {
        case .connected:
            self.init(shape: .dot)
        case .connecting, .registering:
            self.init(shape: reducesMotion || differentiatesWithoutColor ? .halfDot : .dot, pulses: !reducesMotion)
        case .disconnected:
            self.init(shape: .ring)
        }
    }
}

/// A `ConnectionMark` in one color, `size` across. Hidden from VoiceOver:
/// the rows and tabs it's on say the state.
struct ConnectionMarkView: View {
    let mark: ConnectionMark
    let color: Color
    let size: CGFloat
    /// The ring's width, for `ring` and `halfDot`.
    let lineWidth: CGFloat

    var body: some View {
        Group {
            if mark.pulses {
                shape.phaseAnimator([1.0, 0.3]) { content, opacity in
                    content.opacity(opacity)
                } animation: { _ in
                    .easeInOut(duration: 0.7)
                }
            } else {
                shape
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var shape: some View {
        switch mark.shape {
        case .dot:
            Circle().fill(color)
        case .halfDot:
            ZStack {
                Circle().strokeBorder(color, lineWidth: lineWidth)
                HalfDisc().fill(color)
            }
        case .ring:
            Circle().strokeBorder(color, lineWidth: lineWidth)
        }
    }
}

/// The leading half of a circle, for a connecting network's half dot.
nonisolated struct HalfDisc: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.move(to: CGPoint(x: center.x, y: center.y - radius))
        path.addArc(center: center, radius: radius, startAngle: .degrees(270), endAngle: .degrees(90), clockwise: true)
        path.closeSubpath()
        return path
    }
}

/// A dot (or ring) showing a network's connection state with `status.*` colors.
struct ConnectionIndicator: View {
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.differentiatesWithoutColor) private var differentiatesWithoutColor
    let state: IRCConnectionState
    var size: CGFloat = 6

    var body: some View {
        ConnectionMarkView(
            mark: ConnectionMark(state, reducesMotion: reduceMotion, differentiatesWithoutColor: differentiatesWithoutColor),
            color: theme[Self.colorKey(for: state)],
            size: size,
            lineWidth: max(1, size / 5)
        )
    }

    static func colorKey(for state: IRCConnectionState) -> String {
        switch state {
        case .connected: ThemeKey.statusSuccess
        case .connecting, .registering: ThemeKey.statusWarning
        case .disconnected: ThemeKey.statusError
        }
    }
}

/// The row background used by the tree: selection, hover or nothing.
struct SidebarRowBackground: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    let isSelected: Bool
    let isHovering: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: SidebarMetrics.cornerRadius(forRowHeight: style.sidebarRowHeight), style: .continuous)
            .fill(isSelected ? theme[ThemeKey.sidebarActiveBackground] : (isHovering ? theme[ThemeKey.sidebarHoverBackground] : .clear))
    }
}

/// The ring around the row the keyboard is on, while the sidebar or the
/// member list has the keyboard focus: the theme's `focusBorder`, as on a
/// focused tab or field.
struct KeyboardFocusRing<RingShape: InsettableShape>: View {
    @Environment(\.theme) private var theme
    /// With Increase Contrast the ring is a point thicker.
    @Environment(\.increasesContrast) private var increasesContrast
    let shape: RingShape

    var body: some View {
        shape
            .strokeBorder(theme[ThemeKey.focusBorder], lineWidth: ContrastStrength.lineWidth(2, increasesContrast: increasesContrast))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension View {
    /// Rings the row in `focusBorder` when `isShown`.
    func keyboardFocusRing(_ isShown: Bool, cornerRadius: CGFloat) -> some View {
        overlay {
            if isShown {
                KeyboardFocusRing(shape: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            }
        }
    }
}

/// Unread badge, highlight badge, dot or muted glyph at the end of a row.
///
/// With unread counts hidden, unread and mentions are each a dot in its
/// own color; with Differentiate Without Color a mention is an "@"
/// instead, as its badge starts with one. That's the cue a row's title
/// leans on too: an unread title and a mentioning one are both semibold,
/// and differ only in color, but this indicator is always beside them.
struct SidebarActivityIndicator: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(\.differentiatesWithoutColor) private var differentiatesWithoutColor
    let activity: BufferActivity
    var showsMutedGlyph = true

    /// What the indicator draws.
    enum Mark: Equatable {
        case mentionBadge, unreadBadge, mentionDot, mentionSymbol, unreadDot, muted, none
    }

    static func mark(for activity: BufferActivity, showsCounts: Bool, differentiatesWithoutColor: Bool, showsMutedGlyph: Bool) -> Mark {
        if activity.hasHighlights {
            if showsCounts { return .mentionBadge }
            return differentiatesWithoutColor ? .mentionSymbol : .mentionDot
        }
        if activity.hasUnread { return showsCounts ? .unreadBadge : .unreadDot }
        if activity.isMuted && showsMutedGlyph { return .muted }
        return .none
    }

    var body: some View {
        let fontSize = CGFloat(max(9, style.sidebarFontSize - 2))
        switch Self.mark(
            for: activity,
            showsCounts: style.sidebarShowUnreadCounts,
            differentiatesWithoutColor: differentiatesWithoutColor,
            showsMutedGlyph: showsMutedGlyph
        ) {
        case .mentionBadge:
            UnreadBadge(count: activity.highlights, isHighlight: true, fontSize: fontSize)
        case .unreadBadge:
            UnreadBadge(count: activity.unread, fontSize: fontSize)
        case .mentionDot:
            dot(ThemeKey.sidebarHighlightBadgeBackground)
                .accessibilityLabel("Mentions")
        case .mentionSymbol:
            MentionMark(key: ThemeKey.sidebarHighlightBadgeBackground, size: fontSize)
                .padding(.trailing, 1)
        case .unreadDot:
            dot(ThemeKey.sidebarUnreadForeground)
                .accessibilityLabel("Unread")
        case .muted:
            Image(systemName: "bell.slash")
                .font(.system(size: fontSize - 1, weight: .medium))
                .foregroundStyle(theme[ThemeKey.sidebarSecondaryForeground])
                .accessibilityLabel("Muted")
        case .none:
            EmptyView()
        }
    }

    private func dot(_ key: String) -> some View {
        Circle()
            .fill(theme[key])
            .frame(width: 6, height: 6)
            .padding(.trailing, 2)
    }
}

#if os(iOS)
extension View {
    /// The Large Content Viewer, only while `isOn`.
    @ViewBuilder
    fileprivate func accessibilityShowsLargeContentViewer<Content: View>(_ isOn: Bool, @ViewBuilder _ content: () -> Content) -> some View {
        if isOn {
            accessibilityShowsLargeContentViewer(content)
        } else {
            self
        }
    }
}
#endif

/// Small borderless icon button drawn with sidebar tokens.
struct SidebarIconButton: View {
    @Environment(\.theme) private var theme
    let systemImage: String
    let help: String
    /// For a button that shows a place (Discover): whether it's showing.
    /// It's then filled in on the selected row's background, and VoiceOver
    /// hears it selected.
    var isSelected = false
    /// A touch and hold shows the name large (the Large Content Viewer).
    /// Off for a button whose touch and hold opens a menu instead, which
    /// shows the name large as its first item: the viewer would take the
    /// touch, and the menu would never open.
    var showsLargeContent = true
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                // Keeps its size at every text size, as the title bar's
                // buttons do: the glyph grows only so far, and a touch and
                // hold shows the name large (the Large Content Viewer).
                .font(.ui(size: 13, upTo: 24, weight: .medium))
                // Not by color alone: a selected glyph is filled in.
                .symbolVariant(isSelected ? .fill : .none)
                .frame(width: SidebarMetrics.iconButtonSize.width, height: SidebarMetrics.iconButtonSize.height)
                .foregroundStyle(theme[foregroundKey])
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(backgroundKey.map { theme[$0] } ?? .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        #if os(iOS)
        .accessibilityShowsLargeContentViewer(showsLargeContent) {
            Label(help, systemImage: systemImage)
        }
        #endif
        .accessibilityLabel(help)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onHover { hovering = $0 }
    }

    private var foregroundKey: String {
        if isSelected { return ThemeKey.sidebarActiveForeground }
        return hovering ? ThemeKey.sidebarForeground : ThemeKey.sidebarSecondaryForeground
    }

    private var backgroundKey: String? {
        if isSelected { return ThemeKey.sidebarActiveBackground }
        return hovering ? ThemeKey.sidebarHoverBackground : nil
    }
}

/// Discover, beside the sidebar's toggle (under it on the rail): selected
/// while Discover is in the conversation's place.
struct SidebarDiscoverButton: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState

    var body: some View {
        SidebarIconButton(
            systemImage: "safari",
            help: "Discover",
            isSelected: DiscoverActions.isShowing(app: app, uiState: uiState)
        ) {
            DiscoverActions.show(app: app, uiState: uiState)
        }
        .accessibilityHint("Find channels about what you're into, on your networks and across IRC.")
    }
}

/// The "+" menu: Add Network…, Find Channels… and Discover.
struct SidebarAddMenu: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme

    @State private var hovering = false

    var body: some View {
        let joinTarget = Self.joinTarget(in: app)
        Menu {
            Button("Add Network…") { uiState.networkEditor = .new }
            Button("Find Channels…") {
                if let joinTarget { uiState.joinChannelNetwork = joinTarget.id }
            }
            .disabled(joinTarget == nil)
            Button("Discover") { DiscoverActions.show(app: app, uiState: uiState) }
        } label: {
            Image(systemName: "plus")
                .font(.ui(size: 13, upTo: 24, weight: .medium))
                .frame(width: SidebarMetrics.iconButtonSize.width, height: SidebarMetrics.iconButtonSize.height)
                .foregroundStyle(theme[hovering ? ThemeKey.sidebarForeground : ThemeKey.sidebarSecondaryForeground])
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(hovering ? theme[ThemeKey.sidebarHoverBackground] : .clear)
                )
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { hovering = $0 }
        .help("Add a network or find channels")
        #if os(iOS)
        .accessibilityShowsLargeContentViewer {
            Label("Add", systemImage: "plus")
        }
        #endif
        .accessibilityLabel("Add")
        .pressOpensMenu(identifier: "sidebar-add-menu")
    }

    /// The selected network when it can join channels, else the first one that can.
    static func joinTarget(in app: AppModel) -> NetworkSession? {
        func canJoin(_ session: NetworkSession) -> Bool { session.isConnected && !session.isBouncerControl }
        if let selected = app.selectedSession, canJoin(selected) { return selected }
        return app.sessions.first(where: canJoin)
    }
}

/// The top strip that keeps the traffic lights clear and drags the window,
/// with buttons at its trailing end.
struct SidebarTitleStrip<Accessory: View>: View {
    var height: CGFloat = SidebarMetrics.titleStripHeight
    /// Room kept free before the buttons: the traffic lights' on the Mac,
    /// so a strip too narrow for both doesn't fit (see `SidebarTreeView`).
    var leadingClearance: CGFloat = 0
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: leadingClearance)
            accessory
        }
        .padding(.horizontal, SidebarMetrics.outerInset)
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .windowTitleBarArea()
        .allowsWindowActivationEvents(true)
    }
}

// MARK: - Reordering

/// A top-level network and, for a soju bouncer, the networks it provides:
/// the block that moves when a top-level network is dragged.
struct SidebarNetworkGroup: Identifiable {
    var network: NetworkSession
    var children: [NetworkSession] = []

    var id: UUID { network.id }

    /// A bouncer network whose bouncer is gone. Shown on its own and not
    /// draggable: it has no place among the top-level networks.
    var isOrphan: Bool { network.config.parentNetworkID != nil }
}

extension AppModel {
    /// `sessions` grouped under their bouncers, in display order (bouncer
    /// networks already follow their bouncer there).
    var sidebarGroups: [SidebarNetworkGroup] {
        var groups: [SidebarNetworkGroup] = []
        var groupIndex: [UUID: Int] = [:]
        for session in sessions {
            if let parent = session.config.parentNetworkID, let index = groupIndex[parent] {
                groups[index].children.append(session)
            } else {
                groupIndex[session.id] = groups.count
                groups.append(SidebarNetworkGroup(network: session))
            }
        }
        return groups
    }
}

extension EnvironmentValues {
    /// Whether an item in this sidebar (or rail) is being dragged. Rows hold
    /// back their hover highlight meanwhile, so it doesn't flicker across
    /// the rows the drag passes over.
    @Entry var isSidebarReordering = false
    /// The sidebar's keyboard focus, which a clicked row hands to the
    /// message box. The same object for the sidebar's life, so rows never
    /// redraw for it.
    @Entry var sidebarKeyboardFocus: KeyboardFocusHandle?
}

/// The raised look of an item being dragged: an opaque tile with the hover
/// tint, so it hides the rows it passes over, and a soft shadow.
struct SidebarLiftBackground: View {
    @Environment(\.theme) private var theme
    /// The surface the tile stands on (`sidebar.background` or `rail.background`).
    var surface: String = ThemeKey.sidebarBackground
    var cornerRadius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(theme.color(ThemeKey.sidebarHoverBackground).composited(over: theme.color(surface)).color)
            .shadow(color: .black.opacity(theme.kind == .dark ? 0.4 : 0.16), radius: 6, y: 2)
    }
}

/// The lifted backdrop of a network while it's dragged. A section is
/// several views (header, rows, bouncer networks) that move separately, so
/// the container that holds them draws one backdrop behind them all; as
/// the container itself stays put, the backdrop follows the drag offset.
/// It fades rather than vanishes on drop, gliding into place with the rows.
struct SidebarNetworkLift: View {
    let id: UUID
    let controller: ReorderController<UUID>
    var surface: String = ThemeKey.sidebarBackground
    var cornerRadius: CGFloat

    var body: some View {
        SidebarLiftBackground(surface: surface, cornerRadius: cornerRadius)
            .offset(controller.offset(for: id))
            .opacity(controller.isDragging(id) ? 1 : 0)
            .allowsHitTesting(false)
    }
}

/// The vertical scroll view of the sidebar tree or rail, set up for
/// drag-to-reorder: its content carries the reorder coordinate space, and
/// on the Mac, dragging an item toward the top or bottom edge scrolls to
/// reveal more. On iPhone and iPad, where a finger's drag scrolls the
/// list, it's a plain scroll view.
struct SidebarReorderScrollView<Content: View>: View {
    let coordinateSpace: String
    /// Whether an item is being dragged.
    let isDragging: Bool
    /// Moves the dragged item; see `ReorderController.nudge(by:)`.
    let nudge: (CGFloat) -> CGFloat?
    let content: Content

    @State private var position = ScrollPosition()
    @State private var autoScroll = SidebarAutoScroll()

    init(
        coordinateSpace: String,
        isDragging: Bool,
        nudge: @escaping (CGFloat) -> CGFloat?,
        @ViewBuilder content: () -> Content
    ) {
        self.coordinateSpace = coordinateSpace
        self.isDragging = isDragging
        self.nudge = nudge
        self.content = content()
    }

    var body: some View {
        ScrollView(.vertical) {
            content
                .coordinateSpace(.named(coordinateSpace))
                #if os(macOS)
                // Only watches where the pointer is in the visible area; the
                // rows' own gestures do the dragging. On the Mac only: on
                // iPhone and iPad the rows have no reorder drag (they move
                // with Move Up and Move Down, `ReorderHandleModifier`), and
                // a drag gesture on a scroll view's content keeps a finger
                // from scrolling it.
                .simultaneousGesture(
                    DragGesture(minimumDistance: 4, coordinateSpace: .scrollView)
                        .onChanged { value in
                            autoScroll.pointer = value.location.y
                            autoScroll.start = value.startLocation.y
                        }
                        .onEnded { _ in
                            autoScroll.pointer = nil
                            autoScroll.start = nil
                        }
                )
                #endif
        }
        .scrollPosition($position)
        #if os(macOS)
        // Kept off the view's state: it changes on every scroll and is only
        // read while auto-scrolling, which only a Mac's reorder drag does.
        .onScrollGeometryChange(for: SidebarAutoScroll.Geometry.self, of: SidebarAutoScroll.Geometry.init) { _, geometry in
            autoScroll.geometry = geometry
        }
        #endif
        .onChange(of: isDragging) { _, dragging in
            if dragging { startAutoScroll() } else { autoScroll.stop() }
        }
        .onDisappear { autoScroll.stop() }
    }

    private func startAutoScroll() {
        autoScroll.stop()
        autoScroll.task = Task {
            var last = ContinuousClock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                let now = ContinuousClock.now
                let elapsed = min(0.05, (now - last) / .seconds(1))
                last = now
                if Task.isCancelled || !autoScrollStep(elapsed: elapsed) { break }
            }
        }
    }

    /// Scrolls one step if the pointer is near an edge, moving the dragged
    /// item along so it stays under the pointer. Returns false once nothing
    /// is being dragged.
    private func autoScrollStep(elapsed: Double) -> Bool {
        guard let geometry = autoScroll.geometry, let pointer = autoScroll.pointer, let start = autoScroll.start else { return true }
        let speed = SidebarAutoScroll.speed(pointer: pointer, start: start, height: geometry.height)
        guard speed != 0 else { return true }
        let offset = min(max(geometry.offset + speed * elapsed, geometry.offsets.lowerBound), geometry.offsets.upperBound)
        guard abs(offset - geometry.offset) >= 0.5 else { return true }
        // The item can't go past its siblings, and there's no point
        // scrolling further than it can follow.
        guard let moved = nudge(offset - geometry.offset) else { return false }
        guard moved != 0 else { return true }
        autoScroll.geometry?.offset += moved
        position.scrollTo(y: geometry.offset + moved)
        return true
    }
}

/// Auto-scroll state of a `SidebarReorderScrollView`. Not observable: it
/// changes with every scroll and pointer move and never needs a redraw.
final class SidebarAutoScroll {
    /// The pointer's height in the visible area, and where it went down,
    /// while it's dragging.
    var pointer: CGFloat?
    var start: CGFloat?
    var geometry: Geometry?
    var task: Task<Void, Never>?

    func stop() {
        task?.cancel()
        task = nil
    }

    nonisolated struct Geometry: Equatable {
        var offset: CGFloat
        /// Height of the visible area.
        var height: CGFloat
        /// The offsets the content can scroll to.
        var offsets: ClosedRange<CGFloat>

        init(_ geometry: ScrollGeometry) {
            offset = geometry.contentOffset.y
            height = geometry.containerSize.height
            let top = -geometry.contentInsets.top
            offsets = top...max(top, geometry.contentSize.height + geometry.contentInsets.bottom - height)
        }
    }

    /// Height of the band along each edge that scrolls.
    nonisolated static let edgeBand: CGFloat = 36
    nonisolated static let speeds: ClosedRange<CGFloat> = 80...720

    /// Points per second to scroll by (negative is up) for a pointer
    /// `pointer` points down a visible area `height` tall, having gone down
    /// at `start`: nothing until it's in the band along an edge it has
    /// moved toward, so grabbing a row near an edge doesn't scroll at once;
    /// then faster the deeper it goes, at full speed past the edge.
    nonisolated static func speed(pointer: CGFloat, start: CGFloat, height: CGFloat) -> CGFloat {
        guard height > 0 else { return 0 }
        let band = min(edgeBand, height / 4)
        func ramp(_ depth: CGFloat) -> CGFloat {
            speeds.lowerBound + (speeds.upperBound - speeds.lowerBound) * min(1, depth / band)
        }
        if pointer < band, pointer < start { return -ramp(band - pointer) }
        if pointer > height - band, pointer > start { return ramp(pointer - (height - band)) }
        return 0
    }
}

extension EnvironmentValues {
    /// The sidebar is a floating panel (`navigation.panes` on iPad): it
    /// rounds its own corners, under the tree a hover or a swipe floats
    /// over the conversation, which mustn't be cut to the rail's shape.
    @Entry var roundsSidebarPanel = false
}

/// A floating panel's shape: rounded, with a faint edge.
struct FloatingPanelShape: ViewModifier {
    @Environment(\.theme) private var theme
    /// With Increase Contrast the edge draws at full strength.
    @Environment(\.increasesContrast) private var increasesContrast
    let isOn: Bool

    static let cornerRadius: CGFloat = 18

    func body(content: Content) -> some View {
        if isOn {
            content
                .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
                        .strokeBorder(theme[ThemeKey.sidebarBorder].opacity(ContrastStrength.borderOpacity(0.6, increasesContrast: increasesContrast)), lineWidth: 1)
                )
        } else {
            content
        }
    }
}
