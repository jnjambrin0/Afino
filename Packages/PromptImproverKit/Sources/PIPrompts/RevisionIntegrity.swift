import Foundation
import NaturalLanguage

/// A conservative, local check before automatic copying. It can flag missing
/// evidence but cannot prove semantic equivalence. No data leaves this process.
public enum RevisionIntegrity {
    public static func needsReview(previous: String, shortened: String) -> Bool {
        !missingRanges(previous: previous, shortened: shortened).isEmpty
    }

    /// UTF-16 ranges for NSTextView. Keep the evidence in the comparison itself,
    /// never in settings, analytics or a second call to a provider.
    public static func missingRanges(previous: String, shortened: String) -> [NSRange] {
        guard previous != shortened else { return [] }
        let before = evidence(previous)
        let retained = Set(evidence(shortened).keys)
        var ranges = before.compactMap { retained.contains($0.key) ? nil : $0.value }
        for cue in softConstraints {
            if let original = cue.source.firstMatch(in: previous, range: NSRange(previous.startIndex..., in: previous)),
               cue.accepted.firstMatch(in: shortened, range: NSRange(shortened.startIndex..., in: shortened)) == nil {
                ranges.append(original.range)
            }
        }
        let remaining = Set(shortened.lowercased().split { !$0.isLetter }.map(String.init))
        for (name, range) in namedTokens(previous) where !remaining.contains(name) {
            ranges.append(range)
        }
        return Set(ranges).sorted { ($0.location, $0.length) < ($1.location, $1.length) }
    }

    /// Keep feasibility, permission and exclusivity separate. For example,
    /// “if space permits, you may” carries two independent qualifications.
    /// These cues cannot prove what a condition modifies.
    private struct Cue {
        let source: NSRegularExpression
        let accepted: NSRegularExpression

        // More flexible paraphrases apply only to the local check. They must
        // never let arbitrary content from the draft enter the editing hint.
        init(_ pattern: String, alsoAccept: String? = nil) {
            source = try! NSRegularExpression(pattern: pattern, options: .caseInsensitive)
            if let alsoAccept {
                accepted = try! NSRegularExpression(pattern: pattern + "|" + alsoAccept, options: .caseInsensitive)
            } else {
                accepted = source
            }
        }
    }

    private static let softConstraints = [
        Cue(#"\b(?:si (?:sobra|queda|hay) espacio|si (?:cabe|entra)|si el espacio lo permite|if (?:there(?: is|[’']s) )?(?:(?:enough|spare) )?(?:room|space)|if (?:it|that) fits)\b"#),
        Cue(#"\b(?:prefiero|preferimos|preferiría|preferentemente|preferible(?:mente)?|de preferencia|a ser posible|idealmente|prefer(?:red|ence|ably)?|ideally|would rather)\b"#),
        Cue(#"\b(?:is (?:also )?(?:fine|acceptable|allowed|ok(?:ay)?)|(?:fine|acceptable|allowed|ok(?:ay)?) (?:too|as well)|will do|is an option|would work|también (?:vale|sirve)|es aceptable|como opción)\b"#),
        Cue(#"\b(?:en (?:la medida de )?lo posible|cuando sea (?:posible|viable)|si (?:es|fuera|resulta) (?:posible|viable)|si se puede|de ser posible|(?:if|where|when) (?:possible|feasible|practical)|as far as possible)\b"#,
            alsoAccept: #"\b(?:procura(?:ndo)?|preferiblemente|preferably|wherever possible)\b"#),
        Cue(#"\b(?:(?<!no )puedes (?:incluir|añadir|mencionar|agregar|usar|proponer)|si quieres|opcionalmente|you (?:may|can) (?:include|add|mention|use|suggest)|optionally|if you (?:like|wish|want))\b"#),
        Cue(#"\b(?:(?:solo|sólo|únicamente|exclusivamente) si|only if)\b"#,
            alsoAccept: #"\b(?:solo|sólo|únicamente|exclusivamente) (?:\p{L}{1,24} ){1,3}si\b"#),
        Cue(#"\b(?:(?:solo|sólo|únicamente|exclusivamente) (?:(?:ocurre|sucede|pasa|aparece|se produce) )?(?:tras|después de)|only (?:(?:happens|occurs|appears|starts) )?after|not until)\b"#),
    ]

    /// One short, closed-vocabulary cue per category. No surrounding text,
    /// names, control characters, code or user-supplied delimiters.
    static func qualifiers(_ value: String) -> [String] {
        let span = NSRange(value.startIndex..., in: value)
        return softConstraints.compactMap { pattern in
            guard let match = pattern.source.firstMatch(in: value, range: span),
                  let range = Range(match.range, in: value) else { return nil }
            let cue = value[range]
            guard cue.count <= 40, cue.allSatisfy({ $0.isLetter || " ’'".contains($0) }) else { return nil }
            return String(cue)
        }
    }

    // Keep an email match bounded on long identifiers, even with no @.
    // Dates are matched as pairs to allow "June 3" → "3 June" but flag "3 July".
    private static let literal = try! NSRegularExpression(
        pattern: #"(?m)^\h*[0-9]{1,3}[.)]\h+|(https?://[^\s<>"\]]+|(?<![\w.+-])[\w.+-]{1,64}@[\w.-]{1,255}\.[\p{L}]{2,63}|(?<!\d)[−-]?[0-9]+(?:[.,:/-][0-9]+)*(?:\h*%)?)"#)
    private static let date: NSRegularExpression = {
        let month = "january|february|march|april|may|june|july|august|september|october|november|december|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre"
        return try! NSRegularExpression(
            pattern: #"\b(?:(\#(month))\h+([0-9]{1,2})(?:st|nd|rd|th)?|([0-9]{1,2})(?:st|nd|rd|th)?\h+(?:(?:of|de)\h+)?(\#(month)))\b"#,
            options: .caseInsensitive)
    }()

    private static func evidence(_ text: String) -> [String: NSRange] {
        let full = NSRange(text.startIndex..., in: text)
        var items: [String: NSRange] = [:]
        for match in literal.matches(in: text, range: full) {
            // Ordered list markers are matched outside group 1 and skipped.
            guard let span = Range(match.range(at: 1), in: text) else { continue }
            let raw = text[span].trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?»”)"))
            items[raw.filter { !$0.isWhitespace }] = NSRange(location: match.range.location, length: raw.utf16.count)
        }
        for match in date.matches(in: text, range: full) {
            let reversed = match.range(at: 1).location == NSNotFound
            guard let month = Range(match.range(at: reversed ? 4 : 1), in: text),
                  let day = Range(match.range(at: reversed ? 3 : 2), in: text) else { continue }
            items[text[month].lowercased() + "/" + text[day]] = match.range
        }
        return items
    }

    /// The local tagger can include articles or verbs in a name. Compare only
    /// capitalized components. Narrow this to people and places, as paraphrasing
    /// common acronyms is frequent in technical prose.
    private static func namedTokens(_ text: String) -> [String: NSRange] {
        guard text.utf8.count >= 80 else { return [:] }
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        var tokens: [String: NSRange] = [:]
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                             options: [.omitPunctuation, .omitWhitespace, .joinNames]) { tag, range in
            if tag == .personalName || tag == .placeName {
                for part in text[range].split(whereSeparator: { !$0.isLetter }) where part.count >= 3 {
                    guard part.first?.isUppercase == true, part.contains(where: \.isLowercase) else { continue }
                    // Sentence-leading imperatives can be mistagged as names.
                    let prefix = text[..<part.startIndex].suffix(10).last { !$0.isWhitespace }
                    guard let prefix, !".!?".contains(prefix) else { continue }
                    tokens[part.lowercased()] = NSRange(part.startIndex..<part.endIndex, in: text)
                }
            }
            return true
        }
        return tokens
    }
}
