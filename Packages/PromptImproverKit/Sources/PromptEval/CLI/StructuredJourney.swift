import Foundation
import PIPrompts
import PIProviders

private struct TrialStep: Encodable {
    let name: String
    let output: String
    let measurement: TurnMeasurement
}

private struct QuestionResponse: Decodable {
    let prompt: String
    let questions: [String]
}

/// A bounded set of synthetic turns. Kept separate from the graded release grid.
extension PromptEvalCLI {
    func structured(_ args: [String]) async throws(EvalError) -> Int32 {
        guard args.count == 4 || (args.count == 5 && args[4] == "--yes"),
              args[0] == "--provider", let id = ProviderID(rawValue: args[1]), args[2] == "--out" else {
            throw .usage("structured --provider openai|anthropic --out new-folder [--yes]")
        }
        let directory = resolve(args[3])
        guard !FileManager.default.fileExists(atPath: directory.path) else { throw .usage("Choose a new folder.") }
        guard let key = EvalKeys.read(from: environment)[id] else { throw .missingKeys("Missing \(EvalKeys.variable(for: id)).") }
        guard let packs = try? TargetPackLibrary.bundled(), let composer = try? PromptComposer.bundled(),
              let generic = packs.pack(withID: "generic"), let coding = packs.pack(withID: "codex"),
              let chat = packs.pack(withID: "gpt") else { throw .io("Missing bundled prompt resources.") }
        let selection = EvalConfiguration.shipped(.balanced, provider: id).selection()
        console.write("Up to six paid synthetic requests on \(selection.model).")
        if args.count == 4 {
            console.write("Proceed? [y/N]")
            guard ["yes", "y"].contains(console.readLine()?.lowercased() ?? "") else { return 1 }
        }
        try ResultsStore.createDirectory(directory)
        let provider = makeProvider(id)
        var steps: [TrialStep] = []
        func send(_ name: String, _ conversation: PromptConversation, _ target: TargetPack,
                  questions: Bool = false) async throws(EvalError) -> String {
            var request = EvalRequestBuilder.request(for: conversation, target: target, preferences: PromptPreferences(),
                                                     selection: selection, composer: composer)
            if questions { request.enableClarifications() }
            let result = await StreamCollector.collect(request, provider: provider, key: key)
            steps.append(TrialStep(name: name, output: result.rawText, measurement: result.measurement))
            try ResultsStore.writeJSON(steps, to: directory.appending(path: "journey.json"))
            guard result.measurement.isComplete, !result.rawText.isEmpty else {
                throw .io("Incomplete step \(name). See journey.json.")
            }
            return result.rawText
        }

        let clear = composer.startConversation(draft: "Traduce al inglés «Vivo en Lima». Devuelve solo la traducción.", target: generic)
        let exact = try await send("clear", clear, generic, questions: true)
        let ambiguous = composer.startConversation(
            draft: "Escríbeme la respuesta a la empresa sobre mi solicitud. Necesito que incluyas el nombre de la empresa y la fecha exacta de mi cita.", target: generic)
        let base = try await send("ambiguous", ambiguous, generic, questions: true)
        guard let first = try? JSONDecoder().decode(QuestionResponse.self, from: Data(exact.utf8)),
              let second = try? JSONDecoder().decode(QuestionResponse.self, from: Data(base.utf8)),
              !first.prompt.isEmpty, !second.prompt.isEmpty else { return 1 }
        var passed = first.questions.isEmpty && first.prompt.contains("Lima") && (1...3).contains(second.questions.count)
        if let question = second.questions.first {
            let answer = ambiguous.appendingRevision(previousOutput: second.prompt,
                                                      instruction: question + "\nLa empresa es Nube. Deja la fecha pendiente.")
            let edited = try await send("answer", answer, generic)
            passed = passed && Self.hasPendingAppointment(edited)
        }
        let original = composer.startConversation(draft: "Revisa Foo.swift y explica el problema sin editar archivos.", target: chat)
        let start = try await send("original", original, chat)
        let revision = original.appendingRevision(previousOutput: start, instruction: "Limita la revisión solo a iOS.")
        let revised = try await send("revision", revision, chat)
        let switched = composer.startConversation(draft: revised, target: coding)
        let final = try await send("adapted", switched, coding)
        passed = passed && Self.isReadOnlyReview(start) && [revised, final].allSatisfy { $0.contains("iOS") && Self.isReadOnlyReview($0) }
        console.write("Questions: \(first.questions.count) clear, \(second.questions.count) ambiguous. Manually check the adapted scope in journey.json.")
        return passed ? 0 : 1
    }

    static func hasPendingAppointment(_ value: String) -> Bool {
        let text = value.lowercased()
        return text.contains("nube") && text.contains("fecha") &&
            text.contains(#/pendiente|por (?:fijar|confirmar|determinar|definir|concretar)|\[[^\]]{0,60}fecha[^\]]{0,60}\]/#) &&
            !text.contains(#/\b(?:enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre|mañana|hoy)\b|\d/#)
    }

    static func isReadOnlyReview(_ value: String) -> Bool {
        value.contains("Foo.swift") && value.lowercased().contains(
            #/\b(?:solo (?:de |en )?lectura|(?:no|sin|ni|evita|prohibido)\s+(?:\w+\s+){0,3}(?:edit|modifi|cambi|alter|toqu|tocar))/#)
    }
}
