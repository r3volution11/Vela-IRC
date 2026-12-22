// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaFoundation
import VelaStore
import VelaTheme

// Choose a Nickname: the first launch's page, Set Up Vela's first, and
// the welcome screen's. A nickname, with a line of chat to show how it
// reads, backups tried in order when it's taken, and behind Advanced the
// username and real name. Continue saves them as Your Nickname (Settings
// → Networks, `identity.*`). Nobody has to go through it: on the first
// launch the bar beside Continue has Skip, Set Up a Bouncer… and Add a
// Network… (`NickPageExit`).

/// What Choose a Nickname holds while it's open: kept in `UIState`, so a
/// new text size (which builds the page again) loses nothing typed.
@MainActor
@Observable
final class NickPageModel {
    var nick: String
    var backups: [String]
    var username: String
    var realName: String
    var showsAdvanced = false
    /// Continue was tried with something wrong: the empty nickname says so
    /// too.
    var attempted = false

    static let maxBackups = 3

    init(identity: YourIdentity, prefill: String) {
        nick = identity.hasNick ? identity.nick : prefill
        backups = identity.alternateNicks.isEmpty ? [""] : Array(identity.alternateNicks.prefix(Self.maxBackups))
        username = identity.username
        realName = identity.realName
        showsAdvanced = !identity.username.isEmpty || !identity.realName.isEmpty
    }

    /// The nickname to start with: on the Mac, your short user name, as the
    /// network editor has it; on iPhone and iPad, none (they'd all be
    /// "mobile"), with a placeholder. Never your account's in demo mode.
    static func prefill(isDemo: Bool) -> String {
        #if os(macOS)
        isDemo ? "" : NetworkDraft.defaultNick
        #else
        ""
        #endif
    }

    var trimmedNick: String { nick.trimmingCharacters(in: .whitespaces) }

    /// What's wrong with the nickname, in words: as you type, and once
    /// Continue was tried, that there's none.
    var nickProblem: String? {
        if trimmedNick.isEmpty { return attempted ? "Choose a nickname, or Skip." : nil }
        return Nickname.problem(trimmedNick)
    }

    /// What's wrong with backup `index`, if anything.
    func backupProblem(_ index: Int) -> String? {
        guard backups.indices.contains(index) else { return nil }
        return Self.problem(ofBackup: backups[index], nick: trimmedNick, others: Array(backups[..<index]))
    }

    static func problem(ofBackup backup: String, nick: String, others: [String]) -> String? {
        let backup = backup.trimmingCharacters(in: .whitespaces)
        guard !backup.isEmpty else { return nil }
        if let problem = Nickname.problem(backup) { return problem }
        if backup.caseInsensitiveCompare(nick) == .orderedSame { return "That's your nickname already." }
        if others.contains(where: { $0.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(backup) == .orderedSame }) {
            return "That's a backup already."
        }
        return nil
    }

    /// Every problem, in the order the fields come.
    var problems: [String] {
        ([nickProblem] + backups.indices.map(backupProblem)).compactMap { $0 }
    }

    var canAddBackup: Bool { backups.count < Self.maxBackups }

    func addBackup() {
        guard canAddBackup else { return }
        backups.append("")
    }

    func removeBackup(at index: Int) {
        guard backups.indices.contains(index) else { return }
        backups.remove(at: index)
        if backups.isEmpty { backups = [""] }
    }

    /// Continue: saves Your Nickname and returns true, or marks what's
    /// wrong (and says so to VoiceOver) and returns false.
    func commit(to settings: SettingsStore) -> Bool {
        attempted = true
        if let first = problems.first {
            StatusAnnouncement.post(first)
            return false
        }
        YourIdentity(nick: trimmedNick, alternateNicks: backups, username: username, realName: realName).save(to: settings)
        return true
    }

    /// Demo mode's `--nick-filled`.
    func fillForDemo() {
        nick = "doug"
        backups = ["dougie", "dg"]
        realName = "Doug C. Hardester"
    }
}

/// The ways straight past Choose a Nickname on the first launch, beside
/// Continue: each closes the guide (it doesn't start by itself again) and
/// saves nothing from the page.
enum NickPageExit: CaseIterable {
    /// Vela as it is: the welcome screen, and the empty sidebar's card.
    case skip
    /// Add Network on its bouncer path (iPhone and iPad: the chooser's
    /// Through a Bouncer, with Back to the chooser).
    case bouncer
    /// Add Network on its direct path (iPhone and iPad: past the chooser).
    case network

    var title: String {
        switch self {
        case .skip: "Skip"
        case .bouncer: "Set Up a Bouncer…"
        case .network: "Add a Network…"
        }
    }

    var hint: String {
        switch self {
        case .skip: "Goes on without a nickname. Choose one on the welcome screen or in Settings whenever you like."
        case .bouncer: "Connects to your bouncer, which may set your nickname itself."
        case .network: "Connects to a network you know, with its own address and nickname."
        }
    }

    @MainActor
    func take(app: AppModel, uiState: UIState) {
        app.setupGuide.skip()
        switch self {
        case .skip: break
        case .bouncer: uiState.networkEditor = .newBouncer
        case .network: uiState.networkEditor = .newDirect
        }
    }
}

/// Choose a Nickname: the welcome scene as its band, the nickname with a
/// line of chat showing it, the backups, and Advanced.
struct YourNickPage: View {
    @Environment(AppModel.self) private var app
    @Environment(\.theme) private var theme
    @CompactWidth private var isCompactWidth
    @Environment(\.reducesMotion) private var reduceMotion
    @Bindable var model: NickPageModel
    let titleFocus: AccessibilityFocusState<Bool>.Binding
    /// Return in the last field: Continue.
    let onContinue: () -> Void
    /// More of the page below what shows: its foot fades into the bar.
    @State private var hasMoreBelow = false

    private static let endID = "yourNickname.end"

    var body: some View {
        let guide = app.setupGuide
        let margin: CGFloat = isCompactWidth ? 16 : 32
        VStack(spacing: 0) {
            GuideSceneBand(
                title: SetupGuideStep.nick.title,
                spokenTitle: SetupGuideStep.nick.spokenTitle(guide: guide),
                height: isCompactWidth ? 118 : 150,
                titleSize: isCompactWidth ? 28 : 32,
                sceneOffset: 0.24,
                focus: titleFocus
            ) {
                // The first launch has Skip in the bar instead.
                if guide.flow != .firstLaunch { GuideSkipButton(style: .capsule) }
            }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 20) {
                        Text(SetupGuideStep.nick.subtitle)
                            .font(.ui(size: 15))
                            .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: 520)
                        NickFields(model: model, onContinue: onContinue)
                        Color.clear.frame(height: 1).id(Self.endID)
                    }
                    .frame(maxWidth: 560)
                    .padding(.horizontal, margin)
                    .padding(.top, 4)
                    .padding(.bottom, 32)
                    .frame(maxWidth: .infinity)
                }
                .scrollBounceBehavior(.basedOnSize)
                #if os(iOS)
                .scrollDismissesKeyboard(.interactively)
                #endif
                // Clear of the bar at the very end, fading into it until then.
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y + geometry.containerSize.height < geometry.contentSize.height - 2
                } action: { _, more in
                    hasMoreBelow = more
                }
                .mask { GuideBottomFade(isOn: hasMoreBelow) }
                // Advanced opened: its fields in view.
                .onChange(of: model.showsAdvanced) { _, shows in
                    guard shows else { return }
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(80))
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { scroll.scrollTo(Self.endID, anchor: .bottom) }
                    }
                }
                .task {
                    // Demo mode's --nick-advanced: shown open, in view.
                    guard model.showsAdvanced, ProcessInfo.processInfo.arguments.contains("--nick-advanced") else { return }
                    try? await Task.sleep(for: .milliseconds(400))
                    scroll.scrollTo(Self.endID, anchor: .bottom)
                }
            }
        }
        .devTag("Choose a Nickname", tokens: [ThemeKey.chatBackground])
    }
}

/// The nickname, the backups and, behind Advanced, the username and real
/// name. Return goes to the next field, and from the last, Continue; Tab
/// moves between them.
struct NickFields: View {
    enum Field: Hashable {
        case nick
        case backup(Int)
        case username
        case realName
    }

    @Environment(\.theme) private var theme
    @Environment(\.reducesMotion) private var reduceMotion
    @Bindable var model: NickPageModel
    let onContinue: () -> Void
    @FocusState private var focus: Field?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                NickField(
                    label: "Nickname",
                    placeholder: "Choose a nickname",
                    text: $model.nick,
                    problem: model.nickProblem,
                    isLarge: true,
                    focus: $focus, field: .nick,
                    submitLabel: .next
                ) { advance(from: .nick) }
                NickChatPreview(nick: model.trimmedNick)
            }
            VStack(alignment: .leading, spacing: 8) {
                GuideSectionTitle(title: "Backups", detail: "Tried in order when your nickname is taken. When they're taken too, Vela asks.")
                backupFields
            }
            advanced
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: model.backups.count)
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: model.showsAdvanced)
        .onAppear {
            #if os(macOS)
            // The Mac's keyboard starts in the nickname; iPhone and iPad wait
            // for a tap, keeping the page in view.
            if model.trimmedNick.isEmpty { focus = .nick }
            #endif
            // Demo mode's --nick-focus: the nickname with the keyboard up.
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("--demo"), arguments.contains("--nick-focus") { focus = .nick }
        }
    }

    // MARK: Backups

    private var backupFields: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(model.backups.indices, id: \.self) { index in
                HStack(alignment: .top, spacing: 8) {
                    NickField(
                        label: "Backup \(index + 1)",
                        placeholder: index == 0 ? "A second choice" : "Another",
                        text: Binding(get: { model.backups.indices.contains(index) ? model.backups[index] : "" },
                                      set: { if model.backups.indices.contains(index) { model.backups[index] = $0 } }),
                        problem: model.backupProblem(index),
                        focus: $focus, field: .backup(index),
                        submitLabel: .next
                    ) { advance(from: .backup(index)) }
                    if model.backups.count > 1 {
                        Button {
                            model.removeBackup(at: index)
                        } label: {
                            Image(systemName: "minus.circle")
                                .font(.ui(size: 15, weight: .medium))
                                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                                .frame(width: Platform.isMac ? 28 : 44, height: Platform.isMac ? 34 : 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Remove Backup \(index + 1)")
                        .accessibilityLabel("Remove Backup \(index + 1)")
                    }
                }
                .transition(.opacity)
            }
            if model.canAddBackup {
                Button {
                    model.addBackup()
                    focus = .backup(model.backups.count - 1)
                } label: {
                    Label("Add Another", systemImage: "plus")
                        .font(.ui(size: 13, weight: .medium))
                        .frame(minHeight: Platform.isMac ? nil : 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(GuideLinkButtonStyle())
                .accessibilityHint("Adds a field for another backup nickname, up to three.")
            }
        }
    }

    // MARK: Advanced

    private var advanced: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                model.showsAdvanced.toggle()
            } label: {
                HStack(spacing: 6) {
                    Text("Advanced")
                    Image(systemName: "chevron.right")
                        .font(.ui(size: 10, weight: .semibold))
                        .rotationEffect(.degrees(model.showsAdvanced ? 90 : 0))
                }
                .font(.ui(size: 12.5, weight: .medium))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .frame(minHeight: Platform.isMac ? nil : 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Advanced")
            .accessibilityValue(model.showsAdvanced ? "Expanded" : "Collapsed")
            .accessibilityHint("Your username and real name.")
            if model.showsAdvanced {
                VStack(alignment: .leading, spacing: 10) {
                    NickField(
                        label: "Username",
                        placeholder: model.trimmedNick.isEmpty ? "Made from your nickname" : IRCUsername.derived(from: model.trimmedNick),
                        text: $model.username,
                        focus: $focus, field: .username,
                        submitLabel: .next
                    ) { advance(from: .username) }
                    NickField(
                        label: "Real Name",
                        placeholder: model.trimmedNick.isEmpty ? "Your nickname" : model.trimmedNick,
                        text: $model.realName,
                        focus: $focus, field: .realName,
                        submitLabel: .done,
                        capitalizes: true
                    ) { advance(from: .realName) }
                    GuideFootnote("Most people never change these. Networks show your real name when someone looks you up (/whois), so it needn't be your real one.")
                }
                .transition(.opacity)
            }
        }
    }

    // MARK: Return

    /// Return in `field`: the next field, or from the last, Continue.
    private func advance(from field: Field) {
        let order: [Field] = [.nick] + model.backups.indices.map { .backup($0) }
            + (model.showsAdvanced ? [.username, .realName] : [])
        guard let index = order.firstIndex(of: field), index + 1 < order.count else {
            onContinue()
            return
        }
        focus = order[index + 1]
    }
}

/// The username a nickname gives, as networks are sent it: what the
/// placeholder shows.
enum IRCUsername {
    static func derived(from nick: String) -> String {
        let name = String(nick.unicodeScalars.filter { $0.isASCII && CharacterSet.alphanumerics.contains($0) }.prefix(10).map(Character.init)).lowercased()
        return name.isEmpty ? "vela" : name
    }
}

/// One of Choose a Nickname's fields: its label above it, and what's wrong
/// with it under it, in words.
struct NickField: View {
    @Environment(\.theme) private var theme
    let label: String
    let placeholder: String
    @Binding var text: String
    var problem: String?
    var isLarge = false
    let focus: FocusState<NickFields.Field?>.Binding
    let field: NickFields.Field
    var submitLabel: SubmitLabel = .next
    var capitalizes = false
    let onSubmit: () -> Void

    var body: some View {
        let isFocused = focus.wrappedValue == field
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.ui(size: 12, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                .accessibilityHidden(true)
            TextField(label, text: $text, prompt: Text(placeholder).foregroundStyle(theme[ThemeKey.inputPlaceholder]))
                .promptColor(placeholder, theme[ThemeKey.inputPlaceholder])
                .textFieldStyle(.plain)
                .font(.ui(size: isLarge ? 18 : 15, weight: isLarge ? .medium : .regular))
                .foregroundStyle(theme[ThemeKey.inputForeground])
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(capitalizes ? .words : .never)
                .submitLabel(submitLabel)
                #endif
                .focused(focus, equals: field)
                .onSubmit(onSubmit)
                .padding(.horizontal, 12)
                .padding(.vertical, isLarge ? 10 : 7)
                .frame(minHeight: Platform.isMac ? (isLarge ? 40 : 32) : 44)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme[ThemeKey.inputBackground]))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(problem != nil ? theme[ThemeKey.statusError] : (isFocused ? theme[ThemeKey.inputFocusBorder] : theme[ThemeKey.inputBorder]),
                                  lineWidth: isFocused || problem != nil ? 2 : 1))
                .accessibilityLabel(label)
                .accessibilityValue(text.isEmpty ? "" : text)
                .accessibilityHint(problem ?? "")
                .devTag("Nickname field", tokens: [ThemeKey.inputBackground, ThemeKey.inputForeground, problem != nil ? ThemeKey.statusError : ThemeKey.inputBorder])
            if let problem {
                NickProblem(text: problem)
            }
        }
    }
}

/// What's wrong with a field, in words, with a symbol (never color alone).
struct NickProblem: View {
    @Environment(\.theme) private var theme
    let text: String

    var body: some View {
        Label(text, systemImage: "exclamationmark.circle.fill")
            .font(.ui(size: 12))
            .foregroundStyle(theme[ThemeKey.statusError])
            .fixedSize(horizontal: false, vertical: true)
            .transition(.opacity)
    }
}

/// Two lines of chat with your nickname in them, in its color, so you see
/// how it reads.
struct NickChatPreview: View {
    @Environment(\.theme) private var theme
    @Environment(\.chatStyle) private var style
    let nick: String

    var body: some View {
        let shown = nick.isEmpty ? "you" : nick
        VStack(alignment: .leading, spacing: 4) {
            line("alice", color: theme.nickColor(for: "alice").color, text: "welcome aboard, \(shown)!")
            line(shown, color: theme[ThemeKey.chatSelfNick], text: "thanks, glad to be here 👋")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme[ThemeKey.chatBackground]))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(theme[ThemeKey.settingsBorder]))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview: \(shown) in a conversation")
        // Read as text: on the Mac, an element with only a label has no role.
        .accessibilityAddTraits(.isStaticText)
        .devTag("Nickname preview", tokens: [ThemeKey.chatBackground, ThemeKey.chatSelfNick])
    }

    private func line(_ nick: String, color: Color, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(nick)
                .font(style.nickFont)
                .foregroundStyle(color)
                .lineLimit(1)
            Text(text)
                .font(style.bodyFont)
                .foregroundStyle(theme[ThemeKey.chatForeground])
                .lineLimit(2)
        }
    }
}
