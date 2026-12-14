import Darwin
import Foundation
import PIProviders

/// Cross-process reservations. A cancelled request with no final usage keeps its
/// entire reservation. A corrupt file must never silently reset the allowance.
package struct EvaluationBudget: Sendable {
    let directory: URL
    let limit: Double
    package init(directory: URL, limit: Double) {
        self.directory = directory
        self.limit = limit
    }

    package static let live = EvaluationBudget(
        directory: URL.applicationSupportDirectory.appending(path: "AfinoEvaluation/2026-12", directoryHint: .isDirectory),
        limit: 50
    )

    struct Ledger: Codable {
        var spent = 0.0
        var pending: [String: Double] = [:]
    }

    private func transact(_ change: (inout Ledger) throws -> Void) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let lock = open(directory.appending(path: "budget.lock").path, O_CREAT | O_RDWR | O_EXLOCK, 0o600)
        guard lock >= 0 else { throw EngineError.billing }
        defer { close(lock) }
        let url = directory.appending(path: "budget.json")
        var state: Ledger
        do {
            state = try JSONDecoder().decode(Ledger.self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            state = Ledger()
        }
        try change(&state)
        try JSONEncoder().encode(state).write(to: url, options: .atomic)
    }

    package static func maximum(for request: EngineRequest, provider: ProviderID) throws -> Double {
        guard let tariff = Tariff.bundled[request.model], provider == tariff.provider,
              request.maxOutputTokens > 0 else { throw EngineError.billing }
        // One token per UTF-8 byte plus framing, longest tier and a
        // margin for prompt framing and account-specific uplifts.
        let bytes = request.systemBlocks.reduce(0) { $0 + $1.utf8.count }
        let input = request.turns.reduce(bytes + 4096) { count, turn in
            switch turn {
            case .user(let text), .assistant(let text): count + text.utf8.count + 128
            }
        }
        let rate = tariff.extended ?? tariff.standard
        let maximum = (Double(input) * rate.write + Double(request.maxOutputTokens) * rate.output) * 1.25 / 1e6
        return maximum
    }

    package func summary() throws -> String {
        let url = directory.appending(path: "budget.json")
        let ledger: Ledger
        do {
            ledger = try JSONDecoder().decode(Ledger.self, from: Data(contentsOf: url))
        } catch CocoaError.fileReadNoSuchFile {
            ledger = Ledger()
        }
        let pending = ledger.pending.values.reduce(0, +)
        return String(format: "Campaign USD %.2f · booked incl. margin %.6f · pending %.6f (%d) · available %.6f",
                      limit, ledger.spent, pending, ledger.pending.count, max(0, limit - pending - ledger.spent))
    }

    package func reserve(_ maximum: Double) throws -> String {
        let id = UUID().uuidString
        try transact { state in
            guard maximum.isFinite, maximum > 0, state.spent >= 0,
                  state.pending.values.allSatisfy({ $0 > 0 }),
                  state.spent + state.pending.values.reduce(0, +) + maximum <= limit else { throw EngineError.billing }
            state.pending[id] = maximum
        }
        return id
    }

    package func settle(_ id: String, actual: Double) throws {
        try transact { state in
            guard actual >= 0, actual.isFinite, state.pending.removeValue(forKey: id) != nil else { throw EngineError.billing }
            state.spent += actual
        }
    }
}

/// Installed only for live evaluations. Both the engine and the graders receive
/// this client. No automatic retries or multi-model failover under one reservation.
package struct MeteredProvider: PromptEngineProvider {
    let base: any PromptEngineProvider
    let budget: EvaluationBudget
    package init(base: any PromptEngineProvider, budget: EvaluationBudget) {
        self.base = base
        self.budget = budget
    }

    package var id: ProviderID { base.id }

    package func models(key: APIKey) async throws -> [RemoteModel] { try await base.models(key: key) }
    package func prewarm() async { await base.prewarm() }

    package func stream(_ request: EngineRequest, key: APIKey) -> AsyncThrowingStream<EngineEvent, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try Task.checkCancellation()
                    guard let tariff = Tariff.bundled[request.model], tariff.provider == id else { throw EngineError.billing }
                    let maximum = try EvaluationBudget.maximum(for: request, provider: id)
                    let reservation = try budget.reserve(maximum)
                    var bounded = request
                    bounded.serverSideFallback = false
                    var served = request.model
                    for try await event in base.stream(bounded, key: key) {
                        if case let .started(model, _) = event { served = model }
                        if case let .finished(_, usage) = event, let usage, served == request.model,
                           let actual = tariff.cost(usage) {
                            try budget.settle(reservation, actual: actual * 1.25)
                        }
                        continuation.yield(event)
                        if case .finished = event { break }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: EngineFailure(normalizing: error, provider: id))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
