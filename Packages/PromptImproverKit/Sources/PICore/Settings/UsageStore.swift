import Foundation
import Observation
import PIFoundation
import PIProviders

/// Only provider-supplied counts and the prices used at the time. Never holds
/// a draft, question, key, response text or remote request identifier.
public nonisolated struct UsageCharge: Codable, Equatable, Sendable {
    public var provider: ProviderID
    public var model: String
    public var day: String
    public var amount: Double?
    public var input: Int
    public var output: Int
    public var read: Int
    public var write: Int
    public var incomplete: Bool
    public var rateDate: String
    var improvement: UUID
}

public nonisolated struct UsageDay: Codable, Equatable, Sendable {
    public var day: String
    public var provider: ProviderID
    public var model: String
    public var amount = 0.0
    public var calls = 0
    public var tokens = 0
    public var incomplete = 0

    mutating func add(_ charge: UsageCharge) {
        calls += 1
        tokens += charge.input + charge.output + charge.read + charge.write
        amount += charge.amount ?? 0
        if charge.incomplete { incomplete += 1 }
    }
}

@Observable
public final class UsageStore {
    private nonisolated struct Snapshot: Codable, Equatable, Sendable {
        var days: [UsageDay] = []
        var recent: [UsageCharge] = []
        var started = Date()
        var paused = false
        var gaps = false
    }

    private static let key = ConfigKey("localTokenUsage.v1", default: JSONConfigValue(Snapshot()))
    @ObservationIgnored private let config: ConfigStore
    private var data: Snapshot
    public var days: [UsageDay] { data.days }
    public var started: Date { data.started }
    public var hasGaps: Bool { data.gaps }
    public var enabled: Bool {
        get { !data.paused }
        set {
            data.paused = !newValue
            if !newValue { data.gaps = true }
            generation &+= 1
            save()
        }
    }

    /// Clearing or pausing during a request also discards its pending measurement.
    private(set) var generation = 0
    public init(config: ConfigStore) {
        self.config = config
        data = config.isSet(Self.key) ? config.value(for: Self.key).value : Snapshot()
        if !config.isSet(Self.key) { save() }
    }

    public static func day(_ date: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents(in: .current, from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public func clear() {
        generation &+= 1
        data = Snapshot(paused: !enabled, gaps: !enabled)
        save()
    }

    func charges(for id: UUID) -> [UsageCharge] {
        data.recent.filter { $0.improvement == id }
    }

    func record(id: UUID, at date: Date, provider: ProviderID, model: String, usage: TokenUsage?,
                tariff: Tariff?, rateDate: String, incomplete: Bool) {
        guard enabled else { return }
        let cost = tariff?.provider == provider ? usage.flatMap { tariff?.cost($0) } : nil
        let read = usage?.cacheReadInputTokens ?? 0
        let write = usage?.cacheCreationInputTokens ?? 0
        let total = usage?.inputTokens ?? 0
        let day = Self.day(date)
        let charge = UsageCharge(provider: provider, model: model, day: day, amount: cost,
                                 input: provider == .openai ? max(0, total - read - write) : total,
                                 output: usage?.outputTokens ?? 0, read: read, write: write,
                                 incomplete: incomplete || cost == nil, rateDate: rateDate, improvement: id)
        if let index = data.days.lastIndex(where: { $0.day == day && $0.provider == provider && $0.model == model }) {
            data.days[index].add(charge)
        } else {
            var row = UsageDay(day: day, provider: provider, model: model)
            row.add(charge)
            data.days.append(row)
        }
        // Keep recent breakdowns bounded, independently of daily totals. Evict
        // whole improvements to avoid showing a partial amount as complete.
        data.recent.append(charge)
        if data.recent.count > 500, let oldest = data.recent.first?.improvement {
            data.recent.removeAll { $0.improvement == oldest }
        }
        save()
    }

    private func save() { config.set(JSONConfigValue(data), for: Self.key) }
}
