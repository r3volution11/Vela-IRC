// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaTheme

/// How a move in an iOS list (`onMove`: the rows at `source`, dropped
/// before the row at `destination` in the order before the move) lands
/// among the siblings: the moved row's index afterwards, as
/// `AppModel.moveNetwork(_:toIndex:)` takes it.
nonisolated enum ListMove {
    static func targetIndex(from source: Int, to destination: Int) -> Int {
        destination > source ? destination - 1 : destination
    }
}

#if os(iOS)
/// Settings → Networks → Change Order on iPhone and iPad: the networks as
/// a list in edit mode, with a handle on each row to drag, as iOS lists are
/// reordered. The Mac drags the rows in Settings itself, where a drag on a
/// touch screen scrolls the page. Top-level networks (a bouncer with its
/// networks) move among themselves, and a bouncer's networks among theirs,
/// as in the sidebar's Move Network items, through the same model call.
/// VoiceOver has Move Up and Move Down on each row too.
struct NetworkOrderSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.reducesMotion) private var reduceMotion

    /// Whether there's anything to reorder: two top-level networks, or two
    /// networks of one bouncer.
    static func hasOrder(in app: AppModel) -> Bool {
        let groups = orderGroups(in: app)
        return groups.top.count > 1 || groups.bouncers.contains { $0.children.count > 1 }
    }

    /// The top-level networks, and each bouncer's networks, in order.
    static func orderGroups(in app: AppModel) -> (top: [NetworkSession], bouncers: [(bouncer: NetworkSession, children: [NetworkSession])]) {
        let top = app.sessions.filter { $0.config.parentNetworkID == nil }
        let bouncers = top.compactMap { bouncer -> (bouncer: NetworkSession, children: [NetworkSession])? in
            let children = app.sessions.filter { $0.config.parentNetworkID == bouncer.id }
            return children.isEmpty ? nil : (bouncer, children)
        }
        return (top, bouncers)
    }

    var body: some View {
        let groups = Self.orderGroups(in: app)
        NavigationStack {
            List {
                Section {
                    rows(groups.top)
                } footer: {
                    Text(groups.bouncers.isEmpty
                         ? "Drag a network by its handle. The sidebar, tabs and Settings show them in this order."
                         : "Drag a network by its handle. A bouncer's networks move with it. The sidebar, tabs and Settings show them in this order.")
                        .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                }
                ForEach(groups.bouncers.filter { $0.children.count > 1 }, id: \.bouncer.id) { group in
                    Section {
                        rows(group.children)
                    } header: {
                        Text("Provided by \(group.bouncer.displayName)")
                            .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    }
                }
            }
            // Always reordering: the handles are what the sheet is for.
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background(theme[ThemeKey.settingsBackground])
            .navigationTitle("Network Order")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .rebuildsForTextSize()
    }

    private func rows(_ siblings: [NetworkSession]) -> some View {
        ForEach(Array(siblings.enumerated()), id: \.element.id) { index, session in
            NetworkOrderRow(session: session)
                .listRowBackground(theme[ThemeKey.settingsSidebarBackground])
                .accessibilityMoveActions(axis: .vertical, index: index, count: siblings.count) { offset in
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
                        app.moveNetwork(session.id, by: offset)
                    }
                }
        }
        .onMove { source, destination in
            guard source.count == 1, let from = source.first, siblings.indices.contains(from) else { return }
            app.moveNetwork(siblings[from].id, toIndex: ListMove.targetIndex(from: from, to: destination))
        }
        // Nothing to delete here: Remove… is in Settings.
        .deleteDisabled(true)
    }
}

/// A network's name and address, as Settings → Networks lists it.
private struct NetworkOrderRow: View {
    @Environment(\.theme) private var theme
    let session: NetworkSession

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(session.displayName)
                .font(.ui(size: 13, weight: .medium))
                .foregroundStyle(theme[ThemeKey.settingsForeground])
            Text(session.config.isBouncerChild ? "Provided by bouncer" : session.config.host)
                .font(.ui(size: 11.5))
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
#endif
