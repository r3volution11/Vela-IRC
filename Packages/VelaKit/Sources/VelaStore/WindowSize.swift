// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

// Vela 2.7's responsive layouts: how big a window, or a tile in it, is, and
// what Vela picks for each size. A size is measured in ems, where one em is
// the chat text's size (`ChatStyle.fontSize`: 13 points on the Mac, 16 on
// iPhone and iPad, and more at a bigger text size), so the same window
// counts as smaller with bigger text. Vela never changes the text size.
//
// Pure, so the rules are tested without a window, on the Mac and on iOS
// (VelaKit-Core). `WindowSizes` in VelaUI measures the windows and their
// tiles and commits what these rules say; docs/ARCHITECTURE.md ("Window
// Sizes") follows a size from a window's frame to a message row.

/// How wide a window, or a tile, is.
public enum WidthClass: String, CaseIterable, Sendable {
    /// Under 40 em: an iPhone upright, an iPad's narrow split, a tile.
    case narrow
    /// 40 to 70 em.
    case medium
    /// 70 em and wider.
    case wide
}

/// A window's or a tile's size: its width, and whether it's short, which
/// goes with any width.
public struct WindowSize: Hashable, Sendable, CustomStringConvertible {
    public var width: WidthClass
    /// Under 30 em tall: an iPhone held sideways.
    public var isShort: Bool

    public init(width: WidthClass, isShort: Bool = false) {
        self.width = width
        self.isShort = isShort
    }

    /// "narrow", "medium,short".
    public var description: String { isShort ? "\(width.rawValue),short" : width.rawValue }
}

/// A tile's size, and whether Columns leaves its messages' text room
/// enough (at least 25 em).
public struct TileSize: Hashable, Sendable {
    public var size: WindowSize
    public var columnsFit: Bool

    public init(size: WindowSize, columnsFit: Bool = true) {
        self.size = size
        self.columnsFit = columnsFit
    }
}

/// What Vela does with the panes at a size, in the Sidebar layout.
public enum PanePick: String, Sendable {
    /// As the person set them.
    case own
    /// The sidebar at its icon rail while the member list shows (Medium).
    case railByMembers
    /// The sidebar and the member list as panels over the conversation,
    /// as on iPhone (Narrow, where panels exist).
    case panels
}

/// What the person chose for each size: nil for Automatic (Vela's pick).
/// Short's choice, when there is one, goes before the width's.
public struct SizeChoices<Value: Hashable & Sendable>: Hashable, Sendable {
    public var narrow: Value?
    public var medium: Value?
    public var wide: Value?
    public var short: Value?

    public init(narrow: Value? = nil, medium: Value? = nil, wide: Value? = nil, short: Value? = nil) {
        self.narrow = narrow
        self.medium = medium
        self.wide = wide
        self.short = short
    }

    /// The choice for a width.
    public subscript(width: WidthClass) -> Value? {
        switch width {
        case .narrow: narrow
        case .medium: medium
        case .wide: wide
        }
    }

    /// The choice that applies at `size`: Short's, then the width's.
    public func choice(at size: WindowSize) -> Value? {
        (size.isShort ? short : nil) ?? self[size.width]
    }

    /// Nothing chosen: every size Automatic.
    public var isEmpty: Bool { narrow == nil && medium == nil && wide == nil && short == nil }
}

/// The sizes and what Vela picks at each, in ems of the chat text.
///
/// Each boundary has a little give (hysteresis): a window that just became
/// Narrow stays Narrow until it's 2 em past the line, so a window resized
/// back and forth across it doesn't switch on every frame.
public enum WindowSizeRules {
    /// Narrow under 40 em; once Narrow, until 42.
    public static let narrowBelow = 40.0
    public static let narrowLeavesAt = 42.0
    /// Wide from 70 em; once Wide, until under 68.
    public static let wideFrom = 70.0
    public static let wideLeavesBelow = 68.0
    /// Short under 30 em tall; once Short, until 32.
    public static let shortBelow = 30.0
    public static let shortLeavesAt = 32.0
    /// Columns' message text needs 25 em; once it didn't fit, 26.5.
    public static let columnsTextFrom = 25.0
    public static let columnsTextReturnsAt = 26.5

    // MARK: Sizes

    /// The width class of `points` at `em` points to the em. `was`: the
    /// class it had (nil the first time, which goes by the plain lines).
    public static func width(_ points: Double, em: Double, was: WidthClass?) -> WidthClass {
        let ems = points / max(1, em)
        switch was {
        case .narrow?:
            if ems < narrowLeavesAt { return .narrow }
            return ems >= wideFrom ? .wide : .medium
        case .wide?:
            if ems >= wideLeavesBelow { return .wide }
            return ems < narrowBelow ? .narrow : .medium
        case .medium?, nil:
            if ems < narrowBelow { return .narrow }
            return ems >= wideFrom ? .wide : .medium
        }
    }

    /// Whether `points` tall is short at `em` points to the em. `was`: as
    /// it was (nil the first time).
    public static func isShort(_ points: Double, em: Double, was: Bool?) -> Bool {
        let ems = points / max(1, em)
        return ems < (was == true ? shortLeavesAt : shortBelow)
    }

    /// Whether Columns leaves its message text room, `textWidth` points
    /// (the tile less the time and nick columns and the row's padding).
    /// `did`: whether it did (nil the first time).
    public static func columnsFit(textWidth: Double, em: Double, did: Bool?) -> Bool {
        let ems = textWidth / max(1, em)
        return ems >= (did == false ? columnsTextReturnsAt : columnsTextFrom)
    }

    // MARK: What Vela picks

    /// The message style a tile `tile` big shows: Short's choice if there
    /// is one, then its width's; else Vela's pick, which is Modern for
    /// Columns in a Narrow tile, and in a Medium one its text doesn't fit;
    /// else the person's own, `own`.
    public static func messageStyle(own: ChatLayout, at tile: TileSize, chosen: SizeChoices<ChatLayout>) -> ChatLayout {
        if let choice = chosen.choice(at: tile.size) { return choice }
        guard own == .columns else { return own }
        switch tile.size.width {
        case .narrow: return .grouped
        case .medium: return tile.columnsFit ? own : .grouped
        case .wide: return own
        }
    }

    /// The density at `size`: in a Short window, Short's choice if there
    /// is one, else Standard for Comfortable (only an exact Comfortable:
    /// spacing set by hand stays). `own` is the person's (nil when they've
    /// set the spacing themselves).
    public static func density(own: PresetChoice?, at size: WindowSize, chosen: PresetChoice?) -> PresetChoice? {
        guard size.isShort else { return own }
        if let chosen { return chosen }
        return own == .comfortable ? .standard : own
    }

    /// What Vela does with the panes at `size`, for a window laid out as
    /// `ownWindowLayout` (the person's own, as `navigation.style` has it).
    /// Only in the Sidebar layout, and only where the person chose nothing
    /// for the size: Narrow gets panels where there are panels
    /// (`hasPanels`, iPhone and iPad), else the rail; Medium the rail by
    /// the member list; Wide what they set. Short changes no panes.
    public static func panes(
        ownWindowLayout: NavigationStyle, at size: WindowSize, chosen: SizeChoices<PresetChoice>, hasPanels: Bool
    ) -> PanePick {
        // A window layout they chose for the size is laid out as they set it.
        if chosen.choice(at: size) != nil { return .own }
        guard ownWindowLayout == .sidebar else { return .own }
        switch size.width {
        case .narrow: return hasPanels ? .panels : .railByMembers
        case .medium: return .railByMembers
        case .wide: return .own
        }
    }
}
