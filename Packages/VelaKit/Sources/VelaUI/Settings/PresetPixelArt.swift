// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaStore
import VelaTheme

/// Little 8-bit pictures of the preset choices, for Settings → Presets and
/// the Presets rows at the top of Settings → Appearance.
///
/// Each choice is a 32 × 20 sprite, written out below a character per pixel;
/// each character is an ``Ink``, a color of the current theme. A picture
/// shows only what its choice changes: the window layouts are the whole
/// window, the message styles and densities just the messages.
enum PresetPixelArt {
    static let columns = 32
    static let rows = 20

    /// The theme color a sprite character stands for.
    enum Ink: Character, CaseIterable {
        case background = "."
        case sidebar = "s"
        case sidebarSelection = "S"
        case sidebarText = "k"
        case sidebarSelectedText = "K"
        case sidebarHeader = "h"
        case titleBar = "t"
        case title = "T"
        case topic = "u"
        case divider = "-"
        case columnDivider = "|"
        case tabBar = "b"
        case activeTab = "P"
        case activeTabText = "F"
        case tabText = "f"
        case text = "w"
        case time = "m"
        case nick1 = "1"
        case nick2 = "2"
        case nick3 = "3"
        case nick4 = "4"
        case accent = "a"
        case input = "i"
        case placeholder = "e"
        case close = "r"
        case minimize = "y"
        case zoom = "g"
    }

    /// A horizontal run of pixels in one ink: what gets drawn, one
    /// rectangle each, rather than every pixel on its own.
    struct Run: Equatable {
        let row: Int
        let column: Int
        let length: Int
        let ink: Ink
    }

    /// The runs of `choice`'s sprite (none for a choice without one).
    static func runs(for choice: PresetChoice) -> [Run] {
        runsByChoice[choice.id] ?? []
    }

    /// Worked out once, from `sprites`, with When Tabs Don't Fit's choices
    /// drawn as the layouts they show (`TitleBarFallbackPicker`).
    private static let runsByChoice: [String: [Run]] = {
        var all = sprites
        all[PresetChoice.fallbackTop.id] = sprites[PresetChoice.tabsOnTop.id]
        all[PresetChoice.fallbackBottom.id] = tabsAtBottom
        all[PresetChoice.fallbackSidebar.id] = sprites[PresetChoice.sidebar.id]
        all[PresetChoice.fallbackFocus.id] = sprites[PresetChoice.focus.id]
        all[PresetChoice.fallbackNone.id] = sprites[PresetChoice.tabsInTitleBar.id]
        return all.mapValues { runs(of: $0) }
    }()

    /// Tabs at the bottom, above the message box: the Tabs layout's rows,
    /// moved down.
    private static let tabsAtBottom = [
        "tttttttttttttttttttttttttttttttt",
        "trtytgttTTTTTtuuuuuuuuuuuttttttt",
        "tttttttttttttttttttttttttttttttt",
        "--------------------------------",
        "................................",
        ".111.mm.........................",
        ".wwwwwwwwwwwwwwwwwwwwwww........",
        ".wwwwwwwwwwwww..................",
        "................................",
        ".222.mm.........................",
        ".wwwwwwwwwwwwwwwwww.............",
        "--------------------------------",
        "bPFFFPbbffffbbfffffbbfffbbffffbb",
        "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
        "bPFFFFPbbfffffbbfffbbbbbbbbbbbbb",
        "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
    ] + messageBox

    nonisolated static func runs(of sprite: [String]) -> [Run] {
        var runs: [Run] = []
        for (row, line) in sprite.enumerated() {
            var column = 0
            for (character, group) in line.chunked() {
                if let ink = Ink(rawValue: character) {
                    runs.append(Run(row: row, column: column, length: group, ink: ink))
                }
                column += group
            }
        }
        return runs
    }

    // MARK: Sprites

    // A window's input box, at the bottom of each layout.
    private static let messageBox = [
        "..iiiiiiiiiiiiiiiiiiiiiiiiiiii..",
        ".ieeeeeeeiiiiiiiiiiiiiiiiiiiiai.",
        "..iiiiiiiiiiiiiiiiiiiiiiiiiiii..",
        "................................",
    ]

    // The conversation under a one-row title bar (Compact Tabs, Focus).
    private static let conversation = [
        "................................",
        ".111.mm.........................",
        ".wwwwwwwwwwwwwwwwwwwwwww........",
        ".wwwwwwwwwwwww..................",
        "................................",
        ".222.mm.........................",
        ".wwwwwwwwwwwwwwwwww.............",
        "................................",
        ".333.mm.........................",
        ".wwwwwwwwwwwwwwwwwwwww..........",
        ".wwwwwwww.......................",
        "................................",
    ]

    /// Every choice's sprite, by choice id.
    static let sprites: [String: [String]] = [
        PresetChoice.sidebar.id: [
            "sssssssss-tttttttttttttttttttttt",
            "srsysgsss-tTTTTtuuuuuuuuuttttttt",
            "sssssssss-tttttttttttttttttttttt",
            "sssssssss-----------------------",
            "shhhhhsss-......................",
            "sSSSSSSSs-.111.mm...............",
            "sSKKKKSSs-.wwwwwwwwwwwwwwwww....",
            "sSSSSSSSs-.wwwwwwwwwww..........",
            "sssssssss-......................",
            "skkkkksss-.222.mm...............",
            "sssssssss-.wwwwwwwwwwwwwww......",
            "skkksssss-......................",
            "sssssssss-.333.mm...............",
            "shhhhssss-.wwwwwwwwwwwwwwwwwww..",
            "sssssssss-.wwwwwwww.............",
            "skkkkssss-......................",
            "sssssssss-..iiiiiiiiiiiiiiiiii..",
            "skkkkkkss-.ieeeeeeeiiiiiiiiiiai.",
            "sssssssss-..iiiiiiiiiiiiiiiiii..",
            "sssssssss-......................",
        ],
        PresetChoice.tabsOnTop.id: [
            "tttttttttttttttttttttttttttttttt",
            "trtytgttTTTTTtuuuuuuuuuuuttttttt",
            "tttttttttttttttttttttttttttttttt",
            "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
            "bPFFFFPbbfffffbbfffbbbbbbbbbbbbb",
            "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
            "bPFFFPbbffffbbfffffbbfffbbffffbb",
            "--------------------------------",
            "................................",
            ".111.mm.........................",
            ".wwwwwwwwwwwwwwwwwwwwwww........",
            ".wwwwwwwwwwwww..................",
            "................................",
            ".222.mm.........................",
            ".wwwwwwwwwwwwwwwwww.............",
            "................................",
        ] + messageBox,
        PresetChoice.tabsInTitleBar.id: [
            "tttttttttttttttttttttttttttttttt",
            "trtytgttPFFPtffftutPFFFPtffftfft",
            "tttttttttttttttttttttttttttttttt",
            "--------------------------------",
            "tttttttttttttttttttttttttttttttt",
            "tuuuuuuuuuuuuuuuuuuutttttttttttt",
            "tttttttttttttttttttttttttttttttt",
            "--------------------------------",
            "................................",
            ".111.mm.........................",
            ".wwwwwwwwwwwwwwwwwwwwwww........",
            ".wwwwwwwwwwwww..................",
            "................................",
            ".222.mm.........................",
            ".wwwwwwwwwwwwwwwwww.............",
            "................................",
        ] + messageBox,
        PresetChoice.focus.id: [
            "tttttttttttttttttttttttttttttttt",
            "trtytgttTTTTTtuuuuuuuuuuuttttttt",
            "tttttttttttttttttttttttttttttttt",
            "--------------------------------",
        ] + conversation + messageBox,
        PresetChoice.modern.id: [
            "................................",
            "..1111..mm......................",
            "..wwwwwwwwwwwwwwwwwwwwwwww......",
            "..wwwwwwwwwwwwww................",
            "................................",
            "..222..mm.......................",
            "..wwwwwwwwwwwwwwwwwwww..........",
            "................................",
            "..33333..mm.....................",
            "..wwwwwwwwwwwwwwwwwwwwwwwwwww...",
            "..wwwwwwwwwwwwwwwwwww...........",
            "..wwwwwwwww.....................",
            "................................",
            "..1111..mm......................",
            "..wwwwwwwwwwwwwwwwwwwwwwwww.....",
            "................................",
            "..444..mm.......................",
            "..wwwwwwwwwwwwwwwww.............",
            "................................",
            "................................",
        ],
        PresetChoice.classicIRC.id: [
            "................................",
            ".mmmm.m111m.wwwwwwwwwwwwwwwwww..",
            "................................",
            ".mmmm.m2222m.wwwwwwwwwwww.......",
            "................................",
            ".mmmm.m33m.wwwwwwwwwwwwwwwwwwww.",
            "................................",
            ".mmmm.m111m.wwwwwwww............",
            "................................",
            ".mmmm.m4444m.wwwwwwwwwwwwwwwww..",
            "................................",
            ".mmmm.m2222m.wwwwwwwwwwwwwwwwwww",
            "................................",
            ".mmmm.m33m.wwwwwwwwwwwww........",
            "................................",
            ".mmmm.m111m.wwwwwwwwwwwwwwwwwww.",
            "................................",
            ".mmmm.m4444m.wwwwwwwwww.........",
            "................................",
            "................................",
        ],
        PresetChoice.columns.id: [
            "............|...................",
            ".mmmm..1111.|.wwwwwwwwwwwwwwww..",
            "............|...................",
            ".mmmm...222.|.wwwwwwwwwwwwwwwwww",
            "............|.wwwwwwwwww........",
            "............|...................",
            ".mmmm....33.|.wwwwwwwwwwwww.....",
            "............|...................",
            ".mmmm.44444.|.wwwwwwwwwwwwwwwww.",
            "............|...................",
            ".mmmm..1111.|.wwwwwwwww.........",
            "............|...................",
            ".mmmm...222.|.wwwwwwwwwwwwwwwww.",
            "............|.wwwwwwwwwwwwwwwwww",
            "............|...................",
            ".mmmm....33.|.wwwwwwwwwwww......",
            "............|...................",
            ".mmmm.44444.|.wwwwwwwwwwwwwww...",
            "............|...................",
            "............|...................",
        ],
        // Name Above, the custom layout's first format: <nick> [time],
        // the message on the line below, for every message.
        PresetChoice.custom.id: [
            "................................",
            ".m1111m.mmmmmm..................",
            ".wwwwwwwwwwwwwwwwwwwwwwwwww.....",
            "................................",
            ".m222m.mmmmmm...................",
            ".wwwwwwwwwwwwwwwwwww............",
            ".wwwwwwwwwwww...................",
            "................................",
            ".m33333m.mmmmmm.................",
            ".wwwwwwwwwwwwwwwwwwwwwwwwwwww...",
            "................................",
            ".m1111m.mmmmmm..................",
            ".wwwwwwwwwwwwwww................",
            "................................",
            ".m4444m.mmmmmm..................",
            ".wwwwwwwwwwwwwwwwwwwwwww........",
            ".wwwwwwwww......................",
            "................................",
            ".m222m.mmmmmm...................",
            ".wwwwwwwwwwwwwwwwwww............",
        ],
        // The densities: the same messages, no gap between them, a row,
        // or two rows and a row between lines.
        PresetChoice.compact.id: [
            "................................",
            "..1111..mm......................",
            "..wwwwwwwwwwwwwwwwwwwwww........",
            "..wwwwwwwwwwwww.................",
            "..222..mm.......................",
            "..wwwwwwwwwwwwwwwwww............",
            "..33333..mm.....................",
            "..wwwwwwwwwwwwwwwwwwwwwwwww.....",
            "..wwwwwwwwwwwwwwww..............",
            "..444..mm.......................",
            "..wwwwwwwwwwwwwwwwwwww..........",
            "..1111..mm......................",
            "..wwwwwwwwwwwwwwwwwwwwwwww......",
            "..wwwwwwwww.....................",
            "..222..mm.......................",
            "..wwwwwwwwwwwwwww...............",
            "..33333..mm.....................",
            "..wwwwwwwwwwwwwwwwwwwww.........",
            "................................",
            "................................",
        ],
        PresetChoice.standard.id: [
            "................................",
            "..1111..mm......................",
            "..wwwwwwwwwwwwwwwwwwwwww........",
            "..wwwwwwwwwwwww.................",
            "................................",
            "..222..mm.......................",
            "..wwwwwwwwwwwwwwwwww............",
            "................................",
            "..33333..mm.....................",
            "..wwwwwwwwwwwwwwwwwwwwwwwww.....",
            "..wwwwwwwwwwwwwwww..............",
            "................................",
            "..444..mm.......................",
            "..wwwwwwwwwwwwwwwwwwww..........",
            "................................",
            "..1111..mm......................",
            "..wwwwwwwwwwwwwwwwwwwwwwww......",
            "..wwwwwwwww.....................",
            "................................",
            "..222..mm.......................",
        ],
        PresetChoice.comfortable.id: [
            "................................",
            "..1111..mm......................",
            "................................",
            "..wwwwwwwwwwwwwwwwwwwwww........",
            "................................",
            "..wwwwwwwwwwwww.................",
            "................................",
            "................................",
            "..222..mm.......................",
            "................................",
            "..wwwwwwwwwwwwwwwwww............",
            "................................",
            "................................",
            "..33333..mm.....................",
            "................................",
            "..wwwwwwwwwwwwwwwwwwwwwwwww.....",
            "................................",
            "..wwwwwwwwwwwwwwww..............",
            "................................",
            "................................",
        ],
    ]
}

private extension String {
    /// Runs of the same character: "..ss" → [(".", 2), ("s", 2)].
    nonisolated func chunked() -> [(Character, Int)] {
        var chunks: [(Character, Int)] = []
        for character in self {
            if let last = chunks.last, last.0 == character {
                chunks[chunks.count - 1].1 += 1
            } else {
                chunks.append((character, 1))
            }
        }
        return chunks
    }
}

// MARK: - Colors

extension PresetPixelArt.Ink {
    /// This ink in `theme`. Message text is the chat's color at 62%, as in
    /// the larger drawings, so the nick colors stand out.
    func color(in theme: ResolvedTheme) -> Color {
        switch self {
        case .background: theme[ThemeKey.chatBackground]
        case .sidebar: theme[ThemeKey.sidebarBackground]
        case .sidebarSelection: theme[ThemeKey.sidebarActiveBackground]
        case .sidebarText: theme[ThemeKey.sidebarForeground]
        case .sidebarSelectedText: theme[ThemeKey.sidebarActiveForeground]
        case .sidebarHeader: theme[ThemeKey.sidebarHeaderForeground]
        case .titleBar: theme[ThemeKey.titleBarBackground]
        case .title: theme[ThemeKey.titleBarForeground]
        case .topic: theme[ThemeKey.titleBarSecondaryForeground]
        case .divider, .columnDivider: theme[ThemeKey.paneDivider]
        case .tabBar: theme[ThemeKey.tabBarBackground]
        case .activeTab: theme[ThemeKey.tabActiveBackground]
        case .activeTabText: theme[ThemeKey.tabActiveForeground]
        case .tabText: theme[ThemeKey.tabForeground]
        case .text: theme[ThemeKey.chatForeground].opacity(0.62)
        case .time: theme[ThemeKey.chatTimestamp]
        case .nick1: Self.nick(0, in: theme)
        case .nick2: Self.nick(1, in: theme)
        case .nick3: Self.nick(2, in: theme)
        case .nick4: Self.nick(3, in: theme)
        case .accent: theme[ThemeKey.accent]
        case .input: theme[ThemeKey.inputBackground]
        case .placeholder: theme[ThemeKey.inputPlaceholder]
        // The window buttons in macOS's own colors: the one thing that
        // isn't the theme's, and what makes a window read as one.
        case .close: Color(red: 1, green: 0.373, blue: 0.341)
        case .minimize: Color(red: 0.996, green: 0.737, blue: 0.180)
        case .zoom: Color(red: 0.157, green: 0.784, blue: 0.251)
        }
    }

    /// Nick colors spread over the palette, as the larger drawings pick them.
    private static func nick(_ index: Int, in theme: ResolvedTheme) -> Color {
        let palette = theme.nickPalette
        guard !palette.isEmpty else { return theme[ThemeKey.chatForeground] }
        return palette[(index * 5 + 2) % palette.count].color
    }
}

// MARK: - View

/// A preset choice's 8-bit picture in the current theme. Pixels have hard
/// edges on whole screen pixels and the sprite fills the whole frame, so it
/// stays crisp at any size; its aspect ratio is the sprite's (8:5).
struct PresetPixelPicture: View {
    @Environment(\.theme) private var theme
    @Environment(\.displayScale) private var displayScale
    let choice: PresetChoice

    var body: some View {
        let runs = PresetPixelArt.runs(for: choice)
        let colors = Dictionary(uniqueKeysWithValues: PresetPixelArt.Ink.allCases.map { ($0, $0.color(in: theme)) })
        let scale = displayScale
        Canvas { context, size in
            // Each pixel's edges, rounded to the screen's pixels.
            func edge(_ index: Int, of count: Int, in length: CGFloat) -> CGFloat {
                (CGFloat(index) * length / CGFloat(count) * scale).rounded() / scale
            }
            let columns = PresetPixelArt.columns, rows = PresetPixelArt.rows
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(colors[.background] ?? .clear))
            for run in runs where run.ink != .background {
                let x = edge(run.column, of: columns, in: size.width)
                let y = edge(run.row, of: rows, in: size.height)
                let rect = CGRect(
                    x: x,
                    y: y,
                    width: edge(run.column + run.length, of: columns, in: size.width) - x,
                    height: edge(run.row + 1, of: rows, in: size.height) - y
                )
                context.fill(Path(rect), with: .color(colors[run.ink] ?? .clear), style: FillStyle(antialiased: false))
            }
        }
        .aspectRatio(CGFloat(PresetPixelArt.columns) / CGFloat(PresetPixelArt.rows), contentMode: .fit)
        .accessibilityHidden(true)
    }
}
