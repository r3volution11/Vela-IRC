// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Synchronization
import Testing
@testable import VelaCore
import VelaIRC
import VelaStore
import VelaTestKit
@testable import VelaUI

private struct WaitedTooLong: Error {}

/// Waits for `condition`, counting only time this test could run
/// (`RunningDeadline`).
@MainActor
private func waitUntil(timeout: Duration = .seconds(30), _ condition: () -> Bool) async throws {
    guard await RunningDeadline.wait(timeout: timeout, every: .milliseconds(20), until: condition) else {
        throw WaitedTooLong()
    }
}

/// Every hint Vela shows that tells someone to type a command, as it reads
/// in the state its test sets up: on the network "Test", as doug, in #vela
/// with alice. A new one gets a case here, and a test in
/// `CommandHintTests.runsAsWritten` that types it as it's written
/// (`everyTextThatNamesACommandIsHere` fails until it has one).
nonisolated enum CommandHint: String, CaseIterable, Sendable, CustomTestStringConvertible {
    /// The message box in a channel you left (`InputBar.Availability`).
    case notInChannel
    /// The message box in a network's console.
    case console
    /// A command that needs a connection, typed while offline.
    case notConnected
    /// Chat typed in a network's console.
    case chatInConsole
    /// `/part` in a network's console.
    case partOutsideAChannel
    /// `/quiet` on a network that doesn't say how it quiets someone.
    case noQuietMode
    /// Quick Connect's tip for registering a nickname
    /// (`KnownNetwork.NickRegistration.command`).
    case registerNick
    /// Perform on Connect's example in the network editor
    /// (`NetworkDraft.performPlaceholder`).
    case performOnConnect

    var text: String {
        switch self {
        case .notInChannel: "Not in channel — /join to rejoin"
        case .console: "Type /commands for the server"
        case .notConnected: "Not connected. Use /connect to connect to Test."
        case .chatInConsole: "You can't chat in the server buffer. Join a channel with /join #channel, or send raw commands with /raw."
        case .partOutsideAChannel: "/part must be used in a channel or with a channel name"
        case .noQuietMode: "Test doesn't say how to quiet someone. Ban them instead, or set the mode with /mode."
        case .registerNick: "/msg NickServ REGISTER password email"
        case .performOnConnect: "/mode doug +x\n/msg ChanServ op #vela"
        }
    }

    var testDescription: String { rawValue }
}

/// Every hint that tells someone to type a command works as written: in
/// the state that shows it, the command it names, typed as it writes it,
/// does what it says, with no usage line or error (#75: "Not in channel —
/// /join to rejoin", where `/join` answered with its usage). Usage lines
/// count: each one, filled in, runs too.
@MainActor
@Suite("Hints that name a command work as written")
struct CommandHintTests {
    // MARK: Every hint

    @Test(arguments: CommandHint.allCases)
    func runsAsWritten(_ hint: CommandHint) async throws {
        switch hint {
        case .notInChannel: try await notInChannel()
        case .console: try await console()
        case .notConnected: try await notConnected()
        case .chatInConsole: try await chatInConsole()
        case .partOutsideAChannel: try await partOutsideAChannel()
        case .noQuietMode: try await noQuietMode()
        case .registerNick: try await registerNick()
        case .performOnConnect: try await performOnConnect()
        }
    }

    /// In a channel you left: `/join` joins it again, and the box can send.
    private func notInChannel() async throws {
        let vela = try await Harness()
        defer { vela.finish() }
        let channel = try vela.buffer("#vela")
        vela.app.leave(channel)
        try await waitUntil { !channel.isJoined }
        let status = InputBar.Availability(session: vela.session, buffer: channel)
        #expect(status == .notJoined)
        #expect(status.placeholder(session: vela.session, buffer: channel) == CommandHint.notInChannel.text)
        vela.expectKnown(.notInChannel)

        let command = try #require(status.command(in: channel.kind))
        let errors = vela.errorIDs
        vela.type(command, from: .notInChannel, in: channel)
        try await vela.waitFor(since: errors) { channel.isJoined }
        try await vela.settle()
        #expect(vela.server.sent.filter { $0.hasPrefix("JOIN") } == ["JOIN #vela", "JOIN #vela"])
        #expect(InputBar.Availability(session: vela.session, buffer: channel) == .ready)
        vela.expectNoErrors(since: errors)
    }

    /// A network's console says to type `/commands`, which Vela doesn't
    /// have: it goes to the server as COMMANDS, and most servers (Solanum,
    /// on Libera.Chat and OFTC) answer "Unknown command".
    private func console() async throws {
        let vela = try await Harness()
        defer { vela.finish() }
        let console = vela.session.serverBuffer
        let status = InputBar.Availability(session: vela.session, buffer: console)
        #expect(status == .ready)
        #expect(status.placeholder(session: vela.session, buffer: console) == CommandHint.console.text)
        let command = try #require(status.command(in: console.kind))

        let errors = vela.errorIDs
        await withKnownIssue("Vela has no /commands: it's sent to the server, which doesn't know it either (421)") {
            vela.expectKnown(.console)
            vela.type(command, from: .console, in: console)
            try await vela.settle()
            vela.expectNoErrors(since: errors)
        }
    }

    /// Offline, a command that needs a connection says to use `/connect`,
    /// which connects.
    private func notConnected() async throws {
        let vela = try await Harness(connects: false)
        defer { vela.finish() }
        let console = vela.session.serverBuffer
        vela.session.submit("/whois alice", in: console)
        #expect(console.lines.last?.kind == .error)
        #expect(console.lines.last?.text == CommandHint.notConnected.text)
        vela.expectKnown(.notConnected)

        let errors = vela.errorIDs
        vela.type("/connect", from: .notConnected, in: console)
        try await vela.waitFor(since: errors) { vela.session.isConnected && vela.session.buffer(named: "#vela")?.isJoined == true }
        try await vela.settle()
        vela.expectNoErrors(since: errors)
    }

    /// Chat in the console says to join a channel with `/join #channel`,
    /// which joins #channel, or to send raw commands with `/raw`, which
    /// sends them.
    private func chatInConsole() async throws {
        let vela = try await Harness()
        defer { vela.finish() }
        let console = vela.session.serverBuffer
        vela.session.submit("hello", in: console)
        #expect(console.lines.last?.kind == .error)
        #expect(console.lines.last?.text == CommandHint.chatInConsole.text)
        vela.expectKnown(.chatInConsole)

        let errors = vela.errorIDs
        vela.type("/join #channel", from: .chatInConsole, in: console)
        try await vela.waitFor(since: errors) { vela.session.buffer(named: "#channel")?.isJoined == true }
        vela.type("/raw", adding: "MOTD", from: .chatInConsole, in: console)
        try await vela.settle()
        #expect(vela.server.sent.contains("JOIN #channel"))
        #expect(vela.server.sent.contains("MOTD"))
        vela.expectNoErrors(since: errors)
    }

    /// `/part` in the console says to use it in a channel or with a
    /// channel's name: both leave the channel.
    private func partOutsideAChannel() async throws {
        let vela = try await Harness(autoJoin: ["#vela", "#help"])
        defer { vela.finish() }
        let console = vela.session.serverBuffer
        vela.session.submit("/part", in: console)
        #expect(console.lines.last?.kind == .error)
        #expect(console.lines.last?.text == CommandHint.partOutsideAChannel.text)
        vela.expectKnown(.partOutsideAChannel)

        let errors = vela.errorIDs
        let help = try vela.buffer("#help")
        vela.type("/part", adding: "#help", from: .partOutsideAChannel, in: console)
        try await vela.waitFor(since: errors) { !help.isJoined }
        let channel = try vela.buffer("#vela")
        vela.type("/part", from: .partOutsideAChannel, in: channel)
        try await vela.waitFor(since: errors) { !channel.isJoined }
        try await vela.settle()
        #expect(vela.server.sent.contains { $0.hasPrefix("PART #help") })
        #expect(vela.server.sent.contains { $0.hasPrefix("PART #vela") })
        vela.expectNoErrors(since: errors)
    }

    /// `/quiet` on a network that doesn't say how it quiets says to ban
    /// instead, or to set the mode with `/mode`: both set it.
    private func noQuietMode() async throws {
        let vela = try await Harness(quiets: false)
        defer { vela.finish() }
        let channel = try vela.buffer("#vela")
        vela.session.submit("/quiet alice", in: channel)
        #expect(channel.lines.last?.kind == .error)
        #expect(channel.lines.last?.text == CommandHint.noQuietMode.text)
        vela.expectKnown(.noQuietMode)

        let errors = vela.errorIDs
        // "Ban them instead", as the user menu's Ban does.
        vela.session.submit("/ban alice", in: channel)
        // The network's own way, here +q.
        vela.type("/mode", adding: "+q alice", from: .noQuietMode, in: channel)
        try await vela.waitFor(since: errors) { vela.server.sent.contains("MODE #vela +b *!*@host.example") }
        try await vela.settle()
        #expect(vela.server.sent.contains("MODE #vela +q alice"))
        vela.expectNoErrors(since: errors)
    }

    /// Quick Connect's registration tip, typed as it shows, goes to NickServ.
    private func registerNick() async throws {
        let commands = Set(KnownNetworks.all.compactMap(\.registration?.command))
        #expect(commands == [CommandHint.registerNick.text], "a network's new registration command gets its own case")
        let vela = try await Harness()
        defer { vela.finish() }
        vela.expectKnown(.registerNick)

        let errors = vela.errorIDs
        vela.type(CommandHint.registerNick.text, from: .registerNick, in: vela.session.serverBuffer)
        try await vela.waitFor(since: errors) { vela.server.sent.contains("PRIVMSG NickServ :REGISTER password email") }
        try await vela.settle()
        #expect(vela.session.buffer(named: "NickServ")?.kind == .query)
        vela.expectNoErrors(since: errors)
    }

    /// Perform on Connect's example, saved as it reads, runs as the network
    /// connects.
    private func performOnConnect() async throws {
        var placeholder = ""
        let vela = try await Harness { config in
            var draft = NetworkDraft(config: config, secrets: NetworkSecrets(), channelKey: { _ in nil })
            placeholder = draft.performPlaceholder
            draft.performCommands = placeholder
            draft.apply(to: &config)
        }
        defer { vela.finish() }
        #expect(placeholder == CommandHint.performOnConnect.text)
        #expect(vela.session.config.performCommands == ["/mode doug +x", "/msg ChanServ op #vela"])
        vela.expectKnown(.performOnConnect)

        try await vela.waitFor(since: []) { vela.server.sent.contains("PRIVMSG ChanServ :op #vela") }
        try await vela.settle()
        #expect(vela.server.sent.contains("MODE doug +x"))
        vela.expectNoErrors(since: [])
    }

    // MARK: Usage lines

    /// Every usage line a command shows when it's typed without what it
    /// needs: each bare command's (`InputCommand.parse`), and a bare
    /// `/join`'s outside a channel.
    nonisolated static var usageLines: [String] {
        let parsed = InputCommand.knownCommands.compactMap { name -> String? in
            if case .usage(let usage) = InputCommand.parse("/\(name)") { usage } else { nil }
        }
        return Set(parsed + [InputCommand.joinUsage]).sorted()
    }

    /// What each `<placeholder>` in a usage line stands for, in #vela with
    /// alice. Parts in `[brackets]` are left out.
    private static let samples = [
        "<#channel>": "#help", "<action>": "waves", "<command>": "VERSION", "<line>": "MOTD", "<message>": "hello",
        "<newnick>": "doug_", "<nick>": "alice", "<nick|mask>": "alice", "<target>": "alice",
    ]

    /// What each usage line's example sends, typed in #vela, by its
    /// command: lines that start so, as they go out. `/query`, `/ignore`
    /// and `/unignore` change something in Vela instead
    /// (`usageLineRunsAsWritten`).
    private static let sends: [String: [String]] = [
        "/ban": ["MODE #vela +b *!*@host.example"],
        "/clientinfo": ["PRIVMSG alice \u{1}CLIENTINFO\u{1}"],
        "/ctcp": ["PRIVMSG alice \u{1}VERSION\u{1}"],
        "/dehalfop": ["MODE #vela -h alice"],
        "/deop": ["MODE #vela -o alice"],
        "/devoice": ["MODE #vela -v alice"],
        "/halfop": ["MODE #vela +h alice"],
        "/ignore": [],
        "/invite": ["INVITE alice #vela"],
        "/join": ["JOIN #help"],
        "/kick": ["KICK #vela alice"],
        "/kickban": ["MODE #vela +b *!*@host.example", "KICK #vela alice"],
        "/me": ["PRIVMSG #vela :\u{1}ACTION waves\u{1}"],
        "/msg": ["PRIVMSG alice hello"],
        "/nick": ["NICK doug_"],
        "/notice": ["NOTICE alice hello"],
        "/op": ["MODE #vela +o alice"],
        "/ping": ["PRIVMSG alice :\u{1}PING "],
        "/query": [],
        "/quiet": ["MODE #vela +q *!*@host.example"],
        "/raw": ["MOTD"],
        "/unban": ["MODE #vela -b *!*@host.example"],
        "/unignore": [],
        "/unquiet": ["MODE #vela -q *!*@host.example"],
        "/voice": ["MODE #vela +v alice"],
        "/whois": ["WHOIS alice"],
    ]

    /// `usage` as someone would type it from what it says: its
    /// placeholders filled in, its optional parts left out. Nil when a
    /// placeholder has no sample.
    static func example(of usage: String) -> String? {
        var example = ""
        var rest = Substring(usage)
        while let open = rest.firstIndex(where: { $0 == "<" || $0 == "[" }) {
            example += rest[..<open]
            let close: Character = rest[open] == "<" ? ">" : "]"
            guard let end = rest[open...].firstIndex(of: close) else { return nil }
            if close == ">" {
                guard let sample = samples[String(rest[open...end])] else { return nil }
                example += sample
            }
            rest = rest[rest.index(after: end)...]
        }
        example += rest
        return example.split(separator: " ").joined(separator: " ")
    }

    @Test func usageLinesAreFound() {
        #expect(Self.usageLines.count > 20)
        #expect(Self.usageLines.contains("/join <#channel>[,#other] [keys]"))
        #expect(Self.example(of: "/join <#channel>[,#other] [keys]") == "/join #help")
        #expect(Self.example(of: "/msg <target> <message>") == "/msg alice hello")
    }

    /// Each usage line, filled in and typed in #vela, does what its command
    /// does, with no usage line or error.
    @Test(arguments: CommandHintTests.usageLines)
    func usageLineRunsAsWritten(_ usage: String) async throws {
        let command = String(usage.prefix { $0 != " " })
        let example = try #require(Self.example(of: usage), "\(usage): give each of its <placeholders> a sample")
        let lines = try #require(Self.sends[command], "\(usage): say what \(example) sends")
        let vela = try await Harness()
        defer { vela.finish() }
        let channel = try vela.buffer("#vela")
        if command == "/unignore" { vela.session.submit("/ignore alice", in: channel) }

        let errors = vela.errorIDs
        vela.session.submit(example, in: channel)
        for line in lines {
            try await vela.waitFor(since: errors) { vela.server.sent.contains { $0.hasPrefix(line) } }
        }
        try await vela.settle()
        vela.expectNoErrors(since: errors)
        switch command {
        case "/query": #expect(vela.session.buffer(named: "alice")?.kind == .query)
        case "/ignore": #expect(vela.session.config.ignoreMasks == ["alice"])
        case "/unignore": #expect(vela.session.config.ignoreMasks.isEmpty)
        default: break
        }
    }

    // MARK: Nothing slips in

    /// Text that names a command only to say what it does, never asking
    /// anyone to type it: settings' descriptions, Shortcuts' and Set Up
    /// Vela's words. Here, Vela only has to know each command.
    private static let mentions = [
        // App Intents: Set Away and Set Back.
        "like /away.", "like /back.",
        // Settings → Networks.
        "/part and /close never ask.", "and by /kick, /ban, /kickban and /quiet.", "Shown in /whois.",
        // Set Up Vela's nickname page.
        "looks you up (/whois)",
        // The settings reference (`SettingKeys`).
        "format for /me actions", "/part never asks.", "/close never asks.", "networks show in /whois",
        "Quiet and /ban use for a nick", "/kick and /kickban when you don't type one",
        // The theme token for actions.
        "/me action messages.",
    ]

    /// Any text in Vela's source that names a command (`/join`, not
    /// `/favicon.ico` or a path) is a hint here, a usage line, a mention,
    /// or a command Vela runs itself (`submit("/whois …")`). A new one fails
    /// until it's one of them.
    @Test func everyTextThatNamesACommandIsHere() throws {
        let hints = CommandHint.allCases.map(\.text) + Self.usageLines
        var shownHints = Set<String>()
        var usedMentions = Set<String>()
        var checked = 0
        for literal in try Self.sourceLiterals() {
            guard literal.text.contains(where: \.isWhitespace), !literal.isRunByVela else { continue }
            let named = Self.commandsNamed(in: literal.text)
            guard !named.isEmpty else { continue }
            checked += 1
            let read = hints.filter { literal.reads($0) }
            guard read.isEmpty else {
                shownHints.formUnion(read)
                continue
            }
            var rest = literal.text
            for mention in Self.mentions where rest.contains(mention) {
                usedMentions.insert(mention)
                rest = rest.replacingOccurrences(of: mention, with: "")
            }
            let left = Self.commandsNamed(in: rest)
            #expect(
                left.isEmpty,
                "\(literal.place) names \(left.joined(separator: ", ")) in “\(literal.shown)”: give it a case in CommandHint that types it as written, or, if it only says what the command does, put it in mentions"
            )
            for command in named where !left.contains(command) {
                #expect(InputCommand.knownCommands.contains(String(command.dropFirst())), "\(literal.place) mentions \(command), which Vela doesn't have")
            }
        }
        #expect(checked > 40)
        for hint in CommandHint.allCases {
            #expect(shownHints.contains(hint.text), "No text in Vela reads “\(hint.text)” any more: update or remove CommandHint.\(hint)")
        }
        for mention in Self.mentions {
            #expect(usedMentions.contains(mention), "No text in Vela says “\(mention)” any more: update or remove it in mentions")
        }
    }

    /// Every placeholder the message box shows, in every kind of
    /// conversation, names only the command `command(in:)` says, and a
    /// placeholder that names one has a case in `CommandHint`.
    @Test func everyMessageBoxPlaceholderSaysItsCommand() async throws {
        let vela = try await Harness(connects: false)
        defer { vela.finish() }
        let buffers = [
            vela.session.serverBuffer,
            vela.session.ensureBuffer(name: "#vela", kind: .channel),
            vela.session.ensureBuffer(name: "alice", kind: .query),
        ]
        for status in InputBar.Availability.allCases {
            for buffer in buffers {
                let placeholder = status.placeholder(session: vela.session, buffer: buffer)
                let command = status.command(in: buffer.kind)
                #expect(
                    Self.commandsNamed(in: placeholder) == (command.map { [$0] } ?? []),
                    "\(status) in a \(buffer.kind) tab: “\(placeholder)”, and command(in:) says \(command ?? "none")"
                )
                if command != nil {
                    #expect(CommandHint.allCases.contains { $0.text == placeholder }, "“\(placeholder)” has no case in CommandHint")
                }
            }
        }
    }

    @Test func commandsAreFoundInWords() {
        #expect(Self.commandsNamed(in: "Not in channel — /join to rejoin") == ["/join"])
        #expect(Self.commandsNamed(in: "with /join #channel, or with /raw.") == ["/join", "/raw"])
        #expect(Self.commandsNamed(in: "looks you up (/whois), so") == ["/whois"])
        #expect(Self.commandsNamed(in: "/mode doug +x\n/msg ChanServ op") == ["/mode", "/msg"])
        #expect(Self.commandsNamed(in: "/j and /q, not /s or /g") == ["/j", "/q"])
        #expect(Self.commandsNamed(in: "href=\"/favicon.ico\" /usr/bin/git </title> 3/s https://a.b/join").isEmpty)
    }

    @Test func literalsAreFoundInSwift() throws {
        let source = ##"""
        // "/join in a comment"
        /* "/part" /* nested */ "/quit" */
        let a = "Use /connect to connect to \(name ?? "it")."
        let b = #"raw /raw \#(x) "quoted""#
        let c = """
            /mode \(nick) +x
            /msg ChanServ op
            """
        session.submit("/whois \(nick)", in: buffer)
        """##
        let literals = SwiftLiterals.literals(in: source, file: "Example.swift")
        let mark = SwiftLiterals.interpolation
        // An interpolation's own literals come before the one they're in.
        #expect(literals.map(\.text) == [
            "it", "Use /connect to connect to \(mark).", "raw /raw \(mark) \"quoted\"",
            "/mode \(mark) +x\n/msg ChanServ op", "/whois \(mark)",
        ])
        #expect(literals.map(\.line) == [3, 3, 4, 5, 9])
        #expect(literals.last?.isRunByVela == true)
        let connect = try #require(literals.first { $0.text.hasPrefix("Use /connect") })
        #expect(connect.reads("Use /connect to connect to Test."))
        #expect(!connect.reads("Use /connect to connect."))
    }

    /// `/name` at the start of a word, in lowercase letters, that ends the
    /// word too: `/part.`, but not `/favicon.ico`, `/usr/bin` or `</title>`.
    /// One letter counts only as one of Vela's aliases (`/j`), not `/s`.
    nonisolated static func commandsNamed(in text: String) -> [String] {
        let characters = Array(text)
        var commands: [String] = []
        for (index, character) in characters.enumerated() where character == "/" {
            if index > 0 {
                let before = characters[index - 1]
                guard before.isWhitespace || "(\"“‘'`[".contains(before) else { continue }
            }
            var end = index + 1
            while end < characters.count, characters[end].isASCII, characters[end].isLowercase { end += 1 }
            let name = String(characters[(index + 1)..<end])
            guard !name.isEmpty else { continue }
            if end < characters.count {
                let after = characters[end]
                let endsWord = after.isWhitespace || ",;:!?)\"”’'`]…".contains(after)
                    || (after == "." && (end + 1 == characters.count || !characters[end + 1].isLetter))
                guard endsWord else { continue }
            }
            guard name.count > 1 || InputCommand.knownCommands.contains(name) else { continue }
            commands.append("/" + name)
        }
        return commands
    }

    /// The string literals in Vela's Swift: the package's and the apps'.
    nonisolated static func sourceLiterals() throws -> [SourceLiteral] {
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        var literals: [SourceLiteral] = []
        for folder in ["Packages/VelaKit/Sources", "Vela", "Vela-iOS", "Vela-AppStore"] {
            let files = FileManager.default.enumerator(at: repository.appendingPathComponent(folder), includingPropertiesForKeys: nil)
            while let file = files?.nextObject() as? URL {
                guard file.pathExtension == "swift" else { continue }
                let source = try String(contentsOf: file, encoding: .utf8)
                literals += SwiftLiterals.literals(in: source, file: "\(folder)/\(file.lastPathComponent)")
            }
        }
        return literals
    }
}

// MARK: - Vela on a test network

/// Vela as the Mac's app runs it (`AppModel`, so `/part`, `/join` and
/// `/query` do what they do in the window), on the network "Test" through
/// `HintServer`, as doug, in `autoJoin`'s channels.
@MainActor
private struct Harness {
    let app: AppModel
    let server: HintServer
    let session: NetworkSession
    private let folder: URL

    init(
        quiets: Bool = true, connects: Bool = true, autoJoin: [String] = ["#vela"],
        editing: (inout NetworkConfig) -> Void = { _ in }
    ) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "VelaCommandHints-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let settings = SettingsStore(fileURL: folder.appending(path: "settings.json"), watchForChanges: false)
        settings[.connectionAutoReconnect] = false
        let app = AppModel(
            settings: settings,
            networkStore: NetworkConfigStore(fileURL: folder.appending(path: "networks.json")),
            database: nil,
            keychain: .inMemory(),
            notifier: SilentNotifier()
        )
        app.start()
        await app.ready()
        let server = HintServer(quiets: quiets)
        app.transportFactory = server.factory.makeTransport
        var config = NetworkConfig(name: "Test", host: "irc.test", nick: "doug", autoJoin: autoJoin.map { AutoJoinChannel(name: $0) })
        editing(&config)
        config.autoConnect = connects
        app.addNetwork(config, secrets: NetworkSecrets())
        let session = try #require(app.session(for: config.id))
        if connects {
            try await waitUntil { session.isConnected && autoJoin.allSatisfy { session.buffer(named: $0)?.isJoined == true } }
        }
        self.app = app
        self.server = server
        self.session = session
        self.folder = folder
    }

    func finish() {
        for session in app.sessions { session.shutdown() }
        try? FileManager.default.removeItem(at: folder)
    }

    func buffer(_ name: String) throws -> BufferModel {
        try #require(session.buffer(named: name))
    }

    /// Types `command` in `buffer`'s message box as `hint` writes it, with
    /// `arguments` where the hint leaves them to you ("with /raw").
    func type(_ command: String, adding arguments: String? = nil, from hint: CommandHint, in buffer: BufferModel) {
        #expect(hint.text.contains(command), "“\(hint.text)” doesn't write \(command)")
        session.submit(arguments.map { "\(command) \($0)" } ?? command, in: buffer)
    }

    /// Each command `hint` names is one of Vela's own.
    func expectKnown(_ hint: CommandHint, sourceLocation: SourceLocation = #_sourceLocation) {
        let commands = CommandHintTests.commandsNamed(in: hint.text)
        #expect(!commands.isEmpty, sourceLocation: sourceLocation)
        for command in commands {
            #expect(InputCommand.knownCommands.contains(String(command.dropFirst())), "Vela has no \(command)", sourceLocation: sourceLocation)
        }
    }

    /// The error lines in every conversation of the network.
    private var errorLines: [ChatLine] {
        session.allBuffers.flatMap { $0.lines.filter { $0.kind == .error } }
    }

    var errorIDs: Set<UUID> { Set(errorLines.map(\.id)) }

    func newErrors(since earlier: Set<UUID>) -> [String] {
        errorLines.filter { !earlier.contains($0.id) }.map(\.text)
    }

    func expectNoErrors(since earlier: Set<UUID>, sourceLocation: SourceLocation = #_sourceLocation) {
        let new = newErrors(since: earlier)
        #expect(new.isEmpty, "\(new)", sourceLocation: sourceLocation)
    }

    /// Waits until `done`, or until an error line comes instead (a usage
    /// line, "Unknown command"), and expects none came.
    func waitFor(since errors: Set<UUID>, sourceLocation: SourceLocation = #_sourceLocation, _ done: () -> Bool) async throws {
        try await waitUntil { done() || !newErrors(since: errors).isEmpty }
        expectNoErrors(since: errors, sourceLocation: sourceLocation)
    }

    /// Waits until the server's answers to everything sent so far are in:
    /// it answers in order, so they're in once its answer to a TIME sent
    /// after them is.
    func settle() async throws {
        let token = "settled-\(UUID().uuidString)"
        session.sendRaw("TIME \(token)")
        try await waitUntil { session.serverBuffer.lines.contains { $0.text.contains(token) } }
    }
}

/// A server like Libera.Chat's over `MockTransport`: it registers you,
/// answers JOIN with the channel's members (you and @alice), PART with your
/// part, USERHOST with alice's host and TIME with what it was asked, and a
/// command it doesn't know with 421 ("Unknown command"), as servers do.
/// With `quiets`, its channels quiet with +q.
private nonisolated final class HintServer: Sendable {
    private nonisolated final class Log: Sendable {
        let lines = Mutex<[String]>([])
    }

    /// What it knows: RFC 2812's commands and IRCv3's, as Solanum does.
    private static let commands: Set<String> = [
        "ADMIN", "AUTHENTICATE", "AWAY", "CAP", "INFO", "INVITE", "ISON", "JOIN", "KICK", "LINKS", "LIST",
        "LUSERS", "MODE", "MOTD", "NAMES", "NICK", "NOTICE", "OPER", "PART", "PASS", "PING", "PONG", "PRIVMSG",
        "QUIT", "STATS", "TAGMSG", "TIME", "TOPIC", "USER", "USERHOST", "VERSION", "WHO", "WHOIS", "WHOWAS",
    ]

    let factory: MockTransportFactory
    private let log: Log

    /// Every line Vela sent, across connections.
    var sent: [String] { log.lines.withLock { $0 } }

    init(quiets: Bool) {
        let log = Log()
        self.log = log
        factory = MockTransportFactory { transport, _ in
            transport.setResponder { line in
                log.lines.withLock { $0.append(line) }
                return Self.reply(to: line, quiets: quiets)
            }
        }
    }

    private static func reply(to line: String, quiets: Bool) -> [String] {
        let words = line.split(separator: " ").map(String.init)
        guard let command = words.first?.uppercased() else { return [] }
        switch command {
        case "CAP" where words.count > 1:
            switch words[1] {
            case "LS": return [":irc.test CAP * LS :server-time"]
            case "REQ": return [":irc.test CAP * ACK :\(line.split(separator: ":", maxSplits: 1).last ?? "")"]
            case "END":
                let modes = quiets ? "bq,k,l,imnpst" : "b,k,l,imnpst"
                return [":irc.test 001 doug :Welcome", ":irc.test 005 doug CHANTYPES=# PREFIX=(ov)@+ CHANMODES=\(modes) :are supported"]
            default: return []
            }
        case "JOIN" where words.count > 1:
            return words[1].split(separator: ",").flatMap { channel in
                [":doug!d@host JOIN \(channel)", ":irc.test 353 doug = \(channel) :doug @alice", ":irc.test 366 doug \(channel) :End of /NAMES list."]
            }
        case "PART" where words.count > 1:
            return words[1].split(separator: ",").map { ":doug!d@host PART \($0)" }
        case "PING" where words.count > 1:
            return [":irc.test PONG irc.test :\(words[1])"]
        case "MODE" where words.count == 2 && words[1].hasPrefix("#"):
            return [":irc.test 324 doug \(words[1]) +nt", ":irc.test 329 doug \(words[1]) 1600000000"]
        case "USERHOST" where words.count > 1:
            return [":irc.test 302 doug :" + words.dropFirst().map { "\($0)=+\($0.prefix(1))@host.example" }.joined(separator: " ")]
        case "TIME":
            return [":irc.test 391 doug irc.test :\(words.dropFirst().joined(separator: " "))"]
        default:
            return commands.contains(command) ? [] : [":irc.test 421 doug \(command) :Unknown command"]
        }
    }
}

// MARK: - String literals in Swift

/// A string literal in Swift source.
nonisolated struct SourceLiteral: Sendable {
    /// Where it is, from the repository's top.
    var file: String
    var line: Int
    /// Its text, with ``SwiftLiterals/interpolation`` for each `\(…)`.
    var text: String
    /// The code before it on its line.
    var before: String

    var place: String { "\(file):\(line)" }
    /// Its text, with "…" for its interpolations.
    var shown: String { text.replacingOccurrences(of: String(SwiftLiterals.interpolation), with: "…") }

    /// A command Vela sends itself (`session.submit("/whois \(nick)", …)`).
    var isRunByVela: Bool {
        before.trimmingCharacters(in: .whitespaces).hasSuffix("submit(")
    }

    /// Whether it reads `words` with something in place of each
    /// interpolation.
    func reads(_ words: String) -> Bool {
        let parts = text.split(separator: SwiftLiterals.interpolation, omittingEmptySubsequences: false)
        guard parts.count > 1 else { return text == words }
        let pattern = "^" + parts.map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: ".+") + "$"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .dotMatchesLineSeparators) else { return false }
        return regex.firstMatch(in: words, range: NSRange(words.startIndex..., in: words)) != nil
    }
}

/// Finds the string literals in Swift source, skipping comments: plain,
/// raw (`#"…"#`) and multi-line ones, and those inside interpolations.
nonisolated enum SwiftLiterals {
    /// Stands for an interpolation in a literal's text.
    static let interpolation: Character = "\u{FFFC}"

    static func literals(in source: String, file: String) -> [SourceLiteral] {
        var scanner = Scanner(bytes: Array(source.utf8), file: file)
        scanner.code(nested: false)
        return scanner.found
    }

    private struct Scanner {
        let bytes: [UInt8]
        let file: String
        var index = 0
        var line = 1
        var lineStart = 0
        var found: [SourceLiteral] = []

        private static let quote = UInt8(ascii: "\""), hash = UInt8(ascii: "#"), backslash = UInt8(ascii: "\\")
        private static let newline = UInt8(ascii: "\n"), slash = UInt8(ascii: "/"), star = UInt8(ascii: "*")
        private static let open = UInt8(ascii: "("), close = UInt8(ascii: ")")

        init(bytes: [UInt8], file: String) {
            self.bytes = bytes
            self.file = file
        }

        private func byte(_ offset: Int = 0) -> UInt8? {
            index + offset < bytes.count ? bytes[index + offset] : nil
        }

        private mutating func step(_ count: Int = 1) {
            for _ in 0..<count where index < bytes.count {
                if bytes[index] == Self.newline {
                    line += 1
                    lineStart = index + 1
                }
                index += 1
            }
        }

        /// Code, to its end, or (`nested`, in an interpolation) to the
        /// parenthesis that closes it.
        mutating func code(nested: Bool) {
            var depth = 0
            while let byte = byte() {
                if byte == Self.slash, self.byte(1) == Self.slash {
                    while let next = self.byte(), next != Self.newline { step() }
                } else if byte == Self.slash, self.byte(1) == Self.star {
                    blockComment()
                } else if let hashes = stringStart() {
                    string(hashes: hashes)
                } else if nested, byte == Self.open {
                    depth += 1
                    step()
                } else if nested, byte == Self.close {
                    step()
                    if depth == 0 { return }
                    depth -= 1
                } else {
                    step()
                }
            }
        }

        private mutating func blockComment() {
            var depth = 0
            repeat {
                if byte() == Self.slash, byte(1) == Self.star {
                    depth += 1
                    step(2)
                } else if byte() == Self.star, byte(1) == Self.slash {
                    depth -= 1
                    step(2)
                } else {
                    step()
                }
            } while depth > 0 && index < bytes.count
        }

        /// At a string's opening quote, or at the `#`s of a raw one: how
        /// many `#`s.
        private func stringStart() -> Int? {
            var hashes = 0
            while byte(hashes) == Self.hash { hashes += 1 }
            return byte(hashes) == Self.quote ? hashes : nil
        }

        private func at(_ pattern: [UInt8]) -> Bool {
            pattern.indices.allSatisfy { byte($0) == pattern[$0] }
        }

        private mutating func string(hashes: Int) {
            let startLine = line
            let before = String(decoding: bytes[lineStart..<index], as: UTF8.self)
            step(hashes)
            let multiline = at([Self.quote, Self.quote, Self.quote])
            step(multiline ? 3 : 1)
            // A multi-line literal starts on the next line.
            if multiline, byte() == Self.newline { step() }
            let close = [UInt8](repeating: Self.quote, count: multiline ? 3 : 1) + [UInt8](repeating: Self.hash, count: hashes)
            let escape = [Self.backslash] + [UInt8](repeating: Self.hash, count: hashes)
            var text: [UInt8] = []
            while let byte = byte() {
                if at(close) {
                    step(close.count)
                    break
                }
                if !multiline, byte == Self.newline { break }
                if at(escape) {
                    step(escape.count)
                    guard let escaped = self.byte() else { break }
                    switch escaped {
                    case Self.open:
                        step()
                        text += Array(String(SwiftLiterals.interpolation).utf8)
                        code(nested: true)
                    case UInt8(ascii: "n"):
                        step()
                        text.append(Self.newline)
                    default:
                        step()
                        text.append(escaped)
                    }
                    continue
                }
                text.append(byte)
                step()
            }
            var words = String(decoding: text, as: UTF8.self)
            if multiline { words = Self.outdented(words) }
            found.append(SourceLiteral(file: file, line: startLine, text: words, before: before))
        }

        /// A multi-line literal's text without the indentation of its
        /// closing quotes, as Swift reads it.
        private static func outdented(_ text: String) -> String {
            guard let last = text.lastIndex(of: "\n") else { return text }
            let indent = text[text.index(after: last)...]
            guard indent.allSatisfy({ $0 == " " || $0 == "\t" }) else { return text }
            return text[..<last]
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { $0.hasPrefix(indent) ? $0.dropFirst(indent.count) : $0 }
                .joined(separator: "\n")
        }
    }
}
