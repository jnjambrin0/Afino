#if DEBUG
import AppKit
@testable import PIApp
import PICore
import PIFoundation
import PIPrompts
import PIProviders
import Testing

/// A real AppKit controller driving the streaming demo, with no global hotkey,
/// pasteboard, Keychain, persistent user history or provider traffic.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["PI_PANEL_DEMO_TEST"] == "1"))
@MainActor
struct PanelDemoJourneyTests {
    private final class Clipboard: ClipboardWriting {
        var writes: [String] = []
        func write(_ text: String) { writes.append(text) }
    }

    @Test func highlightsAndSelectsExactRangesInTheBaseOnly() throws {
        _ = NSApplication.shared
        var state = SessionState(targetID: "gpt")
        state.origin = "📌 Prefiero salir a las 19:45."
        state.liveText = "Sal pronto."
        state.phase = .failed(.changedFacts)
        let model = try #require(PanelComparison(state))
        let parent = NSPanel(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        let sheet = PanelComparisonSheet(model, parent: parent)
        sheet.contentView?.layoutSubtreeIfNeeded()
        #expect(model.missingRanges.count == 2)
        let document = sheet.before.documentTextView
        let layout = try #require(document.layoutManager)
        for (index, word) in ["Prefiero", "19:45"].enumerated() {
            sheet.selectEvidence(at: index)
            let selected = document.selectedRange()
            #expect((document.string as NSString).substring(with: selected) == word)
            #expect(layout.temporaryAttribute(.underlineStyle, atCharacterIndex: selected.location, effectiveRange: nil) != nil)
        }
        sheet.selectEvidence(at: 99)
        #expect(sheet.after.displayedText == state.liveText)
        #expect(sheet.after.documentTextView.selectedRange().length == 0)
        #expect(PanelStrings.compareJump(1, 2).contains("2"))
    }

    @Test func retryRefineAdaptAndReopen() async throws {
        _ = NSApplication.shared
        let defaults = EphemeralDefaults()
        let config = ConfigStore(defaults: defaults.defaults)
        let settings = SettingsModel(store: config)
        let engine = DemoEngineProvider(id: .anthropic, failure: .offline, retriesFirst: true)
        let vault = CredentialVault(store: InMemorySecretStore(["anthropic": "sk-ant-demo-example-0000"]),
                                    config: config, providers: [.anthropic: engine])
        vault.loadStoredKeys()
        let clipboard = Clipboard()
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let history = HistoryStore(fileURL: folder.appending(path: "history.json"))
        _ = await history.load()
        let session = ImproveSession(settings: settings, vault: vault, library: try TargetPackLibrary.bundled(),
                                     composer: try PromptComposer.bundled(), providers: [.anthropic: engine],
                                     clipboard: clipboard, history: history)
        let deps = PanelDependencies(session: session, settings: settings, vault: vault, history: history,
                                     openSettings: { _ in }, readClipboard: { nil }, writeClipboard: { clipboard.write($0) })
        let panel = PanelController(dependencies: deps, activator: FakeActivator())
        func settle() async throws {
            for _ in 0..<300 where session.state.isRunning { try await Task.sleep(for: .milliseconds(50)) }
            try #require(!session.state.isRunning)
            panel.refreshFromSession()
        }
        #expect(!settings.clarificationsEnabled && panel.library.packs.count == 4)
        session.setDraft("Explain the rules of a garden game")
        panel.refreshFromSession()
        panel.perform(.primary)
        try await settle()
        #expect(panel.screen == .failed && clipboard.writes.isEmpty)
        panel.perform(.retry)
        try await settle()
        try #require(panel.screen == .result)
        panel.refine("Shorter")
        try await settle()
        try #require(panel.screen == .result)
        #expect(session.state.shown?.parentIndex == 0)
        settings.showTarget("codex", enabled: true)
        #expect(panel.library.packs.count == 5)
        session.setTarget("codex")
        panel.perform(.primary)
        try await settle()
        #expect(session.state.versions.count == 3)
        #expect(session.state.shown?.targetID == "codex")
        #expect(session.currentCharges.first?.amount != nil)
        let calls = settings.usage.days.map(\.calls)
        panel.perform(.previousVersion)
        panel.perform(.copy)
        #expect(clipboard.writes.last == session.state.displayedText)
        try await Task.sleep(for: .milliseconds(150))
        let entry = try #require(await history.all().first)
        panel.perform(.newPrompt)
        settings.showTarget("codex", enabled: false)
        panel.openHistoryEntry(entry)
        #expect(session.state.shown?.targetID == "codex")
        #expect(session.state.versions.count == 3)
        #expect(settings.usage.days.map(\.calls) == calls)
        panel.perform(.toggleHistory)
        try await Task.sleep(for: .milliseconds(150))
        #expect(!panel.model.history.entries.isEmpty)
        settings.historyEnabled = false
        try await Task.sleep(for: .milliseconds(150))
        #expect(panel.model.history.entries.isEmpty && panel.screen != .history)

        panel.perform(.newPrompt)
        settings.clarificationsEnabled = true
        panel.present()
        defer { panel.dismiss(.localInteraction) }
        session.setDraft("Explain the garden game")
        panel.refreshFromSession()
        panel.perform(.primary)
        for _ in 0..<150 where panel.panel.attachedSheet == nil && session.state.isRunning {
            try await Task.sleep(for: .milliseconds(100))
        }
        let sheet = try #require(panel.panel.attachedSheet)
        #expect(session.questions.count == 2)
        #expect(session.state.displayedText.isEmpty)
        panel.panel.endSheet(sheet, returnCode: .alertSecondButtonReturn)
        try await settle()
        #expect(session.state.versions.count == 1)
        #expect(session.currentCharges.count == 1)
        #expect(clipboard.writes.last == session.state.displayedText)
        panel.perform(.toggleActions)
        panel.executeMenuItem("cost")
        let detail = try #require(panel.panel.attachedSheet)
        panel.panel.endSheet(detail)
        #expect(session.currentCharges.count == 1)

        let writes = clipboard.writes
        let state = session.state
        panel.perform(.toggleActions)
        panel.executeMenuItem("compare")
        let comparison = try #require(panel.panel.attachedSheet as? PanelComparisonSheet)
        comparison.contentView?.layoutSubtreeIfNeeded()
        #expect(comparison.before.displayedText == state.origin)
        #expect(comparison.after.displayedText == state.displayedText)
        let left = comparison.before.convert(comparison.before.bounds, to: nil)
        let right = comparison.after.convert(comparison.after.bounds, to: nil)
        #expect(left.maxX <= right.minX && left.minY == right.minY)
        for column in [comparison.before, comparison.after] {
            #expect(column.bounds.width > 0 && column.bounds.height > 0)
            #expect(column.documentTextView.isSelectable && !column.documentTextView.isEditable)
            #expect(column.documentTextView.enclosingScrollView?.hasVerticalScroller == true)
            #expect(column.accessibilityLabel()?.isEmpty == false)
        }
        comparison.cancelOperation(nil)
        #expect(panel.panel.attachedSheet == nil)
        #expect(session.state == state)
        #expect(clipboard.writes == writes)
        #expect(session.currentCharges.count == 1)
    }
}
#endif
