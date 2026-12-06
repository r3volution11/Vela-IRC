// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import SwiftUI
import Testing
import VelaStore
import VelaTheme
@testable import VelaUI

/// The Layout cards' pictures of an iPhone and an iPad: an iPhone upright,
/// an iPad on its side, each following that device's own settings. Drawn
/// offscreen and compared, so a setting that the picture should show
/// changes it.
@MainActor
@Suite("Layout pictures for iPhone and iPad")
struct LayoutSchematicDeviceTests {
    private static func render(_ config: LayoutSchematicConfig, device: LayoutSchematic.Device) throws -> [UInt8] {
        let size = SchematicPainter.designSize(for: .window, device: device)
        let view = LayoutSchematic(config: config, theme: .fallbackLight, device: device)
            .frame(width: size.width, height: size.height)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        return WelcomeSceneRendering.bitmap(image).bytes
    }

    private static func config(_ change: (inout LayoutSchematicConfig) -> Void) -> LayoutSchematicConfig {
        var config = LayoutSchematicConfig()
        config.showMedia = false
        change(&config)
        return config
    }

    @Test func anIPhoneStandsUprightAndAnIPadLiesLikeAMacWindow() {
        let phone = SchematicPainter.designSize(for: .window, device: .phone)
        #expect(phone.height > phone.width * 2)
        // The iPad keeps the Mac's shape, so theme cards line up the same.
        #expect(SchematicPainter.designSize(for: .window, device: .pad) == SchematicPainter.designSize(for: .window, device: .mac))
        // Rounder screens than a window's corners.
        let corners = [LayoutSchematic.Device.mac, .pad, .phone].map {
            SchematicPainter(config: .init(), theme: .fallbackLight, device: $0).cornerRadius(for: .window)
        }
        #expect(corners == corners.sorted() && Set(corners).count == 3)
    }

    @Test func thePicturesFollowTheIPhoneAndIPadSettings() throws {
        let url = FileManager.default.temporaryDirectory
            .appending(path: "VelaUITests-\(UUID().uuidString)", directoryHint: .isDirectory)
            .appending(path: "settings.json")
        let settings = SettingsStore(fileURL: url, watchForChanges: false)
        settings[.sidebarCompactStyle] = .rail
        settings[.sidebarWideStyle] = .railAndChannels
        settings[.navigationPanes] = .floating
        settings[.navigationPanelButtons] = false
        let config = LayoutSchematicConfig(settings: settings)
        #expect(config.sidebarCompactStyle == .rail)
        #expect(config.sidebarWideStyle == .railAndChannels)
        #expect(config.panes == .floating)
        #expect(!config.panelButtons)
    }

    @Test func eachIPhoneLayoutLooksDifferent() throws {
        let pictures = try [
            Self.config { $0.navigation = .sidebar; $0.sidebarCompactStyle = .drawer },
            Self.config { $0.navigation = .sidebar; $0.sidebarCompactStyle = .rail },
            Self.config { $0.navigation = .tabs; $0.tabPlacement = .top },
            Self.config { $0.navigation = .tabs; $0.tabPlacement = .bottom },
            Self.config { $0.navigation = .tabs; $0.tabPlacement = .titleBar },
            Self.config { $0.navigation = .focus },
            Self.config { $0.navigation = .focus; $0.panelButtons = false },
        ].map { try Self.render($0, device: .phone) }
        #expect(Set(pictures).count == pictures.count)
    }

    @Test func eachIPadLayoutLooksDifferent() throws {
        let pictures = try [
            Self.config { $0.navigation = .sidebar },
            Self.config { $0.navigation = .sidebar; $0.sidebarCollapsed = true },
            Self.config { $0.navigation = .sidebar; $0.sidebarWideStyle = .railAndChannels },
            Self.config { $0.navigation = .sidebar; $0.panes = .floating },
            Self.config { $0.navigation = .sidebar; $0.memberList = false },
            Self.config { $0.navigation = .tabs },
            Self.config { $0.navigation = .focus },
        ].map { try Self.render($0, device: .pad) }
        #expect(Set(pictures).count == pictures.count)
        // The iPad's own settings leave the Mac's window alone.
        let mac = try Self.render(Self.config { $0.navigation = .sidebar }, device: .mac)
        let macFloating = try Self.render(Self.config { $0.navigation = .sidebar; $0.panes = .floating; $0.sidebarWideStyle = .railAndChannels }, device: .mac)
        #expect(mac == macFloating)
        #expect(mac != pictures[0])
    }
}
