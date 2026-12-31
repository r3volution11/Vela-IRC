// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import CoreSpotlight
import SwiftUI
import VelaCore
import VelaIntelligence

extension View {
    /// What the main window does whatever its layout, on the Mac
    /// (`MainWindowView`) and on iPhone and iPad (`MobileRootView`) alike:
    /// its sheets and dialogs, Spotlight results, and
    /// what a conversation leaving the screen does to videos and Catch Me Up.
    func mainWindowSupport() -> some View {
        modifier(MainWindowSupport())
    }
}

private struct MainWindowSupport: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(IntelligenceServices.self) private var intelligence

    func body(content: Content) -> some View {
        @Bindable var uiState = uiState
        content
            // Choosing a conversation leaves Discover.
            .onChange(of: app.selectedBufferID) { _, selected in
                if selected != nil { uiState.showsDiscover = false }
            }
            // A conversation leaving the screen pauses (and un-expands) its
            // videos; switching between tiles on screen doesn't, unless
            // videos play only in the active tile
            // (`navigation.playMediaInOtherTiles` off). Closing the window
            // stops them.
            .onChange(of: PlayingConversations(app: app)) { _, playing in
                // The expanded player had the keyboard focus.
                if EmbedPlayerStore.shared.screenChanged(shown: playing.bufferIDs) { uiState.focusInput() }
            }
            // Dragging a tile's divider, videos pause; let go, what was
            // playing plays on, where videos may play (and not with
            // Reduce Motion).
            .onChange(of: uiState.tileFractions.isDragging) { _, dragging in
                if dragging {
                    EmbedPlayerStore.shared.suspendForDrag()
                } else {
                    let playing = PlayingConversations(app: app).bufferIDs
                    EmbedPlayerStore.shared.resumeAfterDrag { buffer in
                        !reduceMotion && (buffer.map(playing.contains) ?? false)
                    }
                }
            }
            // A Catch Me Up card stays, and keeps summarizing, while you're in
            // other buffers; only a "nothing new" card closes when its
            // conversation leaves the screen, and cards of closed buffers go.
            .onChange(of: app.shownBufferIDs, initial: true) { _, shown in
                intelligence.catchUp.screenChanged(shown: shown) { id in
                    app.session(for: id.networkID)?.buffer(id: id) != nil
                }
            }
            // Turning Catch Me Up off closes every card.
            .onChange(of: app.settings[.intelligenceCatchUp]) { _, isOn in
                if !isOn { intelligence.catchUp.closeAll() }
            }
            // The window closing stops every video; a video's own full
            // screen covering it on iPhone and iPad doesn't (#250).
            .onDisappear {
                EmbedPlayerStore.shared.windowContentDisappeared()
            }
            .background { ChannelConfirmationDialog() }
            // Offers and lasting app status, as cards; on iPhone and iPad
            // the questions and cards that come as sheets.
            .windowNotices()
            // Links come in at the scene's root (`receivesLinks()`), outside
            // the Community Terms.
            // A message chosen in Spotlight, or "Search in Vela".
            .onContinueUserActivity(CSSearchableItemActionType) { activity in
                SpotlightActivity.open(activity, app: app, uiState: uiState)
            }
            .onContinueUserActivity(CSQueryContinuationActionType) { activity in
                SpotlightActivity.open(activity, app: app, uiState: uiState)
            }
            .sheet(item: $uiState.networkEditor) { target in
                Group {
                    #if os(iOS)
                    // Adding asks first: through a bouncer, or directly.
                    switch target {
                    case .new: AddNetworkSheet()
                    case .newBouncer: AddNetworkSheet(choice: .bouncer)
                    case .newDirect: AddNetworkSheet(choice: .direct)
                    case .existing: NetworkEditorView(target: target)
                    }
                    #else
                    NetworkEditorView(target: target)
                    #endif
                }
                .sheetCorners()
                .takesKeysFromBehind()
            }
            .sheet(item: $uiState.joinChannelNetwork) { networkID in
                // A sheet is outside the window `MobileRootView` lays out
                // again for a new text size: it follows the size itself
                // (nothing on the Mac). Quick Connect comes from over it,
                // from outside what that builds again, so it stays open.
                FindChannelsSheet(networkID: networkID)
                    .rebuildsForTextSize()
                    .channelBrowserDialogs()
                    .sheetCorners()
                    .takesKeysFromBehind()
            }
            .sheet(item: $uiState.kickRequest) { request in
                KickReasonSheet(request: request)
                    .sheetCorners()
                    .takesKeysFromBehind()
            }
            .sheet(item: $uiState.reportRequest) { request in
                ReportSheet(request: request)
                    .sheetCorners()
                    .takesKeysFromBehind()
            }
            .sheet(item: $uiState.hideWordsRequest) { request in
                HideWordsSheet(request: request)
                    .sheetCorners()
                    .takesKeysFromBehind()
            }
            .sheet(item: $uiState.aiConsent) { request in
                AIConsentSheet(request: request)
                    .sheetCorners()
                    .takesKeysFromBehind()
            }
            .confirmationDialog(
                "Remove \(uiState.networkPendingRemoval.flatMap { app.session(for: $0)?.displayName } ?? "network")?",
                isPresented: Binding(
                    get: { uiState.networkPendingRemoval != nil },
                    set: { if !$0 { uiState.networkPendingRemoval = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Remove Network", role: .destructive) {
                    if let id = uiState.networkPendingRemoval { app.removeNetwork(id: id) }
                    uiState.networkPendingRemoval = nil
                }
            } message: {
                Text("Its settings, saved passwords and message history on this \(Platform.deviceName) will be deleted.")
            }
            .historyDialogs($uiState.historyDialog)
            .updateChannelDialogs()
    }
}

/// The conversations whose videos may play: every one on screen, or, with
/// `navigation.playMediaInOtherTiles` off, the active tile's alone (a video
/// in another tile pauses as you leave it, and waits to be played again).
struct PlayingConversations: Equatable {
    let bufferIDs: Set<BufferID>

    @MainActor
    init(app: AppModel) {
        let shown = app.shownBufferIDs
        if shown.count > 1, !app.settings[.navigationPlayMediaInOtherTiles] {
            bufferIDs = app.selectedBufferID.map { [$0] } ?? []
        } else {
            bufferIDs = shown
        }
    }
}
