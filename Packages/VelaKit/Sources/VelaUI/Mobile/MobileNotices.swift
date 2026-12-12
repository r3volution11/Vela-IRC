// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(iOS)
import SwiftUI
import UIKit
import VelaCore
import VelaTheme

/// The window's notices at the top on iPhone and iPad, one under the
/// other, in Vela's notice capsule:
///
/// - a link Vela couldn't follow (``UIState/automationNotice``), as on
///   the Mac;
/// - **Undo**, for a few seconds after leaving, removing, hiding or
///   closing a channel or conversation, or removing or clearing Activity
///   (``AppModel/undoOffer``). The Mac has Edit → Undo instead; here it's
///   ⌘Z with a keyboard and the system's gestures too, which few people
///   know. While a sheet or Activity is in front of the conversation, the
///   notice shows there instead (the tabs' overview, Activity's list);
/// - **Back to Recap**, after a Recap's link showed a message
///   (``UIState/parkedRecap``), until it's used or closed.
struct MobileNotices: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.reducesMotion) private var reduceMotion

    private struct Shown: Equatable {
        var notice: UUID?
        var undo: UUID?
        var recap: UUID?
        var offersGuide = false
    }

    var body: some View {
        let covered = uiState.coversConversation
        let undo = covered || uiState.isActivityShown ? nil : app.undoOffer
        let recap = covered ? nil : uiState.parkedRecap
        let offersGuide = !covered && app.setupGuide.showsUpgradeOffer
        VStack(spacing: 8) {
            if let notice = uiState.automationNotice {
                AutomationNoticeCapsule(notice: notice)
                    .transition(transition)
            }
            if let undo {
                UndoNotice(offer: undo)
                    .transition(transition)
            }
            if let recap {
                RecapReturnNotice(presentation: recap)
                    .transition(transition)
            }
            // Vela 1's people, once: Set Up Vela.
            if offersGuide {
                SetupGuideOfferNotice()
                    .transition(transition)
            }
        }
        .padding(.top, PaletteMetrics.topInset)
        .padding(.horizontal, 24)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, alignment: .top)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: Shown(
            notice: uiState.automationNotice?.id, undo: undo?.id, recap: recap?.id, offersGuide: offersGuide
        ))
    }

    private var transition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity)
    }
}

/// "Left #vela  Undo": undoes what ``AppModel/undoOffer`` names, as ⌘Z
/// would. The whole notice is the button, so a finger can't miss it. It
/// goes after a few seconds (``UndoNoticeTimer``), but not while
/// VoiceOver's cursor or the pointer is on it. VoiceOver says it as it
/// comes, and reads it as one button, "Left #vela, Undo": double-tap
/// undoes.
struct UndoNotice: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    let offer: UndoOffer

    @AccessibilityFocusState private var isVoiceOverFocused: Bool
    @State private var isHovered = false
    @State private var wasHeld = false

    /// Said once per offer, wherever it shows first.
    private static var announced: UUID?

    private struct TimerKey: Equatable {
        let offer: UUID
        let isHeld: Bool
    }

    var body: some View {
        let isHeld = isVoiceOverFocused || isHovered
        Button { app.undo(offer) } label: {
            NoticeCapsule(systemImage: "arrow.uturn.backward", message: offer.message, devName: "Undo notice") {
                // The connection bubble's action, in the accent color.
                Text("Undo")
                    .font(.ui(size: 12, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.accentText])
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(offer.message), Undo")
        .accessibilityHint("Puts it back")
        .accessibilityIdentifier("undo-notice")
        .accessibilityFocused($isVoiceOverFocused)
        .onHover { isHovered = $0 }
        .onAppear {
            guard Self.announced != offer.id else { return }
            Self.announced = offer.id
            AccessibilityNotification.Announcement(UndoNoticeTimer.announcement(offer.message)).post()
        }
        .task(id: TimerKey(offer: offer.id, isHeld: isHeld)) {
            guard let wait = UndoNoticeTimer.wait(isHeld: isHeld, wasHeld: wasHeld, voiceOver: UIAccessibility.isVoiceOverRunning) else {
                wasHeld = true
                return
            }
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled else { return }
            app.dismissUndoOffer(offer)
        }
    }
}

/// "Recap of #vela  Back to Recap  ×", after a Recap's link showed a
/// message: shows the Recap again as it was, or (×) lets it go.
struct RecapReturnNotice: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    let presentation: RecapPresentation

    var body: some View {
        // What it covers now: Who, Where and When may have changed in it.
        let scope = presentation.session?.scope ?? presentation.value.scope
        NoticeCapsule(systemImage: "doc.text", message: RecapActions.title(for: scope, app: app), devName: "Back to Recap notice") {
            NoticeActionButton(title: "Back to Recap", hint: "Shows the Recap again, where you left it") {
                uiState.returnToParkedRecap()
            }
            NoticeCloseButton(label: "Close Recap") { uiState.discardParkedRecap() }
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Undo with nothing else focused

/// Makes sure something in the window can take Undo and Redo: ⌘Z and ⇧⌘Z,
/// Edit → Undo, and the system's gestures (three fingers, shaking), which
/// UIKit sends to the first responder and up the responder chain to the
/// window's undo manager (where `AppModel` registers). With the message
/// box or another field taking the keyboard, they go there first (typing
/// is undone first, as on the Mac); with nothing taking it, as after a
/// menu's Leave Channel on a touch screen, they'd go nowhere. So after
/// something that can be undone, this invisible view becomes the first
/// responder if nothing else is. It never takes the keyboard from
/// anything, and brings up no on-screen keyboard.
struct UndoResponder: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        UndoResponderView(offerID: app.undoOffer?.id)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
    }
}

private struct UndoResponderView: UIViewRepresentable {
    let offerID: UUID?

    func makeUIView(context: Context) -> UndoResponderUIView {
        UndoResponderUIView()
    }

    func updateUIView(_ view: UndoResponderUIView, context: Context) {
        guard let offerID, offerID != view.claimedFor else { return }
        view.claimedFor = offerID
        // After whatever the action changed has settled (a menu closing).
        DispatchQueue.main.async { view.claimIfFree() }
    }
}

final class UndoResponderUIView: UIView {
    var claimedFor: UUID?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override var canBecomeFirstResponder: Bool { true }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }

    /// ⌘Z and ⇧⌘Z, and F6 to go on to an area as from anywhere else.
    override var keyCommands: [UIKeyCommand]? {
        UndoKeys.commands + AreaCycleKeys.commands
    }

    /// Becomes the first responder unless a view already is (the message
    /// box, a field, an area taking the keyboard).
    func claimIfFree() {
        guard window != nil, !isFirstResponder else { return }
        if let view = UIResponder.velaFirstResponder as? UIView, !(view is UIWindow) { return }
        _ = becomeFirstResponder()
    }

    // Edit → Undo and Redo (⌘Z, ⇧⌘Z) look for a responder that takes
    // them; a text view does, a plain view doesn't.

    @objc func undo(_ sender: Any?) {
        undoManager?.undo()
    }

    @objc func redo(_ sender: Any?) {
        undoManager?.redo()
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(undo(_:)) { return undoManager?.canUndo ?? false }
        if action == #selector(redo(_:)) { return undoManager?.canRedo ?? false }
        return super.canPerformAction(action, withSender: sender)
    }
}

extension UIResponder {
    private static weak var foundFirstResponder: UIResponder?

    /// The first responder, if any: what an action sent to no one reaches
    /// first. With none, UIKit hands it to the window, or to nothing.
    static var velaFirstResponder: UIResponder? {
        foundFirstResponder = nil
        UIApplication.shared.sendAction(#selector(UIResponder.velaReportFirstResponder(_:)), to: nil, from: nil, for: nil)
        return foundFirstResponder
    }

    @objc(vela_reportFirstResponder:) private func velaReportFirstResponder(_ sender: Any?) {
        UIResponder.foundFirstResponder = self
    }
}
#endif
