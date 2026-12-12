// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import Security
import SwiftUI
import UniformTypeIdentifiers
import VelaCore
import VelaIRC
import VelaStore
import VelaTheme

/// Add or edit a network. Presented as a sheet from the main window and
/// from Settings → Networks. Config goes to networks.json; passwords,
/// channel keys and certificates go to the Keychain.
struct NetworkEditorView: View {
    let target: NetworkEditorTarget

    @Environment(AppModel.self) private var app
    /// On an iPhone's width: labels above fields, and fields that sit side
    /// by side on the Mac one under the other.
    @CompactWidth private var isCompactWidth
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss

    @State private var draft = NetworkDraft()
    @State private var original: NetworkConfig?
    @State private var originalSecrets = NetworkSecrets()
    @State private var parentName: String?
    @State private var isLoaded = false
    @State private var showsProblems = false

    @State private var identities: [CertificateIdentity] = []
    @State private var pendingCertificate: URL?
    #if os(iOS)
    @State private var isPickingCertificate = false
    #endif
    @State private var certificatePassword = ""
    @State private var certificateError: String?

    /// Back to the chooser it came from (iPhone and iPad, `AddNetworkChooser`).
    var onBack: (() -> Void)?
    /// A new bouncer's short form shows everything once asked.
    @State private var showsAllSettings = false

    init(target: NetworkEditorTarget, onBack: (() -> Void)? = nil) {
        self.target = target
        self.onBack = onBack
    }

    /// The short form for a new bouncer: what soju or ZNC needs, and nothing
    /// else, until Show All Settings.
    private var isShortBouncerForm: Bool { target == .newBouncer && !showsAllSettings }

    private struct CertificateIdentity: Identifiable, Hashable {
        let label: String
        let ref: Data
        var id: Data { ref }
    }

    var body: some View {
        let problems = showsProblems ? draft.problems : [:]
        VStack(spacing: 0) {
            header
            SettingsHairline()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if draft.isBouncerChild {
                        SettingsCallout(
                            .info,
                            "Provided by \(parentName ?? "your bouncer")",
                            message: "This network comes from your soju bouncer. It connects with the bouncer's server, identity and login; edit the bouncer to change those."
                        )
                        SettingsSection("General") {
                            field("Name") {
                                ThemedTextField("Network name", text: $draft.name, accessibilityName: "Network name")
                            }
                        }
                        hiddenChannelsSection
                    } else if isShortBouncerForm {
                        bouncerSetupSections(problems)
                    } else {
                        serverSection(problems)
                        identitySection(problems)
                        authenticationSection(problems)
                        bouncerSection
                        channelsSection
                        hiddenChannelsSection
                    }
                    if !isShortBouncerForm {
                        performSection
                        listsSection
                        SettingsSection("Connection") {
                            SettingsToggle("Connect automatically", detail: "Connect when Vela opens.", isOn: $draft.autoConnect)
                        }
                    }
                }
                .padding(20)
            }
            SettingsHairline()
            footer(problems: draft.problems)
        }
        .presentationWidth(560)
        #if os(macOS)
        .frame(minHeight: 480, idealHeight: 640, maxHeight: 1000)
        #endif
        .sheetBackground(theme[ThemeKey.settingsBackground])
        .onAppear(perform: load)
        // The port keeps digits only, whatever's typed or pasted. (After the
        // change, not in the binding: a text field keeps showing what was
        // typed when its binding alters it on the way in.)
        .onChange(of: draft.port) { _, port in
            let digits = NetworkDraft.portText(port)
            if digits != port { draft.port = digits }
        }
        .task(id: draft.authentication) {
            if draft.authentication == .saslExternal, identities.isEmpty { reloadIdentities() }
        }
    }

    // MARK: Header & footer

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: draft.bouncer == .none ? "network" : "server.rack")
                .font(.ui(size: 18, weight: .medium))
                .foregroundStyle(theme[ThemeKey.accentForeground])
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme[ThemeKey.accent]))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.ui(size: 16, weight: .bold))
                    .foregroundStyle(theme[ThemeKey.settingsForeground])
                    .accessibilityAddTraits(.isHeader)
                Text("Settings are saved to networks.json; passwords, channel keys and certificates go to your Keychain.")
                    .font(.ui(size: 11.5))
                    .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if !draft.isBouncerChild, target != .newBouncer {
                Menu {
                    ForEach(NetworkDraft.presets) { preset in
                        Button("\(preset.name) — \(preset.host)") { draft.apply(preset) }
                    }
                    Divider()
                    Button("Custom") { draft.apply(nil) }
                } label: {
                    Label("Presets", systemImage: "list.bullet")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .tint(theme[ThemeKey.accent])
                .help("Fill in a well-known network")
                .accessibilityLabel("Network presets")
            }
        }
        .padding(20)
    }

    private var title: String {
        switch target {
        case .new, .newDirect: "Add Network"
        case .newBouncer: "Connect a Bouncer"
        case .existing: "Edit “\(original?.name ?? draft.name)”"
        }
    }

    private func footer(problems: [NetworkDraft.Field: String]) -> some View {
        HStack(spacing: 10) {
            if showsProblems && !problems.isEmpty {
                Label("Fix the highlighted fields to save.", systemImage: "exclamationmark.circle.fill")
                    .font(.ui(size: 12))
                    .foregroundStyle(theme[ThemeKey.statusError])
            }
            if let onBack {
                Button {
                    onBack()
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .buttonStyle(ThemedButtonStyle())
            }
            Spacer()
            Button("Cancel") { dismiss() }
                .buttonStyle(ThemedButtonStyle())
                .keyboardShortcut(.cancelAction)
            Button(saveTitle, action: save)
                .buttonStyle(ThemedButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(theme[ThemeKey.settingsSidebarBackground])
    }

    private var saveTitle: String {
        switch target {
        case .new, .newDirect: "Add Network"
        case .newBouncer: "Add Bouncer"
        case .existing: "Save"
        }
    }

    // MARK: Sections

    /// A new bouncer's short form: which bouncer, where it is, and your
    /// login on it. Everything else has a sensible default, and Show All
    /// Settings opens the full form with what's filled in so far.
    @ViewBuilder
    private func bouncerSetupSections(_ problems: [NetworkDraft.Field: String]) -> some View {
        SettingsSection(
            "Bouncer",
            footer: draft.bouncer == .znc
                ? "ZNC uses one connection per network: add each one with its own username/network."
                : "soju lists your networks by itself: each appears under the bouncer with its own channels and history."
        ) {
            field("Type") {
                Picker("Bouncer type", selection: Binding(
                    get: { draft.bouncer == .znc ? BouncerKind.znc : .soju },
                    set: { draft.bouncer = $0 }
                )) {
                    Text("soju").tag(BouncerKind.soju)
                    Text("ZNC").tag(BouncerKind.znc)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
            field("Address", error: problems[.host]) {
                ThemedTextField("bouncer.example.net", text: $draft.host, monospaced: true, accessibilityName: "Bouncer address")
            }
            field("Port", error: problems[.port]) {
                ThemedTextField("6697", text: $draft.port, monospaced: true, keyboard: .number, accessibilityName: "Port")
                    .frame(maxWidth: 120, alignment: .leading)
            }
            SettingsToggle(
                "Use TLS",
                detail: draft.useTLS ? "Encrypts the connection to your bouncer." : "Messages and passwords are sent unencrypted.",
                isOn: Binding(get: { draft.useTLS }, set: { draft.useTLS = $0; draft.tlsChanged() })
            )
        }
        SettingsSection("Login") {
            field(
                "Username",
                hint: draft.bouncer == .znc
                    ? "Your ZNC username and the network, as username/network (for example doug/libera)."
                    : "Your soju username."
            ) {
                ThemedTextField(
                    draft.bouncer == .znc ? "username/network" : "username",
                    text: $draft.saslAccount,
                    monospaced: true,
                    accessibilityName: "Bouncer username"
                )
            }
            field("Password", error: problems[.saslPassword]) {
                ThemedTextField("Password", text: $draft.saslPassword, isSecure: true, accessibilityName: "Bouncer password")
            }
        }
        Button("Show All Settings") { showsAllSettings = true }
            .buttonStyle(.plain)
            .font(.ui(size: 13, weight: .medium))
            .foregroundStyle(theme[ThemeKey.accentText])
            .padding(.horizontal, 4)
    }

    private func serverSection(_ problems: [NetworkDraft.Field: String]) -> some View {
        SettingsSection("Server") {
            field("Name", hint: "Shown in the sidebar and tabs. Defaults to the address.") {
                ThemedTextField(draft.host.isEmpty ? "Libera.Chat" : draft.host, text: $draft.name, accessibilityName: "Network name")
            }
            if isCompactWidth {
                // Each its own row, so the address gets the whole width.
                field("Address", error: problems[.host]) {
                    ThemedTextField("irc.example.net", text: $draft.host, monospaced: true, accessibilityName: "Server address")
                }
                field("Port", error: problems[.port]) {
                    ThemedTextField("6697", text: $draft.port, monospaced: true, keyboard: .number, accessibilityName: "Port")
                        .frame(maxWidth: 120, alignment: .leading)
                }
            } else {
                field("Address", error: problems[.host]) {
                    HStack(spacing: 8) {
                        ThemedTextField("irc.example.net", text: $draft.host, monospaced: true, accessibilityName: "Server address")
                        Text("Port")
                            .font(.ui(size: 12.5))
                            .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                            .accessibilityHidden(true)
                        ThemedTextField("6697", text: $draft.port, monospaced: true, keyboard: .number, accessibilityName: "Port")
                            .frame(width: 70)
                    }
                }
                if let error = problems[.port] {
                    errorRow(error)
                }
            }
            SettingsToggle(
                "Use TLS",
                detail: draft.useTLS ? "Encrypts the connection. Almost every network supports it on port 6697." : "Messages and passwords are sent unencrypted.",
                isOn: Binding(
                    get: { draft.useTLS },
                    set: { draft.useTLS = $0; draft.tlsChanged() }
                )
            )
            if draft.useTLS {
                SettingsToggle(
                    "Allow invalid certificates",
                    detail: "Accept self-signed or expired certificates.",
                    isOn: $draft.allowInvalidCertificates
                )
                if draft.allowInvalidCertificates {
                    SettingsCallout(
                        .warning,
                        "Only for servers you trust",
                        message: "With certificate checks off, anyone between you and the server could read your messages and passwords without you noticing."
                    )
                    .padding(10)
                }
            }
        }
    }

    private func identitySection(_ problems: [NetworkDraft.Field: String]) -> some View {
        // Empty fields here mean Your Nickname's (Settings → Networks).
        let identity = app.identity
        let followsIdentity = identity.hasNick && draft.nick.trimmingCharacters(in: .whitespaces).isEmpty
        let shownNick = followsIdentity ? identity.nick : draft.nick
        return SettingsSection(
            "Identity",
            footer: identity.hasNick ? "Leave these empty to use Your Nickname (Settings → Networks), as a network you add does." : nil
        ) {
            field("Nickname", hint: followsIdentity ? "From Your Nickname in Settings → Networks." : nil, error: problems[.nick]) {
                ThemedTextField(identity.hasNick ? identity.nick : "Choose a nickname", text: $draft.nick, monospaced: true, accessibilityName: "Nickname")
            }
            field("Backups", hint: "Tried in order if your nickname is taken; when they're all taken too, Vela asks. Separate with commas.") {
                ThemedTextField(
                    followsIdentity && !identity.alternateNicks.isEmpty ? identity.alternateNicks.joined(separator: ", ") : "Backup nicknames",
                    text: $draft.alternateNicks, monospaced: true, accessibilityName: "Backup nicknames"
                )
            }
            field("Username", hint: "The ident part of your hostmask. Defaults to your nickname.") {
                ThemedTextField(
                    !identity.username.isEmpty ? identity.username : (shownNick.isEmpty ? "username" : shownNick),
                    text: $draft.username, monospaced: true, accessibilityName: "Username"
                )
            }
            field("Real name", hint: "Shown in WHOIS.") {
                ThemedTextField(
                    !identity.realName.isEmpty ? identity.realName : (shownNick.isEmpty ? "Your Name" : shownNick),
                    text: $draft.realname, accessibilityName: "Real name"
                )
            }
        }
    }

    private func authenticationSection(_ problems: [NetworkDraft.Field: String]) -> some View {
        SettingsSection("Authentication") {
            field("Method", hint: draft.authentication.explanation) {
                Picker("Authentication method", selection: $draft.authentication) {
                    ForEach(NetworkDraft.Authentication.allCases) { method in
                        Text(method.title).tag(method)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
            }
            switch draft.authentication {
            case .none:
                EmptyView()
            case .saslPlain:
                field("Account", hint: "Your services account name. Defaults to your nickname.") {
                    ThemedTextField(draft.nick.isEmpty ? "account" : draft.nick, text: $draft.saslAccount, monospaced: true, accessibilityName: "Account name")
                }
                field("Password", error: problems[.saslPassword]) {
                    ThemedTextField("Account password", text: $draft.saslPassword, isSecure: true, accessibilityName: "Account password")
                }
            case .saslExternal:
                certificateField(error: problems[.certificate])
                if !draft.useTLS {
                    errorRow("SASL EXTERNAL needs TLS. Turn on Use TLS above.")
                }
            case .serverPassword:
                EmptyView()
            }
            if draft.usesServerPassword {
                field("Server password", error: problems[.serverPassword]) {
                    ThemedTextField(
                        draft.bouncer == .znc ? "username/network:password" : "Server password",
                        text: $draft.serverPassword,
                        isSecure: true,
                        accessibilityName: "Server password"
                    )
                }
            }
        }
    }

    private func certificateField(error: String?) -> some View {
        field("Certificate", hint: "A certificate with its private key, from your Keychain or a .p12 file.", error: error ?? certificateError) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Picker("Client certificate", selection: $draft.certificateRef) {
                        Text("None").tag(Data?.none)
                        if let ref = draft.certificateRef, !identities.contains(where: { $0.ref == ref }) {
                            Text(identities.isEmpty ? "Saved certificate" : "Missing certificate").tag(Data?.some(ref))
                        }
                        ForEach(identities) { identity in
                            Text(identity.label).tag(Data?.some(identity.ref))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: 230)
                    #if os(macOS)
                    Button("Import .p12…", action: chooseCertificate)
                        .buttonStyle(ThemedButtonStyle())
                    #else
                    // From the Files app.
                    Button("Import .p12…") { isPickingCertificate = true }
                        .buttonStyle(ThemedButtonStyle())
                        .fileImporter(isPresented: $isPickingCertificate, allowedContentTypes: [.pkcs12]) { result in
                            certificatePicked(result)
                        }
                    #endif
                }
                if let pendingCertificate {
                    HStack(spacing: 8) {
                        ThemedTextField(
                            "Password for \(pendingCertificate.lastPathComponent)",
                            text: $certificatePassword,
                            isSecure: true,
                            accessibilityName: "Certificate file password",
                            onSubmit: importCertificate
                        )
                        Button("Import", action: importCertificate)
                            .buttonStyle(ThemedButtonStyle(prominent: true))
                        Button("Cancel") {
                            self.pendingCertificate = nil
                            certificatePassword = ""
                            certificateError = nil
                        }
                        .buttonStyle(ThemedButtonStyle())
                    }
                }
            }
        }
    }

    private var bouncerSection: some View {
        SettingsSection("Bouncer") {
            field("Type") {
                Picker("Bouncer type", selection: $draft.bouncer) {
                    Text("None").tag(BouncerKind.none)
                    Text("soju").tag(BouncerKind.soju)
                    Text("ZNC").tag(BouncerKind.znc)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
            switch draft.bouncer {
            case .none:
                EmptyView()
            case .soju:
                hintRow(
                    systemImage: "sparkles",
                    "soju lists your networks automatically: each appears under this connection with its own channels and history. Log in with SASL PLAIN using your soju username."
                )
            case .znc:
                hintRow(
                    systemImage: "info.circle",
                    "ZNC uses one connection per network. Log in as username/network (for example doug/libera) with SASL PLAIN, or with a server password of the form username/network:password."
                )
            }
        }
    }

    private var channelsSection: some View {
        SettingsSection(
            "Channels",
            footer: draft.bouncer == .none
                ? "Joined after connecting. Keys are stored in your Keychain."
                : "Your bouncer rejoins channels itself, so this list is only used when connecting directly."
        ) {
            ForEach($draft.channels) { $channel in
                // On an iPhone's width the key goes under the name.
                let fields = isCompactWidth
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                    : AnyLayout(HStackLayout(spacing: 8))
                HStack(spacing: 8) {
                    fields {
                        ThemedTextField("#channel", text: $channel.name, monospaced: true, accessibilityName: "Channel name")
                        ThemedTextField("Key (optional)", text: $channel.key, isSecure: true, accessibilityName: "Channel key for \(channel.name)")
                            .frame(width: isCompactWidth ? nil : 150)
                    }
                    Button {
                        draft.channels.removeAll { $0.id == channel.id }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.ui(size: 14))
                            .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                    }
                    .buttonStyle(.plain)
                    .help("Remove \(channel.name)")
                    .accessibilityLabel("Remove \(channel.name.isEmpty ? "channel" : channel.name)")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
            }
            HStack {
                Button {
                    draft.channels.append(NetworkDraft.Channel())
                } label: {
                    Label("Add Channel", systemImage: "plus")
                }
                .buttonStyle(ThemedButtonStyle())
                if draft.channels.isEmpty {
                    Text("No channels yet.")
                        .font(.ui(size: 12))
                        .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                }
                Spacer()
            }
            .padding(10)
        }
    }

    /// Detached bouncer channels taken out of the list (Hide Channel), each
    /// with Show and Join. They act at once, not on Save: the channel's
    /// already on the bouncer.
    @ViewBuilder
    private var hiddenChannelsSection: some View {
        if case .existing(let id) = target, let session = app.session(for: id), !session.hiddenChannels.isEmpty {
            SettingsSection(
                "Hidden Channels",
                footer: "Channels you left here and hid. \(session.bouncerName) is still in them and keeps their history. Show puts one back in the list; Join also joins it, to catch up."
            ) {
                ForEach(session.hiddenChannels) { hidden in
                    HStack(spacing: 8) {
                        Text(hidden.name)
                            .font(.ui(size: 13, design: .monospaced))
                            .foregroundStyle(theme[ThemeKey.settingsForeground])
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 8)
                        Button("Show") { app.show(hidden, selecting: false) }
                            .buttonStyle(ThemedButtonStyle())
                            .help("Put \(hidden.name) back in the list, still detached")
                            .accessibilityLabel("Show \(hidden.name)")
                        Button("Join") {
                            if let channel = app.show(hidden, selecting: false) { app.rejoin(channel) }
                        }
                        .buttonStyle(ThemedButtonStyle())
                        .disabled(!session.isConnected)
                        .help("Put \(hidden.name) back in the list and join it")
                        .accessibilityLabel("Join \(hidden.name)")
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                }
            }
        }
    }

    private var performSection: some View {
        SettingsSection(
            "Perform on Connect",
            footer: "Commands run after connecting, one per line. They're saved in networks.json in plain text, so don't put passwords here."
        ) {
            ThemedTextEditor(
                text: $draft.performCommands,
                placeholder: "/mode \(draft.nick.isEmpty ? "nick" : draft.nick) +x\n/msg ChanServ op #vela",
                accessibilityName: "Perform commands",
                minHeight: 74,
                // IRC commands: no spelling, autocorrect or smart quotes.
                checksText: false
            )
            .padding(10)
        }
    }

    private var listsSection: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsSection("Highlight Words", footer: "On this network only, in addition to your nick and the words in Settings → Notifications.") {
                StringListEditor(
                    items: $draft.highlightWords,
                    placeholder: "Add a word",
                    itemName: "highlight word",
                    emptyMessage: "No network-specific highlight words.",
                    monospaced: false
                )
            }
            SettingsSection("Ignore List", footer: "Hide messages from matching people. Masks use nick!user@host with * wildcards.") {
                StringListEditor(
                    items: $draft.ignoreMasks,
                    placeholder: "nick!*@*",
                    itemName: "ignore mask",
                    emptyMessage: "Nobody is ignored."
                )
            }
        }
    }

    // MARK: Rows

    private func field<Content: View>(
        _ label: String,
        hint: String? = nil,
        error: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        // On an iPhone's width the label goes above the field, which then
        // has the row's whole width.
        let layout = isCompactWidth
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            Text(label)
                .font(.ui(size: 13))
                .foregroundStyle(theme[ThemeKey.settingsForeground])
                .frame(width: isCompactWidth ? nil : 112, alignment: .leading)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                content()
                if let error {
                    Text(error)
                        .font(.ui(size: 11.5))
                        .foregroundStyle(theme[ThemeKey.statusError])
                        .fixedSize(horizontal: false, vertical: true)
                } else if let hint {
                    Text(hint)
                        .font(.ui(size: 11.5))
                        .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func errorRow(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.circle.fill")
            .font(.ui(size: 11.5))
            .foregroundStyle(theme[ThemeKey.statusError])
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
    }

    private func hintRow(systemImage: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: systemImage)
                .foregroundStyle(theme[ThemeKey.accent])
                .accessibilityHidden(true)
            Text(text)
                .font(.ui(size: 11.5))
                .foregroundStyle(theme[ThemeKey.settingsSecondaryForeground])
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: Loading & saving

    private var caseMapping: CaseMapping {
        if case .existing(let id) = target, let session = app.session(for: id) {
            return session.isupport.caseMapping
        }
        return .rfc1459
    }

    private func load() {
        guard !isLoaded else { return }
        isLoaded = true
        draft.identityNick = app.identity.nick
        switch target {
        case .new, .newBouncer, .newDirect:
            // With Your Nickname set, a new network leaves its nickname to it.
            // Without, the Mac starts from your short user name; iPhone and
            // iPad start empty (theirs would be "mobile").
            if !app.identity.hasNick {
                #if os(macOS)
                draft.nick = NetworkDraft.defaultNick
                let fullName = NSFullUserName()
                draft.realname = fullName == draft.nick ? "" : fullName
                #endif
            }
            if target == .newBouncer {
                draft.bouncer = .soju
                draft.authentication = .saslPlain
            }
        case .existing(let id):
            guard let config = app.networkStore.network(id: id) ?? app.session(for: id)?.config else { return }
            original = config
            let secrets = app.secrets(for: config.parentNetworkID ?? id)
            originalSecrets = secrets
            let mapping = caseMapping
            draft = NetworkDraft(config: config, secrets: secrets) { channel in
                guard channel.hasKey else { return nil }
                return app.keychain.secret(account: Keychain.channelKeyAccount(networkID: id, channel: mapping.fold(channel.name)))
            }
            if let parent = config.parentNetworkID {
                parentName = app.networkStore.network(id: parent)?.name ?? app.session(for: parent)?.displayName
            }
        }
    }

    private func save() {
        showsProblems = true
        if target == .newBouncer { fillInBouncerDefaults() }
        guard draft.problems.isEmpty else { return }
        var config = original ?? NetworkConfig(name: "", host: "", nick: "")
        draft.apply(to: &config)
        if draft.isBouncerChild {
            app.updateNetwork(config, secrets: nil)
        } else {
            storeChannelKeys(for: config)
            let secrets = draft.secrets(keeping: originalSecrets.nickServPassword)
            if original == nil {
                Self.keepFirstNick(of: config, settings: app.settings)
                app.addNetwork(config, secrets: secrets)
            } else {
                app.updateNetwork(config, secrets: secrets)
            }
        }
        dismiss()
    }

    /// A network added directly, by someone with no nickname of their own
    /// yet: its nickname becomes Your Nickname, for the networks after it.
    /// Not a bouncer's, which is often its login. Returns whether it did.
    @discardableResult
    static func keepFirstNick(of config: NetworkConfig, settings: SettingsStore) -> Bool {
        guard config.bouncerKind == .none, config.parentNetworkID == nil else { return false }
        return YourIdentity.keepFirst(nick: config.nick, settings: settings)
    }

    /// What the short bouncer form leaves out: the bouncer's name is its
    /// address, and your nick, until the bouncer gives one, is your login
    /// (the part before `/network` with ZNC).
    private func fillInBouncerDefaults() {
        let login = draft.saslAccount.split(separator: "/").first.map(String.init) ?? ""
        if !login.isEmpty, NetworkDraft.nickProblem(login) == nil, draft.nick == NetworkDraft.defaultNick {
            draft.nick = login
        }
    }

    private func storeChannelKeys(for config: NetworkConfig) {
        let mapping = caseMapping
        let channels = draft.normalizedChannels
        let kept = Set(channels.map { mapping.fold($0.name) })
        for channel in channels {
            let account = Keychain.channelKeyAccount(networkID: config.id, channel: mapping.fold(channel.name))
            if channel.key.isEmpty {
                app.keychain.deleteSecret(account: account)
            } else {
                try? app.keychain.setSecret(channel.key, account: account)
            }
        }
        for old in original?.autoJoin ?? [] where old.hasKey && !kept.contains(mapping.fold(old.name)) {
            app.keychain.deleteSecret(account: Keychain.channelKeyAccount(networkID: config.id, channel: mapping.fold(old.name)))
        }
    }

    // MARK: Certificates

    private func reloadIdentities() {
        identities = app.keychain.identities().map { CertificateIdentity(label: $0.label, ref: $0.persistentRef) }
    }

    #if os(macOS)
    private func chooseCertificate() {
        let panel = NSOpenPanel()
        panel.title = "Import Client Certificate"
        panel.message = "Choose a .p12 file containing your certificate and its private key."
        panel.prompt = "Choose"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [UTType.pkcs12]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        pendingCertificate = url
        certificatePassword = ""
        certificateError = nil
    }
    #endif

    #if os(iOS)
    /// A `.p12` picked in the Files app, copied in to read once its
    /// password is typed.
    private func certificatePicked(_ result: Result<URL, any Error>) {
        do {
            pendingCertificate = try PickedFiles.copy(result.get())
            certificatePassword = ""
            certificateError = nil
        } catch {
            certificateError = "Couldn't read that file: \(error.localizedDescription)"
        }
    }
    #endif

    private func importCertificate() {
        guard let url = pendingCertificate else { return }
        do {
            let data = try Data(contentsOf: url)
            let ref = try app.keychain.importPKCS12(data, password: certificatePassword)
            reloadIdentities()
            draft.certificateRef = ref
            pendingCertificate = nil
            certificatePassword = ""
            certificateError = nil
        } catch let error as KeychainError {
            certificateError = error.status == errSecAuthFailed
                ? "That password doesn't open this file."
                : error.description
        } catch {
            certificateError = "Couldn't read \(url.lastPathComponent): \(error.localizedDescription)"
        }
    }
}
