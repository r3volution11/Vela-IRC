// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import UIKit
import VelaCore
import VelaTheme

/// Select Text, from a message's long-press menu on iPhone and iPad: the
/// message in a sheet, where any part of it can be selected, then copied,
/// looked up, translated or shared from the system's own menu.
///
/// In the list, a long press opens the message's menu, and text there
/// could only be selected whole anyway. Here it's a text view, drawn as
/// the list draws it (the theme's colors, IRC formatting, nick colors,
/// links), and its links open as the list's do.
struct MessageTextSheet: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.underlinesLinks) private var underlinesLinks
    @Environment(MessageListController.self) private var controller
    let line: ChatLine

    var body: some View {
        NavigationStack {
            SelectableText(
                text: text,
                linkColor: UIColor(theme[ThemeKey.chatLink]),
                underlinesLinks: underlinesLinks,
                openLink: { url in
                    dismiss()
                    openURL(url)
                }
            )
            .background(theme[ThemeKey.chatBackground])
            .navigationTitle(line.nick ?? "")
            .navigationSubtitle(line.time.formatted(date: .abbreviated, time: .shortened))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(theme[ThemeKey.chatBackground])
    }

    /// The message as the list renders it, with an action's nick before it
    /// ("nadia waves"), as the Columns layout shows one.
    private var text: NSAttributedString {
        var attributed = controller.textCache.rendered(line, showingFind: false).attributed
        if line.kind == .action, let nick = line.nick {
            var prefix = AttributedString(nick + " ")
            prefix.foregroundColor = theme.nickDisplayColor(nick, isSelf: line.isSelf, colorNicks: style.colorNicks, in: controller.buffer)
            prefix.inlinePresentationIntent = .stronglyEmphasized
            attributed = prefix + attributed
        }
        return SelectableMessageText.make(
            attributed,
            font: style.bodyUIFont,
            monospaceFont: monospaceFont,
            color: UIColor(theme[baseColorKey]),
            italic: line.kind == .action,
            lineSpacing: CGFloat(style.lineSpacing)
        )
    }

    private var monospaceFont: UIFont {
        let family = style.monospaceFontFamily
        if !family.isEmpty, family != "SF Mono", let font = UIFont(name: family, size: CGFloat(style.fontSize)) { return font }
        return .monospacedSystemFont(ofSize: CGFloat(style.fontSize), weight: .regular)
    }

    private var baseColorKey: String {
        switch line.kind {
        case .action: ThemeKey.chatAction
        case .notice: ThemeKey.chatNotice
        default: ThemeKey.chatForeground
        }
    }
}

/// A rendered message (SwiftUI attributes) for a UIKit text view: the
/// colors, bold and italic, code in the monospaced font, underline and
/// strikethrough, and links.
enum SelectableMessageText {
    static func make(
        _ text: AttributedString,
        font: UIFont,
        monospaceFont: UIFont,
        color: UIColor,
        italic: Bool = false,
        lineSpacing: CGFloat = 0
    ) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        let result = NSMutableAttributedString()
        for run in text.runs {
            var attributes: [NSAttributedString.Key: Any] = [.paragraphStyle: paragraph]
            // The renderer sets a font only for code.
            var runFont = run.swiftUI.font == nil ? font : monospaceFont
            let intent = run.inlinePresentationIntent ?? []
            var traits = UIFontDescriptor.SymbolicTraits()
            if intent.contains(.stronglyEmphasized) { traits.insert(.traitBold) }
            if intent.contains(.emphasized) || italic { traits.insert(.traitItalic) }
            if !traits.isEmpty,
               let descriptor = runFont.fontDescriptor.withSymbolicTraits(runFont.fontDescriptor.symbolicTraits.union(traits)) {
                runFont = UIFont(descriptor: descriptor, size: runFont.pointSize)
            }
            attributes[.font] = runFont
            attributes[.foregroundColor] = run.swiftUI.foregroundColor.map { UIColor($0) } ?? color
            if let background = run.swiftUI.backgroundColor {
                attributes[.backgroundColor] = UIColor(background)
            }
            if let link = run.link {
                attributes[.link] = link
            }
            if run.swiftUI.underlineStyle != nil {
                attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
            }
            if run.swiftUI.strikethroughStyle != nil {
                attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            }
            result.append(NSAttributedString(string: String(text[run.range].characters), attributes: attributes))
        }
        return result
    }
}

/// Text that selects as any iOS text does, with the system's menu for the
/// selection, but can't be edited.
private struct SelectableText: UIViewRepresentable {
    let text: NSAttributedString
    let linkColor: UIColor
    /// Underline links, as the list does with `\.underlinesLinks`.
    let underlinesLinks: Bool
    let openLink: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView(frame: .zero, textContainer: nil)
        view.isEditable = false
        view.isSelectable = true
        view.backgroundColor = .clear
        view.alwaysBounceVertical = true
        view.textContainerInset = UIEdgeInsets(top: 16, left: 16, bottom: 24, right: 16)
        view.textContainer.lineFragmentPadding = 0
        view.delegate = context.coordinator
        view.accessibilityIdentifier = "selectable message"
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.openLink = openLink
        // The text's own colors; links underlined only when the list
        // underlines them.
        view.linkTextAttributes = underlinesLinks
            ? [.foregroundColor: linkColor, .underlineStyle: NSUnderlineStyle.single.rawValue]
            : [.foregroundColor: linkColor]
        if view.attributedText != text { view.attributedText = text }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var openLink: (URL) -> Void = { _ in }

        /// A tap on a link opens it as the list would: a channel in Vela,
        /// a web link in the browser.
        func textView(_ textView: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
            guard case .link(let url) = textItem.content else { return defaultAction }
            return UIAction { [openLink] _ in openLink(url) }
        }
    }
}
#endif
