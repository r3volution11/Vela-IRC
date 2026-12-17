// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIRC
import VelaTheme

// A network asking for another nickname (`NetworkSession.nickRequest`):
// every one it had was taken as it connected. Asked in the conversation,
// never in a window that stops everything else: the connection waits, and
// the rest of Vela goes on.
//
// - In the network's console, a card above its message box
//   (`NickRequestCard`).
// - Elsewhere on the network, the connection bubble says it needs a
//   nickname, with Choose… to go there (`NickRequestTop`).
//
// The sidebar's network row says so too (`SidebarNetworkHeader`).

/// The question at the top of a conversation on `session`'s network, away
/// from its console: a bubble that goes there.
struct NickRequestTop: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reduceMotion
    let session: NetworkSession
    let request: IRCNickRequest
    let isConsole: Bool

    var body: some View {
        Group {
            if !isConsole { bubble }
        }
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
    }

    /// The connection bubble's look, saying the network needs a nickname,
    /// with Choose… to its console.
    private var bubble: some View {
        HStack(spacing: 8) {
            Image(systemName: "person.crop.circle.badge.questionmark")
                .font(.ui(size: 12, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.statusWarning])
                .accessibilityHidden(true)
            Text("\(session.displayName) needs another nickname")
                .font(.ui(size: 12))
                .foregroundStyle(theme[ThemeKey.popoverForeground])
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                app.select(session.serverBuffer)
            } label: {
                Text("Choose…")
                    .font(.ui(size: 12, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.accentText])
                    .touchTargetInset(10)
            }
            .buttonStyle(.plain)
            .touchTargetOutset(10)
            .accessibilityHint("Opens \(session.displayName)'s console, to choose a nickname")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Capsule().fill(theme[ThemeKey.popoverBackground]))
        .overlay(Capsule().strokeBorder(theme[ThemeKey.popoverBorder], lineWidth: 1))
        .devTag("Nickname bubble", tokens: [ThemeKey.popoverBackground, ThemeKey.popoverForeground, ThemeKey.statusWarning])
        .padding(.top, 10)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
    }
}

/// The card in the console, above the message box: what happened, the
/// nickname to try (the suggestion, ready for Return), Connect, and Edit
/// Network… for a lasting change.
///
/// At the accessibility text sizes on iPhone and iPad (`LargeText`) the
/// title and the explanation take the card's whole width, without the
/// icon, and the links stack. There the card scrolls when it's taller
/// than the room it's given (`ScrollsWhenShort`), which is all the room
/// between the header and the message box (`ChatColumnView` has the
/// messages give way first): it never covers the header or pushes the
/// message box away.
struct NickRequestCard: View {
    @Environment(\.theme) private var theme
    @Environment(UIState.self) private var uiState
    @CompactWidth private var isCompactWidth
    @LargeText private var largeText
    let session: NetworkSession
    let request: IRCNickRequest

    var body: some View {
        scrollsWhenShort(content)
            .frame(maxWidth: 560, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme[ThemeKey.popoverBackground]))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme[ThemeKey.popoverBorder]))
            .shadow(color: .black.opacity(theme.kind == .dark ? 0.35 : 0.12), radius: 14, y: 4)
            .padding(.horizontal, isCompactWidth ? 12 : 20)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .contain)
            .devTag("Nickname card", tokens: [ThemeKey.popoverBackground, ThemeKey.popoverForeground, ThemeKey.popoverBorder, ThemeKey.statusWarning])
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                // At the largest text sizes the words need the room.
                if !largeText {
                    Image(systemName: "person.crop.circle.badge.questionmark")
                        .font(.ui(size: 15, weight: .semibold))
                        .foregroundStyle(theme[ThemeKey.statusWarning])
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("Choose Another Nickname")
                        .font(.ui(size: 14, weight: .semibold))
                        .foregroundStyle(theme[ThemeKey.popoverForeground])
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(NickPrompt.headline(request, network: session.displayName) + " " + Self.detail(session))
                        .font(.ui(size: 12.5))
                        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            NickRequestForm(session: session, request: request, isCompact: false)
            let links = largeText ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 16))
            links {
                // The room above and below each takes a finger too, as
                // tall as the row (`touchTargetInset`).
                Button {
                    uiState.networkEditor = .existing(session.config.parentNetworkID ?? session.id)
                } label: {
                    Text("Edit Network…").touchTargetInset(13)
                }
                .buttonStyle(GuideLinkButtonStyle())
                .font(.ui(size: 12.5, weight: .medium))
                .touchTargetOutset(13)
                .accessibilityHint("To change \(session.displayName)'s nicknames for good")
                Button { session.disconnect() } label: {
                    Text("Disconnect").touchTargetInset(13)
                }
                .buttonStyle(GuideLinkButtonStyle())
                .font(.ui(size: 12.5, weight: .medium))
                .touchTargetOutset(13)
            }
            .frame(minHeight: Platform.isMac ? nil : 44)
        }
        .padding(14)
    }

    /// At the accessibility text sizes, `content` in a scroll view as tall
    /// as it is, or as the room it's offered when that's less. At the
    /// other sizes the card fits, and is drawn as it always was (the Mac's
    /// text doesn't grow).
    @ViewBuilder
    private func scrollsWhenShort(_ content: some View) -> some View {
        #if os(iOS)
        if largeText {
            ScrollsWhenShort {
                ScrollView {
                    content
                }
                .scrollBounceBehavior(.basedOnSize)
                // There's more of the card to scroll to.
                .scrollIndicatorsFlash(onAppear: true)
                // Scrolling to Connect leaves the keyboard up.
                .scrollDismissesKeyboard(.never)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            content
        }
        #else
        content
        #endif
    }

    /// Whether the connection is still waiting, or will connect again.
    static func detail(_ session: NetworkSession) -> String {
        session.connectionState == .disconnected
            ? "Choose another, and Vela connects again."
            : "Choose another to finish connecting."
    }
}

/// The nickname to try, with the suggestion ready, and Connect: Return in
/// the field does the same. A nickname that can't be one says why.
struct NickRequestForm: View {
    @Environment(\.theme) private var theme
    let session: NetworkSession
    let request: IRCNickRequest
    var isCompact: Bool
    @State private var text = ""
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                TextField("Nickname", text: $text, prompt: Text(request.suggestion).foregroundStyle(theme[ThemeKey.inputPlaceholder]))
                    .textFieldStyle(.plain)
                    .font(.ui(size: isCompact ? 13 : 14))
                    .foregroundStyle(theme[ThemeKey.inputForeground])
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.go)
                    #endif
                    .focused($focused)
                    .onSubmit(answer)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(minHeight: Platform.isMac ? 30 : 44)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme[ThemeKey.inputBackground]))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(problem != nil ? theme[ThemeKey.statusError] : (focused ? theme[ThemeKey.inputFocusBorder] : theme[ThemeKey.inputBorder]), lineWidth: focused || problem != nil ? 2 : 1))
                    .accessibilityLabel("Nickname to try on \(session.displayName)")
                    .accessibilityHint(problem ?? "Return connects with it.")
                Button("Connect", action: answer)
                    .buttonStyle(GuideProminentButtonStyle())
            }
            if let problem {
                NickProblem(text: problem)
            }
        }
        .onAppear {
            text = request.suggestion
            // Said once as it comes, wherever the question shows first.
            if NickRequestAnnouncements.announced != request {
                NickRequestAnnouncements.announced = request
                StatusAnnouncement.post("\(NickPrompt.headline(request, network: session.displayName)) Choose another nickname.")
            }
        }
        .onChange(of: request) { _, new in
            text = new.suggestion
            problem = nil
        }
    }

    private func answer() {
        problem = session.answerNickRequest(text.isEmpty ? request.suggestion : text)
        if let problem { StatusAnnouncement.post(problem) }
    }
}

/// The question VoiceOver last heard of, so it's said once.
@MainActor
enum NickRequestAnnouncements {
    static var announced: IRCNickRequest?
}

/// A vertical scroll view as tall as its content, or as the height it's
/// offered when that's less, where it scrolls. (A scroll view on its own
/// takes all the height it's offered.) Its content is measured as the
/// scroll view lays it out, with no height given; nothing is measured
/// twice or after the fact.
nonisolated struct ScrollsWhenShort: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let scrollView = subviews.first else { return .zero }
        let content = scrollView.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: content.width, height: min(content.height, proposal.height ?? .infinity))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}
