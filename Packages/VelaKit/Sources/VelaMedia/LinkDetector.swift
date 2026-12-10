// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// A link found in message text.
public struct DetectedLink: Sendable, Hashable {
    /// The link: a web link (`http` or `https`), or an IRC link (`irc` or
    /// `ircs`).
    public let url: URL
    /// Where the link's text sits in the string that was scanned.
    public let range: Range<String.Index>

    public init(url: URL, range: Range<String.Index>) {
        self.url = url
        self.range = range
    }

    /// An `http` or `https` link: what previews, Recap and site rules look
    /// at. An IRC link is one Vela opens itself, and never fetches.
    public var isWeb: Bool {
        let scheme = url.scheme?.lowercased()
        return scheme == "http" || scheme == "https"
    }
}

/// Finds web links, and `irc://` and `ircs://` links, in chat text.
///
/// Matching is done by `NSDataDetector`, then cleaned up the way people
/// expect in chat:
/// - only `http`/`https` links, written with a scheme or starting with `www.`
///   (bare domains such as `readme.md` are ignored to avoid false positives),
///   and `irc`/`ircs` links, written with their scheme (not `irc6`, or any
///   other scheme);
/// - trailing sentence punctuation (`. , ; : ! ?`) and stray quotes are dropped;
/// - closing brackets are kept only when balanced inside the URL, so
///   `(see https://en.wikipedia.org/wiki/Swift_(programming_language))`
///   yields the Wikipedia URL with exactly one closing parenthesis;
/// - wrappers such as `<https://…>`, `"https://…"` or `*https://…*` are excluded.
///
/// An IRC link's "#channel" is part of it, so the channel names Vela links
/// in messages skip it (they skip every link's range), and so do previews,
/// which look at web links only (``webLinks(in:)``).
public enum LinkDetector {
    /// The web and IRC links in `text`, in order.
    public static func links(in text: String) -> [DetectedLink] {
        guard mayContainLinks(text) else { return [] }
        let detector = Self.detector
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
        var results: [DetectedLink] = []

        for match in detector.matches(in: text, options: [], range: fullRange) {
            guard let matchRange = Range(match.range, in: text) else { continue }
            let matchedText = text[matchRange]
            guard hasAcceptablePrefix(matchedText) else { continue }

            let opener = matchRange.lowerBound > text.startIndex
                ? text[text.index(before: matchRange.lowerBound)]
                : nil
            let trimmedEnd = trimmedEndIndex(of: matchedText, openedBy: opener)
            guard trimmedEnd > matchRange.lowerBound else { continue }
            let range = matchRange.lowerBound..<trimmedEnd

            let url: URL?
            if trimmedEnd == matchRange.upperBound {
                url = match.url
            } else {
                url = resolveURL(for: String(text[range]), detector: detector)
            }
            guard let url, let scheme = url.scheme?.lowercased(),
                  Self.schemes.contains(scheme), url.host() != nil
            else { continue }
            results.append(DetectedLink(url: url, range: range))
        }
        return results
    }

    /// The web links in `text` (`http` and `https`), in order: what's
    /// previewed, gathered for Recap or suggested for site rules. Never an
    /// IRC link, which nothing fetches.
    public static func webLinks(in text: String) -> [DetectedLink] {
        links(in: text).filter(\.isWeb)
    }

    /// The schemes found: the web's, and IRC's (`irc6` isn't one).
    private static let schemes: Set<String> = ["http", "https", "irc", "ircs"]

    // NSRegularExpression (and so NSDataDetector) is documented as immutable
    // and safe to use from multiple threads.
    /// Cheap pre-check: most chat lines contain no links at all. False means
    /// `links(in:)` finds nothing; true means it might.
    public static func mayContainLinks(_ text: String) -> Bool {
        text.contains("://") || text.range(of: "www.", options: .caseInsensitive) != nil
    }

    private static let detector: NSDataDetector = {
        do {
            return try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        } catch {
            fatalError("NSDataDetector for links is unavailable: \(error)")
        }
    }()

    private static func hasAcceptablePrefix(_ text: Substring) -> Bool {
        let lower = text.prefix(8).lowercased()
        return lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("www.")
            || lower.hasPrefix("irc://") || lower.hasPrefix("ircs://")
    }

    private static let closerForOpener: [Character: Character] = [
        "<": ">", "(": ")", "[": "]", "{": "}", "\"": "\"", "'": "'",
        "*": "*", "_": "_", "`": "`", "«": "»", "“": "”", "‘": "’",
    ]

    /// Strips characters at the end of a match that belong to the sentence
    /// rather than to the URL.
    private static func trimmedEndIndex(of text: Substring, openedBy opener: Character?) -> String.Index {
        var end = text.endIndex
        let start = text.startIndex
        // A symmetric wrapper (`*url*`, `_url_`, `'url'`) is stripped once.
        var wrapperCloser = opener.flatMap { closerForOpener[$0] }

        while end > start {
            let last = text[text.index(before: end)]
            let body = text[start..<text.index(before: end)]
            var shouldTrim: Bool
            switch last {
            case ".", ",", ";", ":", "!", "?", "…", "\"", ">", "”", "’", "»":
                shouldTrim = true
            // Brackets are kept only when they close one opened inside the URL.
            case ")":
                shouldTrim = count("(", in: body) <= count(")", in: body)
            case "]":
                shouldTrim = count("[", in: body) <= count("]", in: body)
            case "}":
                shouldTrim = count("{", in: body) <= count("}", in: body)
            case "'":
                // Keep an apostrophe that pairs with another one inside the URL.
                shouldTrim = last == wrapperCloser || count("'", in: body).isMultiple(of: 2)
            case "*", "_", "`":
                shouldTrim = last == wrapperCloser
            default:
                shouldTrim = false
            }
            if shouldTrim, last == wrapperCloser { wrapperCloser = nil }
            guard shouldTrim else { break }
            end = text.index(before: end)
        }
        return end
    }

    private static func count(_ character: Character, in text: Substring) -> Int {
        text.reduce(0) { $1 == character ? $0 + 1 : $0 }
    }

    /// Builds the URL for trimmed link text by running the detector again,
    /// which takes care of IDNA hosts and percent-encoding.
    private static func resolveURL(for text: String, detector: NSDataDetector) -> URL? {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        if let match = detector.firstMatch(in: text, options: [], range: range),
           match.range == range, let url = match.url {
            return url
        }
        let lower = text.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("irc://") || lower.hasPrefix("ircs://") {
            return URL(string: text)
        }
        return URL(string: "https://" + text)
    }
}
