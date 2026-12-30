// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import Testing
import VelaFoundation
@testable import VelaStore

/// What reads a setting is told when that setting changes, not when any
/// does (#217): a keystroke in the format editor ran every view that read
/// any setting. ``SettingsStore/values`` is still observed whole.
@MainActor
@Suite struct SettingsObservationTests {
    /// Whether something read in a tracking closure changed, and what the
    /// store held for the key read when it was told.
    private nonisolated final class Told: @unchecked Sendable {
        var isTold = false
        var valueWhenTold: JSONValue??
    }

    /// Whether `change` tells what `read` reads.
    private func told(after change: () -> Void, reading read: () -> Void) -> Bool {
        let told = Told()
        withObservationTracking(read) { told.isTold = true }
        change()
        return told.isTold
    }

    private func store(_ json: String? = nil, in directory: TemporaryDirectory) throws -> SettingsStore {
        let url = directory.file("settings.json")
        if let json { try writeString(json, to: url) }
        return SettingsStore(fileURL: url, watchForChanges: false)
    }

    @Test func aReaderIsToldOfItsSettingAlone() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let store = try store(in: directory)
        let sidebar = { _ = store[.sidebarFontSize] }
        #expect(!told(after: { store[.chatMessageTemplate] = "<{nick:12}> {text}" }, reading: sidebar))
        #expect(!told(after: { store[.chatFontSize] = 15 }, reading: sidebar))
        #expect(!told(after: { store.setValue(.string("x"), forKey: "future.setting") }, reading: sidebar))
        #expect(told(after: { store[.sidebarFontSize] = 14 }, reading: sidebar))
        #expect(told(after: { store.reset(.sidebarFontSize) }, reading: sidebar))
        // The same value again changes nothing, so tells nothing.
        #expect(!told(after: { store[.chatFontSize] = 15 }, reading: { _ = store[.chatFontSize] }))
    }

    @Test func everyWayOfReadingASettingWatchesIt() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let store = try store(in: directory)
        let isSet = { _ = store.isSet(.chatFontSize) }
        let raw = { _ = store.value(forKey: "chat.fontSize") }
        let unknown = { _ = store.value(forKey: "future.setting") }
        #expect(!told(after: { store[.sidebarFontSize] = 14 }, reading: isSet))
        #expect(!told(after: { store[.sidebarFontSize] = 15 }, reading: raw))
        #expect(told(after: { store[.chatFontSize] = 15 }, reading: isSet))
        #expect(told(after: { store[.chatFontSize] = 16 }, reading: raw))
        #expect(told(after: { store.setValue(.bool(true), forKey: "future.setting") }, reading: unknown))
    }

    /// Several settings at once (presets) tell each one that changed, and
    /// none that kept its value.
    @Test func severalAtOnceTellTheOnesThatChanged() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let store = try store(#"{"chat.fontSize": 15, "chat.layout": "classic"}"#, in: directory)
        let changes: [String: JSONValue?] = ["chat.fontSize": nil, "chat.monospace": true, "chat.layout": "classic"]
        #expect(told(after: { store.setValues(changes) }, reading: { _ = store[.chatFontSize] }))
        store.setValues(["chat.fontSize": 15])
        #expect(told(after: { store.setValues(["chat.fontSize": nil, "chat.monospace": false]) }, reading: { _ = store[.chatMonospace] }))
        #expect(!told(after: { store.setValues(["chat.fontSize": 17, "chat.layout": "classic"]) }, reading: { _ = store[.chatLayout] }))
    }

    /// settings.json edited elsewhere (another editor, iCloud sync) tells
    /// the settings it changed: set, changed or removed.
    @Test func anOutsideEditTellsTheSettingsItChanged() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let url = directory.file("settings.json")
        let store = try store(#"{"chat.fontSize": 15, "chat.layout": "classic", "sidebar.fontSize": 12}"#, in: directory)
        let layout = { _ = store[.chatLayout] }
        let font = { _ = store[.chatFontSize] }
        let sidebar = { _ = store[.sidebarFontSize] }
        let monospace = { _ = store[.chatMonospace] }
        #expect(told(after: {
            try? writeString(#"{"chat.fontSize": 16, "chat.layout": "classic", "sidebar.fontSize": 12}"#, to: url)
            store.reload()
        }, reading: font))
        #expect(!told(after: {
            try? writeString(#"{"chat.fontSize": 17, "chat.layout": "classic", "sidebar.fontSize": 12}"#, to: url)
            store.reload()
        }, reading: layout))
        #expect(told(after: {
            try? writeString(#"{"chat.fontSize": 17, "chat.layout": "classic"}"#, to: url)
            store.reload()
        }, reading: sidebar))
        #expect(told(after: {
            try? writeString(#"{"chat.fontSize": 17, "chat.layout": "classic", "chat.monospace": true}"#, to: url)
            store.reload()
        }, reading: monospace))
        #expect(store[.chatMonospace])
        #expect(store[.sidebarFontSize] == 12)
    }

    /// What's told is told before the change lands, as Observation tells
    /// of any change (and as `values` did of every setting's): a text
    /// field writing its binding otherwise puts the value in its editor
    /// again, and the typing's Undo has nothing to take back
    /// (`CustomLayoutHostedTests.aNickWidthStepUndoesWithTheTyping`).
    @Test func whatsToldIsToldBeforeTheChangeLands() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let store = try store(#"{"chat.fontSize": 15}"#, in: directory)
        let told = Told()
        withObservationTracking { _ = store[.chatFontSize] } onChange: {
            told.isTold = true
            told.valueWhenTold = MainActor.assumeIsolated { store.value(forKey: "chat.fontSize") }
        }
        store[.chatFontSize] = 18
        #expect(told.isTold)
        #expect(told.valueWhenTold == .some(.number(15)))
        #expect(store[.chatFontSize] == 18)
    }

    /// Reading ``SettingsStore/values`` still watches every setting.
    @Test func theWholeDictionaryWatchesEverySetting() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let store = try store(in: directory)
        let all = { _ = store.values }
        #expect(told(after: { store[.chatMessageTemplate] = "<{nick}> {text}" }, reading: all))
        #expect(told(after: { store.setValues(["chat.fontSize": 15]) }, reading: all))
        #expect(told(after: { store.reset(.chatFontSize) }, reading: all))
    }

    /// A save that goes well tells nothing that reads the last error: it
    /// was already nil.
    @Test func aSaveTellsTheLastErrorsReadersNothing() throws {
        let directory = try TemporaryDirectory()
        defer { directory.cleanup() }
        let store = try store(in: directory)
        #expect(!told(after: {
            store[.chatFontSize] = 15
            store.flush()
        }, reading: { _ = store.lastError }))
        #expect(store.lastError == nil)
    }
}
