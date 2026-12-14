import Foundation

/// Standard text rates in USD per million tokens. Writes use the default TTL
/// (OpenAI 30 min, Anthropic 5 min). Reasoning is included in output.
public struct TokenRate: Codable, Equatable, Sendable {
    public let input, output, read, write: Double

    public init(_ input: Double, _ output: Double, _ read: Double, _ write: Double) {
        self.input = input
        self.output = output
        self.read = read
        self.write = write
    }

    public var valid: Bool {
        [input, output, read, write].allSatisfy { $0.isFinite && $0 >= 0 && $0 < 100_000 }
    }
}

public struct Tariff: Codable, Equatable, Sendable {
    public let provider: ProviderID
    public let standard: TokenRate
    public let threshold: Int?
    public let extended: TokenRate?

    public init(_ provider: ProviderID, _ standard: TokenRate, above threshold: Int? = nil, extended: TokenRate? = nil) {
        self.provider = provider
        self.standard = standard
        self.threshold = threshold
        self.extended = extended
    }

    public func rate(input: Int) -> TokenRate {
        if let threshold, let extended, input > threshold { return extended }
        return standard
    }

    public func cost(_ usage: TokenUsage) -> Double? {
        guard let input = usage.inputTokens, let output = usage.outputTokens else { return nil }
        let cached = usage.cacheReadInputTokens ?? 0
        let written = usage.cacheCreationInputTokens ?? 0
        guard [input, output, cached, written].allSatisfy({ (0...1_000_000_000).contains($0) }) else { return nil }
        let fresh = provider == .openai ? input - cached - written : input
        guard fresh >= 0 else { return nil }
        let rates = rate(input: fresh + cached + written)
        let base = Double(fresh) * rates.input + Double(output) * rates.output
        return (base + Double(cached) * rates.read + Double(written) * rates.write) / 1_000_000
    }

    public static let reviewed = "2026-12-14"
    public static func source(_ provider: ProviderID) -> URL {
        URL(string: provider == .openai ? "https://developers.openai.com/api/docs/pricing" :
            "https://platform.claude.com/docs/en/about-claude/pricing")!
    }

    public static let bundled: [String: Tariff] = {
        func gpt(_ input: Double, _ output: Double, _ read: Double) -> Tariff {
            Tariff(.openai, TokenRate(input, output, read, input * 1.25), above: 272_000,
                   extended: TokenRate(input * 2, output * 1.5, read * 2, input * 2.5))
        }
        return [
            "gpt-6.3-astra": gpt(8, 40, 0.4), "gpt-6.2-astra": gpt(8, 40, 0.4),
            "gpt-6.2-sol": gpt(2, 10, 0.1), "gpt-6.1-terra": gpt(1, 5, 0.05),
            "gpt-6-luna": gpt(0.1, 0.5, 0.01),
            "claude-fable-5-2": Tariff(.anthropic, TokenRate(8, 40, 0.2, 10)),
            "claude-opus-5-5": Tariff(.anthropic, TokenRate(4, 20, 0.2, 5)),
            "claude-sonnet-5-5": Tariff(.anthropic, TokenRate(2, 10, 0.1, 2.5)),
            "claude-haiku-5-5": Tariff(.anthropic, TokenRate(0.1, 0.5, 0.01, 0.125), above: 100_000,
                                      extended: TokenRate(0.5, 2.5, 0.05, 0.625))
        ]
    }()
}
