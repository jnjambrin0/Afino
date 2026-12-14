import Foundation
import PIPrompts
import PIProviders

/// Builds engine requests exactly as the app does.
enum EvalRequestBuilder {
    /// The request the app would send for `conversation`.
    static func request(
        for conversation: PromptConversation,
        target: TargetPack,
        preferences: PromptPreferences,
        selection: EngineSelection,
        composer: PromptComposer
    ) -> EngineRequest {
        let prompt = composer.compose(conversation, target: target, preferences: preferences)
        return EngineRequest(
            selection: selection,
            systemBlocks: prompt.systemBlocks,
            conversation: prompt.turns.map { turn in
                switch turn {
                case .user(let text): .user(text)
                case .assistant(let text): .assistant(text)
                }
            }
        )
    }
}
