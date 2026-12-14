import AppKit
@testable import PIApp
import PICore
import PIFoundation
import PIPrompts
import PIProviders
import Testing

@Suite(.enabled(if: ProcessInfo.processInfo.environment["PI_PANEL_DEMO_TEST"] == "1"))
@MainActor
struct PanelSetupProviderTests {
    private final class Clipboard: ClipboardWriting {
        func write(_ text: String) { Issue.record("Unexpected clipboard write") }
    }

    @Test func switchingFromTheKeyCardResolvesTheCustomModelForBothPaths() async throws {
        _ = NSApplication.shared
        let defaults = EphemeralDefaults()
        let config = ConfigStore(defaults: defaults.defaults)
        let settings = SettingsModel(store: config)
        settings.provider = .anthropic
        settings.preset = .custom(model: "claude-haiku-5-5", effort: .high)
        let vault = CredentialVault(store: InMemorySecretStore(), config: config, providers: [:])
        let session = ImproveSession(settings: settings, vault: vault, library: try TargetPackLibrary.bundled(),
                                     composer: try PromptComposer.bundled(), providers: [:],
                                     clipboard: Clipboard(), history: nil)
        let deps = PanelDependencies(session: session, settings: settings, vault: vault, history: nil,
                                     openSettings: { _ in }, readClipboard: { nil }, writeClipboard: { _ in })
        let panel = PanelController(dependencies: deps, activator: FakeActivator())
        panel.selectProvider(.openai)
        #expect(settings.provider == .openai)
        #expect(settings.preset == .custom(model: "gpt-6.2-sol", effort: .high))

        settings.preset = .custom(model: "gpt-6.2-sol", effort: .medium)
        panel.model.setupKeyText = SettingsSamples.anthropicKey
        panel.model.setupStatus = .wrongProvider(.anthropic)
        panel.useProvider(.anthropic)
        #expect(settings.provider == .anthropic)
        #expect(settings.preset == .custom(model: "claude-sonnet-5-5", effort: .medium))
        await panel.setupTask?.value
        #expect(vault.state(for: .anthropic).isUsable)

        settings.preset = .custom(model: "my-custom-id", effort: nil)
        panel.selectProvider(.openai)
        #expect(settings.preset == .custom(model: "my-custom-id", effort: nil))
    }
}
