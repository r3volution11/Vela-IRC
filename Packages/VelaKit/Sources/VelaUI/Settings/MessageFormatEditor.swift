// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

// Settings → Messages → Layout → Custom → Write Your Own…: the custom
// layout's templates (`chat.messageTemplate`, `chat.actionTemplate`,
// `chat.noticeTemplate`), with buttons that insert each field and tag, a
// preview of sample messages in the current theme, and a plain line saying
// what's wrong with a template that has a problem. Edits are saved as
// they're typed, as Settings always saves; a template with a problem draws
// Name Above's until it's fixed.

struct MessageFormatEditor: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @CompactWidth private var isCompactWidth

    /// The template being edited, picked above it.
    @State private var kind: MessageTemplateKind = .message
    @State private var selections: [MessageTemplateKind: TextSelection] = [:]
    @FocusState private var focused: MessageTemplateKind?

    var body: some View {
        #if os(iOS)
        NavigationStack {
            ScrollView {
                content
                    .padding(20)
            }
            .navigationTitle("Message Format")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
                // Above the keyboard: what to insert where the cursor is.
                ToolbarItem(placement: .keyboard) {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) { insertButtons(compact: true) }
                            .padding(.horizontal, 4)
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .background(theme[ThemeKey.settingsBackground])
        }
        .sheetBackground(theme[ThemeKey.settingsBackground])
        #else
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                content
                    .padding(20)
            }
            HStack {
                resetMenu
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(ThemedButtonStyle(prominent: true))
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(width: 620)
        .frame(minHeight: 560, idealHeight: 680)
        .sheetBackground(theme[ThemeKey.settingsBackground])
        #endif
    }

    @ViewBuilder
    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            #if os(macOS)
            Text("Message Format")
                .font(.ui(size: 15, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.settingsForeground])
                .accessibilityAddTraits(.isHeader)
            #endif
            Text(verbatim: "Write how each message looks. Fields go in braces, like {nick}; **bold**, *italic*, `code` and a few tags style the rest. What people send always shows as they wrote it.")
                .font(.ui(size: 12))
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                .fixedSize(horizontal: false, vertical: true)
            editor
            #if os(iOS)
            resetMenu
            #endif
        }
        #if os(iOS)
        // Opened to type in: the message template has the keyboard, with the
        // insert buttons above it on an iPhone. Not on the Mac, where a
        // focused field selects all of its text and the first insert
        // button would replace it.
        .task { focused = .message }
        #endif
    }

    // MARK: The template

    /// One template at a time (Message, Action, Notice), picked above it,
    /// its nick width and the insert buttons under it, and the preview
    /// below.
    private var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Format for", selection: $kind) {
                ForEach(MessageTemplateKind.allCases, id: \.self) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: kind) { _, kind in focused = kind }
            TemplateTextField(kind: kind, text: source(kind), selection: selection(kind), focused: $focused)
            TemplateProblemLine(kind: kind, source: app.settings[kind.settingKey])
            NickWidthRow(text: source(kind), selection: selection(kind), undoTarget: app.settings)
            // On an iPhone they're above the keyboard instead.
            if !isCompactWidth {
                ChipFlowLayout(spacing: 6, lineSpacing: 6, centered: false) { insertButtons(compact: false) }
            }
            sectionTitle("Preview")
                .padding(.top, 6)
            MessageFormatSamples(templates: templates)
        }
    }

    // MARK: Inserting and resetting

    @ViewBuilder
    private func insertButtons(compact: Bool) -> some View {
        ForEach(TemplateInsertion.fields + TemplateInsertion.markup) { insertion in
            InsertChip(insertion: insertion, compact: compact) { insert(insertion) }
        }
        Menu {
            ForEach(MessageTemplate.ColorName.allCases, id: \.self) { name in
                Button(name.rawValue) { insert(TemplateInsertion.color(name)) }
            }
        } label: {
            NamedMenuLabel("Color", systemImage: "paintpalette", accessibilityName: "Insert a theme color", describesImage: false)
                .font(.ui(size: 12))
        }
        .menuStyle(.button)
        .fixedSize()
        .accessibilityLabel("Insert a theme color")
    }

    private var resetMenu: some View {
        Menu("Reset to") {
            ForEach(CustomMessageFormat.builtIn, id: \.self) { format in
                Button(format.title) { reset(to: format) }
            }
        }
        .menuStyle(.button)
        .fixedSize()
        .accessibilityHint("Replaces your templates with one of Vela's formats")
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.ui(size: 13, weight: .semibold))
            .foregroundStyle(theme[ThemeKey.settingsForeground])
            .accessibilityAddTraits(.isHeader)
    }

    private var templates: MessageTemplateSet {
        let settings = app.settings
        return MessageTemplateSet(sources: MessageTemplateSources(
            message: settings[.chatMessageTemplate],
            action: settings[.chatActionTemplate],
            notice: settings[.chatNoticeTemplate]
        ))
    }

    private func source(_ kind: MessageTemplateKind) -> Binding<String> {
        let settings = app.settings
        let key = kind.settingKey
        return Binding(get: { settings[key] }, set: { settings[key] = $0 })
    }

    private func selection(_ kind: MessageTemplateKind) -> Binding<TextSelection?> {
        Binding(get: { selections[kind] }, set: { selections[kind] = $0 })
    }

    /// Types `insertion` where the cursor is in the template, around what's
    /// selected for a tag, and puts the cursor after it (inside the tag when
    /// nothing was selected).
    private func insert(_ insertion: TemplateInsertion) {
        let binding = source(kind)
        let edit = TemplateInsertion.apply(insertion, to: binding.wrappedValue, selection: selections[kind]?.indices)
        binding.wrappedValue = edit.text
        selections[kind] = TextSelection(range: edit.selection)
        #if os(macOS)
        // A Mac field that takes the focus selects all its text, and the
        // next button would wrap or replace it: the cursor goes back where
        // the insertion left it once the field has the focus.
        if focused != kind {
            focused = kind
            let kind = kind
            Task { @MainActor in selections[kind] = TextSelection(range: edit.selection) }
        }
        #else
        focused = kind
        #endif
    }

    private func reset(to format: CustomMessageFormat) {
        guard let sources = format.templates else { return }
        for kind in MessageTemplateKind.allCases {
            app.settings[kind.settingKey] = sources[kind]
        }
        selections = [:]
    }
}

// MARK: - Inserting

/// Something the editor's buttons insert: a field, or a tag around what's
/// selected.
struct TemplateInsertion: Identifiable, Hashable {
    let id: String
    /// "{nick}", or for a tag, its name: "Bold".
    let title: String
    let systemImage: String?
    /// What VoiceOver says: "Insert {nick}".
    let spoken: String
    let before: String
    let after: String
    var shortcut: KeyboardShortcut?

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    static let fields: [TemplateInsertion] = [
        TemplateInsertion(id: "nick", title: "{nick}", systemImage: nil, spoken: "Insert the nick field", before: "{nick}", after: ""),
        TemplateInsertion(id: "mode", title: "{mode}", systemImage: nil, spoken: "Insert the mode field, the sender's status in the channel", before: "{mode}", after: ""),
        TemplateInsertion(id: "account", title: "{account}", systemImage: nil, spoken: "Insert the account field, the account the sender is logged in to", before: "{account}", after: ""),
        TemplateInsertion(id: "time", title: "{time}", systemImage: nil, spoken: "Insert the time field", before: "{time}", after: ""),
        TemplateInsertion(id: "timePattern", title: "{time:HH:mm:ss}", systemImage: nil, spoken: "Insert the time field with a pattern of its own", before: "{time:HH:mm:ss}", after: ""),
        TemplateInsertion(id: "text", title: "{text}", systemImage: nil, spoken: "Insert the text field, where the message goes", before: "{text}", after: ""),
    ]

    static let markup: [TemplateInsertion] = [
        TemplateInsertion(id: "bold", title: "Bold", systemImage: "bold", spoken: "Bold", before: "**", after: "**", shortcut: KeyboardShortcut("b", modifiers: .command)),
        TemplateInsertion(id: "italic", title: "Italic", systemImage: "italic", spoken: "Italic", before: "*", after: "*", shortcut: KeyboardShortcut("i", modifiers: .command)),
        TemplateInsertion(id: "code", title: "Code", systemImage: "chevron.left.forwardslash.chevron.right", spoken: "Code", before: "`", after: "`"),
        TemplateInsertion(id: "underline", title: "Underline", systemImage: "underline", spoken: "Underline", before: "<u>", after: "</u>", shortcut: KeyboardShortcut("u", modifiers: .command)),
        TemplateInsertion(id: "small", title: "Small", systemImage: "textformat.size.smaller", spoken: "Small", before: "<small>", after: "</small>"),
        TemplateInsertion(id: "lineBreak", title: "Line Break", systemImage: "return", spoken: "Insert a line break", before: "<br>", after: "", shortcut: KeyboardShortcut(.return, modifiers: [.shift, .command])),
    ]

    static func color(_ name: MessageTemplate.ColorName) -> TemplateInsertion {
        TemplateInsertion(
            id: "color-\(name.rawValue)", title: name.rawValue, systemImage: nil,
            spoken: "Color \(name.rawValue)", before: "<span class=\"\(name.rawValue)\">", after: "</span>"
        )
    }

    /// `text` with `insertion` typed over `selection` (at the end when
    /// there's none): a field replaces what's selected, a tag goes around
    /// it. The selection after: after a field, or after what the tag holds.
    static func apply(_ insertion: TemplateInsertion, to text: String, selection: TextSelection.Indices?) -> (text: String, selection: Range<String.Index>) {
        var range = text.endIndex..<text.endIndex
        if case .selection(let selected)? = selection,
           selected.lowerBound >= text.startIndex, selected.upperBound <= text.endIndex {
            range = selected
        }
        let selected = insertion.after.isEmpty ? "" : String(text[range])
        var result = text
        result.replaceSubrange(range, with: insertion.before + selected + insertion.after)
        let offset = text.distance(from: text.startIndex, to: range.lowerBound) + insertion.before.count + selected.count
        let cursor = result.index(result.startIndex, offsetBy: offset)
        return (result, cursor..<cursor)
    }
}

/// One insert button: a field in monospace, or a tag's symbol.
private struct InsertChip: View {
    @Environment(\.theme) private var theme
    let insertion: TemplateInsertion
    let compact: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let symbol = insertion.systemImage {
                    if compact {
                        Image(systemName: symbol)
                    } else {
                        Label(insertion.title, systemImage: symbol)
                            .labelStyle(.titleAndIcon)
                    }
                } else {
                    Text(verbatim: insertion.title)
                        .font(.ui(size: 12, design: .monospaced))
                }
            }
            .font(.ui(size: 12))
            .foregroundStyle(theme[ThemeKey.settingsForeground])
            .padding(.horizontal, 9)
            // On iPhone and iPad, a finger's size.
            .padding(.vertical, Platform.isMac ? 4 : 9)
            .background(theme[ThemeKey.settingsControlBackground], in: Capsule())
            .overlay(Capsule().strokeBorder(theme[ThemeKey.settingsBorder], lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(insertion.spoken)
        .helpUnlessHeld(insertion.shortcut.map { "\(insertion.spoken) (\(Self.describe($0)))" } ?? insertion.spoken)
        .modifier(OptionalShortcut(shortcut: insertion.shortcut))
    }

    static func describe(_ shortcut: KeyboardShortcut) -> String {
        var text = ""
        if shortcut.modifiers.contains(.shift) { text += "⇧" }
        if shortcut.modifiers.contains(.command) { text += "⌘" }
        text += shortcut.key == .return ? "↩" : String(shortcut.key.character).uppercased()
        return text
    }
}

private struct OptionalShortcut: ViewModifier {
    let shortcut: KeyboardShortcut?

    func body(content: Content) -> some View {
        if let shortcut {
            content.keyboardShortcut(shortcut)
        } else {
            content
        }
    }
}

// MARK: - The template's field

/// A template's text: monospaced, nothing corrected or capitalized, with
/// the theme's focus ring.
private struct TemplateTextField: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    let kind: MessageTemplateKind
    @Binding var text: String
    @Binding var selection: TextSelection?
    var focused: FocusState<MessageTemplateKind?>.Binding

    var body: some View {
        let isFocused = focused.wrappedValue == kind
        TextField(
            "\(kind.title) format", text: $text, selection: $selection,
            prompt: Text(verbatim: kind == .message ? "<{nick}> {text}" : "Empty: like a message")
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground].dimmed(0.75, increasesContrast: increasesContrast))
        )
        .accessibilityLabel("\(kind.title) format")
        .textFieldStyle(.plain)
        .font(.ui(size: 13, design: .monospaced))
        .foregroundStyle(theme[ThemeKey.settingsForeground])
        .autocorrectionDisabled()
        #if os(iOS)
        .textInputAutocapitalization(.never)
        .keyboardType(.asciiCapable)
        #endif
        .focused(focused, equals: kind)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(theme[ThemeKey.settingsBackground]))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(isFocused ? theme[ThemeKey.focusBorder] : theme[ThemeKey.settingsBorder], lineWidth: isFocused ? 1.5 : 1)
        )
        .devTag(
            "Template field",
            tokens: [ThemeKey.settingsBackground, ThemeKey.settingsForeground, isFocused ? ThemeKey.focusBorder : ThemeKey.settingsBorder]
        )
    }
}

// MARK: - The nick width

/// Under the template: its nick width (`{nick:N}`), Off or 1 to 40
/// characters, with a stepper that writes it in the template's text, on
/// its first nick (or the one with a width). Up from Off starts at 10, and
/// down from 1 is Off. Without a nick it stays where it is, so typing
/// doesn't move it, and can't be changed. One adjustable element for
/// VoiceOver, the stepper's own.
struct NickWidthRow: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    @Environment(\.undoManager) private var undoManager
    @LargeText private var isLargeText
    @Binding var text: String
    /// The field's cursor, kept in place in the text around a change.
    @Binding var selection: TextSelection?
    /// What a change is registered with the window's undo under.
    let undoTarget: AnyObject

    var body: some View {
        let field = MessageTemplate.nickField(in: text)
        let width = field?.width
        let value = Self.describe(width)
        // At the accessibility text sizes on iPhone and iPad each is on a
        // line of its own, at the leading edge: the label, the value under
        // it, whole, and the stepper under that.
        let layout = isLargeText
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        let controls = isLargeText
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        layout {
            Text("Nick width")
                .font(.ui(size: 13))
                .foregroundStyle(theme[ThemeKey.settingsForeground])
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            controls {
                Text(value)
                    .font(.ui(size: 13).monospacedDigit())
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    .accessibilityHidden(true)
                // Its title is VoiceOver's label, once: another label as
                // well is read after it on the Mac ("Nick width, Nick width").
                Stepper(
                    "Nick width",
                    onIncrement: field != nil && width != MessageTemplate.nickWidths.upperBound
                        ? { set(MessageTemplate.nickWidth(steppingUpFrom: width)) } : nil,
                    onDecrement: width != nil
                        ? { set(MessageTemplate.nickWidth(steppingDownFrom: width)) } : nil
                )
                .labelsHidden()
                .accessibilityValue(value)
                .accessibilityHint(field == nil ? "Add {nick} to the format to give it a width." : "")
            }
            // Beside the label, their room first, so the value stays on one
            // line on an iPhone; the label has what's left.
            .layoutPriority(1)
        }
        .disabled(field == nil)
        .opacity(field == nil ? ContrastStrength.secondaryOpacity(0.5, increasesContrast: increasesContrast) : 1)
        .devTag("Nick width", tokens: [ThemeKey.settingsForeground, ThemeKey.settingsSecondaryForeground])
    }

    /// "Off", "1 character", "8 characters".
    static func describe(_ width: Int?) -> String {
        guard let width else { return "Off" }
        return width == 1 ? "1 character" : "\(width) characters"
    }

    /// The template with `width` on its nick, as one change that Undo
    /// takes back, with the cursor where it was in the text around it.
    private func set(_ width: Int?) {
        guard let edit = MessageTemplate.nickWidthEdit(width, in: text) else { return }
        #if os(macOS)
        // While the field is being typed in, through its editor: the change
        // is the field's own, which its Undo takes back in turn with the
        // typing, and the cursor moves with the text after it.
        let editing = { (window: NSWindow?) -> NSTextView? in
            guard let editor = window?.firstResponder as? NSTextView, editor.isFieldEditor, editor.string == text else { return nil }
            return editor
        }
        if let editor = editing(NSApp.keyWindow) ?? NSApp.windows.lazy.compactMap(editing).first {
            let range = NSRange(edit.range, in: text)
            editor.breakUndoCoalescing()
            Self.undoGroup(editor.undoManager) {
                guard editor.shouldChangeText(in: range, replacementString: edit.replacement) else { return }
                editor.textStorage?.replaceCharacters(in: range, with: edit.replacement)
                editor.didChangeText()
            }
            editor.breakUndoCoalescing()
            return
        }
        #else
        // The same on iPhone and iPad, in the field as typing is. UIKit
        // leaves the cursor after the change: it goes back to its place in
        // the text around it (offsets in UTF-16, as UITextInput counts).
        let start = text.utf16.distance(from: text.startIndex, to: edit.range.lowerBound)
        let removed = text[edit.range].utf16.count, inserted = edit.replacement.utf16.count
        if let field = Self.editingField(text),
           let from = field.position(from: field.beginningOfDocument, offset: start),
           let to = field.position(from: from, offset: removed),
           let range = field.textRange(from: from, to: to) {
            let cursor = field.selectedTextRange.map {
                (field.offset(from: field.beginningOfDocument, to: $0.start), field.offset(from: field.beginningOfDocument, to: $0.end))
            }
            Self.undoGroup(field.undoManager) { field.replace(range, withText: edit.replacement) }
            let moved = { (offset: Int) -> Int in
                offset <= start ? offset : offset >= start + removed ? offset - removed + inserted : start + inserted
            }
            if let cursor,
               let lower = field.position(from: field.beginningOfDocument, offset: moved(cursor.0)),
               let upper = field.position(from: field.beginningOfDocument, offset: moved(cursor.1)) {
                field.selectedTextRange = field.textRange(from: lower, to: upper)
            }
            return
        }
        #endif
        let change = Change(
            start: text.distance(from: text.startIndex, to: edit.range.lowerBound),
            removed: String(text[edit.range]), inserted: edit.replacement
        )
        Self.apply(change, to: $text, selection: $selection, undoManager: undoManager, target: undoTarget)
    }

    #if os(iOS)
    /// The template's field while it's being typed in: the key window's
    /// first responder, holding `text`.
    private static func editingField(_ text: String) -> UITextField? {
        func find(_ view: UIView) -> UITextField? {
            if let field = view as? UITextField, field.isFirstResponder, field.text == text { return field }
            return view.subviews.lazy.compactMap(find).first
        }
        let windows = UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        return windows.first(where: \.isKeyWindow).flatMap(find)
    }
    #endif

    /// One change to the template's text: at `start`, in characters,
    /// `removed` (`{nick}`) becomes `inserted` (`{nick:10}`).
    struct Change: Equatable {
        let start: Int
        let removed: String
        let inserted: String

        /// The change that undoes this one.
        var reversed: Change { Change(start: start, removed: inserted, inserted: removed) }

        /// The text with the change made, or nil when it isn't the text
        /// the change was for (it's been typed in since).
        func applied(to text: String) -> String? {
            guard start >= 0, start + removed.count <= text.count else { return nil }
            let lower = text.index(text.startIndex, offsetBy: start)
            let upper = text.index(lower, offsetBy: removed.count)
            guard text[lower..<upper] == removed else { return nil }
            var changed = text
            changed.replaceSubrange(lower..<upper, with: inserted)
            return changed
        }

        /// Where a cursor at `offset` before the change is after it: the
        /// text around it is the same, so it keeps its place there, and
        /// goes to the end of what changed when it was inside it.
        func moving(_ offset: Int) -> Int {
            if offset <= start { return offset }
            if offset >= start + removed.count { return offset - removed.count + inserted.count }
            return start + inserted.count
        }

        /// `selection` in `old`, where it is once the change is made.
        func moving(_ selection: TextSelection?, in old: String, to new: String) -> TextSelection? {
            guard case .selection(let range)? = selection?.indices,
                  range.lowerBound >= old.startIndex, range.upperBound <= old.endIndex
            else { return selection }
            func place(_ index: String.Index) -> String.Index {
                let offset = moving(old.distance(from: old.startIndex, to: index))
                return new.index(new.startIndex, offsetBy: min(max(offset, 0), new.count))
            }
            return TextSelection(range: place(range.lowerBound)..<place(range.upperBound))
        }
    }

    /// `change` made to the template's text, registered with `undoManager`
    /// (whose undo makes the change back), with the cursor kept in the
    /// text around it.
    private static func apply(
        _ change: Change, to text: Binding<String>, selection: Binding<TextSelection?>,
        undoManager: UndoManager?, target: AnyObject
    ) {
        let old = text.wrappedValue
        guard let new = change.applied(to: old), new != old else { return }
        let cursor = change.moving(selection.wrappedValue, in: old, to: new)
        text.wrappedValue = new
        selection.wrappedValue = cursor
        undoGroup(undoManager) {
            undoManager?.registerUndo(withTarget: target) { _ in
                MainActor.assumeIsolated {
                    apply(change.reversed, to: text, selection: selection, undoManager: undoManager, target: target)
                }
            }
        }
    }

    /// `body`'s undo as a step of its own, Nick Width. A click's is in the
    /// group AppKit makes for its event; VoiceOver's increment isn't an
    /// event, so without one of its own it would take in what's typed
    /// next, and one Undo would take back both.
    private static func undoGroup(_ undoManager: UndoManager?, _ body: () -> Void) {
        // Undoing or redoing, what's registered is the way back, in the
        // group the undo manager has open for it.
        guard let undoManager, !undoManager.isUndoing, !undoManager.isRedoing else { return body() }
        let ownGroup = undoManager.groupsByEvent && undoManager.groupingLevel == 0
        if ownGroup { undoManager.groupsByEvent = false }
        undoManager.beginUndoGrouping()
        body()
        undoManager.setActionName("Nick Width")
        undoManager.endUndoGrouping()
        if ownGroup { undoManager.groupsByEvent = true }
    }
}

/// What's wrong with a template, or a word on how it's used; nothing when
/// it's fine. Said to VoiceOver once typing pauses.
struct TemplateProblemLine: View {
    @Environment(\.theme) private var theme
    let kind: MessageTemplateKind
    let source: String

    var body: some View {
        let state = Self.state(kind: kind, source: source)
        Group {
            switch state {
            case .fine:
                EmptyView()
            case .usesMessage:
                note("Empty, so \(kind == .action ? "actions" : "notices") use the message format.", symbol: "arrow.turn.down.right", key: ThemeKey.settingsSecondaryForeground)
            case .stylesText:
                note("Markup around {text} is left out: messages keep their own formatting.", symbol: "info.circle", key: ThemeKey.settingsSecondaryForeground)
            case .problem(let problem):
                note("\(problem.message) \(CustomMessageFormat.fallback.title) shows until it's fixed.", symbol: "exclamationmark.triangle.fill", key: ThemeKey.statusWarning)
            }
        }
        .task(id: state) {
            // Once typing pauses, not on every key.
            guard case .problem(let problem) = state else { return }
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            StatusAnnouncement.post("\(kind.title) format: \(problem.message)")
        }
    }

    private func note(_ text: String, symbol: String, key: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: symbol)
                .foregroundStyle(theme[key])
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(theme[ThemeKey.settingsForeground])
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.ui(size: 12))
        .accessibilityElement(children: .combine)
    }

    enum State: Hashable {
        case fine
        case usesMessage
        case stylesText
        case problem(MessageTemplateProblem)
    }

    static func state(kind: MessageTemplateKind, source: String) -> State {
        if kind != .message, source.allSatisfy(\.isWhitespace) { return .usesMessage }
        switch MessageTemplate.parse(source) {
        case .success(let template): return template.stylesText ? .stylesText : .fine
        case .failure(let problem): return .problem(problem)
        }
    }
}

// MARK: - Samples

/// Sample messages drawn with `templates` as the list would draw them: a
/// message, an action, a notice, a mention of you, and a long nick with a
/// message that wraps.
struct MessageFormatSamples: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(\.underlinesLinks) private var underlinesLinks
    let templates: MessageTemplateSet

    private struct Sample: Identifiable {
        let id: Int
        let kind: MessageTemplateKind
        let nick: String
        let text: String
        /// Before the preview's clock.
        let minutesAgo: Int
        var mentionsYou = false
        /// `{mode}`, with the rank VoiceOver says for it.
        var mode = ""
        var rank: String?
        /// `{account}`: some are logged in, some aren't.
        var account: String?
    }

    private static let samples: [Sample] = [
        Sample(id: 0, kind: .message, nick: "alice", text: "has anyone tried the new tiles?", minutesAgo: 4, mode: "@", rank: "operator", account: "alice"),
        Sample(id: 1, kind: .action, nick: "bob", text: "waves at everyone", minutesAgo: 3, mode: "+", rank: "voiced", account: "bobby"),
        Sample(id: 2, kind: .notice, nick: "NickServ", text: "This nickname is registered.", minutesAgo: 3),
        Sample(id: 3, kind: .message, nick: "carol", text: "doug: could you look at the build?", minutesAgo: 2, mentionsYou: true, account: "carol"),
        Sample(id: 4, kind: .message, nick: "a_rather_long_nickname", text: "a longer message, so you can see where it wraps onto a second line and how the format sits beside it", minutesAgo: 1),
    ]

    /// 9:41 today, or the demo's clock.
    private static var now: Date {
        if DemoClock.isSet { return DemoClock.now }
        return Calendar.current.date(bySettingHour: 9, minute: 41, second: 7, of: Date()) ?? Date()
    }

    var body: some View {
        let palette = MessageTextPalette.cached(theme: theme, style: style)
        let options = MessageTextOptions(renderFormatting: style.renderFormatting, selfNick: "doug", underlinesLinks: underlinesLinks)
        let now = Self.now
        VStack(alignment: .leading, spacing: style.messageSpacing) {
            ForEach(Self.samples) { sample in
                row(sample, palette: palette, options: options, now: now)
            }
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme[ThemeKey.chatBackground])
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(theme[ThemeKey.settingsBorder]))
    }

    private func row(_ sample: Sample, palette: MessageTextPalette, options: MessageTextOptions, now: Date) -> some View {
        let time = now.addingTimeInterval(Double(-sample.minutesAgo * 60))
        func parts(mode: String) -> MessageTemplateParts {
            MessageTemplateRenderer.parts(
                kind: sample.kind, nick: sample.nick, mode: mode, account: sample.account, time: time,
                nickColor: theme.nickDisplayColor(sample.nick, isSelf: false, colorNicks: style.colorNicks, in: nil),
                templates: templates, style: style, theme: theme
            )
        }
        // The message as the list renders one: Vela's renderer, never the
        // template's parser.
        let message = MessageTextRenderer.render(sample.text, palette: palette, options: options).attributed
        let filled = parts(mode: sample.mode)
        let composed = filled.composed(with: message)
        // Read as it's drawn, but a status in words: "@" would be "at", and
        // a nick cut short in its column whole.
        let spoken = templates[sample.kind].contains(.mode) && !sample.mode.isEmpty
            ? parts(mode: " \(sample.rank ?? sample.mode) ").composed(with: message)
            : composed
        let baseColor = switch sample.kind {
        case .message: ThemeKey.chatForeground
        case .action: ThemeKey.chatAction
        case .notice: ThemeKey.chatNotice
        }
        func sampleText(_ text: AttributedString) -> some View {
            Text(text)
                .font(style.bodyFont)
                .italic(sample.kind == .action)
                .foregroundStyle(theme[baseColor])
                .lineSpacing(style.lineSpacing)
                .fixedSize(horizontal: false, vertical: true)
        }
        return Group {
            if let column = filled.column {
                // A nick width: the header, the column's line, the footer.
                VStack(alignment: .leading, spacing: 1) {
                    if let header = filled.header { sampleText(header) }
                    NickColumnLine(column: column, italic: sample.kind == .action) {
                        sampleText(message + (filled.suffix ?? AttributedString()))
                    }
                    if let footer = filled.footer { sampleText(footer) }
                }
            } else {
                sampleText(composed)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 2)
        .background { if sample.mentionsYou { theme[ThemeKey.chatHighlightBackground] } }
        .overlay(alignment: .leading) {
            if sample.mentionsYou {
                Rectangle().fill(theme[ThemeKey.chatHighlightBorder]).frame(width: 3)
            }
        }
        // As it reads, punctuation and all: what the format looks like.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(spoken.characters).replacingOccurrences(of: "\n", with: ", "))
    }
}

// MARK: - The format row

/// Settings → Messages, under the layouts while Custom is chosen: which
/// format it draws messages in, and Write Your Own… to open the editor.
struct CustomFormatRow: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.chatStyle) private var style
    @State private var editing = false

    var body: some View {
        let settings = app.settings
        let format = settings[.chatCustomFormat]
        SettingsCard {
            SettingsRow("Format", detail: format == .custom ? "Your own templates." : format.example, labelsControl: true) {
                HStack(spacing: 8) {
                    Picker("Message format", selection: Binding(get: { format }, set: choose)) {
                        ForEach(CustomMessageFormat.builtIn, id: \.self) { format in
                            Text(format.title).tag(format)
                        }
                        Divider()
                        Text("Write Your Own…").tag(CustomMessageFormat.custom)
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .fixedSize()
                    if format == .custom {
                        Button("Edit…") { editing = true }
                            .buttonStyle(ThemedButtonStyle())
                    }
                }
            }
            if format == .custom, let problem = style.customTemplates.problems.sorted(by: { $0.key.rawValue < $1.key.rawValue }).first {
                SettingsCallout(
                    .warning,
                    "Your \(problem.key.title.lowercased()) format has a problem",
                    message: "\(problem.value.message) Until it's fixed, \(CustomMessageFormat.fallback.title) shows instead."
                ) {
                    Button("Edit…") { editing = true }
                        .buttonStyle(ThemedButtonStyle())
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 11)
            }
        }
        .sheet(isPresented: $editing) {
            MessageFormatEditor()
                .sheetCorners()
                .takesKeysFromBehind()
        }
        .onAppear {
            // Demo mode's --format-editor opens the editor.
            if uiState.demoFormatEditor {
                uiState.demoFormatEditor = false
                editing = true
            }
        }
    }

    /// Picking a format. Write Your Own… starts from the format that was
    /// showing, unless you've written templates before, and opens the
    /// editor.
    private func choose(_ format: CustomMessageFormat) {
        let settings = app.settings
        let previous = settings[.chatCustomFormat]
        guard format == .custom else {
            settings[.chatCustomFormat] = format
            return
        }
        if Self.templatesUntouched(settings), let sources = previous.templates {
            for kind in MessageTemplateKind.allCases {
                settings[kind.settingKey] = sources[kind]
            }
        }
        settings[.chatCustomFormat] = .custom
        editing = true
    }

    /// Whether the three templates are as Vela ships them.
    static func templatesUntouched(_ settings: SettingsStore) -> Bool {
        MessageTemplateKind.allCases.allSatisfy { settings.value(forKey: $0.settingKey.key) == nil }
    }
}
