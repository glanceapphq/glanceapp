import Foundation

/// Finds text that shouldn't end up in a posted screenshot: email addresses, phone numbers,
/// payment card numbers and API keys or tokens.
///
/// Works on plain strings and knows nothing about Vision, so every rule is unit-testable.
/// Detection is a safety net, not a guarantee: it errs towards hiding a little too much,
/// because a false positive is one click to delete and a missed secret is not.
nonisolated struct SensitiveDataDetector: Sendable {
    enum Kind: Sendable {
        case email
        case phone
        case card
        case token
    }

    struct Match: Equatable, Sendable {
        let kind: Kind
        let range: Range<String.Index>
    }

    /// Everything sensitive in `text`, in order of position, without overlaps.
    ///
    /// When rules overlap the more specific one wins: an email beats the token-like string
    /// inside it, and a card number beats the phone number its digits also look like.
    func matches(in text: String) -> [Match] {
        let candidates = emails(in: text)
            + cards(in: text)
            + prefixedTokens(in: text)
            + randomTokens(in: text)
            + phones(in: text)

        var accepted: [Match] = []
        for candidate in candidates where !accepted.contains(where: { $0.range.overlaps(candidate.range) }) {
            accepted.append(candidate)
        }
        return accepted.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    // MARK: - Rules

    private static let email = regex(#"[A-Z0-9._%+\-]+@[A-Z0-9\-]+(?:\.[A-Z0-9\-]+)*\.[A-Z]{2,}"#, caseInsensitive: true)

    /// 13–19 digits, optionally grouped by spaces or dashes, not part of a longer number.
    private static let cardNumber = regex(#"(?<![0-9])[0-9](?:[ \-]?[0-9]){12,18}(?![0-9])"#)

    /// Tokens whose prefix says what they are. The look-behind keeps "risk-…" from matching `sk-`.
    private static let prefixedToken = regex(
        #"(?<![A-Za-z0-9_\-])(?:"#
            + #"sk-[A-Za-z0-9_\-]{16,}"# // OpenAI, Anthropic and others
            + #"|[sr]k_(?:live|test)_[A-Za-z0-9]{16,}"# // Stripe secret and restricted keys
            + #"|gh[pousr]_[A-Za-z0-9]{20,}"# // GitHub tokens
            + #"|github_pat_[A-Za-z0-9_]{20,}"# // GitHub fine-grained tokens
            + #"|xox[abposr]-[A-Za-z0-9\-]{10,}"# // Slack
            + #"|AKIA[0-9A-Z]{16}"# // AWS access key IDs
            + #"|AIza[0-9A-Za-z_\-]{30,}"# // Google API keys
            + #"|eyJ[A-Za-z0-9_\-]{10,}(?:\.[A-Za-z0-9_\-]+){0,2}"# // JWTs: base64 of `{"`
            + #")"#
    )

    /// Unbroken runs of key-like characters. `/` and `.` end a run, so paths and URLs split
    /// into short pieces instead of matching whole.
    private static let tokenCandidate = regex(#"(?<![A-Za-z0-9_\-+=])[A-Za-z0-9_\-+=]{24,}(?![A-Za-z0-9_\-+=])"#)

    /// `NSDataDetector` handles international formats, spaces, dashes and brackets.
    private static let phoneDetector: NSDataDetector? = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue)

    /// Dates such as 2026-12-21 or 21.12.2026 look like phone numbers to `NSDataDetector`.
    private static let date = regex(#"^[0-9]{1,4}[./\-][0-9]{1,2}[./\-][0-9]{1,4}$"#)

    private func emails(in text: String) -> [Match] {
        Self.ranges(of: Self.email, in: text).map { Match(kind: .email, range: $0) }
    }

    private func cards(in text: String) -> [Match] {
        Self.ranges(of: Self.cardNumber, in: text).compactMap { range in
            let digits = text[range].compactMap(\.wholeNumberValue)
            // A row of one digit (0000 0000 …) passes Luhn but is a placeholder, not a card.
            guard Self.isLuhnValid(digits), Set(digits).count > 1 else { return nil }
            return Match(kind: .card, range: range)
        }
    }

    private func prefixedTokens(in text: String) -> [Match] {
        Self.ranges(of: Self.prefixedToken, in: text).map { Match(kind: .token, range: $0) }
    }

    private func randomTokens(in text: String) -> [Match] {
        Self.ranges(of: Self.tokenCandidate, in: text)
            .filter { Self.looksRandom(text[$0]) }
            .map { Match(kind: .token, range: $0) }
    }

    private func phones(in text: String) -> [Match] {
        guard let detector = Self.phoneDetector else { return [] }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { result in
            guard let range = Range(result.range, in: text) else { return nil }
            let candidate = text[range].trimmingCharacters(in: .whitespaces)
            let digitCount = candidate.filter(\.isWholeNumber).count
            // Shorter numbers are prices, years or counts; longer ones aren't phone numbers.
            guard (7...15).contains(digitCount), Self.date.firstMatch(in: candidate, range: NSRange(candidate.startIndex..., in: candidate)) == nil
            else { return nil }
            return Match(kind: .phone, range: range)
        }
    }

    // MARK: - Helpers

    /// The Luhn checksum every payment card number satisfies; it rules out most random digit runs.
    static func isLuhnValid(_ digits: [Int]) -> Bool {
        guard digits.count >= 2 else { return false }
        let sum = digits.reversed().enumerated().reduce(0) { sum, element in
            let (index, digit) = element
            guard index.isMultiple(of: 2) else {
                let doubled = digit * 2
                return sum + (doubled > 9 ? doubled - 9 : doubled)
            }
            return sum + digit
        }
        return sum.isMultiple(of: 10)
    }

    /// Whether a long run of key-like characters looks machine-generated rather than written.
    ///
    /// Requires upper case, lower case and digits together, which random keys almost always
    /// have and words, identifiers, hex hashes and UUIDs don't, plus enough variety
    /// (Shannon entropy) to rule out repetitive strings like `Aa1Aa1Aa1…`.
    static func looksRandom(_ candidate: Substring) -> Bool {
        guard candidate.contains(where: \.isUppercase),
              candidate.contains(where: \.isLowercase),
              candidate.filter(\.isWholeNumber).count >= 2
        else { return false }
        return entropy(of: candidate) >= 3.5
    }

    /// Bits per character.
    static func entropy(of text: Substring) -> Double {
        let counts = Dictionary(text.map { ($0, 1) }, uniquingKeysWith: +).values
        let length = Double(text.count)
        return counts.reduce(0) { entropy, count in
            let probability = Double(count) / length
            return entropy - probability * log2(probability)
        }
    }

    private static func regex(_ pattern: String, caseInsensitive: Bool = false) -> NSRegularExpression {
        // The patterns are constants; a typo is a programming error caught by the tests.
        try! NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : [])
    }

    private static func ranges(of regex: NSRegularExpression, in text: String) -> [Range<String.Index>] {
        regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text) }
    }
}
