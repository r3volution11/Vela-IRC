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
import VelaIntelligence
import VelaIntents
import VelaStore
import VelaTheme

// Search or Commands' views (`CommandField`): the field in the title bar,
// the magnifying glass in its place, and what opens from either.

/// The field's size, and its room in the title bar.
enum CommandFieldMetrics {
    #if os(macOS)
    /// Wide enough for the placeholder to read whole beside the glass and
    /// the shortcut ("Search or type > for commands", ⇧⌘F), between 240
    /// and 320 points: measured once, as the Mac's text has one size.
    @MainActor static let width: CGFloat = {
        let text = (CommandField.placeholder as NSString).size(withAttributes: [.font: PlatformFont.ui(size: fontSize)]).width
        let key = (CommandField.keyHint as NSString).size(withAttributes: [.font: PlatformFont.ui(size: keyFontSize, weight: .medium)]).width
        // Padding, the glass's column and the gaps either side of the text,
        // and the key's own padding.
        let chrome: CGFloat = 10 + glassWidth + 6 + 6 + 10 + 10
        return min(320, max(240, (chrome + text + key).rounded(.up)))
    }()
    /// The magnifying glass's column.
    static let glassWidth: CGFloat = 15
    /// The pointer's whole height in the title bar takes clicks.
    static let hitHeight: CGFloat = 28
    /// The title bar's buttons beside it, each with the gap after it.
    static let buttonWidth: CGFloat = 28
    #else
    static let width: CGFloat = 260
    /// A finger's.
    static let hitHeight: CGFloat = 44
    static let buttonWidth: CGFloat = 46
    #endif
    /// Between the field and the title bar's first button.
    static let trailingGap: CGFloat = 6
    /// Between the field and its results.
    static let dropGap: CGFloat = 6
    /// The least room kept between the results and the window's edges.
    static let edgeMargin: CGFloat = 12
    /// The narrowest the conversation's name and topic get beside the
    /// field: any narrower, and a magnifying glass takes its place.
    static let minimumTitleWidth: CGFloat = 140
    /// Its text's size, in the Mac's points (`Font.ui`).
    static let fontSize: CGFloat = 12.5
    /// The shortcut's (⇧⌘F, on the Mac).
    static let keyFontSize: CGFloat = 10.5

    /// The field's height: 24 points on the Mac, and on iPhone and iPad
    /// tall enough for its text at the text size.
    @MainActor
    static var height: CGFloat {
        #if os(macOS)
        24
        #else
        max(32, (Platform.uiSize(fontSize) + 16).rounded())
        #endif
    }

    /// Whether a title bar `width` wide has room for the field, beside
    /// `reserved` points of padding and buttons, with the conversation's
    /// name and topic getting at least `minimumTitleWidth` (times `scale`,
    /// the text size on iPhone and iPad).
    @MainActor
    static func hasRoom(width: CGFloat, reserved: CGFloat, scale: CGFloat = 1) -> Bool {
        hasRoom(width: width, reserved: reserved, field: Self.width, scale: scale)
    }

    /// `hasRoom(width:reserved:scale:)` for a field `field` points wide.
    static func hasRoom(width: CGFloat, reserved: CGFloat, field: CGFloat, scale: CGFloat = 1) -> Bool {
        width - reserved - field - trailingGap >= minimumTitleWidth * scale
    }

    /// Where the results go under the field at `field` (in the window's
    /// coordinates): their right edge under the field's, as wide as the
    /// palette where the window has room (never narrower than the field),
    /// kept `edgeMargin` from the window's left edge.
    static func dropFrame(under field: CGRect, maxWidth: CGFloat = PaletteMetrics.width) -> CGRect {
        let width = max(field.width, min(maxWidth, field.maxX - edgeMargin))
        let x = max(min(edgeMargin, field.minX), field.maxX - width)
        return CGRect(x: x, y: field.maxY + dropGap, width: field.maxX - x, height: 0)
    }
}

/// How the title bar offers Search or Commands.
enum HeaderSearchStyle: Equatable {
    /// The field, with room for it (the Mac, a full-screen iPad).
    case field
    /// A magnifying glass: short of room, at the accessibility text sizes,
    /// and beside tabs in the title bar.
    case magnifier
}

/// Where the title bar's field is, for its results to drop down from it.
/// Nil with no field on screen: the results open in a panel at the top of
/// the window, with a field of their own.
struct CommandFieldAnchorKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

// MARK: - The field's look

/// The field's capsule: a magnifying glass, what's typed (or the
/// placeholder) and, on the Mac, its shortcut (⇧⌘F). Drawn at rest in the
/// title bar (`CommandFieldBar`), and with the text field in it in front
/// of that while it's open.
///
/// A circular capsule: the default, continuous one has flat ends at this
/// height, which read as a bar at each end of the focus ring.
struct CommandFieldCapsule<Content: View>: View {
    @Environment(\.theme) private var theme
    /// With Increase Contrast the border is thicker, at rest and focused.
    @Environment(\.increasesContrast) private var increasesContrast
    /// Outlined in the focus color while it's open.
    let isFocused: Bool
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.ui(size: 12, upTo: 20, weight: .medium))
                .foregroundStyle(theme[ThemeKey.titleBarSearchPlaceholder])
                #if os(macOS)
                .frame(width: CommandFieldMetrics.glassWidth)
                #endif
                .accessibilityHidden(true)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
            #if os(macOS)
            // Its shortcut, on the Mac. iPhone and iPad have it too (with a
            // keyboard), but their field is drawn as approved, without it.
            Text(CommandField.keyHint)
                .font(.ui(size: CommandFieldMetrics.keyFontSize, upTo: 16, weight: .medium))
                .foregroundStyle(theme[ThemeKey.titleBarSearchPlaceholder])
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(theme[ThemeKey.titleBarSearchBorder], lineWidth: 1)
                )
                .fixedSize()
                .accessibilityHidden(true)
            #endif
        }
        .padding(.horizontal, 10)
        .frame(width: CommandFieldMetrics.width, height: CommandFieldMetrics.height)
        .background(Capsule(style: .circular).fill(theme[ThemeKey.titleBarSearchBackground]))
        .overlay(
            Capsule(style: .circular).strokeBorder(
                theme[isFocused ? ThemeKey.focusBorder : ThemeKey.titleBarSearchBorder],
                lineWidth: (isFocused ? 1.5 : 1) + (increasesContrast ? 0.5 : 0)
            )
        )
        .devTag(
            "Search or Commands field",
            tokens: [
                ThemeKey.titleBarSearchBackground, ThemeKey.titleBarSearchForeground, ThemeKey.titleBarSearchPlaceholder,
                isFocused ? ThemeKey.focusBorder : ThemeKey.titleBarSearchBorder,
            ]
        )
    }
}

/// The field in the title bar, at the start of its buttons: clicking or
/// tapping it opens it for typing. While it's open, the field you type in
/// is drawn in front of it, in the same place (`CommandFieldOverlay`), with
/// its results, so VoiceOver finds both together.
///
/// Open, it draws what the field in front shows (the text, the focus
/// ring), not nothing: iPadOS's context menus (Commands… from the
/// conversation's name) leave a live copy of the title bar over the window
/// as they go away, for half a second, and a blank where the field is read
/// as a glitch. Only this small view follows the typing; the title bar
/// around it doesn't.
struct CommandFieldBar: View {
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme

    var body: some View {
        let model = uiState.commandField
        let text = model?.text ?? ""
        Button {
            CommandField.open(.messages, uiState: uiState, wantsKeyboard: true)
        } label: {
            CommandFieldCapsule(isFocused: model != nil) {
                Text(text.isEmpty ? CommandField.placeholder : text)
                    .font(.ui(size: CommandFieldMetrics.fontSize))
                    .foregroundStyle(theme[text.isEmpty ? ThemeKey.titleBarSearchPlaceholder : ThemeKey.titleBarSearchForeground])
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .anchorPreference(key: CommandFieldAnchorKey.self, value: .bounds) { $0 }
            .frame(minHeight: CommandFieldMetrics.hitHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(CommandField.help)
        .accessibilityLabel(CommandField.accessibilityLabel)
        .accessibilityHint(CommandField.accessibilityHint)
        .accessibilityAddTraits(.isSearchField)
        .accessibilityRemoveTraits(.isButton)
        // The open field in front of it is the one to type in. (With
        // `isEnabled`: an `.accessibilityHidden(false)` would put it back
        // in the tree UI tests and Apple's audit read, behind the palette.)
        .accessibilityHidden(true, isEnabled: model != nil)
        .padding(.trailing, CommandFieldMetrics.trailingGap)
    }
}

/// The magnifying glass in the field's place: on iPhone, in a narrow iPad
/// window, at the accessibility text sizes and where the title bar is short
/// of room. It opens the same list, with a field at its top.
struct CommandFieldMagnifier: View {
    @Environment(UIState.self) private var uiState

    var body: some View {
        IconButton(
            systemImage: "magnifyingglass",
            help: CommandField.help,
            accessibilityLabel: CommandField.accessibilityLabel
        ) {
            CommandField.open(.messages, uiState: uiState, wantsKeyboard: true)
        }
        .accessibilityHint(CommandField.accessibilityHint)
    }
}

// MARK: - Open

/// Shows the field's results while it's open: dropping down from the title
/// bar's field when there's one (`anchor`), otherwise in a panel at the top
/// of the window with a field of its own. Reads only whether it's open, so
/// the window around it isn't drawn again as you type.
struct CommandFieldHost: View {
    @Environment(UIState.self) private var uiState
    let anchor: Anchor<CGRect>?

    var body: some View {
        if uiState.commandPalette == nil, let model = uiState.commandField {
            CommandFieldOverlay(model: model, fieldAnchor: anchor)
                .id(model.id)
        }
    }
}

extension View {
    /// Search or Commands over the window, below the command palette:
    /// `MainWindowView` and `MobileRootView`.
    func commandFieldOverlay() -> some View {
        overlayPreferenceValue(CommandFieldAnchorKey.self, alignment: .topLeading) { anchor in
            CommandFieldHost(anchor: anchor)
        }
    }
}

/// The field you type in, and what it finds: messages, or with ">" first,
/// commands and settings. Typing reaches only this view and its rows.
struct CommandFieldOverlay: View {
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

    let model: CommandFieldModel
    /// The title bar's field, if there's one on screen.
    let fieldAnchor: Anchor<CGRect>?

    @State private var appeared = false
    /// The card's field and its line above the list, as laid out: the
    /// line wraps at bigger text sizes, and the list gets what's left.
    @State private var chromeHeight: CGFloat = 0
    /// VoiceOver's count of commands, once typing pauses.
    @State private var announcement: Task<Void, Never>?

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                // A click or tap anywhere else closes it.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: close)
                    .accessibilityHidden(true)
                if let field = fieldAnchor.map({ proxy[$0] }) {
                    dropDown(from: field, in: proxy.size)
                } else {
                    panel(in: proxy.size)
                }
            }
        }
        .background { CommandFieldSearchRunner(model: model) }
        .onAppear {
            if model.mode == .commands { prepareCommands() }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.1)) { appeared = true }
        }
        .onDisappear { announcement?.cancel() }
    }

    // MARK: Layouts

    /// The field in front of the title bar's, its results under it.
    private func dropDown(from field: CGRect, in size: CGSize) -> some View {
        let frame = CommandFieldMetrics.dropFrame(under: field)
        let listRoom = size.height - frame.minY - CommandFieldMetrics.edgeMargin
        return ZStack(alignment: .topLeading) {
            CommandFieldCapsule(isFocused: true) {
                textField(font: .ui(size: CommandFieldMetrics.fontSize), textKey: ThemeKey.titleBarSearchForeground, placeholderKey: ThemeKey.titleBarSearchPlaceholder)
                    .frame(height: Platform.uiSize(16))
            }
            .padding(.leading, field.minX)
            .padding(.top, field.minY)
            results(fieldInside: false, room: listRoom)
                .frame(width: frame.width)
                .padding(.leading, frame.minX)
                .padding(.top, frame.minY)
                .opacity(appeared ? 1 : 0)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.98, anchor: .topTrailing)
        }
        .modifier(CommandFieldModality(close: close))
    }

    /// A panel at the top of the window, with its own field (the
    /// magnifying glass's, or with no field in the title bar).
    private func panel(in size: CGSize) -> some View {
        results(fieldInside: true, room: size.height - PaletteMetrics.topInset - CommandFieldMetrics.edgeMargin)
            .frame(maxWidth: PaletteMetrics.width)
            .padding(.horizontal, 16)
            .padding(.top, PaletteMetrics.topInset)
            .frame(maxWidth: .infinity, alignment: .top)
            .opacity(appeared ? 1 : 0)
            .scaleEffect(appeared || reduceMotion ? 1 : 0.98, anchor: .top)
            .modifier(CommandFieldModality(close: close))
    }

    /// The card: the panel's field when it has one, the line saying what's
    /// listed, and the list.
    private func results(fieldInside: Bool, room: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: PaletteMetrics.cornerRadius, style: .continuous)
        let fieldHeight = Platform.uiSize(20)
        // What isn't the list: the field and its padding, and the line,
        // as measured; until then, one line of it.
        let chrome = chromeHeight > 0 ? chromeHeight : (fieldInside ? fieldHeight + 14 + 16 : 0) + Platform.uiSize(11) + 14
        return VStack(spacing: 0) {
            VStack(spacing: 0) {
                if fieldInside {
                    // The panel's field, and its Close button beside it.
                    HStack(spacing: 4) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .font(.ui(size: 13, weight: .semibold))
                                .foregroundStyle(theme[ThemeKey.inputPlaceholder])
                                .frame(width: Platform.uiSize(16))
                                .accessibilityHidden(true)
                            textField(font: .ui(size: 14), textKey: ThemeKey.inputForeground, placeholderKey: ThemeKey.inputPlaceholder)
                                .frame(height: fieldHeight)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: fieldHeight + 14)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme[ThemeKey.inputBackground]))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(theme[ThemeKey.inputFocusBorder], lineWidth: 1))
                        CommandFieldCloseButton(action: close)
                            #if os(iOS)
                            // A finger's 44 points, reaching into the padding.
                            .padding(.vertical, -6)
                            #endif
                    }
                    .padding(8)
                    #if os(iOS)
                    .padding(.trailing, -6)
                    #endif
                    CommandFieldHintLine(model: model, scopeName: scopeName)
                } else {
                    // Under the title bar's field: the line, and the Close
                    // button at its end.
                    HStack(spacing: 0) {
                        CommandFieldHintLine(model: model, scopeName: scopeName)
                        CommandFieldCloseButton(action: close)
                            #if os(macOS)
                            .padding(.trailing, 6)
                            #else
                            .padding(.vertical, -8)
                            #endif
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { chromeHeight = $0 }
            CommandFieldList(model: model, room: max(80, room - chrome), run: run(_:), open: open(_:))
        }
        .background(shape.fill(theme[ThemeKey.popoverBackground]))
        .clipShape(shape)
        .overlay(shape.strokeBorder(theme[ThemeKey.popoverBorder], lineWidth: 1))
        .devTag("Search or Commands results", tokens: [ThemeKey.popoverBackground, ThemeKey.popoverForeground, ThemeKey.popoverBorder])
        .shadow(color: shadowColor, radius: 22, y: 10)
    }

    private var shadowColor: Color {
        theme.kind == .dark
            ? theme[ThemeKey.windowBackground].opacity(0.7)
            : theme[ThemeKey.popoverForeground].opacity(0.2)
    }

    /// The text field: AppKit's or UIKit's, which takes the keys the list
    /// needs (↑ ↓, Return, Esc) before the text does.
    private func textField(font: PlatformFont, textKey: String, placeholderKey: String) -> some View {
        PaletteSearchField(
            text: Binding(get: { model.text }, set: { edited($0) }),
            placeholder: CommandField.placeholder,
            accessibilityLabel: CommandField.accessibilityLabel,
            font: font,
            textColor: theme.color(textKey).platformColor,
            placeholderColor: theme.color(placeholderKey).platformColor,
            caretColor: theme.color(ThemeKey.accent).platformColor,
            selectionColor: theme.color(ThemeKey.chatSelectionBackground).platformColor,
            onTextChange: { _ in },
            onKey: handle,
            takesFocus: model.wantsKeyboard,
            accessibilityHint: CommandField.accessibilityHint
        )
    }

    /// Message search in one conversation or network: its name.
    private var scopeName: String? {
        if let bufferID = model.bufferID, let buffer = app.lookup(bufferID)?.buffer { return buffer.name }
        if let networkID = model.networkID { return app.session(for: networkID)?.displayName }
        return nil
    }

    // MARK: Typing

    /// Each edit, as it's made: the list follows before the next key.
    private func edited(_ new: String) {
        let oldMode = model.mode
        model.text = CommandField.text(afterEditFrom: model.text, to: new)
        let mode = model.mode
        if mode == .commands {
            prepareCommands()
            announceCommands()
        } else {
            model.selection = 0
        }
        if mode != oldMode {
            model.hoveredID = nil
            StatusAnnouncement.post(CommandField.modeAnnouncement(mode))
        }
    }

    /// The commands, gathered the first time the list shows them, ranked
    /// for what's typed.
    private func prepareCommands() {
        if model.commandItems == nil {
            let catalog = VelaCommandCatalog(VelaCommandContext(
                app: app, themeStore: themeStore, uiState: uiState,
                openWindow: openWindow, openSettings: openSettings,
                intelligence: intelligence, updates: updates
            ))
            model.commandItems = PaletteSource.commandItems(catalog.all, history: PaletteHistory.shared.commandIDs)
        }
        model.rerankCommands()
    }

    /// How many commands there are, once typing pauses (VoiceOver only).
    private func announceCommands() {
        announcement?.cancel()
        guard Platform.isVoiceOverRunning else { return }
        announcement = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, model.mode == .commands else { return }
            StatusAnnouncement.post(CommandField.commandsAnnouncement(count: model.commandRows.count))
        }
    }

    // MARK: Keys

    private func handle(_ key: PaletteKey) -> Bool {
        let wraps = model.mode == .commands
        let page = (model.mode == .commands ? PaletteMetrics.maxVisibleRows : CommandFieldList.maxVisibleMessages) - 1
        switch key {
        case .up: move(by: -1, wrapping: wraps)
        case .down: move(by: 1, wrapping: wraps)
        case .pageUp: move(by: -page, wrapping: false)
        case .pageDown: move(by: page, wrapping: false)
        case .submit: runSelection()
        case .cancel: close()
        case .left, .right, .deleteBackwardWhenEmpty: return false
        case .tab: break
        }
        return true
    }

    private func move(by delta: Int, wrapping: Bool) {
        model.move(by: delta, wrapping: wrapping)
        guard Platform.isVoiceOverRunning else { return }
        switch model.mode {
        case .commands:
            if model.commandRows.indices.contains(model.selection) {
                AccessibilityNotification.Announcement(CommandPaletteView.accessibilityLabel(for: model.commandRows[model.selection])).post()
            }
        case .messages:
            if model.messageResults.indices.contains(model.selection) {
                AccessibilityNotification.Announcement(MessageSearch.accessibilityLabel(for: model.messageResults[model.selection])).post()
            }
        }
    }

    private func runSelection() {
        switch model.mode {
        case .commands:
            if model.commandRows.indices.contains(model.selection) { run(model.commandRows[model.selection]) }
        case .messages:
            guard !model.messageQuery.isEmpty, model.messageResults.indices.contains(model.selection) else { return }
            open(model.messageResults[model.selection])
        }
    }

    // MARK: Actions

    /// Runs a command, as the palette does: after the field has closed, so
    /// a command that opens a sheet, a panel or the palette starts clean.
    private func run(_ row: PaletteRow) {
        guard case .command(let command) = row.item.payload else { return }
        PaletteHistory.shared.recordCommand(command.id)
        close()
        DispatchQueue.main.async { command.perform() }
    }

    /// Shows a message in its conversation.
    private func open(_ result: MessageSearchResult) {
        uiState.commandField = nil
        guard let (session, buffer) = app.lookup(result.bufferID) else {
            uiState.automationNotice = AutomationNotice(message: "\(result.bufferName) isn't open in Vela anymore.")
            return
        }
        app.select(buffer)
        openWindow(id: WindowID.main)
        MessageJump.jump(to: LineReference(id: result.id, time: result.time), in: buffer, session: session, uiState: uiState)
    }

    private func close() {
        announcement?.cancel()
        CommandField.close(uiState: uiState)
    }
}

/// The card's Close button (×): at the end of the line at its top, under
/// the title bar's field, or beside the panel's own field. Esc and a click
/// or tap elsewhere close the card too, but nothing on screen said so.
/// A pointer's size on the Mac, lit up under it; on iPhone and iPad, a
/// circle with a finger's 44 points around it, as the system's close
/// buttons are, its glyph keeping its size at every text size, as toolbar
/// buttons' do.
private struct CommandFieldCloseButton: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    @State private var hovering = false
    let action: () -> Void

    #if os(macOS)
    private static let size: CGFloat = 20
    #else
    /// The circle drawn; the button takes 44 points around it.
    private static let size: CGFloat = 30
    #endif

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.ui(size: 10, upTo: 15, weight: .bold))
                .foregroundStyle(theme[ThemeKey.popoverForeground].dimmed(0.6, increasesContrast: increasesContrast))
                .frame(width: Self.size, height: Self.size)
                .background(Circle().fill(background))
                #if os(iOS)
                .frame(width: 44, height: 44)
                #endif
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(CommandField.closeHelp)
        #if os(iOS)
        .accessibilityShowsLargeContentViewer {
            Label(CommandField.closeLabel, systemImage: "xmark")
        }
        #endif
        .accessibilityLabel(CommandField.closeLabel)
        .onHover { hovering = $0 }
        .devTag("Search or Commands Close button", tokens: [ThemeKey.popoverForeground, ThemeKey.chatHoverBackground])
    }

    private var background: Color {
        #if os(macOS)
        hovering ? theme[ThemeKey.chatHoverBackground] : .clear
        #else
        theme[ThemeKey.chatHoverBackground]
        #endif
    }
}

/// One container for VoiceOver, which stays in it while it's open: the
/// window behind leaves its reach (on iPhone and iPad, `MobileRootView`
/// hides it too). Its Esc gesture closes it.
private struct CommandFieldModality: ViewModifier {
    let close: () -> Void

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .contain)
            .accessibilityLabel(CommandField.accessibilityLabel)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape, close)
    }
}

/// Searches messages as you type, pausing between keys: its own view, so
/// only it follows the words typed.
private struct CommandFieldSearchRunner: View {
    @Environment(AppModel.self) private var app
    let model: CommandFieldModel

    var body: some View {
        let query = model.mode == .messages ? model.messageQuery : nil
        Color.clear
            .task(id: query) {
                guard let query else { return }
                guard !query.isEmpty else {
                    model.messageResults = []
                    model.isSearching = false
                    return
                }
                // Typing pauses before each search; words it opened with
                // (vela://search, Spotlight) are searched at once.
                if !model.messageResults.isEmpty || query != CommandField.messageQuery(model.openingText) {
                    try? await Task.sleep(for: .milliseconds(180))
                }
                guard !Task.isCancelled else { return }
                model.isSearching = true
                let request = MessageSearchRequest(query: query, bufferID: model.bufferID, networkID: model.networkID)
                let found = await MessageSearch.search(request, app: app)
                guard !Task.isCancelled else { return }
                model.messageResults = found
                model.selection = 0
                model.isSearching = false
                // The list fills in below the field, where the VoiceOver
                // cursor isn't: say how many there are, once per pause.
                StatusAnnouncement.post(MessageSearch.resultsAnnouncement(count: found.count))
            }
            .accessibilityHidden(true)
    }
}

/// The line at the top of the results: what's listed, and how to get to
/// the other list.
private struct CommandFieldHintLine: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    @LargeText private var isLargeText
    let model: CommandFieldModel
    let scopeName: String?

    var body: some View {
        let mode = model.mode
        HStack(spacing: 6) {
            Image(systemName: mode == .commands ? "command" : "text.magnifyingglass")
                .font(.ui(size: 10, weight: .semibold))
                .accessibilityHidden(true)
            Text(CommandField.hint(for: mode, scope: scopeName))
                .font(.ui(size: 11))
                .lineLimit(isLargeText ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(theme[ThemeKey.popoverForeground].dimmed(0.6, increasesContrast: increasesContrast))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .accessibilityElement(children: .combine)
    }
}

/// The rows: messages found, or commands and settings.
struct CommandFieldList: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    @LargeText private var isLargeText
    /// A message's row: taller with its text on iPhone and iPad.
    @UIScaledMetric private var messageRowHeight: CGFloat = CommandFieldList.messageRowHeight
    let model: CommandFieldModel
    /// The most height the list may take before it scrolls.
    let room: CGFloat
    let run: (PaletteRow) -> Void
    let open: (MessageSearchResult) -> Void

    /// The commands' measured height, up to `contentHeightCap`.
    @State private var commandsHeight: CGFloat = 0
    /// The messages' measured height, likewise: rows grow at the
    /// accessibility text sizes, where their text wraps.
    @State private var messagesHeight: CGFloat = 0

    static let messageRowHeight: CGFloat = 44
    static let maxVisibleMessages = 8

    var body: some View {
        switch model.mode {
        case .messages:
            if !model.messageQuery.isEmpty {
                divider
                messages
            }
        case .commands:
            if model.commandItems != nil {
                divider
                commands
            }
        }
    }

    private var divider: some View {
        Rectangle().fill(theme[ThemeKey.popoverBorder]).frame(height: 1)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.ui(size: 13))
            .foregroundStyle(theme[ThemeKey.popoverForeground].dimmed(0.6, increasesContrast: increasesContrast))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .frame(minHeight: 40)
    }

    // MARK: Messages

    @ViewBuilder
    private var messages: some View {
        let results = model.messageResults
        if results.isEmpty {
            note(model.isSearching ? "Searching…" : "No messages found")
        } else {
            let selectedID = results.indices.contains(model.selection) ? results[model.selection].id : nil
            let estimate = CGFloat(results.count) * messageRowHeight + PaletteMetrics.listPadding * 2
            let most = CGFloat(Self.maxVisibleMessages) * messageRowHeight + PaletteMetrics.listPadding * 2
            let height = min(messagesHeight > 0 ? messagesHeight : estimate, isLargeText ? cap : min(most, cap))
            let measuredCap = Self.contentHeightCap
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(results) { result in
                            Button { open(result) } label: {
                                MessageSearchRow(
                                    result: result, isSelected: result.id == selectedID,
                                    isHovered: model.hoveredID == result.id.uuidString, height: messageRowHeight
                                )
                            }
                            .buttonStyle(.plain)
                            .onHover { hovering in hover(result.id.uuidString, hovering) }
                            .accessibilityLabel(MessageSearch.accessibilityLabel(for: result))
                            .accessibilityAddTraits(result.id == selectedID ? .isSelected : [])
                            .id(result.id)
                        }
                    }
                    .macListName("Results")
                    .padding(PaletteMetrics.listPadding)
                    // Clamped, as the commands' is.
                    .onGeometryChange(for: CGFloat.self) { min($0.size.height, measuredCap) } action: { messagesHeight = $0 }
                }
                .scrollIndicators((messagesHeight > 0 ? messagesHeight : estimate) > height ? .automatic : .never)
                .frame(height: height)
                .onChange(of: selectedID) { _, id in if let id { proxy.scrollTo(id) } }
            }
        }
    }

    // MARK: Commands

    @ViewBuilder
    private var commands: some View {
        let rows = model.commandRows
        if rows.isEmpty {
            note("No matching commands")
        } else {
            let selectedID = rows.indices.contains(model.selection) ? rows[model.selection].id : nil
            let estimate = CGFloat(rows.count) * PaletteMetrics.rowHeight + PaletteMetrics.listPadding * 2
            let height = min(commandsHeight > 0 ? commandsHeight : estimate, cap)
            let measuredCap = Self.contentHeightCap
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(rows) { row in
                            Button { run(row) } label: {
                                PaletteRowView(row: row, isSelected: row.id == selectedID, isHovered: row.id == model.hoveredID)
                            }
                            .buttonStyle(.plain)
                            .onHover { hovering in hover(row.id, hovering) }
                            .accessibilityLabel(CommandPaletteView.accessibilityLabel(for: row))
                            .accessibilityAddTraits(row.id == selectedID ? .isSelected : [])
                            .id(row.id)
                        }
                    }
                    .macListName("Results")
                    .padding(PaletteMetrics.listPadding)
                    // Clamped, as the palette's is: past the tallest the
                    // list gets, its height doesn't matter, and each new
                    // estimate would draw the card again.
                    .onGeometryChange(for: CGFloat.self) { min($0.size.height, measuredCap) } action: { commandsHeight = $0 }
                }
                .scrollIndicators(commandsHeight > height ? .automatic : .never)
                .frame(height: height)
                .onChange(of: selectedID) { _, id in if let id { proxy.scrollTo(id) } }
            }
        }
    }

    /// The tallest the list gets: the palette's, or less where the window
    /// (or the on-screen keyboard) leaves less room.
    private var cap: CGFloat {
        min(isLargeText ? PaletteMetrics.largeTextMaxListHeight : PaletteMetrics.maxListHeight, room)
    }

    private static let contentHeightCap = max(PaletteMetrics.maxListHeight, PaletteMetrics.largeTextMaxListHeight) + 1

    private func hover(_ id: String, _ hovering: Bool) {
        if hovering {
            model.hoveredID = id
        } else if model.hoveredID == id {
            model.hoveredID = nil
        }
    }
}
