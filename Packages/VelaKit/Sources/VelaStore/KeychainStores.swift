// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Security
import Synchronization

/// Which copy of a secret a ``SecretStore`` call is about. A secret can
/// have more than one for a while (when sync is turned on or off, or while
/// a Mac's secrets move out of the legacy keychain); ``Keychain`` decides
/// which to read and write.
enum SecretCopy: Sendable, Hashable, CaseIterable {
    /// Stays on this device: in the data protection keychain without
    /// iCloud, or in the login keychain on a Mac that can't use that.
    case local
    /// Syncs through iCloud Keychain (`kSecAttrSynchronizable`).
    case synced
    /// The Mac's file-based login keychain, where Vela kept secrets before
    /// it could use the data protection keychain. Only read to move them out.
    case legacy
}

/// What a keychain remembers between launches.
enum KeychainMark: String, Sendable, CaseIterable {
    /// This Mac's secrets have moved out of the legacy keychain.
    case movedFromLegacy
    /// This device's secrets were last set to sync, so turning sync off has
    /// synced copies to bring back.
    case syncedSecrets
}

/// Where a ``Keychain`` keeps passwords: the real keychain
/// (``SystemSecrets``) or memory, for tests (``MemorySecrets``). A store
/// only keeps copies; the keychain decides which copy to use.
protocol SecretStore: Sendable {
    /// Whether it can keep ``SecretCopy/synced`` copies.
    var canSync: Bool { get }
    /// Whether there's a legacy keychain with secrets that may still need
    /// to move (``SecretCopy/legacy``).
    var hasLegacy: Bool { get }

    /// The secret in that copy, or nil when there's none. Throws when the
    /// keychain won't say, which isn't the same as there being none.
    func secret(_ account: String, in copy: SecretCopy) throws -> String?
    /// Saves the secret, replacing that copy if there is one.
    func save(_ secret: String, account: String, in copy: SecretCopy) throws
    /// Adds the copy unless there's one already, which is left as it is.
    /// Returns false when there was one.
    func add(_ secret: String, account: String, in copy: SecretCopy) throws -> Bool
    /// Deletes that copy. A missing one is fine.
    func delete(_ account: String, in copy: SecretCopy) throws
    /// The accounts with that copy.
    func accounts(in copy: SecretCopy) throws -> [String]

    func remembers(_ mark: KeychainMark) -> Bool
    func remember(_ mark: KeychainMark, _ value: Bool)
}

// MARK: - The real keychain

/// The real keychain, for one service.
///
/// It uses the data protection keychain, in Vela's shared access group,
/// when this build has the entitlement for it: a build signed with Vela's
/// provisioning profile. Otherwise it does what Vela did before 2.0, so
/// contributors' ad hoc builds and `swift test` keep working: the
/// file-based login keychain on a Mac, the app's default group on iOS.
/// Which one is decided once, on first use, with a single lookup.
final class SystemSecrets: SecretStore {
    let service: String
    /// The access group asked for, already checked to look like one.
    let accessGroup: String?
    private let decided = Mutex<Place?>(nil)

    /// Where this build's secrets live.
    enum Place: Sendable, Equatable {
        /// The Mac's file-based login keychain.
        case fileBased
        /// The data protection keychain, in `group`, or the app's default
        /// group when nil (iOS without Vela's access group).
        case dataProtection(group: String?)
    }

    init(service: String, accessGroup: String?) {
        self.service = service
        self.accessGroup = accessGroup
    }

    var place: Place {
        decided.withLock { decided in
            if let decided { return decided }
            let place = Self.place(service: service, accessGroup: accessGroup)
            if place == .fileBased, remembers(.movedFromLegacy) {
                // Back in the login keychain (a build without the
                // entitlement), so whatever's saved now has to move again
                // when the data protection keychain is back.
                remember(.movedFromLegacy, false)
            }
            decided = place
            return place
        }
    }

    var canSync: Bool {
        if case .dataProtection(group: .some) = place { return true }
        return false
    }

    var hasLegacy: Bool {
        #if os(macOS)
        if case .dataProtection = place { return true }
        #endif
        return false
    }

    /// The data protection keychain in `accessGroup` when this build may use
    /// it; otherwise the fallback.
    private static func place(service: String, accessGroup: String?) -> Place {
        if let accessGroup, dataProtectionAnswers(service: service, group: accessGroup) {
            return .dataProtection(group: accessGroup)
        }
        #if os(macOS)
        return .fileBased
        #else
        return .dataProtection(group: nil)
        #endif
    }

    /// One lookup in the access group. Only a missing entitlement means no:
    /// anything else (found, not found, a locked device) means the build is
    /// allowed in, and falling back for a passing reason would hide the
    /// secrets already there.
    private static func dataProtectionAnswers(service: String, group: String) -> Bool {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecUseDataProtectionKeychain: true,
            kSecAttrAccessGroup: group,
            kSecAttrSynchronizable: kSecAttrSynchronizableAny,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        return SecItemCopyMatching(query as CFDictionary, nil) != errSecMissingEntitlement
    }

    // MARK: Queries

    /// The query for `copy` (one account, or all of them), or nil when this
    /// build has no such copy.
    private func query(_ copy: SecretCopy, account: String? = nil) -> [CFString: Any]? {
        var query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
        ]
        if let account { query[kSecAttrAccount] = account }
        switch (copy, place) {
        case (.local, .fileBased):
            query[kSecUseDataProtectionKeychain] = false
        #if os(macOS)
        case (.legacy, .dataProtection):
            query[kSecUseDataProtectionKeychain] = false
        #endif
        case (.local, .dataProtection(let group)):
            Self.dataProtection(&query, group: group, synced: false)
        case (.synced, .dataProtection(let group?)):
            // Only in Vela's shared group, which every Vela device reads.
            Self.dataProtection(&query, group: group, synced: true)
        default:
            return nil
        }
        return query
    }

    private static func dataProtection(_ query: inout [CFString: Any], group: String?, synced: Bool) {
        query[kSecUseDataProtectionKeychain] = true
        if let group { query[kSecAttrAccessGroup] = group }
        query[kSecAttrSynchronizable] = synced
    }

    private func attributesToAdd(_ query: [CFString: Any], secret: String, account: String) -> [CFString: Any] {
        var add = query
        add[kSecValueData] = Data(secret.utf8)
        add[kSecAttrLabel] = "Vela (\(account))"
        if query[kSecUseDataProtectionKeychain] as? Bool == true {
            // Readable once the device has been unlocked after starting up,
            // so a reconnect in the background still has its password. Not
            // "this device only", which couldn't sync.
            add[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlock
        }
        return add
    }

    // MARK: SecretStore

    func secret(_ account: String, in copy: SecretCopy) throws -> String? {
        guard var query = query(copy, account: account) else { return nil }
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw KeychainError(status: status, operation: "read")
        }
        return String(data: data, encoding: .utf8)
    }

    func save(_ secret: String, account: String, in copy: SecretCopy) throws {
        guard let query = query(copy, account: account) else {
            throw KeychainError(status: errSecUnimplemented, operation: "save")
        }
        let update: [CFString: Any] = [kSecValueData: Data(secret.utf8)]
        var status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(attributesToAdd(query, secret: secret, account: account) as CFDictionary, nil)
            if status == errSecDuplicateItem {
                // Added by another thread in between.
                status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
            }
        }
        guard status == errSecSuccess else {
            throw KeychainError(status: status, operation: "save")
        }
    }

    func add(_ secret: String, account: String, in copy: SecretCopy) throws -> Bool {
        guard let query = query(copy, account: account) else {
            throw KeychainError(status: errSecUnimplemented, operation: "save")
        }
        let status = SecItemAdd(attributesToAdd(query, secret: secret, account: account) as CFDictionary, nil)
        if status == errSecDuplicateItem { return false }
        guard status == errSecSuccess else {
            throw KeychainError(status: status, operation: "save")
        }
        return true
    }

    func delete(_ account: String, in copy: SecretCopy) throws {
        guard let query = query(copy, account: account) else { return }
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError(status: status, operation: "delete")
        }
    }

    func accounts(in copy: SecretCopy) throws -> [String] {
        guard var query = query(copy) else { return [] }
        query[kSecReturnAttributes] = true
        query[kSecMatchLimit] = kSecMatchLimitAll
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let items = result as? [[CFString: Any]] else {
            throw KeychainError(status: status, operation: "list")
        }
        return items.compactMap { $0[kSecAttrAccount] as? String }
    }

    // MARK: Marks

    /// In user defaults: a fact about this install, not a preference.
    private func defaultsKey(_ mark: KeychainMark) -> String {
        "Vela.keychain.\(mark.rawValue).\(service)"
    }

    func remembers(_ mark: KeychainMark) -> Bool {
        UserDefaults.standard.bool(forKey: defaultsKey(mark))
    }

    func remember(_ mark: KeychainMark, _ value: Bool) {
        if value {
            UserDefaults.standard.set(true, forKey: defaultsKey(mark))
        } else {
            UserDefaults.standard.removeObject(forKey: defaultsKey(mark))
        }
    }
}

// MARK: - Memory

/// The passwords of a ``Keychain/inMemory()`` keychain, which never touches
/// the real one. Tests can make one that can't sync, or one with a legacy
/// keychain to move out of, put copies where they like, and make a copy
/// fail to see that nothing is lost.
final class MemorySecrets: SecretStore {
    let canSync: Bool
    let hasLegacy: Bool
    private let contents = Mutex(Contents())

    private struct Contents {
        var items: [SecretCopy: [String: String]] = [:]
        var marks: Set<KeychainMark> = []
        /// Copies whose items can't be read or written, and the error.
        var failing: [SecretCopy: OSStatus] = [:]
    }

    init(canSync: Bool = true, hasLegacy: Bool = false) {
        self.canSync = canSync
        self.hasLegacy = hasLegacy
    }

    /// Makes every read and write of an item in `copy` fail with `status`,
    /// as a keychain that won't answer would (or a person who says no when
    /// it asks), until it's set back with nil. Listing still works.
    func fail(_ copy: SecretCopy, with status: OSStatus? = errSecNotAvailable) {
        contents.withLock { $0.failing[copy] = status }
    }

    /// Whether this store has `copy` at all.
    private func has(_ copy: SecretCopy) -> Bool {
        switch copy {
        case .local: true
        case .synced: canSync
        case .legacy: hasLegacy
        }
    }

    private func check(_ copy: SecretCopy, _ contents: Contents, _ operation: String) throws {
        guard has(copy) else { throw KeychainError(status: errSecUnimplemented, operation: operation) }
        if let status = contents.failing[copy] {
            throw KeychainError(status: status, operation: operation)
        }
    }

    func secret(_ account: String, in copy: SecretCopy) throws -> String? {
        guard has(copy) else { return nil }
        return try contents.withLock { contents in
            try check(copy, contents, "read")
            return contents.items[copy]?[account]
        }
    }

    /// Puts a copy straight in, as another device or an earlier version
    /// would have. For tests.
    func put(_ secret: String?, account: String, in copy: SecretCopy) {
        contents.withLock { $0.items[copy, default: [:]][account] = secret }
    }

    /// What's in `copy`, read straight from the store. For tests.
    func peek(_ account: String, in copy: SecretCopy) -> String? {
        contents.withLock { $0.items[copy]?[account] }
    }

    func save(_ secret: String, account: String, in copy: SecretCopy) throws {
        try contents.withLock { contents in
            try check(copy, contents, "save")
            contents.items[copy, default: [:]][account] = secret
        }
    }

    func add(_ secret: String, account: String, in copy: SecretCopy) throws -> Bool {
        try contents.withLock { contents in
            try check(copy, contents, "save")
            if contents.items[copy]?[account] != nil { return false }
            contents.items[copy, default: [:]][account] = secret
            return true
        }
    }

    func delete(_ account: String, in copy: SecretCopy) throws {
        guard has(copy) else { return }
        try contents.withLock { contents in
            try check(copy, contents, "delete")
            contents.items[copy]?[account] = nil
        }
    }

    func accounts(in copy: SecretCopy) throws -> [String] {
        guard has(copy) else { return [] }
        return contents.withLock { contents in
            contents.items[copy].map { Array($0.keys) } ?? []
        }
    }

    func remembers(_ mark: KeychainMark) -> Bool {
        contents.withLock { $0.marks.contains(mark) }
    }

    func remember(_ mark: KeychainMark, _ value: Bool) {
        contents.withLock { contents in
            if value { contents.marks.insert(mark) } else { contents.marks.remove(mark) }
        }
    }
}
