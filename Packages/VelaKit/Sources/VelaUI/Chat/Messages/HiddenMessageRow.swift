// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#endif
import SwiftUI
import VelaCore
import VelaIRC
import VelaTheme

// A message that says a hidden word (`chat.hiddenWords`) or was hidden by
// hand (Hide This Message) is one collapsed line, "Hidden message from
// wren · Show", until it's opened: by a click or tap, Return or Space with
// the keyboard's selection on it, or VoiceOver's Show Message. Opened, it's
// the message again, without link previews, for as long as the list is
// there. People you ignore aren't shown at all (`MessageDisplayBuilder`).

/// A hidden line: collapsed, or the message once opened.
struct HiddenLineRow: View {
    @Environment(MessageListController.self) private var controller
    let item: LineItem
    var textGeneration = 0
    var textStamp = 0
    var selection: RowSelection?

    var body: some View {
        if controller.revealedLines.contains(item.line.id) {
            MessageRow(item: item, textGeneration: textGeneration, textStamp: textStamp, selection: selection)
        } else {
            HiddenMessageRow(line: item.line, isSelected: selection != nil)
        }
    }
}

/// "Hidden message from wren · Show".
struct HiddenMessageRow: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(MessageListController.self) private var controller
    @Environment(UIState.self) private var uiState
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.messageRotorNamespace) private var rotorNamespace
    let line: ChatLine
    /// Selected with the keyboard (Return or Space opens it).
    var isSelected = false

    @State private var hovering = false

    var body: some View {
        let label = Self.label(for: line)
        let font = style.font(size: max(10, style.fontSize - 1))
        Button(action: show) {
            EventRowLayout(time: line.time, symbol: "eye.slash", symbolColorKey: ThemeKey.chatEvent) {
                let show = Text("Show").foregroundStyle(theme[ThemeKey.accentText]).underline(hovering)
                Text("\(Text(verbatim: label).foregroundStyle(theme[ThemeKey.chatEvent]))\(Text(verbatim: " · ").foregroundStyle(theme[ThemeKey.chatSecondaryForeground]))\(show)")
                    .font(font)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .background(hovering ? theme[ThemeKey.chatHoverBackground] : .clear)
            .background {
                if isSelected {
                    MessageSelectionHighlight()
                    SelectedRowAnchor(id: .line(line.id))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            // Not while scrolling (see `MessageRow`).
            controller.hoverChanged(inside, row: line.id) { if hovering != $0 { hovering = $0 } }
        }
        .helpUnlessHeld("Show the hidden message")
        .contextMenu { HiddenMessageMenuItems(line: line).menuIcons(.main) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityHint("Shows the message")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Show Message", show)
        .accessibilityActions {
            if controller.canReport(line) {
                Button("Report Message…") { controller.report(line, uiState: uiState) }
                Button(controller.isIgnoring(line) ? "Unignore \(line.nick ?? "")" : "Ignore \(line.nick ?? "")") {
                    controller.toggleIgnore(line)
                }
            }
        }
        .messageRotorEntry(line.id, in: rotorNamespace)
        .devTag(
            "Hidden message",
            tokens: [ThemeKey.chatEvent, ThemeKey.chatSecondaryForeground, ThemeKey.accentText, hovering ? ThemeKey.chatHoverBackground : nil].compactMap { $0 },
            font: font
        )
    }

    private func show() {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { controller.reveal(line) }
    }

    /// "Hidden message from wren".
    static func label(for line: ChatLine) -> String {
        guard let nick = line.nick, !nick.isEmpty else { return String(localized: "Hidden message") }
        return String(localized: "Hidden message from \(nick)")
    }
}

/// A hidden message's menu: Show it, report its sender, ignore them, and
/// for one hidden by hand, show it for good.
struct HiddenMessageMenuItems: View {
    @Environment(AppModel.self) private var app
    @Environment(MessageListController.self) private var controller
    @Environment(UIState.self) private var uiState
    let line: ChatLine

    var body: some View {
        Button {
            controller.reveal(line)
        } label: {
            Label("Show Message", systemImage: "eye")
        }
        if app.isHiddenByHand(line) {
            Button {
                app.unhideMessage(line)
            } label: {
                Label("Unhide Message", systemImage: "eye")
            }
        }
        if controller.canReport(line), let nick = line.nick {
            Divider()
            Button {
                controller.report(line, uiState: uiState)
            } label: {
                Label("Report Message…", systemImage: "exclamationmark.bubble")
            }
            Button {
                controller.toggleIgnore(line)
            } label: {
                Label(controller.isIgnoring(line) ? "Unignore \(nick)" : "Ignore \(nick)", systemImage: "eye.slash")
            }
        }
    }
}

// MARK: What messages' menus do

extension MessageListController {
    /// A hidden message that hasn't been opened.
    func isCollapsed(_ item: LineItem) -> Bool {
        item.isHidden && !revealedLines.contains(item.line.id)
    }

    /// Opens a hidden message (Show), and says what it says.
    func reveal(_ line: ChatLine) {
        revealedLines.insert(line.id)
        KeyboardAnnouncement.post(MentionAnnouncement.phrase(for: line))
    }

    /// Someone else's message, which can be reported and its sender
    /// ignored.
    func canReport(_ line: ChatLine) -> Bool {
        !line.isSelf && line.kind.isConversation && !(line.nick ?? "").isEmpty
    }

    /// Report Message…: the report sheet, with who to reach.
    func report(_ line: ChatLine, uiState: UIState) {
        uiState.reportRequest = ReportRequest(report: session.report(line, in: buffer), bufferID: buffer.id)
    }

    /// Hide Messages Like This…: the sheet, filled in with the text
    /// selected in the message, if any.
    func hideMessagesLike(_ line: ChatLine, uiState: UIState) {
        uiState.hideWordsRequest = HideWordsRequest(line: line, phrase: SelectedMessageText.phrase(in: line))
    }

    /// Whether `line`'s sender is ignored here.
    func isIgnoring(_ line: ChatLine) -> Bool {
        guard let nick = line.nick else { return false }
        return session.userMenuTarget(nick: nick, in: buffer, userHost: line.userHost).isIgnored
    }

    /// Ignores `line`'s sender, or stops ignoring them.
    func toggleIgnore(_ line: ChatLine) {
        guard let nick = line.nick, !nick.isEmpty else { return }
        let target = session.userMenuTarget(nick: nick, in: buffer, userHost: line.userHost)
        session.perform(target.isIgnored ? .unignore : .ignore, on: [target], in: buffer)
        KeyboardAnnouncement.post(target.isIgnored ? "No longer ignoring \(nick)" : "Ignoring \(nick)")
    }
}

/// The text selected in a message, for Hide Messages Like This…: on the
/// Mac, the selection in the message's text, when its menu was opened on
/// it. iPhone and iPad select text in a sheet of their own, so none.
@MainActor
enum SelectedMessageText {
    /// Longer selections are cut to this, as a phrase to hide.
    static let maxLength = 80

    static func phrase(in line: ChatLine) -> String? {
        #if os(macOS)
        guard let view = NSApp.keyWindow?.firstResponder as? NSView,
              let selected = view.accessibilitySelectedText()
        else { return nil }
        return phrase(selected, in: line)
        #else
        return nil
        #endif
    }

    /// `selected`, tidied, when it's from `line`'s text.
    static func phrase(_ selected: String, in line: ChatLine) -> String? {
        guard var phrase = HiddenWordsFilter.normalized(selected) else { return nil }
        let text = IRCFormatting.strip(line.text).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard text.localizedCaseInsensitiveContains(phrase) else { return nil }
        if phrase.count > maxLength { phrase = String(phrase.prefix(maxLength)) }
        return phrase
    }
}
