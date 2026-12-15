// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
@testable import VelaCore
import VelaStore

/// The tiles Vela had when it quit, opened again as it starts on the same
/// device (`LaunchRecord.tiles`): what's gone is left out, and a record
/// that can't be used is forgotten.
@MainActor
@Suite("Tiles: restored at launch")
struct TileRestoreTests {
    private let config = NetworkConfig(name: "Libera.Chat", host: "irc.example.invalid", nick: "doug", autoConnect: false)

    private func id(_ name: String) -> BufferID {
        BufferID(networkID: config.id, foldedName: name)
    }

    /// The JSON for tiles showing `names` side by side ("-" for an empty
    /// one), the last active, shown or parked.
    private func record(_ names: [String], shown: Bool = true) -> String {
        let tiles = names.map { Tile(bufferID: $0 == "-" ? nil : id($0)) }
        var layout = TileLayout(solo: tiles[0])
        for tile in tiles.dropFirst() {
            layout.split(layout.tiles.last!.id, edge: .trailing, adding: tile, limit: 10)
        }
        return TileRecord(group: TileGroup(layout: layout, isShown: shown)).encoded()!
    }

    /// A real (not demo) app, started, on an in-memory store with #a, #b
    /// and #c saved from before on a network that never connects, with
    /// `tiles` saved on this device and tiling up to `limit`.
    private func launch(tiles: String?, limit: Int = 6, restores: Bool = true) async throws -> (AppModel, LaunchRecord, URL) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaTileRestore-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let database = try VelaDatabase.inMemory()
        for (order, name) in ["#a", "#b", "#c"].enumerated() {
            try await database.upsertBuffer(BufferRecord(networkID: config.id, name: name, foldedName: name, kind: "channel", lastReadAt: nil, sortOrder: order))
        }
        let networks = NetworkConfigStore(fileURL: folder.appending(path: "networks.json"))
        networks.upsert(config)
        let settings = SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false)
        settings.saveDelay = .seconds(60)
        if !restores { settings[.navigationRestoreTiles] = false }
        let launchRecord = LaunchRecord.inMemory(tiles.map { ["Vela.tiles": $0] } ?? [:])
        let app = AppModel(
            settings: settings, networkStore: networks, database: database, keychain: .inMemory(),
            notifier: SilentNotifier(), launchRecord: launchRecord
        )
        app.tileLimit = limit
        app.stopDockUpdates()
        app.start()
        await app.ready()
        return (app, launchRecord, folder)
    }

    private func names(_ app: AppModel) -> [String] {
        (app.tileGroup?.layout.tiles ?? []).map { $0.bufferID?.foldedName ?? "-" }
    }

    @Test func theTilesComeBackAsTheyWere() async throws {
        let (app, _, folder) = try await launch(tiles: record(["#a", "#c"]))
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(names(app) == ["#a", "#c"])
        #expect(app.areTilesShown)
        #expect(app.selectedBufferID == id("#c"), "the active tile's conversation")
        #expect(app.shownBufferIDs == [id("#a"), id("#c")])
        #expect(app.tiledBufferIDs == [id("#a"), id("#c")])
    }

    @Test func parkedTilesStayParked() async throws {
        let (app, _, folder) = try await launch(tiles: record(["#b", "#c", "-"], shown: false))
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(names(app) == ["#b", "#c", "-"])
        // Unless what Vela reopens is in one of them: then they show.
        if let selected = app.selectedBufferID, app.isTiled(selected) {
            #expect(app.areTilesShown)
        } else {
            #expect(!app.areTilesShown)
            #expect(app.tiledBufferIDs == [id("#b"), id("#c")])
            #expect(!app.isShown(id("#b")))
        }
    }

    @Test func goneConversationsAreLeftOut() async throws {
        let (app, record, folder) = try await launch(tiles: self.record(["#a", "#gone", "#c"]))
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(names(app) == ["#a", "#c"])
        // What's saved is what was restored.
        #expect(record.tiles.flatMap(TileRecord.decode)?.group == app.tileGroup)
    }

    @Test func fewerThanTwoLeftForgetsThem() async throws {
        let (app, record, folder) = try await launch(tiles: self.record(["#gone", "#c"]))
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(app.tileGroup == nil)
        #expect(record.tiles == nil)
    }

    @Test func aRecordThatCantBeReadIsForgotten() async throws {
        for bad in ["", "{", "not tiles", record(["#a", "#b"]).replacingOccurrences(of: #""version":1"#, with: #""version":99"#)] {
            let (app, record, folder) = try await launch(tiles: bad)
            defer { try? FileManager.default.removeItem(at: folder) }
            #expect(app.tileGroup == nil)
            #expect(record.tiles == nil)
            #expect(app.selectedBufferID != nil, "the selection is restored as ever")
        }
    }

    @Test func moreThanTheDeviceHoldsKeepsTheMostRecent() async throws {
        let (app, _, folder) = try await launch(tiles: record(["#a", "#b", "#c"]), limit: 2)
        defer { try? FileManager.default.removeItem(at: folder) }
        // #c was active, #b before it.
        #expect(names(app) == ["#b", "#c"])
    }

    @Test func withTilingOffNothingIsRestoredOrForgotten() async throws {
        let saved = record(["#a", "#c"])
        let (app, record, folder) = try await launch(tiles: saved, limit: 1)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(app.tileGroup == nil)
        #expect(app.shownBufferIDs.count == 1)
        #expect(record.tiles == saved, "left for a build with tiling on")
    }

    @Test func nothingSavedChangesNothing() async throws {
        let (app, record, folder) = try await launch(tiles: nil)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(app.tileGroup == nil)
        #expect(record.tiles == nil)
        #expect(app.selectedBufferID.map { app.shownBufferIDs == [$0] } == true)
    }

    /// `navigation.restoreTiles` off: Vela starts without them.
    @Test func withRestoringOffTheyStayClosed() async throws {
        let (app, _, folder) = try await launch(tiles: record(["#a", "#c"]), restores: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(app.tileGroup == nil)
        #expect(app.tileCount == 0)
    }
}
