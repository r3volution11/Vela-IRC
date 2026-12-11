// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Something you just did that ⌘Z undoes, for the Undo button iPhone and
/// iPad show for a few seconds after it (``AppModel/undoOffer``): touch
/// screens have no Edit menu in sight, and few people know the gestures
/// (shaking, or swiping three fingers left).
nonisolated public struct UndoOffer: Identifiable, Equatable, Sendable {
    public let id: UUID
    /// The undo manager's name for it: "Leave Channel", "Clear Activity".
    public let actionName: String
    /// What happened, for the button's notice: "Left #vela".
    public let message: String
    /// The channel or conversation it would bring back; nil for Activity.
    public let bufferID: BufferID?

    public init(id: UUID = UUID(), actionName: String, message: String, bufferID: BufferID? = nil) {
        self.id = id
        self.actionName = actionName
        self.message = message
        self.bufferID = bufferID
    }
}

extension AppModel {
    /// Called as an undo is registered under `actionName`: for something
    /// you did (not the redo an undo registers, nor the undo a redo does),
    /// it becomes the ``undoOffer``.
    func offerUndo(_ actionName: String, message: String, bufferID: BufferID? = nil) {
        guard let undoManager, !undoManager.isUndoing, !undoManager.isRedoing else { return }
        undoOffer = UndoOffer(actionName: actionName, message: message, bufferID: bufferID)
    }

    /// An undo or a redo ran: there's nothing left to offer.
    func undoOfferUsed() {
        undoOffer = nil
    }

    /// Undoes ``undoOffer``, if ⌘Z would still undo it: the Undo button.
    /// Returns whether it did.
    @discardableResult
    public func undo(_ offer: UndoOffer) -> Bool {
        guard undoOffer?.id == offer.id, let undoManager, undoManager.canUndo,
              undoManager.undoActionName == offer.actionName
        else {
            if undoOffer?.id == offer.id { undoOffer = nil }
            return false
        }
        undoManager.undo()
        undoOffer = nil
        return true
    }

    /// Forgets the offer without undoing it (its notice was closed, or ran
    /// out of time). ⌘Z still undoes it.
    public func dismissUndoOffer(_ offer: UndoOffer) {
        if undoOffer?.id == offer.id { undoOffer = nil }
    }

    /// "Left #vela", "Removed #vela", "Closed the conversation with alice".
    static func undoMessage(_ actionName: String, name: String) -> String {
        switch actionName {
        case "Leave Channel": "Left \(name)"
        case "Hide Channel": "Hid \(name)"
        case "Remove Channel": "Removed \(name)"
        case "Close Conversation": "Closed the conversation with \(name)"
        default: actionName
        }
    }
}
