// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaTheme

/// Find Your People's search, topics and channels: the welcome screen's,
/// and the setup guide's Connect page. Where the channels go once a topic
/// or a search asks for them is `SetupGuideDesign.Results`:
///
/// - **A1**, with results, they come right under the search box and the
///   topics move below them;
/// - **A2**, the topics are one row that scrolls sideways, so the results
///   are always right under it;
/// - **A3**, the topics stay above the results, and choosing one or
///   pressing Return in the search scrolls the results' heading to the top
///   of `scroll` (never while someone types).
struct WelcomeChannelFinder: View {
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reduceMotion
    @Bindable var model: ChannelSearchModel
    let isCompact: Bool
    var results: SetupGuideDesign.Results = SetupGuideDesign.current.results
    /// The scroll view the finder is in, for A3.
    var scroll: ScrollViewProxy?
    /// How far the A2 row of topics may run past the sides, to the screen's
    /// edges (the content's margin).
    var bleed: CGFloat = 0

    /// The id of the results' heading, which A3 scrolls to.
    static let resultsID = "welcome.channels.results"

    var body: some View {
        VStack(spacing: 18) {
            DiscoverSearchBox(model: model, onSubmit: results == .a3 ? { scrollToResults() } : nil)
            switch results {
            case .a1:
                if model.hasRequest {
                    channels
                    moreTopics
                } else {
                    DiscoverTopicChips(model: model)
                    channels
                }
            case .a2:
                DiscoverTopicChips(model: model, singleRow: true, bleed: bleed)
                channels
            case .a3:
                DiscoverTopicChips(model: model)
                channels
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: results == .a1 && model.hasRequest)
        // A3: a topic chosen (or the demo's, as the screen opens) brings
        // its results' heading up.
        .onChange(of: model.topic, initial: true) { _, topic in
            guard results == .a3, topic != nil else { return }
            Task { @MainActor in
                // After the results' heading is laid out.
                try? await Task.sleep(for: .milliseconds(120))
                scrollToResults()
            }
        }
    }

    private var channels: some View {
        WelcomeChannels(model: model, isCompact: isCompact)
            .id(Self.resultsID)
    }

    /// A1's topics under the results, under a heading of their own.
    private var moreTopics: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Topics")
                .font(.ui(size: 16, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.chatForeground])
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            DiscoverTopicChips(model: model)
        }
        .padding(.top, 6)
    }

    private func scrollToResults() {
        guard let scroll, model.hasRequest else { return }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.35)) {
            scroll.scrollTo(Self.resultsID, anchor: .top)
        }
    }
}
