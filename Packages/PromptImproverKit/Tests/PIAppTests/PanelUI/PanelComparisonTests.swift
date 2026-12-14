@testable import PIApp
import PICore
import Testing

struct PanelComparisonTests {
    private func version(_ text: String, parent: Int? = nil) -> PromptVersion {
        var result = PromptVersion(text: text, instruction: nil, targetID: "gpt", model: "test")
        result.parentIndex = parent
        return result
    }

    @Test func comparesTheSelectedVersionWithItsParentOnAnEarlierBranch() throws {
        var state = SessionState(targetID: "gpt")
        state.phase = .result
        state.origin = "Draft"
        state.versions = [
            version("- One two three four"), version("Unrelated", parent: 0),
            version("One two three", parent: 0), version("Later", parent: 1),
        ]
        state.shownVersion = 2
        let comparison = try #require(PanelComparison(state))
        #expect(comparison.before == state.versions[0].text)
        #expect(comparison.after == state.versions[2].text)
        #expect(comparison.beforeTitle == PanelStrings.compareVersion(1))
        #expect(comparison.afterTitle == PanelStrings.compareVersion(3))
        #expect(comparison.beforeCount == 4 && comparison.afterCount == 3)
        #expect(comparison.difference == -1)
        #expect(comparison.relativeChange == -0.25)
        #expect(comparison.summary.contains("25"))
    }

    @Test(arguments: [nil, -1, 1, 2, 99] as [Int?])
    func missingOrInvalidParentUsesTheDraft(parent: Int?) throws {
        var state = SessionState(targetID: "gpt")
        state.phase = .result
        state.origin = "Uno dos"
        state.versions = [version("Other"), version("Uno dos tres", parent: parent), version("Future")]
        state.shownVersion = 1
        let comparison = try #require(PanelComparison(state))
        #expect(comparison.before == state.origin)
        #expect(comparison.beforeTitle == PanelStrings.compareOriginal)
        #expect(comparison.difference == 1)
        #expect(comparison.relativeChange == 0.5)
        state.origin = "•••"
        let zero = try #require(PanelComparison(state))
        #expect(zero.relativeChange == nil)
        #expect(zero.summary == PanelStrings.compareWords(3, signed: true))
    }

    @Test(arguments: [SessionProblem.changedSource, .changedFacts])
    func rejectedTextCanBeComparedWithoutBecomingAVersion(problem: SessionProblem) throws {
        var state = SessionState(targetID: "gpt")
        state.phase = .failed(problem)
        state.origin = "Draft"
        #expect(PanelComparison(state) == nil)
        state.liveText = "Needs review"
        #expect(PanelComparison(state)?.before == state.origin)
        state.versions = [version("Base"), version("Another branch", parent: 0)]
        let comparison = try #require(PanelComparison(state))
        #expect(comparison.before == "Base")
        #expect(comparison.after == state.liveText)
        #expect(comparison.afterTitle == PanelStrings.compareReview)
        var context = PanelActionsMenuContext(screen: .failed)
        context.hasReviewableFailure = PanelComparison.hasReviewableFailure(state)
        #expect(PanelMenus.actions(context).contains { $0.action == .compare })
        state.phase = .failed(.truncated)
        #expect(PanelComparison(state) == nil)
    }
}
