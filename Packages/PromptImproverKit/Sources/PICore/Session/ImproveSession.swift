import CryptoKit
import Foundation
import Observation
import os
import PIFoundation
import PIPrompts
import PIProviders

/// One prompt being improved: the draft, the runs, the versions.
///
/// The panel reads `state` and calls the methods below; it never changes state itself. A run keeps
/// going when the panel is hidden, and its result is copied when it completes.
@Observable
public final class ImproveSession {
    /// Everything the panel shows. Observed by the panel, the menu bar item and VoiceOver
    /// announcements; changed only through `RunReducer`.
    public private(set) var state: SessionState

    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let vault: CredentialVault
    /// The targets the session can write for.
    @ObservationIgnored public let library: TargetPackLibrary
    @ObservationIgnored private let composer: PromptComposer
    @ObservationIgnored private let providers: [ProviderID: any PromptEngineProvider]
    @ObservationIgnored private let clipboard: any ClipboardWriting
    @ObservationIgnored private let history: HistoryStore?
    @ObservationIgnored private let now: () -> Date

    /// Bumped by every start and stop. A run's task drops whatever arrives once its number is no
    /// longer current, so a stopped or replaced run never reaches the reducer.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    /// The conversation of the run in flight, and how it was started (for Try Again).
    @ObservationIgnored private var inFlight: (conversation: PromptConversation, kind: RunKind)?
    /// For each version, the conversation that produced it: what Regenerate sends again and what
    /// Refine extends.
    @ObservationIgnored private var producedBy: [PromptConversation] = []
    /// One history entry per session; refinements update it.
    @ObservationIgnored private var historyEntryID = UUID()
    /// Consent belongs to the whole draft. Questions, retries and later
    /// edits must never re-enable storage of an older private version.
    @ObservationIgnored private var historyWriteGeneration: Int?
    /// Past drafts for ↑ in an empty input, newest first, and where the user is in them.
    @ObservationIgnored private var recallDrafts: [String] = []
    @ObservationIgnored private var recallIndex: Int?

    @ObservationIgnored private var clipboardAtStart = 0
    @ObservationIgnored private var recallGeneration = 0
    @ObservationIgnored private var activeSelection: EngineSelection?
    @ObservationIgnored private var parentIndex: Int?

    @ObservationIgnored private var chargeID = UUID()
    @ObservationIgnored private var usageGeneration = 0
    @ObservationIgnored private var acceptedModel: String?
    @ObservationIgnored private var rates = Tariff.bundled
    @ObservationIgnored private var rateDate = Tariff.reviewed
    @ObservationIgnored private var attemptStarted = Date()
    @ObservationIgnored private var mixedModels = false
    public var currentCharges: [UsageCharge] {
        guard let id = state.shown?.chargeID else { return [] }
        return settings.usage.charges(for: id)
    }

    private func recordUsage(_ usage: TokenUsage?, incomplete: Bool = false) {
        defer { acceptedModel = nil; mixedModels = false }
        guard let selection = activeSelection, usageGeneration == settings.usage.generation else { return }
        let model = acceptedModel ?? selection.model
        settings.usage.record(id: chargeID, at: attemptStarted, provider: selection.provider,
                              model: model, usage: usage, tariff: mixedModels ? nil : rates[model],
                              rateDate: rateDate, incomplete: incomplete || mixedModels)
    }

    public private(set) var historyReset = 0

    public func discardHistoryCache() {
        history?.invalidatePendingWrites()
        recallGeneration &+= 1
        recallIndex = nil
        recallDrafts = []
        historyReset &+= 1
    }

    public private(set) var questions: [String] = []
    @ObservationIgnored private var pendingBase: String?
    // Keep an in-memory comparison value through retries, not a second copy of a removed API key.
    @ObservationIgnored private var clarificationKey: SHA256.Digest?

    private func canApplyAnswers() -> Bool {
        guard settings.clarificationsEnabled, let original = activeSelection,
              original.provider == settings.provider, original.model == settings.engineSelection.model,
              vault.state(for: original.provider).isUsable, let key = vault.key(for: original.provider)
        else { return false }
        return clarificationKey == SHA256.hash(data: Data(key.rawValue.utf8))
    }

    private func finishWithBase(_ base: String) {
        clarificationKey = nil
        dispatch(.event(runID: generation, .textDelta(base), at: now()))
        dispatch(.event(runID: generation, .finished(.complete, usage: nil), at: now()))
    }

    private struct Answer: Decodable {
        let prompt: String
        let questions: [String]
    }

    /// Skipping the entire group reuses the already paid-for base text.
    public func resolveQuestions(_ answers: [String]) {
        guard let base = pendingBase, let origin = state.origin, state.isRunning else { return }
        let supplied = zip(questions, answers).compactMap { question, answer -> String? in
            let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : question + "\n" + text
        }
        pendingBase = nil
        questions = []
        guard !supplied.isEmpty, let first = inFlight, canApplyAnswers() else {
            finishWithBase(base)
            return
        }
        let next = first.conversation.appendingRevision(previousOutput: base, instruction: supplied.joined(separator: "\n\n"))
        start(next, kind: .first, draft: origin)
    }

    public init(
        settings: SettingsModel,
        vault: CredentialVault,
        library: TargetPackLibrary,
        composer: PromptComposer,
        providers: [ProviderID: any PromptEngineProvider],
        clipboard: any ClipboardWriting,
        history: HistoryStore?,
        now: @escaping () -> Date = { Date() }
    ) {
        self.settings = settings
        self.vault = vault
        self.library = library
        self.composer = composer
        self.providers = providers
        self.clipboard = clipboard
        self.history = history
        self.now = now
        state = SessionState(targetID: library.pack(for: settings.initialTargetID).id)
        settings.targetsChanged = { [weak self] in self?.ensureVisibleTarget() }
        ensureVisibleTarget()
        settings.historyChanged = { [weak self] in
            guard let self else { return }
            self.discardHistoryCache()
            if self.settings.historyEnabled { Task { [weak self] in await self?.refreshRecallDrafts() } }
        }
    }

    // MARK: - What the panel reads

    public var visibleLibrary: TargetPackLibrary {
        (try? TargetPackLibrary(packs: library.packs.filter { settings.isVisible($0.id) })) ?? library
    }

    private func ensureVisibleTarget() {
        if state.phase == .composing && !settings.isVisible(state.targetID) {
            setTarget(visibleLibrary.defaultPack.id)
        }
    }

    /// The chosen target's pack.
    public var target: TargetPack { library.pack(for: state.targetID) }

    /// The draft checked against `DraftLimits`.
    public var draftValidation: DraftValidation { DraftLimits.validate(state.draft) }

    /// Whether Return in the composer would start a run.
    public var canSubmit: Bool { state.phase == .composing && draftValidation.isSubmittable }

    /// Whether the chosen provider has a key to send. When it does not, the panel shows the
    /// add-a-key card instead of the composer.
    public var hasUsableKey: Bool { vault.state(for: settings.provider).isUsable }

    // MARK: - Editing

    /// The compose input changed.
    public func setDraft(_ draft: String) {
        guard draft != state.draft else { return }
        recallIndex = nil
        dispatch(.setDraft(draft))
    }

    /// Picks a target (not while a run is in flight) and remembers it as the last one used.
    public func setTarget(_ id: String) {
        let pack = library.pack(for: id)
        guard pack.id != state.targetID, !state.isRunning else { return }
        settings.lastTargetID = pack.id
        dispatch(.setTarget(pack.id))
    }

    /// Tab and Shift-Tab in the composer: the next or previous target, wrapping round.
    public func cycleTarget(forward: Bool) {
        let packs = visibleLibrary.packs
        guard let index = packs.firstIndex(where: { $0.id == state.targetID }) else {
            setTarget(packs[0].id)
            return
        }
        guard packs.count > 1 else { return }
        let next = (index + (forward ? 1 : packs.count - 1)) % packs.count
        setTarget(packs[next].id)
    }

    /// ↑ and ↓ in an empty or recalled input: steps through earlier drafts. Returns whether the
    /// key was used.
    @discardableResult
    public func recallDraft(older: Bool) -> Bool {
        guard settings.historyEnabled, state.phase == .composing, !recallDrafts.isEmpty else { return false }
        if let index = recallIndex {
            guard recallDrafts.indices.contains(index), state.draft == recallDrafts[index] else { return false }
            let next = older ? index + 1 : index - 1
            if next < 0 {
                recallIndex = nil
                dispatch(.setDraft(""))
                return true
            }
            guard recallDrafts.indices.contains(next) else { return true }
            recallIndex = next
            dispatch(.setDraft(recallDrafts[next]))
            return true
        }
        guard older, state.draft.isEmpty else { return false }
        recallIndex = 0
        dispatch(.setDraft(recallDrafts[0]))
        return true
    }

    // MARK: - Runs

    /// Return in the composer.
    public func submit() {
        guard canSubmit else { return }
        let draft = state.draft
        historyEntryID = UUID()
        historyWriteGeneration = settings.historyEnabled ? history?.writeGeneration : nil
        producedBy = []
        start(composer.startConversation(draft: draft, target: target), kind: .first, draft: draft)
    }

    /// Return in the refine field.
    public func refine(_ instruction: String) {
        let trimmed = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard state.phase == .result, !trimmed.isEmpty, let shown = state.shown, let origin = state.origin,
              producedBy.indices.contains(state.shownVersion) else { return }
        let base = state.needsRewriteForTarget
            ? composer.startConversation(draft: shown.text, target: target)
            : producedBy[state.shownVersion]
        let conversation = base.appendingRevision(previousOutput: shown.text, instruction: trimmed)
        start(conversation, kind: .refine(instruction: trimmed), draft: origin)
    }

    /// ⌘R on a result: the same request again, as a new version.
    public func regenerate() {
        guard state.phase == .result, let origin = state.origin,
              producedBy.indices.contains(state.shownVersion) else { return }
        if state.needsRewriteForTarget { rewriteForTarget(); return }
        start(producedBy[state.shownVersion], kind: .regenerate, draft: origin)
    }

    /// Return on a result after the target was changed: the visible version, for the new target.
    public func rewriteForTarget() {
        guard state.needsRewriteForTarget, let shown = state.shown, let origin = state.origin else { return }
        start(composer.startConversation(draft: shown.text, target: target), kind: .rewriteForTarget, draft: origin)
    }

    /// Try Again after a failure or a stop: the request that did not finish, unchanged.
    public func retry() {
        switch state.phase {
        case .failed, .stopped:
            guard let inFlight, let origin = state.origin else { return }
            start(inFlight.conversation, kind: inFlight.kind, draft: origin)
        case .composing, .running, .result:
            return
        }
    }

    /// Stops the run in flight; what it had written stays on screen.
    public func stop() {
        guard state.isRunning else { return }
        if acceptedModel != nil { recordUsage(nil, incomplete: true) }
        if pendingBase != nil { clarificationKey = nil }
        pendingBase = nil
        questions = []
        generation &+= 1
        task?.cancel()
        task = nil
        dispatch(.stop(at: now()))
    }

    /// Back to the composer with the draft the versions were written from.
    public func editOriginal() { dispatch(.editOriginal) }

    /// Back to an empty composer.
    public func newPrompt() { dispatch(.newPrompt) }

    /// Shows the version at `index` and copies it.
    public func selectVersion(_ index: Int) { dispatch(.selectVersion(index)) }

    /// ⌘C with nothing selected: the whole text on screen.
    public func copyShown() { dispatch(.copyShown) }

    /// The panel was dismissed. A run in flight carries on; a finished session ends.
    public func panelDidClose() {
        dispatch(.panelClosed)
        if !questions.isEmpty { resolveQuestions([]) }
    }

    /// Opens a past improvement as a result, ready to refine.
    public func open(_ entry: HistoryEntry) {
        guard !state.isRunning, !entry.versions.isEmpty else { return }
        let entryPack = library.pack(for: entry.targetID)
        var conversations: [PromptConversation] = []
        var versions: [PromptVersion] = []
        for (index, version) in entry.versions.enumerated() {
            let pack = library.pack(for: version.targetID ?? entry.targetID)
            let parent = version.parentIndex.flatMap { versions.indices.contains($0) ? $0 : nil }
            var conversation = composer.startConversation(draft: entry.draft, target: pack)
            if let parent {
                let prior = versions[parent]
                conversation = prior.targetID == pack.id ? conversations[parent]
                    : composer.startConversation(draft: prior.text, target: pack)
                if version.regenerated != true, let instruction = version.instruction {
                    conversation.appendRevision(previousOutput: prior.text, instruction: instruction)
                }
            } else if index == 1, versions[0].targetID == pack.id, let instruction = version.instruction {
                // Only the second legacy version has an unambiguous predecessor.
                conversation = conversations[index - 1].appendingRevision(
                    previousOutput: versions[index - 1].text, instruction: instruction)
            } else if index > 0 || version.clarified == true {
                // Legacy branches and answered prompts have no reliable replay transcript.
                conversation = composer.startConversation(draft: version.text, target: pack)
            }
            conversations.append(conversation)
            let last = index == entry.versions.count - 1
            var restored = PromptVersion(text: version.text, instruction: version.instruction, targetID: pack.id,
                                         model: version.model ?? (last ? entry.model : ""))
            restored.provider = ProviderID(rawValue: version.provider ?? (last ? entry.provider : ""))
            restored.chargeID = version.chargeID
            restored.parentIndex = parent
            restored.regenerated = version.regenerated == true
            restored.clarified = version.clarified == true
            versions.append(restored)
        }
        let shownTargetID = versions.last?.targetID ?? entryPack.id
        historyEntryID = entry.id
        historyWriteGeneration = settings.historyEnabled ? history?.writeGeneration : nil
        producedBy = conversations
        inFlight = nil
        dispatch(.restore(draft: entry.draft, targetID: shownTargetID, versions: versions))
    }

    /// Loads the drafts ↑ steps through. Call at launch and it refreshes itself after each run.
    public func refreshRecallDrafts() async {
        recallGeneration &+= 1
        let generation = recallGeneration
        recallIndex = nil
        recallDrafts = []
        guard settings.historyEnabled, let history else {
            recallDrafts = []
            return
        }
        let drafts = await history.recentDrafts()
        guard settings.historyEnabled, generation == recallGeneration else { return }
        recallDrafts = drafts
    }

    // MARK: - Sending a run

    private func start(_ conversation: PromptConversation, kind: RunKind, draft: String) {
        generation &+= 1
        let runID = generation
        task?.cancel()
        // A first run with a revision is the second half of a clarification, including Try Again.
        let applyingAnswers = kind == .first && !conversation.revisions.isEmpty
        if !applyingAnswers {
            clarificationKey = nil
            clipboardAtStart = clipboard.changeCount
        }
        parentIndex = state.shown == nil ? nil : state.shownVersion
        inFlight = (conversation, kind)
        recallIndex = nil
        dispatch(.began(runID: runID, kind: kind, draft: draft, at: now(), draftID: conversation.draftID))

        if applyingAnswers, !canApplyAnswers(), let base = conversation.revisions.first?.previousOutput {
            // A retry after changing accounts must not replay the private question/answer pair.
            inFlight = (composer.startConversation(draft: draft, target: target), .first)
            finishWithBase(base)
            return
        }
        let selection = settings.engineSelection
        activeSelection = selection
        if !applyingAnswers { chargeID = UUID() }
        usageGeneration = settings.usage.generation
        attemptStarted = now()
        acceptedModel = nil
        mixedModels = false
        rates = settings.catalog?.tariffs ?? Tariff.bundled
        rateDate = settings.catalog?.rateDate ?? Tariff.reviewed
        if settings.catalog?.retired(selection, at: now()) == true {
            dispatch(.failed(runID: runID, EngineFailure(.modelNotFound(selection.model), provider: selection.provider), at: now()))
            return
        }
        guard let provider = providers[selection.provider], let key = vault.key(for: selection.provider) else {
            dispatch(.failed(
                runID: runID,
                EngineFailure(.missingKey(selection.provider), provider: selection.provider),
                at: now()))
            return
        }

        let prompt = composer.compose(conversation, target: target, preferences: settings.promptPreferences)
        let inputCharacters = prompt.turns.reduce(0) { $0 + $1.text.count }
        var request = EngineRequest(
            selection: selection,
            systemBlocks: prompt.systemBlocks,
            conversation: prompt.turns.map { turn in
                switch turn {
                case .user(let text): .user(text)
                case .assistant(let text): .assistant(text)
                }
            })
        Log.logger(.engine).info(
            "Run \(runID, privacy: .public) → \(selection.model, privacy: .public), \(inputCharacters, privacy: .public) input characters")

        let structured = settings.clarificationsEnabled && kind == .first && conversation.revisions.isEmpty
            && ModelCatalog.entry(for: selection.model, provider: selection.provider) != nil
        if structured { request.enableClarifications() }
        let stream = provider.stream(request, key: key)
        task = Task { [weak self] in
            do {
                var payload = ""
                for try await event in stream {
                    guard let self, self.generation == runID else { return }
                    switch event {
                    case .started(let model, _):
                        if let previous = self.acceptedModel, previous != model { self.mixedModels = true }
                        self.acceptedModel = model
                    case .retrying:
                        self.recordUsage(nil, incomplete: true)
                    case .finished(_, let usage):
                        self.recordUsage(usage)
                    case .textDelta, .thinking:
                        break
                    }
                    if case .finished(.complete, _) = event {
                        self.vault.confirmedUse(selection.provider, model: self.state.servedModel ?? selection.model, key: key)
                    }
                    if structured, case .textDelta(let part) = event {
                        payload += part
                        continue
                    }
                    if structured, case .finished(.complete, _) = event {
                        guard let answer = try? JSONDecoder().decode(Answer.self, from: Data(payload.utf8)),
                              !answer.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                            throw EngineFailure(.malformedResponse, provider: selection.provider)
                        }
                        let prompts = answer.questions.filter { !$0.isEmpty && $0.count <= 250 }.prefix(3)
                        if !prompts.isEmpty {
                            self.clarificationKey = SHA256.hash(data: Data(key.rawValue.utf8))
                            if self.canApplyAnswers() {
                                self.pendingBase = answer.prompt
                                self.questions = Array(prompts)
                                return
                            }
                            self.clarificationKey = nil
                        }
                        self.dispatch(.event(runID: runID, .textDelta(answer.prompt), at: self.now()))
                    }
                    self.dispatch(.event(runID: runID, event, at: self.now()))
                    if case .finished = event {
                        if self.state.phase == .result { self.clarificationKey = nil }
                        return
                    }
                }
                guard let self, self.generation == runID else { return }
                if self.acceptedModel != nil { self.recordUsage(nil, incomplete: true) }
                self.dispatch(.streamEnded(runID: runID, at: self.now()))
            } catch {
                guard let self, self.generation == runID else { return }
                if self.acceptedModel != nil { self.recordUsage(nil, incomplete: true) }
                self.dispatch(.failed(
                    runID: runID,
                    EngineFailure(normalizing: error, provider: selection.provider),
                    at: self.now()), requestKey: key)
            }
        }
    }

    private func dispatch(_ action: SessionAction, requestKey: APIKey? = nil) {
        let versionsBefore = state.versions.count
        let effects = RunReducer.reduce(&state, action)
        let completed = state.versions.count == versionsBefore + 1 && inFlight != nil
        if completed, let inFlight {
            state.versions[versionsBefore].chargeID = chargeID
            state.versions[versionsBefore].parentIndex = parentIndex
            state.versions[versionsBefore].provider = activeSelection?.provider
            if state.versions[versionsBefore].model.isEmpty {
                state.versions[versionsBefore].model = activeSelection?.model ?? ""
            }
            state.versions[versionsBefore].regenerated = inFlight.kind == .regenerate
            let clarified = inFlight.kind == .first && !inFlight.conversation.revisions.isEmpty
            state.versions[versionsBefore].clarified = clarified
            // As when opening a clarified entry, future runs (possibly with
            // another provider) get the visible prompt, never private answers.
            if clarified {
                let version = state.versions[versionsBefore]
                producedBy.append(composer.startConversation(draft: version.text, target: library.pack(for: version.targetID)))
            } else {
                producedBy.append(inFlight.conversation)
            }
            self.inFlight = nil
        }
        if state.phase == .composing { ensureVisibleTarget() }
        if case .newPrompt = action { producedBy = [] }
        if case .editOriginal = action { producedBy = [] }
        for effect in effects {
            if completed, case .copy = effect, clipboard.changeCount != clipboardAtStart {
                state.isCopied = false
                continue
            }
            if case .keyRejected(let provider) = effect {
                guard let requestKey, vault.key(for: provider)?.rawValue == requestKey.rawValue else { continue }
            }
            perform(effect)
        }
    }

    private func perform(_ effect: SessionEffect) {
        switch effect {
        case .copy(let text):
            clipboard.write(text)
        case .recordHistory:
            recordHistory()
        case .keyRejected(let provider):
            vault.markRejected(provider)
        }
    }

    private func recordHistory() {
        guard settings.historyEnabled, let history, let reset = historyWriteGeneration, reset == history.writeGeneration,
              let origin = state.origin, !state.versions.isEmpty else { return }
        let selection = activeSelection ?? settings.engineSelection
        let entry = HistoryEntry(
            id: historyEntryID,
            date: now(),
            draft: origin,
            targetID: state.versions[0].targetID,
            versions: state.versions.map { version in
                var saved = HistoryEntry.Version(
                    text: version.text,
                    instruction: version.instruction,
                    targetID: version.targetID == state.versions[0].targetID ? nil : version.targetID)
                saved.chargeID = version.chargeID
                saved.parentIndex = version.parentIndex
                saved.model = version.model
                saved.provider = version.provider?.rawValue
                saved.regenerated = version.regenerated
                saved.clarified = version.clarified
                return saved
            },
            provider: selection.provider.rawValue,
            model: state.shown?.model.isEmpty == false ? state.shown?.model ?? selection.model : selection.model)
        Task { [weak self] in
            guard self?.settings.historyEnabled == true else { return }
            do {
                try await history.record(entry, ifCurrentGeneration: reset)
            } catch {
                Log.logger(.store).error("Could not save the history")
            }
            await self?.refreshRecallDrafts()
        }
    }
}
