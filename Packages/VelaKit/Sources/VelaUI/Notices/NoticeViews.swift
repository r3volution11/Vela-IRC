// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaTheme
#if os(iOS)
import UIKit
#endif

// Notices follow one formula: a sheet asks, a card offers, a capsule tells
// (CONTRIBUTING.md, Notices).
//
// - A decision about one conversation is a sheet over that conversation
//   alone (`NoticePaneSheet`); one about the whole app, a sheet over the
//   window (`noticeWindowSheet`).
// - An offer, or app status that lasts until it's read, is a card in the
//   bottom-trailing corner of the conversation, just above the message
//   box. Where that's narrower than 560 points it docks above the message
//   box instead, and the messages make room (`NoticeCard`).
// - Status about one conversation is the capsule at the top of it, as the
//   connection's is (`NoticeCapsule`, `ConnectionBubble`).
//
// At the accessibility text sizes on iPhone and iPad no card fits beside
// the messages: anything that asks comes as a sheet, its words scrolling
// and its buttons at its foot (`NoticeTouchSheet`). The Mac's text doesn't
// grow, so its cards stay cards.
//
// A card can be a single line with no title, and a × beside it (the
// window size's card, `NoticeWords.line`): one that comes of something
// the person just did, and goes by itself.

/// What a notice says: a symbol and a title (never color alone), why, and
/// where the choice lives later.
struct NoticeWords {
    var symbol: String
    /// The symbol's color: `accentText`, or `status.warning` for a warning.
    var symbolKey: String = ThemeKey.accentText
    var title: String
    /// Why.
    var message: String
    /// Where the choice lives later ("You can turn it off in Settings →
    /// Messages → History."): an offer's last line.
    var footnote: String?
    /// How VoiceOver introduces a card: "An offer" or "A notice".
    var spokenKind = "A notice"
    /// One line and no title (`line(symbol:_:)`): `title` is the line, as
    /// running text beside the symbol. A sheet still has it as its title.
    var isLine = false

    /// A card of one line: the symbol and `line`, with no title.
    static func line(symbol: String, _ line: String, spokenKind: String = "An offer") -> NoticeWords {
        NoticeWords(symbol: symbol, title: line, message: "", spokenKind: spokenKind, isLine: true)
    }

    /// What VoiceOver says as a card comes: "Make Vela 2 Yours. An offer
    /// below the messages."
    var arrivalAnnouncement: String {
        let said = title.hasSuffix(".") ? title : "\(title)."
        return "\(said) \(spokenKind) below the messages."
    }
}

extension EnvironmentValues {
    /// Told when the keyboard's focus comes to one of a card's buttons, or
    /// leaves it: a card that goes by itself waits while it's held.
    @Entry var noticeFocusChanged: (@MainActor (Bool) -> Void)?
}

/// Tells the card (`noticeFocusChanged`) when the keyboard's focus comes to
/// this button or leaves it.
private struct ReportsNoticeFocus: ViewModifier {
    @Environment(\.noticeFocusChanged) private var focusChanged
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focused($isFocused)
            .onChange(of: isFocused) { _, focused in focusChanged?(focused) }
    }
}

/// A button on a notice: its title, a hint for VoiceOver, what it does.
struct NoticeButton {
    var title: String
    var hint: String?
    var action: @MainActor () -> Void

    init(_ title: String, hint: String? = nil, action: @escaping @MainActor () -> Void) {
        self.title = title
        self.hint = hint
        self.action = action
    }
}

/// How a notice's content is laid out: a sheet's (roomy, the symbol above
/// the title on the Mac and iPad), a corner card's or a docked card's
/// (tight, the symbol beside the title).
enum NoticeShape {
    case sheet, card, dock
}

/// Which part to draw: all of it, or the words (which may scroll) and the
/// actions (which stay at a sheet's foot) apart.
enum NoticePart {
    case all, words, actions
}

/// Facts about the device a notice is laid out for.
@MainActor
enum NoticeDevice {
    /// An iPhone: its sheets stack their buttons, as wide as the sheet.
    static var isPhone: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }

    /// Where what's under a card is narrower than this, the card docks
    /// above the message box rather than floating in the corner.
    static let dockBelow: CGFloat = 560
    /// The corner card's width.
    static let cardWidth: CGFloat = 340
    /// A docked card's widest: about a reading line.
    static let dockedMaxWidth: CGFloat = 620

    /// The shadow under a card or a sheet: drawn under its shape only, never
    /// behind its text (where it made a halo the contrast audit failed). A
    /// darker wash of the window in a dark theme; a soft shade of the
    /// popover's text in a light one.
    static func shadowColor(_ theme: ResolvedTheme) -> Color {
        theme.kind == .dark
            ? theme[ThemeKey.windowBackground].opacity(0.7)
            : theme[ThemeKey.popoverForeground].opacity(0.16)
    }
}

/// A notice's title, why, where to change it, and its actions, in any
/// shape. The actions are the two buttons (`NoticeButtons`), or a form
/// (the nickname's field and Connect).
struct NoticeBody<Actions: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif
    let words: NoticeWords
    let shape: NoticeShape
    var part: NoticePart = .all
    /// A × beside a card's one line (`NoticeWords.isLine`).
    var close: NoticeButton?
    @ViewBuilder let actions: Actions
    @AccessibilityFocusState private var titleFocused: Bool

    /// iPhone landscape: a sheet puts its symbol above the title, as on
    /// the Mac and iPad.
    private var shortScreen: Bool {
        #if os(iOS)
        verticalSizeClass == .compact
        #else
        false
        #endif
    }

    /// The why and the footnote: the theme's secondary color, or the
    /// foreground with Increase Contrast.
    private var secondaryKey: String {
        increasesContrast ? ThemeKey.popoverForeground : ThemeKey.chatSecondaryForeground
    }

    /// An upright iPhone's sheet: the symbol beside the title, as on a
    /// card. (In landscape it's wide enough for the Mac's and iPad's, the
    /// symbol above.)
    private var phoneSheet: Bool { shape == .sheet && NoticeDevice.isPhone && !shortScreen }

    var body: some View {
        VStack(alignment: .leading, spacing: shape == .sheet ? 10 : 7) {
            if part != .actions {
                header
                if !words.message.isEmpty {
                    Text(words.message)
                        .font(.ui(size: shape == .sheet ? 13 : 12.5))
                        .foregroundStyle(theme[shape == .sheet ? ThemeKey.popoverForeground : secondaryKey])
                        .fixedSize(horizontal: false, vertical: true)
                }
                // Where the choice lives, as an offer's last line: on every
                // device, in landscape too.
                if let footnote = words.footnote {
                    Text(footnote)
                        .font(.ui(size: 12))
                        .foregroundStyle(theme[secondaryKey])
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if part != .words {
                actions
                    .padding(.top, shape == .sheet && part == .all ? 6 : 3)
            }
        }
        .foregroundStyle(theme[ThemeKey.popoverForeground])
        .onAppear {
            // A sheet takes VoiceOver to its title.
            if shape == .sheet && part != .actions { titleFocused = true }
        }
    }

    @ViewBuilder
    private var header: some View {
        if words.isLine && shape != .sheet {
            line
        } else if shape == .sheet && !phoneSheet {
            Image(systemName: words.symbol)
                .font(.ui(size: 26))
                .foregroundStyle(theme[words.symbolKey])
                .accessibilityHidden(true)
            title(size: 15)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: words.symbol)
                    .font(.ui(size: shape == .sheet ? 16 : 13, weight: .semibold))
                    .foregroundStyle(theme[words.symbolKey])
                    .accessibilityHidden(true)
                title(size: shape == .sheet ? 16 : 13.5)
            }
        }
    }

    /// A card's one line: the symbol, the words, and the × if it has one.
    private var line: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: words.symbol)
                .font(.ui(size: 13, weight: .semibold))
                .foregroundStyle(theme[words.symbolKey])
                .accessibilityHidden(true)
            Text(words.title)
                .font(.ui(size: 13))
                .foregroundStyle(theme[ThemeKey.popoverForeground])
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let close {
                Button { close.action() } label: {
                    Image(systemName: "xmark")
                        .font(.ui(size: 10, weight: .bold))
                        .foregroundStyle(theme[ThemeKey.popoverForeground])
                        .frame(width: 16, height: 16)
                        .touchTargetInset(14, edges: .all)
                }
                .buttonStyle(.plain)
                .touchTargetOutset(14, edges: .all)
                .help(close.title)
                .accessibilityLabel(close.title)
                .accessibilityHint(close.hint ?? "")
                .modifier(ReportsNoticeFocus())
            }
        }
    }

    private func title(size: CGFloat) -> some View {
        Text(words.title)
            .font(.ui(size: size, weight: .semibold))
            .foregroundStyle(theme[ThemeKey.popoverForeground])
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($titleFocused)
    }
}

/// A notice's two buttons, the one that does something (`primary`) and
/// the one that doesn't (`secondary`: Not Now, never a lone ×). Side by
/// side at the trailing edge while they fit; one above the other, as wide
/// as the notice, where they don't (and on an iPhone sheet, as Apple's own
/// sheets have them). Never the default button: Return in the message box
/// mustn't answer a card.
struct NoticeButtons: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif
    let primary: NoticeButton
    let secondary: NoticeButton
    let shape: NoticeShape

    private var shortScreen: Bool {
        #if os(iOS)
        verticalSizeClass == .compact
        #else
        false
        #endif
    }

    var body: some View {
        if Platform.isMac {
            // The Mac's text doesn't grow: they always fit in a row.
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                button(secondary, prominent: false, fills: false)
                button(primary, prominent: true, fills: false)
            }
        } else if typeSize.isAccessibilitySize || (shape == .sheet && NoticeDevice.isPhone && !shortScreen) || shape == .card {
            // The largest text, an iPhone sheet, a 340-point corner card:
            // one above the other, as wide as the notice.
            VStack(spacing: 8) {
                button(primary, prominent: true, fills: true)
                button(secondary, prominent: false, fills: true)
            }
        } else if shape == .dock {
            // A docked card: a row while it fits (a narrow one stacks).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    button(secondary, prominent: false, fills: false).fixedSize()
                    button(primary, prominent: true, fills: false).fixedSize()
                }
                VStack(spacing: 8) {
                    button(primary, prominent: true, fills: true)
                    button(secondary, prominent: false, fills: true)
                }
            }
        } else {
            // An iPad sheet: room for a row.
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                button(secondary, prominent: false, fills: false)
                button(primary, prominent: true, fills: false)
            }
        }
    }

    /// The Mac's themed buttons on a card; the guide's bigger ones (44
    /// points tall on touch) on a sheet and on iPhone and iPad.
    @ViewBuilder
    private func button(_ button: NoticeButton, prominent: Bool, fills: Bool) -> some View {
        if Platform.isMac && shape != .sheet {
            Button { button.action() } label: {
                Text(button.title).frame(maxWidth: fills ? .infinity : nil)
            }
            .buttonStyle(ThemedButtonStyle(prominent: prominent))
            .accessibilityHint(button.hint ?? "")
            .modifier(ReportsNoticeFocus())
        } else {
            Button(button.title) { button.action() }
                .buttonStyle(GuideProminentButtonStyle(prominent: prominent, fillsWidth: fills))
                .accessibilityHint(button.hint ?? "")
                .modifier(ReportsNoticeFocus())
        }
    }
}

/// A card: in the bottom-trailing corner of a conversation, 340 points
/// wide, or docked above its message box. Opaque (`popover.background`),
/// with no material, so Reduce Transparency changes nothing. Its border
/// grows with Increase Contrast. It isn't modal: a group whose title is a
/// heading, said once as it comes, at normal priority.
struct NoticeCard<Actions: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    let words: NoticeWords
    var docked = false
    /// Rises in and is announced as it appears; not when it only moves
    /// (between the corner and the dock).
    var arrives = true
    /// The × beside a one-line card's words.
    var close: NoticeButton?
    @ViewBuilder let actions: Actions

    var body: some View {
        let shape: NoticeShape = docked ? .dock : .card
        let corner = RoundedRectangle(cornerRadius: 14, style: .continuous)
        NoticeBody(words: words, shape: shape, close: close) { actions }
            .padding(14)
            .frame(maxWidth: docked ? NoticeDevice.dockedMaxWidth : NoticeDevice.cardWidth, alignment: .leading)
            .background {
                corner.fill(theme[ThemeKey.popoverBackground])
                    .shadow(color: NoticeDevice.shadowColor(theme), radius: docked ? 6 : 14, y: docked ? 2 : 5)
            }
            .overlay(
                corner.strokeBorder(theme[ThemeKey.popoverBorder], lineWidth: ContrastStrength.lineWidth(1, increasesContrast: increasesContrast))
            )
            .modifier(NoticeReveal(from: 28, animates: arrives))
            .accessibilityElement(children: .contain)
            .onAppear {
                guard arrives else { return }
                StatusAnnouncement.post(words.arrivalAnnouncement)
            }
            .devTag(docked ? "Docked notice" : "Notice card", tokens: [ThemeKey.popoverBackground, ThemeKey.popoverForeground, ThemeKey.popoverBorder, words.symbolKey])
    }
}

/// A sheet's panel, as drawn over one conversation (`NoticePaneSheet`) and
/// in the Mac's window sheet.
struct NoticeSheetPanel<Actions: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    let words: NoticeWords
    var width: CGFloat = 440
    @ViewBuilder let actions: Actions

    var body: some View {
        let corner = RoundedRectangle(cornerRadius: 18, style: .continuous)
        NoticeBody(words: words, shape: .sheet) { actions }
            .padding(22)
            .frame(width: width, alignment: .leading)
            .background {
                corner.fill(theme[ThemeKey.popoverBackground])
                    .shadow(color: NoticeDevice.shadowColor(theme), radius: 24, y: 10)
            }
            .overlay(
                corner.strokeBorder(theme[ThemeKey.popoverBorder], lineWidth: ContrastStrength.lineWidth(1, increasesContrast: increasesContrast))
            )
            .devTag("Notice sheet", tokens: [ThemeKey.popoverBackground, ThemeKey.popoverForeground, ThemeKey.popoverBorder, words.symbolKey])
    }
}

/// A notice's own motion: it fades in and rises (a card) or drops (a
/// sheet) the last few points into place, after whatever makes room for
/// it has moved, in one step. With Reduce Motion it only fades.
struct NoticeReveal: ViewModifier {
    @Environment(\.reducesMotion) private var reducesMotion
    /// Set as this view appears, so each arrival animates on its own; set
    /// from the start for a notice that's only moving.
    @State private var appeared: Bool
    let from: CGFloat

    init(from: CGFloat, animates: Bool = true) {
        self.from = from
        _appeared = State(initialValue: !animates)
    }

    func body(content: Content) -> some View {
        content
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared || reducesMotion ? 0 : from)
            .onAppear {
                guard !appeared else { return }
                withAnimation(.spring(duration: 0.45, bounce: 0.1)) { appeared = true }
            }
    }
}

#if os(iOS)
/// A notice as a real sheet on iPhone and iPad: a bottom sheet sized to its
/// content on iPhone (and in a narrow iPad window); at the accessibility
/// text sizes a tall one, whose words scroll under a hairline while its
/// buttons stay at its foot. On iPad, there, as tall as a page sheet and as
/// wide as its content.
struct NoticeTouchSheet<Actions: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    let words: NoticeWords
    @ViewBuilder let actions: Actions
    @State private var wordsHeight: CGFloat = 200
    @State private var actionsHeight: CGFloat = 100

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize { pinned } else { plain }
        }
        .onAppear { StatusAnnouncement.post(words.title) }
    }

    private var width: CGFloat? { NoticeDevice.isPhone ? nil : 460 }

    /// The words, then the actions; the sheet as tall as both.
    private var plain: some View {
        ScrollView {
            NoticeBody(words: words, shape: .sheet) { actions }
                .padding(.horizontal, 22)
                .padding(.top, NoticeDevice.isPhone ? 28 : 24)
                .padding(.bottom, 20)
                .frame(maxWidth: width ?? .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                    wordsHeight = $0
                    actionsHeight = 0
                }
        }
        .scrollBounceBehavior(.basedOnSize)
        // The keyboard comes up for the nickname's field.
        .scrollDismissesKeyboard(.never)
        .presentationDetents([.height(wordsHeight + actionsHeight)])
        .presentationDragIndicator(NoticeDevice.isPhone ? .visible : .hidden)
        .presentationSizing(.fitted)
        .presentationBackground(theme[ThemeKey.popoverBackground])
    }

    /// The accessibility text sizes: the words scroll, and the actions stay
    /// at the sheet's foot, under a hairline.
    private var pinned: some View {
        ScrollView {
            NoticeBody(words: words, shape: .sheet, part: .words) { actions }
                .padding(.horizontal, 22)
                .padding(.top, NoticeDevice.isPhone ? 28 : 24)
                .padding(.bottom, 12)
                .frame(maxWidth: width ?? .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.visible)
        .scrollIndicatorsFlash(onAppear: true)
        .scrollDismissesKeyboard(.never)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            NoticeBody(words: words, shape: .sheet, part: .actions) { actions }
                .padding(.horizontal, 22)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .frame(maxWidth: width ?? .infinity, alignment: .leading)
                .background(theme[ThemeKey.popoverBackground])
                .overlay(alignment: .top) {
                    Rectangle().fill(theme[ThemeKey.popoverBorder]).frame(height: 1)
                }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(NoticeDevice.isPhone ? .visible : .hidden)
        .modifier(TallNoticeSheetSizing())
        .presentationBackground(theme[ThemeKey.popoverBackground])
    }
}

/// How big the accessibility text sizes' sheet is. On iPhone (and in a
/// narrow iPad window) the `.large` detent makes it tall. A regular-width
/// iPad window has no detents, and fitted to its content the sheet was only
/// as tall as the scroll view's ideal height, about 635 points, which left
/// the words a sliver above the pinned form: there it's as tall as a page
/// sheet, and as wide as its content still.
private struct TallNoticeSheetSizing: ViewModifier {
    func body(content: Content) -> some View {
        if NoticeDevice.isPhone {
            content.presentationSizing(.fitted)
        } else {
            content.presentationSizing(.page.fitted(horizontal: true, vertical: false))
        }
    }
}
#endif

extension View {
    /// A decision about the whole app: a sheet over the window. On the Mac
    /// the window's own sheet, with Return for `primary` and Esc or ⌘. for
    /// `secondary` (the safe choice); on iPhone and iPad a real sheet
    /// (`NoticeTouchSheet`), which a swipe down answers with `secondary`.
    func noticeWindowSheet(isPresented: Bool, words: NoticeWords, primary: NoticeButton, secondary: NoticeButton) -> some View {
        modifier(NoticeWindowSheet(isPresented: isPresented, words: words, primary: primary, secondary: secondary))
    }
}

private struct NoticeWindowSheet: ViewModifier {
    @Environment(\.theme) private var theme
    let isPresented: Bool
    let words: NoticeWords
    let primary: NoticeButton
    let secondary: NoticeButton

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: Binding(get: { isPresented }, set: { if !$0 && isPresented { secondary.action() } })) {
                #if os(macOS)
                NoticeBody(words: words, shape: .sheet) {
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        Button(secondary.title) { secondary.action() }
                            .buttonStyle(GuideProminentButtonStyle(prominent: false))
                            .keyboardShortcut(.cancelAction)
                        Button(primary.title) { primary.action() }
                            .buttonStyle(GuideProminentButtonStyle(prominent: true))
                            .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(22)
                .frame(width: 460, alignment: .leading)
                .background(theme[ThemeKey.popoverBackground])
                #else
                NoticeTouchSheet(words: words) {
                    NoticeButtons(primary: primary, secondary: secondary, shape: .sheet)
                }
                .sheetCorners()
                .takesKeysFromBehind()
                #endif
            }
    }
}
