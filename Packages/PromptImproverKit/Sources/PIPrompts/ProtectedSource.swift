import Foundation

/// A prompt can be syntactically complete even when the model dropped a pasted
/// sample. Compare the fenced payloads locally, including repeated examples.
public enum ProtectedSource {
    public static func changed(in output: String, from draft: String) -> Bool {
        let expected = blocks(in: draft)
        if !expected.isEmpty {
            let actual = blocks(in: output)
            if expected.contains(where: { actual[$0.key, default: 0] < $0.value }) { return true }
        }
        guard draft.contains("{{") || draft.contains("<<") else { return false }
        let includeMarkup = isMarkedTemplate(draft)
        let markers = fields(in: draft, includeMarkup: includeMarkup)
        guard !markers.isEmpty else { return false }
        let supplied = fields(in: output, includeMarkup: includeMarkup)
        return markers.contains { supplied[$0.key, default: 0] < $0.value }
    }

    static func isMarkedTemplate(_ text: String) -> Bool {
        (text.contains("</") && text.contains("{{") && text.contains("}}"))
            || (text.contains("<<") && text.contains(">>"))
    }

    /// Check literal tokens, not arbitrary XML content or the prose between tags.
    /// A plain comparison such as "a < b" is not a template.
    private static func fields(in text: String, includeMarkup: Bool) -> [String: Int] {
        let pattern = includeMarkup
            ? #/\{\{[^{}\r\n]{1,128}\}\}|<<[A-Za-z_][\w.-]*>>|<\/?[A-Za-z_][\w.:-]*>|\{[A-Za-z_][\w.-]*\}|\$[A-Z_][A-Z_0-9]*|%s/#
            : #/\{\{[^{}\r\n]{1,128}\}\}/#
        var counts: [String: Int] = [:]
        for match in text.matches(of: pattern) {
            counts[String(text[match.range]), default: 0] += 1
        }
        return counts
    }

    /// Repetitions in a macro are functional. Describe their distribution without
    /// duplicating potentially untrusted field contents in the edit instruction.
    static func repeatedFieldHint(_ text: String) -> String {
        guard text.contains("{{") else { return "" }
        var counts: [String: Int] = [:]
        var order: [String] = []
        for match in text.matches(of: #/\{\{[^{}\r\n]{1,128}\}\}/#) {
            let field = String(text[match.range])
            if counts[field] == nil { order.append(field) }
            counts[field, default: 0] += 1
        }
        guard counts.values.contains(where: { $0 > 1 }) else { return "" }
        let total = counts.values.reduce(0, +)
        let sequence = order.count > 16 ? "" : " Counts by field in order of first appearance: " +
            order.map { String(counts[$0, default: 0]) }.joined(separator: ", ") + "."
        return " Keep all \(total) double-braced field occurrences exactly, even repeats inside definitions, examples and quotations.\(sequence) Do not merge these occurrences or include the counts in your output."
    }

    static func blocks(in text: String) -> [String: Int] {
        guard text.contains("```") else { return [:] }
        let lines = TextNormalization.normalizingLineEndings(text).split(separator: "\n", omittingEmptySubsequences: false)
        var start: (index: Int, fence: OutputPostProcessor.FenceLine)?
        var counts: [String: Int] = [:]
        for (index, line) in lines.enumerated() {
            guard let fence = OutputPostProcessor.fenceLine(line) else { continue }
            guard let opened = start else {
                if !fence.info.contains("`") { start = (index, fence) }
                continue
            }
            guard fence.length >= opened.fence.length, TextNormalization.isBlank(fence.info) else { continue }
            start = nil
            let info = TextNormalization.trimmed(opened.fence.info).lowercased()
            // Explicit wrappers such as ```prompt enclose material meant to be rewritten.
            if !info.isEmpty && OutputPostProcessor.wrapperInfoStrings.contains(info) { continue }
            let body = lines[(opened.index + 1)..<index].joined(separator: "\n")
            if !TextNormalization.isBlank(body) { counts[body, default: 0] += 1 }
        }
        return counts
    }
}
