import Foundation
import PIProviders

/// Work only with synthetic fixtures known to this build. Separate the blind
/// answer sheet from model and timing metadata so reviewers can score it first.
private struct PairID: Hashable {
    let fixture: String
    let configuration: EvalConfiguration
    let repetition: Int

    init(_ row: RunRecord) {
        fixture = row.fixtureID
        configuration = row.configuration
        repetition = row.repetition
    }
}

private struct Pair: Encodable {
    let number: Int
    let fixture: String
    let target: String
    let original: String
    let reference: RunRecord
    let candidate: RunRecord
}

private struct Review: Codable {
    let number: Int
    let task: String
    var answers: [String] = []
    var scores = [0, 0, 0]
    var omissions = ["", "", ""]
    var inventions = ["", "", ""]
}

private struct Trial: Encodable {
    let number: Int
    let config: String
    let respondent: EvalConfiguration
    let order: [String]
    var measurements: [TurnMeasurement] = []
    var comparable = false
}

extension PromptEvalCLI {
    func compare(_ args: [String]) async throws(EvalError) -> Int32 {
        guard args.count == 3 || (args.count == 5 && args[3] == "--live") else {
            throw .usage("compare reference.jsonl candidate.jsonl new-folder [--live openai|anthropic]")
        }
        let directory = resolve(args[2])
        guard !FileManager.default.fileExists(atPath: directory.path) else { throw .usage("Choose a new folder.") }
        let library = try FixtureLibrary.bundled()
        let revisions = try FixtureLibrary.compression()
        let old = try ResultsStore.readRecords(at: resolve(args[0]))
        let new = try ResultsStore.readRecords(at: resolve(args[1]))
        let index = Dictionary(grouping: old, by: PairID.init)
        guard index.count == old.count, Set(new.map(PairID.init)).count == new.count else {
            throw .usage("Duplicate fixture, configuration and repetition.")
        }
        var pairs: [Pair] = []
        for record in new {
            guard let fixture = library.fixture(withID: record.fixtureID) ?? revisions.fixture(withID: record.fixtureID),
                  let reference = index[PairID(record)]?.first,
                  reference.completionFailure == nil, record.completionFailure == nil,
                  !reference.output.isEmpty, !record.output.isEmpty else { continue }
            // Fixed-input revisions compare against the original prompt alone.
            // Appending a shortcut would tell the respondent to shrink its answer.
            if fixture.fixedRevision {
                guard reference.firstOutput == fixture.draft, record.firstOutput == fixture.draft else { continue }
            }
            let original = fixture.fixedRevision ? fixture.draft : fixture.draft + (fixture.refine.map { "\n\n" + $0 } ?? "")
            pairs.append(Pair(number: pairs.count + 1, fixture: fixture.id, target: fixture.target,
                              original: original, reference: reference, candidate: record))
        }
        console.write("\(pairs.count) complete pairs. Unpaired or incomplete: \(old.count - pairs.count) reference, \(new.count - pairs.count) candidate.")
        guard !pairs.isEmpty else { return 1 }
        for (profile, rows) in Dictionary(grouping: pairs, by: { $0.candidate.configuration.id }).sorted(by: { $0.key < $1.key }) {
            let counts = Dictionary(grouping: rows, by: \.target).mapValues(\.count)
            console.write("\(profile) \(counts.keys.sorted().map { "\($0)=\(counts[$0]!)" }.joined(separator: ", "))")
        }
        if args.count == 3 {
            try ResultsStore.createDirectory(directory)
            try ResultsStore.writeJSON(pairs, to: directory.appending(path: "pairs.json"))
            return 0
        }
        guard let id = ProviderID(rawValue: args[4]), let key = EvalKeys.read(from: environment)[id] else {
            throw .missingKeys("Provide the dedicated test key for the requested respondent.")
        }
        let config = EvalConfiguration.shipped(.balanced, provider: id)
        console.write("Send original drafts and BOTH files' matched prompts to \(config.model) for \(pairs.count * 3) paid answers (up to 4,096 tokens each)? Use trusted synthetic data only. [y/N]")
        guard ["yes", "y"].contains(console.readLine()?.lowercased() ?? "") else { return 1 }
        try ResultsStore.createDirectory(directory)
        try ResultsStore.writeJSON(pairs, to: directory.appending(path: "pairs.json"))
        let provider = makeProvider(id)
        var reviews: [Review] = []
        var trials: [Trial] = []
        for pair in pairs {
            let variants = [("original", pair.original), ("reference", pair.reference.output),
                            ("candidate", pair.candidate.output)].shuffled()
            var trial = Trial(number: pair.number, config: pair.candidate.configuration.id,
                              respondent: config, order: variants.map(\.0))
            var review = Review(number: pair.number, task: pair.original)
            for (_, prompt) in variants {
                var request = EngineRequest(selection: config.selection(), maxOutputTokens: 4096,
                                            systemBlocks: [], turns: [.user(prompt)])
                request.serverSideFallback = false
                let result = await StreamCollector.collect(request, provider: provider, key: key)
                trial.measurements.append(result.measurement)
                guard result.measurement.isComplete, !result.rawText.isEmpty else { break }
                review.answers.append(result.rawText)
            }
            trial.comparable = review.answers.count == 3 && Set(trial.measurements.map(\.servedModel)).count == 1
            trials.append(trial)
            if trial.comparable { reviews.append(review) }
            try ResultsStore.writeJSON(trials, to: directory.appending(path: "key.json"))
            try ResultsStore.writeJSON(reviews, to: directory.appending(path: "blind.json"))
            if !trial.comparable {
                console.writeError("Incomplete or mismatched respondent for pair \(pair.number). Stopped. See key.json.")
                return 1
            }
        }
        console.write("Score answers 1–5 in blind.json before opening key.json.")
        return 0
    }
}
