// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppIntents
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import Observation
import VelaFoundation
import VelaIntents
import ZIPFoundation

// What Settings → Integrations knows about the tools that work with Vela:
// which apps are installed, the Alfred workflow the app carries, the Raycast
// extension, and the actions their buttons and the palette's commands run.
// Everything here is sandbox-safe: Launch Services lookups, opening files
// and links with NSWorkspace, and reading the app's own bundle.

// MARK: - Installed apps

/// An installed app another tool belongs to, as Launch Services knows it.
struct InstalledApp: Equatable {
    let url: URL
    /// `CFBundleShortVersionString`, such as "5.8.1".
    let version: String?

    /// The version's first number: 5 for "5.8.1".
    var majorVersion: Int? {
        version.flatMap { Int($0.prefix { $0.isNumber }) }
    }

    /// The app with `bundleID`: the copy that's running, if one is (so a
    /// Mac with two versions uses the one you use), else the one Launch
    /// Services prefers. Nil if it isn't installed.
    static func find(_ bundleID: String) -> InstalledApp? {
        #if os(macOS)
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.bundleURL
        guard let url = running ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        return InstalledApp(url: url, version: Bundle(url: url)?.infoDictionary?["CFBundleShortVersionString"] as? String)
        #else
        // iOS apps can't see which other apps are installed.
        return nil
        #endif
    }
}

// The rest is Settings → Integrations, which is Mac-only: Alfred, Raycast,
// AppleScript and the Mac's Shortcuts and Spotlight apps.
#if os(macOS)

/// The apps Settings → Integrations shows, looked up when the pane appears
/// and when Vela becomes active again (you may have just installed one),
/// never on a timer. A lookup asks Launch Services' database and reads
/// the app's Info.plist: well under a millisecond each.
@MainActor
@Observable
final class IntegrationApps {
    private(set) var alfred: InstalledApp?
    private(set) var raycast: InstalledApp?
    private(set) var shortcuts: InstalledApp?
    private(set) var spotlight: InstalledApp?
    private(set) var scriptEditor: InstalledApp?

    @ObservationIgnored private let find: @MainActor (String) -> InstalledApp?

    init(find: @escaping @MainActor (String) -> InstalledApp? = InstalledApp.find) {
        self.find = find
    }

    func refresh() {
        update(\.alfred, AlfredWorkflow.bundleID)
        update(\.raycast, RaycastExtension.bundleID)
        update(\.shortcuts, ShortcutsIntegration.bundleID)
        update(\.spotlight, SpotlightIntegration.bundleID)
        update(\.scriptEditor, AppleScriptIntegration.scriptEditorBundleID)
    }

    /// Writes only a change, so the pane isn't redrawn for nothing.
    private func update(_ keyPath: ReferenceWritableKeyPath<IntegrationApps, InstalledApp?>, _ bundleID: String) {
        let app = find(bundleID)
        if self[keyPath: keyPath] != app { self[keyPath: keyPath] = app }
    }
}

// MARK: - Alfred

/// The Alfred workflow, from github.com/r3volution11/vela-alfred-workflow.
/// The direct download carries a built copy
/// (Vela/Integrations/Vela.alfredworkflow, refreshed with
/// scripts/update-alfred-workflow.sh), which Install Workflow opens in
/// Alfred; Alfred then shows its own import sheet. The Mac App Store
/// edition doesn't carry it, and can't install into Alfred from its
/// sandbox: Download Workflow downloads the newest release in the browser,
/// and opening the download adds it to Alfred.
enum AlfredWorkflow {
    /// Alfred 4, 5 and 6 share it.
    static let bundleID = "com.runningwithcrayons.Alfred"
    /// The workflow needs Alfred 5 or later (and the Powerpack, which
    /// Vela can't see).
    static let minimumMajorVersion = 5
    static let getAlfredURL = URL(string: "https://www.alfredapp.com")!
    static let repositoryURL = URL(string: "https://github.com/r3volution11/vela-alfred-workflow")!
    static let guideURL = URL(string: "https://velairc.app/guide/alfred-and-raycast#alfred")!
    /// The newest release's workflow: every release of the workflow has
    /// exactly one `Vela.alfredworkflow` (its release.yml).
    static let downloadURL = URL(string: "https://github.com/r3volution11/vela-alfred-workflow/releases/latest/download/Vela.alfredworkflow")!

    /// How a build offers the workflow.
    enum Offer: Equatable {
        /// Install Workflow…: opens the copy the app carries in Alfred.
        case install
        /// Download Workflow: the newest release, in the browser.
        case download
    }

    /// The direct download installs the copy it carries; App Store builds
    /// link to the download.
    static func offer(for edition: AppEdition = .current) -> Offer {
        edition == .direct ? .install : .download
    }

    /// The workflow in the app's Resources, if this build has it.
    static var bundledURL: URL? {
        Bundle.main.url(forResource: "Vela", withExtension: "alfredworkflow")
    }

    /// Whether `alfred` can run the workflow. An Alfred whose version can't
    /// be read gets the benefit of the doubt.
    static func supports(_ alfred: InstalledApp) -> Bool {
        (alfred.majorVersion ?? minimumMajorVersion) >= minimumMajorVersion
    }

    /// "Alfred 6", or just "Alfred".
    static func name(of alfred: InstalledApp) -> String {
        alfred.majorVersion.map { "Alfred \($0)" } ?? "Alfred"
    }

    /// The `version` in a workflow's info.plist. The workflow is a zip
    /// archive; only its info.plist is read.
    nonisolated static func version(ofWorkflowAt url: URL) -> String? {
        guard let archive = try? Archive(url: url, accessMode: .read),
              let entry = archive["info.plist"],
              entry.uncompressedSize < 4_000_000
        else { return nil }
        var data = Data()
        guard (try? archive.extract(entry, skipCRC32: false) { data.append($0) }) != nil,
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        return plist["version"] as? String
    }

    /// The bundled workflow's version, read once, off the main actor.
    static func bundledVersion() async -> String? {
        if let cached = cachedVersion { return cached }
        guard let url = bundledURL else { return nil }
        let version = await Task.detached(priority: .utility) { version(ofWorkflowAt: url) }.value
        cachedVersion = version
        return version
    }

    @MainActor private static var cachedVersion: String?

    /// Opens the workflow in `alfred`, which asks before importing it (and
    /// offers to update a copy you already have). Alfred reads it straight
    /// from the app's Resources; nothing is copied. Calls `completion` with
    /// what went wrong, if anything.
    static func install(with alfred: InstalledApp, completion: @escaping @MainActor (String?) -> Void = { _ in }) {
        guard let workflow = bundledURL else {
            completion("This copy of Vela doesn't include the workflow.")
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        let failure = "\(name(of: alfred)) couldn't open the workflow"
        NSWorkspace.shared.open([workflow], withApplicationAt: alfred.url, configuration: configuration) { _, error in
            let message = error.map { "\(failure): \($0.localizedDescription)" }
            Task { @MainActor in completion(message) }
        }
    }

    /// What the card's status line says.
    static func status(alfred: InstalledApp?, workflowVersion: String?, isBundled: Bool, offer: Offer = .install) -> IntegrationStatus {
        let workflow: String? = switch offer {
        case .install: isBundled ? workflowVersion.map { "Workflow \($0) included" } : "The workflow isn't in this build"
        case .download: "Download the workflow from GitHub"
        }
        guard let alfred else { return IntegrationStatus(.missing, "Alfred isn't installed", detail: workflow) }
        guard supports(alfred) else {
            return IntegrationStatus(.attention, "\(name(of: alfred)) is installed; the workflow needs Alfred \(minimumMajorVersion) or later", detail: workflow)
        }
        return IntegrationStatus(.ready, "\(name(of: alfred)) is installed", detail: workflow)
    }
}

// MARK: - Raycast

/// The Raycast extension, from github.com/r3volution11/vela-raycast-extension,
/// published in the Raycast Store as r3volution11/vela-irc. Raycast installs
/// extensions only from its Store, so there's no file to install.
enum RaycastExtension {
    /// Whether the extension is in the Raycast Store yet. Until it is, the
    /// card says it's coming and links to its source code, and the palette
    /// has no "Open in Raycast Store". Set it to true once it's published.
    static let isInStore = false

    static let bundleID = "com.raycast.macos"
    static let storeDeepLink = URL(string: "raycast://extensions/r3volution11/vela-irc")!
    static let storeWebURL = URL(string: "https://www.raycast.com/r3volution11/vela-irc")!
    static let repositoryURL = URL(string: "https://github.com/r3volution11/vela-raycast-extension")!
    static let getRaycastURL = URL(string: "https://www.raycast.com")!
    static let guideURL = URL(string: "https://velairc.app/guide/alfred-and-raycast#raycast")!

    /// The extension's Store page: in Raycast when it's installed, on the
    /// web otherwise.
    static func storeURL(raycastInstalled: Bool) -> URL {
        raycastInstalled ? storeDeepLink : storeWebURL
    }

    static func openStore() {
        NSWorkspace.shared.open(storeURL(raycastInstalled: InstalledApp.find(bundleID) != nil))
    }

    static func status(raycast: InstalledApp?, isInStore: Bool = isInStore) -> IntegrationStatus {
        let detail = isInStore ? nil : "Coming to the Raycast Store"
        guard raycast != nil else { return IntegrationStatus(.missing, "Raycast isn't installed", detail: detail) }
        return IntegrationStatus(.ready, "Raycast is installed", detail: detail)
    }
}

#endif

// MARK: - Shortcuts and Siri

/// Siri and the Shortcuts app: Vela's App Intents and App Shortcuts. On
/// every platform: Settings → Integrations on the Mac, Settings → Siri &
/// Spotlight on iPhone and iPad.
enum ShortcutsIntegration {
    static let bundleID = "com.apple.shortcuts"
    static let guideURL = URL(string: "https://velairc.app/guide/siri-shortcuts")!

    /// What to say. The example channel is Vela's own, #vela on Libera.Chat,
    /// never one of the user's: an example sends people to the channel it
    /// names. Each is one of the App Shortcuts' phrases (Vela/VelaShortcuts.swift).
    static let phrases = [
        "Catch Me Up in Vela",
        "Check my Vela mentions",
        "Send a message with Vela",
        "Open #vela on Libera.Chat in Vela",
        "Set me away in Vela",
    ]

    /// Vela's actions in the Shortcuts app, in the order the guide lists
    /// them. Every App Shortcut's intent is one of them.
    static let actionTypes: [any AppIntent.Type] = [
        OpenChannelIntent.self, OpenPersonIntent.self, SearchMessagesIntent.self, SendMessageIntent.self,
        JoinChannelIntent.self, CheckMentionsIntent.self, RecapIntent.self, CatchMeUpIntent.self,
        SetAwayIntent.self, SetBackIntent.self, MarkAllAsReadIntent.self,
        ConnectNetworkIntent.self, DisconnectNetworkIntent.self,
    ]

    /// The actions' names, as Shortcuts shows them.
    static var actionTitles: [String] {
        actionTypes.map { String(localized: $0.title) }
    }

    #if os(macOS)
    static func openShortcuts() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
    #else
    /// Opens the Shortcuts app.
    static let appURL = URL(string: "shortcuts://")!
    #endif
}

// MARK: - Spotlight

enum SpotlightIntegration {
    /// For Spotlight's icon.
    static let bundleID = "com.apple.Spotlight"
    static let guideURL = URL(string: "https://velairc.app/guide/siri-shortcuts#spotlight")!

    /// Messages in Spotlight need saved history: Spotlight indexes what's
    /// saved, and forgets it with the history.
    static func messagesDetail(saves: Bool) -> String {
        saves
            ? "Your saved messages in Spotlight's results: the newest 5,000 of each network, then each new one. Turning it off, deleting saved history or removing a channel takes them out."
            : "Needs Save message history, in Settings → Messages → History."
    }
}

#if os(macOS)

// MARK: - AppleScript and links

enum AppleScriptIntegration {
    static let scriptEditorBundleID = "com.apple.ScriptEditor2"
    static let guideURL = URL(string: "https://velairc.app/guide/automation")!

    /// Opens Vela's AppleScript dictionary: Script Editor opens an app's
    /// dictionary when it's given the app.
    static func openDictionary(in scriptEditor: InstalledApp, completion: @escaping @MainActor (String?) -> Void = { _ in }) {
        NSWorkspace.shared.open([Bundle.main.bundleURL], withApplicationAt: scriptEditor.url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            let message = error.map { "Script Editor couldn't open Vela's dictionary: \($0.localizedDescription)" }
            Task { @MainActor in completion(message) }
        }
    }

    /// The link scheme this build answers: `vela`, or `vela-dev` in Vela Dev
    /// (the first scheme in its Info.plist; `irc` and `ircs` come after).
    static var linkScheme: String {
        let types = Bundle.main.infoDictionary?["CFBundleURLTypes"] as? [[String: Any]] ?? []
        let scheme = types.lazy.compactMap { ($0["CFBundleURLSchemes"] as? [String])?.first }.first
        return scheme.flatMap { VelaLink.schemes.contains($0) ? $0 : nil } ?? "vela"
    }

    /// A few links to try, on Vela's own channel, in this build's scheme.
    static func linkExamples(scheme: String = linkScheme) -> [(title: String, link: String)] {
        let vela = ConversationReference(.channel("#vela"), network: "Libera.Chat")
        let examples: [(String, VelaLink)] = [
            ("Show #vela on Libera.Chat", .open(vela)),
            ("Put text in its message box, for you to send", .draft(vela, text: "Hello!")),
            ("Open a Recap of today", .recap(VelaIntents.RecapLink(span: .today))),
            ("Search your messages", .search(query: "release notes", in: nil)),
        ]
        return examples.compactMap { title, link in link.url(scheme: scheme).map { (title, $0.absoluteString) } }
    }
}

// MARK: - IRC links

/// Which app opens `irc://` and `ircs://` links on this Mac, and making
/// this app the one (Settings → Integrations' IRC Links). Launch Services
/// says which app it is; changing it goes through macOS, which asks you to
/// confirm. Only the button changes it: Vela never asks on its own. (iPhone
/// and iPad have no such choice.)
enum IRCLinksIntegration {
    static let guideURL = URL(string: "https://velairc.app/guide/integrations#irc-links")!
    /// The schemes, `ircs` first: the one erkstats.info's links use.
    static let schemes = ["ircs", "irc"]

    /// A link of `scheme` to ask Launch Services about. Nothing opens it.
    static func probe(_ scheme: String) -> URL {
        URL(string: "\(scheme)://irc.example.org/")!
    }

    /// The app that opens `scheme`'s links now, as Launch Services says.
    static func handler(for scheme: String) -> URL? {
        NSWorkspace.shared.urlForApplication(toOpen: probe(scheme))
    }

    /// Makes `app` open links of `scheme`. macOS asks you to confirm, and
    /// throws when you don't.
    static func setHandler(_ app: URL, for scheme: String) async throws {
        try await NSWorkspace.shared.setDefaultApplication(at: app, toOpenURLsWithScheme: scheme)
    }

    /// An app's name as the Finder shows it: "Vela", "Vela Dev", "Textual".
    static func name(of app: URL) -> String {
        let bundle = Bundle(url: app)
        let info = bundle?.localizedInfoDictionary ?? [:]
        let base = bundle?.infoDictionary ?? [:]
        if let name = (info["CFBundleDisplayName"] ?? base["CFBundleDisplayName"] ?? info["CFBundleName"] ?? base["CFBundleName"]) as? String,
           !name.isEmpty {
            return name
        }
        let shown = FileManager.default.displayName(atPath: app.path)
        return shown.hasSuffix(".app") ? String(shown.dropLast(4)) : shown
    }

    /// This app: "Vela", or "Vela Dev" for a development build.
    static var thisApp: (url: URL, name: String) {
        (Bundle.main.bundleURL, name(of: Bundle.main.bundleURL))
    }
}

/// Which apps open `ircs://` and `irc://` links: what the IRC Links card
/// says, and whether it offers to make this app the one. Pure, so it's
/// tested.
struct IRCLinkHandlers: Equatable {
    /// The app that opens `ircs://` links, and the one for `irc://`
    /// links; nil where none does.
    var ircs: URL?
    var irc: URL?

    /// Whether `app` opens both.
    func areAll(_ app: URL) -> Bool {
        Self.same(ircs, app) && Self.same(irc, app)
    }

    /// The same app: the same bundle on disk. (Vela and Vela Dev are two
    /// apps; so are two copies of Vela, and Launch Services picks one.)
    static func same(_ handler: URL?, _ app: URL) -> Bool {
        guard let handler else { return false }
        return handler.standardizedFileURL.resolvingSymlinksInPath().path == app.standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// The card's status: this app (ready), another app (information, by
    /// its name), two apps, or none.
    func status(thisApp: URL, thisName: String, name: (URL) -> String) -> IntegrationStatus {
        func appName(_ url: URL) -> String { Self.same(url, thisApp) ? thisName : name(url) }
        switch (ircs, irc) {
        case (nil, nil):
            return IntegrationStatus(.missing, "No app opens IRC links")
        case (let secure?, let plain?) where Self.same(secure, plain):
            return IntegrationStatus(Self.same(secure, thisApp) ? .ready : .info, "\(appName(secure)) opens IRC links")
        default:
            let secure = ircs.map(appName) ?? "No app"
            let plain = irc.map(appName) ?? "no app"
            return IntegrationStatus(areAll(thisApp) ? .ready : .info, "\(secure) opens ircs:// links, \(plain) irc:// links")
        }
    }

    /// The app whose icon the card shows: the one for `ircs://` links (the
    /// kind erkstats.info gives), else the one for `irc://` links.
    var shownApp: URL? { ircs ?? irc }
}

/// The IRC Links card's state: which apps open the links, looked up when
/// the pane appears, when Vela becomes active again (you may have chosen
/// another app elsewhere) and when Make … the Default IRC App is done;
/// never polled. A lookup asks Launch Services' database: well under a
/// millisecond.
@MainActor
@Observable
final class IRCLinksModel {
    private(set) var handlers = IRCLinkHandlers()
    /// Asking macOS to make this app the default.
    private(set) var isChanging = false
    /// Why it couldn't, when macOS said (not when you declined).
    private(set) var problem: String?

    @ObservationIgnored private let lookup: @MainActor (String) -> URL?
    @ObservationIgnored private let setHandler: @MainActor (URL, String) async throws -> Void
    @ObservationIgnored let thisApp: URL
    @ObservationIgnored let thisName: String

    /// - Parameters:
    ///   - lookup: The app for a scheme (Launch Services; tests stand in).
    ///   - setHandler: Makes an app the one for a scheme (macOS, which
    ///     asks you; tests stand in, so a test never changes your Mac).
    init(
        thisApp: URL = IRCLinksIntegration.thisApp.url,
        thisName: String = IRCLinksIntegration.thisApp.name,
        lookup: @escaping @MainActor (String) -> URL? = IRCLinksIntegration.handler(for:),
        setHandler: @escaping @MainActor (URL, String) async throws -> Void = IRCLinksIntegration.setHandler(_:for:)
    ) {
        self.thisApp = thisApp
        self.thisName = thisName
        self.lookup = lookup
        self.setHandler = setHandler
    }

    var isDefault: Bool { handlers.areAll(thisApp) }
    var status: IntegrationStatus { handlers.status(thisApp: thisApp, thisName: thisName, name: IRCLinksIntegration.name(of:)) }
    var buttonTitle: String { "Make \(thisName) the Default IRC App" }

    func refresh() {
        let found = IRCLinkHandlers(ircs: lookup("ircs"), irc: lookup("irc"))
        if found != handlers { handlers = found }
    }

    /// Make … the Default IRC App: for `ircs://`, then `irc://` links,
    /// each only where another app has it. macOS asks you to confirm; if
    /// you don't, it stops there and says nothing. Then it looks again.
    func makeDefault() async {
        guard !isChanging else { return }
        isChanging = true
        problem = nil
        defer {
            isChanging = false
            refresh()
        }
        for scheme in IRCLinksIntegration.schemes where !IRCLinkHandlers.same(lookup(scheme), thisApp) {
            do {
                try await setHandler(thisApp, scheme)
            } catch {
                if !Self.isDeclined(error) {
                    problem = "macOS didn't make \(thisName) the app for \(scheme):// links: \(error.localizedDescription)"
                }
                return
            }
        }
    }

    /// You chose to keep the other app, in macOS's question.
    static func isDeclined(_ error: any Error) -> Bool {
        let error = error as NSError
        return (error.domain == NSCocoaErrorDomain && error.code == NSUserCancelledError)
            || (error.domain == NSOSStatusErrorDomain && error.code == -128)
    }
}

#endif

// MARK: - Status

/// A card's status line: a colored dot, what's installed, and a detail.
struct IntegrationStatus: Equatable {
    enum Kind: Equatable {
        /// Installed and ready (green).
        case ready
        /// Not installed (gray).
        case missing
        /// Installed, but can't be used as it is (orange).
        case attention
        /// Just information (accent).
        case info
    }

    let kind: Kind
    let text: String
    var detail: String?

    init(_ kind: Kind, _ text: String, detail: String? = nil) {
        self.kind = kind
        self.text = text
        self.detail = detail
    }
}
