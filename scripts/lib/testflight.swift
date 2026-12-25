// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

// The App Store Connect API calls behind scripts/testflight.sh (run with
// `swift`, not on its own): it lists the builds App Store Connect has, and
// sends an uploaded build to TestFlight: waits for Apple to process it,
// writes its What to Test notes and adds it to a group of testers, and, if
// asked, to an external group, sending it to Beta App Review when
// TestFlight needs that.
//
//   swift testflight.swift history --bundle-id <id> [--group <name>] [--limit <n>]
//   swift testflight.swift testers --bundle-id <id> --group <name>
//   swift testflight.swift add-tester --bundle-id <id> --group <name> --email <address>
//   swift testflight.swift send --bundle-id <id> --version <x.y> --build <n>
//         --platform IOS[,MAC_OS] --group <name> --notes <file>
//         [--external <name>] [--wait <seconds>] [--dry-run]
//
// The API key comes from the environment: VELA_ASC_KEY_PATH (the .p8),
// VELA_ASC_KEY_ID and VELA_ASC_ISSUER_ID. Nothing here prints any of them;
// each request signs its own token, good for 15 minutes.
//
// Exit status: 0 done, 1 failed, 2 wrong arguments, 3 still processing when
// the wait ran out.

import CryptoKit
import Foundation

typealias JSON = [String: Any]

func fail(_ message: String, status: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(status)
}

func say(_ line: String) {
    print(line)
    fflush(stdout)
}

// ---------------------------------------------------------------- arguments

let command = CommandLine.arguments.dropFirst().first ?? ""
guard ["history", "testers", "add-tester", "send"].contains(command) else {
    fail("say history, testers, add-tester or send (scripts/testflight.sh runs this)", status: 2)
}
let (options, dryRun): ([String: String], Bool) = {
    var arguments = Array(CommandLine.arguments.dropFirst(2))
    var options: [String: String] = [:]
    var dryRun = false
    while let name = arguments.first {
        arguments.removeFirst()
        if name == "--dry-run" { dryRun = true; continue }
        guard name.hasPrefix("--"), let value = arguments.first else { fail("\(name) needs a value", status: 2) }
        arguments.removeFirst()
        options[String(name.dropFirst(2))] = value
    }
    return (options, dryRun)
}()
func option(_ name: String) -> String {
    guard let value = options[name], !value.isEmpty else { fail("--\(name) is missing", status: 2) }
    return value
}

// ---------------------------------------------------------------- the key

let environment = ProcessInfo.processInfo.environment
guard let keyPath = environment["VELA_ASC_KEY_PATH"],
      let keyID = environment["VELA_ASC_KEY_ID"],
      let issuerID = environment["VELA_ASC_ISSUER_ID"] else {
    fail("VELA_ASC_KEY_PATH, VELA_ASC_KEY_ID and VELA_ASC_ISSUER_ID must be set (scripts/testflight.sh sets them)", status: 2)
}
let signingKey: P256.Signing.PrivateKey
do {
    signingKey = try P256.Signing.PrivateKey(pemRepresentation: String(contentsOfFile: keyPath, encoding: .utf8))
} catch {
    fail("the API key's .p8 can't be read as an App Store Connect key")
}

func base64URL(_ data: Data) -> String {
    data.base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
}

func token() throws -> String {
    let now = Int(Date().timeIntervalSince1970)
    let header = try JSONSerialization.data(withJSONObject: ["alg": "ES256", "kid": keyID, "typ": "JWT"])
    let claims = try JSONSerialization.data(withJSONObject: [
        "iss": issuerID, "iat": now, "exp": now + 15 * 60, "aud": "appstoreconnect-v1",
    ])
    let unsigned = base64URL(header) + "." + base64URL(claims)
    let signature = try signingKey.signature(for: Data(unsigned.utf8))
    return unsigned + "." + base64URL(signature.rawRepresentation)
}

// ---------------------------------------------------------------- requests

struct APIError: Error, CustomStringConvertible {
    let status: Int
    let detail: String
    var description: String { "App Store Connect answered \(status): \(detail)" }
}

/// One request. Network errors and Apple's 5xx answers are tried again, up
/// to four times, a little later each time: a long wait shouldn't end over
/// one dropped connection.
@discardableResult
func api(_ method: String, _ path: String, query: [(String, String)] = [], body: JSON? = nil) async throws -> JSON {
    var components = URLComponents(string: "https://api.appstoreconnect.apple.com" + path)!
    if !query.isEmpty { components.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) } }
    var attempt = 0
    while true {
        attempt += 1
        var request = URLRequest(url: components.url!, timeoutInterval: 60)
        request.httpMethod = method
        request.setValue("Bearer \(try token())", forHTTPHeaderField: "Authorization")
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let json = (try? JSONSerialization.jsonObject(with: data)) as? JSON ?? [:]
            if (200..<300).contains(status) { return json }
            if status >= 500, attempt < 4 {
                try await Task.sleep(for: .seconds(10 * attempt))
                continue
            }
            let errors = json["errors"] as? [JSON] ?? []
            let detail = errors.compactMap { $0["detail"] as? String ?? $0["title"] as? String }.joined(separator: "; ")
            throw APIError(status: status, detail: detail.isEmpty ? "no details" : detail)
        } catch is URLError where attempt < 4 {
            try await Task.sleep(for: .seconds(10 * attempt))
        }
    }
}

func items(_ json: JSON) -> [JSON] { json["data"] as? [JSON] ?? [] }
func attributes(_ item: JSON) -> JSON { item["attributes"] as? JSON ?? [:] }
func id(_ item: JSON) -> String { item["id"] as? String ?? "" }

func appID(bundleID: String) async throws -> String {
    let apps = items(try await api("GET", "/v1/apps", query: [("filter[bundleId]", bundleID), ("fields[apps]", "name,bundleId")]))
    guard let app = apps.first(where: { attributes($0)["bundleId"] as? String == bundleID }) else {
        fail("App Store Connect has no app with the bundle id \(bundleID) that this key can see")
    }
    return id(app)
}

func group(named name: String, app: String) async throws -> JSON? {
    let groups = items(try await api("GET", "/v1/betaGroups", query: [
        ("filter[app]", app), ("filter[name]", name), ("fields[betaGroups]", "name,isInternalGroup,hasAccessToAllBuilds"),
    ]))
    return groups.first { attributes($0)["name"] as? String == name }
}

/// The IDs of the builds in a group (the newest 200 is plenty: only the
/// newest builds are ever looked for).
func buildIDs(in group: String) async throws -> Set<String> {
    let builds = items(try await api("GET", "/v1/builds", query: [
        ("filter[betaGroups]", group), ("fields[builds]", "version"), ("limit", "200"), ("sort", "-uploadedDate"),
    ]))
    return Set(builds.map(id))
}

let platformNames = ["IOS": "iPhone and iPad", "MAC_OS": "Mac"]
func platformName(_ platform: String) -> String { platformNames[platform] ?? platform }

let dayAndTime: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm"
    return formatter
}()
let day: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter
}()
func date(_ value: Any?) -> Date? {
    guard let text = value as? String else { return nil }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.date(from: text)
}

// ---------------------------------------------------------------- history

func history() async throws {
    let app = try await appID(bundleID: option("bundle-id"))
    let limit = Int(options["limit"] ?? "") ?? 20
    let response = try await api("GET", "/v1/builds", query: [
        ("filter[app]", app), ("sort", "-uploadedDate"), ("limit", String(min(max(limit, 1), 200))),
        ("include", "preReleaseVersion"), ("fields[preReleaseVersions]", "version,platform"),
        ("fields[builds]", "version,uploadedDate,expirationDate,expired,processingState,preReleaseVersion"),
    ])
    var versions: [String: JSON] = [:]
    for included in response["included"] as? [JSON] ?? [] { versions[id(included)] = attributes(included) }
    var inGroup: Set<String> = []
    var groupName: String?
    if let name = options["group"], let found = try await group(named: name, app: app) {
        groupName = name
        inGroup = attributes(found)["hasAccessToAllBuilds"] as? Bool == true
            ? Set(items(response).map(id)) : try await buildIDs(in: id(found))
    }
    let builds = items(response)
    if builds.isEmpty { say("App Store Connect has no builds of this app."); return }
    for build in builds {
        let info = attributes(build)
        let relationship = (build["relationships"] as? JSON)?["preReleaseVersion"] as? JSON
        let version = versions[(relationship?["data"] as? JSON).map(id) ?? ""] ?? [:]
        var line = "\(version["version"] as? String ?? "?") (\(info["version"] as? String ?? "?"))"
        line += "  \(platformName(version["platform"] as? String ?? "?"))"
        if let uploaded = date(info["uploadedDate"]) { line += "  uploaded \(dayAndTime.string(from: uploaded))" }
        line += "  \((info["processingState"] as? String ?? "?").lowercased())"
        if info["expired"] as? Bool == true {
            line += ", expired"
        } else if let expires = date(info["expirationDate"]) {
            line += ", expires \(day.string(from: expires))"
        }
        if let groupName, inGroup.contains(id(build)) { line += ", in \(groupName)" }
        say(line)
    }
}

// ---------------------------------------------------------------- testers

/// The group's testers, and how far each has got: invited (the email is
/// waiting), accepted, or installed.
func testers() async throws {
    let app = try await appID(bundleID: option("bundle-id"))
    let name = option("group")
    guard let found = try await group(named: name, app: app) else {
        fail("App Store Connect has no TestFlight group named \(name) for this app")
    }
    let kind = attributes(found)["isInternalGroup"] as? Bool == true ? "internal" : "external"
    let people = items(try await api("GET", "/v1/betaGroups/\(id(found))/betaTesters", query: [
        ("fields[betaTesters]", "firstName,lastName,email,inviteType,state"), ("limit", "200"),
    ]))
    say("\(name) (\(kind)): \(people.count) tester\(people.count == 1 ? "" : "s")")
    for person in people {
        let info = attributes(person)
        let fullName = [info["firstName"], info["lastName"]].compactMap { $0 as? String }.filter { !$0.isEmpty }.joined(separator: " ")
        var line = "    \(fullName.isEmpty ? "(no name)" : fullName) <\(info["email"] as? String ?? "no email")>"
        line += ": \(describeTester(info["state"] as? String))"
        say(line)
    }
    // Testers of the app who aren't in the group, so an empty group isn't
    // mistaken for nobody testing.
    let inGroup = Set(people.map(id))
    let others = items(try await api("GET", "/v1/betaTesters", query: [
        ("filter[apps]", app), ("fields[betaTesters]", "firstName,lastName,email,inviteType,state"), ("limit", "200"),
    ])).filter { !inGroup.contains(id($0)) }
    if !others.isEmpty {
        say("Testers of this app outside \(name): \(others.count)")
        for person in others {
            let info = attributes(person)
            say("    <\(info["email"] as? String ?? "no email")>: \(describeTester(info["state"] as? String))")
        }
    }
    // An internal group takes only App Store Connect users.
    if kind == "internal" {
        let emails = Set((people + others).compactMap { (attributes($0)["email"] as? String)?.lowercased() })
        let users = items(try await api("GET", "/v1/users", query: [
            ("fields[users]", "firstName,lastName,username,roles"), ("limit", "200"),
        ])).filter { !emails.contains((attributes($0)["username"] as? String ?? "").lowercased()) }
        if !users.isEmpty {
            say("App Store Connect users who could join \(name) (scripts/testflight.sh --add-tester <email>):")
            for user in users {
                let info = attributes(user)
                let fullName = [info["firstName"], info["lastName"]].compactMap { $0 as? String }.joined(separator: " ")
                say("    \(fullName) <\(info["username"] as? String ?? "?")>")
            }
        }
    }
}

/// Adds an App Store Connect user to an internal group as a tester. Apple
/// emails them the invitation, which they accept in TestFlight.
func addTester() async throws {
    let app = try await appID(bundleID: option("bundle-id"))
    let name = option("group"), email = option("email")
    guard let found = try await group(named: name, app: app) else {
        fail("App Store Connect has no TestFlight group named \(name) for this app")
    }
    let users = items(try await api("GET", "/v1/users", query: [
        ("filter[username]", email), ("fields[users]", "firstName,lastName,username"),
    ]))
    let user = users.first.map(attributes)
    if attributes(found)["isInternalGroup"] as? Bool == true, user == nil {
        fail("\(email) isn't an App Store Connect user, and \(name) is an internal group: add them in Users and Access first")
    }
    if dryRun {
        say("    would add \(email) to \(name); Apple would email the invitation")
        return
    }
    try await api("POST", "/v1/betaTesters", body: ["data": [
        "type": "betaTesters",
        "attributes": [
            "email": email,
            "firstName": user?["firstName"] as? String ?? "",
            "lastName": user?["lastName"] as? String ?? "",
        ],
        "relationships": ["betaGroups": ["data": [["type": "betaGroups", "id": id(found)]]]],
    ]])
    say("    \(email) is in \(name). Apple emails the invitation: open it on an iPhone, iPad or Mac with TestFlight.")
}

func describeTester(_ state: String?) -> String {
    switch state {
    case "INVITED": "invited; the invitation hasn't been accepted yet"
    case "ACCEPTED": "accepted; hasn't installed a build yet"
    case "INSTALLED": "installed a build"
    case "NOT_INVITED": "added, but not invited yet"
    case "REVOKED": "removed"
    case let other?: other.lowercased()
    case nil: "state unknown"
    }
}

// ---------------------------------------------------------------- send

/// The build of this version and number for a platform, or nil while App
/// Store Connect doesn't list it yet (for a few minutes after an upload).
func findBuild(app: String, version: String, number: String, platform: String) async throws -> JSON? {
    items(try await api("GET", "/v1/builds", query: [
        ("filter[app]", app), ("filter[version]", number),
        ("filter[preReleaseVersion.version]", version), ("filter[preReleaseVersion.platform]", platform),
        ("fields[builds]", "version,processingState,uploadedDate"),
    ])).first
}

func describe(_ state: String) -> String {
    switch state {
    case "PROCESSING": "Apple is processing it"
    case "VALID": "processed"
    case "FAILED", "INVALID": "Apple couldn't process it (the email from App Store Connect says why)"
    default: state.lowercased()
    }
}

func send() async throws {
    let version = option("version"), number = option("build"), groupName = option("group")
    let platforms = option("platform").split(separator: ",").map(String.init)
    guard platforms.allSatisfy({ platformNames[$0] != nil }) else { fail("--platform takes IOS, MAC_OS or both", status: 2) }
    var notes = try String(contentsOfFile: option("notes"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
    // TestFlight's limit is 4,000 characters: drop whole lines from the end.
    if notes.count > 4000 {
        var lines = notes.components(separatedBy: "\n")
        var dropped = 0
        while lines.joined(separator: "\n").count > 3950 { lines.removeLast(); dropped += 1 }
        notes = lines.joined(separator: "\n") + "\n…and \(dropped) more."
    }
    guard !notes.isEmpty else { fail("the What to Test notes are empty") }
    let wait = TimeInterval(options["wait"] ?? "") ?? 3600

    let app = try await appID(bundleID: option("bundle-id"))
    // An external group, such as IRC Friends, looked for before the wait so
    // a wrong name says so at once.
    let externalName = options["external"] ?? ""
    var external: JSON?
    if !externalName.isEmpty {
        guard let found = try await group(named: externalName, app: app) else {
            fail("App Store Connect has no TestFlight group named \(externalName) for this app (TestFlight → External Testing)")
        }
        if attributes(found)["isInternalGroup"] as? Bool == true {
            fail("\(externalName) is an internal group: name it with --group")
        }
        external = found
    }
    guard let group = try await group(named: groupName, app: app) else {
        fail("App Store Connect has no TestFlight group named \(groupName) for this app (TestFlight → Internal Testing)")
    }
    let groupInfo = attributes(group)
    let allBuilds = groupInfo["hasAccessToAllBuilds"] as? Bool == true
    if groupInfo["isInternalGroup"] as? Bool != true {
        fail("\(groupName) is an external group: name it with --external, which sends the build to Beta App Review when it needs that")
    }

    // Wait for each platform's build to be processed, all at once.
    var builds: [String: JSON] = [:]
    var lastState: [String: String] = [:]
    let deadline = Date().addingTimeInterval(wait)
    while true {
        for platform in platforms where builds[platform] == nil {
            let build = try await findBuild(app: app, version: version, number: number, platform: platform)
            let state = build.map { attributes($0)["processingState"] as? String ?? "?" } ?? "MISSING"
            if state != lastState[platform] {
                lastState[platform] = state
                say("    \(platformName(platform)): \(state == "MISSING" ? "not in App Store Connect yet" : describe(state))")
            }
            if state == "FAILED" || state == "INVALID" { fail("\(platformName(platform)): Apple couldn't process \(version) (\(number))") }
            if state == "VALID", let build { builds[platform] = build }
        }
        if builds.count == platforms.count { break }
        if dryRun {
            say("    (a dry run doesn't wait)")
            exit(0)
        }
        if Date() > deadline {
            FileHandle.standardError.write(Data("still processing after \(Int(wait / 60)) minutes\n".utf8))
            exit(3)
        }
        try await Task.sleep(for: .seconds(30))
    }

    let members = allBuilds ? [] : try await buildIDs(in: id(group))
    var externalMembers: Set<String> = []
    if let external { externalMembers = try await buildIDs(in: id(external)) }
    for platform in platforms {
        let build = builds[platform]!, buildID = id(build), name = platformName(platform)
        // What to Test, in English (US): written, or rewritten.
        let localizations = items(try await api("GET", "/v1/builds/\(buildID)/betaBuildLocalizations"))
        let english = localizations.first { attributes($0)["locale"] as? String == "en-US" }
        if english.map({ attributes($0)["whatsNew"] as? String }) == notes {
            say("    \(name): What to Test is already these notes")
        } else if dryRun {
            say("    \(name): would \(english == nil ? "write" : "rewrite") What to Test")
        } else if let english {
            try await api("PATCH", "/v1/betaBuildLocalizations/\(id(english))", body: ["data": [
                "type": "betaBuildLocalizations", "id": id(english), "attributes": ["whatsNew": notes],
            ]])
            say("    \(name): What to Test rewritten")
        } else {
            try await api("POST", "/v1/betaBuildLocalizations", body: ["data": [
                "type": "betaBuildLocalizations",
                "attributes": ["locale": "en-US", "whatsNew": notes],
                "relationships": ["build": ["data": ["type": "builds", "id": buildID]]],
            ]])
            say("    \(name): What to Test written")
        }
        // The group.
        if allBuilds {
            say("    \(name): \(groupName) gets every build on its own")
        } else if members.contains(buildID) {
            say("    \(name): already in \(groupName)")
        } else if dryRun {
            say("    \(name): would add it to \(groupName)")
        } else {
            try await api("POST", "/v1/betaGroups/\(id(group))/relationships/builds", body: ["data": [["type": "builds", "id": buildID]]])
            say("    \(name): added to \(groupName)")
        }
        // Whether testers can install it.
        let detail = attributes(try await api("GET", "/v1/builds/\(buildID)/buildBetaDetail")["data"] as? JSON ?? [:])
        switch detail["internalBuildState"] as? String {
        case "READY_FOR_BETA_TESTING", "IN_BETA_TESTING":
            say("    \(name): ready to install in TestFlight")
        case "MISSING_EXPORT_COMPLIANCE":
            say("    \(name): waiting on export compliance: answer it in App Store Connect → TestFlight")
        case let state?:
            say("    \(name): TestFlight says \(state.lowercased())")
        case nil:
            break
        }
        if let external {
            try await sendExternal(buildID: buildID, name: name, group: external, groupName: externalName, members: externalMembers)
        }
    }
}

/// Adds a build to an external group and, when TestFlight needs it, sends it
/// to Beta App Review: a version's first build always goes there, and Apple
/// often passes that version's later ones on their own. The group's testers
/// can install it once Apple approves it, and App Store Connect emails when
/// it does. Run again, it adds and sends nothing twice.
func sendExternal(buildID: String, name: String, group: JSON, groupName: String, members: Set<String>) async throws {
    if members.contains(buildID) {
        say("    \(name): already in \(groupName)")
    } else if dryRun {
        say("    \(name): would add it to \(groupName)")
    } else {
        try await api("POST", "/v1/betaGroups/\(id(group))/relationships/builds", body: ["data": [["type": "builds", "id": buildID]]])
        say("    \(name): added to \(groupName)")
    }
    let detail = attributes(try await api("GET", "/v1/builds/\(buildID)/buildBetaDetail")["data"] as? JSON ?? [:])
    switch detail["externalBuildState"] as? String {
    case "READY_FOR_BETA_SUBMISSION":
        if dryRun {
            say("    \(name): would send it to Beta App Review for \(groupName)")
        } else {
            try await api("POST", "/v1/betaAppReviewSubmissions", body: ["data": [
                "type": "betaAppReviewSubmissions",
                "relationships": ["build": ["data": ["type": "builds", "id": buildID]]],
            ]])
            say("    \(name): sent to Beta App Review; \(groupName) can install it once Apple approves it")
        }
    case "WAITING_FOR_BETA_REVIEW", "IN_BETA_REVIEW":
        say("    \(name): in Beta App Review; \(groupName) can install it once Apple approves it")
    case "BETA_APPROVED", "READY_FOR_BETA_TESTING", "IN_BETA_TESTING":
        say("    \(name): \(groupName) can install it")
    case "BETA_REJECTED":
        say("    \(name): Beta App Review turned it down; App Store Connect → TestFlight says why")
    case "MISSING_EXPORT_COMPLIANCE":
        say("    \(name): waiting on export compliance before Beta App Review: answer it in App Store Connect → TestFlight")
    case let state?:
        say("    \(name): for \(groupName), TestFlight says \(state.lowercased())")
    case nil:
        break
    }
}

do {
    switch command {
    case "history": try await history()
    case "testers": try await testers()
    case "add-tester": try await addTester()
    default: try await send()
    }
} catch {
    fail("\(error)")
}
