// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import VelaFoundation

/// Three-way merges for iCloud sync. Each device keeps its own files (its
/// settings.json, networks.json and Themes); iCloud holds a shared copy; and
/// the copy as it was after this device's last sync (the base) tells what
/// changed on each side since. Whatever changed on one side only is taken
/// from that side, so two devices changing different things never undo each
/// other. When both changed the same thing, the newer change wins.
///
/// Pure functions on values: reading and writing the files, and knowing
/// which side is newer, is `CloudSync`'s.
nonisolated public enum SyncMerge {
    /// Which side's change wins where both changed the same thing.
    public enum Winner: Sendable, Equatable {
        case local, remote
    }

    /// The result of a merge: what this device's file should now hold, and
    /// the shared copy (which is also the next base).
    public struct Merged<Value: Equatable & Sendable>: Equatable, Sendable {
        public var local: Value
        public var remote: Value
    }

    // MARK: settings.json

    /// settings.json, key by key. Keys `scope` keeps on this device are left
    /// as they are on both sides: the device's own values stay, and another
    /// device's in iCloud are passed along untouched.
    ///
    /// - Parameters:
    ///   - base: The shared copy after this device's last sync; nil on its
    ///     first, when everything on both sides counts as a change.
    ///   - remote: The shared copy now; nil when there's none yet.
    ///   - conflicts: Who wins a key both sides changed (by which file was
    ///     saved last; on a device's first sync, the shared copy).
    ///   - restoresRemovals: The first sync after sync was turned back on
    ///     here: keys removed here meanwhile (Reset All Settings, say) come
    ///     back from iCloud rather than being removed everywhere.
    public static func settings(
        base: [String: JSONValue]?,
        local: [String: JSONValue],
        remote: [String: JSONValue]?,
        conflicts: Winner,
        scope: SyncScope,
        restoresRemovals: Bool = false
    ) -> Merged<[String: JSONValue]> {
        let base = base ?? [:]
        let remote = remote ?? [:]
        var local = local
        if restoresRemovals {
            for (key, value) in base where local[key] == nil && scope.syncs(key) { local[key] = value }
        }
        var newLocal = local
        var newRemote = remote
        let keys = Set(base.keys).union(local.keys).union(remote.keys).filter(scope.syncs)
        for key in keys {
            let value = merge(base: base[key], local: local[key], remote: remote[key], conflicts: conflicts)
            newLocal[key] = value
            newRemote[key] = value
        }
        return Merged(local: newLocal, remote: newRemote)
    }

    /// One value, three ways: nil is absent (never set, or removed).
    static func merge(base: JSONValue?, local: JSONValue?, remote: JSONValue?, conflicts: Winner) -> JSONValue? {
        if local == remote { return local }
        if local == base { return remote }
        if remote == base { return local }
        return conflicts == .local ? local : remote
    }

    // MARK: networks.json

    /// The fields of a network that stay on each device: a client
    /// certificate is a reference into this device's keychain, parts and
    /// detaches queued for a bouncer are sent by the device that queued them,
    /// and `syncID` is the shared network a network added here separately
    /// was joined to.
    public static let deviceOnlyNetworkFields: Set<String> = ["clientCertificateRef", "pendingParts", "pendingDetaches", "syncID"]

    /// The result of merging networks.json: this device's list, the
    /// shared list, and the networks removed (kept in the shared copy).
    public struct MergedNetworks: Equatable, Sendable {
        public var local: [JSONValue]
        public var remote: [JSONValue]
        /// Networks someone removed, so every device removes them too:
        /// each with what matches it (`id`, or `parentNetworkID` and
        /// `bouncerNetworkID`), its `name` for people reading the file, and
        /// `removedAt`.
        public var removed: [JSONValue]
    }

    /// How long the shared copy remembers a removed network.
    public static let removalMemory: TimeInterval = 180 * 24 * 60 * 60

    /// networks.json's list, network by network. Each network is its JSON
    /// object, so fields this version doesn't know pass through.
    ///
    /// Networks are matched by `id`, except those a soju bouncer provides
    /// (with `parentNetworkID` and `bouncerNetworkID`): each device makes its
    /// own for the same bouncer network, with its own id, so they're matched
    /// by bouncer and bouncer network, and each device keeps its id.
    ///
    /// A network changed on one side only takes that side's version.
    /// Changed on both, it's merged field by field the same way, and a field
    /// both changed goes to the network modified last (`modifiedAt`). The
    /// device-only fields stay as they are on each side.
    ///
    /// Removing a network takes care, since its history goes with it: a
    /// device removes one only when the shared copy lists it in `removed`
    /// (another device removed it), never just because the shared copy
    /// doesn't have it, which also happens when another device wrote it from
    /// an older copy at the same moment. Such a network is shared again. An
    /// edit made after a removal wins over it, and a shared version older
    /// than the one this device last synced is passed over.
    ///
    /// - Parameter joinsDuplicates: Join networks added here separately to
    ///   the same ones in `remote`, as a first sync does: the shared copy is
    ///   another than the one this device last synced (a new device's, made
    ///   before it could see the person's).
    public static func networks(
        base: [JSONValue]?,
        local: [JSONValue],
        remote: [JSONValue]?,
        removed: [JSONValue] = [],
        conflicts: Winner,
        now: Date = Date(),
        restoresRemovals: Bool = false,
        joinsDuplicates: Bool = false
    ) -> MergedNetworks {
        // A device's first sync joins networks added on it separately to the
        // same ones in iCloud, rather than listing them twice. Each keeps its
        // own id (its history is filed under it) and notes the shared one
        // (`syncID`); the merge works in the shared ids.
        var local = local
        if base == nil || joinsDuplicates, let remote, !remote.isEmpty { local = joinDuplicates(local, remote: remote) }
        let (sharedLocal, ownIDs) = intoSharedIDs(local)
        let baseByKey = keyed(base ?? [])
        var localByKey = keyed(sharedLocal)
        if restoresRemovals {
            // Removed here while sync was off: back from iCloud, not removed
            // everywhere.
            for key in baseByKey.order where localByKey.values[key] == nil {
                localByKey.order.append(key)
                localByKey.values[key] = baseByKey.values[key]
            }
        }
        let remoteByKey = keyed(remote ?? [])
        var removals: [String: [String: JSONValue]] = [:]
        for case .object(let entry) in removed {
            guard let key = matchKey(entry), let at = date(entry["removedAt"]), now.timeIntervalSince(at) < removalMemory else { continue }
            removals[key] = entry
        }

        // Every network on any side, in this device's order, then the others'.
        var order: [String] = []
        var seen: Set<String> = []
        for key in localByKey.order + remoteByKey.order + baseByKey.order where seen.insert(key).inserted {
            order.append(key)
        }

        var newLocal: [JSONValue] = []
        var newRemote: [JSONValue] = []
        for key in order {
            let l = localByKey.values[key]
            let r = remoteByKey.values[key]
            let b = baseByKey.values[key]
            let (left, right, before) = (sharedFields(l), sharedFields(r), sharedFields(b))
            let removedAt = removals[key].flatMap { date($0["removedAt"]) }
            /// Changed since it was removed elsewhere.
            func editedSinceRemoval(_ network: [String: JSONValue]?) -> Bool {
                guard let removedAt else { return true }
                return (date(network?["modifiedAt"]) ?? .distantPast) > removedAt
            }
            let shared: [String: JSONValue]?
            switch (left, right) {
            case (nil, nil):
                shared = nil
            case (let left?, nil):
                if before == nil {
                    // New here, or never synced: shared, unless it was
                    // removed elsewhere since it last changed.
                    shared = editedSinceRemoval(l) ? left : nil
                } else if removedAt != nil {
                    // Removed elsewhere: kept only if edited here since.
                    shared = left != before || editedSinceRemoval(l) ? left : nil
                } else {
                    // Missing from the shared copy, but nobody removed it:
                    // share it again.
                    shared = left
                }
            case (nil, let right?):
                if before == nil {
                    shared = right
                } else if right == before || isOlder(r, than: b) {
                    // Removed here.
                    shared = nil
                    removals[key] = removal(of: b ?? r ?? [:], at: now)
                } else {
                    // Removed here, edited there: the edit stays.
                    shared = right
                }
            case (let left?, let right?):
                if left == right {
                    shared = left
                } else if left == before {
                    // Changed there, unless that's an older copy than the one
                    // last synced here (written from an older copy).
                    shared = isOlder(r, than: b) ? left : right
                } else if right == before {
                    shared = left
                } else if let before {
                    // Edited on both: field by field, so a rename here and a
                    // reorder there both stay.
                    let winner = newer(l, r, conflicts: conflicts)
                    var fields: [String: JSONValue] = [:]
                    for field in Set(before.keys).union(left.keys).union(right.keys) {
                        fields[field] = merge(base: before[field], local: left[field], remote: right[field], conflicts: winner)
                    }
                    shared = fields
                } else {
                    // Added on both sides with the same id: the newer one.
                    shared = newer(l, r, conflicts: conflicts) == .local ? left : right
                }
            }
            guard let shared else { continue }
            // Here again: no longer removed.
            removals.removeValue(forKey: key)
            // Each side keeps its own device-only fields (and, for a
            // bouncer's network, its own id).
            let child = isBouncerChild(shared)
            newLocal.append(.object(combine(shared, deviceFieldsFrom: l, idFrom: l, isBouncerChild: child)))
            newRemote.append(.object(combine(shared, deviceFieldsFrom: r, idFrom: r ?? l, isBouncerChild: child)))
        }
        let removedList = removals.values
            .sorted { (date($0["removedAt"]) ?? .distantPast) < (date($1["removedAt"]) ?? .distantPast) }
            .map(JSONValue.object)
        return MergedNetworks(local: newLocal.map { fromSharedIDs($0, ownIDs) }, remote: newRemote, removed: removedList)
    }

    /// Networks on this device that match one in iCloud nobody has here
    /// (same server, port and nick), with `syncID` set to that one's id.
    private static func joinDuplicates(_ local: [JSONValue], remote: [JSONValue]) -> [JSONValue] {
        let localKeys = Set(local.compactMap { if case .object(let n) = $0 { matchKey(n) } else { nil } })
        let remoteKeys = Set(remote.compactMap { if case .object(let n) = $0 { matchKey(n) } else { nil } })
        var unmatched: [String: JSONValue] = [:]
        for case .object(let network) in remote {
            guard let key = matchKey(network), !localKeys.contains(key), let server = serverIdentity(network),
                  unmatched[server] == nil, let id = network["id"] else { continue }
            unmatched[server] = id
        }
        guard !unmatched.isEmpty else { return local }
        return local.map { value in
            guard case .object(var network) = value, network["syncID"] == nil,
                  let key = matchKey(network), !remoteKeys.contains(key),
                  let server = serverIdentity(network), let id = unmatched.removeValue(forKey: server)
            else { return value }
            network["syncID"] = id
            return .object(network)
        }
    }

    /// What makes two separately added networks the same one: server, port
    /// and nick. Nil for a bouncer's networks, which are matched by bouncer.
    private static func serverIdentity(_ network: [String: JSONValue]) -> String? {
        guard !isBouncerChild(network), case .string(let host)? = network["host"], !host.isEmpty else { return nil }
        var port = ""
        if case .number(let number)? = network["port"] { port = String(Int(number)) }
        var nick = ""
        if case .string(let text)? = network["nick"] { nick = text.lowercased() }
        return "\(host.lowercased()):\(port)/\(nick)"
    }

    /// This device's networks with joined ones under their shared id (and
    /// their bouncer networks pointing at it), and the way back.
    private static func intoSharedIDs(_ local: [JSONValue]) -> ([JSONValue], [String: JSONValue]) {
        var shared: [String: JSONValue] = [:]
        var own: [String: JSONValue] = [:]
        for case .object(let network) in local {
            if case .string(let id)? = network["id"], case .string(let syncID)? = network["syncID"] {
                shared[id.lowercased()] = .string(syncID)
                own[syncID.lowercased()] = .string(id)
            }
        }
        guard !shared.isEmpty else { return (local, [:]) }
        let translated = local.map { value -> JSONValue in
            guard case .object(var network) = value else { return value }
            for field in ["id", "parentNetworkID"] {
                if case .string(let id)? = network[field], let sharedID = shared[id.lowercased()] { network[field] = sharedID }
            }
            return .object(network)
        }
        return (translated, own)
    }

    private static func fromSharedIDs(_ value: JSONValue, _ own: [String: JSONValue]) -> JSONValue {
        guard !own.isEmpty, case .object(var network) = value else { return value }
        for field in ["id", "parentNetworkID"] {
            if case .string(let id)? = network[field], let ownID = own[id.lowercased()] { network[field] = ownID }
        }
        return .object(network)
    }

    /// A removed network's entry in `removed`.
    private static func removal(of network: [String: JSONValue], at date: Date) -> [String: JSONValue] {
        var entry: [String: JSONValue] = ["removedAt": .string(ISODate.string(from: date))]
        for field in ["id", "parentNetworkID", "bouncerNetworkID", "name"] {
            if let value = network[field] { entry[field] = value }
        }
        if isBouncerChild(entry) { entry.removeValue(forKey: "id") }
        return entry
    }

    /// Whether `network` was modified before `other` (both dated).
    private static func isOlder(_ network: [String: JSONValue]?, than other: [String: JSONValue]?) -> Bool {
        guard let mine = date(network?["modifiedAt"]), let theirs = date(other?["modifiedAt"]) else { return false }
        return mine < theirs
    }

    /// Which network was modified last; ties and missing dates go to
    /// `conflicts`.
    private static func newer(_ l: [String: JSONValue]?, _ r: [String: JSONValue]?, conflicts: Winner) -> Winner {
        guard let left = date(l?["modifiedAt"]), let right = date(r?["modifiedAt"]), left != right else { return conflicts }
        return left > right ? .local : .remote
    }

    /// A `modifiedAt` as `NetworkConfig` reads it: an ISO 8601 date (with
    /// fractional seconds, as Vela writes it) or seconds since 1970.
    private static func date(_ value: JSONValue?) -> Date? {
        switch value {
        case .number(let seconds)?:
            return Date(timeIntervalSince1970: seconds)
        case .string(let text)?:
            return ISODate.date(from: text)
        default:
            return nil
        }
    }

    private struct Keyed {
        var order: [String] = []
        var values: [String: [String: JSONValue]] = [:]
    }

    /// Networks by matching key, in file order; entries that aren't objects
    /// with an id are left out.
    private static func keyed(_ networks: [JSONValue]) -> Keyed {
        var result = Keyed()
        for case .object(let network) in networks {
            guard let key = matchKey(network), result.values[key] == nil else { continue }
            result.order.append(key)
            result.values[key] = network
        }
        return result
    }

    private static func matchKey(_ network: [String: JSONValue]) -> String? {
        if case .string(let parent)? = network["parentNetworkID"], case .string(let bouncerID)? = network["bouncerNetworkID"] {
            return "bouncer:\(parent.lowercased())/\(bouncerID)"
        }
        if case .string(let id)? = network["id"] { return "id:\(id.lowercased())" }
        return nil
    }

    private static func isBouncerChild(_ network: [String: JSONValue]) -> Bool {
        network["parentNetworkID"] != nil && network["bouncerNetworkID"] != nil
    }

    /// The fields that sync: everything but the device-only ones (and a
    /// bouncer network's id, which is each device's own).
    private static func sharedFields(_ network: [String: JSONValue]?) -> [String: JSONValue]? {
        guard var network else { return nil }
        for field in deviceOnlyNetworkFields { network.removeValue(forKey: field) }
        if isBouncerChild(network) { network.removeValue(forKey: "id") }
        return network
    }

    /// `shared` with one side's device-only fields, and for a bouncer's
    /// network an id (a new one gets a fresh id). This device's file keeps
    /// its own fields; the shared copy keeps those another device left
    /// there, and never takes this device's.
    private static func combine(
        _ shared: [String: JSONValue],
        deviceFieldsFrom side: [String: JSONValue]?,
        idFrom idSide: [String: JSONValue]?,
        isBouncerChild: Bool
    ) -> [String: JSONValue] {
        var result = shared
        for field in deviceOnlyNetworkFields {
            if let value = side?[field] { result[field] = value }
        }
        if isBouncerChild {
            result["id"] = idSide?["id"] ?? .string(UUID().uuidString)
        }
        return result
    }

    // MARK: Themes

    /// What to do with one theme file.
    public enum FileAction: Equatable, Sendable {
        /// Copy this device's file to iCloud.
        case upload
        /// Copy iCloud's file to this device.
        case download
        /// Remove the file from iCloud (removed here).
        case deleteRemote
        /// Remove the file here (removed in iCloud).
        case deleteLocal
        /// Both changed: the newer copy wins on both sides, and the other is
        /// kept beside it as a copy.
        case conflict(Winner)
    }

    /// The Themes folder, file by file, from each file's content hash on each
    /// side (nil: no such file). Files that didn't change need nothing.
    public static func themes(
        base: [String: String]?,
        local: [String: String],
        remote: [String: String]?,
        conflicts: [String: Winner]
    ) -> [String: FileAction] {
        let base = base ?? [:]
        let remote = remote ?? [:]
        var actions: [String: FileAction] = [:]
        for name in Set(base.keys).union(local.keys).union(remote.keys) {
            let b = base[name], l = local[name], r = remote[name]
            if l == r { continue }
            if l == b {
                actions[name] = r == nil ? .deleteLocal : .download
            } else if r == b {
                actions[name] = l == nil ? .deleteRemote : .upload
            } else if l == nil {
                actions[name] = .download
            } else if r == nil {
                actions[name] = .upload
            } else {
                actions[name] = .conflict(conflicts[name] ?? .remote)
            }
        }
        return actions
    }
}
