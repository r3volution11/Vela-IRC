// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import CoreSpotlight
import SwiftUI
import VelaCore
import VelaIntents
import VelaTheme

// The scene layer's half of Vela's automation: `vela://` links arriving as
// Apple events, Spotlight results arriving as user activities, and what
// links, AppleScript and Spotlight ask of the window (VelaIntents'
// `VelaAutomation` does the rest).

/// Bringing Vela to the front, which automation tests in demo mode turn off
/// (`--no-activate`), so they never take the focus from what you're doing.
@MainActor
enum AppActivation {
    private(set) static var isSuppressed = false

    /// Vela never comes forward from here on, and on the Mac never asks
    /// for attention either (`AttentionRequests`).
    static func suppress() {
        isSuppressed = true
        #if os(macOS)
        AttentionRequests.drop()
        #endif
    }

    static func activate() {
        guard !isSuppressed else { return }
        #if os(macOS)
        NSApp.activate()
        #endif
    }
}

#if os(macOS)
/// Drops every request the app makes for attention once `drop()` is
/// called, AppKit's own included, so the Dock icon never bounces. AppKit
/// asks by itself: a sheet that opens in a window while the app is in the
/// background calls `requestUserAttention(.criticalRequest)`
/// (`-[NSWindow _beginWindowBlockingModalSessionForSheet:…]`), which bounces
/// the icon until someone clicks it. An automation run in the background
/// opens sheets (Quick Connect from `--link-self-test`, the format editor),
/// so `AppActivation.suppress()` turns this on (#230).
@MainActor
enum AttentionRequests {
    private(set) static var isDropping = false
    /// How many were dropped, for the tests.
    fileprivate(set) static var dropped = 0

    static func drop() {
        guard !isDropping,
              let asking = class_getInstanceMethod(NSApplication.self, #selector(NSApplication.requestUserAttention(_:))),
              let dropping = class_getInstanceMethod(NSApplication.self, #selector(NSApplication.dropUserAttentionRequest(_:)))
        else { return }
        method_exchangeImplementations(asking, dropping)
        isDropping = true
    }
}

extension NSApplication {
    /// `requestUserAttention(_:)` once `AttentionRequests.drop()` swaps it
    /// in: it asks for nothing, and returns 0.
    @objc fileprivate func dropUserAttentionRequest(_ requestType: NSApplication.RequestUserAttentionType) -> Int {
        AttentionRequests.dropped += 1
        return 0
    }
}
#endif

/// What links, AppleScript and Spotlight ask of the window.
@MainActor
final class AutomationPresenterBridge: AutomationPresenter {
    private let uiState: UIState

    init(uiState: UIState) {
        self.uiState = uiState
    }

    func activate() {
        ShowRequestRouter.shared?.bringForward()
    }

    func openSearch(_ request: MessageSearchRequest) {
        CommandField.openSearch(request, uiState: uiState)
        activate()
    }

    func offerToJoin(_ channel: String, key: String?, networkID: UUID) {
        uiState.joinChannelPrefill = channel
        uiState.joinChannelKeyPrefill = key
        uiState.joinChannelNetwork = networkID
        activate()
    }

    func offerQuickConnect(_ offer: QuickConnectOffer) {
        uiState.showLinkQuickConnect(offer)
        activate()
    }

    func showChannelList(networkID: UUID) {
        uiState.showLinkChannelList(networkID)
        activate()
    }

    func notice(_ message: String) {
        uiState.automationNotice = AutomationNotice(message: message)
    }
}

/// A short notice at the top of the main window, such as why a `vela://`
/// link did nothing. It goes away by itself.
struct AutomationNotice: Equatable, Identifiable {
    let id = UUID()
    let message: String
    /// The capsule's symbol: a link, for most.
    var systemImage = "link"

    /// How long it stays.
    static let duration: Duration = .seconds(5)
}

// MARK: - Links

/// Receives `vela://` links (the "get URL" Apple event) for the whole app,
/// whether or not a window is open, and hands them to the link router.
///
/// SwiftUI installs a handler of its own for `onOpenURL`; this one is put
/// back once launching is done, so links never open a stray Recap window.
/// A link that launched Vela may reach SwiftUI's first: the main window's
/// `onOpenURL` passes it on, and the router ignores the same link twice.
///
/// Channel links on velairc.app (universal links) come to the main window
/// instead (``SwiftUI/View/receivesLinks()``), as do all links on iPhone
/// and iPad. Every way in ends at ``open(_:)``.
@MainActor
final class LinkEventHandler: NSObject {
    let router: VelaLinkRouter
    private var observer: NSObjectProtocol?

    /// The running app's handler.
    static weak var shared: LinkEventHandler?

    init(router: VelaLinkRouter) {
        self.router = router
    }

    /// Follows `url`: from the Apple event, the window (a universal link or
    /// a `vela://` link), a link in a message, or `--open-url`.
    @discardableResult
    func open(_ url: URL) -> VelaLinkRouter.Outcome {
        router.open(url)
    }

    #if DEBUG
    /// The ways links came in, in order ("onOpenURL", "web activity"), for
    /// Vela Dev's link self-test (`AutomationSelfTest`).
    var receivedWays: [String] = []
    #endif

    /// Opens what's clicked or tapped in the main window: channel links
    /// (velairc.app's, `vela://join?server=`) and `irc://` and `ircs://`
    /// links in Vela, the rest as the system does. On iPhone and iPad the
    /// system would open a velairc.app link in Safari, and an IRC link in
    /// whichever app claims it. (The message list has its own, which also
    /// follows the `vela://join/<channel>` links on channel names.) One
    /// for the app's life, so the views that read it never update for a
    /// new one.
    static let openURLAction = OpenURLAction { url in
        guard opensInVela(url), let shared else { return .systemAction }
        shared.open(url)
        return .handled
    }

    /// Whether a link clicked or tapped in Vela opens in Vela, whatever
    /// app the system would choose: a channel link, or any `irc://` or
    /// `ircs://` link (one Vela can't follow says why, rather than going to
    /// another app).
    static func opensInVela(_ url: URL) -> Bool {
        if let scheme = url.scheme?.lowercased(), IRCLink.schemes.contains(scheme) { return true }
        if case .joinServer = VelaLink.parse(url) { return true }
        return false
    }

    /// `--open-url <url>`: a link to follow as Vela starts, as if it had
    /// been opened (UI tests, screenshots). It goes the way every link
    /// goes, waiting for Vela to be ready.
    static func launchURL(from arguments: [String]) -> URL? {
        guard let index = arguments.firstIndex(of: "--open-url"), arguments.indices.contains(index + 1) else { return nil }
        return URL(string: arguments[index + 1])
    }

    /// Takes vela:// links as Apple Events on the Mac. iOS hands them to
    /// the scene instead (`onOpenURL`), which passes them to `router`.
    func install() {
        #if os(macOS)
        register()
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didFinishLaunchingNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.register() }
        }
        #endif
    }

    #if os(macOS)
    private func register() {
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleGetURL(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )
    }
    #endif

    #if os(macOS)
    @objc private func handleGetURL(_ event: NSAppleEventDescriptor, withReplyEvent reply: NSAppleEventDescriptor) {
        guard let string = event.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let url = URL(string: string)
        else { return }
        open(url)
    }
    #endif
}

extension View {
    /// Links that come to the main window: as a URL (`onOpenURL`, how
    /// SwiftUI hands over `vela://` links on iPhone and iPad, and usually
    /// universal links), or as a web page's activity (a universal link, as
    /// macOS and some of iOS hand it over). Both go to
    /// ``LinkEventHandler/open(_:)``, which ignores the same link twice.
    ///
    /// On the scene's root, outside the Community Terms: a link that
    /// launched Vela waits for them, and for Vela to be ready, rather than
    /// being lost. Channel links clicked or tapped in the window open in
    /// Vela too (``LinkEventHandler/openURLAction``).
    func receivesLinks() -> some View {
        self
            .environment(\.openURL, LinkEventHandler.openURLAction)
            .onOpenURL { url in
                #if DEBUG
                LinkEventHandler.shared?.receivedWays.append("onOpenURL")
                #endif
                LinkEventHandler.shared?.open(url)
            }
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                #if DEBUG
                LinkEventHandler.shared?.receivedWays.append("web activity")
                #endif
                if let url = activity.webpageURL { LinkEventHandler.shared?.open(url) }
            }
    }
}

// MARK: - Spotlight results

/// Opens what was chosen in Spotlight: a message Vela indexed (scrolled to,
/// when it's still in the conversation's history), or "Search in Vela".
@MainActor
enum SpotlightActivity {
    static func open(_ activity: NSUserActivity, app: AppModel, uiState: UIState) {
        switch activity.activityType {
        case CSSearchableItemActionType:
            guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                  let (bufferID, line) = SpotlightResults.message(forItemIdentifier: identifier)
            else { return }
            guard app.lookup(bufferID) != nil else {
                ShowRequestRouter.shared?.bringForward()
                uiState.automationNotice = AutomationNotice(message: "That conversation isn't open in Vela anymore.")
                return
            }
            app.requestShow(bufferID, line: line)
        case CSQueryContinuationActionType:
            guard let query = activity.userInfo?[CSSearchQueryString] as? String,
                  let automation = VelaAutomation.shared
            else { return }
            automation.search(query)
        default:
            break
        }
    }
}

// MARK: - Jumping to a message

/// Shows a message in its conversation: scrolls to it and highlights it,
/// loading older history first if it's further back than what's loaded.
/// A line is found by its id, or by its IRCv3 msgid when the id isn't
/// there (a bouncer replayed it, and it came back with a new one).
@MainActor
enum MessageJump {
    static func jump(to line: LineReference, in buffer: BufferModel, session: NetworkSession, uiState: UIState) {
        if let id = loadedLineID(for: line, in: buffer) {
            uiState.jump(to: id, in: buffer.id)
            return
        }
        Task {
            for _ in 0..<30 {
                if loadedLineID(for: line, in: buffer) != nil { break }
                guard buffer.hasMoreHistory, (buffer.lines.first?.time ?? .distantFuture) >= line.time else { break }
                if buffer.isLoadingHistory {
                    try? await Task.sleep(for: .milliseconds(100))
                    continue
                }
                await session.loadOlderHistory(for: buffer)
            }
            // Only a message that's there: a target that never turns up
            // would keep the list from landing where it should.
            if let id = loadedLineID(for: line, in: buffer) {
                uiState.jump(to: id, in: buffer.id)
            }
        }
    }

    /// The id of `line` among the lines `buffer` has loaded: its own, or
    /// that of the line with its msgid. Nil while it isn't loaded.
    static func loadedLineID(for line: LineReference, in buffer: BufferModel) -> UUID? {
        if buffer.lines.contains(where: { $0.id == line.id }) { return line.id }
        if let msgid = line.msgid, let found = buffer.line(withMsgid: msgid) { return found.id }
        return nil
    }
}

// MARK: - Notice

/// Shows ``UIState/automationNotice`` at the top of the main window. On
/// iPhone and iPad it's one of the window's notices (`MobileNotices`).
struct AutomationNoticeOverlay: View {
    @Environment(UIState.self) private var uiState
    @Environment(\.reducesMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            if let notice = uiState.automationNotice {
                AutomationNoticeCapsule(notice: notice)
                    .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.top, PaletteMetrics.topInset)
        .padding(.horizontal, 24)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity, alignment: .top)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: uiState.automationNotice)
    }
}

/// One ``AutomationNotice``: said by VoiceOver as it comes, gone after a
/// few seconds or a tap.
struct AutomationNoticeCapsule: View {
    @Environment(UIState.self) private var uiState
    let notice: AutomationNotice

    var body: some View {
        NoticeCapsule(systemImage: notice.systemImage, message: notice.message, devName: "Automation notice")
            .onTapGesture { uiState.automationNotice = nil }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isStaticText)
            .task(id: notice.id) {
                AccessibilityNotification.Announcement(notice.message).post()
                try? await Task.sleep(for: AutomationNotice.duration)
                if uiState.automationNotice?.id == notice.id { uiState.automationNotice = nil }
            }
    }
}
