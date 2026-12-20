// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import UIKit
import VelaCore

/// Find in Conversation on iPhone and iPad: iPadOS's own find bar
/// (`UIFindInteraction`), over the keyboard or at the bottom of the
/// window, with the system's ⌘F, ⌘G and ⇧⌘G (Edit → Find). It drives the
/// same `ConversationFindModel` as the Mac's bar, so the highlights and the
/// order (newest first) are the same.
///
/// ⌘F reaches it from wherever the keys are (the message box, the
/// messages, a list: `ConversationFindRouting`); the conversation's menu
/// ("Find in Conversation…"), VoiceOver's actions on its title and the
/// palette open it by touch (`UIState.showConversationFind`).
///
/// With tiles, each tile's conversation has one, and Find in Conversation
/// finds in the active tile's: ⌘F, the menus and the palette reach that
/// one only, and activating another tile closes the bar (as going to
/// another conversation does).
struct ConversationFindTouch: UIViewRepresentable {
    @Environment(UIState.self) private var uiState
    /// The active tile's conversation (or the window's one), which finds.
    @Environment(\.tileContext.isActive) private var isActive
    let bufferID: BufferID

    func makeUIView(context: Context) -> ConversationFindHostView {
        let view = ConversationFindHostView()
        view.isActive = isActive
        view.uiState = uiState
        view.bufferID = bufferID
        return view
    }

    func updateUIView(_ view: ConversationFindHostView, context: Context) {
        view.isActive = isActive
        view.uiState = uiState
        view.bufferID = bufferID
    }

    static func dismantleUIView(_ view: ConversationFindHostView, coordinator: ()) {
        view.detach()
    }
}

/// Holds the find interaction for a window's conversation (or a tile's).
/// Draws nothing and lets every touch through.
final class ConversationFindHostView: UIView, UIFindInteractionDelegate {
    weak var uiState: UIState? {
        didSet { register() }
    }
    /// In the active tile, or the window's one conversation: the host that
    /// finds (`host(among:)`). Another tile made active closes its bar.
    var isActive = true {
        didSet {
            if oldValue, !isActive, findInteraction.isFindNavigatorVisible {
                findInteraction.dismissFindNavigator()
            }
        }
    }
    var bufferID: BufferID? {
        didSet {
            // Another conversation: it finds in one at a time.
            if oldValue != nil, oldValue != bufferID, findInteraction.isFindNavigatorVisible {
                findInteraction.dismissFindNavigator()
            }
        }
    }
    private(set) lazy var findInteraction = UIFindInteraction(sessionDelegate: self)

    /// Every host, to find the one in a responder's window.
    @MainActor private static let hosts = NSHashTable<ConversationFindHostView>.weakObjects()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isAccessibilityElement = false
        addInteraction(findInteraction)
        Self.hosts.add(self)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        register()
        // A demo render's find (`--find`): the bar, with the words typed.
        if let demo = uiState?.demoConversationFind {
            uiState?.demoConversationFind = nil
            pendingDemo = demo
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(600))
                guard let self, self.window != nil else { return }
                self.findInteraction.searchText = demo.text
                self.present()
                // The bar without the on-screen keyboard, as it is with a
                // hardware one: the conversation shows, not the keys.
                try? await Task.sleep(for: .milliseconds(900))
                self.window?.endEditing(true)
            }
        }
    }

    /// The match a demo render asked for, until its session starts.
    private var pendingDemo: DemoConversationFind?

    /// Every host in a window sets the same two: they look for the active
    /// tile's host when they're called, so which tile's host came last
    /// doesn't matter.
    private func register() {
        guard window != nil, let uiState else { return }
        uiState.conversationFindPresenter = { [weak uiState] in
            guard let uiState else { return }
            Self.host(among: Self.hosts(of: uiState))?.present()
        }
        // Wherever it's open: by the time it closes, another tile may
        // already be the active one.
        uiState.conversationFindDismisser = { [weak uiState] in
            guard let uiState else { return }
            for host in Self.hosts(of: uiState) where host.findInteraction.isFindNavigatorVisible {
                host.findInteraction.dismissFindNavigator()
            }
        }
    }

    /// The hosts in `uiState`'s window.
    @MainActor private static func hosts(of uiState: UIState) -> [ConversationFindHostView] {
        hosts.allObjects.filter { $0.window != nil && $0.uiState === uiState }
    }

    /// The one that finds among a window's hosts: the active tile's. None
    /// when the active tile is empty.
    @MainActor private static func host(among hosts: [ConversationFindHostView]) -> ConversationFindHostView? {
        hosts.first { $0.isActive }
    }

    /// Gone with the conversation: the find bar goes too.
    func detach() {
        if findInteraction.isFindNavigatorVisible { findInteraction.dismissFindNavigator() }
        Self.hosts.remove(self)
    }

    func present() {
        guard window != nil else { return }
        findInteraction.presentFindNavigator(showingReplace: false)
    }

    /// The host that finds in `responder`'s window, if it has one: the
    /// active tile's.
    @MainActor static func host(for responder: UIResponder) -> ConversationFindHostView? {
        let window = (responder as? UIView)?.window
        return host(among: hosts.allObjects.filter { $0.window != nil && $0.window === window })
    }

    // MARK: UIFindInteractionDelegate

    func findInteraction(_ interaction: UIFindInteraction, sessionFor view: UIView) -> UIFindSession? {
        guard let uiState, let bufferID else { return nil }
        uiState.openConversationFind(bufferID: bufferID)
        guard let model = uiState.conversationFind else { return nil }
        if let demo = pendingDemo {
            pendingDemo = nil
            model.setQuery(demo.text, landingOn: demo.match)
        }
        return ConversationFindSession(model: model, interaction: interaction)
    }

    func findInteraction(_ interaction: UIFindInteraction, didEnd session: UIFindSession) {
        // Closed (Done, Esc, a tap elsewhere): the highlights go. The
        // keyboard stays where it is: on iPhone, bringing up the message
        // box's would cover what was found.
        uiState?.closeConversationFind(focusingMessageBox: false)
    }
}

/// The system's find bar's view of `ConversationFindModel`: it types, it
/// asks how many and which one, and steps; "forward" (⌘G, the bar's down
/// arrow) is Find Next, the next older match.
final class ConversationFindSession: UIFindSession {
    let model: ConversationFindModel
    private weak var interaction: UIFindInteraction?

    init(model: ConversationFindModel, interaction: UIFindInteraction) {
        self.model = model
        self.interaction = interaction
        super.init()
        // Matching ends after a pause, off the main actor: the count is
        // asked for again once it has.
        model.onResultsChanged = { [weak interaction] in interaction?.updateResultCount() }
    }

    override var resultCount: Int { model.matches.count }

    override var highlightedResultIndex: Int {
        model.matches.isEmpty ? NSNotFound : model.current
    }

    override var supportsReplacement: Bool { false }

    override func performSearch(query: String, options: UITextSearchOptions?) {
        model.setQuery(query, options: options.map(Self.options(from:)))
    }

    /// The find bar's Match Case and Contains, Starts With or Whole Words.
    /// Accents are always ignored, as on the Mac.
    nonisolated static func options(from options: UITextSearchOptions) -> ConversationFindOptions {
        let wordMatch: ConversationFindOptions.WordMatch = switch options.wordMatchMethod {
        case .startsWith: .startsWith
        case .fullWord: .wholeWord
        default: .contains
        }
        return ConversationFindOptions(matchesCase: !options.stringCompareOptions.contains(.caseInsensitive), wordMatch: wordMatch)
    }

    /// The find bar calls this as words are typed into it, before they're
    /// searched, not only for its arrows and Return: such a step would be
    /// taken in the new words' matches, so they'd open on their second
    /// match. Dropped instead, as in 2.0 (`ConversationFindModel.step`).
    override func highlightNextResult(in direction: UITextStorageDirection) {
        model.step(direction == .forward ? 1 : -1, waitsForTyping: false)
    }

    override func invalidateFoundResults() {
        model.linesChanged()
    }
}

/// ⌘F, ⌘G and ⇧⌘G (the system's Edit → Find) from the views that take the
/// keys: the message box, the messages and the keyboard areas. Each asks
/// the conversation's find host in its window.
@MainActor
enum ConversationFindRouting {
    static let actions: Set<Selector> = [
        #selector(UIResponder.find(_:)), #selector(UIResponder.findNext(_:)), #selector(UIResponder.findPrevious(_:)),
    ]

    /// Whether `responder` handles `action`: nil for another action.
    static func canPerform(_ action: Selector, from responder: UIResponder) -> Bool? {
        guard actions.contains(action) else { return nil }
        guard let host = ConversationFindHostView.host(for: responder) else { return false }
        if action == #selector(UIResponder.find(_:)) { return true }
        // Find Next and Previous: while it's open with something found,
        // or words typed that a step searches first.
        return host.uiState?.conversationFind?.canStep == true
    }

    static func find(from responder: UIResponder) {
        ConversationFindHostView.host(for: responder)?.present()
    }

    static func step(_ delta: Int, from responder: UIResponder) {
        guard let host = ConversationFindHostView.host(for: responder) else { return }
        if host.findInteraction.isFindNavigatorVisible {
            delta > 0 ? host.findInteraction.findNext() : host.findInteraction.findPrevious()
        } else {
            host.uiState?.conversationFind?.step(delta)
        }
    }
}
#endif
