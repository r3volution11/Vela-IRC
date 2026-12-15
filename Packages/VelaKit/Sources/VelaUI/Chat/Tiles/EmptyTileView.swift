// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaTheme

/// A tile with nothing in it yet (Split Right and Split Down make one):
/// Go to Conversation, right in the tile. "Choose a Conversation", a search
/// field with the keyboard in it, and your recent conversations below (the
/// ones not already in a tile). ↑ and ↓ pick one, Return opens it in this
/// tile, and × (or Esc in the field with nothing typed) closes the tile.
struct EmptyTileView: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.tileContext) private var tileContext
    @Environment(\.increasesContrast) private var increasesContrast
    let tile: Tile

    @State private var query = ""
    @State private var selection = 0
    @State private var hovered: String?
    @FocusState private var isFieldFocused: Bool

    /// The most conversations listed.
    static let rowLimit = 8

    var body: some View {
        let rows = self.rows
        VStack(spacing: 0) {
            Text("Choose a Conversation")
                .font(.ui(size: 15, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.titleBarForeground])
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 12)
            field(rows)
            VStack(spacing: 2) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    PaletteRowView(row: row, isSelected: index == selection, isHovered: hovered == row.id)
                        .onHover { hovered = $0 ? row.id : (hovered == row.id ? nil : hovered) }
                        .onTapGesture { open(row) }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(index == selection ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { open(row) }
                }
            }
            .padding(.top, 8)
            if rows.isEmpty {
                Text(query.isEmpty ? "Every conversation is in a tile already." : "No conversation matches.")
                    .font(.ui(size: 12))
                    .foregroundStyle(theme[ThemeKey.titleBarSecondaryForeground])
                    .padding(.top, 12)
            } else {
                Text("Return opens it in this tile")
                    .font(.ui(size: 11))
                    .foregroundStyle(theme[ThemeKey.titleBarSecondaryForeground])
                    .padding(.top, 12)
            }
        }
        .frame(maxWidth: 380)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            IconButton(systemImage: "xmark", help: "Close Tile") { app.closeTile(tile.id) }
                .padding(12)
        }
        .devTag("Empty tile", tokens: [ThemeKey.chatBackground, ThemeKey.titleBarForeground, ThemeKey.inputBackground, ThemeKey.inputFocusBorder])
        // The tile's own requests (Split, ⌘L, F6) put the keyboard in its field.
        .onChange(of: uiState.requests(for: tile.id).focus, initial: false) { _, _ in isFieldFocused = true }
        .onAppear { if tileContext.isActive { isFieldFocused = true } }
        .onChange(of: query) { _, _ in selection = 0 }
        .onChange(of: isFieldFocused) { _, focused in
            uiState.setFocused(.messageBox, focused, tile: tile.id)
            if focused, app.activeTileID != tile.id { app.activateTile(tile.id) }
        }
    }

    private func field(_ rows: [PaletteRow]) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.ui(size: 13))
                .foregroundStyle(theme[ThemeKey.inputPlaceholder])
                .accessibilityHidden(true)
            TextField(
                "Search conversations by name",
                text: $query,
                prompt: Text("Search conversations by name").foregroundStyle(theme[ThemeKey.inputPlaceholder])
            )
            .textFieldStyle(.plain)
            .font(.ui(size: 13))
            .foregroundStyle(theme[ThemeKey.inputForeground])
            .focused($isFieldFocused)
            .onSubmit {
                if rows.indices.contains(selection) { open(rows[selection]) }
            }
            .onKeyPress(keys: [.upArrow, .downArrow, .escape]) { press in
                switch press.key {
                case .upArrow:
                    selection = max(0, selection - 1)
                case .downArrow:
                    selection = min(max(0, rows.count - 1), selection + 1)
                default:
                    guard query.isEmpty else {
                        query = ""
                        return .handled
                    }
                    app.closeTile(tile.id)
                }
                return .handled
            }
            .accessibilityLabel("Choose a conversation for this tile")
        }
        .padding(.horizontal, 11)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme[ThemeKey.inputBackground]))
        .overlay {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(
                    isFieldFocused ? theme[ThemeKey.inputFocusBorder] : theme[ThemeKey.inputBorder],
                    lineWidth: ContrastStrength.lineWidth(isFieldFocused ? 1.5 : 1, increasesContrast: increasesContrast)
                )
        }
    }

    /// Recent conversations first, or what matches the search, leaving out
    /// the ones in tiles.
    private var rows: [PaletteRow] {
        let items = PaletteSource.bufferItems(app: app, history: PaletteHistory.shared.bufferIDs).filter { item in
            guard case .buffer(let buffer, _) = item.payload else { return false }
            return !app.isTiled(buffer.id)
        }
        return Array(PaletteRanker.rows(for: items, query: query, list: .buffers).prefix(Self.rowLimit))
    }

    private func open(_ row: PaletteRow) {
        guard case .buffer(let buffer, _) = row.item.payload else { return }
        // The field lets go of the keyboard first: a message box appearing
        // doesn't take it from another text field.
        isFieldFocused = false
        app.show(buffer, inTile: tile.id)
        let id = tile.id
        // Once its message box is there.
        DispatchQueue.main.async { [uiState] in uiState.focusInput(tile: id) }
    }
}
