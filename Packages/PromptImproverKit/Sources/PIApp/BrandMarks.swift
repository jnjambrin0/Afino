import PIDesign
import PIPrompts
import PIProviders

extension ProviderID {
    var brandMark: EBrandMark {
        switch self {
        case .anthropic: .anthropic
        case .openai: .openai
        }
    }
}

extension TargetPack {
    /// Resolve by product ID. For example, Claude and Anthropic have
    /// different marks even when both ends use the same provider.
    var displayMark: EMonogram {
        switch id {
        case "claude": .brand(.claude)
        case "gpt": .brand(.openai)
        case "gemini": .brand(.gemini)
        case "codex": .brand(.codex)
        case "claude-code": .brand(.claudeCode)
        case "perplexity": .brand(.perplexity)
        case "grok": .brand(.grok)
        default:
            switch badge {
            case .symbol(let name): .symbol(name)
            case .monogram(let text): .letters(text)
            }
        }
    }
}
