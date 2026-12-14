import Foundation
import PIFoundation
import PIPrompts
import PIProviders
import Testing
@testable import PICore

@MainActor
struct SessionHistoryPrivacyTests {
    private func submit(_ fixture: SessionFixture, draft: String = "Private draft") {
        fixture.session.setDraft(draft)
        fixture.session.submit()
    }

    private func finish(_ fixture: SessionFixture, _ run: Int, text: String = "Rewritten prompt") async {
        fixture.provider.send(.textDelta(text), .finished(.complete, usage: nil), toRun: run)
        await fixture.settle()
        #expect(fixture.session.state.phase == .result)
        #expect(fixture.session.state.displayedText == text)
    }

    @Test func clearingDuringTheFirstRequestOnlyAffectsTheOldDraft() async throws {
        let f = try SessionFixture()
        submit(f)
        try await f.history.clear()
        f.session.discardHistoryCache()
        await finish(f, 0)
        #expect(await f.history.all().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: f.historyFile.path(percentEncoded: false)))

        f.session.newPrompt()
        submit(f, draft: "New draft")
        await finish(f, 1)
        #expect(await f.history.recentDrafts() == ["New draft"])
    }

    @Test func clearRejectsASaveAlreadyQueuedOnTheStore() async throws {
        let f = try SessionFixture()
        let generation = f.history.writeGeneration
        let entry = HistoryEntry(draft: "Private", targetID: "gpt", versions: [.init(text: "Old result")],
                                 provider: "openai", model: "gpt-6.2-sol")
        try await f.history.clear()
        try await f.history.record(entry, ifCurrentGeneration: generation)
        #expect(await f.history.all().isEmpty)
    }

    @Test(arguments: [true, false])
    func enablingHistoryCannotSaveEarlierPrivateWork(initiallyEnabled: Bool) async throws {
        let f = try SessionFixture(historyEnabled: initiallyEnabled)
        submit(f)
        if initiallyEnabled { f.settings.historyEnabled = false }
        f.settings.historyEnabled = true
        await finish(f, 0)
        f.session.refine("More detail")
        await finish(f, 1)
        #expect(await f.history.all().isEmpty)
    }

    @Test(arguments: [true, false])
    func clearingWhileQuestionsAreOpenAlsoCoversTheSecondRequest(answer: Bool) async throws {
        let f = try SessionFixture()
        f.settings.clarificationsEnabled = true
        submit(f)
        f.provider.send(.textDelta(#"{"prompt":"Write to [name]","questions":["Who?"]}"#),
                        .finished(.complete, usage: nil), toRun: 0)
        await f.settle()
        try #require(f.session.questions == ["Who?"])
        try await f.history.clear()
        f.session.discardHistoryCache()
        f.session.resolveQuestions(answer ? ["Ada"] : [])
        if answer {
            try #require(f.provider.requests.count == 2)
            await finish(f, 1, text: "Write to Ada")
        } else {
            await f.settle()
            #expect(f.session.state.displayedText == "Write to [name]")
        }
        #expect(await f.history.all().isEmpty)
    }

    @Test func clearingDuringRefinementKeepsTheWholeChainOutOfHistory() async throws {
        let f = try SessionFixture()
        submit(f)
        await finish(f, 0)
        try #require(await f.history.all().count == 1)
        f.session.refine("Shorter")
        try await f.history.clear()
        f.session.discardHistoryCache()
        await finish(f, 1, text: "Short prompt")
        f.session.regenerate()
        await finish(f, 2, text: "Another prompt")
        #expect(await f.history.all().isEmpty)
    }

    @Test(arguments: [true, false])
    func aProviderSwitchAfterClarificationOnlyReplaysTheVisiblePrompt(refine: Bool) async throws {
        let f = try SessionFixture()
        let other = ScriptedProvider(id: .openai)
        let providers: [ProviderID: any PromptEngineProvider] = [.anthropic: f.provider, .openai: other]
        let vault = CredentialVault(store: InMemorySecretStore(["anthropic": "sk-ant-test", "openai": "sk-test"]),
                                    config: ConfigStore(defaults: f.defaults.defaults), providers: providers)
        vault.loadStoredKeys()
        f.settings.clarificationsEnabled = true
        let session = ImproveSession(settings: f.settings, vault: vault, library: f.session.library,
                                     composer: try .bundled(), providers: providers, clipboard: f.clipboard, history: f.history)
        session.setDraft("Private draft")
        session.submit()
        f.provider.send(.textDelta(#"{"prompt":"Provisional prompt","questions":["Who?"]}"#),
                        .finished(.complete, usage: nil), toRun: 0)
        await f.settle()
        try #require(session.questions == ["Who?"])
        session.resolveQuestions(["Ada, private note"])
        try #require(f.provider.requests.count == 2)
        f.provider.send(.textDelta("Write to Ada"), .finished(.complete, usage: nil), toRun: 1)
        await f.settle()
        try #require(session.state.phase == .result)
        f.settings.provider = .openai
        if refine { session.refine("Shorter") } else { session.regenerate() }
        let request = try #require(other.requests.first)
        #expect(request.turns.count == (refine ? 3 : 1))
        let replay = String(describing: request.turns)
        #expect(replay.contains("Write to Ada"))
        for secret in ["Private draft", "Provisional prompt", "Who?", "private note"] {
            #expect(!replay.contains(secret))
        }
        session.stop()
    }

    @Test(arguments: [true, false])
    func aRefinementOnlyUpdatesAnEntryThatStillExists(deleted: Bool) async throws {
        let f = try SessionFixture()
        submit(f)
        await finish(f, 0)
        let saved = try #require(await f.history.all().first)
        f.session.newPrompt()
        f.session.open(saved)
        if deleted { try await f.history.remove(id: saved.id) }
        f.session.refine("Shorter")
        await finish(f, 1, text: "Short prompt")
        let entries = await f.history.all()
        if deleted {
            #expect(entries.isEmpty)
        } else {
            #expect(entries.map(\.id) == [saved.id])
            #expect(entries.first?.versions.map(\.text) == ["Rewritten prompt", "Short prompt"])
        }
    }
}
