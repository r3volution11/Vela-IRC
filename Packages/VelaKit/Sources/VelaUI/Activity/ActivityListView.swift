// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import GameController
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaIntelligence
import VelaStore
import VelaTheme

/// The Activity list, in the bell's popover or the panel at the top of the
/// window: mentions of your nick, your highlight words and replies to you,
/// newest first, with an Unread / All filter. Clicking an entry shows its
/// message (`AppModel.open(_:)`, which marks it read). ↑ and ↓ move the
/// selection, Return opens, Delete removes and Esc closes, on the Mac and
/// on iPhone and iPad with a keyboard; each entry's context menu marks it
/// read or unread, copies it or removes it. On iPhone and iPad an Undo
/// notice shows in the list after Remove or Clear All, for a few seconds
/// (the Mac has Edit → Undo).
///
/// Made only while the list is open; each row's text is made once, as it
/// first scrolls into view (`ActivityRowCache`), and the list stays lazy
/// for all 500 entries.
struct ActivityListView: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(IntelligenceServices.self) private var intelligence
    @Environment(\.openWindow) private var openWindow

    /// Closes the list: after opening an entry (`true`), or for Esc.
    let close: (_ openedEntry: Bool) -> Void
    /// Whether it takes the keyboard focus when it opens (not in a snapshot).
    var takesFocus = true

    @State private var selection: UUID?
    @State private var cache = ActivityRowCache()
    /// The demo's time in demo mode (`--demo-clock`).
    @State private var openedAt = DemoClock.now
    @State private var confirmsClear = false
    @State private var contentHeight: CGFloat?
    @LargeText private var isLargeText

    /// Narrower on iPhone, where it's a popover across the screen.
    static let width: CGFloat = {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone ? 340 : 380
        #else
        380
        #endif
    }()
    /// The rows' part of the list's height, at most: about 460 in all.
    nonisolated static let maxListHeight: CGFloat = 380
    /// Taller at the accessibility text sizes on iPhone and iPad, where
    /// 380 points hold only a row or two (the popover stays on screen).
    nonisolated static let largeTextMaxListHeight: CGFloat = 600
    /// The messages' size: 12.5 points on the Mac, scaled on iPhone and
    /// iPad as `Font.ui` is.
    static var messageFontSize: CGFloat {
        #if os(macOS)
        12.5
        #else
        12.5 * Platform.textScale
        #endif
    }

    /// The most the rows take before they scroll.
    private var listCap: CGFloat { isLargeText ? Self.largeTextMaxListHeight : Self.maxListHeight }

    var body: some View {
        @Bindable var uiState = uiState
        let store = app.activity
        let shown = Self.shown(store.entries, filter: uiState.activityFilter)

        VStack(spacing: 0) {
            header(filter: $uiState.activityFilter)
            Rectangle().fill(theme[ThemeKey.popoverBorder]).frame(height: 1)
            if shown.isEmpty {
                emptyState(allCaughtUp: !store.entries.isEmpty)
            } else {
                list(shown)
            }
            #if os(iOS)
            // Here rather than at the top of the window, which the list
            // covers (a popover takes a tap outside it to close).
            if takesFocus, let offer = app.undoOffer {
                UndoNotice(offer: offer)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
                    .frame(maxWidth: .infinity)
            }
            #endif
            Rectangle().fill(theme[ThemeKey.popoverBorder]).frame(height: 1)
            footer(store)
        }
        .frame(width: Self.width)
        .background(theme[ThemeKey.popoverBackground])
        .background {
            if takesFocus {
                #if os(macOS)
                ActivityKeyCatcher { handle($0) }
                #else
                // With a keyboard attached, or opened from one (⇧⌘A):
                // without one, taking it would put the on-screen keyboard
                // away for nothing.
                ActivityKeyCatcher(takesFocus: GCKeyboard.coalesced != nil || uiState.activityWantsKeyboard) { handle($0) }
                #endif
            }
        }
        .devTag(
            "ActivityPopover",
            tokens: [ThemeKey.popoverBackground, ThemeKey.popoverForeground, ThemeKey.popoverBorder, ThemeKey.chatSecondaryForeground]
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Activity")
        // "Clear All?" goes back to Clear All after a few seconds.
        .task(id: confirmsClear) {
            guard confirmsClear else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { confirmsClear = false }
        }
    }

    /// The entries the filter shows, newest first.
    static func shown(_ entries: [ActivityEntry], filter: ActivityFilter) -> [ActivityEntry] {
        filter == .unread ? entries.filter { !$0.isRead } : entries
    }

    // MARK: Header and footer

    /// Side by side, or, at the accessibility text sizes on iPhone and
    /// iPad, one above the other: the title and the filter don't both fit
    /// on a line there, nor do the footer's two buttons.
    private var barLayout: AnyLayout {
        isLargeText ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
    }

    private func header(filter: Binding<ActivityFilter>) -> some View {
        barLayout {
            Text("Activity")
                .font(.ui(size: 13, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.popoverForeground])
                .accessibilityAddTraits(.isHeader)
            if !isLargeText { Spacer(minLength: 8) }
            ActivityFilterControl(selection: filter)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, isLargeText ? 8 : 0)
        .frame(maxWidth: isLargeText ? .infinity : nil, minHeight: 40, alignment: .leading)
    }

    private func footer(_ store: ActivityStore) -> some View {
        barLayout {
            ActivityFooterButton(title: "Mark All Read") {
                store.markAllRead()
            }
            .disabled(store.unreadCount == 0)
            if !isLargeText { Spacer(minLength: 8) }
            ActivityFooterButton(title: confirmsClear ? "Clear All?" : "Clear All", isDestructive: confirmsClear) {
                if confirmsClear {
                    confirmsClear = false
                    selection = nil
                    app.clearActivity()
                } else {
                    confirmsClear = true
                }
            }
            .disabled(store.entries.isEmpty)
            .accessibilityHint(confirmsClear ? "Removes every entry from Activity" : "Asks again before removing every entry")
            // A Recap of everything since you were last here, on every
            // network: Activity's mentions, with what was said around them.
            if RecapActions.isOffered(app.settings) {
                if !isLargeText { Spacer(minLength: 8) }
                ActivityFooterButton(title: "Recap…") {
                    uiState.isActivityShown = false
                    RecapActions.open(
                        RecapScope(place: .everywhere, output: RecapActions.preferredOutput(intelligence)),
                        openWindow: openWindow
                    )
                }
                .accessibilityHint("A Recap of every network since your first unread message")
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, isLargeText ? 6 : 0)
        .frame(maxWidth: isLargeText ? .infinity : nil, minHeight: 36, alignment: .leading)
    }

    // MARK: Rows

    private func list(_ shown: [ActivityEntry]) -> some View {
        let formatter = rowFormatter()
        let cap = listCap
        let height = min(cap, contentHeight ?? Self.estimatedHeight(of: shown))
        return ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(spacing: 1) {
                    ForEach(shown) { entry in
                        let model = cache.model(for: entry, formatter: formatter)
                        Button { open(entry) } label: {
                            ActivityRow(model: model, isRead: entry.isRead, isSelected: entry.id == selection)
                        }
                        .buttonStyle(.plain)
                        .contextMenu { menu(for: entry).menuIcons(.main) }
                        .accessibilityLabel((entry.isRead ? "" : "Unread, ") + model.accessibilityLabel)
                        .accessibilityAddTraits(entry.id == selection ? .isSelected : [])
                        .accessibilityAction(named: entry.isRead ? "Mark as Unread" : "Mark as Read") { toggleRead(entry) }
                        .accessibilityAction(named: "Remove") { remove(entry.id) }
                        .id(entry.id)
                    }
                }
                .padding(6)
                // Clamped here, so a long list's estimate growing as it
                // scrolls doesn't update the list.
                .onGeometryChange(for: CGFloat.self, of: { min($0.size.height, cap) }, action: { contentHeight = $0 })
                .themedScrollers()
            }
            .scrollIndicators(height >= cap ? .automatic : .never)
            #if os(iOS)
            // Shorter where the screen is: a popover gets only the room
            // under the bell, and at the largest text sizes the header and
            // footer take more of it.
            .frame(minHeight: min(height, 120), idealHeight: height, maxHeight: height)
            #else
            .frame(height: height)
            #endif
            .onChange(of: selection) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    /// Until the rows are measured: one or two lines of text each.
    static func estimatedHeight(of shown: [ActivityEntry]) -> CGFloat {
        shown.prefix(10).reduce(12) { height, entry in height + (entry.text.count > 52 ? 61 : 45) }
    }

    @ViewBuilder
    private func menu(for entry: ActivityEntry) -> some View {
        Button {
            toggleRead(entry)
        } label: {
            Label(entry.isRead ? "Mark as Unread" : "Mark as Read", systemImage: entry.isRead ? "envelope.badge" : "envelope.open")
        }
        Button {
            Platform.copy(ActivityFormat.copiedText(of: entry))
        } label: {
            Label("Copy Message", systemImage: "doc.on.doc")
        }
        Divider()
        Button(role: .destructive) {
            remove(entry.id)
        } label: {
            Label("Remove", systemImage: "trash")
        }
        .destructiveMenuIcon()
    }

    /// Makes rows from entries; only called for rows not made yet.
    private func rowFormatter() -> ActivityRowFormatter {
        let pattern = cache.timePattern(clock: app.settings[.chatClock])
        cache.prepare(ActivityRowCache.Context(theme: theme, colorNicks: style.colorNicks, timePattern: pattern))
        let app = app
        let theme = theme
        let colorNicks = style.colorNicks
        return ActivityRowFormatter(
            now: openedAt,
            time: cache.timeFormatter(pattern: pattern),
            style: ActivityFormat.MessageStyle(
                emphasis: theme[ThemeKey.chatMention],
                secondary: theme[ThemeKey.chatSecondaryForeground],
                fontSize: Self.messageFontSize
            ),
            selfNick: { app.session(for: $0)?.nick },
            networkName: { app.session(for: $0.bufferID.networkID)?.displayName ?? $0.networkName },
            nickColor: { entry in
                guard colorNicks else { return theme[ThemeKey.popoverForeground] }
                return theme.nickColor(for: entry.nick, in: app.lookup(entry.bufferID)?.buffer).color
            }
        )
    }

    // MARK: Empty

    private func emptyState(allCaughtUp: Bool) -> some View {
        VStack(spacing: 6) {
            Image(systemName: allCaughtUp ? "checkmark.circle" : "bell")
                .font(.ui(size: 22, weight: .regular))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .padding(.bottom, 2)
                .accessibilityHidden(true)
            Text(allCaughtUp ? "You're All Caught Up" : "No Activity Yet")
                .font(.ui(size: 13, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.popoverForeground])
            Text(allCaughtUp
                 ? "Nothing unread. Choose All to see earlier mentions."
                 : "When someone in a channel mentions your nick, says one of your highlight words or replies to you, it shows up here.")
                .font(.ui(size: 11.5))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 30)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Actions

    private func open(_ entry: ActivityEntry) {
        close(true)
        guard app.lookup(entry.bufferID) != nil else {
            app.activity.markRead(entry.id)
            uiState.automationNotice = AutomationNotice(message: "\(entry.channel) isn't open in Vela anymore.")
            return
        }
        app.open(entry)
    }

    private func toggleRead(_ entry: ActivityEntry) {
        if entry.isRead {
            app.activity.markUnread(entry.id)
        } else {
            app.activity.markRead(entry.id)
        }
    }

    /// Removes an entry; the selection moves to the one after it.
    private func remove(_ id: UUID) {
        if selection == id {
            let ids = Self.shown(app.activity.entries, filter: uiState.activityFilter).map(\.id)
            selection = ActivitySelection.afterRemoving(id, from: ids)
        }
        app.removeActivity(id)
    }

    private func handle(_ key: ActivityKey) -> Bool {
        let shown = Self.shown(app.activity.entries, filter: uiState.activityFilter)
        let ids = shown.map(\.id)
        switch key {
        case .close:
            close(false)
            return true
        case .open:
            if let entry = shown.first(where: { $0.id == selection }) ?? shown.first { open(entry) }
            return true
        case .remove:
            if let selection, ids.contains(selection) { remove(selection) }
            return true
        case .undo, .redo:
            // On the Mac the list is its own window; the undo stack is the
            // main window's, where Clear All and Remove put themselves. On
            // iPhone and iPad it's the same window's, which the keys reach
            // through UIKit's Undo and Redo; any that come here are undone
            // here, the same way.
            guard let undoManager = app.undoManager else { return false }
            if key == .undo, undoManager.canUndo { undoManager.undo() }
            if key == .redo, undoManager.canRedo { undoManager.redo() }
            return true
        case .up, .down, .pageUp, .pageDown, .home, .end:
            let moved = ActivitySelection.moved(selection, key, in: ids)
            guard moved != selection, let moved else { return true }
            selection = moved
            if let entry = shown.first(where: { $0.id == moved }) {
                let model = cache.model(for: entry, formatter: rowFormatter())
                KeyboardAnnouncement.post((entry.isRead ? "" : "Unread, ") + model.accessibilityLabel)
            }
            return true
        }
    }
}

// MARK: - Selection

/// Where the list's keyboard selection goes.
enum ActivitySelection {
    /// Rows a Page Up or Page Down moves by.
    static let page = 6

    /// The selection after `key`. With none yet, any move selects the
    /// first row.
    static func moved(_ current: UUID?, _ key: ActivityKey, in ids: [UUID]) -> UUID? {
        guard !ids.isEmpty else { return nil }
        guard let current, let index = ids.firstIndex(of: current) else { return ids.first }
        let target = switch key {
        case .up: index - 1
        case .down: index + 1
        case .pageUp: index - page
        case .pageDown: index + page
        case .home: 0
        case .end: ids.count - 1
        case .open, .remove, .close, .undo, .redo: index
        }
        return ids[min(ids.count - 1, max(0, target))]
    }

    /// The selection once `removed` is gone from `ids`: the row after it,
    /// or before it at the end, or none.
    static func afterRemoving(_ removed: UUID, from ids: [UUID]) -> UUID? {
        guard let index = ids.firstIndex(of: removed) else { return nil }
        if index + 1 < ids.count { return ids[index + 1] }
        return index > 0 ? ids[index - 1] : nil
    }
}

// MARK: - Row

/// One entry: the unread dot, who and where, when, and the message.
private struct ActivityRow: View {
    @Environment(\.theme) private var theme
    let model: ActivityRowModel
    let isRead: Bool
    let isSelected: Bool

    /// The row's own, so hovering redraws one row rather than the list.
    @State private var isHovered = false
    @LargeText private var isLargeText

    var body: some View {
        let secondary = theme[ThemeKey.chatSecondaryForeground]
        let background = isSelected ? ThemeKey.chatSelectionBackground : isHovered ? ThemeKey.chatHoverBackground : nil
        HStack(alignment: .top, spacing: 7) {
            Circle()
                .fill(theme[ThemeKey.accent])
                .frame(width: 7, height: 7)
                .opacity(isRead ? 0 : 1)
                .padding(.top, 5)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                // Who, where and when on a line; at the accessibility text
                // sizes on iPhone and iPad, a line each.
                let layout = isLargeText
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                    : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
                layout {
                    Text(model.nick)
                        .font(.ui(size: 12.5, weight: .semibold))
                        .foregroundStyle(model.nickColor)
                        .lineLimit(1, largeText: 2)
                        .layoutPriority(1)
                    Text(model.place)
                        .font(.ui(size: 11))
                        .foregroundStyle(secondary)
                        .lineLimit(1, largeText: 2)
                        .truncationMode(.middle)
                    if !isLargeText { Spacer(minLength: 6) }
                    Text(model.time)
                        .font(.ui(size: 11).monospacedDigit())
                        .foregroundStyle(secondary)
                        .lineLimit(1)
                        .fixedSize()
                }
                Text(model.message)
                    .font(.system(size: ActivityListView.messageFontSize))
                    .foregroundStyle(theme[ThemeKey.popoverForeground])
                    .lineLimit(2, largeText: 4)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(background.map { theme[$0] } ?? .clear)
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .devTag(
            "Activity row",
            tokens: [
                ThemeKey.popoverForeground, ThemeKey.chatSecondaryForeground, ThemeKey.chatMention, ThemeKey.accent,
                background ?? ThemeKey.popoverBackground,
            ],
            font: .system(size: ActivityListView.messageFontSize),
            padding: EdgeInsets(top: 7, leading: 6, bottom: 7, trailing: 10)
        )
    }
}

// MARK: - Controls

/// Unread | All, drawn like the emoji picker's tabs.
private struct ActivityFilterControl: View {
    @Environment(\.theme) private var theme
    @Binding var selection: ActivityFilter

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ActivityFilter.allCases, id: \.self) { filter in
                let selected = selection == filter
                Button {
                    selection = filter
                } label: {
                    Text(filter.title)
                        .font(.ui(size: 11.5, weight: selected ? .semibold : .medium))
                        .foregroundStyle(theme[selected ? ThemeKey.popoverForeground : ThemeKey.chatSecondaryForeground])
                        .padding(.horizontal, 10)
                        .frame(minHeight: 20)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(selected ? theme[ThemeKey.chatSelectionBackground] : .clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                .accessibilityLabel("Show \(filter.title)")
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme[ThemeKey.inputBackground]))
        .devTag(
            "Activity filter",
            tokens: [ThemeKey.inputBackground, ThemeKey.chatSelectionBackground, ThemeKey.popoverForeground, ThemeKey.chatSecondaryForeground]
        )
    }
}

/// Mark All Read and Clear All.
private struct ActivityFooterButton: View {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    let title: String
    var isDestructive = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        let foreground = isDestructive ? ThemeKey.statusError : ThemeKey.popoverForeground
        Button(action: action) {
            Text(title)
                .font(.ui(size: 12, weight: .medium))
                .foregroundStyle(theme[foreground])
                .padding(.horizontal, 8)
                .frame(minHeight: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isHovered && isEnabled ? theme[ThemeKey.chatHoverBackground] : .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.4)
        .onHover { isHovered = $0 }
        .devTag(
            "Activity footer button",
            tokens: [foreground, ThemeKey.chatHoverBackground],
            font: .system(size: 12, weight: .medium),
            padding: EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 8)
        )
    }
}

// MARK: - Keys

/// The keys the list does something with.
enum ActivityKey: Equatable {
    case up, down, pageUp, pageDown, home, end
    /// Return: show the selected entry's message.
    case open
    /// Delete or Forward Delete: remove the selected entry.
    case remove
    /// Esc.
    case close
    /// ⌘Z and ⇧⌘Z: Edit → Undo and Redo, on the main window's stack.
    case undo, redo

    /// A key from a hardware keyboard on iPad and iPhone, by its USB HID
    /// usage (`UIKey.keyCode`) and the modifiers held: the Mac's keys.
    /// Apart from UIKit, so tests on the Mac can check it.
    init?(hidUsage: Int, modifiers: NavigationModifiers) {
        switch hidUsage {
        case 0x52 where modifiers.isEmpty: self = .up
        case 0x51 where modifiers.isEmpty: self = .down
        case 0x4B where modifiers.isEmpty: self = .pageUp
        case 0x4E where modifiers.isEmpty: self = .pageDown
        case 0x4A where modifiers.isEmpty: self = .home
        case 0x4D where modifiers.isEmpty: self = .end
        // Return, Enter on a keypad, and the other Return some keyboards send.
        case 0x28 where modifiers.isEmpty, 0x58 where modifiers.isEmpty, 0x9E where modifiers.isEmpty: self = .open
        // Delete (⌘Delete too, as in Finder), and Forward Delete.
        case 0x2A where modifiers.isEmpty || modifiers == .command, 0x4C where modifiers.isEmpty: self = .remove
        case 0x29 where modifiers.isEmpty: self = .close
        // Z.
        case 0x1D where modifiers == .command: self = .undo
        case 0x1D where modifiers == [.command, .shift]: self = .redo
        default: return nil
        }
    }

    #if os(macOS)
    init?(_ event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        switch event.keyCode {
        case 126 where modifiers.isEmpty: self = .up
        case 125 where modifiers.isEmpty: self = .down
        case 116 where modifiers.isEmpty: self = .pageUp
        case 121 where modifiers.isEmpty: self = .pageDown
        case 115 where modifiers.isEmpty: self = .home
        case 119 where modifiers.isEmpty: self = .end
        case 36 where modifiers.isEmpty, 76 where modifiers.isEmpty: self = .open
        case 51 where modifiers.isEmpty || modifiers == .command, 117 where modifiers.isEmpty: self = .remove
        case 53 where modifiers.isEmpty: self = .close
        case 6 where modifiers == .command: self = .undo
        case 6 where modifiers == [.command, .shift]: self = .redo
        default: return nil
        }
    }
    #endif
}

#if os(macOS)
/// Takes the keyboard focus when the list opens and turns the keys it gets
/// into ``ActivityKey``s. Invisible and never hit: clicks go to the rows.
private struct ActivityKeyCatcher: NSViewRepresentable {
    let onKey: (ActivityKey) -> Bool

    func makeNSView(context: Context) -> ActivityKeyView {
        let view = ActivityKeyView()
        view.onKey = onKey
        return view
    }

    func updateNSView(_ view: ActivityKeyView, context: Context) {
        view.onKey = onKey
    }
}

final class ActivityKeyView: NSView, KeyboardNavigationView {
    var onKey: (ActivityKey) -> Bool = { _ in false }

    override var acceptsFirstResponder: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        // After the popover or panel is in place.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window === window else { return }
            window.makeFirstResponder(self)
        }
    }

    override func keyDown(with event: NSEvent) {
        if let key = ActivityKey(event), onKey(key) { return }
        super.keyDown(with: event)
    }

    /// ⌘Z and ⇧⌘Z reach the views before the menu, so the list's window,
    /// which has no undo stack of its own, undoes on the main window's.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.isKeyWindow == true, let key = ActivityKey(event), key == .undo || key == .redo, onKey(key) { return true }
        return super.performKeyEquivalent(with: event)
    }

    // The rows are what VoiceOver reads.
    override func isAccessibilityElement() -> Bool { false }
}
#else
/// iPhone and iPad with a keyboard: takes the keyboard when the list opens
/// and turns the keys it gets into ``ActivityKey``s, as the Mac's does.
/// Invisible and never hit: taps go to the rows. ↑, ↓, Return and Esc
/// are key commands too, with names, so holding ⌘ lists them; Delete is
/// the menu bar's Edit → Delete, enabled here.
private struct ActivityKeyCatcher: UIViewRepresentable {
    let takesFocus: Bool
    let onKey: (ActivityKey) -> Bool

    func makeUIView(context: Context) -> ActivityKeyUIView {
        let view = ActivityKeyUIView()
        view.takesFocus = takesFocus
        view.onKey = onKey
        return view
    }

    func updateUIView(_ view: ActivityKeyUIView, context: Context) {
        view.onKey = onKey
        // Back from an entry's menu, which took the keyboard while it was
        // open (the list changes as it closes: Mark as Read, Remove).
        if takesFocus { DispatchQueue.main.async { view.reclaimFocus() } }
    }

    static func dismantleUIView(_ view: ActivityKeyUIView, coordinator: ()) {
        view.onKey = { _ in false }
    }
}

final class ActivityKeyUIView: UIView {
    var onKey: (ActivityKey) -> Bool = { _ in false }
    var takesFocus = true
    /// Keys handled here, whose releases UIKit mustn't see either.
    private var handledPresses: Set<UIKeyboardHIDUsage> = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var canBecomeFirstResponder: Bool { true }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

    /// Takes the keyboard again if nothing that edits text has it.
    func reclaimFocus() {
        guard takesFocus, window != nil, !isFirstResponder else { return }
        if UIResponder.velaFirstResponder is UITextInput { return }
        _ = becomeFirstResponder()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let window, takesFocus else { return }
        // After the popover or panel is in place.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window === window else { return }
            _ = self.becomeFirstResponder()
        }
    }

    // MARK: Keys

    /// Named, for the list of shortcuts that holding ⌘ shows; Esc first,
    /// before the popover or a panel takes it.
    override var keyCommands: [UIKeyCommand]? {
        func command(_ title: String, _ input: String, _ flags: UIKeyModifierFlags = [], _ action: Selector) -> UIKeyCommand {
            let command = UIKeyCommand(title: title, action: action, input: input, modifierFlags: flags)
            command.wantsPriorityOverSystemBehavior = true
            return command
        }
        return [
            command("Previous Entry", UIKeyCommand.inputUpArrow, [], #selector(previousEntry)),
            command("Next Entry", UIKeyCommand.inputDownArrow, [], #selector(nextEntry)),
            command("Show Message", "\r", [], #selector(openEntry)),
            command("Close Activity", UIKeyCommand.inputEscape, [], #selector(closeList)),
        ]
    }

    /// Delete: the menu bar's Edit → Delete, which UIKit gives the key to
    /// before it's ever a press, so it's this view's to enable.
    override func delete(_ sender: Any?) {
        run(.remove)
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(delete(_:)) { return true }
        return super.canPerformAction(action, withSender: sender)
    }

    @objc private func previousEntry() { run(.up) }
    @objc private func nextEntry() { run(.down) }
    @objc private func openEntry() { run(.open) }
    @objc private func closeList() { run(.close) }

    private func run(_ key: ActivityKey) {
        KeyCommandActions.run { [weak self] in _ = self?.onKey(key) }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var unhandled: Set<UIPress> = []
        for press in presses {
            if let key = press.key,
               let activityKey = ActivityKey(hidUsage: key.keyCode.rawValue, modifiers: NavigationModifiers(key.modifierFlags)),
               onKey(activityKey) {
                handledPresses.insert(key.keyCode)
            } else {
                unhandled.insert(press)
            }
        }
        if !unhandled.isEmpty { super.pressesBegan(unhandled, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let rest = presses.filter { press in
            guard let code = press.key?.keyCode else { return true }
            return handledPresses.remove(code) == nil
        }
        if !rest.isEmpty { super.pressesEnded(rest, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let rest = presses.filter { press in
            guard let code = press.key?.keyCode else { return true }
            return handledPresses.remove(code) == nil
        }
        if !rest.isEmpty { super.pressesCancelled(rest, with: event) }
    }
}
#endif
