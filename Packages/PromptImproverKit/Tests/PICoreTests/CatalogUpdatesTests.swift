import CryptoKit
import Foundation
import PIFoundation
import PIProviders
import Testing
@testable import PICore

@MainActor
struct CatalogUpdatesTests {
    @Test func acceptsOnlyCompatibleSignedNewerSnapshotsAndRecoversOffline() throws {
        let config = ConfigStore(defaults: EphemeralDefaults().defaults)
        let key = Curve25519.Signing.PrivateKey()
        let store = ModelCatalogStore(config: config, verificationKey: key.publicKey.rawRepresentation)
        let settings = SettingsModel(store: config)
        settings.catalog = store
        let previous = settings.engineSelection
        func signed(_ revision: Int, schema: Int = 1) throws -> Data {
            var snapshot = CatalogSnapshot.bundled
            snapshot.revision = revision
            snapshot.schema = schema
            snapshot.retired["gpt-old"] = "2026-12-01"
            snapshot.tariffs["gpt-6.2-sol"] = Tariff(.openai, TokenRate(1, 5, 0.05, 1.25))
            let payload = try JSONEncoder().encode(snapshot)
            let signature = try key.signature(for: payload)
            return try JSONEncoder().encode(SignedCatalog(payload: payload, signature: signature))
        }
        let revision = CatalogSnapshot.bundled.revision + 2
        let good = try signed(revision)
        try store.install(good)
        #expect(store.tariffs["gpt-6.2-sol"]?.standard.input == 1)
        #expect(settings.engineSelection == previous)
        #expect(throws: (any Error).self) { try store.install(signed(revision - 1)) }
        #expect(throws: (any Error).self) { try store.install(signed(revision + 1, schema: 99)) }
        var invalid = try JSONDecoder().decode(SignedCatalog.self, from: good)
        invalid.signature[0] ^= 1
        #expect(throws: (any Error).self) { try store.install(JSONEncoder().encode(invalid)) }
        let restored = ModelCatalogStore(config: config, verificationKey: key.publicKey.rawRepresentation)
        #expect(restored.tariffs["gpt-6.2-sol"]?.standard.input == 1)
        let untrusted = ModelCatalogStore(config: config, verificationKey: Curve25519.Signing.PrivateKey().publicKey.rawRepresentation)
        #expect(untrusted.tariffs == Tariff.bundled)
    }
}
