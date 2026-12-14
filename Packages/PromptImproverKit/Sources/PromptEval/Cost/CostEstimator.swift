import Foundation
import PIProviders

/// US dollars per million tokens.
struct ModelPrice: Sendable, Hashable {
    var input: Double
    var output: Double
}

/// Tokens one request is expected to use, for the cost shown before a run.
struct RequestEstimate: Sendable, Hashable {
    var model: String
    var inputTokens: Int
    var outputTokens: Int
    /// Judge requests are listed apart from engine requests to the same model.
    var isJudge = false
}

/// The estimate for one model (and role): how many requests and what they should cost.
struct CostLine: Sendable, Hashable {
    var model: String
    var isJudge = false
    var requests: Int
    var inputTokens: Int
    var outputTokens: Int
    /// Nil when the model is not in the price table.
    var cost: Double?
}

/// Rough costs from a small built-in price table. Estimates ignore caching discounts, so they
/// err on the high side; costs from reported usage apply them.
enum CostEstimator {
    /// List prices by model id. A model without an entry shows its cost as "n/a", so every model
    /// a configuration or the judge uses has one; update the table when a provider changes prices.
    static let prices = Tariff.bundled.mapValues {
        ModelPrice(input: $0.standard.input, output: $0.standard.output)
    }

    /// The usual rough rule: four characters to a token.
    static func estimatedTokens(characters: Int) -> Int {
        (max(0, characters) + 3) / 4
    }

    /// Extra output tokens spent thinking, by effort.
    static func reasoningAllowance(effort: Effort?, thinkingDisabled: Bool) -> Int {
        guard !thinkingDisabled else { return 0 }
        switch effort {
        case .none?: return 0
        case .low?: return 300
        case .medium?, nil: return 1_000
        case .high?: return 3_000
        case .xhigh?: return 6_000
        case .max?: return 10_000
        }
    }

    /// Visible output tokens for a rewrite of `draft`: a little longer than the draft, within
    /// 150–2,500.
    static func estimatedOutputTokens(forDraft draft: String) -> Int {
        let draftTokens = estimatedTokens(characters: draft.count)
        return min(max(draftTokens * 13 / 10 + 150, 150), 2_500)
    }

    /// The list-price cost of the tokens; nil for a model without a price.
    static func cost(model: String, inputTokens: Int, outputTokens: Int) -> Double? {
        guard let price = prices[model] else { return nil }
        return (Double(inputTokens) * price.input + Double(outputTokens) * price.output) / 1_000_000
    }

    /// The cost of a finished request from the usage the provider reported. Anthropic counts
    /// cache reads and writes apart from `input_tokens`; OpenAI counts cached tokens inside it.
    static func actualCost(model: String, provider: ProviderID, usage: UsageRecord) -> Double? {
        guard let tariff = Tariff.bundled[model], tariff.provider == provider else { return nil }
        return tariff.cost(TokenUsage(inputTokens: usage.inputTokens, outputTokens: usage.outputTokens,
                                      cacheReadInputTokens: usage.cacheReadInputTokens,
                                      cacheCreationInputTokens: usage.cacheCreationInputTokens))
    }

    /// Groups estimates by model and role: engine lines first, then judge lines, each in
    /// first-seen order.
    static func lines(for estimates: [RequestEstimate]) -> [CostLine] {
        struct Key: Hashable {
            var model: String
            var isJudge: Bool
        }
        var order: [Key] = []
        var lines: [Key: CostLine] = [:]
        for estimate in estimates {
            let key = Key(model: estimate.model, isJudge: estimate.isJudge)
            var line = lines[key] ?? {
                order.append(key)
                return CostLine(model: estimate.model, isJudge: estimate.isJudge, requests: 0, inputTokens: 0, outputTokens: 0, cost: 0)
            }()
            line.requests += 1
            line.inputTokens += estimate.inputTokens
            line.outputTokens += estimate.outputTokens
            if let rate = Tariff.bundled[key.model]?.rate(input: estimate.inputTokens) {
                let charge = Double(estimate.inputTokens) * rate.input + Double(estimate.outputTokens) * rate.output
                line.cost = (line.cost ?? 0) + charge / 1_000_000
            } else { line.cost = nil }
            lines[key] = line
        }
        let sorted = order.filter { !$0.isJudge } + order.filter(\.isJudge)
        return sorted.compactMap { lines[$0] }
    }

    /// "$0.42", "$12.30", "<$0.01".
    static func format(_ cost: Double?) -> String {
        guard let cost else { return "n/a" }
        if cost > 0, cost < 0.01 { return "<$0.01" }
        return String(format: "$%.2f", cost)
    }
}
