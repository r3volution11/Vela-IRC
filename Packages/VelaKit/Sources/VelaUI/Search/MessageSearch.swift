// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import VelaCore
import VelaIntents
import VelaStore
import VelaTheme

// Message search: finds messages in saved history (the database's
// full-text index) and in what the open conversations hold in memory,
// newest first. Search or Commands (`CommandField`) shows what it finds as
// you type; choosing a result shows it in its conversation. ⇧⌘F, "Search
// Messages…", `vela://search`, AppleScript's `search` and Spotlight's
// "Search in Vela" open it.

/// One message found.
struct MessageSearchResult: Identifiable, Equatable, Sendable {
    let id: UUID
    let bufferID: BufferID
    let bufferName: String
    let networkName: String
    let nick: String?
    let text: String
    let time: Date
}

/// Finding messages, off the main actor.
enum MessageSearch {
    /// The most results shown.
    nonisolated static let limit = 100

    /// The query's words, folded for matching: every one must appear.
    nonisolated static func words(_ query: String) -> [String] {
        query.split(whereSeparator: \.isWhitespace).map { $0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }
    }

    /// What VoiceOver says when a search finishes: "No messages found",
    /// "1 message found", "12 messages found", and at the ``limit``, that
    /// there may be more than are shown.
    nonisolated static func resultsAnnouncement(count: Int) -> String {
        switch count {
        case 0: "No messages found"
        case limit...: "\(limit) newest messages found"
        default: StatusAnnouncement.count(count, "message", "messages") + " found"
        }
    }

    /// What VoiceOver reads for a result: who, what, where and when.
    static func accessibilityLabel(for result: MessageSearchResult) -> String {
        let when = result.time.formatted(date: .abbreviated, time: .shortened)
        return [result.nick, result.text, "in \(result.bufferName) on \(result.networkName)", when].compactMap { $0 }.joined(separator: ", ")
    }

    /// Whether `text` has every word, ignoring case and accents.
    nonisolated static func matches(_ text: String, words: [String]) -> Bool {
        guard !words.isEmpty else { return false }
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return words.allSatisfy { folded.contains($0) }
    }

    /// What's open, by buffer: the lines in memory share storage with the
    /// buffers (nothing is copied), and are read off the main actor.
    struct Source: Sendable {
        var bufferID: BufferID
        var name: String
        var networkName: String
        var lines: [ChatLine]
    }

    /// The lines in `sources` matching `words`, newest first, at most ``limit``.
    nonisolated static func inMemory(_ sources: [Source], words: [String]) -> [MessageSearchResult] {
        var results: [MessageSearchResult] = []
        for source in sources {
            for line in source.lines.reversed() where line.kind.isConversation && !line.isRedacted {
                guard matches(line.text, words: words) else { continue }
                results.append(MessageSearchResult(
                    id: line.id, bufferID: source.bufferID, bufferName: source.name, networkName: source.networkName,
                    nick: line.nick, text: line.text, time: line.time
                ))
            }
        }
        return Array(results.sorted { $0.time > $1.time }.prefix(limit))
    }

    /// Searches for `request`'s query: saved history, when there is some,
    /// and the lines the open conversations hold.
    static func search(_ request: MessageSearchRequest, app: AppModel) async -> [MessageSearchResult] {
        let words = words(request.query)
        guard !words.isEmpty else { return [] }
        var sources: [Source] = []
        var names: [BufferID: (name: String, network: String)] = [:]
        for session in app.automationSessions where request.networkID == nil || request.bufferID != nil || session.id == request.networkID {
            for buffer in session.buffers where buffer.kind != .server && (request.bufferID == nil || buffer.id == request.bufferID) {
                sources.append(Source(bufferID: buffer.id, name: buffer.name, networkName: session.displayName, lines: buffer.lines))
                names[buffer.id] = (buffer.name, session.displayName)
            }
        }
        let memory = Task.detached(priority: .userInitiated) { inMemory(sources, words: words) }

        var saved: [MessageSearchResult] = []
        if let database = app.database, app.historyStorage.loads {
            let records: [MessageRecord]
            if let bufferID = request.bufferID {
                records = (try? await database.search(request.query, in: bufferID.storeKey, limit: limit)) ?? []
            } else {
                records = (try? await database.search(request.query, networkID: request.networkID, limit: limit)) ?? []
            }
            saved = records.compactMap { record in
                guard record.bufferName != BufferID.serverBufferName else { return nil }
                let id = record.bufferKey
                let bufferID = BufferID(networkID: id.networkID, foldedName: id.foldedName)
                let networkName = app.session(for: id.networkID)?.displayName ?? ""
                return MessageSearchResult(
                    id: record.id, bufferID: bufferID, bufferName: names[bufferID]?.name ?? record.bufferName,
                    networkName: names[bufferID]?.network ?? networkName, nick: record.nick, text: record.text, time: record.time
                )
            }
        }
        var seen: Set<UUID> = []
        let merged = (await memory.value + saved).filter { seen.insert($0.id).inserted }
        return Array(merged.sorted { $0.time > $1.time }.prefix(limit))
    }
}

/// One result: who and what, then where and when, a line each, as a list
/// of messages found shows them. At the accessibility text sizes on iPhone
/// and iPad, where one line holds a word or two, they wrap. VoiceOver reads
/// each result whole (`MessageSearch.accessibilityLabel(for:)`).
struct MessageSearchRow: View {
    @Environment(\.theme) private var theme
    @Environment(\.increasesContrast) private var increasesContrast
    @LargeText private var isLargeText
    let result: MessageSearchResult
    let isSelected: Bool
    let isHovered: Bool
    /// `CommandFieldList.messageRowHeight`, or taller with the text size:
    /// the row's height, or at the accessibility text sizes its least.
    let height: CGFloat

    var body: some View {
        let primary = theme[ThemeKey.popoverForeground]
        VStack(alignment: .leading, spacing: 2) {
            // The nick above the message at the accessibility text sizes,
            // beside it otherwise.
            let line = isLargeText ? AnyLayout(VStackLayout(alignment: .leading, spacing: 1)) : AnyLayout(HStackLayout(spacing: 6))
            line {
                if let nick = result.nick {
                    Text(nick)
                        .font(.ui(size: 13, weight: .semibold))
                        .foregroundStyle(primary)
                        .lineLimit(1)
                        .fixedSize()
                }
                Text(result.text.replacingOccurrences(of: "\n", with: " "))
                    .font(.ui(size: 13))
                    .foregroundStyle(primary.dimmed(0.9, increasesContrast: increasesContrast))
                    .lineLimit(isLargeText ? 4 : 1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: isLargeText)
            }
            Text("\(result.bufferName) · \(result.networkName) · \(result.time.formatted(date: .abbreviated, time: .shortened))")
                .font(.ui(size: 11))
                .foregroundStyle(primary.dimmed(0.55, increasesContrast: increasesContrast))
                .lineLimit(isLargeText ? 2 : 1)
                .fixedSize(horizontal: false, vertical: isLargeText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, isLargeText ? 6 : 0)
        .frame(minHeight: height, maxHeight: isLargeText ? nil : height)
        .background(
            RoundedRectangle(cornerRadius: PaletteMetrics.rowCornerRadius, style: .continuous)
                .fill(background)
        )
        .overlay {
            // With Increase Contrast, outlined and filled half as strongly,
            // as the palette's rows are (`PaletteRowView`).
            if isSelected && increasesContrast {
                RoundedRectangle(cornerRadius: PaletteMetrics.rowCornerRadius, style: .continuous)
                    .strokeBorder(theme[ThemeKey.focusBorder], lineWidth: 1.5)
            }
        }
        .devTag(
            "Message search row",
            tokens: [ThemeKey.popoverForeground, isSelected ? ThemeKey.chatSelectionBackground : isHovered ? ThemeKey.chatHoverBackground : ThemeKey.popoverBackground],
            padding: EdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
        )
        .contentShape(Rectangle())
    }

    private var background: Color {
        if isSelected { return theme[ThemeKey.chatSelectionBackground].opacity(increasesContrast ? 0.5 : 1) }
        if isHovered { return theme[ThemeKey.chatHoverBackground] }
        return .clear
    }
}
