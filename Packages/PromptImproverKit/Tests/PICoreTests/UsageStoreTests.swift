import Foundation
import PIFoundation
import PIProviders
import Testing
@testable import PICore

@MainActor
struct UsageStoreTests {
    @Test func thePreviousAndCurrentAstraRemainSeparateInUsage() throws {
        let defaults = EphemeralDefaults()
        let config = ConfigStore(defaults: defaults.defaults)
        let store = UsageStore(config: config)
        let date = Date()
        let previous = "gpt-6.2-astra"
        let current = ModelCatalog.selection(for: .quality, provider: .openai).model
        let previousID = UUID()
        for (model, id) in [(previous, previousID), (current, UUID())] {
            let tariff = try #require(Tariff.bundled[model])
            store.record(id: id, at: date, provider: .openai, model: model,
                         usage: TokenUsage(inputTokens: 1_000, outputTokens: 100),
                         tariff: tariff, rateDate: Tariff.reviewed, incomplete: false)
        }

        let restored = UsageStore(config: config)
        #expect(restored.days.map(\.model) == [previous, current])
        let charge = try #require(restored.charges(for: previousID).first)
        #expect(charge.model == previous)
        #expect(charge.amount == 0.012)
    }

    @Test func dailyTotalsOutliveHistoryLimitsAndPriceChanges() throws {
        let defaults = EphemeralDefaults()
        let config = ConfigStore(defaults: defaults.defaults)
        let store = UsageStore(config: config)
        let jan = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 31, hour: 12)))
        let feb = jan.addingTimeInterval(86400)
        let first = UUID()
        func record(_ day: Date, _ price: Double, id: UUID = UUID()) {
            store.record(id: id, at: day, provider: .openai, model: "test", usage: TokenUsage(inputTokens: 1000, outputTokens: 0),
                         tariff: Tariff(.openai, TokenRate(price, 2, 0.1, 1)), rateDate: UsageStore.day(day), incomplete: false)
        }
        record(jan, 1, id: first)
        for _ in 1..<55 { record(jan, 1) }
        record(feb, 2)
        store.enabled = false
        record(feb, 5)
        let restored = UsageStore(config: config)
        #expect(restored.hasGaps && !restored.enabled)
        #expect(restored.days.map(\.calls) == [55, 1])
        #expect(restored.days.map(\.day) == ["2026-01-31", "2026-02-01"])
        #expect(abs(restored.days[0].amount - 0.055) < 1e-8)
        #expect(restored.days[1].amount == 0.002)
        #expect(restored.charges(for: first).first?.amount == 0.001)
        restored.clear()
        #expect(UsageStore(config: config).days.isEmpty)
        #expect(restored.charges(for: first).isEmpty)
    }
}
