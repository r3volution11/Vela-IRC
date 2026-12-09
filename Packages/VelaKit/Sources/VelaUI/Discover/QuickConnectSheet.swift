// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI
import VelaCore
import VelaStore
import VelaTheme

/// What Quick Connect says, exactly. Pure, so it's tested.
enum QuickConnectText {
    /// "Join #python on Libera.Chat".
    static func title(_ channel: DiscoveredChannel, on network: DiscoveryNetwork) -> String {
        "Join \(channel.name) on \(network.name)"
    }

    /// What the network is, from what Vela knows and erkstats.info said.
    static func about(_ network: DiscoveryNetwork) -> String {
        guard let people = network.people, people > 0 else { return "\(network.name) is an IRC network." }
        return "\(network.name) is an IRC network, with \(people == 1 ? "1 person" : "\(people.formatted()) people") on it now."
    }

    /// How Vela connects: directly, and how securely.
    static func connection(_ network: DiscoveryNetwork) -> String {
        if network.tls, KnownNetworks.network(matching: network)?.allowsInvalidCertificates == true {
            return "Vela connects to it directly: to \(network.host), on port \(network.port), encrypted with TLS. \(network.name)'s certificate is self-signed, so Vela can't verify it's really \(network.name)."
        }
        if network.tls {
            return "Vela connects to it directly and securely: to \(network.host), on port \(network.port), encrypted with TLS."
        }
        return "Vela connects to it directly: to \(network.host), on port \(network.port). This network doesn't offer encryption, so what you send can be read on the way."
    }

    static func nickExplanation(_ network: DiscoveryNetwork) -> String {
        "What people on \(network.name) see you as. You can change it later in Settings → Networks."
    }

    /// The tip about keeping your nickname, when Vela knows something to
    /// say: the network's own advice, or, for a network it doesn't know
    /// but has a website for, where to look.
    static func registrationTip(known: KnownNetwork?, network: DiscoveryNetwork) -> String? {
        if let known {
            return known.registration?.summary ?? known.noRegistration
        }
        guard network.website != nil else { return nil }
        return "Most networks let you register your nickname with NickServ, so it stays yours. \(network.name)'s website says how."
    }

    /// "Questions? Ask in #libera once you're in."
    static func help(_ channel: String) -> String {
        "Questions? Ask in \(channel) once you're in."
    }

    static func progress(_ step: ChannelDiscovery.JoinStep, channel: String, network: String) -> String {
        switch step {
        case .connecting: "Connecting to \(network)…"
        case .joining: "Joining \(channel)…"
        }
    }

    /// What VoiceOver hears once you're in.
    static func joined(_ channel: String, network: String) -> String {
        "Joined \(channel) on \(network)"
    }
}

/// Quick Connect: joining a channel on a network you haven't added, from
/// the welcome screen, Discover, Find Channels or a channel's menu. It
/// says what the network is and how Vela connects, asks for a nickname,
/// and offers a bouncer instead. Connect and Join adds the network and
/// shows each step here; once you're in, the channel opens and this goes.
/// When it doesn't work, it says why and how to fix it, and the network
/// stays added.
struct QuickConnectSheet: View {
    enum Phase: Equatable {
        case ready
        case working(ChannelDiscovery.JoinStep)
        case failed(DiscoveryError)
    }

    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.reducesMotion) private var reducesMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let channel: DiscoveredChannel

    @State private var nick: String
    @State private var phase: Phase
    /// The network this sheet added, once joining it didn't work.
    @State private var addedNetwork: UUID?
    /// The networks there were before Connect and Join, to tell the one
    /// it adds.
    @State private var networksBefore: Set<UUID> = []
    @State private var task: Task<Void, Never>?
    @FocusState private var nickFocused: Bool

    /// - Parameters:
    ///   - nick: What the nickname starts as (your networks' usual one,
    ///     else one from your name).
    ///   - phase: Where it starts: ready to connect (tests show the
    ///     others).
    init(channel: DiscoveredChannel, nick: String? = nil, phase: Phase = .ready) {
        self.channel = channel
        _nick = State(initialValue: nick ?? "")
        _phase = State(initialValue: phase)
    }

    private var network: DiscoveryNetwork { app.discovery.networkToAdd(for: channel) }
    private var known: KnownNetwork? { KnownNetworks.network(matching: channel.network) }
    private var nickProblem: String? { NetworkDraft.nickProblem(nick) }
    private var isWorking: Bool { if case .working = phase { true } else { false } }

    var body: some View {
        let network = network
        VStack(spacing: 0) {
            #if os(iOS)
            // All of it scrolls but the buttons: at the largest text sizes
            // the title alone can fill the screen. There, the buttons
            // scroll too, stacked under the rest, rather than holding half
            // the screen.
            let buttonsScroll = dynamicTypeSize.isAccessibilitySize
            ScrollView {
                VStack(spacing: 0) {
                    header(network)
                    hairline
                    content(network)
                    if buttonsScroll {
                        hairline
                        footer(network)
                    }
                }
            }
            if !buttonsScroll {
                hairline
                footer(network)
            }
            #else
            header(network)
            hairline
            content(network)
            hairline
            footer(network)
            #endif
        }
        .presentationWidth(480)
        .sheetBackground(theme[ThemeKey.popoverBackground])
        .animation(reducesMotion ? nil : .easeInOut(duration: 0.2), value: phase)
        .onAppear {
            if nick.isEmpty { nick = app.discovery.preferredNick ?? NetworkDraft.defaultNick }
            if addedNetwork == nil, case .failed = phase { addedNetwork = app.discovery.session(for: network)?.id }
        }
        .onDisappear { task?.cancel() }
        // While it connects, a swipe doesn't close it: Cancel (or Esc)
        // stops it first.
        .interactiveDismissDisabled(isWorking)
        .accessibilityElement(children: .contain)
    }

    // MARK: Parts

    private var hairline: some View {
        Rectangle()
            .fill(theme[ThemeKey.popoverBorder])
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    private func header(_ network: DiscoveryNetwork) -> some View {
        HStack(alignment: .top, spacing: 12) {
            // At the largest text sizes the title needs the room.
            if !dynamicTypeSize.isAccessibilitySize {
                ChannelTile(name: channel.name, size: 40)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(QuickConnectText.title(channel, on: network))
                    .font(.ui(size: 16, weight: .bold))
                    .foregroundStyle(theme[ThemeKey.popoverForeground])
                    .fixedSize(horizontal: false, vertical: true)
                if !channel.topic.isEmpty {
                    Text(channel.topic)
                        .font(.ui(size: 12))
                        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                        .lineLimit(2, largeText: 6)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        // One heading, the title then the topic, holding the channel's
        // tile too (decoration), as a card in Discover does.
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func content(_ network: DiscoveryNetwork) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            switch phase {
            case .ready:
                aboutNetwork(network)
                nickField(network)
                tip(network)
            case .working(let step):
                progress(step, network: network)
            case .failed(let error):
                failure(error)
                if error.fix == .chooseNick { nickField(network) }
                if error.fix == .registerNick { tip(network) }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func aboutNetwork(_ network: DiscoveryNetwork) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(QuickConnectText.about(network))
                .font(.ui(size: 13))
                .foregroundStyle(theme[ThemeKey.popoverForeground])
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: network.tls ? "lock.fill" : "lock.open")
                    .font(.ui(size: 12))
                    .foregroundStyle(theme[ThemeKey.accentText])
                    .accessibilityHidden(true)
                Text(QuickConnectText.connection(network))
                    .font(.ui(size: 12.5))
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            if let website = network.website {
                websiteLink(website, network: network)
            }
        }
    }

    private func websiteLink(_ website: URL, network: DiscoveryNetwork) -> some View {
        SettingsLinkButton("\(network.name)'s Website", systemImage: "arrow.up.right.square") {
            openURL(website)
        }
        .accessibilityAddTraits(.isLink)
        .accessibilityHint("Opens \(website.host() ?? website.absoluteString) in your browser")
    }

    private func nickField(_ network: DiscoveryNetwork) -> some View {
        // Every line here is read as it shows (text on screen that VoiceOver
        // can't reach fails Apple's audit): the label, the field, then what
        // it's for or what's wrong with it.
        VStack(alignment: .leading, spacing: 6) {
            Text("Nickname")
                .font(.ui(size: 12.5, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.popoverForeground])
            TextField("Nickname", text: $nick, prompt: Text("Nickname").foregroundStyle(theme[ThemeKey.inputPlaceholder]))
                .textFieldStyle(.plain)
                .font(.ui(size: 14))
                .foregroundStyle(theme[ThemeKey.inputForeground])
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .submitLabel(.join)
                #endif
                .focused($nickFocused)
                .onSubmit(connect)
                .padding(.horizontal, 10)
                .padding(.vertical, Platform.isMac ? 6 : 10)
                .background(theme[ThemeKey.inputBackground], in: RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(nickFocused ? theme[ThemeKey.inputFocusBorder] : theme[ThemeKey.inputBorder], lineWidth: nickFocused ? 2 : 1)
                }
                .accessibilityLabel("Nickname")
                .accessibilityIdentifier("quickConnectNick")
            if let nickProblem {
                // An icon as well as the color: never by color alone.
                Label(nickProblem, systemImage: "exclamationmark.circle.fill")
                    .font(.ui(size: 12))
                    .foregroundStyle(theme[ThemeKey.chatError])
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(QuickConnectText.nickExplanation(network))
                    .font(.ui(size: 12))
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func tip(_ network: DiscoveryNetwork) -> some View {
        let known = known
        if let tip = QuickConnectText.registrationTip(known: known, network: network) {
            VStack(alignment: .leading, spacing: 8) {
                // Read as "Tip, Register your…": the words as they show.
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "lightbulb")
                        .font(.ui(size: 12))
                        .foregroundStyle(theme[ThemeKey.accentText])
                        .accessibilityLabel("Tip")
                    Text(tip)
                        .font(.ui(size: 12.5))
                        .foregroundStyle(theme[ThemeKey.popoverForeground])
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                if let command = known?.registration?.command {
                    Text(command)
                        .font(.ui(size: 12, design: .monospaced))
                        .foregroundStyle(theme[ThemeKey.popoverForeground])
                        .fixedSize(horizontal: false, vertical: true)
                        #if os(macOS)
                        // To copy. (On iPhone and iPad selectable text
                        // isn't read as text by Apple's audit.)
                        .textSelection(.enabled)
                        #endif
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(theme[ThemeKey.inputBackground], in: RoundedRectangle(cornerRadius: 6))
                }
                if let help = known?.helpChannel {
                    Text(QuickConnectText.help(help))
                        .font(.ui(size: 12))
                        .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let guide = known?.registration?.guide {
                    SettingsLinkButton("\(network.name)'s Guide", systemImage: "arrow.up.right.square") { openURL(guide) }
                        .accessibilityAddTraits(.isLink)
                        .accessibilityHint("Opens it in your browser")
                } else if known == nil, let website = network.website {
                    websiteLink(website, network: network)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme[ThemeKey.accent].opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(theme[ThemeKey.popoverBorder], lineWidth: 1))
        }
    }

    private func progress(_ step: ChannelDiscovery.JoinStep, network: DiscoveryNetwork) -> some View {
        HStack(spacing: 12) {
            ProgressView().controlSize(.small)
            Text(QuickConnectText.progress(step, channel: channel.name, network: network.name))
                .font(.ui(size: 13.5, weight: .medium))
                .foregroundStyle(theme[ThemeKey.popoverForeground])
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("quickConnectProgress")
    }

    private func failure(_ error: DiscoveryError) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.ui(size: 15))
                .foregroundStyle(theme[ThemeKey.chatError])
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(error.errorDescription ?? "Joining didn't work.")
                    .font(.ui(size: 13.5, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.popoverForeground])
                    .fixedSize(horizontal: false, vertical: true)
                if let fix = error.recoverySuggestion {
                    Text(fix)
                        .font(.ui(size: 12.5))
                        .foregroundStyle(theme[ThemeKey.popoverForeground])
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("\(network.name) stays in your networks, to try again or change later.")
                    .font(.ui(size: 12))
                    .foregroundStyle(theme[ThemeKey.chatSecondaryForeground])
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("quickConnectProblem")
    }

    // MARK: Buttons

    private func footer(_ network: DiscoveryNetwork) -> some View {
        // In one row where they fit; else the main two, then the rest; at
        // the largest text sizes one to a line, their titles wrapping
        // rather than cut off.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                leadingButtons(network)
                Spacer(minLength: 12)
                trailingButtons
            }
            VStack(alignment: .trailing, spacing: 10) {
                HStack(spacing: 10) { trailingButtons }
                HStack(spacing: 10) { leadingButtons(network) }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            VStack(alignment: .trailing, spacing: 10) {
                trailingButtons
                leadingButtons(network)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private func leadingButtons(_ network: DiscoveryNetwork) -> some View {
        switch phase {
        case .ready:
            Button("Use a Bouncer Instead…", action: useBouncer)
                .buttonStyle(ThemedButtonStyle())
                .accessibilityHint("Closes this and opens the form for a bouncer, which stays in your channels while Vela is closed.")
        case .working:
            EmptyView()
        case .failed:
            if addedNetwork != nil {
                Button("Edit Network…", action: editNetwork)
                    .buttonStyle(ThemedButtonStyle())
            }
            if let website = network.website {
                Button("Open Website") { openURL(website) }
                    .buttonStyle(ThemedButtonStyle())
                    .accessibilityLabel("Open \(network.name)'s Website")
            }
        }
    }

    /// Cancel or Close, and the main action: several views, for the footer
    /// to lay out in a row or a column.
    @ViewBuilder
    private var trailingButtons: some View {
        switch phase {
        case .ready:
            Button("Cancel") { dismiss() }
                .buttonStyle(ThemedButtonStyle())
                .keyboardShortcut(.cancelAction)
            Button("Connect and Join", action: connect)
                .buttonStyle(ThemedButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
                .disabled(nickProblem != nil)
        case .working:
            Button("Cancel", action: cancel)
                .buttonStyle(ThemedButtonStyle())
                .keyboardShortcut(.cancelAction)
                .accessibilityHint("Stops connecting, and takes the network away again.")
        case .failed(let error):
            Button("Close", action: close)
                .buttonStyle(ThemedButtonStyle())
                .keyboardShortcut(.cancelAction)
                .accessibilityHint("The network stays in your networks.")
            Button("Try Again", action: connect)
                .buttonStyle(ThemedButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
                .disabled(error.fix == .chooseNick && nickProblem != nil)
        }
    }

    // MARK: Actions

    /// The network Connect and Join added: the channel's, and new since.
    private var newlyAddedNetwork: UUID? {
        guard let session = app.discovery.session(for: network), !networksBefore.contains(session.id) else { return nil }
        return session.id
    }

    private func connect() {
        guard !isWorking, nickProblem == nil else { return }
        let channel = channel
        let nick = nick.trimmingCharacters(in: .whitespaces)
        let networkName = network.name
        let retrying = addedNetwork
        if retrying == nil { networksBefore = Set(app.sessions.map(\.id)) }
        phase = .working(.connecting)
        task = Task {
            let report: (ChannelDiscovery.JoinStep) -> Void = { step in
                phase = .working(step)
                StatusAnnouncement.post(QuickConnectText.progress(step, channel: channel.name, network: networkName))
            }
            do {
                let buffer = if let retrying {
                    try await app.discovery.retryJoin(channel, on: retrying, nick: nick, progress: report)
                } else {
                    try await app.discovery.join(channel, nick: nick, progress: report)
                }
                StatusAnnouncement.post(QuickConnectText.joined(buffer.name, network: networkName))
                uiState.showsDiscover = false
                dismiss()
            } catch is CancellationError {
                // Cancel: handled there.
            } catch {
                guard !Task.isCancelled else { return }
                addedNetwork = addedNetwork ?? newlyAddedNetwork
                let problem = error as? DiscoveryError
                    ?? .refused(channel: channel.name, network: networkName, reason: error.localizedDescription)
                phase = .failed(problem)
                StatusAnnouncement.post([problem.errorDescription, problem.recoverySuggestion].compactMap { $0 }.joined(separator: " "))
            }
        }
    }

    /// Stops connecting. A network this sheet just added goes again: you
    /// changed your mind before it was any use.
    private func cancel() {
        task?.cancel()
        task = nil
        // Only on the first try: after Try Again it had stayed already.
        if addedNetwork == nil, let id = newlyAddedNetwork, !app.isDemo {
            app.removeNetwork(id: id)
        }
        dismiss()
    }

    /// The network stays; its console opens, where the server's own words
    /// are.
    private func close() {
        if let id = addedNetwork, let session = app.session(for: id) {
            app.select(session.serverBuffer)
            uiState.showsDiscover = false
        }
        dismiss()
    }

    private func useBouncer() {
        open(.newBouncer)
    }

    private func editNetwork() {
        guard let id = addedNetwork else { return }
        open(.existing(id))
    }

    /// Closes this (and Find Channels, if it's over it), then opens the
    /// network editor, which comes from the window once they've gone.
    private func open(_ target: NetworkEditorTarget) {
        dismiss()
        uiState.joinChannelNetwork = nil
        #if os(iOS)
        uiState.channelList = nil
        #endif
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            uiState.networkEditor = target
        }
    }
}
