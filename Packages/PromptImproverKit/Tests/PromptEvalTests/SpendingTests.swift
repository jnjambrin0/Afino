import Foundation
import Testing
import PIEvaluationSupport
import PIProviders
@testable import PromptEval

struct SpendingTests {
    @Test func noTransportOnOverdrawnOrUnpricedRequests() async throws {
        let path = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        let budget = EvaluationBudget(directory: path, limit: 0.30)
        let base = ScriptedProvider(id: .anthropic) { _ in .text("hello") }
        let metered = MeteredProvider(base: base, budget: budget)
        _ = try budget.reserve(0.30)
        let key = APIKey("sk-ant-fake")
        for model in ["claude-sonnet-5-5", "unknown"] {
            let request = EngineRequest(model: model, turns: [.user("hello")])
            let result = await StreamCollector.collect(request, provider: metered, key: key)
            #expect(result.measurement.error?.name == "billing")
        }
        #expect(base.requests.isEmpty)
        #expect(try budget.summary().contains("(1)"))
    }

    @Test func concurrentProcessesCannotSpendTheSameBalance() async throws {
        let path = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        let accepted = await withTaskGroup(of: Bool.self, returning: Int.self) { group in
            for _ in 0..<2 {
                group.addTask { (try? EvaluationBudget(directory: path, limit: 0.30).reserve(0.20)) != nil }
            }
            var count = 0
            for await result in group where result { count += 1 }
            return count
        }
        #expect(accepted == 1)
    }

    @Test func raisingTheLimitDoesNotForgetSettledOrOutstandingCharges() throws {
        let path = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: path) }
        let pilot = EvaluationBudget(directory: path, limit: 20)
        let settled = try pilot.reserve(12)
        try pilot.settle(settled, actual: 10)
        _ = try pilot.reserve(5)
        let campaign = EvaluationBudget(directory: path, limit: 50)
        #expect(throws: (any Error).self) { try campaign.reserve(36) }
        _ = try campaign.reserve(35)
        #expect(throws: (any Error).self) { try pilot.reserve(0.01) }
    }

    @Test func reservationsAreSharedAcrossExecutions() throws {
        let path = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        let a = EvaluationBudget(directory: path, limit: 0.30)
        let reservation = try a.reserve(0.20)
        let b = EvaluationBudget(directory: path, limit: 0.30)
        #expect(throws: (any Error).self) { try b.reserve(0.20) }
        try a.settle(reservation, actual: 0.08)
        _ = try b.reserve(0.20)
        #expect(throws: (any Error).self) { try a.reserve(0.03) }
    }
}
