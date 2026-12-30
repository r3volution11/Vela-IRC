// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIntelligence
import VelaTheme

/// A message's translation, under its text: the translated text in the
/// quieter secondary color, then a small "Translated from Japanese" caption
/// whose menu hides it or translates it again. Shows nothing until the line
/// is translated, or once its message is deleted. VoiceOver hears it as
/// part of the message ("translated from Japanese: …"), whose actions have
/// the caption's menu.
struct MessageTranslationView: View {
    @Environment(TranslationStore.self) private var store
    let line: ChatLine

    var body: some View {
        if !line.isRedacted, let state = store.state(for: line.id), state.isShowing {
            TranslationContent(line: line, state: state)
                .foldedIntoMessageForVoiceOver()
        }
    }
}

private struct TranslationContent: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    let line: ChatLine
    let state: LineTranslationState

    var body: some View {
        switch state {
        case .translating(let source):
            HStack(spacing: 5) {
                ProgressView()
                    .controlSize(.mini)
                Text("Translating from \(source.translationDisplayName())…")
            }
            .font(captionFont)
            .foregroundStyle(theme[ThemeKey.chatTimestamp])
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Translating from \(source.translationDisplayName())")
        case .translated(let text, let source):
            VStack(alignment: .leading, spacing: 3) {
                Text(text)
                    .font(style.bodyFont)
                    .italic(line.kind == .action)
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                    .lineSpacing(style.lineSpacing)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    // An element of its own, which the label then names: a
                    // label straight on selectable text that appears after
                    // an accessibility app (Voice Control, Switch Control,
                    // Accessibility Inspector) has read the window sends
                    // SwiftUI recursing until the stack overflows. Mouse
                    // selection is unchanged; selecting inside it from an
                    // accessibility app isn't offered, as with the message.
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Translated from \(source.translationDisplayName()): \(text)")
                    .accessibilityActions { TranslationOptions(line: line) }
                    // Right-clicking it opens the message's menu.
                    .contextClicksOpenMenu()
                TranslationCaption(line: line, title: "Translated from \(source.translationDisplayName())", systemImage: "translate")
            }
        case .failed(let reason, let source):
            TranslationCaption(
                line: line,
                title: "Couldn't translate from \(source.translationDisplayName())",
                systemImage: "exclamationmark.triangle",
                detail: reason
            )
        case .hidden:
            EmptyView()
        }
    }

    private var captionFont: Font { style.font(size: max(9, style.fontSize - 2.5)) }
}

/// "Translated from Japanese ⌄": a quiet caption that opens the
/// translation's menu.
private struct TranslationCaption: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    let line: ChatLine
    let title: String
    let systemImage: String
    var detail: String?

    @State private var hovering = false

    var body: some View {
        Menu {
            TranslationOptions(line: line)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .imageScale(.small)
                Text(title)
                Image(systemName: "chevron.down")
                    .font(.system(size: max(7, style.fontSize - 6), weight: .semibold))
                    .opacity(hovering ? 1 : 0.6)
            }
            .font(style.font(size: max(9, style.fontSize - 2.5)))
            .foregroundStyle(theme[hovering ? ThemeKey.chatSecondaryForeground : ThemeKey.chatTimestamp])
            .contentShape(Rectangle())
            .menuLabelIsOneElement()
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { hovering = $0 }
        .help(detail ?? title)
        .accessibilityLabel(detail.map { "\(title). \($0)" } ?? title)
        .accessibilityHint("Shows translation options")
        // Under its message: by its line, with no view behind each row.
        .pressOpensMenu(uniqueIdentifier: "translation-menu-\(line.id)")
    }
}

/// Hide Translation and Translate Again (Try Again after a failure), for
/// the caption's menu and VoiceOver.
private struct TranslationOptions: View {
    @Environment(TranslationStore.self) private var store
    @Environment(\.translationContext) private var context
    @Environment(MessageListController.self) private var controller
    let line: ChatLine

    var body: some View {
        let failed = if case .failed = store.state(for: line.id) { true } else { false }
        Button(failed ? "Try Again" : "Translate Again") {
            guard let context else { return }
            store.translateAgain(line, in: controller.buffer, context: context)
        }
        .disabled(context == nil)
        Button("Hide Translation") { store.hide(line.id) }
    }
}

// MARK: Message menus

/// "Translate" (or "Hide Translation") in a message's context menu and its
/// hover "More" menu. Only for other people's lines detected in another
/// language than the one translated into.
struct TranslationMessageMenuItems: View {
    @Environment(TranslationStore.self) private var store
    @Environment(\.translationContext) private var context
    @Environment(MessageListController.self) private var controller
    let line: ChatLine

    var body: some View {
        if let context, let action = store.messageAction(for: line, in: controller.buffer, context: context) {
            Button {
                store.perform(action, on: line, context: context)
            } label: {
                if action == .hide {
                    Label("Hide Translation", systemImage: "translate")
                } else {
                    Label("Translate", systemImage: "translate")
                }
            }
        }
    }
}

extension TranslationStore {
    /// What a message's Translate item (or T on a selected message) does.
    enum MessageAction: Equatable {
        case hide
        case translate(from: Locale.Language)
    }

    /// Hide the translation showing under `line`, or translate it when
    /// it's someone else's line in another language; nil when neither.
    func messageAction(for line: ChatLine, in buffer: BufferModel, context: TranslationContext) -> MessageAction? {
        guard !line.isRedacted else { return nil }
        if state(for: line.id)?.isShowing == true { return .hide }
        return offer(for: line, in: buffer, context: context).map { .translate(from: $0) }
    }

    func perform(_ action: MessageAction, on line: ChatLine, context: TranslationContext) {
        switch action {
        case .hide: hide(line.id)
        case .translate(let source): translate(line, from: source, context: context)
        }
    }
}

/// The same for VoiceOver: the message's actions
/// (`MessageAccessibility.actions(_:)`), with the caption's menu too,
/// which VoiceOver doesn't reach while it reads the translation as part of
/// the message.
extension TranslationStore {
    /// What the message's actions offer for `line`'s translation. Unlike
    /// menu content, actions are built with every row while an
    /// accessibility client runs, so this never detects a language itself:
    /// a line looked at before offers Translate when the menu would; one
    /// not looked at yet offers it too, and looks when it's chosen
    /// (`translateForVoiceOver`).
    func voiceOverOffer(for line: ChatLine, context: TranslationContext?) -> MessageActionContext.Translation {
        guard let context, !line.isRedacted else { return .none }
        switch state(for: line.id) {
        case .translating: return .translating
        case .translated: return .translated
        case .failed: return .failed
        case .hidden, nil:
            if case .none = knownOffer(for: line, context: context) { return .none }
            return .offered
        }
    }

    /// VoiceOver's Translate: on a line whose language wasn't known, looks
    /// now, and says so when there's nothing to translate.
    func translateForVoiceOver(_ line: ChatLine, in buffer: BufferModel, context: TranslationContext) {
        if case .translate(let source) = knownOffer(for: line, context: context) {
            translate(line, from: source, context: context)
            return
        }
        if let source = offer(for: line, in: buffer, context: context) {
            translate(line, from: source, context: context)
            return
        }
        let detected = detectedLanguage(of: line, in: buffer)
        let message = if let detected, detected.isSameTranslationLanguage(as: context.target) {
            "Already in \(context.target.translationDisplayName())"
        } else {
            "No translation for this message"
        }
        AccessibilityNotification.Announcement(message).post()
    }
}

// MARK: Automatic translation

extension View {
    /// Translates `line` when it appears in a buffer that translates
    /// automatically, or when the buffer starts to. Rows only exist near
    /// the visible part of the list, so this never reaches far back into
    /// history. Also tells the store which rows are on screen (a new target
    /// redoes only those at once) and drops the translation of a message
    /// that gets deleted. A hidden message opened with Show
    /// (`isHidden`) isn't translated by itself: hidden messages go to no
    /// one.
    @ViewBuilder
    func autoTranslation(for line: ChatLine, isHidden: Bool = false) -> some View {
        if isHidden {
            self
        } else {
            modifier(AutoTranslationModifier(line: line))
        }
    }
}

private struct AutoTranslationModifier: ViewModifier {
    @Environment(TranslationStore.self) private var store
    @Environment(\.translationContext) private var context
    @Environment(MessageListController.self) private var controller
    let line: ChatLine

    func body(content: Content) -> some View {
        content
            .onChange(of: context?.isAutomatic == true ? context : nil, initial: true) { _, context in
                guard let context else { return }
                store.autoTranslate(line, in: controller.buffer, context: context)
            }
            .onAppear { store.rowAppeared(line, context: context) }
            .onDisappear { store.rowDisappeared(line.id) }
            .onChange(of: line.isRedacted) { _, redacted in
                if redacted { store.forget(line.id) }
            }
    }
}
