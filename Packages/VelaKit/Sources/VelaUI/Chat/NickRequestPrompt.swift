// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaIRC
import VelaTheme

// A network asking for another nickname (`NetworkSession.nickRequest`):
// every one it had was taken as it connected. A decision about one
// conversation, so a sheet over that conversation alone, never in a window
// that stops everything else: the connection waits, and the rest of Vela
// goes on (CONTRIBUTING.md, Notices).
//
// - In the network's console, a sheet: on the Mac and a full-screen iPad
//   it drops from the top of the console and dims only it
//   (`NickRequestPaneSheet`); the sidebar and the other networks keep working.
//   On iPhone, in a narrow iPad window and at the accessibility text sizes,
//   it's a real sheet (`NickRequestTouchSheet`, from `windowNotices()`).
// - Not Now (or Esc, ⌘., VoiceOver's escape gesture) puts it off until you
//   come back to the console (`UIState.nickQuestionPutOff`).
// - Elsewhere on the network, and in the console while it's put off, the
//   capsule at the top says it needs a nickname, with Choose… to answer
//   (`NickRequestTop`).
//
// The sidebar's network row says so too (`SidebarNetworkHeader`).

/// Whose question for another nickname is being asked now.
@MainActor
enum NickQuestion {
    /// The network whose console is open and is asking for a nickname,
    /// unless its question was put off.
    static func asking(app: AppModel, uiState: UIState) -> NetworkSession? {
        asking(buffer: app.selectedBuffer, session: app.selectedSession, uiState: uiState)
    }

    /// The same for one tile: `session`, when `buffer` is its console and
    /// it's asking for a nickname that wasn't put off.
    static func asking(buffer: BufferModel?, session: NetworkSession?, uiState: UIState) -> NetworkSession? {
        guard let buffer, buffer.kind == .server, let session,
              let request = session.nickRequest, !isPutOff(session: session, request: request, uiState: uiState) else { return nil }
        return session
    }

    static func isPutOff(session: NetworkSession, request: IRCNickRequest, uiState: UIState) -> Bool {
        uiState.nickQuestionPutOff == NickQuestionPutOff(sessionID: session.id, request: request)
    }

    /// The question's title, why, and its symbol (a warning's own).
    static func words(session: NetworkSession, request: IRCNickRequest) -> NoticeWords {
        NoticeWords(
            symbol: "person.crop.circle.badge.questionmark",
            symbolKey: ThemeKey.statusWarning,
            title: "Choose Another Nickname",
            message: NickPrompt.headline(request, network: session.displayName) + " " + detail(session),
            spokenKind: "A question"
        )
    }

    /// Whether the connection is still waiting, or will connect again.
    static func detail(_ session: NetworkSession) -> String {
        session.connectionState == .disconnected
            ? "Choose another, and Vela connects again."
            : "Choose another to finish connecting."
    }

    /// How long a pause in typing in the console's own message box must
    /// be before the sheet's field takes the keyboard: as long as a card
    /// waits after the last key.
    static let typingPause = WindowNotices.settleDelay

    /// How much longer the sheet over `console` waits before its field
    /// takes the keyboard: the question came as someone typed in that
    /// console's message box, and the keys mustn't land in the field
    /// mid-word. Nil when it can take it now (typing elsewhere doesn't
    /// count: you came to the console).
    static func typingWait(console: BufferID, uiState: UIState, now: Date = Date()) -> TimeInterval? {
        guard uiState.lastTypedBufferID == console, let typed = uiState.lastTypedAt else { return nil }
        let left = typingPause - now.timeIntervalSince(typed)
        return left > 0 ? left : nil
    }
}

/// The question at the top of a conversation on `session`'s network, away
/// from its question: a capsule with Choose…, which goes to its console and
/// asks again. At the accessibility text sizes its words wrap, a word at a
/// time, with Choose… under them.
struct NickRequestTop: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let session: NetworkSession
    let request: IRCNickRequest
    /// Shown: elsewhere on the network, or in its console with the
    /// question put off.
    let isShown: Bool

    var body: some View {
        Group {
            if isShown { bubble }
        }
        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
    }

    /// The connection bubble's look, saying the network needs a nickname,
    /// with Choose… to its console.
    private var bubble: some View {
        let stacks = typeSize.isAccessibilitySize
        let layout = stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 8))
        let shape = CapsuleOrRounded(isRounded: stacks)
        return layout {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "person.crop.circle.badge.questionmark")
                    .font(.ui(size: 12, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.statusWarning])
                    .accessibilityHidden(true)
                Text("\(session.displayName) needs another nickname")
                    .font(.ui(size: 12))
                    .foregroundStyle(theme[ThemeKey.popoverForeground])
                    .lineLimit(stacks ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                uiState.nickQuestionPutOff = nil
                // You chose to answer: the field takes the keyboard at
                // once, whatever you were typing in the console.
                uiState.lastTypedBufferID = nil
                app.select(session.serverBuffer)
            } label: {
                Text("Choose…")
                    .font(.ui(size: 12, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.accentText])
                    .fixedSize()
                    .touchTargetInset(10)
            }
            .buttonStyle(.plain)
            .touchTargetOutset(10)
            .accessibilityHint("Asks again for \(session.displayName)'s nickname")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, stacks ? 10 : 8)
        .background(shape.fill(theme[ThemeKey.popoverBackground]))
        .overlay(shape.strokeBorder(theme[ThemeKey.popoverBorder], lineWidth: 1))
        .devTag("Nickname bubble", tokens: [ThemeKey.popoverBackground, ThemeKey.popoverForeground, ThemeKey.statusWarning])
        .padding(.top, 10)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
    }
}

/// A capsule, or at the accessibility text sizes (where its words take
/// more than one line) a rounded rectangle, so they don't run past its
/// curve.
nonisolated struct CapsuleOrRounded: InsettableShape {
    var isRounded: Bool
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: inset, dy: inset)
        return isRounded
            ? RoundedRectangle(cornerRadius: 18, style: .continuous).path(in: rect)
            : Capsule().path(in: rect)
    }

    func inset(by amount: CGFloat) -> CapsuleOrRounded {
        var shape = self
        shape.inset += amount
        return shape
    }
}

/// The question's actions: the nickname to try (the suggestion, ready for
/// Return) and Connect; Edit Network… for a lasting change; Disconnect;
/// and Not Now, which puts it off. The links go one per line at the
/// accessibility text sizes.
struct NickRequestActions: View {
    @Environment(UIState.self) private var uiState
    @Environment(\.dynamicTypeSize) private var typeSize
    let session: NetworkSession
    let request: IRCNickRequest
    /// Takes the keyboard (the Mac's sheet, while its tile is the active
    /// one): as it appears, and when this turns on.
    var focusesField = false
    /// Edit Network… on iPhone and iPad: the sheet goes first.
    var editNetwork: (() -> Void)?
    let putOff: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            NickRequestForm(session: session, request: request, isCompact: false, focusesField: focusesField)
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    editLink
                    disconnectLink
                    notNowLink
                }
            } else {
                HStack(spacing: 16) {
                    editLink
                    disconnectLink
                    Spacer(minLength: 0)
                    notNowLink
                }
            }
        }
    }

    private var editLink: some View {
        link("Edit Network…", hint: "To change \(session.displayName)'s nicknames for good") {
            if let editNetwork {
                editNetwork()
            } else {
                uiState.networkEditor = .existing(session.config.parentNetworkID ?? session.id)
            }
        }
    }

    private var disconnectLink: some View {
        link("Disconnect", hint: nil) { session.disconnect() }
    }

    private var notNowLink: some View {
        link("Not Now", hint: "Leaves \(session.displayName) waiting; the sidebar keeps saying it needs a nickname", action: putOff)
    }

    /// A link-like button: the room above and below takes a finger too, as
    /// tall as the row (`touchTargetInset`).
    private func link(_ title: String, hint: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .fixedSize()
                .touchTargetInset(13)
        }
        .buttonStyle(GuideLinkButtonStyle())
        .font(.ui(size: 12.5, weight: .medium))
        .touchTargetOutset(13)
        .frame(minHeight: Platform.isMac ? nil : 44)
        .accessibilityHint(hint ?? "")
    }
}

/// The question as a sheet over the console alone, on the Mac and a
/// full-screen iPad (`NoticePaneSheet`): the console dims, the sheet drops
/// from the top of it, and the sidebar and the rest of the window go on.
/// On the Mac its field takes the keyboard, but only in the active tile:
/// over a console in another tile it waits until that tile is made active
/// (a click, ⌘1–⌘6, ⌘[ ⌘]), so what you type stays where you're typing.
/// Return in it connects; Esc, ⌘. and the VoiceOver escape put the
/// question off (Not Now, the safe choice).
struct NickRequestPaneSheet: View {
    @Environment(UIState.self) private var uiState
    @Environment(\.tileContext) private var tileContext
    let session: NetworkSession
    let request: IRCNickRequest

    var body: some View {
        NoticePaneSheet(words: NickQuestion.words(session: session, request: request), safeChoice: putOff) {
            NickRequestActions(session: session, request: request, focusesField: Platform.isMac && tileContext.isActive, putOff: putOff)
        }
    }

    private func putOff() {
        uiState.putOffNickQuestion(session: session.id, request: request)
    }
}

#if os(iOS)
/// The question as a real sheet: on iPhone and in a narrow iPad window
/// (where the conversation is the screen), and at the accessibility text
/// sizes (a tall sheet, its words scrolling and its field, Connect and
/// links at its foot). A swipe down puts it off, as Not Now does.
struct NickRequestTouchSheet: View {
    @Environment(UIState.self) private var uiState
    let session: NetworkSession
    let request: IRCNickRequest

    var body: some View {
        NoticeTouchSheet(words: NickQuestion.words(session: session, request: request)) {
            NickRequestActions(session: session, request: request, editNetwork: editNetwork, putOff: putOff)
        }
    }

    private func putOff() {
        uiState.putOffNickQuestion(session: session.id, request: request)
    }

    /// The sheet goes, then the network's settings come.
    private func editNetwork() {
        putOff()
        let target = NetworkEditorTarget.existing(session.config.parentNetworkID ?? session.id)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            uiState.networkEditor = target
        }
    }
}
#endif

/// The nickname to try, with the suggestion ready, and Connect: Return in
/// the field does the same. A nickname that can't be one says why. At the
/// accessibility text sizes the field goes above a full-width Connect.
struct NickRequestForm: View {
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    let session: NetworkSession
    let request: IRCNickRequest
    var isCompact: Bool
    /// The field takes the keyboard as it appears, and again whenever this
    /// turns on (its tile made active).
    var focusesField = false
    @State private var text = ""
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        let stacks = typeSize.isAccessibilitySize
        let layout = stacks ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        VStack(alignment: .leading, spacing: 5) {
            layout {
                TextField("Nickname", text: $text, prompt: Text(request.suggestion).foregroundStyle(theme[ThemeKey.inputPlaceholder]))
                    .promptColor(request.suggestion, theme[ThemeKey.inputPlaceholder])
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
                    .buttonStyle(GuideProminentButtonStyle(fillsWidth: stacks))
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
        .task(id: focusesField) {
            guard focusesField else { return }
            // After the conversation's own focus request, which comes as
            // it's selected or its tile is made active.
            try? await Task.sleep(for: .milliseconds(150))
            // Not mid-word, when the question came as you typed in the
            // console: once you pause.
            while !Task.isCancelled, let wait = NickQuestion.typingWait(console: session.serverBuffer.id, uiState: uiState) {
                try? await Task.sleep(for: .seconds(wait))
            }
            guard !Task.isCancelled else { return }
            focused = true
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
