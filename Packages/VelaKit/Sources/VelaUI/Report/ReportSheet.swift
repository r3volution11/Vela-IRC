// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import MessageUI
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaTheme

// Report Message… and Report wren…: like a web browser, Vela doesn't run
// the networks it connects to, so it helps you reach who does. The sheet
// lists, in order, the channel's operators, the network staff's email
// (from the server's ADMIN replies, asked for as the sheet opens, and its
// MOTD), its website and its help channel. An email is a draft in your
// own email app, sent (or not) by you; Vela sends and collects nothing.
// Below them: Ignore and Hide This Message, and Vela's own support address
// for problems with Vela itself.

struct ReportSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(UIState.self) private var uiState
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let request: ReportRequest

    /// The address an email couldn't be opened for: there's no email app
    /// to write it in, so the report is offered to copy instead.
    @State private var noMailAddress: String?
    #if os(iOS)
    @State private var composing: MailDraft?
    #endif

    var body: some View {
        let target = app.session(for: request.bufferID.networkID).flatMap { session in
            session.buffer(id: request.bufferID).map { (session, $0) }
        }
        Group {
            if let (session, buffer) = target {
                content(session: session, buffer: buffer)
                    // Only now, and once per session: who runs the server.
                    // Demo mode's networks have no server to ask.
                    .task { if !app.isDemo { await session.askForAdminInfo() } }
            } else {
                // The network or conversation went meanwhile.
                Color.clear.frame(width: 1, height: 1).onAppear { dismiss() }
            }
        }
        .background(theme[ThemeKey.popoverBackground])
        #if os(iOS)
        .sheet(item: $composing) { draft in
            MailComposeView(draft: draft) { sent in
                composing = nil
                if sent { KeyboardAnnouncement.post(String(localized: "Report sent from your email app")) }
            }
            .ignoresSafeArea()
            .sheetCorners()
        }
        #endif
    }

    private var report: MessageReport { request.report }

    private func content(session: NetworkSession, buffer: BufferModel) -> some View {
        let contacts = app.reportContacts(for: session, in: buffer)
        let asking = session.adminInfoState == .asking
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header(contacts.networkName, isChannel: buffer.kind == .channel)
                reported
                if !contacts.operators.isEmpty {
                    operatorsSection(contacts.operators, session: session)
                }
                staffSection(contacts, asking: asking, session: session, buffer: buffer)
                if let address = noMailAddress {
                    noMailSection(address)
                }
                ReportSheetDivider()
                outOfSightSection(session: session, buffer: buffer)
                velaSupport
                HStack {
                    Spacer()
                    Button("Done") { dismiss() }
                        .buttonStyle(ThemedButtonStyle(prominent: true))
                        .keyboardShortcut(.cancelAction)
                }
            }
            .padding(20)
        }
        .presentationWidth(460)
        #if os(macOS)
        .frame(minHeight: 360, idealHeight: 560, maxHeight: 720)
        #endif
        .accessibilityElement(children: .contain)
    }

    // MARK: Heading

    private func header(_ network: String, isChannel: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.bubble")
                    .font(.ui(size: 20, weight: .semibold))
                    .foregroundStyle(theme[ThemeKey.accentText])
                    .accessibilityHidden(true)
                Text("Report to \(network)'s Staff")
                    .font(.ui(size: 15, weight: .semibold))
                    .foregroundStyle(foreground)
                    .accessibilityAddTraits(.isHeader)
            }
            Text(Self.lead(network: network, isChannel: isChannel))
                .font(.ui(size: 13))
                .foregroundStyle(foreground)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "Libera.Chat's staff and this channel's operators decide who can
    /// take part. Vela doesn't run IRC networks."
    static func lead(network: String, isChannel: Bool) -> String {
        let who = isChannel ? "\(network)'s staff and this channel's operators decide" : "\(network)'s staff decide"
        return "\(who) who can take part. Vela doesn't run IRC networks."
    }

    /// What's being reported, as the email quotes it.
    private var reported: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(report.kind == .message ? "Reporting a message from \(report.nick)" : "Reporting \(report.nick)")
                .font(.ui(size: 12, weight: .semibold))
                .foregroundStyle(secondary)
            if !report.lines.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(report.lines.enumerated()), id: \.offset) { _, line in
                        Text(line.isAction ? "* \(report.nick) \(line.text)" : line.text)
                            .font(.ui(size: 12.5))
                            .foregroundStyle(foreground)
                            .lineLimit(4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(theme[ThemeKey.chatBackground]))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(theme[ThemeKey.popoverBorder]))
                .textSelection(.enabled)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(report.kind == .message ? "The message" : "Their latest messages")
                .accessibilityValue(report.lines.map(\.text).joined(separator: "\n"))
            }
            Text("An email you send includes this, their nick and host, where and when it was said, the network and the server, with a line at the top for you to say what's wrong.")
                .font(.ui(size: 11.5))
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Who to reach

    private func operatorsSection(_ operators: [String], session: NetworkSession) -> some View {
        let shown = Array(operators.prefix(Self.operatorLimit))
        return ReportSection("The Channel's Operators") {
            ForEach(shown, id: \.self) { nick in
                ReportRow(title: nick, systemImage: "person.badge.shield.checkmark") {
                    Button("Message") {
                        dismiss()
                        app.select(session.ensureBuffer(name: nick, kind: .query))
                    }
                    .buttonStyle(ThemedButtonStyle())
                    .accessibilityLabel("Message \(nick)")
                }
            }
            if operators.count > shown.count {
                Text("And \(operators.count - shown.count) more in the member list.")
                    .font(.ui(size: 11.5))
                    .foregroundStyle(secondary)
            }
        }
    }

    /// How many operators the sheet lists.
    static let operatorLimit = 6

    @ViewBuilder
    private func staffSection(_ contacts: ReportContacts, asking: Bool, session: NetworkSession, buffer: BufferModel) -> some View {
        let network = contacts.networkName
        ReportSection("\(network)'s Staff") {
            if let primary = contacts.emails.first {
                ReportRow(title: primary, systemImage: "envelope") {
                    Button("Email \(network) Staff…") { email(primary) }
                        .buttonStyle(ThemedButtonStyle(prominent: true))
                }
                ForEach(contacts.emails.dropFirst().prefix(2), id: \.self) { address in
                    ReportRow(title: address, systemImage: "envelope") {
                        Button("Email…") { email(address) }
                            .buttonStyle(ThemedButtonStyle())
                            .accessibilityLabel("Email \(address)")
                    }
                }
            } else if asking {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Asking \(session.config.host) who runs it…")
                        .font(.ui(size: 12))
                        .foregroundStyle(secondary)
                }
                .accessibilityElement(children: .combine)
            }
            if let website = contacts.website {
                ReportRow(title: website.host(percentEncoded: false) ?? website.absoluteString, systemImage: "safari") {
                    Button("Open Website") { openURL(website) }
                        .buttonStyle(ThemedButtonStyle())
                        .accessibilityLabel("Open \(network)'s website")
                }
            }
            if let channel = contacts.helpChannel {
                ReportRow(title: channel, systemImage: "number") {
                    Button("Join \(channel)") {
                        dismiss()
                        session.execute(.join(channels: [channel], keys: []), in: buffer)
                    }
                    .buttonStyle(ThemedButtonStyle())
                    .disabled(!session.isConnected)
                }
            }
            if contacts.emails.isEmpty, contacts.website == nil, contacts.helpChannel == nil, !asking {
                Text(Self.nothingFound(network: network, isChannel: buffer.kind == .channel))
                    .font(.ui(size: 12.5))
                    .foregroundStyle(foreground)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// What the sheet says when it found no way to reach the staff.
    static func nothingFound(network: String, isChannel: Bool) -> String {
        let ask = isChannel ? " or ask in the channel" : ""
        return "Vela didn't find how to reach \(network)'s staff: the server doesn't say. Look for the network's website\(ask)."
    }

    // MARK: When there's no email app

    private func noMailSection(_ address: String) -> some View {
        ReportSection("No Email App") {
            Text("There's no email app set up on this \(Platform.deviceName) to write the report in. Copy it and send it to \(address) from wherever you write email.")
                .font(.ui(size: 12.5))
                .foregroundStyle(foreground)
                .fixedSize(horizontal: false, vertical: true)
            Text(address)
                .font(.ui(size: 12.5, weight: .medium))
                .foregroundStyle(foreground)
                .textSelection(.enabled)
            HStack(spacing: 8) {
                Button("Copy Report") { copy(report.copyText(to: address), saying: "Report copied") }
                    .buttonStyle(ThemedButtonStyle())
                Button("Copy Address") { copy(address, saying: "Address copied") }
                    .buttonStyle(ThemedButtonStyle())
            }
        }
    }

    // MARK: On this device

    private func outOfSightSection(session: NetworkSession, buffer: BufferModel) -> some View {
        let target = session.userMenuTarget(nick: report.nick, in: buffer, userHost: report.userHost)
        let hidden = report.line.map(app.isHiddenByHand) ?? false
        return ReportSection("On Your \(Platform.deviceName)") {
            Text("Whatever the staff do, you can stop seeing this.")
                .font(.ui(size: 12))
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button(target.isIgnored ? "Unignore \(report.nick)" : "Ignore \(report.nick)") {
                    let action: UserAction = target.isIgnored ? .unignore : .ignore
                    session.perform(action, on: [target], in: buffer)
                    KeyboardAnnouncement.post(target.isIgnored ? "No longer ignoring \(report.nick)" : "Ignoring \(report.nick)")
                }
                .buttonStyle(ThemedButtonStyle())
                if let line = report.line {
                    Button(hidden ? "Show This Message" : "Hide This Message") {
                        if hidden { app.unhideMessage(line) } else { app.hideMessage(line) }
                        KeyboardAnnouncement.post(hidden ? "Message shown" : "Message hidden")
                    }
                    .buttonStyle(ThemedButtonStyle())
                }
            }
        }
    }

    /// Small, after everything else: Vela's own support isn't for reports.
    private var velaSupport: some View {
        let address = MessageReport.velaSupportAddress
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("Problem with Vela itself? \(address)")
                .font(.ui(size: 11.5))
                .foregroundStyle(secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            Button("Copy") { copy(address, saying: "Address copied") }
                .buttonStyle(.plain)
                .font(.ui(size: 11.5, weight: .medium))
                .foregroundStyle(theme[ThemeKey.accentText])
                .accessibilityLabel("Copy \(address)")
        }
    }

    // MARK: Doing

    private func email(_ address: String) {
        noMailAddress = nil
        #if os(iOS)
        if MFMailComposeViewController.canSendMail() {
            composing = MailDraft(to: address, subject: report.subject, body: report.body)
            return
        }
        guard let url = report.mailtoURL(to: address) else {
            noMailAddress = address
            return
        }
        openURL(url) { accepted in
            if !accepted { noMailAddress = address }
        }
        #else
        if !ReportMailer.compose(to: address, subject: report.subject, body: report.body, mailto: report.mailtoURL(to: address)) {
            noMailAddress = address
        }
        #endif
    }

    private func copy(_ text: String, saying announcement: String) {
        Platform.copy(text)
        KeyboardAnnouncement.post(announcement)
    }

    private var foreground: Color { theme[ThemeKey.popoverForeground] }
    private var secondary: Color { theme[ThemeKey.popoverForeground].opacity(0.72) }
}

// MARK: Pieces

/// A headed group of the sheet.
private struct ReportSection<Content: View>: View {
    @Environment(\.theme) private var theme
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.ui(size: 13, weight: .semibold))
                .foregroundStyle(theme[ThemeKey.popoverForeground])
                .accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A contact: what it is, and what to do with it. The action goes under
/// the name when the two don't fit side by side (large text on iPhone).
private struct ReportRow<Action: View>: View {
    @Environment(\.theme) private var theme
    let title: String
    let systemImage: String
    @ViewBuilder let action: Action

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                label
                Spacer(minLength: 8)
                action
            }
            VStack(alignment: .leading, spacing: 6) {
                label
                action
            }
        }
    }

    private var label: some View {
        Label {
            Text(title)
                .font(.ui(size: 12.5))
                .foregroundStyle(theme[ThemeKey.popoverForeground])
                .textSelection(.enabled)
                .lineLimit(2)
        } icon: {
            Image(systemName: systemImage)
                .font(.ui(size: 12))
                .foregroundStyle(theme[ThemeKey.accentText])
                .accessibilityHidden(true)
        }
    }
}

private struct ReportSheetDivider: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Rectangle()
            .fill(theme[ThemeKey.popoverBorder])
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

// MARK: Writing the email

#if os(macOS)
/// Opens a draft in the person's email app: Mail's compose window when Mail
/// is the email app, a `mailto:` link for any other.
@MainActor
enum ReportMailer {
    /// False when there's no email app to write it in.
    static func compose(to address: String, subject: String, body: String, mailto: URL?) -> Bool {
        let handler = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "mailto:")!)
        let isMail = handler.flatMap { Bundle(url: $0)?.bundleIdentifier } == "com.apple.mail"
        if isMail, let service = NSSharingService(named: .composeEmail), service.canPerform(withItems: [body]) {
            service.recipients = [address]
            service.subject = subject
            service.perform(withItems: [body])
            return true
        }
        guard handler != nil, let mailto else { return false }
        return NSWorkspace.shared.open(mailto)
    }
}
#else
/// An email to write in Vela's mail composer.
struct MailDraft: Identifiable {
    let id = UUID()
    let to: String
    let subject: String
    let body: String
}

/// The system's mail composer, filled in with `draft`. `onFinish` says
/// whether it was sent (or queued to send).
struct MailComposeView: UIViewControllerRepresentable {
    let draft: MailDraft
    let onFinish: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let composer = MFMailComposeViewController()
        composer.mailComposeDelegate = context.coordinator
        composer.setToRecipients([draft.to])
        composer.setSubject(draft.subject)
        composer.setMessageBody(draft.body, isHTML: false)
        return composer
    }

    func updateUIViewController(_ composer: MFMailComposeViewController, context: Context) {}

    final class Coordinator: NSObject, @preconcurrency MFMailComposeViewControllerDelegate {
        let onFinish: (Bool) -> Void

        init(onFinish: @escaping (Bool) -> Void) {
            self.onFinish = onFinish
        }

        func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: (any Error)?) {
            onFinish(result == .sent)
        }
    }
}
#endif
