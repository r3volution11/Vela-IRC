// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import VelaCore

/// With several tiles, only the active tile's message box takes what's
/// typed. A message box can still have the keyboard when another tile
/// becomes the active one: Split Right makes an empty tile active, whose
/// field takes the keyboard as it joins the window; a click on another
/// tile's header leaves the keys where they were. What was typed there
/// would go to the wrong conversation, and Return would send it.
///
/// So before a key goes into a message box in a tile that isn't the active
/// one, its gate asks whether the active tile changed since the box took
/// the keyboard (``AppModel/tileActivations``). If it didn't, the box took
/// the keyboard while another tile was active (Tab, VoiceOver, a Mention
/// in its messages), and its tile becomes the active one, as a click makes
/// it. If it did, the key goes on to the active tile's message box, or its
/// empty tile's field (`TileKeyTargets`), which takes the keyboard: nothing
/// typed is lost. Only while that isn't in the window yet (the moment
/// after a split) is the key dropped, with a beep on the Mac, and the
/// keyboard asked for there.
///
/// Per key, in the active tile's box, it's a nil check and one comparison
/// of tile IDs; the rest runs only for a key that isn't the box's.
@MainActor
struct TypingGate {
    /// The message box's tile; nil outside one, where everything typed is
    /// the box's.
    let tile: TileID?
    let app: AppModel
    let uiState: UIState

    /// What the window's activations stand at, as the box takes the
    /// keyboard.
    func stamp() -> Int { app.tileActivations }

    /// For a key in a box that took the keyboard at `stamp` (nil: it never
    /// did): nil if the key is the box's, otherwise the tile it's for, the
    /// active one.
    func redirect(since stamp: Int?) -> TileID? {
        guard let tile else { return nil }
        let active = app.activeTileID
        guard active != tile else { return nil }
        tookKeyboard(at: stamp)
        return app.activeTileID == tile ? nil : active
    }

    /// The box took the keyboard at `stamp` and has it still: its tile
    /// becomes the active one (Tab, F6, VoiceOver, a Mention in its
    /// messages), unless a tile was made active since. Then the box took
    /// the keyboard on the way to another tile (⌘] then ⌘[ ⌘[, faster than
    /// it could say so), and making its tile active would take you back
    /// there, with what you type next.
    func tookKeyboard(at stamp: Int?) {
        guard let tile, app.activeTileID != tile, let stamp, stamp == app.tileActivations,
              app.tileGroup?.layout.tile(tile) != nil else { return }
        app.activateTile(tile)
    }

    /// A focus request reached the box: whether it takes the keyboard. Yes
    /// in the active tile, and in another while no tile was made active
    /// since the request (VoiceOver's Reply in a tile that isn't active,
    /// which becomes the active one). Otherwise another tile became active
    /// after it, before the window updated (⌘[ ⌘[ back to back): that
    /// tile's box answers its own request, and this one taking the
    /// keyboard too, in the same update, could leave it here.
    func answersFocusRequest() -> Bool {
        guard let tile, app.activeTileID != tile else { return true }
        return uiState.requests(for: tile).focusStamp == app.tileActivations
    }

    /// Puts the keyboard in `tile`'s view for what's typed, in `window`, and
    /// returns it; or, while there's none, asks for the keyboard there (it
    /// goes in as the view joins the window) and returns nil.
    func takeKeyboard(for tile: TileID, in window: PlatformWindow?) -> PlatformView? {
        if let target = TileKeyTargets.view(for: tile), let window, target.window === window {
            #if os(macOS)
            if window.makeFirstResponder(target) { return target }
            #else
            if target.becomeFirstResponder() { return target }
            #endif
        }
        uiState.focusInput(tile: tile)
        return nil
    }
}

/// Each tile's view for what's typed while it's in a window: its message
/// box, or an empty tile's search field. Where a key typed into another
/// tile's box goes instead (`TypingGate`). Tile IDs are unique across
/// windows.
@MainActor
enum TileKeyTargets {
    private final class Entry {
        weak var view: PlatformView?
        init(_ view: PlatformView) { self.view = view }
    }

    private static var entries: [TileID: Entry] = [:]

    /// `view` joined (`inWindow`) or left a window, as `tile`'s.
    static func update(_ view: PlatformView, tile: TileID?, inWindow: Bool) {
        guard let tile else { return }
        if inWindow {
            entries[tile] = Entry(view)
        } else if entries[tile].map({ $0.view === view || $0.view == nil }) == true {
            entries[tile] = nil
        }
    }

    static func view(for tile: TileID) -> PlatformView? {
        guard let view = entries[tile]?.view, view.window != nil else { return nil }
        return view
    }
}
