import Foundation
import NaturalLanguage

/// The panel and the evaluation harness count the same units. Whitespace
/// separates words and a standalone markdown bullet is not a word.
public enum PromptRevision {
    public static func words(_ text: String) -> [Substring] {
        text.split(whereSeparator: \.isWhitespace).filter { token in
            token.contains { $0.isLetter || $0.isNumber }
        }
    }

    public static func isShortening(_ instruction: String) -> Bool {
        ["shorter", "más corto"].contains(TextNormalization.trimmed(instruction).lowercased())
    }

    public static func preservesSource(_ instruction: String?) -> Bool {
        guard let instruction else { return true }
        return isShortening(instruction) || ["more detailed", "más detallado", "add examples", "añadir ejemplos"]
            .contains(TextNormalization.trimmed(instruction).lowercased())
    }

    /// Avoid guessing on mixed or code-heavy prompts. Never reflect raw input
    /// into a new instruction. Language identification runs locally.
    private static func outputLanguage(_ previous: String) -> String {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(previous.prefix(6000)))
        if let lang = recognizer.dominantLanguage,
           (recognizer.languageHypotheses(withMaximum: 2)[lang] ?? 0) >= 0.85 {
            if lang == .english { return "Write in English." }
            if lang == .spanish { return "Write in Spanish." }
        }
        return "Preserve the previous prompt’s language."
    }

    /// The budget applies only to the editable part of the prompt. Never cut
    /// code to meet a length target, or ask the target model for a shorter answer.
    static func shorteningHint(previous: String) -> String {
        let count = words(previous).count
        guard !previous.isEmpty else { return "" }
        let language = outputLanguage(previous)
        let cues = RevisionIntegrity.qualifiers(previous)
        let preference = cues.isEmpty ? "" :
            " Retain each exact qualifier from the previous prompt: «\(cues.joined(separator: "», «"))». Keep each with the same item and condition. Compress other wording instead."
        let fixed = ProtectedSource.blocks(in: previous).reduce(0) { $0 + words($1.key).count * $1.value }
        let editable = max(0, count - fixed)
        let cut = editable * (editable >= 120 ? 40 : 25) / 100
        let goal = editable >= 40
            ? " The previous prompt has \(count) words. Aim for about \(count - cut) words by removing \(cut) words of overhead. Treat this as a ceiling unless required detail prevents it."
            : ""
        return """
             Shorten the prompt itself. \(language) The button label is not a request for translation.\(goal) Never put this editing budget into the deliverable.
            Use the original draft and the user's subsequent changes as the authority. Keep the speaker, relationships and owners of actions explicit. Do not turn another person into the speaker, or replace a named person or relative with a generic role. Preserve what is requested, forbidden, optional, conditional, approximate or undecided. Retain the people, exact values and units, dates, identifiers, examples, links, literal quotes, fields and source blocks. Drop any earlier unsupported additions.
            Rebuild in fewer words. Start with a direct imperative and group related details in compact, readable clauses. State each distinct point once. Omit repeated framing, padding, empty headings, redundant subjects and introductions. Use the shortest unambiguous wording. Keep an allowed option optional.
            Check each original condition against the result silently, including exceptions and the exact scope of negations. Tighten any wordy clauses once more. Keep details even if they prevent meeting the goal.\(preference)\(ProtectedSource.repeatedFieldHint(previous)) Return the complete prompt alone.
            """
    }
}
