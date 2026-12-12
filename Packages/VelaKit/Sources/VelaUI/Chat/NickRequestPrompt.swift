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
// the rest of Vela goes on. Its look is one of two still being chosen
// (`SetupGuideDesign.NickPrompt`):
//
// - A: a card in the network's console, above its message box; elsewhere
//   on the network, the connection bubble says it needs a nickname, with
//   Choose… to go there.
// - B: a bar at the top of every conversation on the network.
//
// The sidebar's network row says so too (`SidebarNetworkHeader`).

/// The question at the top of a conversation on `session`'s network: the
/// whole bar (B), or for A, away from the console, a bubble that goes there.
struct NickRequestTop: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reduceMotion
    let session: NetworkSession
    let request: IRCNickRequest
    let isConsole: Bool
    var design: SetupGuideDesign.NickPrompt = SetupGuideDesign.current.nickPrompt

    var body: some View {
        Group {
            switch design {
            case .b:
                // Above the messages, in the column (`ChatColumnView`).
                EmptyView()
            case .a where !isConsole:
                bubble
            case .a:
                EmptyView()
            }
        }
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
    }

    /// A: the connection bubble's look, saying the network needs a
    /// nickname, with Choose… to its console.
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

/// A: the card in the console, over the message box: what happened, the
/// nickname to try (the suggestion, ready for Return), Connect, and Edit
/// Network… for a lasting change.
struct NickRequestCard: View {
    @Environment(\.theme) private var theme
    @Environment(UIState.self) private var uiState
    @CompactWidth private var isCompactWidth
    let session: NetworkSession
    let request: IRCNickRequest

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "person.crop.circle.badge.questionmark")
                    .font(.ui(size: 15, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.statusWarning])
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Choose Another Nickname")
                        .font(.ui(size: 14, weight: .semibold))
                        .foregroundStyle(theme[ThemeKey.popoverForeground])
                        .accessibilityAddTraits(.isHeader)
                    Text(NickPrompt.headline(request, network: session.displayName) + " " + Self.detail(session))
                        .font(.ui(size: 12.5))
                        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            NickRequestForm(session: session, request: request, isCompact: false)
            HStack(spacing: 16) {
                Button("Edit Network…") {
                    uiState.networkEditor = .existing(session.config.parentNetworkID ?? session.id)
                }
                .buttonStyle(GuideLinkButtonStyle())
                .font(.ui(size: 12.5, weight: .medium))
                .accessibilityHint("To change \(session.displayName)'s nicknames for good")
                Button("Disconnect") { session.disconnect() }
                    .buttonStyle(GuideLinkButtonStyle())
                    .font(.ui(size: 12.5, weight: .medium))
            }
            .frame(minHeight: Platform.isMac ? nil : 44)
        }
        .padding(14)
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

    /// Whether the connection is still waiting, or will connect again.
    static func detail(_ session: NetworkSession) -> String {
        session.connectionState == .disconnected
            ? "Choose another, and Vela connects again."
            : "Choose another to finish connecting."
    }
}

/// B: the bar across the top of every conversation on the network: what
/// happened, in a line, and the nickname to try with Connect.
struct NickRequestBar: View {
    @Environment(\.theme) private var theme
    @CompactWidth private var isCompactWidth
    @LargeText private var isLargeText
    let session: NetworkSession
    let request: IRCNickRequest

    var body: some View {
        let layout = isCompactWidth || isLargeText
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "person.crop.circle.badge.questionmark")
                    .font(.ui(size: 13, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.statusWarning])
                    .accessibilityHidden(true)
                Text(NickPrompt.headline(request, network: session.displayName) + " " + NickRequestCard.detail(session))
                    .font(.ui(size: 12.5))
                    .foregroundStyle(theme[ThemeKey.popoverForeground])
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            NickRequestForm(session: session, request: request, isCompact: true)
                .frame(maxWidth: isCompactWidth || isLargeText ? .infinity : 300)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(theme[ThemeKey.popoverBackground])
        .overlay(alignment: .bottom) {
            Rectangle().fill(theme[ThemeKey.popoverBorder]).frame(height: 1)
        }
        .overlay(alignment: .leading) {
            // Not by color alone: the symbol and the words say it too.
            Rectangle().fill(theme[ThemeKey.statusWarning]).frame(width: 3)
        }
        .accessibilityElement(children: .contain)
        .devTag("Nickname bar", tokens: [ThemeKey.popoverBackground, ThemeKey.popoverForeground, ThemeKey.popoverBorder, ThemeKey.statusWarning])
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
