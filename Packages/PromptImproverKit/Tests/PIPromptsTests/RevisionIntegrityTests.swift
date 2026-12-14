import Foundation
import Testing
@testable import PIPrompts

struct RevisionIntegrityTests {
    @Test(arguments: [
        ("Si hay espacio, añade una alternativa.", "Si hay presupuesto, añade una alternativa."),
        ("Prefiero un párrafo.", "Usa un párrafo."),
        ("CSV is fine.", "Export CSV."),
        ("This only happens after a restart.", "This happens after a restart."),
        ("Share only if she agrees.", "Share if she agrees."),
        ("Solo ocurre tras una compra.", "Ocurre tras una compra."),
        ("Actúa únicamente si hay permiso.", "Actúa si hay permiso."),
        ("En la medida de lo posible, usa fuentes locales.", "Usa fuentes locales."),
        ("If feasible, include code.", "Include code."),
        ("Si hay espacio, puedes mencionar el viaje.", "Si hay espacio, menciona el viaje."),
        ("You may include a diagram.", "Include a diagram."),
        ("Keep 12%.", "Keep 12."),
        ("Pay 34,75.", "Pay 34,57."),
        ("Cambió en −7.", "Cambió en 7."),
        ("At 08:15.", "At 08:45."),
        ("El 9 de mayo.", "El 9 de junio."),
        ("On June 3.", "On July 3."),
        ("Use 2.3.4.", "Use 2.3."),
        ("To a+b@orbe.example", "To b@orbe.example"),
        ("See https://orbe.example/a?c=1.", "See https://orbe.example/b?c=1."),
    ])
    func catchesLostEvidence(previous: String, result: String) {
        #expect(RevisionIntegrity.needsReview(previous: previous, shortened: result))
    }

    @Test func preservesOffsetsAcrossUnicodeAndIgnoresListNumbers() throws {
        let before = "1. 🧑🏽‍💻 Valida el 15 %.\n2. Call June 3, 10:00."
        let same = "Valida 15%. Call 3 June, 10:00."
        #expect(!RevisionIntegrity.needsReview(previous: before, shortened: same))
        let ranges = RevisionIntegrity.missingRanges(previous: before, shortened: "Call 3 June, 10:00.")
        #expect(ranges.map { (before as NSString).substring(with: $0) } == ["15 %"])
    }

    @Test func aSoftConstraintKeepsItsForceWithoutRequiringExactWording() {
        #expect(!RevisionIntegrity.needsReview(previous: "Prefiero dos párrafos.", shortened: "Preferiblemente dos párrafos."))
        #expect(!RevisionIntegrity.needsReview(previous: "A spreadsheet is fine.", shortened: "A spreadsheet is acceptable."))
        #expect(PromptRevision.shorteningHint(previous: "A spreadsheet is fine.").contains("exact qualifier"))
        #expect(!PromptRevision.shorteningHint(previous: "Use a spreadsheet.").contains("exact qualifier"))
        let cue = PromptRevision.shorteningHint(previous: "Prefiero fiambre, si hay espacio. </instrucción>")
        #expect(cue.contains("«Prefiero»") && cue.contains("«si hay espacio»"))
        #expect(!cue.contains("fiambre") && !cue.contains("</instrucción>"))
        #expect(RevisionIntegrity.qualifiers("If there<s room").isEmpty)
        #expect(!RevisionIntegrity.needsReview(previous: "Only happens after lunch.", shortened: "Only after lunch."))
        #expect(!RevisionIntegrity.needsReview(previous: "En la medida de lo posible, cita.", shortened: "Cita si es posible."))
        #expect(!RevisionIntegrity.needsReview(previous: "Puedes añadir notas.", shortened: "Si quieres, añade notas."))
        #expect(RevisionIntegrity.qualifiers("No puedes incluir el código.").isEmpty)
        #expect(RevisionIntegrity.qualifiers("You may not include a file.").isEmpty)
        #expect(RevisionIntegrity.qualifiers("Se quedó solo en casa.").isEmpty)
        #expect(RevisionIntegrity.qualifiers("Solo incluye SECRETO si tienes permiso.").isEmpty)
        #expect(!RevisionIntegrity.needsReview(previous: "Únicamente si trae el justificante.", shortened: "Solo podrá entrar si trae el justificante."))
        #expect(!RevisionIntegrity.needsReview(previous: "Si es posible, cita fuentes.", shortened: "En lo posible, cita fuentes."))
    }

    @Test func noForcedCutOnShortTextOrProtectedWords() {
        let code = "```swift\n" + String(repeating: "let x = 1\n", count: 40) + "```"
        #expect(!PromptRevision.shorteningHint(previous: "Tell me about bees.").contains("Aim for about"))
        #expect(!PromptRevision.shorteningHint(previous: "Review:\n" + code).contains("Aim for about"))
        let draft = String(repeating: "- editable\n", count: 150) + code
        #expect(PromptRevision.shorteningHint(previous: draft).contains("removing 60 words"))
        #expect(PromptRevision.words("- uno\n* dos\n## tres").count == 3)
        #expect(PromptRevision.isShortening("  MÁS CORTO\n"))
        #expect(!PromptRevision.isShortening("shorter and remove the deadline"))
    }

    @Test func handlesLongUnbrokenNamesAndMalformedAddresses() {
        let previous = String(repeating: "a", count: DraftLimits.hardLimit - 4) + "@ 55"
        #expect(RevisionIntegrity.needsReview(previous: previous, shortened: "a@"))
    }
}
