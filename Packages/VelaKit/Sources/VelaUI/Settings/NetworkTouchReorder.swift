// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Observation
import SwiftUI
import UniformTypeIdentifiers

/// Settings → Networks on iPhone and iPad: touch and hold a network, then
/// drag it to change the order, in the list itself. As in iOS's own lists,
/// holding still shows the network's menu and dragging after the lift moves
/// it: a system drag (`onDrag`), which works with `contextMenu`, where a
/// gesture of Vela's would fight the menu's long press (and a drag that
/// starts at once would fight the page's scrolling). The Mac drags the rows
/// with `ReorderController` instead. (It builds on the Mac too, for its
/// tests, but only iPhone and iPad use it.)
///
/// While the drag is over the list, the networks show in the order a drop
/// would give, with a gap where the dragged one would go, and the list
/// draws the dragged network itself, full size under the finger, as iOS's
/// lists do (the system's own preview of a drag shrinks once it moves, and
/// SwiftUI can't ask for it full size, so it's left empty). Dropping it
/// glides it into the gap and moves it with
/// `AppModel.moveNetwork(_:toIndex:)`, once. Dragged off the list, the
/// networks go back to how they were, so a drag let go elsewhere changes
/// nothing. Top-level networks (a bouncer with its networks) move among
/// themselves, a bouncer's networks among theirs.
@MainActor
@Observable
final class NetworkTouchReorder {
    /// The network being dragged, from the moment it's lifted.
    private(set) var dragged: UUID?
    /// The networks it moves among, in their order before the drag.
    private var siblings: [UUID] = []
    /// The siblings in the order a drop here would give, while the drag is
    /// over the list; nil otherwise.
    private(set) var order: [UUID]?
    /// Where the dragged network is drawn while over the list: its top, in
    /// the list's coordinates, and its height.
    private(set) var lifted: (top: CGFloat, height: CGFloat)?
    /// How far below the dragged network's top the finger holds it.
    @ObservationIgnored private var grip: CGFloat = 0
    /// A drop gliding into its gap, finished when it gets there.
    @ObservationIgnored private var pendingDrop: (() -> Void)?

    /// The drag's item, as `id` is lifted among `siblings`: only Vela sees
    /// it (another app can't take it), and it carries the network's id as
    /// its name, so the list knows the drag is its own.
    func begin(_ id: UUID, siblings: [UUID]) -> NSItemProvider {
        // iOS asks for the item more than once (as it's lifted, and as
        // the drag starts): the same drag goes on.
        if dragged != id || order == nil {
            finishDrop()
            dragged = id
            self.siblings = siblings
            order = nil
            lifted = nil
        }
        let provider = NSItemProvider()
        provider.suggestedName = id.uuidString
        provider.registerDataRepresentation(for: .plainText, visibility: .ownProcess) { completion in
            completion(Data(id.uuidString.utf8), nil)
            return nil
        }
        return provider
    }

    /// Whether a drag over the list is one of its networks, lifted here:
    /// not text from another app, or a network from another window.
    func owns(_ info: DropInfo) -> Bool {
        guard let dragged, pendingDrop == nil else { return false }
        return info.itemProviders(for: [.plainText]).contains { $0.suggestedName == dragged.uuidString }
    }

    /// The finger is at `location` in the list's coordinate space, where
    /// `frames` has every network's frame: the dragged network follows it,
    /// and the order follows the dragged network.
    func update(at location: CGPoint, frames: ReorderController<UUID>, reduceMotion: Bool) {
        guard let dragged, pendingDrop == nil, let span = frames.span(of: dragged) else { return }
        let height = span.upperBound - span.lowerBound
        if order == nil {
            // Held where the finger is on it; from off the list, by its middle.
            let held = location.y - span.lowerBound
            grip = (0...height).contains(held) ? held : height / 2
        }
        lifted = (location.y - grip, height)
        let shown = order ?? siblings
        guard let index = frames.dropIndex(of: dragged, among: shown, at: location),
              let from = shown.firstIndex(of: dragged) else { return }
        guard order == nil || index != from else { return }
        var next = shown
        next.remove(at: from)
        next.insert(dragged, at: min(index, next.count))
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) { order = next }
    }

    /// The drag left the list: everything goes back where it was.
    func exit(reduceMotion: Bool) {
        guard order != nil, pendingDrop == nil else { return }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
            order = nil
            lifted = nil
        }
    }

    /// Dropped: the dragged network glides into its gap (`frames` says
    /// where that is), then `commit` gets it and its index among its
    /// siblings, if it moved. The list already shows that order, so the
    /// move itself changes nothing on screen.
    func drop(frames: ReorderController<UUID>, reduceMotion: Bool, commit: @escaping (UUID, Int) -> Void) {
        guard let dragged, let order else {
            reset()
            return
        }
        let siblings = siblings
        pendingDrop = {
            if let index = order.firstIndex(of: dragged), order != siblings {
                commit(dragged, index)
            }
        }
        guard !reduceMotion, let slot = frames.span(of: dragged), let lifted else {
            finishDrop()
            return
        }
        withAnimation(.smooth(duration: 0.22), completionCriteria: .logicallyComplete) {
            self.lifted = (slot.lowerBound, lifted.height)
        } completion: { [weak self] in
            self?.finishDrop()
        }
    }

    /// Makes the move a drop is gliding into, with animations off.
    private func finishDrop() {
        guard let move = pendingDrop else { return }
        pendingDrop = nil
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            move()
            reset()
        }
    }

    private func reset() {
        dragged = nil
        siblings = []
        order = nil
        lifted = nil
    }

    /// Whether `id` is the network being dragged over the list, drawn as
    /// the gap it would drop into.
    func isGap(_ id: UUID) -> Bool {
        order != nil && dragged == id
    }

    /// `items` in the order the drag shows, when they're the networks it
    /// moves among: those take each other's places (anything else, such as
    /// a bouncer network whose bouncer is gone, stays where it is). As they
    /// are otherwise.
    func arranged<Item>(_ items: [Item], id: (Item) -> UUID) -> [Item] {
        guard let order else { return items }
        let members = Set(order)
        let slots = items.indices.filter { members.contains(id(items[$0])) }
        guard slots.count == order.count else { return items }
        let byID = Dictionary(items.map { (id($0), $0) }, uniquingKeysWith: { first, _ in first })
        var arranged = items
        for (slot, itemID) in zip(slots, order) {
            if let item = byID[itemID] { arranged[slot] = item }
        }
        return arranged
    }
}

/// The network list's drop target: the whole list, so the finger's place
/// is in the list's own coordinates, those the rows' frames are in.
struct NetworkReorderDropDelegate: DropDelegate {
    let drag: NetworkTouchReorder
    let frames: ReorderController<UUID>
    let reduceMotion: Bool
    let commit: (UUID, Int) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        drag.owns(info)
    }

    func dropEntered(info: DropInfo) {
        guard drag.owns(info) else { return }
        drag.update(at: info.location, frames: frames, reduceMotion: reduceMotion)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard drag.owns(info) else { return DropProposal(operation: .forbidden) }
        drag.update(at: info.location, frames: frames, reduceMotion: reduceMotion)
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        drag.exit(reduceMotion: reduceMotion)
    }

    func performDrop(info: DropInfo) -> Bool {
        guard drag.owns(info) else { return false }
        drag.drop(frames: frames, reduceMotion: reduceMotion, commit: commit)
        return true
    }
}

#if os(iOS)
extension View {
    /// Lets network `id` be touched, held and dragged among `siblings` in
    /// Settings → Networks (see `NetworkTouchReorder`). The system's
    /// preview of the drag is empty: the list draws the network under the
    /// finger. Nothing when it has nothing to move among.
    @ViewBuilder
    func touchReorderable(_ id: UUID, siblings: [UUID], drag: NetworkTouchReorder) -> some View {
        if siblings.count > 1, siblings.contains(id) {
            onDrag { drag.begin(id, siblings: siblings) } preview: {
                Color.clear.frame(width: 1, height: 1)
            }
        } else {
            self
        }
    }
}
#endif
