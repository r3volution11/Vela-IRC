// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing
import VelaFoundation
@testable import VelaStore

/// Two devices syncing through a shared folder that stands in for iCloud
/// Drive: each keeps its own files, and what one changes reaches the other
/// without undoing what the other changed.
@Suite("Cloud sync")
struct CloudSyncTests {
    /// One device's files.
    struct Device {
        let root: URL
        let sync: CloudSync

        init(_ name: String, in folder: URL, cloud: URL) {
            root = folder.appending(path: name, directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            sync = CloudSync(
                paths: CloudSyncPaths(
                    settings: root.appending(path: "settings.json"),
                    networks: root.appending(path: "networks.json"),
                    themes: root.appending(path: "Themes", directoryHint: .isDirectory),
                    state: root.appending(path: "Sync", directoryHint: .isDirectory)
                ),
                cloud: cloud
            )
        }

        var settingsText: String {
            (try? String(contentsOf: sync.paths.settings, encoding: .utf8)) ?? ""
        }

        func writeSettings(_ text: String, at date: Date = Date()) throws {
            try text.write(to: sync.paths.settings, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: sync.paths.settings.path(percentEncoded: false))
        }

        var settings: [String: JSONValue] {
            guard case .object(let object)? = try? JSONC.value(from: Data(settingsText.utf8)) else { return [:] }
            return object
        }

        func writeNetworks(_ networks: [[String: JSONValue]]) throws {
            let object: JSONValue = .object(["version": 1, "networks": .array(networks.map { .object($0) })])
            try object.prettyPrinted().write(to: sync.paths.networks)
        }

        var networkNames: [String] {
            guard let data = try? Data(contentsOf: sync.paths.networks),
                  case .object(let object)? = try? JSONC.value(from: data),
                  case .array(let list)? = object["networks"] else { return [] }
            return list.compactMap { if case .object(let o) = $0, case .string(let n)? = o["name"] { n } else { nil } }
        }

        func writeTheme(_ name: String, _ text: String, at date: Date = Date()) throws {
            try FileManager.default.createDirectory(at: sync.paths.themes, withIntermediateDirectories: true)
            let url = sync.paths.themes.appending(path: name)
            try text.write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path(percentEncoded: false))
        }

        func theme(_ name: String) -> String? {
            try? String(contentsOf: sync.paths.themes.appending(path: name), encoding: .utf8)
        }
    }

    private func devices() -> (Device, Device, URL) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "CloudSyncTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        let cloud = folder.appending(path: "iCloud", directoryHint: .isDirectory)
        return (Device("mac", in: folder, cloud: cloud), Device("iphone", in: folder, cloud: cloud), folder)
    }

    // MARK: Settings

    @Test func settingsReachTheOtherDeviceWithTheirCommentsKept() throws {
        let (mac, iphone, folder) = devices()
        defer { try? FileManager.default.removeItem(at: folder) }
        try mac.writeSettings("""
        {
          // Bigger text on the Mac
          "chat.fontSize": 15,
          "navigation.style": "tabs",
          "sync.enabled": true
        }
        """)
        try iphone.writeSettings("""
        {
          // My iPhone settings
          "navigation.style": "sidebar"
        }
        """)

        let first = try mac.sync.sync()
        #expect(first.uploaded)
        let second = try iphone.sync.sync()
        #expect(second.settingsChanged)

        #expect(iphone.settings["chat.fontSize"] == 15)
        #expect(iphone.settings["navigation.style"] == "sidebar", "the layout stays on each device")
        #expect(iphone.settings["sync.enabled"] == nil, "each device turns sync on for itself")
        #expect(iphone.settingsText.contains("// My iPhone settings"), "the iPhone's comments stay")
        #expect(mac.settingsText.contains("// Bigger text on the Mac"))
    }

    /// The shared copy in iCloud Drive is a file people edit too: what they
    /// change there reaches every device, and their comments in it stay.
    @Test func theSharedCopyIsEditableAndKeepsItsComments() throws {
        let (mac, iphone, folder) = devices()
        defer { try? FileManager.default.removeItem(at: folder) }
        try mac.writeSettings("{\n  \"chat.fontSize\": 13\n}\n")
        _ = try mac.sync.sync()
        let shared = mac.sync.cloud.appending(path: "settings.json")
        #expect(try String(contentsOf: shared, encoding: .utf8).hasPrefix("// Vela's settings, shared through iCloud"))

        // Edited in iCloud Drive, with a comment.
        try """
        {
          // Easier to read on every device
          "chat.fontSize": 16
        }
        """.write(to: shared, atomically: true, encoding: .utf8)
        _ = try iphone.sync.sync()
        #expect(iphone.settings["chat.fontSize"] == 16)

        // A change from a device edits the shared copy in place.
        var phone = iphone.settings
        phone["appearance.theme"] = "Nord"
        try iphone.writeSettings(String(decoding: try JSONValue.object(phone).prettyPrinted(), as: UTF8.self))
        _ = try iphone.sync.sync()
        let text = try String(contentsOf: shared, encoding: .utf8)
        #expect(text.contains("// Easier to read on every device"))
        #expect(text.contains("\"appearance.theme\": \"Nord\""))
    }

    @Test func eachDevicesChangeReachesTheOther() throws {
        let (mac, iphone, folder) = devices()
        defer { try? FileManager.default.removeItem(at: folder) }
        try mac.writeSettings("{\n  \"chat.fontSize\": 13\n}\n")
        _ = try mac.sync.sync()
        _ = try iphone.sync.sync()

        // The Mac changes the theme, the iPhone the font size.
        try mac.writeSettings("{\n  \"chat.fontSize\": 13,\n  \"appearance.theme\": \"Nord\"\n}\n")
        var phone = iphone.settings
        phone["chat.fontSize"] = 17
        try iphone.writeSettings(String(decoding: try JSONValue.object(phone).prettyPrinted(), as: UTF8.self))

        _ = try mac.sync.sync()
        _ = try iphone.sync.sync()
        _ = try mac.sync.sync()

        for device in [mac, iphone] {
            #expect(device.settings["appearance.theme"] == "Nord")
            #expect(device.settings["chat.fontSize"] == 17)
        }
    }

    @Test func anInvalidFileWaitsAndTheRestSyncs() throws {
        let (mac, _, folder) = devices()
        defer { try? FileManager.default.removeItem(at: folder) }
        try mac.writeSettings("{ \"chat.fontSize\": ")
        try mac.writeNetworks([["id": "A", "name": "Libera"]])
        let report = try mac.sync.sync()
        #expect(report.problems.count == 1)
        #expect(report.uploaded, "the networks still synced")
        #expect(mac.settingsText == "{ \"chat.fontSize\": ", "the half-typed file is left alone")
    }

    // MARK: Networks

    @Test func networksAndTheirOrderReachTheOtherDevice() throws {
        let (mac, iphone, folder) = devices()
        defer { try? FileManager.default.removeItem(at: folder) }
        try mac.writeNetworks([
            ["id": "A", "name": "Libera", "sortOrder": 0, "clientCertificateRef": "bWFj"],
            ["id": "B", "name": "OFTC", "sortOrder": 1],
        ])
        _ = try mac.sync.sync()
        let report = try iphone.sync.sync()
        #expect(report.networksChanged)
        #expect(iphone.networkNames == ["Libera", "OFTC"])
        let data = try Data(contentsOf: iphone.sync.paths.networks)
        #expect(!String(decoding: data, as: UTF8.self).contains("bWFj"), "certificates stay on the Mac")

        // Reordered on the iPhone: the Mac follows.
        try iphone.writeNetworks([
            ["id": "B", "name": "OFTC", "sortOrder": 0, "modifiedAt": 10],
            ["id": "A", "name": "Libera", "sortOrder": 1, "modifiedAt": 10],
        ])
        _ = try iphone.sync.sync()
        _ = try mac.sync.sync()
        let mac2 = try Data(contentsOf: mac.sync.paths.networks)
        guard case .object(let file)? = try? JSONC.value(from: mac2), case .array(let list)? = file["networks"] else {
            Issue.record("no networks")
            return
        }
        let orders = list.compactMap { value -> (String, Double)? in
            guard case .object(let o) = value, case .string(let name)? = o["name"], case .number(let order)? = o["sortOrder"] else { return nil }
            return (name, order)
        }
        #expect(orders.first { $0.0 == "OFTC" }?.1 == 0)
        #expect(orders.first { $0.0 == "Libera" }?.1 == 1)
    }

    // MARK: Themes

    @Test func themesSyncAndAConflictKeepsBothVersions() throws {
        let (mac, iphone, folder) = devices()
        defer { try? FileManager.default.removeItem(at: folder) }
        try mac.writeTheme("Mine.json", "{\"name\": \"Mine\"}")
        _ = try mac.sync.sync()
        _ = try iphone.sync.sync()
        #expect(iphone.theme("Mine.json") == "{\"name\": \"Mine\"}")

        // Both edit it; the iPhone's edit is newer.
        try mac.writeTheme("Mine.json", "{\"name\": \"Mine\", \"v\": \"mac\"}", at: Date(timeIntervalSinceNow: -60))
        try iphone.writeTheme("Mine.json", "{\"name\": \"Mine\", \"v\": \"phone\"}", at: Date())
        _ = try iphone.sync.sync()
        _ = try mac.sync.sync()
        _ = try iphone.sync.sync()

        for device in [mac, iphone] {
            #expect(device.theme("Mine.json")?.contains("phone") == true, "the newer edit wins")
            #expect(device.theme("Mine copy.json")?.contains("mac") == true, "the other is kept as a copy")
        }

        // Removed on the Mac: gone from the iPhone too.
        try FileManager.default.removeItem(at: mac.sync.paths.themes.appending(path: "Mine copy.json"))
        _ = try mac.sync.sync()
        _ = try iphone.sync.sync()
        #expect(iphone.theme("Mine copy.json") == nil)
    }

    @Test func partsTurnedOffStayOut() throws {
        let (mac, iphone, folder) = devices()
        defer { try? FileManager.default.removeItem(at: folder) }
        try mac.writeNetworks([["id": "A", "name": "Libera"]])
        try mac.writeTheme("Mine.json", "{}")
        _ = try mac.sync.sync(CloudSync.Parts(networks: false, themes: false))
        _ = try iphone.sync.sync()
        #expect(iphone.networkNames.isEmpty)
        #expect(iphone.theme("Mine.json") == nil)
    }

    @Test func copyNamesDontCollide() {
        #expect(CloudSync.copyName(for: "Nord.json", existing: []) == "Nord copy.json")
        #expect(CloudSync.copyName(for: "Nord.json", existing: ["Nord copy.json"]) == "Nord copy 2.json")
    }
}
