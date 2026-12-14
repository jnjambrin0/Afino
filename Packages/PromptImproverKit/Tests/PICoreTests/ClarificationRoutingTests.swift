import PIPrompts
import PIProviders
import Testing
@testable import PICore

@MainActor
struct ClarificationRoutingTests {
    enum Change: CaseIterable {
        case provider, model, replaceKey, removeKey, disableQuestions
    }

    private let base = "Email [recipient]."

    private func answer(_ f: SessionFixture) async {
        f.provider.send(
            .started(servedModel: "claude-sonnet-5-5", requestID: "test"),
            .textDelta(#"{"prompt":"Email [recipient].","questions":["Who?"]}"#),
            .finished(.complete, usage: TokenUsage(inputTokens: 25, outputTokens: 20)),
            toRun: 0)
        f.provider.finish(run: 0)
        await f.settle()
    }

    private func change(_ change: Change, in f: SessionFixture) async {
        switch change {
        case .provider:
            await f.vault.save("sk-another-account", for: .openai)
            f.settings.provider = .openai
        case .model:
            f.settings.preset = .quality
        case .replaceKey:
            // Same masked suffix as the original key, different account.
            await f.vault.save("sk-ant-replacement-1234", for: .anthropic)
        case .removeKey:
            f.vault.remove(.anthropic)
        case .disableQuestions:
            f.settings.clarificationsEnabled = false
        }
    }

    @Test(arguments: Change.allCases, [true, false])
    func changedRecipientKeepsOnlyThePaidBase(_ change: Change, beforeQuestions: Bool) async throws {
        let f = try SessionFixture()
        let other = ScriptedProvider(id: .openai)
        let session = ImproveSession(
            settings: f.settings, vault: f.vault,
            library: try TargetPackLibrary.bundled(), composer: try PromptComposer.bundled(),
            providers: [.anthropic: f.provider, .openai: other], clipboard: f.clipboard, history: f.history)
        f.settings.clarificationsEnabled = true
        session.setDraft("email")
        session.submit()
        if beforeQuestions { await self.change(change, in: f) }
        await answer(f)
        if beforeQuestions {
            #expect(session.questions.isEmpty)
        } else {
            #expect(session.questions == ["Who?"])
            await self.change(change, in: f)
        }
        session.resolveQuestions(["Ada"])
        session.resolveQuestions(["Stale answer"])
        await f.settle()
        #expect(other.requests.isEmpty)
        #expect(f.provider.requests.count == 1)
        #expect(session.questions.isEmpty)
        #expect(session.state.phase == .result)
        #expect(session.state.shown?.text == base)
        #expect(session.state.shown?.provider == .anthropic)
        #expect(session.state.shown?.model == "claude-sonnet-5-5")
        #expect(session.state.shown?.clarified == false)
        #expect(session.currentCharges.count == 1)
        #expect(f.clipboard.writes == [base])
        let saved = try #require(await f.history.all().first)
        #expect(saved.latestText == base)
        #expect(saved.versions.first?.instruction == nil)
    }

    @Test(arguments: [true, false])
    func retryOfAnsweredRequestStaysWithTheOriginalAccount(_ stopped: Bool) async throws {
        let f = try SessionFixture(historyEnabled: false)
        f.settings.clarificationsEnabled = true
        f.session.setDraft("email")
        f.session.submit()
        await answer(f)
        f.session.resolveQuestions(["Ada"])
        try #require(f.provider.requests.count == 2)
        if stopped {
            f.provider.send(.textDelta("partial"), toRun: 1)
            await f.settle()
            f.session.stop()
        } else {
            f.provider.finish(run: 1, throwing: EngineFailure(.overloaded, provider: .anthropic))
            await f.settle()
        }
        await change(.replaceKey, in: f)
        f.clipboard.changeCount += 1
        f.session.retry()
        #expect(f.provider.requests.count == 2)
        #expect(f.session.state.phase == .result)
        #expect(f.session.state.shown?.text == base)
        #expect(f.session.state.shown?.clarified == false)
        #expect(f.session.currentCharges.count == 1)
        #expect(f.clipboard.writes.isEmpty)
    }

    @Test
    func sameAccountCanRetryAnUnusableAnswer() async throws {
        let f = try SessionFixture(historyEnabled: false)
        f.settings.clarificationsEnabled = true
        f.session.setDraft("email")
        f.session.submit()
        await answer(f)
        f.session.resolveQuestions(["Ada"])
        try #require(f.provider.requests.count == 2)
        let turns = f.provider.requests[1].turns
        f.provider.send(.finished(.complete, usage: nil), toRun: 1)
        await f.settle()
        #expect(f.session.state.phase == .failed(.emptyOutput))
        f.session.retry()
        try #require(f.provider.requests.count == 3)
        #expect(f.provider.requests[2].turns == turns)
        f.provider.send(.textDelta("Email Ada."), .finished(.complete, usage: nil), toRun: 2)
        await f.settle()
        #expect(f.session.state.shown?.clarified == true)
        #expect(f.clipboard.writes == ["Email Ada."])
    }
}
