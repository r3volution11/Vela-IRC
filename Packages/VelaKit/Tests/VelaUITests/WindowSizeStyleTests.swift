// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaStore
@testable import VelaUI

/// A tile's chat style at its size (`ChatStyle.applyingWindowSize`): Columns
/// becomes Modern where it doesn't fit, Comfortable becomes Standard in a
/// Short window, the person's own choice for a size wins, and a tile with
/// no size (the window sizes off) keeps the style as it was. And the
/// palette's timestamp commands go by the style a tile shows.
@MainActor
@Suite("Window sizes: the style in each tile")
struct WindowSizeStyleTests {
    private func tile(_ width: WidthClass, short: Bool = false, columnsFit: Bool = true) -> TileSize {
        TileSize(size: WindowSize(width: width, isShort: short), columnsFit: columnsFit)
    }

    /// The style as `ChatStyle(settings:)` makes it with the window sizes
    /// on: the test process runs without `--window-sizes on`, so the
    /// choices are put in as on.
    private func style(_ layout: ChatLayout, density: PresetChoice? = .standard, scale: Double = 1, bySize: BySizeChoices = BySizeChoices()) -> ChatStyle {
        var style = ChatStyle()
        style.layout = layout
        if let density {
            style.lineSpacing = (density.values["chat.lineSpacing"]?.doubleValue ?? 0) * scale
            style.messageSpacing = (density.values["chat.messageSpacing"]?.doubleValue ?? 0) * scale
        }
        style.densityChoice = density?.id
        style.spacingScale = scale
        style.bySize = bySize
        return style
    }

    @Test func withoutASizeNothingChanges() {
        let columns = style(.columns, density: .comfortable)
        #expect(columns.applyingWindowSize(nil) == columns)
    }

    @Test func columnsBecomesModernWhereItDoesntFit() {
        let columns = style(.columns)
        let narrow = columns.applyingWindowSize(tile(.narrow))
        #expect(narrow.layout == .grouped)
        #expect(narrow.ownShape == columns.shape)
        // Medium: only when its text has too little room.
        #expect(columns.applyingWindowSize(tile(.medium, columnsFit: false)).layout == .grouped)
        #expect(columns.applyingWindowSize(tile(.medium)) == columns)
        #expect(columns.applyingWindowSize(tile(.wide)) == columns)
    }

    @Test func otherStylesStayAtEverySize() {
        for layout in [ChatLayout.classic, .grouped, .custom] {
            let own = style(layout)
            for width in [WidthClass.narrow, .medium, .wide] {
                #expect(own.applyingWindowSize(tile(width, columnsFit: false)) == own, "\(layout) at \(width)")
            }
        }
    }

    @Test func comfortableBecomesStandardInAShortWindow() {
        let comfortable = style(.grouped, density: .comfortable)
        let short = comfortable.applyingWindowSize(tile(.wide, short: true))
        #expect(short.lineSpacing == 3)
        #expect(short.messageSpacing == 10)
        #expect(short.ownShape == comfortable.shape)
        // Not when it isn't Short.
        #expect(comfortable.applyingWindowSize(tile(.wide)) == comfortable)
    }

    @Test func aShortWindowsSpacingGrowsWithTheText() {
        // iPhone and iPad draw the spacing by the text's scale.
        let comfortable = style(.grouped, density: .comfortable, scale: 16.0 / 13.0)
        let short = comfortable.applyingWindowSize(tile(.narrow, short: true))
        #expect(abs(short.lineSpacing - 3 * 16.0 / 13.0) < 0.0001)
        #expect(abs(short.messageSpacing - 10 * 16.0 / 13.0) < 0.0001)
    }

    @Test func otherDensitiesAndSpacingByHandStay() {
        for density in [PresetChoice.compact, .standard] {
            let own = style(.grouped, density: density)
            #expect(own.applyingWindowSize(tile(.narrow, short: true)) == own, "\(density.id)")
        }
        var byHand = style(.grouped, density: nil)
        byHand.lineSpacing = 6
        byHand.messageSpacing = 18
        #expect(byHand.applyingWindowSize(tile(.narrow, short: true)) == byHand)
    }

    @Test func aChoiceForTheSizeWins() {
        var choices = BySizeChoices()
        choices.messageStyle.narrow = .columns
        choices.messageStyle.wide = .classic
        choices.shortDensity = .compact
        let columns = style(.columns, density: .comfortable, bySize: choices)
        // Columns kept in a Narrow tile, as chosen.
        #expect(columns.applyingWindowSize(tile(.narrow, columnsFit: false)).layout == .columns)
        // Classic chosen for Wide: the layout only, the font stays.
        let wide = columns.applyingWindowSize(tile(.wide))
        #expect(wide.layout == .classic)
        #expect(wide.monospace == columns.monospace)
        // Compact chosen for Short, by hand spacing or not.
        let short = columns.applyingWindowSize(tile(.wide, short: true))
        #expect(short.lineSpacing == 2)
        #expect(short.messageSpacing == 4)
        var byHand = style(.grouped, density: nil, bySize: choices)
        byHand.lineSpacing = 7
        #expect(byHand.applyingWindowSize(tile(.medium, short: true)).lineSpacing == 2)
    }

    @Test func shortsChoiceComesBeforeTheWidths() {
        var choices = BySizeChoices()
        choices.messageStyle.narrow = .classic
        choices.messageStyle.short = .columns
        let own = style(.grouped, bySize: choices)
        #expect(own.applyingWindowSize(tile(.narrow)).layout == .classic)
        #expect(own.applyingWindowSize(tile(.narrow, short: true)).layout == .columns)
    }

    @Test func theTimestampCommandsGoByTheStyleShown() throws {
        let app = AppModel.demo()
        app.settings[.chatLayout] = .columns
        app.settings[.chatShowTimestamps] = true
        app.settings[.chatTimestampPositionColumns] = .left
        app.settings[.chatTimestampPositionGrouped] = .top
        // Columns shown: its position.
        var commands = VelaCommandCatalog.timestampPositionCommands(app.settings)
        #expect(commands.first { $0.isChecked == true }?.id == "chat.timestampPosition.left")
        // Modern shown in a Narrow tile: Modern's, and setting one sets it.
        commands = VelaCommandCatalog.timestampPositionCommands(app.settings, shownLayout: .grouped)
        #expect(commands.first { $0.isChecked == true }?.id == "chat.timestampPosition.top")
        try #require(commands.first { $0.id == "chat.timestampPosition.bottom" }).perform()
        #expect(app.settings[.chatTimestampPositionGrouped] == .bottom)
        #expect(app.settings[.chatTimestampPositionColumns] == .left)
    }

    /// "Layout: Fit Layouts to the Window" in Search or Commands, ticked
    /// while it's on; choosing it turns it off, and on again. With it off,
    /// When There's No Room for Both Lists ticks its default, as the
    /// window does then; on, it ticks nothing until someone chooses.
    @Test func theSwitchIsACommand() throws {
        let app = AppModel.demo()
        let uiState = UIState()
        func command() throws -> VelaCommand {
            try #require(VelaCommandCatalog.settingCommands(settings: app.settings, uiState: uiState).first { $0.id == "setting.navigation.fitToWindowSize" })
        }
        func noRoom() -> VelaCommand? {
            VelaCommandCatalog.settingCommands(settings: app.settings, uiState: uiState).first { $0.id == "setting.navigation.whenNoRoom" }
        }
        let on = try command()
        #expect(on.title == "Fit Layouts to the Window")
        #expect(on.categoryTitle == "Layout")
        #expect(on.isChecked == true)
        #expect(on.summary == "Fits the message style and the sidebar to each window's size")
        #expect(noRoom().map { $0.detail == nil } ?? true, "Vela decides: nothing ticked")
        on.perform()
        #expect(!app.settings[.navigationFitToWindowSize])
        #expect(try command().isChecked == false)
        if let noRoom = noRoom() { #expect(noRoom.detail != nil, "its default, ticked") }
        try command().perform()
        #expect(app.settings[.navigationFitToWindowSize])
    }

    @Test func offNoTileShowsAnotherLayout() {
        let app = AppModel.demo()
        app.settings[.chatLayout] = .columns
        let sizes = WindowSizes(isActive: false)
        sizes.measure(tiles: [app.activeTileID: CGSize(width: 300, height: 600)], em: 13, columnsInset: 160)
        #expect(sizes.shownLayout(in: app.activeTileID, settings: app.settings) == nil)
        #expect(sizes.benchmarkConfig(app: app).isEmpty)
    }

    @Test func onTheKeyTileShowsItsSizesLayout() {
        let app = AppModel.demo()
        app.settings[.chatLayout] = .columns
        let sizes = WindowSizes(isActive: true)
        sizes.measure(window: CGSize(width: 400, height: 700), em: 13)
        sizes.measure(tiles: [app.activeTileID: CGSize(width: 400, height: 640)], em: 13, columnsInset: 160)
        #expect(sizes.shownLayout(in: app.activeTileID, settings: app.settings) == .grouped)
        let config = sizes.benchmarkConfig(app: app)
        #expect(config["windowSize"] as? String == "narrow")
        #expect(config["tileSize"] as? String == "narrow")
        #expect(config["shownLayout"] as? String == "grouped")
    }
}
