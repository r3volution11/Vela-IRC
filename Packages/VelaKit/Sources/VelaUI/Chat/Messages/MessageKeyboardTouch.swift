// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// iPad (and iPhone) with a keyboard: the messages from the keyboard, as on
// the Mac. MessageKeyboard.swift has what both share: the commands, the
// selection's moves and the scrolling.
#if os(iOS)

import SwiftUI
import UIKit
import VelaCore
import VelaIntelligence
import VelaTheme

// The `.messages` focus area (⌥⌘2 or F6): a UIKit view behind the list
// (`MessageKeyView`) becomes the first responder when it's asked to,
// reports it, and turns key presses into commands. As on the Mac, the
// selected row lives in the list's controller and only the selected row
// draws it, and what the keys do reuses what touch does: Reply, Copy Text,
// the reaction picker, Translate. The menu a touch and hold opens can't
// be opened from code, and a UIKit menu opened from code takes no keys,
// so Space, U and Return (with several links) list the same items in the
// command palette (`CommandPaletteMode.actions`): ↑ ↓ choose, typing
// narrows, Return runs one, Esc goes back to the messages.

// MARK: Keys

extension MessageKeyCommand {
    /// The command for a key on a hardware keyboard, or nil for a key the
    /// messages leave alone (Tab, ←, →, ⌃ and ⌘ shortcuts…). The mapping
    /// is UIKit-free, so the Mac's tests check it
    /// (`command(hidUsage:modifiers:characters:charactersIgnoringModifiers:)`).
    static func command(for key: UIKey) -> MessageKeyCommand? {
        command(
            hidUsage: key.keyCode.rawValue,
            modifiers: NavigationModifiers(key.modifierFlags),
            characters: key.characters,
            charactersIgnoringModifiers: key.charactersIgnoringModifiers
        )
    }
}

// MARK: The focus

/// The messages' share of the keyboard, behind the list. Takes the focus
/// when it's asked for (`UIState.focus(.messages)`), and passes keys to
/// `MessageKeyHandler`. Reads the focus request in a body of its own, so
/// requests for other areas don't run the list's.
struct MessageKeyboard: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(TranslationStore.self) private var translations
    @Environment(\.translationContext) private var translationContext
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.chatStyle) private var style
    /// The tile it's in: it takes requests for that tile's messages (or,
    /// naming none, the active tile's).
    @Environment(\.tileID) private var tileID
    let controller: MessageListController
    let scrolling: MessageListScrolling

    var body: some View {
        let handler = MessageKeyHandler(
            app: app,
            uiState: uiState,
            tileID: tileID,
            translations: translations,
            translationContext: translationContext,
            reduceMotion: reduceMotion,
            showsTimes: style.showTimestamps,
            controller: controller,
            scrolling: scrolling
        )
        MessageKeyViewHost(handler: handler, controller: controller)
            .onChange(of: uiState.focusRequest, initial: true) { _, request in
                guard let request, request.area == .messages, request.isFor(tile: tileID, active: app.activeTileID),
                      uiState.takeFocusRequest(for: .messages)
                else { return }
                controller.requestKeyFocus()
            }
    }
}

private struct MessageKeyViewHost: UIViewRepresentable {
    let handler: MessageKeyHandler
    let controller: MessageListController

    func makeUIView(context: Context) -> MessageKeyView {
        let view = MessageKeyView()
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ view: MessageKeyView, context: Context) {
        view.handler = handler
        controller.keyView = view
    }

    static func dismantleUIView(_ view: MessageKeyView, coordinator: ()) {
        view.handler = nil
    }
}

/// The view that's the first responder while the messages have the focus.
/// Draws nothing and lets every touch through.
final class MessageKeyView: UIView {
    var handler: MessageKeyHandler?
    /// Leaving the window with the focus (the channel switched): the
    /// messages keep it, and the next channel's list takes it over.
    private var isLeavingWithFocus = false
    /// Where the window's tiles stood as the messages took the keyboard,
    /// for what's typed here (`TypingGate`).
    private(set) var typingStamp: Int?
    /// Keys handled here, whose releases UIKit mustn't see either.
    private var handledPresses: Set<UIKeyboardHIDUsage> = []
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var canBecomeFirstResponder: Bool { true }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

    var hasFocus: Bool { window != nil && isFirstResponder }

    func takeFocus() {
        guard window != nil, !isFirstResponder else { return }
        becomeFirstResponder()
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            handler?.focusChanged(true)
            typingStamp = handler?.app.tileActivations
            // It's an element now (see Accessibility): VoiceOver goes to it.
            UIAccessibility.post(notification: .layoutChanged, argument: self)
        }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let accepted = super.resignFirstResponder()
        if accepted, !isLeavingWithFocus {
            handler?.focusChanged(false)
            UIAccessibility.post(notification: .layoutChanged, argument: nil)
        }
        return accepted
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        if newWindow == nil, hasFocus { isLeavingWithFocus = true }
        super.willMove(toWindow: newWindow)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let window else { return }
        isLeavingWithFocus = false
        // Let the window settle first (the last channel's list is going).
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window === window, let handler = self.handler else { return }
            if handler.controller.takePendingKeyFocus() || handler.inheritsFocus { self.takeFocus() }
        }
    }

    // MARK: Keys

    // Esc comes as a key command, never as a press: something above takes
    // it first unless the view asks for it.
    override var keyCommands: [UIKeyCommand]? {
        let escape = UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(escapePressed))
        escape.wantsPriorityOverSystemBehavior = true
        // F6 and ⇧F6, which the menus' shortcut doesn't match on iOS.
        return [escape] + AreaCycleKeys.commands + UndoKeys.commands
    }

    // A turn later, as SwiftUI misses changes made right in a key
    // command's action on iOS 26 (`KeyCommandActions`).
    @objc private func escapePressed() {
        KeyCommandActions.run { [weak self] in
            guard let self else { return }
            self.handler?.perform(.leave, key: nil, in: self)
        }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var unhandled: Set<UIPress> = []
        for press in presses {
            if let key = press.key, let handler, handler.handle(key, in: self) {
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

    // Edit → Copy (⌘C).
    override func copy(_ sender: Any?) {
        handler?.perform(.copy, key: nil, in: self)
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(copy(_:)) { return handler?.canCopy ?? false }
        if let find = ConversationFindRouting.canPerform(action, from: self) { return find }
        return super.canPerformAction(action, withSender: sender)
    }

    // ⌘F, ⌘G and ⇧⌘G (the system's Edit → Find): Find in Conversation
    // (`ConversationFindRouting`).
    override func find(_ sender: Any?) { ConversationFindRouting.find(from: self) }
    override func findNext(_ sender: Any?) { ConversationFindRouting.step(1, from: self) }
    override func findPrevious(_ sender: Any?) { ConversationFindRouting.step(-1, from: self) }

    // MARK: Sharing

    /// The view controller to present a share sheet from.
    var presentingController: UIViewController? {
        var controller = window?.rootViewController
        while let presented = controller?.presentedViewController { controller = presented }
        return controller
    }

    // MARK: Accessibility

    // An element only while it has the focus; otherwise the rows are what
    // there is to read.
    override var isAccessibilityElement: Bool {
        get { hasFocus }
        set {}
    }

    override var accessibilityLabel: String? {
        get { String(localized: "Messages") }
        set {}
    }

    override var accessibilityValue: String? {
        get { handler?.selectionLabel() }
        set {}
    }

    override var accessibilityHint: String? {
        get { String(localized: "Up and down arrows choose a message. R replies, E reacts, C copies, Return opens a link, U shows the sender's actions, T translates, Space shows all actions. Escape goes back to the message box.") }
        set {}
    }

    override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
        get { handler?.accessibilityActions(in: self) }
        set {}
    }

    // VoiceOver's Messages, Mentions and Links rotors, while the messages
    // have the focus: a flick up or down moves the selection to the next
    // of the rotor's messages, which VoiceOver then reads here.
    override var accessibilityCustomRotors: [UIAccessibilityCustomRotor]? {
        get {
            guard hasFocus else { return nil }
            return MessageRotor.allCases.map { rotor in
                let search: UIAccessibilityCustomRotor.Search = { [weak self] predicate in
                    guard let self, let handler = self.handler,
                          let stop = handler.rotorStop(rotor, from: nil, forward: predicate.searchDirection == .next, filter: nil)
                    else { return nil }
                    handler.selectFromRotor(.line(stop.id))
                    return UIAccessibilityCustomRotorItemResult(targetElement: self, targetRange: nil)
                }
                return rotor == .links
                    ? UIAccessibilityCustomRotor(systemType: .link, itemSearch: search)
                    : UIAccessibilityCustomRotor(name: rotor.name, itemSearch: search)
            }
        }
        set {}
    }
}

// MARK: Commands

/// Does what the keys say, to the selected row.
@MainActor
struct MessageKeyHandler {
    let app: AppModel
    let uiState: UIState
    /// The tile the list is in; nil outside one.
    let tileID: TileID?
    let translations: TranslationStore
    let translationContext: TranslationContext?
    let reduceMotion: Bool
    /// Whether the list shows times, and so VoiceOver says them.
    let showsTimes: Bool
    let controller: MessageListController
    let scrolling: MessageListScrolling

    private var moves: MessageKeyMoves {
        MessageKeyMoves(controller: controller, scrolling: scrolling, announce: announceSelection)
    }

    // MARK: Rotors

    func rotorStop(_ rotor: MessageRotor, from id: DisplayItemID?, forward: Bool, filter: String?) -> MessageRotor.Entry? {
        moves.rotorStop(rotor, from: id, forward: forward, filter: filter)
    }

    func selectFromRotor(_ id: DisplayItemID) {
        moves.selectFromRotor(id)
    }

    // MARK: Focus

    /// Reported at once, so F6 knows; the selection is there before any key
    /// can move it.
    func focusChanged(_ focused: Bool) {
        uiState.setFocused(.messages, focused)
        if focused {
            // Back from a list of the message's actions, it's still selected.
            if controller.selectedItem == nil { moves.selectInitial() }
        } else {
            // On the next turn, unless it's back by then, or went to a list
            // of the selected message's actions, which gives it back.
            Task { @MainActor [controller, uiState] in
                guard controller.keyView?.hasFocus != true else { return }
                if case .actions = uiState.commandPalette { return }
                controller.select(nil)
            }
        }
    }

    /// A list that appears (after switching channels) while the messages
    /// had the focus takes it, unless something else has it now, or it's
    /// in a tile that isn't active.
    var inheritsFocus: Bool {
        uiState.focusedArea == .messages && (tileID.map { $0 == app.activeTileID } ?? true)
    }

    // MARK: Keys

    func handle(_ key: UIKey, in view: MessageKeyView) -> Bool {
        guard let command = MessageKeyCommand.command(for: key) else { return false }
        return perform(command, key: key, in: view)
    }

    /// Does `command`; false for one that isn't the messages' to handle.
    @discardableResult
    func perform(_ command: MessageKeyCommand, key: UIKey?, in view: MessageKeyView) -> Bool {
        switch command {
        case .leave:
            // A key was pressed, so there's a keyboard: the message box
            // takes the focus, as for something to type (a plain request
            // waits for the keyboard to be seen, and for no other area to
            // have the focus, this one included). Its own tile's.
            uiState.focusInput(forTyping: true, tile: tileID)
            return true
        case .type:
            typeInMessageBox(key, from: view)
            return true
        case .previous, .next, .pageUp, .pageDown, .first, .last:
            moves.move(command)
            return true
        case .activate, .reply, .react, .copy, .userMenu, .translate, .showMenu:
            guard let selected = controller.selectedItem else {
                controller.beep()
                return true
            }
            // From the list's tile, whichever is active now (on iPhone and
            // iPad, the messages taking the keyboard leaves it as it was).
            if command.actsFromItsTile { TileActions.activateTile(showing: controller.buffer.id, app: app) }
            if !act(command, on: selected.item, in: view) { controller.beep() }
            return true
        }
    }

    // MARK: Acting

    private func act(_ command: MessageKeyCommand, on item: DisplayItem, in view: MessageKeyView) -> Bool {
        switch item {
        case .membershipRun(let run):
            // A run has nothing but its events: Return and Space show or
            // hide them.
            guard command == .activate || command == .showMenu else { return false }
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { controller.toggleRun(run.id) }
            announceSelection()
            return true
        case .line(let lineItem):
            if controller.isCollapsed(lineItem) {
                return actOnHidden(command, lineItem.line, in: view)
            }
            return act(command, on: lineItem.line, in: view)
        case .dayDivider, .unreadMarker, .catchUpCard:
            return false
        }
    }

    /// A hidden message, still collapsed: Return and Space open it, U
    /// lists its sender's actions (to report or ignore them); the rest
    /// waits until it's open.
    private func actOnHidden(_ command: MessageKeyCommand, _ line: ChatLine, in view: MessageKeyView) -> Bool {
        switch command {
        case .activate, .showMenu:
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { controller.reveal(line) }
            return true
        case .userMenu:
            return act(.userMenu, on: line, in: view)
        default:
            return false
        }
    }

    private func act(_ command: MessageKeyCommand, on line: ChatLine, in view: MessageKeyView) -> Bool {
        switch command {
        case .reply:
            guard controller.canReply(to: line) else { return false }
            controller.reply(to: line, uiState: uiState, tile: tileID)
        case .react:
            guard controller.canReact(to: line) else { return false }
            controller.requestReactionPicker()
        case .copy:
            guard !line.isRedacted else { return false }
            controller.copyText(of: line)
        case .activate:
            return openLinks(of: line, from: view)
        case .userMenu:
            guard let nick = line.nick, !nick.isEmpty else { return false }
            showActions(nick, userActions(for: line))
        case .translate:
            guard let action = translationAction(for: line) else { return false }
            if let translationContext { translations.perform(action, on: line, context: translationContext) }
        case .showMenu:
            showActions(Self.title(for: line), messageActions(for: line, from: view))
        default:
            return false
        }
        return true
    }

    var canCopy: Bool {
        guard case .line(let lineItem) = controller.selectedItem?.item else { return false }
        return !lineItem.line.isRedacted && !controller.isCollapsed(lineItem)
    }

    private func links(of line: ChatLine) -> [URL] {
        guard !line.isRedacted else { return [] }
        return controller.textCache.rendered(line).linkRuns.map(\.url)
    }

    /// Return: the message's link, or a menu of them when it has several.
    private func openLinks(of line: ChatLine, from view: MessageKeyView) -> Bool {
        let links = links(of: line)
        guard let first = links.first else { return false }
        guard links.count > 1 else {
            controller.openLink(first, app: app)
            return true
        }
        showActions(String(localized: "Open Link"), links.enumerated().map { index, link in
            PaletteAction(id: "open-\(index)", title: LinkMenuTitle.title(for: link), systemImage: "safari") { [controller, app] in
                controller.openLink(link, app: app)
            }
        })
        return true
    }

    private func translationAction(for line: ChatLine) -> TranslationStore.MessageAction? {
        guard let translationContext else { return nil }
        return translations.messageAction(for: line, in: controller.buffer, context: translationContext)
    }

    /// The list's name for a message's actions: "Message from doug".
    private static func title(for line: ChatLine) -> String {
        guard let nick = line.nick, !nick.isEmpty else { return String(localized: "Message") }
        return String(localized: "Message from \(nick)")
    }

    /// Lists `items` in the palette, the focus coming back here after.
    private func showActions(_ title: String, _ items: [PaletteAction]) {
        guard !items.isEmpty else {
            controller.beep()
            return
        }
        uiState.commandPalette = .actions(PaletteActions(title: title, items: items, returnsFocusTo: .messages))
    }

    /// U: what you can do to the message's sender (the user menu), with a
    /// submenu's items named after it ("Ignore › Messages"). VoiceOver's
    /// Actions for… lists the same (`MessageAccessibilityActions`).
    private func userActions(for line: ChatLine) -> [PaletteAction] {
        guard let nick = line.nick, !nick.isEmpty else { return [] }
        let actions = UserMenuActions(app: app, uiState: uiState, session: controller.session, buffer: controller.buffer)
        return actions.paletteActions(for: actions.target(nick: nick, userHost: line.userHost))
    }

    /// Space: the items a touch and hold on the message shows
    /// (`MessageMenuItems`), with Add Reaction for the palette of emoji and
    /// the sender's actions after.
    private func messageActions(for line: ChatLine, from view: MessageKeyView) -> [PaletteAction] {
        var items: [PaletteAction] = []
        if controller.canReact(to: line) {
            items.append(PaletteAction(id: "react", title: String(localized: "Add Reaction…"), systemImage: "face.smiling") { [controller] in
                controller.requestReactionPicker()
            })
        }
        if controller.canReply(to: line) {
            items.append(PaletteAction(id: "reply", title: String(localized: "Reply"), systemImage: "arrowshape.turn.up.left") { [controller, uiState, tileID] in
                controller.reply(to: line, uiState: uiState, tile: tileID)
            })
        }
        if let action = translationAction(for: line), let translationContext {
            let title = action == .hide ? String(localized: "Hide Translation") : String(localized: "Translate")
            items.append(PaletteAction(id: "translate", title: title, systemImage: "translate") { [translations] in
                translations.perform(action, on: line, context: translationContext)
            })
        }
        if !line.isRedacted {
            items.append(PaletteAction(id: "copy", title: String(localized: "Copy Text"), systemImage: "doc.on.doc") { [controller] in
                controller.copyText(of: line)
            })
            items.append(PaletteAction(id: "select", title: String(localized: "Select Text"), systemImage: "selection.pin.in.out") { [controller] in
                controller.selectingText = line
            })
        }
        let links = links(of: line)
        for (index, link) in links.enumerated() {
            let name = LinkMenuTitle.title(for: link)
            let detail = links.count > 1 ? name : nil
            items.append(PaletteAction(id: "open-\(index)", title: String(localized: "Open Link"), detail: detail ?? name, systemImage: "safari") { [controller, app] in
                controller.openLink(link, app: app)
            })
            items.append(PaletteAction(id: "copy-link-\(index)", title: String(localized: "Copy Link"), detail: detail ?? name, systemImage: "link") { [controller] in
                controller.copyToPasteboard(link.absoluteString)
            })
            items.append(PaletteAction(id: "share-link-\(index)", title: String(localized: "Share Link…"), detail: detail ?? name, systemImage: "square.and.arrow.up") { [weak view, controller] in
                guard let view else { return }
                Self.share(link, from: view, at: controller.selectedRowView)
            })
        }
        // What you can do to the sender (the user menu: Message, Whois,
        // Copy Nick…), named after them.
        if let nick = line.nick, !nick.isEmpty {
            for action in userActions(for: line) {
                var action = action
                action.detail = nick
                items.append(action)
            }
        }
        // Someone else's message: report it or hide what's like it (their
        // Ignore and Report are among their actions above).
        if controller.canReport(line) {
            items.append(PaletteAction(id: "report", title: String(localized: "Report Message…"), systemImage: "exclamationmark.bubble") { [controller, uiState] in
                controller.report(line, uiState: uiState)
            })
            items.append(PaletteAction(id: "hide-like", title: String(localized: "Hide Messages Like This…"), systemImage: "text.badge.xmark") { [controller, uiState] in
                controller.hideMessagesLike(line, uiState: uiState)
            })
        }
        if controller.canDelete(line) {
            items.append(PaletteAction(id: "delete", title: String(localized: "Delete Message"), systemImage: "trash", isDestructive: true) { [controller] in
                controller.confirmDelete(line)
            })
        }
        return items
    }

    /// The share sheet for `link`, from the selected row (or the list).
    private static func share(_ link: URL, from view: MessageKeyView, at row: UIView?) {
        guard let presenter = view.presentingController else { return }
        let sheet = UIActivityViewController(activityItems: [link], applicationActivities: nil)
        if let popover = sheet.popoverPresentationController {
            if let row, row.window != nil {
                popover.sourceView = row
                popover.sourceRect = CGRect(x: 0, y: 0, width: min(row.bounds.width, 120), height: row.bounds.height)
            } else {
                popover.sourceView = view
                popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            }
        }
        presenter.present(sheet, animated: true)
    }

    /// Any other character goes to the message box, as if typed there.
    /// With tiles, the box of the list's own tile (`TileKeyTargets`): the
    /// window's first is the first tile's, and Return would send there.
    /// Unless another tile became the active one since the messages took
    /// the keyboard: then the active tile's, as the message box's own gate
    /// has it (`TypingGate`). Outside tiles, the window's one box.
    private func typeInMessageBox(_ key: UIKey?, from view: MessageKeyView) {
        if let tileID {
            let gate = TypingGate(tile: tileID, app: app, uiState: uiState)
            let tile = gate.redirect(since: view.typingStamp) ?? tileID
            if let target = gate.takeKeyboard(for: tile, in: view.window), let key {
                (target as? UIKeyInput)?.insertText(key.characters)
            }
            return
        }
        guard let key, let window = view.window, let composer = Self.messageBox(in: window), composer.becomeFirstResponder() else {
            uiState.focus(.messageBox)
            return
        }
        composer.insertText(key.characters)
    }

    private static func messageBox(in view: UIView) -> ComposerUITextView? {
        if let composer = view as? ComposerUITextView { return composer }
        for subview in view.subviews {
            if let found = messageBox(in: subview) { return found }
        }
        return nil
    }

    // MARK: VoiceOver

    /// What VoiceOver says about the selected row.
    func selectionLabel() -> String? {
        guard let selected = controller.selectedItem else { return nil }
        switch selected.item {
        case .line(let lineItem):
            let line = lineItem.line
            if controller.isCollapsed(lineItem) {
                return "\(HiddenMessageRow.label(for: line)), \(String(localized: "collapsed"))"
            }
            // As the row's element says it.
            return controller.accessibilityLabel(for: lineItem, translation: translations.state(for: line.id), showsTime: showsTimes)
        case .membershipRun(let run):
            let state = controller.expandedRuns.contains(run.id) ? String(localized: "expanded") : String(localized: "collapsed")
            return "\(controller.summary(of: run)), \(state)"
        case .dayDivider, .unreadMarker, .catchUpCard:
            return nil
        }
    }

    private func announceSelection() {
        guard UIAccessibility.isVoiceOverRunning, let label = selectionLabel() else { return }
        UIAccessibility.post(notification: .announcement, argument: label)
    }

    /// The keys' actions for the selected message, as VoiceOver actions on
    /// the messages.
    func accessibilityActions(in view: MessageKeyView) -> [UIAccessibilityCustomAction] {
        guard case .line(let lineItem) = controller.selectedItem?.item else {
            if case .membershipRun = controller.selectedItem?.item {
                return [action(String(localized: "Show or Hide Events"), .activate, in: view)]
            }
            return []
        }
        let line = lineItem.line
        if controller.isCollapsed(lineItem) {
            var actions = [action(String(localized: "Show Message"), .activate, in: view)]
            if let nick = line.nick, !nick.isEmpty {
                actions.append(action(String(localized: "Actions for \(nick)…"), .userMenu, in: view))
            }
            return actions
        }
        var actions: [UIAccessibilityCustomAction] = []
        if controller.canReply(to: line) { actions.append(action(String(localized: "Reply"), .reply, in: view)) }
        if controller.canReact(to: line) { actions.append(action(String(localized: "Add Reaction"), .react, in: view)) }
        if !line.isRedacted {
            actions.append(action(String(localized: "Copy Text"), .copy, in: view))
            let links = links(of: line)
            if links.count == 1 {
                actions.append(action(String(localized: "Open \(LinkMenuTitle.title(for: links[0]))"), .activate, in: view))
            } else if links.count > 1 {
                actions.append(action(String(localized: "Open a Link…"), .activate, in: view))
            }
        }
        if let nick = line.nick, !nick.isEmpty {
            actions.append(action(String(localized: "Actions for \(nick)…"), .userMenu, in: view))
        }
        if let translation = translationAction(for: line) {
            let name = translation == .hide ? String(localized: "Hide Translation") : String(localized: "Translate")
            actions.append(action(name, .translate, in: view))
        }
        actions.append(action(String(localized: "Show Menu"), .showMenu, in: view))
        return actions
    }

    private func action(_ name: String, _ command: MessageKeyCommand, in view: MessageKeyView) -> UIAccessibilityCustomAction {
        UIAccessibilityCustomAction(name: name) { [weak view] _ in
            guard let view, let handler = view.handler else { return false }
            return handler.perform(command, key: nil, in: view)
        }
    }
}

// MARK: The selected row

/// Behind the selected row only: tells the controller where the row is,
/// for menus opened from the keyboard and for keeping the row in view.
struct SelectedRowAnchor: UIViewRepresentable {
    @Environment(MessageListController.self) private var controller
    let id: DisplayItemID

    // Both: a new view isn't always updated right after it's made. The
    // controller keeps it weakly, so there's nothing to undo.

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        controller.setSelectedRowView(view, for: id)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        controller.setSelectedRowView(view, for: id)
    }
}

#endif
