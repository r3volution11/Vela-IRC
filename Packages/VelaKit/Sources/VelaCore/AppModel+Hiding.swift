// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Observation
import VelaFoundation
import VelaStore

// The word filter (`chat.hiddenWords`) and messages hidden one at a time,
// for every network; each network's ignore masks are its own
// (NetworkSession+Hiding.swift). See MessageHiding.swift.

extension AppModel {
    // MARK: SessionHost

    /// The word filter and the messages hidden by hand. Read for every line
    /// a session adds: two stored values, nothing worked out.
    public var lineHiding: LineHiding {
        LineHiding(words: hiddenWords, hiddenMessages: hiddenMessages)
    }

    /// Someone was ignored: their mentions on that network leave Activity
    /// (an entry knows the nick, not the host).
    public func session(_ session: NetworkSession, didIgnore hiding: LineHiding) {
        activity.remove { $0.bufferID.networkID == session.id && hiding.isIgnored(nick: $0.nick, userHost: nil) }
    }

    // MARK: The word filter

    /// Compiles ``hiddenWords`` again if the setting changed since it was
    /// last compiled. Cheap otherwise: one comparison of the setting's value.
    func refreshHiddenWords() {
        let source = settings.value(forKey: SettingKey<[String]>.chatHiddenWords.key)
        if let known = hiddenWordsSource, known == source { return }
        let isFirst = hiddenWordsSource == nil
        hiddenWordsSource = .some(source)
        let filter = HiddenWordsFilter(words: settings[.chatHiddenWords])
        // Set only when it changed: the message lists watch it.
        guard filter != hiddenWords else { return }
        let previous = lineHiding
        hiddenWords = filter
        if !isFirst { hidingChanged(from: previous) }
    }

    /// Follows `chat.hiddenWords`, however it changes: Settings, the
    /// settings file, iCloud sync.
    func observeHiddenWords() {
        withObservationTracking {
            _ = settings.value(forKey: SettingKey<[String]>.chatHiddenWords.key)
        } onChange: { [weak self] in
            // Runs before the change lands; act on it right after.
            Task { @MainActor in
                self?.refreshHiddenWords()
                self?.observeHiddenWords()
            }
        }
    }

    /// Adds `phrase` to the word filter (Hide Messages Like This…) unless
    /// it's there already, ignoring case and accents. Returns the word or
    /// phrase as kept; nil for a blank one.
    @discardableResult
    public func addHiddenWord(_ phrase: String) -> String? {
        guard let word = HiddenWordsFilter.normalized(phrase) else { return nil }
        var words = settings[.chatHiddenWords]
        let folded = HiddenWordsFilter.fold(word)
        if !words.contains(where: { HiddenWordsFilter.fold($0) == folded }) {
            words.append(word)
            settings[.chatHiddenWords] = words
        }
        refreshHiddenWords()
        return word
    }

    // MARK: One message at a time

    /// Whether `line` was hidden by hand (Hide This Message).
    public func isHiddenByHand(_ line: ChatLine) -> Bool {
        !hiddenMessages.isEmpty && hiddenMessages.contains(LineHiding.key(for: line))
    }

    /// Hides one message (Hide This Message, after reporting it): it shows
    /// collapsed from now on, also when it's loaded again on this device.
    public func hideMessage(_ line: ChatLine) {
        let key = LineHiding.key(for: line)
        guard !hiddenMessages.contains(key) else { return }
        let previous = lineHiding
        launchRecord.hiddenMessages = launchRecord.hiddenMessages.filter { $0 != key } + [key]
        hiddenMessages = Set(launchRecord.hiddenMessages)
        hidingChanged(from: previous)
    }

    /// Shows a message hidden by hand as it was.
    public func unhideMessage(_ line: ChatLine) {
        let key = LineHiding.key(for: line)
        guard hiddenMessages.contains(key) else { return }
        launchRecord.hiddenMessages = launchRecord.hiddenMessages.filter { $0 != key }
        hiddenMessages = Set(launchRecord.hiddenMessages)
    }

    /// More may be hidden than before: what's hidden now stops counting as
    /// unread and leaves Activity.
    private func hidingChanged(from previous: LineHiding) {
        let current = lineHiding
        guard !current.isEmpty else { return }
        for session in sessions { session.hidingDidGrow(from: previous, to: current) }
        // Activity's entries are mentions from others in channels, and an
        // entry's id is its line's.
        activity.remove { entry in
            current.isHidden(text: entry.text, key: LineHiding.key(msgid: entry.msgid, id: entry.id), isSelf: false, isConversation: true)
        }
    }
}
