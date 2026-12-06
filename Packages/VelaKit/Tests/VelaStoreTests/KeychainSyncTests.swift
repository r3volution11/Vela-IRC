// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Security
import Testing
@testable import VelaStore

/// Secrets syncing through iCloud Keychain, turned on and off, in a memory
/// store that keeps each copy apart: this device's (`.local`) and the
/// synced one (`.synced`). A new `Keychain` over the same store is the app
/// launching again.
@Suite struct KeychainSyncTests {
    let network = UUID()
    var sasl: String { Keychain.account(networkID: network, purpose: .saslPassword) }
    var server: String { Keychain.account(networkID: network, purpose: .serverPassword) }
    let aiKey = Keychain.aiProviderKeyAccount("anthropic")

    @Test func offUntilTurnedOnSecretsStayOnThisDevice() throws {
        let store = MemorySecrets()
        let keychain = Keychain(store: store)
        #expect(keychain.canSyncSecrets)
        #expect(!keychain.syncsSecrets)

        try keychain.setSecret("hunter2", account: sasl)
        #expect(store.peek(sasl, in: .local) == "hunter2")
        #expect(store.peek(sasl, in: .synced) == nil)
        #expect(Keychain.inMemory().canSyncSecrets)
    }

    @Test func turningOnMovesThisDevicesSecretsToSyncedCopies() throws {
        let store = MemorySecrets()
        let keychain = Keychain(store: store)
        try keychain.setSecret("hunter2", account: sasl)
        try keychain.setSecret("sk-ant", account: aiKey)

        keychain.setSyncsSecrets(true)
        #expect(keychain.syncsSecrets)
        #expect(store.peek(sasl, in: .synced) == "hunter2")
        #expect(store.peek(aiKey, in: .synced) == "sk-ant")
        #expect(store.peek(sasl, in: .local) == nil)
        #expect(store.peek(aiKey, in: .local) == nil)
        #expect(keychain.secret(account: sasl) == "hunter2")

        // Again changes nothing.
        keychain.setSyncsSecrets(true)
        #expect(store.peek(sasl, in: .synced) == "hunter2")
        #expect(keychain.secret(account: sasl) == "hunter2")
    }

    /// Another device's synced secret is already on all of them, so it wins
    /// over this device's when sync is first turned on.
    @Test func anotherDevicesSyncedCopyWinsWhenTurningOn() throws {
        let store = MemorySecrets()
        store.put("theirs", account: sasl, in: .synced)
        let keychain = Keychain(store: store)
        try keychain.setSecret("mine", account: sasl)
        #expect(keychain.secret(account: sasl) == "mine")

        keychain.setSyncsSecrets(true)
        #expect(keychain.secret(account: sasl) == "theirs")
        #expect(store.peek(sasl, in: .synced) == "theirs")
        #expect(store.peek(sasl, in: .local) == nil)
    }

    @Test func whileOnSavesSyncAndReadsPreferTheSyncedCopy() throws {
        let store = MemorySecrets()
        let keychain = Keychain(store: store)
        keychain.setSyncsSecrets(true)

        try keychain.setSecret("hunter2", account: sasl)
        #expect(store.peek(sasl, in: .synced) == "hunter2")
        #expect(store.peek(sasl, in: .local) == nil)

        // A copy left on this device is replaced, not left behind.
        store.put("stale", account: server, in: .local)
        try keychain.setSecret("fresh", account: server)
        #expect(store.peek(server, in: .synced) == "fresh")
        #expect(store.peek(server, in: .local) == nil)

        // The synced copy first, then this device's.
        store.put("synced", account: aiKey, in: .synced)
        store.put("local", account: aiKey, in: .local)
        #expect(keychain.secret(account: aiKey) == "synced")
        store.put(nil, account: aiKey, in: .synced)
        #expect(keychain.secret(account: aiKey) == "local")
    }

    @Test func turningOffCopiesSyncedSecretsBackAndNeverDeletesThem() throws {
        let store = MemorySecrets()
        let keychain = Keychain(store: store)
        keychain.setSyncsSecrets(true)
        try keychain.setSecret("hunter2", account: sasl)
        store.put("from my iPhone", account: aiKey, in: .synced)

        keychain.setSyncsSecrets(false)
        #expect(!keychain.syncsSecrets)
        #expect(store.peek(sasl, in: .local) == "hunter2")
        #expect(store.peek(aiKey, in: .local) == "from my iPhone")
        // Still there for the other devices.
        #expect(store.peek(sasl, in: .synced) == "hunter2")
        #expect(store.peek(aiKey, in: .synced) == "from my iPhone")
        #expect(keychain.secret(account: sasl) == "hunter2")
    }

    @Test func whileOffChangesStayOnThisDevice() throws {
        let store = MemorySecrets()
        let keychain = Keychain(store: store)
        keychain.setSyncsSecrets(true)
        try keychain.setSecret("hunter2", account: sasl)
        try keychain.setSecret("sk-ant", account: aiKey)
        keychain.setSyncsSecrets(false)

        try keychain.setSecret("changed here", account: sasl)
        #expect(store.peek(sasl, in: .local) == "changed here")
        #expect(store.peek(sasl, in: .synced) == "hunter2")

        // Deleting with sync off deletes only this device's copy, never the
        // synced one, which would delete it on every device.
        keychain.deleteSecret(account: aiKey)
        #expect(keychain.secret(account: aiKey) == nil)
        #expect(store.peek(aiKey, in: .synced) == "sk-ant")
        keychain.deleteSecrets(networkID: network)
        #expect(store.peek(sasl, in: .synced) == "hunter2")

        // And synced copies aren't read with sync off.
        store.put("someone else's", account: server, in: .synced)
        #expect(keychain.secret(account: server) == nil)
    }

    /// Deleting on purpose (a network removed) while sync is on deletes
    /// every copy, so it goes from the other devices too.
    @Test func deletingWhileOnRemovesEveryCopy() throws {
        let store = MemorySecrets()
        let keychain = Keychain(store: store)
        keychain.setSyncsSecrets(true)
        store.put("synced", account: sasl, in: .synced)
        store.put("local", account: sasl, in: .local)
        store.put("synced", account: server, in: .synced)
        let channel = Keychain.channelKeyAccount(networkID: network, channel: "#vela")
        store.put("key", account: channel, in: .local)

        keychain.deleteSecret(account: sasl)
        #expect(store.peek(sasl, in: .synced) == nil)
        #expect(store.peek(sasl, in: .local) == nil)

        keychain.deleteSecrets(networkID: network)
        #expect(store.peek(server, in: .synced) == nil)
        #expect(store.peek(channel, in: .local) == nil)
        #expect(keychain.accounts().isEmpty)
    }

    @Test func accountsWhileOnListEachAccountOnce() {
        let store = MemorySecrets()
        let keychain = Keychain(store: store)
        store.put("a", account: sasl, in: .synced)
        store.put("b", account: sasl, in: .local)
        store.put("c", account: aiKey, in: .local)
        store.put("d", account: server, in: .synced)
        #expect(Set(keychain.accounts()) == [sasl, aiKey])

        keychain.setSyncsSecrets(true)
        let accounts = keychain.accounts()
        #expect(accounts.count == 3)
        #expect(Set(accounts) == [sasl, aiKey, server])
    }

    /// A device that last synced reads synced copies from the first read
    /// after launching, before the app gets round to `setSyncsSecrets`.
    @Test func syncingIsRememberedAcrossLaunches() throws {
        let store = MemorySecrets()
        let first = Keychain(store: store)
        first.setSyncsSecrets(true)
        try first.setSecret("hunter2", account: sasl)

        let second = Keychain(store: store)
        #expect(second.syncsSecrets)
        #expect(second.secret(account: sasl) == "hunter2")
        second.setSyncsSecrets(false)

        let third = Keychain(store: store)
        #expect(!third.syncsSecrets)
        #expect(third.secret(account: sasl) == "hunter2")
        #expect(store.peek(sasl, in: .local) == "hunter2")
    }

    /// With sync never turned on here, another device's synced secrets
    /// aren't copied to this one, nor read.
    @Test func offWithoutHavingSyncedTakesNothingFromOtherDevices() {
        let store = MemorySecrets()
        store.put("theirs", account: aiKey, in: .synced)
        let keychain = Keychain(store: store)
        keychain.setSyncsSecrets(false)
        #expect(store.peek(aiKey, in: .local) == nil)
        #expect(keychain.secret(account: aiKey) == nil)
        #expect(keychain.accounts().isEmpty)
    }

    /// A contributor's ad hoc build, or one without Vela's access group.
    @Test func aBuildThatCantSyncKeepsSecretsOnThisDevice() throws {
        let store = MemorySecrets(canSync: false)
        let keychain = Keychain(store: store)
        #expect(!keychain.canSyncSecrets)
        keychain.setSyncsSecrets(true)
        #expect(!keychain.syncsSecrets)
        try keychain.setSecret("hunter2", account: sasl)
        #expect(store.peek(sasl, in: .local) == "hunter2")
        #expect(!store.remembers(.syncedSecrets))
    }

    @Test func aSecretThatCantSyncYetStaysOnThisDevice() throws {
        let store = MemorySecrets()
        let keychain = Keychain(store: store)
        try keychain.setSecret("hunter2", account: sasl)

        store.fail(.synced)
        keychain.setSyncsSecrets(true)
        #expect(store.peek(sasl, in: .local) == "hunter2")
        #expect(keychain.secret(account: sasl) == "hunter2")

        // Tried again next time.
        store.fail(.synced, with: nil)
        keychain.setSyncsSecrets(true)
        #expect(store.peek(sasl, in: .synced) == "hunter2")
        #expect(store.peek(sasl, in: .local) == nil)
    }

    @Test func aSecretThatCantComeBackYetIsTriedAgain() throws {
        let store = MemorySecrets()
        let keychain = Keychain(store: store)
        keychain.setSyncsSecrets(true)
        try keychain.setSecret("hunter2", account: sasl)

        store.fail(.local)
        keychain.setSyncsSecrets(false)
        #expect(!keychain.syncsSecrets)
        #expect(store.peek(sasl, in: .synced) == "hunter2")
        #expect(store.remembers(.syncedSecrets))

        store.fail(.local, with: nil)
        keychain.setSyncsSecrets(false)
        #expect(store.peek(sasl, in: .local) == "hunter2")
        #expect(!store.remembers(.syncedSecrets))
        #expect(keychain.secret(account: sasl) == "hunter2")
    }

    /// Turning sync on joins the secrets already in iCloud Keychain, every
    /// time: a password changed here while sync was off gives way to the
    /// synced copy when sync is turned back on.
    @Test func turningOnAgainTakesTheSyncedCopy() throws {
        let store = MemorySecrets()
        let keychain = Keychain(store: store)
        keychain.setSyncsSecrets(true)
        try keychain.setSecret("synced", account: sasl)
        keychain.setSyncsSecrets(false)
        try keychain.setSecret("changed while off", account: sasl)
        try keychain.setSecret("only here", account: server)

        keychain.setSyncsSecrets(true)
        #expect(keychain.secret(account: sasl) == "synced")
        #expect(keychain.secret(account: server) == "only here")
        #expect(store.peek(server, in: .synced) == "only here")
    }

    /// Saves from another thread while sync is turned on, then off, all
    /// land: each secret reads as last saved, wherever it was saved.
    @Test func savesDuringATurnLoseNothing() async throws {
        let store = MemorySecrets()
        let keychain = Keychain(store: store)
        let accounts = (0..<200).map { "account/\($0)" }
        for account in accounts { try keychain.setSecret("first", account: account) }

        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                keychain.setSyncsSecrets(true)
                keychain.setSyncsSecrets(false)
            }
            group.addTask {
                for account in accounts { try? keychain.setSecret("second", account: account) }
            }
        }
        for account in accounts {
            #expect(keychain.secret(account: account) == "second")
        }
    }
}

/// A Mac's secrets moving out of the login keychain, where Vela kept them
/// before it could use the data protection keychain (`.legacy` here).
@Suite struct KeychainLegacyMoveTests {
    let network = UUID()
    var sasl: String { Keychain.account(networkID: network, purpose: .saslPassword) }
    var nickServ: String { Keychain.account(networkID: network, purpose: .nickServPassword) }
    let gifKey = Keychain.gifServiceKeyAccount(.giphy)

    @Test func secretsMoveOnceAndAreReadableBeforeThen() {
        let store = MemorySecrets(hasLegacy: true)
        store.put("hunter2", account: sasl, in: .legacy)
        store.put("giphy", account: gifKey, in: .legacy)
        let keychain = Keychain(store: store)

        // Before the app moves them, reads still find them.
        #expect(keychain.secret(account: sasl) == "hunter2")
        #expect(Set(keychain.accounts()) == [sasl, gifKey])

        keychain.setSyncsSecrets(false)
        #expect(store.peek(sasl, in: .local) == "hunter2")
        #expect(store.peek(gifKey, in: .local) == "giphy")
        #expect(store.peek(sasl, in: .legacy) == nil)
        #expect(store.peek(gifKey, in: .legacy) == nil)
        #expect(store.remembers(.movedFromLegacy))
        #expect(keychain.secret(account: sasl) == "hunter2")

        // Once: the login keychain isn't looked at again.
        store.put("later", account: nickServ, in: .legacy)
        let relaunched = Keychain(store: store)
        relaunched.setSyncsSecrets(false)
        #expect(relaunched.secret(account: nickServ) == nil)
        #expect(store.peek(nickServ, in: .legacy) == "later")
    }

    /// The login keychain's copy is at least as new as one left by a move
    /// cut short, so it replaces it.
    @Test func theLoginKeychainsCopyReplacesOneLeftBehind() {
        let store = MemorySecrets(hasLegacy: true)
        store.put("newer", account: sasl, in: .legacy)
        store.put("older", account: sasl, in: .local)
        let keychain = Keychain(store: store)
        keychain.setSyncsSecrets(false)
        #expect(keychain.secret(account: sasl) == "newer")
        #expect(store.peek(sasl, in: .legacy) == nil)
    }

    @Test func savingOrDeletingBeforeTheMoveReplacesTheOldCopy() throws {
        let store = MemorySecrets(hasLegacy: true)
        store.put("old", account: sasl, in: .legacy)
        store.put("old", account: nickServ, in: .legacy)
        let keychain = Keychain(store: store)

        try keychain.setSecret("new", account: sasl)
        keychain.deleteSecret(account: nickServ)
        #expect(store.peek(sasl, in: .legacy) == nil)
        #expect(store.peek(nickServ, in: .legacy) == nil)

        keychain.setSyncsSecrets(false)
        #expect(keychain.secret(account: sasl) == "new")
        #expect(keychain.secret(account: nickServ) == nil)
    }

    @Test func withSyncOnTheyEndUpSynced() {
        let store = MemorySecrets(hasLegacy: true)
        store.put("hunter2", account: sasl, in: .legacy)
        let keychain = Keychain(store: store)
        keychain.setSyncsSecrets(true)
        #expect(store.peek(sasl, in: .synced) == "hunter2")
        #expect(store.peek(sasl, in: .local) == nil)
        #expect(store.peek(sasl, in: .legacy) == nil)
    }

    @Test func aSecretThatWontMoveYetStaysAndIsTriedAgain() {
        let store = MemorySecrets(hasLegacy: true)
        store.put("hunter2", account: sasl, in: .legacy)
        let keychain = Keychain(store: store)

        store.fail(.local)
        keychain.setSyncsSecrets(false)
        #expect(store.peek(sasl, in: .legacy) == "hunter2")
        #expect(!store.remembers(.movedFromLegacy))
        #expect(keychain.secret(account: sasl) == "hunter2")

        store.fail(.local, with: nil)
        keychain.setSyncsSecrets(false)
        #expect(store.peek(sasl, in: .local) == "hunter2")
        #expect(store.peek(sasl, in: .legacy) == nil)
        #expect(store.remembers(.movedFromLegacy))
    }

    /// An item a differently signed build made asks before it's read. If
    /// the person says no, it stays put and they aren't asked again.
    @Test func aSecretThePersonWontReleaseStaysWithoutAskingAgain() {
        let store = MemorySecrets(hasLegacy: true)
        store.put("hunter2", account: sasl, in: .legacy)
        store.fail(.legacy, with: errSecUserCanceled)
        let keychain = Keychain(store: store)
        keychain.setSyncsSecrets(false)
        #expect(store.peek(sasl, in: .legacy) == "hunter2")
        #expect(store.remembers(.movedFromLegacy))
        #expect(keychain.secret(account: sasl) == nil)
    }
}
