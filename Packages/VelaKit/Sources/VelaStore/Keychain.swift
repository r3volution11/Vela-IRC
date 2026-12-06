// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import os
import Security
import Synchronization

/// Errors thrown by ``Keychain``.
public struct KeychainError: Error, Sendable, Equatable, CustomStringConvertible {
    public let status: OSStatus
    public let operation: String

    public init(status: OSStatus, operation: String) {
        self.status = status
        self.operation = operation
    }

    public var description: String {
        let message = SecCopyErrorMessageString(status, nil) as String? ?? "OSStatus \(status)"
        return "Keychain \(operation) failed: \(message)"
    }

    /// The person said no when the keychain asked them (or couldn't give
    /// it their password), so asking again at every launch would only nag.
    var wasDeclined: Bool {
        status == errSecUserCanceled || status == errSecAuthFailed
    }
}

/// Thin wrapper over Security.framework for passwords, channel keys, AI and
/// GIF keys, and TLS client identities.
///
/// **Where secrets live.** A build signed with Vela's provisioning profile
/// keeps them in the data protection keychain, in the access group the
/// `VelaKeychainAccessGroup` Info.plist key names (``bundleAccessGroup``),
/// which Vela on every Mac, iPhone and iPad shares. A build without it (a
/// contributor's ad hoc build, or `swift test`) does what Vela did before
/// 2.0: the file-based login keychain on a Mac, the app's default group on
/// iOS. Which one is decided once, on first use, with a single lookup.
///
/// **Moving out of the login keychain.** Earlier versions kept a Mac's
/// secrets in the login keychain. ``setSyncsSecrets(_:)`` moves them to the
/// data protection keychain once, and until it has, reads look in the login
/// keychain too, so nothing goes missing in between.
///
/// **Syncing.** With ``syncsSecrets`` on, secrets are saved as
/// synchronizable items, which iCloud Keychain shares between the devices
/// signed in to the same Apple Account, end-to-end encrypted. Off, they stay
/// on this device. ``setSyncsSecrets(_:)`` turns it on or off.
///
/// Client certificates (identities) stay where they are: in the login
/// keychain on a Mac, on this device only, and never synced.
public final class Keychain: Sendable {
    /// Vela's items. Development builds ("Vela Dev", bundle id ending in
    /// `.dev`) use their own service so they never touch the release app's
    /// secrets. The Mac, iPhone and iPad apps share their bundle IDs, so
    /// their services match and a synced secret is the same item on each.
    public static let shared = Keychain(service: serviceName)

    static var serviceName: String {
        let release = "io.github.r3volution11.Vela"
        guard let id = Bundle.main.bundleIdentifier, id.hasPrefix(release) else { return release }
        return id
    }

    /// Vela's shared keychain access group, from the app's
    /// `VelaKeychainAccessGroup` Info.plist key:
    /// `<team ID>.io.github.r3volution11.Vela.shared`, or `….Vela.dev.shared`
    /// for Vela Dev. Nil when the key is missing or doesn't start with a team
    /// prefix (an ad hoc build leaves `$(AppIdentifierPrefix)` empty).
    public static let bundleAccessGroup: String? = validAccessGroup(
        Bundle.main.object(forInfoDictionaryKey: "VelaKeychainAccessGroup") as? String
    )

    /// `group` if it looks like an access group a signed build could have:
    /// a ten-character team prefix (capital letters and digits), a dot, and
    /// a name.
    static func validAccessGroup(_ group: String?) -> String? {
        guard let group, !group.contains(where: \.isWhitespace) else { return nil }
        let parts = group.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[1].isEmpty, parts[0].count == 10,
              parts[0].allSatisfy({ $0.isASCII && ($0.isUppercase || $0.isNumber) })
        else { return nil }
        return group
    }

    public let service: String
    /// Where the secrets are kept: the real keychain, or memory.
    let store: any SecretStore
    /// Whether secrets sync, and whether the login keychain may still have
    /// some to move. Decided on first use, from what the store remembers.
    private let state = Mutex<State?>(nil)
    /// Held while saving, deleting or moving secrets, so a move never races
    /// a save. Reads don't wait for it.
    private let changes = Mutex(())

    private struct State: Sendable {
        /// Reads prefer synced copies, and saves make them.
        var syncs: Bool
        /// The Mac's login keychain may still have secrets to move.
        var legacyPending: Bool
    }

    private static let log = Logger(subsystem: "io.github.r3volution11.Vela", category: "Keychain")

    /// The real keychain, for `service`. `accessGroup` defaults to the app's
    /// own (``bundleAccessGroup``); one that doesn't look real is ignored.
    public init(service: String, accessGroup: String? = Keychain.bundleAccessGroup) {
        self.service = service
        self.store = SystemSecrets(service: service, accessGroup: Self.validAccessGroup(accessGroup))
    }

    init(service: String = "memory", store: any SecretStore) {
        self.service = service
        self.store = store
    }

    /// A keychain that keeps passwords and channel keys in memory and never
    /// touches the real one, for tests. It can sync (to memory) and has no
    /// client certificates.
    public static func inMemory() -> Keychain {
        Keychain(store: MemorySecrets())
    }

    /// What a stored secret is for. Combined with a network ID (and, for
    /// channel keys, the channel name) to form the Keychain account name.
    public enum SecretPurpose: String, Sendable, CaseIterable {
        case serverPassword
        case saslPassword
        case nickServPassword
        case channelKey
    }

    // MARK: Account names

    /// The Keychain account for a network secret:
    /// `<network-uuid>/<purpose>` or, with a qualifier (the channel name for
    /// `.channelKey`), `<network-uuid>/<purpose>/<qualifier>`.
    public static func account(networkID: UUID, purpose: SecretPurpose, qualifier: String? = nil) -> String {
        var account = "\(networkID.uuidString)/\(purpose.rawValue)"
        if let qualifier, !qualifier.isEmpty {
            account += "/\(qualifier)"
        }
        return account
    }

    /// The Keychain account for a channel key. Pass the case-folded channel
    /// name so the lookup is stable regardless of how the user typed it.
    public static func channelKeyAccount(networkID: UUID, channel: String) -> String {
        account(networkID: networkID, purpose: .channelKey, qualifier: channel)
    }

    /// The Keychain account for a GIF service key you entered in
    /// Settings → Media: `gifs/<service>` (`gifs/klipy`, `gifs/giphy`).
    /// Never settings.json.
    public static func gifServiceKeyAccount(_ service: GIFService) -> String {
        "gifs/\(service.rawValue)"
    }

    // MARK: State

    private var current: State {
        state.withLock { state in
            if let state { return state }
            let initial = initialState()
            state = initial
            return initial
        }
    }

    private func update(_ change: (inout State) -> Void) {
        state.withLock { state in
            var updated = state ?? initialState()
            change(&updated)
            state = updated
        }
    }

    /// From what the store remembers: a device that last synced keeps
    /// reading synced copies until sync is turned off and they're brought
    /// back, even before the app gets round to ``setSyncsSecrets(_:)``.
    private func initialState() -> State {
        State(
            syncs: store.canSync && store.remembers(.syncedSecrets),
            legacyPending: store.hasLegacy && !store.remembers(.movedFromLegacy)
        )
    }

    // MARK: Generic passwords

    /// Stores (or replaces) a secret for `account`: a synced copy while
    /// ``syncsSecrets`` is on (and no copy left on this device only), one on
    /// this device otherwise.
    public func setSecret(_ secret: String, account: String) throws {
        try changes.withLock { _ in
            let state = current
            if state.syncs {
                try store.save(secret, account: account, in: .synced)
                try? store.delete(account, in: .local)
            } else {
                try store.save(secret, account: account, in: .local)
            }
            if state.legacyPending {
                // The new secret replaces the one waiting to move.
                try? store.delete(account, in: .legacy)
            }
        }
    }

    /// The secret stored for `account`, or `nil` if there is none (or the
    /// Keychain is unavailable). While ``syncsSecrets`` is on, the synced
    /// copy if there is one, then one on this device.
    public func secret(account: String) -> String? {
        let state = current
        if state.syncs, let secret = try? store.secret(account, in: .synced) {
            return secret
        }
        if let secret = try? store.secret(account, in: .local) {
            return secret
        }
        if state.legacyPending {
            return try? store.secret(account, in: .legacy)
        }
        return nil
    }

    /// Deletes the secret for `account`; a missing item is not an error.
    ///
    /// While ``syncsSecrets`` is on, that's every copy, the synced one
    /// included, which deletes it on your other devices too: it's for
    /// removing a secret on purpose (a network, a key). With sync off, only
    /// this device's copy goes, and synced copies are left for the others.
    public func deleteSecret(account: String) {
        changes.withLock { _ in
            let state = current
            if state.syncs {
                try? store.delete(account, in: .synced)
            }
            try? store.delete(account, in: .local)
            if state.legacyPending {
                try? store.delete(account, in: .legacy)
            }
        }
    }

    /// All account names stored under this service (synced ones too while
    /// ``syncsSecrets`` is on).
    public func accounts() -> [String] {
        let state = current
        var copies: [SecretCopy] = [.local]
        if state.syncs { copies.insert(.synced, at: 0) }
        if state.legacyPending { copies.append(.legacy) }
        var seen = Set<String>()
        return copies
            .flatMap { (try? store.accounts(in: $0)) ?? [] }
            .filter { seen.insert($0).inserted }
    }

    /// Deletes every secret belonging to a network (passwords and channel
    /// keys). Call when a network is removed.
    public func deleteSecrets(networkID: UUID) {
        let prefix = networkID.uuidString + "/"
        for account in accounts() where account.hasPrefix(prefix) {
            deleteSecret(account: account)
        }
    }

    // MARK: Syncing

    /// Whether secrets sync through iCloud Keychain now: saves make synced
    /// copies, and reads prefer them. Changed by ``setSyncsSecrets(_:)``.
    public var syncsSecrets: Bool {
        current.syncs
    }

    /// Whether this build can sync secrets: it's signed with Vela's shared
    /// access group and the entitlement for it. Decided once, on first use.
    public var canSyncSecrets: Bool {
        store.canSync
    }

    /// Turns syncing secrets through iCloud Keychain on or off, and moves
    /// this device's secrets to match. Pass whether `sync.enabled` and
    /// `sync.passwords` are both on. The app calls it at launch, even with
    /// sync off (it's also what moves a Mac's secrets out of the login
    /// keychain, once), and whenever either setting changes. It goes
    /// through the keychain item by item, so call it off the main thread.
    ///
    /// - **On** moves each secret kept on this device to a synced copy:
    ///   the synced copy is written first, then the one on this device is
    ///   deleted. If a synced copy is already there (another device's, or
    ///   one from before sync was last turned off here), it wins and this
    ///   device's copy is dropped: it's the one every other device already
    ///   uses. Nothing changes in a build that can't sync
    ///   (``canSyncSecrets``).
    /// - **Off** copies each synced secret to this device, then stops
    ///   reading and writing synced copies. It never deletes a synced
    ///   copy, which would delete it on every device.
    ///
    /// Safe to call again, or after being cut short: anything that didn't
    /// move is tried again next time.
    public func setSyncsSecrets(_ on: Bool) {
        moveOutOfLegacyKeychain()
        changes.withLock { _ in
            if on {
                startSyncing()
            } else {
                stopSyncing()
            }
        }
    }

    private func startSyncing() {
        guard store.canSync else { return }
        // Remembered first, so that a move cut short is still finished,
        // or brought back, next time.
        store.remember(.syncedSecrets, true)
        update { $0.syncs = true }
        let accounts: [String]
        do {
            accounts = try store.accounts(in: .local)
        } catch {
            Self.log.error("Couldn't list the secrets to sync: \(String(describing: error), privacy: .public)")
            return
        }
        for account in accounts {
            do {
                guard let secret = try store.secret(account, in: .local) else { continue }
                // False when another device's synced copy is already here,
                // which wins.
                _ = try store.add(secret, account: account, in: .synced)
                try store.delete(account, in: .local)
            } catch {
                Self.log.error("Couldn't sync a secret, so it stays on this device for now: \(String(describing: error), privacy: .public)")
            }
        }
    }

    private func stopSyncing() {
        // Not syncing, unless a last turn off didn't bring everything back.
        guard current.syncs || (store.canSync && store.remembers(.syncedSecrets)) else { return }
        var complete = true
        do {
            for account in try store.accounts(in: .synced) {
                do {
                    guard let secret = try store.secret(account, in: .synced) else { continue }
                    try store.save(secret, account: account, in: .local)
                } catch {
                    complete = false
                    Self.log.error("Couldn't bring a synced secret to this device: \(String(describing: error), privacy: .public)")
                }
            }
        } catch {
            complete = false
            Self.log.error("Couldn't list the synced secrets: \(String(describing: error), privacy: .public)")
        }
        update { $0.syncs = false }
        // Left remembered if anything didn't come back, so the next call
        // tries again. The synced copies are all still there.
        if complete {
            store.remember(.syncedSecrets, false)
        }
    }

    /// Moves a Mac's secrets out of the login keychain, where earlier
    /// versions kept them, into the data protection keychain: each one is
    /// written there (replacing a copy left by a move cut short) before
    /// it's deleted from the login keychain. Once they've all moved, it's
    /// remembered and never looked at again.
    ///
    /// Vela made these items, so reading them doesn't ask. One a
    /// differently signed build made might: if the person says no, that
    /// item stays in the login keychain, and isn't asked about again.
    private func moveOutOfLegacyKeychain() {
        guard current.legacyPending else { return }
        let accounts: [String]
        do {
            accounts = try store.accounts(in: .legacy)
        } catch {
            Self.log.error("Couldn't list the secrets in the login keychain: \(String(describing: error), privacy: .public)")
            return
        }
        var complete = true
        for account in accounts {
            do {
                try changes.withLock { _ in
                    // Nil when a save or delete since took care of it.
                    guard let secret = try store.secret(account, in: .legacy) else { return }
                    try store.save(secret, account: account, in: .local)
                    try store.delete(account, in: .legacy)
                }
            } catch let error as KeychainError where error.wasDeclined {
                Self.log.notice("A secret stays in the login keychain: \(String(describing: error), privacy: .public)")
            } catch {
                complete = false
                Self.log.error("Couldn't move a secret out of the login keychain yet: \(String(describing: error), privacy: .public)")
            }
        }
        if complete {
            store.remember(.movedFromLegacy, true)
            update { $0.legacyPending = false }
        }
    }

    // MARK: Client certificates

    /// Imports a PKCS#12 bundle into the login keychain and returns the
    /// persistent reference of its identity (store it in
    /// ``NetworkConfig/clientCertificateRef``). Re-importing an identity that
    /// is already present returns the existing item's reference. Identities
    /// stay on this device: they never sync.
    public func importPKCS12(_ data: Data, password: String) throws -> Data {
        guard store is SystemSecrets else { throw KeychainError(status: errSecUnimplemented, operation: "PKCS#12 import") }
        let options: [CFString: Any] = [kSecImportExportPassphrase: password]
        var rawItems: CFArray?
        let status = SecPKCS12Import(data as CFData, options as CFDictionary, &rawItems)
        guard status == errSecSuccess else {
            throw KeychainError(status: status, operation: "PKCS#12 import")
        }
        guard let items = rawItems as? [[CFString: Any]],
              let first = items.first(where: { $0[kSecImportItemIdentity] != nil }),
              let identityValue = first[kSecImportItemIdentity],
              CFGetTypeID(identityValue as CFTypeRef) == SecIdentityGetTypeID()
        else {
            throw KeychainError(status: errSecItemNotFound, operation: "PKCS#12 import")
        }
        let identity = identityValue as! SecIdentity  // swiftlint:disable:this force_cast
        let label = first[kSecImportItemLabel] as? String ?? Self.summary(of: identity)

        // On macOS SecPKCS12Import normally adds the items to the default
        // keychain already; adding explicitly covers the case where it did
        // not, and duplicate errors fall through to a lookup.
        var addQuery: [CFString: Any] = [
            kSecValueRef: identity,
            kSecReturnPersistentRef: true,
            kSecUseDataProtectionKeychain: false,
        ]
        if let label { addQuery[kSecAttrLabel] = label }
        var added: CFTypeRef?
        let addStatus = SecItemAdd(addQuery as CFDictionary, &added)
        if addStatus == errSecSuccess, let reference = added as? Data {
            return reference
        }
        guard addStatus == errSecSuccess || addStatus == errSecDuplicateItem else {
            throw KeychainError(status: addStatus, operation: "identity save")
        }

        let lookup: [CFString: Any] = [
            kSecClass: kSecClassIdentity,
            kSecValueRef: identity,
            kSecReturnPersistentRef: true,
            kSecUseDataProtectionKeychain: false,
        ]
        var found: CFTypeRef?
        let lookupStatus = SecItemCopyMatching(lookup as CFDictionary, &found)
        guard lookupStatus == errSecSuccess, let reference = found as? Data else {
            throw KeychainError(status: lookupStatus, operation: "identity lookup")
        }
        return reference
    }

    /// Resolves a persistent reference to its identity, or `nil` if the item
    /// no longer exists.
    public func identity(persistentRef: Data) -> SecIdentity? {
        guard store is SystemSecrets else { return nil }
        let query: [CFString: Any] = [
            kSecValuePersistentRef: persistentRef,
            kSecReturnRef: true,
            kSecUseDataProtectionKeychain: false,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let result,
              CFGetTypeID(result) == SecIdentityGetTypeID()
        else { return nil }
        return (result as! SecIdentity)  // swiftlint:disable:this force_cast
    }

    /// Every identity (certificate + private key) the user can pick as a
    /// client certificate, labelled for display.
    public func identities() -> [(label: String, persistentRef: Data)] {
        guard store is SystemSecrets else { return [] }
        let query: [CFString: Any] = [
            kSecClass: kSecClassIdentity,
            kSecMatchLimit: kSecMatchLimitAll,
            kSecReturnAttributes: true,
            kSecReturnRef: true,
            kSecReturnPersistentRef: true,
            kSecUseDataProtectionKeychain: false,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let items = result as? [[CFString: Any]]
        else { return [] }
        return items.compactMap { item in
            guard let reference = item[kSecValuePersistentRef] as? Data else { return nil }
            var label = item[kSecAttrLabel] as? String
            if label?.isEmpty ?? true, let ref = item[kSecValueRef],
               CFGetTypeID(ref as CFTypeRef) == SecIdentityGetTypeID()
            {
                label = Self.summary(of: ref as! SecIdentity)  // swiftlint:disable:this force_cast
            }
            return (label: label ?? "Unnamed identity", persistentRef: reference)
        }
        .sorted { $0.label.localizedStandardCompare($1.label) == .orderedAscending }
    }

    private static func summary(of identity: SecIdentity) -> String? {
        var certificate: SecCertificate?
        guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess, let certificate else {
            return nil
        }
        return SecCertificateCopySubjectSummary(certificate) as String?
    }
}
