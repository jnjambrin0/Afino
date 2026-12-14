import Foundation
import PIPrompts
import PIProviders
import Testing
@testable import PICore

@MainActor
struct ImproveSessionTests {
    @Test
    func aRunStreamsCopiesOnceAndIsRecorded() async throws {
        let fixture = try SessionFixture()
        let session = fixture.session
        session.setDraft("escribe un correo a mi casero")
        #expect(session.canSubmit)
        session.submit()
        #expect(session.state.phase == .running(.connecting))

        let request = try #require(fixture.provider.requests.first)
        #expect(request.model == "claude-sonnet-5-5")
        #expect(request.effort == .low)
        #expect(request.serverSideFallback)
        #expect(request.systemBlocks.count == 2)
        #expect(request.systemBlocks[1].contains("<target_guidance>"))
        #expect(request.turns.count == 1)
        #expect(request.maxOutputTokens == 16_000)

        fixture.provider.send(.started(servedModel: "claude-sonnet-5-5", requestID: "req_1"), .textDelta("Redacta "), .textDelta("un correo."), toRun: 0)
        await fixture.settle()
        #expect(session.state.displayedText == "Redacta un correo.")
        #expect(fixture.clipboard.writes.isEmpty)

        fixture.provider.send(.finished(.complete, usage: nil), toRun: 0)
        fixture.provider.finish(run: 0)
        await fixture.settle()
        #expect(session.state.phase == .result)
        #expect(fixture.clipboard.writes == ["Redacta un correo."])

        await fixture.settle()
        let recorded = await fixture.history.all()
        #expect(recorded.map(\.draft) == ["escribe un correo a mi casero"])
        #expect(recorded.first?.latestText == "Redacta un correo.")
        #expect(recorded.first?.targetID == "claude")
    }

    /// Stop followed at once by Improve: the stopped run's late events, completion and error must
    /// not reach the new run, and Stop must still work on the new one.
    @Test
    func stopThenImproveNeverLeaksTheOldRunIntoTheNewOne() async throws {
        let fixture = try SessionFixture()
        let session = fixture.session
        session.setDraft("first draft")
        session.submit()
        fixture.provider.send(.textDelta("Old run text"), toRun: 0)
        await fixture.settle()

        session.stop()
        #expect(session.state.phase == .stopped)
        session.editOriginal()
        session.setDraft("second draft")
        session.submit()
        #expect(session.state.phase == .running(.connecting))

        // Everything the first run still had to say arrives now.
        fixture.provider.send(.textDelta(" …more old text"), .finished(.complete, usage: nil), toRun: 0)
        fixture.provider.finish(run: 0, throwing: EngineFailure(.overloaded))
        await fixture.settle()
        #expect(session.state.phase == .running(.connecting))
        #expect(session.state.displayedText.isEmpty)
        #expect(fixture.clipboard.writes.isEmpty)

        fixture.provider.send(.textDelta("New run text"), toRun: 1)
        await fixture.settle()
        #expect(session.state.displayedText == "New run text")

        // Stop still stops the run that is actually in flight.
        session.stop()
        #expect(session.state.phase == .stopped)
        fixture.provider.send(.textDelta(" ghost"), .finished(.complete, usage: nil), toRun: 1)
        await fixture.settle()
        #expect(session.state.displayedText == "New run text")
        #expect(fixture.clipboard.writes.isEmpty)
        #expect(session.state.versions.isEmpty)
    }

    @Test
    func refineSendsThePreviousOutputAndRegenerateRepeatsTheRequest() async throws {
        let fixture = try SessionFixture()
        let session = fixture.session
        session.setDraft("explain kubernetes")
        session.submit()
        fixture.provider.send(.textDelta("Version one"), .finished(.complete, usage: nil), toRun: 0)
        await fixture.settle()

        session.refine("  shorter ")
        #expect(session.state.pendingInstruction == "shorter")
        let refineRequest = fixture.provider.requests[1]
        #expect(refineRequest.turns.count == 3)
        #expect(refineRequest.turns[0] == fixture.provider.requests[0].turns[0])
        #expect(refineRequest.turns[1] == .assistant("Version one"))
        if case .user(let text) = refineRequest.turns[2] {
            #expect(text.contains("<revision_request>\nshorter\n</revision_request>"))
        } else {
            Issue.record("The last turn must be the revision request")
        }
        fixture.provider.send(.textDelta("V2"), .finished(.complete, usage: nil), toRun: 1)
        await fixture.settle()
        #expect(session.state.versions.map(\.text) == ["Version one", "V2"])
        #expect(fixture.clipboard.writes == ["Version one", "V2"])

        session.regenerate()
        #expect(fixture.provider.requests[2].turns == refineRequest.turns)
        fixture.provider.send(.textDelta("V2 again"), .finished(.complete, usage: nil), toRun: 2)
        await fixture.settle()
        #expect(session.state.versions.count == 3)

        // Stepping back to the first version and refining extends that version's conversation.
        session.selectVersion(0)
        #expect(fixture.clipboard.writes.last == "Version one")
        session.refine("add an example")
        #expect(fixture.provider.requests[3].turns.count == 3)
        #expect(fixture.provider.requests[3].turns[1] == .assistant("Version one"))

        await fixture.settle()
        let entries = await fixture.history.all()
        #expect(entries.count == 1)
        #expect(entries.first?.versions.count == 3)
    }

    @Test
    func tryAgainResendsTheSameRequestAfterAFailure() async throws {
        let fixture = try SessionFixture()
        let session = fixture.session
        session.setDraft("draft")
        session.submit()
        fixture.provider.finish(run: 0, throwing: EngineFailure(.overloaded, provider: .anthropic, requestID: "req_7"))
        await fixture.settle()
        #expect(session.state.phase == .failed(.engine(.overloaded, provider: .anthropic, requestID: "req_7")))
        #expect(session.state.origin == "draft")

        session.retry()
        #expect(session.state.isRunning)
        #expect(fixture.provider.requests[1].turns == fixture.provider.requests[0].turns)
    }

    @Test
    func aMissingKeyFailsWithoutCallingTheProvider() async throws {
        let fixture = try SessionFixture(storedKey: nil)
        #expect(!fixture.session.hasUsableKey)
        fixture.session.setDraft("draft")
        fixture.session.submit()
        #expect(fixture.session.state.phase == .failed(.engine(.missingKey(.anthropic), provider: .anthropic, requestID: nil)))
        #expect(fixture.provider.requests.isEmpty)
    }

    @Test
    func oldRequestCannotRejectNewKey() async throws {
        let f = try SessionFixture()
        f.session.setDraft("draft")
        f.session.submit()
        #expect(await f.vault.save("sk-ant-example-5678", for: .anthropic) == .valid)
        f.provider.finish(run: 0, throwing: EngineFailure(.invalidKey(.anthropic), provider: .anthropic))
        await f.settle()
        #expect(f.session.hasUsableKey)
        #expect(f.vault.state(for: .anthropic) == .valid(masked: APIKey("sk-ant-example-5678").masked))
    }

    @Test
    func aRejectedKeyIsMarkedInTheVault() async throws {
        let fixture = try SessionFixture()
        fixture.session.setDraft("draft")
        fixture.session.submit()
        fixture.provider.finish(run: 0, throwing: EngineFailure(.invalidKey(.anthropic), provider: .anthropic))
        await fixture.settle()
        #expect(fixture.vault.state(for: .anthropic) == .invalid(masked: APIKey("sk-ant-test-key-1234").masked))
        #expect(!fixture.session.hasUsableKey)
    }

    @Test
    func questionsCanBeSkippedWithoutSendingOrCopyingInternalData() async throws {
        let f = try SessionFixture()
        #expect(!f.settings.clarificationsEnabled)
        f.settings.clarificationsEnabled = true
        f.session.setDraft("email")
        f.session.submit()
        let json = #"{"prompt":"Write to [name]","questions":["Who?","When?"]}"#
        f.provider.send(.textDelta(json), .finished(.complete, usage: nil), toRun: 0)
        await f.settle()
        #expect(f.session.state.displayedText.isEmpty)
        #expect(f.clipboard.writes.isEmpty)
        f.session.resolveQuestions([])
        #expect(f.clipboard.writes == ["Write to [name]"])
        #expect(f.provider.requests.count == 1)
    }

    @Test
    func partialAnswersGenerateOneRevision() async throws {
        let f = try SessionFixture()
        f.settings.clarificationsEnabled = true
        f.session.setDraft("email")
        f.session.submit()
        f.provider.send(.textDelta(#"{"prompt":"Write to [name]","questions":["Who?","When?"]}"#), .finished(.complete, usage: TokenUsage(inputTokens: 1000, outputTokens: 600)), toRun: 0)
        await f.settle()
        f.session.resolveQuestions(["Ada", ""])
        #expect(f.provider.requests.count == 2)
        f.provider.send(.textDelta("Write to Ada"), .finished(.complete, usage: TokenUsage(inputTokens: 1000, outputTokens: 100)), toRun: 1)
        await f.settle()
        #expect(f.clipboard.writes == ["Write to Ada"])
        #expect(f.session.state.versions.count == 1)
        #expect(f.session.currentCharges.count == 2)
        #expect(abs(f.session.currentCharges.compactMap(\.amount).reduce(0, +) - 0.011) < 1e-8)
        f.session.refine("Shorter")
        f.provider.send(.textDelta("Ada"), .finished(.complete, usage: TokenUsage(inputTokens: 1000, outputTokens: 200)), toRun: 2)
        await f.settle()
        #expect(f.session.currentCharges.first?.amount == 0.004)
        #expect(abs((f.settings.usage.days.first?.amount ?? 0) - 0.015) < 1e-8)
    }

    @Test func malformedQuestionsCannotLeakOrTriggerASecondRequest() async throws {
        let f = try SessionFixture()
        f.settings.clarificationsEnabled = true
        f.session.setDraft("email")
        f.session.submit()
        f.provider.send(.textDelta("{\"prompt\":"), .finished(.complete, usage: nil), toRun: 0)
        await f.settle()
        #expect(f.clipboard.writes.isEmpty)
        #expect(f.session.state.displayedText.isEmpty)
        #expect(f.session.questions.isEmpty)
        #expect(!f.session.state.isRunning)
        #expect(f.provider.requests.count == 1)
    }

    @Test
    func duplicateTerminalCannotDoubleCharge() async throws {
        let f = try SessionFixture()
        f.session.setDraft("draft")
        f.session.submit()
        let end = EngineEvent.finished(.complete, usage: TokenUsage(inputTokens: 1000, outputTokens: 100))
        f.provider.send(.textDelta("Done"), end, end, toRun: 0)
        await f.settle()
        #expect(f.session.currentCharges.count == 1)
    }

    @Test
    func reopenedClarificationCanRegenerateWithoutStoringQuestions() async throws {
        let f = try SessionFixture()
        f.settings.clarificationsEnabled = true
        f.session.setDraft("email")
        f.session.submit()
        f.provider.send(.textDelta(#"{"prompt":"Draft","questions":["Who?"]}"#), .finished(.complete, usage: nil), toRun: 0)
        await f.settle()
        f.session.resolveQuestions(["Ada"])
        f.provider.send(.textDelta("Write to Ada"), .finished(.complete, usage: nil), toRun: 1)
        await f.settle()
        let saved = try #require(await f.history.all().first)
        f.session.newPrompt()
        f.session.open(saved)
        f.session.regenerate()
        let turns = String(describing: f.provider.requests.last?.turns)
        #expect(turns.contains("Ada"))
        #expect(!turns.contains("Who?"))
    }

    @Test
    func lostSourceStaysOutOfClipboardAndHistoryUntilRetry() async throws {
        let f = try SessionFixture()
        let session = f.session
        let draft = "Explain\n```swift\nlet x = 1\n```"
        session.setDraft(draft)
        session.submit()
        f.provider.send(.textDelta("Explain this."), .finished(.complete, usage: nil), toRun: 0)
        await f.settle()
        #expect(session.state.phase == .failed(.changedSource))
        #expect(f.clipboard.writes.isEmpty)
        #expect(await f.history.all().isEmpty)

        session.retry()
        f.provider.send(.textDelta(draft), .finished(.complete, usage: nil), toRun: 1)
        await f.settle()
        #expect(session.state.phase == .result)
        #expect(f.clipboard.writes == [draft])
        #expect(await f.history.all().count == 1)

        session.refine("Remove the example")
        f.provider.send(.textDelta("Explain this concept."), .finished(.complete, usage: nil), toRun: 2)
        await f.settle()
        #expect(session.state.phase == .result)
        #expect(f.clipboard.writes.last == "Explain this concept.")
    }

    @Test
    func backgroundCompletionProtectsNewerCopy() async throws {
        let fixture = try SessionFixture()
        let session = fixture.session
        session.setDraft("draft")
        session.submit()
        session.panelDidClose()
        fixture.clipboard.changeCount += 1
        fixture.provider.send(.textDelta("Done"), .finished(.complete, usage: nil), toRun: 0)
        await fixture.settle()
        #expect(fixture.clipboard.writes.isEmpty)
        #expect(!session.state.isCopied)
        session.copyShown()
        #expect(fixture.clipboard.writes == ["Done"])
    }

    @Test
    func theRunCarriesOnWhenThePanelCloses() async throws {
        let fixture = try SessionFixture()
        let session = fixture.session
        session.setDraft("draft")
        session.submit()
        session.panelDidClose()
        #expect(session.state.isRunning)
        fixture.provider.send(.textDelta("Done"), .finished(.complete, usage: nil), toRun: 0)
        await fixture.settle()
        #expect(fixture.clipboard.writes == ["Done"])
        session.panelDidClose()
        #expect(session.state.phase == .composing)
        #expect(session.state.draft.isEmpty)
    }

    @Test
    func changingTargetCyclesPersistsAndOffersARewrite() async throws {
        let fixture = try SessionFixture()
        let session = fixture.session
        #expect(session.state.targetID == "claude")
        session.cycleTarget(forward: true)
        #expect(session.state.targetID == "gpt")
        #expect(fixture.settings.lastTargetID == "gpt")
        session.cycleTarget(forward: false)
        session.cycleTarget(forward: false)
        #expect(session.state.targetID == "generic")
        session.setTarget("claude")

        session.setDraft("draft")
        session.submit()
        #expect(fixture.provider.requests[0].systemBlocks[1].contains("Claude (Anthropic)"))
        fixture.provider.send(.textDelta("For Claude"), .finished(.complete, usage: nil), toRun: 0)
        await fixture.settle()

        session.setTarget("gemini")
        #expect(session.state.needsRewriteForTarget)
        session.rewriteForTarget()
        let rewrite = fixture.provider.requests[1]
        #expect(rewrite.systemBlocks[1].contains("Gemini (Google)"))
        #expect(rewrite.turns.count == 1)
        guard case .user(let input) = rewrite.turns.first else { Issue.record("Missing draft"); return }
        #expect(input.contains("For Claude"))
    }

    @Test
    func customInstructionsAndLanguageReachTheRequest() async throws {
        let fixture = try SessionFixture()
        fixture.settings.customInstructions = "Prefer XML tags."
        fixture.settings.outputLanguage = .english
        fixture.session.setDraft("borrador")
        fixture.session.submit()
        let blocks = fixture.provider.requests[0].systemBlocks
        #expect(blocks.count == 3)
        #expect(blocks[2].contains("Prefer XML tags."))
        #expect(blocks[2].contains("Write the prompt in English"))
    }

    @Test
    func usageSurvivesHistoryOffAndNeverChargesForNavigation() async throws {
        let f = try SessionFixture(historyEnabled: false)
        let session = f.session
        session.setDraft("email")
        session.submit()
        f.provider.send(.textDelta("Improved"), .finished(.complete, usage: TokenUsage(inputTokens: 1000, outputTokens: 600)), toRun: 0)
        await f.settle()
        session.copyShown()
        #expect(f.settings.usage.days.count == 1)
        #expect(f.settings.usage.days.first?.amount == 0.008)
        #expect(f.settings.usage.days.first?.calls == 1)
        #expect(session.currentCharges.first?.amount == 0.008)
        f.settings.usage.clear()
        #expect(session.currentCharges.isEmpty)
        #expect(session.state.displayedText == "Improved")
        f.settings.usage.enabled = false
        session.refine("Shorter")
        f.provider.send(.textDelta("Short"), .finished(.complete, usage: nil), toRun: 1)
        await f.settle()
        #expect(f.settings.usage.days.isEmpty)
    }

    @Test
    func historyOffRecordsNothing() async throws {
        let fixture = try SessionFixture(historyEnabled: false)
        fixture.session.setDraft("private draft")
        fixture.session.submit()
        fixture.provider.send(.textDelta("Result"), .finished(.complete, usage: nil), toRun: 0)
        await fixture.settle()
        await fixture.settle()
        #expect(!FileManager.default.fileExists(atPath: fixture.historyFile.path(percentEncoded: false)))
    }

    @Test
    func upArrowRecallsEarlierDrafts() async throws {
        let fixture = try SessionFixture()
        await fixture.history.load()
        let session = fixture.session
        for (index, draft) in ["older draft", "newer draft"].enumerated() {
            session.setDraft(draft)
            session.submit()
            fixture.provider.send(.textDelta("R"), .finished(.complete, usage: nil), toRun: index)
            await fixture.settle()
            session.newPrompt()
        }
        await session.refreshRecallDrafts()

        #expect(session.recallDraft(older: true))
        #expect(session.state.draft == "newer draft")
        #expect(session.recallDraft(older: true))
        #expect(session.state.draft == "older draft")
        #expect(session.recallDraft(older: false))
        #expect(session.state.draft == "newer draft")
        #expect(session.recallDraft(older: false))
        #expect(session.state.draft.isEmpty)

        fixture.settings.historyEnabled = false
        #expect(!session.recallDraft(older: true))
        // Once the user types, the arrows belong to the text again.
        session.setDraft("typing")
        #expect(!session.recallDraft(older: true))
    }

    @Test
    func reopeningUnlinkedLegacyVersionsDoesNotRestoreDiscardedInstructions() throws {
        let f = try SessionFixture()
        f.session.open(HistoryEntry(draft: "draft", targetID: "gpt",
                                    versions: [.init(text: "First"), .init(text: "Second", instruction: "EDIT EVERYTHING"),
                                               .init(text: "Review only", instruction: "review")],
                                    provider: "openai", model: "gpt-6.2-sol"))
        f.session.refine("More detail")
        let turns = f.provider.requests[0].turns
        #expect(turns.contains(.assistant("Review only")))
        #expect(!turns.contains(.assistant("Second")))
        #expect(!String(describing: turns).contains("EDIT EVERYTHING"))
    }

    @Test
    func openingAHistoryEntryShowsItReadyToRefine() async throws {
        let fixture = try SessionFixture()
        let entry = HistoryEntry(
            draft: "old draft", targetID: "gpt",
            versions: [.init(text: "First"), .init(text: "Second", instruction: "shorter")],
            provider: "openai", model: "gpt-6.2-sol")
        fixture.session.open(entry)
        #expect(fixture.session.state.phase == .result)
        #expect(fixture.session.state.displayedText == "Second")
        #expect(fixture.session.state.targetID == "gpt")
        #expect(fixture.clipboard.writes == ["Second"])

        fixture.session.refine("more formal")
        let turns = fixture.provider.requests[0].turns
        #expect(turns.count == 5)
        #expect(turns[1] == .assistant("First"))
        #expect(turns[3] == .assistant("Second"))
    }
}

extension ImproveSessionTests {
    /// A result rewritten for another target keeps its own target in the history, so reopening
    /// the entry and refining either version talks to the right pack.
    @Test
    func historyRemembersTheTargetOfEachVersion() async throws {
        let fixture = try SessionFixture()
        let session = fixture.session
        session.setDraft("draft")
        session.submit()
        fixture.provider.send(.textDelta("For Claude"), .finished(.complete, usage: nil), toRun: 0)
        await fixture.settle()
        session.setTarget("gemini")
        session.rewriteForTarget()
        fixture.provider.send(.textDelta("For Gemini"), .finished(.complete, usage: nil), toRun: 1)
        await fixture.settle()
        await fixture.settle()

        let entry = try #require(await fixture.history.all().first)
        #expect(entry.targetID == "claude")
        #expect(entry.versions.map(\.targetID) == [nil, "gemini"])

        session.newPrompt()
        session.open(entry)
        #expect(session.state.targetID == "gemini")
        session.selectVersion(0)
        #expect(session.state.targetID == "claude")
        session.refine("shorter")
        let request = try #require(fixture.provider.requests.last)
        #expect(request.systemBlocks[1].contains("Claude (Anthropic)"))
        #expect(request.turns[1] == .assistant("For Claude"))
    }
}
