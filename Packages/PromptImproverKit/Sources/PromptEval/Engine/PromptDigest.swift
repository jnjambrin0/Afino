import CryptoKit
import Foundation
import PIPrompts

/// Fingerprint synthetic inputs and rendered instructions. Rechecking an old
/// output is useful for calibration, but cannot verify changed instructions.
enum PromptDigest {
    static func make(fixtures: [Fixture], packs: TargetPackLibrary, composer: PromptComposer) throws(EvalError) -> String {
        var hash = SHA256()
        func append(_ text: String) {
            hash.update(data: Data("\(text.utf8.count):".utf8))
            hash.update(data: Data(text.utf8))
        }
        append("afino-prompts/1")
        append(RubricJudge.systemPrompt)
        for fixture in fixtures.sorted(by: { $0.id < $1.id }) {
            guard let target = packs.pack(withID: fixture.target) else {
                throw .usage("Unknown target for \(fixture.id)")
            }
            append(fixture.id)
            append(fixture.target)
            append(target.coversModels)
            append(fixture.fixedRevision ? "fixed" : "generated")
            var conversation = composer.startConversation(draft: fixture.draft, target: target)
            if let revision = fixture.refine {
                // Use a reproducible stand-in for a generated first version.
                conversation.appendRevision(previousOutput: fixture.draft, instruction: revision)
            }
            let prompt = composer.compose(conversation, target: target, preferences: fixture.promptPreferences)
            for block in prompt.systemBlocks { append(block) }
            for turn in prompt.turns {
                append(turn.role.rawValue)
                append(turn.text.replacingOccurrences(of: "draft id=\"\(conversation.draftID)\"", with: "draft id=\"*\""))
            }
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
