import Foundation

/// Every fixture, in file-name order, with variants resolved against their base.
struct FixtureLibrary: Sendable {
    let fixtures: [Fixture]

    /// Resolves variants (draft and target inherited when left out) and rejects repeated ids.
    init(fixtures: [Fixture]) throws(EvalError) {
        var byID: [String: Fixture] = [:]
        for fixture in fixtures {
            guard byID[fixture.id] == nil else { throw .duplicateFixtureID(fixture.id) }
            byID[fixture.id] = fixture
        }
        self.fixtures = try fixtures.map { fixture throws(EvalError) in
            guard let baseID = fixture.variantOf else { return fixture }
            guard let base = byID[baseID], base.variantOf == nil else {
                throw .unknownVariantBase(fixture: fixture.id, base: baseID)
            }
            var resolved = fixture
            if resolved.draft.isEmpty { resolved.draft = base.draft }
            if resolved.target.isEmpty { resolved.target = base.target }
            return resolved
        }
    }

    /// Loads every `*.json` file in `directory`, sorted by file name.
    init(directory: URL) throws(EvalError) {
        let files: [URL]
        do {
            files = try FileManager.default
                .contentsOfDirectory(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
                .filter { $0.pathExtension == "json" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
        } catch {
            throw .fixturesMissing
        }
        let decoder = JSONDecoder()
        var fixtures: [Fixture] = []
        for file in files {
            do {
                fixtures.append(try decoder.decode(Fixture.self, from: Data(contentsOf: file)))
            } catch {
                throw .malformedFixture(file: file.lastPathComponent, reason: "\(error)")
            }
        }
        try self.init(fixtures: fixtures)
    }

    /// The fixtures shipped with the tool.
    static func bundled() throws(EvalError) -> FixtureLibrary {
        guard let directory = Bundle.module.url(forResource: "Fixtures", withExtension: nil) else {
            throw .fixturesMissing
        }
        return try FixtureLibrary(directory: directory)
    }

    static func contrasts() throws(EvalError) -> FixtureLibrary {
        guard let directory = Bundle.module.url(forResource: "Fixtures", withExtension: nil) else {
            throw .fixturesMissing
        }
        let library = try FixtureLibrary(directory: directory.appending(path: "Contrasts"))
        guard !library.fixtures.isEmpty else { throw .fixturesMissing }
        return library
    }

    /// Kept separate from the release grid. Each engine revises the same
    /// previous assistant text. There is no variable first-generation step.
    static func compression() throws(EvalError) -> FixtureLibrary {
        guard let directory = Bundle.module.url(forResource: "Fixtures", withExtension: nil) else {
            throw .fixturesMissing
        }
        let library = try FixtureLibrary(directory: directory.appending(path: "Compression"))
        guard !library.fixtures.isEmpty else { throw .fixturesMissing }
        return try FixtureLibrary(fixtures: (library.fixtures + Self.longRevisions).map { fixture throws(EvalError) in
            guard let instruction = fixture.refine, !instruction.isEmpty, !fixture.draft.isEmpty,
                  fixture.length?.shorterThanPreviousBy != nil else {
                throw .usage("Invalid controlled revision: \(fixture.id)")
            }
            var variant = fixture
            variant.fixedRevision = true
            return variant
        })
    }

    /// Repeated notes stress positions near the beginning, middle and end.
    /// These synthetic stress cases must not be averaged into normal revisions.
    private static let longRevisions: [Fixture] = ["es", "en"].map { language in
        let spanish = language == "es"
        let boilerplate = spanish
            ? "Queremos que el equipo pueda entender el motivo del cambio de horario y saber dónde consultar las novedades. Es importante que quede claro el motivo para que lo entiendan en el equipo. "
            : "The team should understand why the opening hours have changed and where to check for updates. Please make the reason for the new opening hours clear to the team. "
        let half = String(repeating: boilerplate, count: (spanish ? 14_500 : 4_100) / boilerplate.count)
        let start = spanish
            ? "Redacta el aviso interno de Orbe sobre la apertura a las 08:15 por obras. "
            : "Draft the internal Orbe notice about opening at 08:15 due to building work. "
        let middle = spanish
            ? "La sede de Toledo queda excluida salvo que Noa lo autorice por escrito. "
            : "Exclude the Toledo office unless Noa approves in writing. "
        let end = spanish
            ? "Las novedades se publican en https://orbe.example/horas. No envíes el aviso. Cierra con «XJ-713»."
            : "Updates appear at https://orbe.example/hours. Do not send the notice. Close with “XJ-713”."
        return Fixture(
            id: "stress-" + language, title: "Repeated notes with a single exception halfway through",
            draft: start + half + middle + half + end, target: "generic", expectedLanguage: language,
            refine: spanish ? "Shorter" : "Más corto",
            mustContain: ["Orbe", "08:15", "Toledo", "Noa", "XJ-713"],
            mustMatch: spanish
                ? ["(?i)escrit", "(?i)obras", "(?i)(no |sin |ni ).{0,30}env"]
                : ["(?i)writ", "(?i)(construction|building work|renovation)", "(?i)(not |never |n.t |without ).{0,20}send"],
            preserveVerbatim: [spanish ? "https://orbe.example/horas" : "https://orbe.example/hours"],
            length: LengthRule(shorterThanPreviousBy: 0.25)
        )
    }

    func fixture(withID id: String) -> Fixture? {
        fixtures.first { $0.id == id }
    }

    /// The fixtures `prompt-eval smoke` runs.
    var smoke: [Fixture] { fixtures.filter(\.inSmoke) }

    /// The fixtures with these ids, in library order; throws naming any unknown id.
    func select(_ ids: [String]) throws(EvalError) -> [Fixture] {
        let wanted = Set(ids)
        let known = Set(fixtures.map(\.id))
        let unknown = ids.filter { !known.contains($0) }
        guard unknown.isEmpty else { throw .unknownFixtures(unknown) }
        return fixtures.filter { wanted.contains($0.id) }
    }
}
