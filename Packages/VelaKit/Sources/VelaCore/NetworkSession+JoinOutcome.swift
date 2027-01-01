// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaFoundation
import VelaIRC

// What became of a JOIN, and of the nickname and login Vela connected
// with, as the server said: for Quick Connect (`ChannelDiscovery.join`) to
// say why in plain words. The server console still shows the server's own
// words.

/// Why a server didn't let you into a channel, or sent you to another.
nonisolated public enum JoinRefusal: Sendable, Equatable {
    /// 477: only registered (logged-in) nicknames may join (+r).
    case needsRegisteredNick(reason: String)
    /// 474: you're banned from it.
    case banned(reason: String)
    /// 473: it's invite-only (+i).
    case inviteOnly(reason: String)
    /// 475: it needs a key (+k).
    case needsKey(reason: String)
    /// 471: it's full (+l).
    case full(reason: String)
    /// 470: the server sent you to another channel instead (Libera.Chat
    /// forwards some channels' visitors).
    case forwarded(to: String)
    /// Any other refusal: no such channel (403), too many channels (405),
    /// a TLS-only channel (489), and the like.
    case other(code: String, reason: String)
}

/// The nickname a server turned down while connecting, when no other was
/// left to try (``NetworkSession/nickRequest``).
nonisolated public struct NickRefusal: Sendable, Equatable {
    public var nick: String
    /// 433 (in use), 432 (not allowed), 436 or 437 (unavailable for now).
    public var code: String
    /// The server's words.
    public var reason: String

    public var isInUse: Bool { code == IRCNumeric.nicknameInUse || code == IRCNumeric.nickCollision || code == IRCNumeric.unavailableResource }
}

/// Why logging in to an account (SASL) didn't work while connecting: the
/// server turned the account and password down (904), or closed the
/// connection while logging in, or it has no logins to offer. Or, before
/// connecting, the password the network logs in with isn't on this device
/// (``passwordMissing``).
nonisolated public struct LoginRefusal: Sendable, Equatable {
    /// The server's words (or Vela's, when the server had no SASL).
    public var reason: String
    /// Whether the server offers SASL logins at all.
    public var isOffered: Bool
    /// The login was a client certificate (SASL EXTERNAL), not an account
    /// and password.
    public var usesCertificate: Bool
    /// The network logs in with a password (SASL, or a server password
    /// such as a bouncer's) that isn't in this device's keychain, so Vela
    /// didn't connect at all.
    public var isPasswordMissing: Bool
    /// The missing password may still be on its way from another device:
    /// passwords sync here, through iCloud Keychain. Vela keeps looking
    /// for it (``AppModel/watchForPasswords()``).
    public var mayArrive: Bool

    public init(reason: String, isOffered: Bool, usesCertificate: Bool = false, isPasswordMissing: Bool = false, mayArrive: Bool = false) {
        self.reason = reason
        self.isOffered = isOffered
        self.usesCertificate = usesCertificate
        self.isPasswordMissing = isPasswordMissing
        self.mayArrive = mayArrive
    }

    /// The network's login needs a password this device doesn't have, and
    /// passwords don't sync here: none was entered.
    public static let passwordMissing = LoginRefusal(reason: "No password saved", isOffered: true, isPasswordMissing: true)

    /// The same where passwords sync: it may not have arrived from another
    /// device through iCloud Keychain yet.
    public static let passwordNotHereYet = LoginRefusal(reason: "No password saved", isOffered: true, isPasswordMissing: true, mayArrive: true)

    /// What went wrong, in a few words, for the connection bubble:
    /// "Libera.Chat didn't accept your login".
    public func summary(network: String) -> String {
        if mayArrive { return "Waiting for \(network)'s password from iCloud" }
        if isPasswordMissing { return "\(network) needs your password" }
        return isOffered ? "\(network) didn't accept your login" : "\(network) doesn't offer logging in"
    }

    /// What the network's console says when the connection stops for it:
    /// what happened, that Vela stopped rather than join without logging
    /// in, and how to put it right.
    public func explanation(network: String) -> String {
        if isPasswordMissing {
            return "Vela doesn't have your password for \(network) on this \(DeviceWords.device), so it didn't connect rather than join without logging you in. "
                + (mayArrive
                    ? "It may be on its way from another device through iCloud Keychain: Vela connects as soon as it's here. Or enter it in Edit Network…, which also changes it on your other devices."
                    : "Enter it in Edit Network… and Vela connects.")
        }
        let problem = if !isOffered {
            "\(network) doesn't offer logging in as you connect"
        } else if usesCertificate {
            "\(network) didn't accept your client certificate"
        } else {
            "\(network) didn't accept your account and password"
        }
        let fix = if !isOffered {
            "Turn the login off in Edit Network… to connect without it, or choose Reconnect to try again."
        } else if usesCertificate {
            "Check the certificate in Edit Network… (your account needs its fingerprint), or choose Reconnect to try again."
        } else {
            "Correct them in Edit Network… and Vela connects again, or choose Reconnect to try again."
        }
        return "\(problem), so Vela stopped connecting rather than join without logging you in. \(fix)"
    }
}

extension NetworkSession {
    /// Notes a numeric that answers a JOIN, or turns down the nickname
    /// while connecting. `params` are without your own nick.
    func noteJoinOutcome(_ command: String, _ params: [String]) {
        switch command {
        case "470":   // ERR_LINKCHANNEL: <from> <to> :Forwarding to another channel
            guard params.count >= 2 else { return }
            joinRefusals[fold(params[0])] = .forwarded(to: params[1])
        case IRCNumeric.needReggedNick, IRCNumeric.bannedFromChan, IRCNumeric.inviteOnlyChan,
             IRCNumeric.badChannelKey, IRCNumeric.channelIsFull, IRCNumeric.noSuchChannel,
             IRCNumeric.tooManyChannels, "479", "489", "520":
            guard let channel = params.first, isupport.isChannel(channel) else { return }
            let reason = params.count >= 2 ? params[params.count - 1] : ""
            joinRefusals[fold(channel)] = switch command {
            case IRCNumeric.needReggedNick: .needsRegisteredNick(reason: reason)
            case IRCNumeric.bannedFromChan: .banned(reason: reason)
            case IRCNumeric.inviteOnlyChan: .inviteOnly(reason: reason)
            case IRCNumeric.badChannelKey: .needsKey(reason: reason)
            case IRCNumeric.channelIsFull: .full(reason: reason)
            default: .other(code: command, reason: reason)
            }
        default:
            break
        }
    }

    /// Forgets why `channel` was turned away, before asking again.
    func forgetJoinRefusal(_ channel: String) {
        joinRefusals[fold(channel)] = nil
    }
}
