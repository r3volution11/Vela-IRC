// swift-tools-version: 6.2
// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import PackageDescription

let mainActorByDefault: [SwiftSetting] = [
    .defaultIsolation(MainActor.self),
]

let package = Package(
    name: "VelaKit",
    defaultLocalization: "en",
    platforms: [.macOS(.v26), .iOS(.v26)],
    products: [
        .library(name: "VelaUI", targets: ["VelaUI"]),
        .library(name: "VelaCore", targets: ["VelaCore"]),
        .library(name: "VelaIRC", targets: ["VelaIRC"]),
        .library(name: "VelaTheme", targets: ["VelaTheme"]),
        .library(name: "VelaMedia", targets: ["VelaMedia"]),
        .library(name: "VelaStore", targets: ["VelaStore"]),
        .library(name: "VelaIntelligence", targets: ["VelaIntelligence"]),
        .library(name: "VelaIntents", targets: ["VelaIntents"]),
        .executable(name: "vela-theme-tool", targets: ["VelaThemeTool"]),
        .executable(name: "vela-media-tool", targets: ["VelaMediaTool"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.0.0"),
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", from: "0.9.19"),
        .package(url: "https://github.com/r3volution11/Savage.git", from: "0.1.0"),
    ],
    targets: [
        // Shared, dependency-free helpers (JSONC, file watching).
        .target(name: "VelaFoundation"),

        // IRC protocol, connection, IRCv3 negotiation. No UI, no persistence.
        .target(name: "VelaIRC"),

        // Persistence: SQLite scrollback, settings.json, network configs, Keychain.
        .target(
            name: "VelaStore",
            dependencies: [
                "VelaFoundation",
                .product(name: "GRDB", package: "GRDB.swift"),
            ]
        ),

        // Theme engine: token registry, loading, VS Code import, live reload.
        .target(
            name: "VelaTheme",
            dependencies: [
                "VelaFoundation",
                .product(name: "ZIPFoundation", package: "ZIPFoundation"),
            ],
            resources: [.copy("BuiltInThemes")]
        ),

        // Inline media: link detection, classification, previews, images.
        .target(
            name: "VelaMedia",
            resources: [.copy("Resources/adult-domains.txt")]
        ),

        // App-level models that tie IRC, storage and media together.
        .target(
            name: "VelaCore",
            dependencies: ["VelaIRC", "VelaStore", "VelaMedia", "VelaFoundation"],
            swiftSettings: mainActorByDefault
        ),

        // Apple Intelligence on the device: Catch Me Up summaries and Recaps
        // (Foundation Models), message translation (Translation,
        // NaturalLanguage). VelaMedia finds and sorts a Recap's links.
        .target(
            name: "VelaIntelligence",
            dependencies: ["VelaCore", "VelaIRC", "VelaStore", "VelaFoundation", "VelaMedia"],
            swiftSettings: mainActorByDefault
        ),

        // Siri, Shortcuts and Spotlight: App Intents and entities.
        .target(
            name: "VelaIntents",
            dependencies: ["VelaCore", "VelaIntelligence", "VelaStore"],
            swiftSettings: mainActorByDefault
        ),

        // SwiftUI views and scenes. Resources/AppIcons holds the Dock icons
        // (design/app-icon/build.sh writes them). Resources/KLIPY holds
        // KLIPY's logos for the GIF picker and KLIPY's GIFs, KLIPY's own SVGs
        // unchanged, with PNGs of them for iPhone and iPad
        // (scripts/render-klipy-logos.swift; KLIPY's trademarks, see
        // THIRD_PARTY_NOTICES.md).
        // Resources/CHANGELOG.md is a symbolic link to the repository's
        // CHANGELOG.md, for What's New; SwiftPM and Xcode both copy the file
        // it points to. So do the headline clips at the top of What's New
        // (`WhatsNewHeadlines`): links to the website's own videos and
        // posters, one `.copy` each, landing at the bundle's top level.
        // The welcome scene draws through Savage (on screen
        // and as SVG). Settings → Integrations reads the bundled Alfred
        // workflow's version with ZIPFoundation (already in the app for
        // VelaTheme's .vsix import).
        .target(
            name: "VelaUI",
            dependencies: [
                "VelaCore", "VelaTheme", "VelaMedia", "VelaIRC", "VelaStore", "VelaIntelligence", "VelaIntents", "VelaFoundation",
                .product(name: "Savage", package: "Savage"),
                .product(name: "ZIPFoundation", package: "ZIPFoundation"),
            ],
            resources: [
                .copy("Resources/AppIcons"), .copy("Resources/KLIPY"), .copy("Resources/CHANGELOG.md"),
                // What's New in 2.0's headlines.
                .copy("Resources/WhatsNew/iphone-navigation.mp4"), .copy("Resources/WhatsNew/iphone-navigation.webp"),
                .copy("Resources/WhatsNew/mac-discover.mp4"), .copy("Resources/WhatsNew/mac-discover.webp"),
                .copy("Resources/WhatsNew/mac-themes.mp4"), .copy("Resources/WhatsNew/mac-themes.webp"),
                .copy("Resources/WhatsNew/mac-command-palette.mp4"), .copy("Resources/WhatsNew/mac-command-palette.webp"),
                // What's New in 2.5's.
                .copy("Resources/WhatsNew/mac-tiles.mp4"), .copy("Resources/WhatsNew/mac-tiles.webp"),
                .copy("Resources/WhatsNew/ipad-tiles.mp4"), .copy("Resources/WhatsNew/ipad-tiles.webp"),
                .copy("Resources/WhatsNew/mac-find-in-conversation.mp4"), .copy("Resources/WhatsNew/mac-find-in-conversation.webp"),
                .copy("Resources/WhatsNew/mac-search-or-commands.mp4"), .copy("Resources/WhatsNew/mac-search-or-commands.webp"),
            ],
            swiftSettings: mainActorByDefault
        ),

        // Generates schemas/vela-theme.schema.json and the docs token table.
        .executableTarget(name: "VelaThemeTool", dependencies: ["VelaTheme"]),

        // Generates the website's supported media sites page from MediaSites.swift.
        .executableTarget(name: "VelaMediaTool", dependencies: ["VelaMedia"]),

        // Test runs make no sound: as a test bundle loads, it silences
        // Vela's beeps (`Beep`) and AppKit's alert sound. Linked into the
        // test targets that open windows and send keys.
        .target(name: "VelaTestSupport", path: "Tests/VelaTestSupport"),

        // Swift helpers the test targets share: `RunningDeadline`, a wait's
        // timeout counted in time the test could run (the main actor is
        // shared by a whole target's tests), and `LoginKeychain`, whether
        // tests can save to the real login keychain (not over SSH).
        .target(name: "VelaTestKit", dependencies: ["VelaStore"], path: "Tests/VelaTestKit"),

        .testTarget(name: "VelaFoundationTests", dependencies: ["VelaFoundation", "VelaTestKit"]),
        .testTarget(name: "VelaIRCTests", dependencies: ["VelaIRC"]),
        .testTarget(name: "VelaStoreTests", dependencies: ["VelaStore", "VelaTestKit"]),
        .testTarget(
            name: "VelaThemeTests",
            dependencies: ["VelaTheme"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "VelaMediaTests",
            dependencies: ["VelaMedia"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(name: "VelaCoreTests", dependencies: ["VelaCore", "VelaIRC", "VelaTestKit"]),
        .testTarget(
            name: "VelaIntelligenceTests",
            dependencies: ["VelaIntelligence", "VelaCore", "VelaStore", "VelaIRC", "VelaTestKit"],
            swiftSettings: mainActorByDefault
        ),
        .testTarget(
            name: "VelaIntentsTests",
            dependencies: ["VelaIntents", "VelaCore", "VelaStore"],
            swiftSettings: mainActorByDefault
        ),
        .testTarget(
            name: "VelaUITests",
            dependencies: ["VelaUI", "VelaCore", "VelaStore", "VelaTheme", "VelaIRC", "VelaTestSupport", "VelaTestKit"],
            swiftSettings: mainActorByDefault
        ),
    ]
)
