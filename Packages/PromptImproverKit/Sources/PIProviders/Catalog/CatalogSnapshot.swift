import CryptoKit
import Foundation

/// Deliberately excludes prompt text, URLs, credentials and preset selections.
public struct CatalogSnapshot: Codable, Sendable {
    public var schema: Int
    public var revision: Int
    public var reviewed: String
    public var sources: [String] = ProviderID.allCases.map { Tariff.source($0).absoluteString }
    public var entries: [CatalogEntry]
    public var tariffs: [String: Tariff]
    public var retired: [String: String]

    public static let bundled = CatalogSnapshot(
        schema: 1, revision: 2026121400, reviewed: Tariff.reviewed,
        entries: ModelCatalog.curated, tariffs: Tariff.bundled,
        retired: ["claude-sonnet-4-5": "2026-11-30", "claude-opus-4-5": "2027-01-22",
                  "gpt-5": "2026-12-11", "gpt-5-mini": "2026-12-11",
                  "gpt-5-nano": "2026-12-11", "gpt-5-pro": "2026-12-11"]
    )

    public enum Failure: Error { case incompatible, invalid, outdated }

    public static func isDay(_ text: String) -> Bool {
        guard text.count == 10, let date = try? Date("\(text)T00:00:00Z", strategy: .iso8601) else { return false }
        return date.ISO8601Format().hasPrefix(text)
    }

    public func validate() throws {
        guard schema == Self.bundled.schema else { throw Failure.incompatible }
        let ids = Set(entries.map(\.model))
        guard Set(sources) == Set(Self.bundled.sources), Self.isDay(reviewed), !entries.isEmpty, entries.count <= 512,
              ids.count == entries.count, Set(tariffs.keys).isSubset(of: ids),
              retired.values.allSatisfy(Self.isDay) else { throw Failure.invalid }
        for item in entries {
            let cap = item.capabilities
            guard item.model.wholeMatch(of: #/[a-zA-Z0-9._:-]{1,120}/#) != nil,
                  item.model.hasPrefix(item.provider == .openai ? "gpt-" : "claude-"),
                  !item.displayName.isEmpty, item.displayName.count <= 120,
                  (1...10_000_000).contains(cap.maxOutputTokens),
                  cap.defaultEffort.map(cap.supportedEfforts.contains) ?? true,
                  Set(cap.supportedEfforts).count == cap.supportedEfforts.count else { throw Failure.invalid }
            if let rate = tariffs[item.model] {
                guard rate.provider == item.provider, rate.standard.valid, rate.extended?.valid ?? true,
                      (rate.threshold == nil) == (rate.extended == nil),
                      (rate.threshold ?? 1) > 0 else { throw Failure.invalid }
            }
        }
        // Keep the installed version's presets available for explicit recovery.
        for settings in ModelCatalog.presets.values {
            for setting in settings.values where !ids.contains(setting.model) { throw Failure.invalid }
        }
    }
}

public struct SignedCatalog: Codable, Sendable {
    public var payload: Data
    public var signature: Data

    public init(payload: Data, signature: Data) {
        self.payload = payload
        self.signature = signature
    }

    public static func decode(_ data: Data, verificationKey: Data) throws -> CatalogSnapshot {
        guard data.count <= 512 * 1024 else { throw CatalogSnapshot.Failure.invalid }
        let envelope = try JSONDecoder().decode(Self.self, from: data)
        let key = try Curve25519.Signing.PublicKey(rawRepresentation: verificationKey)
        guard key.isValidSignature(envelope.signature, for: envelope.payload) else { throw CatalogSnapshot.Failure.invalid }
        let catalog = try JSONDecoder().decode(CatalogSnapshot.self, from: envelope.payload)
        try catalog.validate()
        return catalog
    }
}
