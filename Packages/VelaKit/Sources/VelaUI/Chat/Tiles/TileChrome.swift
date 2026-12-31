// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

// How the active tile stands out (`navigation.activeTile`), what a tile is
// to VoiceOver, the folded tiles' menu, and the marks beside tiled
// conversations in the sidebar and Go to Conversation.
//
// Performance: only what's here reads which tile is active (through
// `TileContext`), so switching tiles runs these small bodies and the
// headers, never a message list's.

// MARK: - The active tile

/// A tile header's colors and title weight. With several tiles and the
/// header look (`navigation.activeTile = header`), the active tile's header
/// takes the selection color with a bold title, and the others' titles go
/// to the secondary color; otherwise every header is as it always was.
struct TileHeaderLook: Equatable {
    var backgroundKey = ThemeKey.titleBarBackground
    var borderKey = ThemeKey.titleBarBorder
    var titleKey = ThemeKey.titleBarForeground
    var titleWeight: Font.Weight = .semibold

    init(context: TileContext, style: ActiveTileStyle) {
        guard context.isTiled, !context.isFolded, style == .header else { return }
        if context.isActive {
            backgroundKey = ThemeKey.sidebarActiveBackground
            borderKey = ThemeKey.accent
            titleWeight = .bold
        } else {
            titleKey = ThemeKey.titleBarSecondaryForeground
            titleWeight = .regular
        }
    }
}

extension View {
    /// With several tiles and the border look (`navigation.activeTile =
    /// border`): an accent frame around the active tile, 2 points (3 with
    /// Increase Contrast).
    func activeTileFrame() -> some View {
        overlay { ActiveTileFrame() }
    }

    /// With several tiles and the message box look (`navigation.activeTile =
    /// messageBox`, the default): the active tile's message box shows its
    /// while-typing highlight whatever `appearance.messageBoxBorder` says,
    /// in `input.focusBorder`, 2 points (3 with Increase Contrast).
    func activeTileMessageBoxHighlight(cornerRadius: CGFloat) -> some View {
        overlay { ActiveTileMessageBoxHighlight(cornerRadius: cornerRadius) }
    }
}

private struct ActiveTileFrame: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.tileContext) private var tileContext
    @Environment(\.tileID) private var tileID
    @Environment(\.tileLaidOutFrame) private var laidOutFrame
    @Environment(\.increasesContrast) private var increasesContrast
    @Environment(\.tilePanelRadius) private var radius

    var body: some View {
        if tileContext.isTiled, !tileContext.isFolded, tileContext.isActive, app.settings[.navigationActiveTile] == .border {
            // While a divider is dragged, around the tile where the drag
            // has it, so the edge that moves is drawn where it's going.
            let frames = tileID.flatMap { uiState.tileFractions.dragFrames(of: $0, laidOut: laidOutFrame) }
            TileFrameOutline(cornerRadius: radius, frames: frames)
                .strokeBorder(theme[ThemeKey.accent], lineWidth: ContrastStrength.lineWidth(2, increasesContrast: increasesContrast))
                .allowsHitTesting(false)
                .tileDecoration()
        }
    }
}

private struct ActiveTileMessageBoxHighlight: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(\.tileContext) private var tileContext
    @Environment(\.increasesContrast) private var increasesContrast
    let cornerRadius: CGFloat

    var body: some View {
        if tileContext.isTiled, !tileContext.isFolded, tileContext.isActive, app.settings[.navigationActiveTile] == .messageBox {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(theme[ThemeKey.inputFocusBorder], lineWidth: ContrastStrength.lineWidth(2, increasesContrast: increasesContrast))
                .tileDragStretched()
                .allowsHitTesting(false)
                .tileDecoration()
        }
    }
}

private extension View {
    /// Drawn only, never an accessibility element, in any tree: with
    /// `.accessibilityHidden(true)`, the iOS UI tests (and their audit)
    /// still listed the active tile's message box highlight, as an element
    /// with no description.
    func tileDecoration() -> some View {
        accessibilityRepresentation { EmptyView() }
    }
}

// MARK: - VoiceOver

/// A tile, to VoiceOver: a group named for its conversation ("#vela,
/// Libera.Chat"), "Tile 2 of 4", selected when it's the active one.
/// Nothing changes for the window's one tile.
///
/// The group comes and goes with tiling, so the first split (and closing
/// down to one tile) makes the remaining tile's views, its list among
/// them, anew: it opens at its newest lines. Keeping it would put a group
/// around the window's one conversation for everyone.
struct TileAccessibility: ViewModifier {
    @Environment(\.tileContext) private var tileContext
    let buffer: BufferModel?
    let session: NetworkSession?

    func body(content: Content) -> some View {
        if tileContext.isTiled {
            content
                // Folded to its header with the keyboard up, the tile is
                // its header's one button (`FoldedTileButton`), beside it:
                // nothing in it is reached, nor left where it was.
                .accessibilityElement(children: tileContext.isFoldedToHeader ? .ignore : .contain)
                .accessibilityLabel(Self.label(name: name, place: place, isActive: tileContext.isActive))
                .accessibilityValue(place)
                .accessibilityAddTraits(tileContext.isActive ? .isSelected : [])
                .accessibilityHidden(true, isEnabled: tileContext.isFoldedToHeader)
                .tileDragAccessibilityFrame()
        } else {
            content
        }
    }

    /// "#vela, Libera.Chat", or "Empty tile".
    private var name: String {
        guard let buffer, let session else { return "Empty tile" }
        return "\(BufferTitle.title(for: buffer, in: session)), \(session.displayName)"
    }

    /// "Tile 2 of 4", and whether the others are folded away.
    private var place: String {
        tileContext.isFolded ? "\(tileContext.placeDescription), the others folded away" : tileContext.placeDescription
    }

    /// What VoiceOver says for the tile. On the Mac a group carries only
    /// its label (not a value or the selected trait), so the place and
    /// "selected" go in it: "#vela, Libera.Chat, Tile 2 of 4, selected".
    static func label(name: String, place: String, isActive: Bool) -> String {
        #if os(macOS)
        [name, place, isActive ? "selected" : nil].compactMap { $0 }.joined(separator: ", ")
        #else
        name
        #endif
    }
}

// MARK: - The tile's menu (iPad)

#if os(iOS)
/// In each tile's header on iPad and iPhone, beside its other buttons: the
/// tile's menu (close it, split it, move it, arrange the tiles), the one its
/// header's touch and hold opens, for a finger that doesn't know to hold.
/// The Mac has the menu bar and a right-click for it.
struct TileMenuButton: View {
    @Environment(\.theme) private var theme
    let tile: TileID
    @State private var hovering = false

    var body: some View {
        Menu {
            TileMenuItems(tile: tile, arrangements: true)
        } label: {
            // As the header's other buttons are (`IconButton`).
            Image(systemName: "square.split.2x2")
                .font(.ui(size: 13, upTo: 24, weight: .medium))
                .frame(width: 44, height: 44)
                .foregroundStyle(theme[ThemeKey.titleBarSecondaryForeground])
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(hovering ? theme[ThemeKey.chatHoverBackground] : .clear)
                )
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .help("Tile")
        .accessibilityShowsLargeContentViewer {
            Label("Tile", systemImage: "square.split.2x2")
        }
        .accessibilityLabel("Tile")
        // An iPhone's tiles follow the screen's shape: no arrangements.
        .accessibilityHint(TilingFeature.tilesFollowShape
            ? "Closes, splits or moves this tile." : "Closes, splits or moves this tile, or arranges the tiles.")
        .accessibilityIdentifier("tile-menu")
        .onHover { hovering = $0 }
    }
}
#endif

// MARK: - Folded

/// In the header of the one tile shown when the tiles don't fit: which of
/// how many it is ("2 of 4", with the tiles' glyph), and a menu of the
/// others. ⌘[ and ⌘] go round them too.
///
/// The others are out of sight, so their new lines count as unread: a dot
/// after "2 of 4" says one has some, a bold "@" in the mention color that
/// one mentions you (`HiddenTilesSignView`). VoiceOver hears which, and
/// how many: "Tiles, 2 of 4, #swift: 1 mention, 3 unread".
struct FoldedTilesButton: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(\.tileContext) private var tileContext

    var body: some View {
        let place = "\(tileContext.index + 1) of \(tileContext.count)"
        let hidden = HiddenTilesUnread(app: app)
        Menu {
            if let group = app.tileGroup {
                ForEach(Array(group.layout.tiles.enumerated()), id: \.element.id) { index, tile in
                    Toggle(isOn: Binding(get: { tile.id == group.layout.activeTileID }, set: { _ in app.activateTile(tile.id) })) {
                        Text(TileNames.name(of: tile, in: app))
                    }
                    .keyboardShortcut(index < 6 ? KeyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command) : nil)
                }
                Divider()
                Button("Untile") { app.untile() }
            }
        } label: {
            // Capped as the header's buttons are (`IconButton`), so at the
            // accessibility sizes the conversation's name beside it keeps
            // its room (on iPhone, where the tiles fold at those sizes, it
            // was down to "#"); a touch and hold shows it large instead.
            HStack(spacing: 4) {
                Image(systemName: "square.split.2x2")
                    .font(.ui(size: 11, upTo: 20, weight: .medium))
                Text(place)
                    .font(.ui(size: 11, upTo: 20, weight: .medium).monospacedDigit())
                HiddenTilesSignView(sign: hidden.sign)
            }
            .foregroundStyle(theme[ThemeKey.titleBarSecondaryForeground])
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().strokeBorder(theme[ThemeKey.titleBarBorder]))
            .contentShape(Capsule())
            #if os(macOS)
            // The Mac's menu button takes its label's elements as its own
            // (the glyph and "2 of 4", unnamed): one, named here.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.label(place: place, hidden: hidden))
            #endif
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .fixedSize()
        .help("The tiles don't fit the window: this is \(place). ⌘[ and ⌘] go to the others.")
        #if os(iOS)
        .accessibilityShowsLargeContentViewer {
            Label("Tiles, \(place)", systemImage: "square.split.2x2")
        }
        #endif
        .accessibilityLabel(Self.label(place: place, hidden: hidden))
        .accessibilityValue(Self.value(hidden: hidden))
        .accessibilityHint("The tiles don't fit the window, so one shows at a time. Opens a menu of the others.")
        .pressOpensMenu(identifier: "folded-tiles-menu")
    }

    /// What VoiceOver says for the control: "Tiles, 1 of 2", then what's
    /// new in the others, "#swift: 1 mention, 3 unread", as its value. On
    /// the Mac both go in its label, as a tile's place does
    /// (`TileAccessibility.label`), so a menu button reads them too.
    static func label(place: String, hidden: HiddenTilesUnread) -> String {
        #if os(macOS)
        ["Tiles, \(place)", hidden.spoken].filter { !$0.isEmpty }.joined(separator: ", ")
        #else
        "Tiles, \(place)"
        #endif
    }

    static func value(hidden: HiddenTilesUnread) -> String {
        #if os(macOS)
        ""
        #else
        hidden.spoken
        #endif
    }
}

/// What tiles are called in menus and to VoiceOver.
enum TileNames {
    /// "#vela", "marisol", "Libera.Chat" for a console, or "Empty Tile".
    @MainActor
    static func name(of tile: Tile, in app: AppModel) -> String {
        guard let id = tile.bufferID, let session = app.session(for: id.networkID), let buffer = session.buffer(id: id) else {
            return "Empty Tile"
        }
        return BufferTitle.title(for: buffer, in: session)
    }
}

// MARK: - Marks

/// Beside a tiled conversation in the sidebar and Go to Conversation: the
/// tiles' glyph and, while the tiles are on screen, the shortcut to its
/// tile ("⌘2"), in secondary text with even digits. VoiceOver hears "In
/// tile 2, Command 2" in the row's value (``TileMarkView/spoken(_:)``).
///
/// Never wrapped or cut: the conversation's name beside it gives way. At
/// the accessibility text sizes (iPhone and iPad), the glyph alone, so the
/// name keeps what room the row has.
struct TileMarkView: View {
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let mark: TileMark
    var foregroundKey = ThemeKey.sidebarSecondaryForeground
    var fontSize: CGFloat = 11

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "square.split.2x2")
                .font(.system(size: fontSize, weight: .regular))
            if mark.isShown, mark.number <= 6, !dynamicTypeSize.isAccessibilitySize {
                Text("⌘\(mark.number)")
                    .font(.system(size: fontSize, weight: .regular).monospacedDigit())
            }
        }
        .fixedSize()
        .foregroundStyle(theme[foregroundKey])
        .accessibilityHidden(true)
    }

    /// For VoiceOver: "In tile 2, Command 2", or "In a tile" while the
    /// tiles are parked.
    static func spoken(_ mark: TileMark) -> String {
        guard mark.isShown else { return "In a tile" }
        return mark.number <= 6 ? "In tile \(mark.number), Command \(mark.number)" : "In tile \(mark.number)"
    }
}
