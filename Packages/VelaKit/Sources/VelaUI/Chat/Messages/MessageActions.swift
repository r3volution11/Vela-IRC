// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIntents
import VelaTheme

/// Slack-style actions floating at the top-right of the hovered message.
struct MessageHoverToolbar: View {
    @Environment(\.theme) private var theme
    @Environment(MessageListController.self) private var controller
    @Environment(UIState.self) private var uiState
    @Environment(\.tileID) private var tileID
    let line: ChatLine
    let links: [URL]
    @Binding var isPickerOpen: Bool

    var body: some View {
        HStack(spacing: 0) {
            if controller.canReact(to: line) {
                ForEach(EmojiRecents.frequent(count: 3), id: \.self) { emoji in
                    ToolbarButton(help: "React with \(emoji)") {
                        controller.addReaction(emoji, to: line)
                    } label: {
                        Text(emoji).font(.ui(size: 14))
                    }
                }
                ToolbarButton(help: "Add Reaction") {
                    isPickerOpen.toggle()
                } label: {
                    Image(systemName: "face.smiling")
                }
                #if os(macOS)
                // On iPad the message itself presents it (`TouchMessageMenu`).
                .popover(isPresented: $isPickerOpen, arrowEdge: .bottom) {
                    EmojiPickerView { controller.addReaction($0, to: line) }
                }
                #endif
            }
            if controller.canReply(to: line) {
                ToolbarButton(help: "Reply") {
                    controller.reply(to: line, uiState: uiState, tile: tileID)
                } label: {
                    Image(systemName: "arrowshape.turn.up.left")
                }
            }
            Menu {
                MessageMenuItems(line: line, links: links, includesReactions: false)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.ui(size: 13, weight: .medium))
                    .foregroundStyle(theme[ThemeKey.popoverForeground])
                    // At least a pointer's size; bigger with the glyph at
                    // larger text sizes on iPad (`Font.ui`).
                    .frame(minWidth: 28, minHeight: 26)
                    .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")
            .accessibilityLabel("More actions")
            // On the hovered message: by its line, with no view behind it
            // in the message list.
            .pressOpensMenu(uniqueIdentifier: "message-actions-\(line.id)")
        }
        .padding(2)
        .background(
            // The shadow on the shape alone: on the whole toolbar it would
            // render the buttons offscreen to find their outline.
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(theme[ThemeKey.popoverBackground])
                .shadow(color: shadowColor, radius: 5, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(theme[ThemeKey.popoverBorder], lineWidth: 1)
        )
        .devTag(
            "Message toolbar",
            tokens: [ThemeKey.popoverBackground, ThemeKey.popoverForeground, ThemeKey.popoverBorder],
            padding: EdgeInsets(top: 2, leading: 2, bottom: 2, trailing: 2)
        )
    }

    private var shadowColor: Color {
        theme.kind == .dark
            ? theme[ThemeKey.windowBackground].opacity(0.5)
            : theme[ThemeKey.popoverBorder].opacity(0.7)
    }
}

private struct ToolbarButton<Label: View>: View {
    @Environment(\.theme) private var theme
    let help: String
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            label()
                .font(.ui(size: 13, weight: .medium))
                .foregroundStyle(theme[ThemeKey.popoverForeground])
                .frame(minWidth: 28, minHeight: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(hovering ? theme[ThemeKey.chatHoverBackground] : .clear)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Items shared by the "More" menu and the right-click context menu, and on
/// iPhone and iPad the long-press menu.
struct MessageMenuItems: View {
    @Environment(MessageListController.self) private var controller
    @Environment(UIState.self) private var uiState
    @Environment(AppModel.self) private var app
    @Environment(\.tileID) private var tileID
    #if os(iOS)
    @Environment(\.openReactionPicker) private var openReactionPicker
    @Environment(\.openURL) private var openURL
    #endif
    let line: ChatLine
    let links: [URL]
    var includesReactions = true

    var body: some View {
        if includesReactions, controller.canReact(to: line) {
            reactions
        }
        if includesReactions, controller.canReply(to: line) {
            Button {
                controller.reply(to: line, uiState: uiState, tile: tileID)
            } label: {
                Label("Reply", systemImage: "arrowshape.turn.up.left")
            }
        }
        if includesReactions, controller.canReact(to: line) || controller.canReply(to: line) {
            Divider()
        }
        TranslationMessageMenuItems(line: line)
        if !line.isRedacted {
            Button {
                controller.copyText(of: line)
            } label: {
                Label("Copy Text", systemImage: "doc.on.doc")
            }
            #if os(iOS)
            Button {
                controller.selectingText = line
            } label: {
                Label("Select Text", systemImage: "selection.pin.in.out")
            }
            #endif
        }
        if !links.isEmpty, !line.isRedacted {
            linkItems
        }
        if let nick = line.nick {
            Button {
                controller.copyToPasteboard(nick)
            } label: {
                Label("Copy Nick", systemImage: "person.text.rectangle")
            }
            if !line.isSelf {
                Divider()
                Button {
                    fromItsTile { controller.message(nick) }
                } label: {
                    Label("Message \(nick)", systemImage: "bubble.left")
                }
                Button {
                    fromItsTile { controller.whois(nick) }
                } label: {
                    Label("Whois \(nick)", systemImage: "person.crop.circle.badge.questionmark")
                }
                .disabled(!controller.session.isConnected)
            } else {
                Divider()
            }
            // Everything else you can do to them: the user menu.
            Menu {
                NickUserMenu(nick: nick, userHost: line.userHost)
            } label: {
                Label(nick, systemImage: "person")
            }
        }
        // Someone else's message: report it, hide what's like it, or
        // ignore them.
        if controller.canReport(line), let nick = line.nick {
            Divider()
            Button {
                fromItsTile { controller.report(line, uiState: uiState) }
            } label: {
                Label("Report Message…", systemImage: "exclamationmark.bubble")
            }
            Button {
                fromItsTile { controller.hideMessagesLike(line, uiState: uiState) }
            } label: {
                Label("Hide Messages Like This…", systemImage: "text.badge.xmark")
            }
            Button {
                controller.toggleIgnore(line)
            } label: {
                Label(controller.isIgnoring(line) ? "Unignore \(nick)" : "Ignore \(nick)", systemImage: "eye.slash")
            }
        }
        if controller.canDelete(line) {
            Divider()
            Button(role: .destructive) {
                controller.confirmDelete(line)
            } label: {
                Label("Delete Message", systemImage: "trash")
            }
        }
    }

    /// The Mac: Add Reaction, with your eight most used. iPhone and iPad:
    /// your five most used in a row at the top, as Messages does, then the
    /// whole picker.
    @ViewBuilder
    private var reactions: some View {
        #if os(iOS)
        ControlGroup {
            ForEach(EmojiRecents.frequent(count: MessageMenuItems.paletteReactions), id: \.self) { emoji in
                Button {
                    controller.addReaction(emoji, to: line)
                } label: {
                    // VoiceOver names it by the emoji.
                    Text(emoji)
                }
            }
            if let openReactionPicker {
                Button {
                    openReactionPicker.open()
                } label: {
                    Label("More Reactions", systemImage: "face.smiling")
                }
            }
        }
        .controlGroupStyle(.palette)
        #else
        Menu {
            ForEach(EmojiRecents.frequent(count: 8), id: \.self) { emoji in
                Button(emoji) { controller.addReaction(emoji, to: line) }
            }
        } label: {
            Label("Add Reaction", systemImage: "face.smiling")
        }
        #endif
    }

    /// How many of your most used reactions the long-press menu offers.
    static let paletteReactions = 5

    /// Does `action`, which opens a conversation, sends, or ends in a
    /// message box, from the message's tile: a right-click or a touch and
    /// hold there made it the active one, but VoiceOver opens the menu
    /// without one (VO-Shift-M).
    private func fromItsTile(_ action: () -> Void) {
        TileActions.activateTile(showing: controller.buffer.id, app: app)
        action()
    }

    /// The Mac: Copy Link, for the link that was right-clicked or else the
    /// first (a click opens one). iPhone and iPad, where a tap on a small
    /// link can miss: Open, Copy and Share, or with several links, Open and
    /// Copy for each.
    @ViewBuilder
    private var linkItems: some View {
        #if os(macOS)
        if let link = links.first {
            Button {
                let copied = LinkClickMonitor.shared.contextLink(among: links) ?? link
                controller.copyToPasteboard(copied.absoluteString)
            } label: {
                Label("Copy Link", systemImage: "link")
            }
        }
        #else
        if links.count == 1, let link = links.first {
            Button {
                fromItsTile { openURL(link) }
            } label: {
                Label("Open Link", systemImage: "safari")
            }
            Button {
                controller.copyToPasteboard(link.absoluteString)
            } label: {
                Label("Copy Link", systemImage: "link")
            }
            ShareLink(item: link) {
                Label("Share Link…", systemImage: "square.and.arrow.up")
            }
        } else {
            Menu {
                ForEach(links, id: \.self) { link in
                    Button(LinkMenuTitle.title(for: link)) { fromItsTile { openURL(link) } }
                }
            } label: {
                Label("Open Link", systemImage: "safari")
            }
            Menu {
                ForEach(links, id: \.self) { link in
                    Button(LinkMenuTitle.title(for: link)) { controller.copyToPasteboard(link.absoluteString) }
                }
            } label: {
                Label("Copy Link", systemImage: "link")
            }
        }
        #endif
    }
}

/// A link as a menu item names it: its host and path, without the scheme,
/// `www.` or a trailing slash, shortened in the middle past 40 characters.
/// An IRC link says what it opens: "#linux on Libera.Chat".
nonisolated enum LinkMenuTitle {
    static let maxLength = 40

    static func title(for url: URL) -> String {
        if isIRC(url) { return shortened(ircTitle(for: url) ?? url.absoluteString) }
        guard let host = url.host(percentEncoded: false), !host.isEmpty else { return shortened(url.absoluteString) }
        var title = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let path = url.path(percentEncoded: false)
        if path != "/" { title += path }
        if title.hasSuffix("/") { title.removeLast() }
        return shortened(title)
    }

    /// An `irc://` or `ircs://` link.
    static func isIRC(_ url: URL) -> Bool {
        url.scheme.map { IRCLink.schemes.contains($0.lowercased()) } ?? false
    }

    /// What an IRC link opens, by the network's name as Vela knows it (or
    /// its address): "#linux on Libera.Chat", "alice on irc.example.org",
    /// "Libera.Chat". Nil for one Vela can't follow.
    static func ircTitle(for url: URL) -> String? {
        guard case .irc(let link) = VelaLink.parse(url) else { return nil }
        let network = link.network.name
        return switch link.target {
        case .channel(let name, _): "\(name) on \(network)"
        case .person(let nick): "\(nick) on \(network)"
        case .network: network
        }
    }

    static func shortened(_ text: String) -> String {
        guard text.count > maxLength else { return text }
        let head = (maxLength - 1) * 2 / 3
        let tail = maxLength - 1 - head
        return String(text.prefix(head)) + "…" + String(text.suffix(tail))
    }
}
