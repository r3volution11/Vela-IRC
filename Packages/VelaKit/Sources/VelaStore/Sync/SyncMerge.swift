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
    public static func settings(
        base: [String: JSONValue]?,
        local: [String: JSONValue],
        remote: [String: JSONValue]?,
        conflicts: Winner,
        scope: SyncScope
    ) -> Merged<[String: JSONValue]> {
        let base = base ?? [:]
        let remote = remote ?? [:]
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
    /// certificate is a reference into this device's keychain, and parts and
    /// detaches queued for a bouncer are sent by the device that queued them.
    public static let deviceOnlyNetworkFields: Set<String> = ["clientCertificateRef", "pendingParts", "pendingDetaches"]

    /// networks.json's list, network by network. Each network is its JSON
    /// object, so fields this version doesn't know pass through.
    ///
    /// Networks are matched by `id`, except those a soju bouncer provides
    /// (with `parentNetworkID` and `bouncerNetworkID`): each device makes its
    /// own for the same bouncer network, with its own id, so they're matched
    /// by bouncer and bouncer network, and each device keeps its id.
    ///
    /// A network changed on one side only takes that side's version (a
    /// removal included). Changed on both, it's merged field by field the
    /// same way, and a field both changed goes to the network modified last
    /// (`modifiedAt`); one side's removal never wins over the other's edit,
    /// so nothing edited is lost. The device-only fields stay as they are on
    /// each side.
    public static func networks(
        base: [JSONValue]?,
        local: [JSONValue],
        remote: [JSONValue]?,
        conflicts: Winner
    ) -> Merged<[JSONValue]> {
        let baseByKey = keyed(base ?? [])
        let localByKey = keyed(local)
        let remoteByKey = keyed(remote ?? [])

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
            let shared: [String: JSONValue]?
            if sharedFields(l) == sharedFields(r) {
                shared = sharedFields(l)
            } else if sharedFields(l) == sharedFields(b) {
                shared = sharedFields(r)
            } else if sharedFields(r) == sharedFields(b) {
                shared = sharedFields(l)
            } else if l == nil || r == nil {
                // Removed on one side, edited on the other: keep the edit.
                shared = sharedFields(l ?? r)
            } else if let base = sharedFields(b), let left = sharedFields(l), let right = sharedFields(r) {
                // Edited on both: field by field, so a rename here and a
                // reorder there both stay.
                let winner = newer(l, r, conflicts: conflicts)
                var fields: [String: JSONValue] = [:]
                for field in Set(base.keys).union(left.keys).union(right.keys) {
                    fields[field] = merge(base: base[field], local: left[field], remote: right[field], conflicts: winner)
                }
                shared = fields
            } else {
                // Added on both sides with the same id: the newer one.
                let winner = newer(l, r, conflicts: conflicts)
                shared = sharedFields(winner == .local ? l : r)
            }
            guard let shared else { continue }
            // Each side keeps its own device-only fields (and, for a
            // bouncer's network, its own id).
            let child = isBouncerChild(shared)
            newLocal.append(.object(combine(shared, deviceFieldsFrom: l, idFrom: l, isBouncerChild: child)))
            newRemote.append(.object(combine(shared, deviceFieldsFrom: r, idFrom: r ?? l, isBouncerChild: child)))
        }
        return Merged(local: newLocal, remote: newRemote)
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
