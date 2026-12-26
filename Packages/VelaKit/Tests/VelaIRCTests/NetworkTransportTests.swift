// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Network
import Synchronization
import Testing
@testable import VelaIRC

/// A one-connection plaintext TCP server on 127.0.0.1 (or `address`) for
/// exercising `NetworkTransport` end to end.
private final class LoopbackServer: Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "test.loopback")
    private let state = Mutex<(connection: NWConnection?, received: Data)>((nil, Data()))

    init(address: NWEndpoint.Host = "127.0.0.1") throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: address, port: .any)
        listener = try NWListener(using: parameters)
    }

    /// The address the client connected from.
    var clientHost: NWEndpoint.Host? {
        if case .hostPort(let host, _)? = state.withLock({ $0.connection?.endpoint }) { host } else { nil }
    }

    /// The first TLS record the client sent (its ClientHello), once whole.
    func firstTLSRecord(timeout: Duration = .seconds(10)) async -> [UInt8]? {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            let bytes = [UInt8](state.withLock { $0.received })
            if bytes.count >= 5 {
                let length = 5 + (Int(bytes[3]) << 8 | Int(bytes[4]))
                if bytes.count >= length { return Array(bytes[..<length]) }
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return nil
    }

    /// Starts listening and returns the bound port.
    func start() async throws -> UInt16 {
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { return }
            state.withLock { $0.connection = connection }
            connection.start(queue: queue)
            receive(on: connection)
        }
        return try await withCheckedThrowingContinuation { continuation in
            let resumed = Mutex(false)
            listener.stateUpdateHandler = { [listener] newState in
                switch newState {
                case .ready:
                    if !resumed.withLock({ let was = $0; $0 = true; return was }) {
                        continuation.resume(returning: listener.port?.rawValue ?? 0)
                    }
                case .failed(let error):
                    if !resumed.withLock({ let was = $0; $0 = true; return was }) {
                        continuation.resume(throwing: error)
                    }
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }
    }

    private func receive(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 4096) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data { state.withLock { $0.received.append(data) } }
            if !isComplete && error == nil { receive(on: connection) }
        }
    }

    func waitForConnection(timeout: Duration = .seconds(5)) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if state.withLock({ $0.connection != nil }) { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    func write(_ text: String) async {
        guard let connection = state.withLock({ $0.connection }) else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            connection.send(content: Data(text.utf8), completion: .contentProcessed { _ in continuation.resume() })
        }
    }

    func write(bytes: [UInt8]) async {
        guard let connection = state.withLock({ $0.connection }) else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            connection.send(content: Data(bytes), completion: .contentProcessed { _ in continuation.resume() })
        }
    }

    /// Half-closes the server side (sends FIN).
    func finishWriting() async {
        guard let connection = state.withLock({ $0.connection }) else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            connection.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in
                continuation.resume()
            })
        }
    }

    func receivedText(waitingFor expected: String, timeout: Duration = .seconds(5)) async -> String {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            let text = String(decoding: state.withLock { $0.received }, as: UTF8.self)
            if text.contains(expected) { return text }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return String(decoding: state.withLock { $0.received }, as: UTF8.self)
    }

    func stop() {
        listener.cancel()
        state.withLock { $0.connection }?.cancel()
    }

    /// Stops and waits until the listener has let go of its port, so a
    /// connection to it is refused. Right after `cancel()` the port can
    /// still take a connection: on CI's runner a fixed 50 ms wait wasn't
    /// enough, five times in a row.
    func stopListening() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async { [listener] in
                let resumed = Mutex(false)
                listener.stateUpdateHandler = { newState in
                    switch newState {
                    case .cancelled, .failed:
                        if !resumed.withLock({ let was = $0; $0 = true; return was }) {
                            continuation.resume()
                        }
                    default:
                        break
                    }
                }
                self.stop()
            }
        }
    }
}

@Suite(.timeLimit(.minutes(1))) struct NetworkTransportTests {
    @Test func roundTripsLinesOverLoopback() async throws {
        let server = try LoopbackServer()
        defer { server.stop() }
        let port = try await server.start()

        let transport = NetworkTransport(host: "127.0.0.1", port: port, useTLS: false)
        let stream = try await transport.open()
        #expect(await server.waitForConnection())

        try await transport.send("NICK vela")
        #expect(await server.receivedText(waitingFor: "NICK vela\r\n") == "NICK vela\r\n")

        // Lines split across writes, bare LF, Latin-1 fallback, final line
        // without a terminator before EOF.
        await server.write("PING :one\r\nPRIVMSG #c :sp")
        await server.write("lit\nNOTICE x :")
        await server.write(bytes: [0x63, 0x61, 0x66, 0xE9, 0x0D, 0x0A])
        await server.write("ERROR :bye")
        await server.finishWriting()

        var lines: [String] = []
        for try await line in stream { lines.append(line) }
        #expect(lines == ["PING :one", "PRIVMSG #c :split", "NOTICE x :café", "ERROR :bye"])
        await transport.close()
    }

    @Test func closeFinishesStreamAndRejectsSends() async throws {
        let server = try LoopbackServer()
        defer { server.stop() }
        let port = try await server.start()

        let transport = NetworkTransport(host: "127.0.0.1", port: port, useTLS: false)
        let stream = try await transport.open()
        await transport.close()
        var iterator = stream.makeAsyncIterator()
        #expect(try await iterator.next() == nil)
        await #expect(throws: IRCTransportError.notConnected) { try await transport.send("x") }
        await #expect(throws: IRCTransportError.alreadyOpened) { _ = try await transport.open() }
    }

    @Test func refusedConnectionThrows() async throws {
        // A port freed so nothing listens on it: connecting is refused.
        // With suites side by side another test's server can take the
        // port first, and then the connection works, so it tries again on
        // a fresh port. (A port bound but never listened on was refused at
        // once here but left the connection waiting on CI's runner.)
        for _ in 0..<5 {
            let server = try LoopbackServer()
            let port = try await server.start()
            await server.stopListening()
            let transport = NetworkTransport(host: "127.0.0.1", port: port, useTLS: false)
            do {
                _ = try await transport.open()
                await transport.close()
            } catch is IRCTransportError {
                return
            }
        }
        Issue.record("Every freed port was taken before it could be refused")
    }

    @Test func clientRegistersOverRealTransport() async throws {
        let server = try LoopbackServer()
        defer { server.stop() }
        let port = try await server.start()

        let config = IRCClientConfig(host: "127.0.0.1", port: port, useTLS: false, nick: "vela", floodPolicy: .disabled)
        let client = IRCClient(config: config)
        let events = EventRecorder(client.events)
        await client.connect()
        #expect(await server.waitForConnection())
        #expect(await server.receivedText(waitingFor: "USER").contains("CAP LS 302\r\nNICK vela\r\nUSER vela 0 * vela\r\n"))
        await server.write(":loop CAP * LS :\r\n")
        #expect(await server.receivedText(waitingFor: "CAP END").hasSuffix("CAP END\r\n"))
        await server.write(":loop 001 vela :Welcome\r\nPING :loop\r\n")
        #expect(await events.next { if case .registered(let nick, _) = $0 { nick } else { nil } } == "vela")
        #expect(await server.receivedText(waitingFor: "PONG").hasSuffix("PONG loop\r\n"))
        await client.disconnect(reason: "bye")
        #expect(await server.receivedText(waitingFor: "QUIT").hasSuffix("QUIT bye\r\n"))
    }
}

/// An IPv4 literal on an IPv6-only network (issue #72), end to end over
/// loopback: `::1` stands in for the NAT64 address `getaddrinfo` would
/// give, so no IPv6-only network is needed.
@Suite(.timeLimit(.minutes(1))) struct NetworkTransportNAT64Tests {
    private static let loopback6 = NWEndpoint.Host.ipv6(.loopback)

    @Test func ipv4LiteralConnectsThroughTheAddressGetaddrinfoGives() async throws {
        let server = try LoopbackServer(address: Self.loopback6)
        defer { server.stop() }
        let port = try await server.start()
        let resolver = ResolverSpy(returning: [Self.loopback6])

        let transport = NetworkTransport(host: "127.0.0.1", port: port, useTLS: false, resolveIPv4: resolver.resolve)
        let stream = try await transport.open()
        #expect(await server.waitForConnection())
        #expect(server.clientHost == Self.loopback6)
        #expect(resolver.calls == ["127.0.0.1"])
        // getaddrinfo synthesizes nothing on the main thread.
        #expect(!resolver.askedOnMainThread)
        try await transport.send("NICK vela")
        #expect(await server.receivedText(waitingFor: "NICK vela\r\n") == "NICK vela\r\n")
        await server.write("PING :nat64\r\n")
        var lines = stream.makeAsyncIterator()
        #expect(try await lines.next() == "PING :nat64")
        await transport.close()
    }

    @Test func ipv4LiteralConnectsToItselfWhereIPv4Works() async throws {
        let server = try LoopbackServer()
        defer { server.stop() }
        let port = try await server.start()
        let resolver = ResolverSpy(returning: [.ipv4(.loopback)])

        let transport = NetworkTransport(host: "127.0.0.1", port: port, useTLS: false, resolveIPv4: resolver.resolve)
        _ = try await transport.open()
        #expect(await server.waitForConnection())
        #expect(server.clientHost == .ipv4(.loopback))
        await transport.close()
    }

    @Test(arguments: ["::1", "localhost"])
    func namesAndIPv6LiteralsAreNeverResolved(host: String) async throws {
        let server = try LoopbackServer(address: Self.loopback6)
        defer { server.stop() }
        let port = try await server.start()
        let resolver = ResolverSpy(returning: [.ipv4(.loopback)])

        let transport = NetworkTransport(host: host, port: port, useTLS: false, resolveIPv4: resolver.resolve)
        _ = try await transport.open()
        #expect(await server.waitForConnection())
        #expect(resolver.calls.isEmpty)
        await transport.close()
    }

    @Test func aRefusedNAT64AddressStillFails() async throws {
        // As in `refusedConnectionThrows`: another test's server can take a
        // freed port first, so it tries a few.
        for _ in 0..<5 {
            let server = try LoopbackServer(address: Self.loopback6)
            let port = try await server.start()
            await server.stopListening()
            let transport = NetworkTransport(
                host: "127.0.0.1", port: port, useTLS: false,
                resolveIPv4: ResolverSpy(returning: [Self.loopback6]).resolve
            )
            do {
                _ = try await transport.open()
                await transport.close()
            } catch let error as IRCTransportError {
                guard case .connectionFailed(let reason) = error else {
                    Issue.record("Expected a connection failure, got \(error)")
                    return
                }
                #expect(!reason.isEmpty)
                return
            }
        }
        Issue.record("Every freed port was taken before it could be refused")
    }

    /// A TLS connection to an address sends no server name: RFC 6066 has
    /// no place for an IP address there. That holds for an IPv4 literal
    /// reached through its NAT64 address too, while a name still sends
    /// its own.
    @Test(arguments: [
        ("127.0.0.1", [NWEndpoint.Host.ipv6(.loopback)], nil),
        ("127.0.0.1", [NWEndpoint.Host.ipv4(.loopback)], nil),
        ("localhost", [], "localhost"),
    ] as [(String, [NWEndpoint.Host], String?)])
    func tlsSendsAServerNameOnlyForNames(host: String, resolved: [NWEndpoint.Host], serverName: String?) async throws {
        let listensOn: NWEndpoint.Host = resolved.first.map { if case .ipv4 = $0 { $0 } else { Self.loopback6 } } ?? Self.loopback6
        let server = try LoopbackServer(address: listensOn)
        defer { server.stop() }
        let port = try await server.start()

        let transport = NetworkTransport(
            host: host, port: port, useTLS: true,
            resolveIPv4: ResolverSpy(returning: resolved).resolve
        )
        // The plaintext server never answers the handshake; the ClientHello
        // is all this needs.
        let opening = Task { try await transport.open() }
        let hello = try #require(await server.firstTLSRecord())
        #expect(ClientHello.serverName(in: hello) == .some(serverName))
        await transport.close()
        _ = await opening.result
    }
}

/// Answers `NetworkTransport`'s IPv4 lookups and remembers what it was
/// asked, and whether on the main thread.
private final class ResolverSpy: Sendable {
    private let answer: [NWEndpoint.Host]
    private let asked = Mutex<[(literal: String, onMainThread: Bool)]>([])

    init(returning answer: [NWEndpoint.Host]) {
        self.answer = answer
    }

    var calls: [String] { asked.withLock { $0.map(\.literal) } }
    var askedOnMainThread: Bool { asked.withLock { $0.contains(where: \.onMainThread) } }

    var resolve: ServerEndpoint.IPv4Resolver {
        { [self] literal in
            let text = literal.rawValue.map(String.init).joined(separator: ".")
            asked.withLock { $0.append((text, pthread_main_np() != 0)) }
            return answer
        }
    }
}

/// Reads the server name (SNI) from a TLS ClientHello record.
private enum ClientHello {
    /// `.some(nil)` when the hello has no server name, nil when it can't be read.
    static func serverName(in record: [UInt8]) -> String?? {
        // Record header (5), handshake header (4), version (2), random (32).
        guard record.count > 43, record[0] == 0x16, record[5] == 0x01 else { return nil }
        var index = 43
        func skip(lengthBytes: Int) -> Bool {
            guard index + lengthBytes <= record.count else { return false }
            var length = 0
            for byte in record[index..<(index + lengthBytes)] { length = length << 8 | Int(byte) }
            index += lengthBytes + length
            return index <= record.count
        }
        guard skip(lengthBytes: 1), skip(lengthBytes: 2), skip(lengthBytes: 1) else { return nil } // session, suites, compression
        guard index + 2 <= record.count else { return .some(nil) }
        let end = index + 2 + (Int(record[index]) << 8 | Int(record[index + 1]))
        index += 2
        while index + 4 <= min(end, record.count) {
            let type = Int(record[index]) << 8 | Int(record[index + 1])
            let length = Int(record[index + 2]) << 8 | Int(record[index + 3])
            index += 4
            if type == 0 {
                // server_name_list length (2), name type (1), name length (2), name.
                guard index + 5 <= record.count else { return nil }
                let nameLength = Int(record[index + 3]) << 8 | Int(record[index + 4])
                guard index + 5 + nameLength <= record.count else { return nil }
                return .some(String(decoding: record[(index + 5)..<(index + 5 + nameLength)], as: UTF8.self))
            }
            index += length
        }
        return .some(nil)
    }
}
