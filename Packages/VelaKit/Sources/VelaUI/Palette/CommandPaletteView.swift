// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
#if os(iOS)
import GameController
#endif
import SwiftUI
import VelaCore
import VelaIntelligence
import VelaStore
import VelaTheme

/// The VS Code-style command palette, shown as a top-aligned overlay of the
/// main window while `uiState.commandPalette` is non-nil.
///
/// - `.buffers` (⌘P/⌘K): jump to any conversation; typing `>` switches to
///   commands, and Backspace in the empty field switches back.
/// - `.commands`: run any ``VelaCommand``; recently used ones first. ⇧⌘P
///   and Commands… open Search or Commands' list of them instead
///   (`CommandField`), in the title bar.
/// - `.themes`: pick a theme. Moving the highlight previews it across the
///   app; Return keeps it, Esc (or any other way of closing) reverts.
///
/// Items are prepared once when the palette opens; each keystroke only
/// re-ranks them, and only visible rows are built.
struct CommandPaletteView: View {
    @Environment(AppModel.self) private var app
    @Environment(ThemeStore.self) private var themeStore
    @Environment(UIState.self) private var uiState
    @Environment(IntelligenceServices.self) private var intelligence
    @Environment(AppUpdates.self) private var updates: AppUpdates?
    @Environment(\.theme) private var theme
    @Environment(\.openWindow) private var openWindow
    #if os(macOS)
    @Environment(\.openSettings) private var openSettings
    #else
    private var openSettings: () -> Void { { [uiState] in uiState.showsSettings = true } }
    #endif
    @Environment(\.reducesMotion) private var reduceMotion
    /// With Increase Contrast "No matches" is dimmed less.
    @Environment(\.increasesContrast) private var increasesContrast

    let mode: CommandPaletteMode

    @State private var list: PaletteList
    /// The rows' measured height, for `listHeight`, up to
    /// `contentHeightCap`.
    @State private var contentHeight: CGFloat = 0
    @State private var query = ""
    @State private var items: [PaletteItem] = []
    @State private var rows: [PaletteRow] = []
    @State private var selection = 0
    @State private var hoveredID: String?
    @State private var appeared = false
    @State private var previewTask: Task<Void, Never>?
    @State private var isPreviewingTheme = false
    /// A keyboard was attached as the palette opened (`keyboardAttached`),
    /// or it was opened by its shortcut.
    @State private var openedWithKeyboard: Bool
    /// Opened from the menu bar or by its shortcut, ⌘P or ⌃⌘T
    /// (`MenuInvocation`): a key was pressed, so a keyboard is attached,
    /// whatever GameController says.
    @State private var openedByShortcut: Bool
    @LargeText private var isLargeText

    init(mode: CommandPaletteMode, byShortcut: Bool = false) {
        self.mode = mode
        _list = State(initialValue: Self.list(for: mode))
        _openedWithKeyboard = State(initialValue: byShortcut || Self.keyboardAttached)
        _openedByShortcut = State(initialValue: byShortcut)
    }

    var body: some View {
        ZStack(alignment: .top) {
            // Clicking anywhere outside the panel dismisses it.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
                .accessibilityHidden(true)

            panel
                .frame(maxWidth: PaletteMetrics.width)
                .padding(.horizontal, 16)
                .padding(.top, PaletteMetrics.topInset)
                .opacity(appeared ? 1 : 0)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.98, anchor: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear {
            // Read as it opened (`init`): a palette opened next by touch
            // isn't.
            uiState.commandPaletteByShortcut = false
            reload()
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.1)) { appeared = true }
        }
        .onDisappear(perform: endThemePreview)
    }

    // MARK: Panel

    private var panel: some View {
        let shape = RoundedRectangle(cornerRadius: PaletteMetrics.cornerRadius, style: .continuous)
        return VStack(spacing: 0) {
            searchBar
                .padding(8)
            if !rows.isEmpty || !query.isEmpty {
                Rectangle()
                    .fill(theme[ThemeKey.popoverBorder])
                    .frame(height: 1)
                resultList
            }
        }
        .background(shape.fill(theme[ThemeKey.popoverBackground]))
        .clipShape(shape)
        .overlay(shape.strokeBorder(theme[ThemeKey.popoverBorder], lineWidth: 1))
        .devTag("Command palette", tokens: [ThemeKey.popoverBackground, ThemeKey.popoverForeground, ThemeKey.popoverBorder])
        .shadow(color: shadowColor, radius: 22, y: 10)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isModal)
        // VoiceOver's two-finger scrub closes it, as Esc does.
        .accessibilityAction(.escape) { close() }
    }

    private var shadowColor: Color {
        theme.kind == .dark
            ? theme[ThemeKey.windowBackground].opacity(0.7)
            : theme[ThemeKey.popoverForeground].opacity(0.2)
    }

    private var searchBar: some View {
        // The field, its box and the glyph's column grow with the field's
        // text on iPhone and iPad (`Font.ui`); the Mac's are as they were.
        let fieldHeight = Platform.uiSize(20)
        return HStack(spacing: 8) {
            Image(systemName: glyph)
                .font(.ui(size: 13, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.inputPlaceholder])
                .frame(width: Platform.uiSize(16))
                .accessibilityHidden(true)
            PaletteSearchField(
                text: $query,
                placeholder: placeholder,
                accessibilityLabel: title,
                font: .ui(size: 14),
                textColor: theme.color(ThemeKey.inputForeground).platformColor,
                placeholderColor: theme.color(ThemeKey.inputPlaceholder).platformColor,
                caretColor: theme.color(ThemeKey.accent).platformColor,
                selectionColor: theme.color(ThemeKey.chatSelectionBackground).platformColor,
                onTextChange: queryChanged,
                onKey: handle,
                takesFocus: takesFocus
            )
            .frame(height: fieldHeight)
        }
        .padding(.horizontal, 10)
        .frame(height: fieldHeight + 14)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(theme[ThemeKey.inputBackground])
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(theme[ThemeKey.inputFocusBorder], lineWidth: 1)
        )
    }

    @ViewBuilder
    private var resultList: some View {
        if rows.isEmpty {
            Text(emptyMessage)
                .font(.ui(size: 13))
                .foregroundStyle(theme[ThemeKey.popoverForeground].dimmed(0.6, increasesContrast: increasesContrast))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
        } else {
            let selectedID = rows.indices.contains(selection) ? rows[selection].id : nil
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { row in
                            Button {
                                run(row)
                            } label: {
                                PaletteRowView(row: row, isSelected: row.id == selectedID, isHovered: row.id == hoveredID)
                            }
                            .buttonStyle(.plain)
                            .onHover { hovering in
                                if hovering {
                                    hoveredID = row.id
                                } else if hoveredID == row.id {
                                    hoveredID = nil
                                }
                            }
                            .accessibilityLabel(Self.accessibilityLabel(for: row))
                            .accessibilityAddTraits(row.id == selectedID ? .isSelected : [])
                            .id(row.id)
                        }
                    }
                    .macListName("Results")
                    .padding(PaletteMetrics.listPadding)
                    // Clamped here, as the Activity list's is: a long
                    // list's estimate changes as rows are measured (as it
                    // scrolls, at each text size), and each change drew
                    // the whole palette again. Past the tallest the list
                    // gets, its height doesn't matter.
                    .onGeometryChange(for: CGFloat.self) { min($0.size.height, Self.contentHeightCap) } action: { contentHeight = $0 }
                }
                .scrollIndicators(contentHeight > maxListHeight ? .automatic : .never)
                .frame(height: listHeight)
                .onChange(of: selectedID) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
                .onAppear {
                    if let selectedID, selection > 0 { proxy.scrollTo(selectedID, anchor: .center) }
                }
            }
        }
    }

    /// The rows' height (taller with summaries), up to the most the list
    /// shows before it scrolls. Until the rows are measured, one line each.
    private var listHeight: CGFloat {
        let estimate = CGFloat(rows.count) * PaletteMetrics.rowHeight + PaletteMetrics.listPadding * 2
        return min(contentHeight > 0 ? contentHeight : estimate, maxListHeight)
    }

    private var maxListHeight: CGFloat {
        isLargeText ? PaletteMetrics.largeTextMaxListHeight : PaletteMetrics.maxListHeight
    }

    /// The most of the rows' height `contentHeight` keeps: a point past the
    /// tallest the list gets at any text size.
    private static let contentHeightCap = max(PaletteMetrics.maxListHeight, PaletteMetrics.largeTextMaxListHeight) + 1

    // MARK: Text

    private static func list(for mode: CommandPaletteMode) -> PaletteList {
        switch mode {
        case .buffers: .buffers
        case .commands: .commands
        case .themes: .themes
        case .models: .models
        case .actions: .actions
        }
    }

    /// What a model picked here is for.
    private var modelPurpose: AIModelPickerPurpose? {
        if case .models(let purpose) = mode { purpose } else { nil }
    }

    private var title: String {
        switch list {
        case .buffers: "Go to Conversation"
        case .commands: "Command Palette"
        case .themes: "Select Theme"
        case .actions: actions?.title ?? "Actions"
        case .models:
            switch modelPurpose {
            case .catchUp: "Catch Me Up With"
            case .recap: "Recap With"
            case .defaultModel, nil: "Set Default Model"
            }
        }
    }

    private var glyph: String {
        switch list {
        case .buffers: "magnifyingglass"
        case .commands: "chevron.right"
        case .themes: "paintpalette"
        case .models: "sparkles"
        case .actions: "ellipsis.circle"
        }
    }

    private var placeholder: String {
        switch list {
        case .buffers: "Search conversations by name (type > for commands)"
        case .commands: "Type a command"
        case .themes: "Select Theme (↑↓ to preview)"
        case .actions: "\(actions?.title ?? "Actions"): type to search"
        case .models:
            switch modelPurpose {
            case .catchUp: "Catch Me Up with a model"
            case .recap: "Write the Recap with a model"
            case .defaultModel, nil: "Default model for Catch Me Up and Recap"
            }
        }
    }

    private var emptyMessage: String {
        switch list {
        case .buffers: "No matching conversations"
        case .commands: "No matching commands"
        case .themes: "No matching themes"
        case .models: "No matching models"
        case .actions: "No matching actions"
        }
    }

    /// What VoiceOver reads for a row: a command's name, then what it
    /// does, its note, whether it's on, and its shortcut.
    static func accessibilityLabel(for row: PaletteRow) -> String {
        switch row.item.payload {
        case .buffer(let buffer, let session):
            var parts = [row.item.label.text]
            switch buffer.kind {
            case .server: parts.append("network console")
            case .channel: parts.append("channel on \(session.displayName)")
            case .query: parts.append("conversation on \(session.displayName)")
            }
            if buffer.highlightCount > 0 { parts.append(UnreadBadge.accessibilityLabel(count: buffer.highlightCount, isHighlight: true)) }
            if buffer.unreadCount > 0, !buffer.isMuted { parts.append("\(buffer.unreadCount) unread") }
            if row.item.isCurrent { parts.append("current") }
            return parts.joined(separator: ", ")
        case .command(let command):
            var parts = [command.paletteTitle]
            if let summary = command.summary { parts.append(summary) }
            if let detail = command.detail { parts.append(detail) }
            if command.isChecked == true { parts.append("on") }
            if let shortcut = command.shortcut { parts.append(ShortcutGlyphs.spoken(shortcut)) }
            return parts.joined(separator: ", ")
        case .theme(let info):
            var parts = [info.name, info.kind == .dark ? "dark theme" : "light theme"]
            if row.item.isCurrent { parts.append("current") }
            return parts.joined(separator: ", ")
        case .model(let model):
            var parts = [model.title, row.item.detail ?? ""]
            if model.isRecommended { parts.append("recommended") }
            if row.item.isCurrent { parts.append("current") }
            return parts.filter { !$0.isEmpty }.joined(separator: ", ")
        case .action(let action):
            return [action.title, action.detail ?? "", action.isChecked == true ? "current" : ""]
                .filter { !$0.isEmpty }.joined(separator: ", ")
        }
    }

    // MARK: Data

    /// Prepares the items for the current list and ranks them.
    private func reload() {
        switch list {
        case .buffers:
            items = PaletteSource.bufferItems(app: app, history: PaletteHistory.shared.bufferIDs)
        case .commands:
            let catalog = VelaCommandCatalog(VelaCommandContext(
                app: app, themeStore: themeStore, uiState: uiState,
                openWindow: openWindow, openSettings: openSettings,
                intelligence: intelligence, updates: updates
            ))
            items = PaletteSource.commandItems(catalog.all, history: PaletteHistory.shared.commandIDs)
        case .themes:
            items = PaletteSource.themeItems(themeStore.themes, currentID: themeStore.currentInfo?.id)
        case .models:
            let models = intelligence.models
            items = PaletteSource.modelItems(models.menuSections(), current: currentModel, appleAvailable: models.isAppleAvailable)
        case .actions:
            items = actions.map(PaletteSource.actionItems) ?? []
        }
        rerank()
    }

    private func rerank() {
        rows = PaletteRanker.rows(for: items, query: query, list: list)
        selection = PaletteRanker.initialSelection(in: rows, list: list, query: query)
        selectionChanged()
    }

    private func queryChanged(_ newValue: String) {
        // VS Code: `>` in Quick Open turns it into the command palette.
        if list == .buffers, newValue.hasPrefix(">") {
            list = .commands
            query = String(newValue.dropFirst())
            reload()
            return
        }
        rerank()
    }

    // MARK: Keys

    private func handle(_ key: PaletteKey) -> Bool {
        switch key {
        case .up: move(by: -1, wrapping: true)
        case .down: move(by: 1, wrapping: true)
        case .pageUp: move(by: -(PaletteMetrics.maxVisibleRows - 1), wrapping: false)
        case .pageDown: move(by: PaletteMetrics.maxVisibleRows - 1, wrapping: false)
        case .submit:
            if rows.indices.contains(selection) { run(rows[selection]) }
        case .cancel:
            close()
        case .deleteBackwardWhenEmpty:
            guard list == .commands, mode != .themes else { return false }
            list = .buffers
            reload()
        case .left, .right:
            // The caret moves.
            return false
        case .tab:
            // Focus stays in the palette.
            break
        }
        return true
    }

    private func move(by delta: Int, wrapping: Bool) {
        guard !rows.isEmpty else { return }
        let count = rows.count
        let target = selection + delta
        selection = wrapping ? (target % count + count) % count : min(count - 1, max(0, target))
        selectionChanged()
    }

    private func selectionChanged() {
        guard rows.indices.contains(selection) else { return }
        let row = rows[selection]
        if case .theme(let info) = row.item.payload {
            scheduleThemePreview(info)
        }
        if Platform.isVoiceOverRunning {
            AccessibilityNotification.Announcement(Self.accessibilityLabel(for: row)).post()
        }
    }

    // MARK: Actions

    private func run(_ row: PaletteRow) {
        switch row.item.payload {
        case .buffer(let buffer, _):
            close()
            app.select(bufferID: buffer.id)
        case .command(let command):
            PaletteHistory.shared.recordCommand(command.id)
            close()
            // After the palette is gone, so commands that open sheets, panels
            // or the palette itself start from a clean state.
            DispatchQueue.main.async { command.perform() }
        case .theme(let info):
            previewTask?.cancel()
            ThemeFileActions.select(info, settings: app.settings, systemAppearance: themeStore.systemAppearance, isDaytime: themeStore.isDaytime)
            close()
        case .model(let model):
            close()
            choose(model.choice)
        case .action(let action):
            close()
            // Once the focus is back where the list came from.
            DispatchQueue.main.async { action.perform() }
        }
    }

    /// iPhone and iPad: the search field takes the keyboard with one
    /// attached as the palette opens (as the message box does), or opened
    /// by its shortcut, and always for a message's actions, which only a
    /// key opens. Without one, the on-screen keyboard would come up over
    /// the list unasked. (The Mac's always does.)
    private var takesFocus: Bool {
        actions != nil || openedWithKeyboard
    }

    /// A hardware keyboard is attached: always on the Mac.
    private static var keyboardAttached: Bool {
        #if os(iOS)
        GCKeyboard.coalesced != nil
        #else
        true
        #endif
    }

    /// The things to do, in actions mode.
    private var actions: PaletteActions? {
        if case .actions(let actions) = mode { actions } else { nil }
    }

    /// The model checked in the list: the default, or the one the feature uses.
    private var currentModel: AIModelChoice? {
        let settings = intelligence.models.modelSettings
        switch modelPurpose {
        case .defaultModel: return settings.defaultModel
        case .catchUp: return settings.choice(for: .catchUp)
        case .recap: return settings.choice(for: .recap)
        case nil: return nil
        }
    }

    /// Uses the model picked: as the default, or for one Catch Me Up card
    /// or one Recap (which ask for consent first if the provider needs it).
    private func choose(_ choice: AIModelChoice) {
        switch modelPurpose {
        case .defaultModel:
            if choice == .automatic {
                app.settings.reset(.intelligenceModel)
            } else {
                app.settings[.intelligenceModel] = choice.settingValue
            }
        case .catchUp(let bufferID):
            guard let session = app.session(for: bufferID.networkID), let buffer = session.buffer(id: bufferID) else { return }
            CatchUpActions.open(buffer, session: session, app: app, store: intelligence.catchUp, model: choice)
        case .recap(let scope):
            var scope = scope
            scope.output = .summary
            RecapActions.open(RecapWindowValue(scope: scope, model: choice), openWindow: openWindow)
        case nil:
            break
        }
    }

    /// Closes the palette and puts the focus back: in the message box, or
    /// where a list of actions came from.
    ///
    /// On iPhone and iPad the message box gets it back only when the
    /// palette opened with a keyboard attached, or by its shortcut, and so
    /// took the keys itself. Opened by touch, the palette leaves it where it
    /// is: the on-screen keyboard its field brought up goes away with it,
    /// rather than staying up for the message box after every command.
    /// (Read as the palette opens: by the time it closes, keys typed in its
    /// field count as a keyboard attached in the Simulator.) Opened by its
    /// shortcut, the message box takes them as for something to type, as
    /// Search or Commands' does: a plain request waits for GameController
    /// to report a keyboard. A command that's for typing, such as Focus
    /// Message Box, asks for the keyboard itself.
    private func close() {
        endThemePreview()
        uiState.commandPalette = nil
        if let actions, actions.returnsFocusTo != .messageBox {
            uiState.focus(actions.returnsFocusTo)
        } else if openedWithKeyboard {
            uiState.focusInput(forTyping: openedByShortcut)
        }
    }

    // MARK: Theme preview

    /// Previews `info` app-wide by pointing the theme store at it without
    /// touching settings.json. Debounced so holding an arrow key doesn't
    /// re-theme the whole window for every row it passes.
    private func scheduleThemePreview(_ info: ThemeInfo) {
        previewTask?.cancel()
        guard info.id != themeStore.currentInfo?.id || isPreviewingTheme else { return }
        previewTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return }
            var preview = ThemeSettings(settings: app.settings)
            // The theme itself, as it is: no switching, no high-contrast
            // stand-in.
            preview.switching = .fixed
            preview.highContrast = .never
            preview.themeName = info.id
            isPreviewingTheme = true
            themeStore.settings = preview
        }
    }

    /// Back to what settings.json says: the original theme after Esc, the
    /// chosen one after Return.
    private func endThemePreview() {
        previewTask?.cancel()
        previewTask = nil
        guard isPreviewingTheme else { return }
        isPreviewingTheme = false
        themeStore.settings = ThemeSettings(settings: app.settings)
    }
}
