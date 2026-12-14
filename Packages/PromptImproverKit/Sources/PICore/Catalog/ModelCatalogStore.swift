import Foundation
import Observation
import PIFoundation
import PIProviders

/// Only signed public metadata is persisted. Account availability stays in memory.
@Observable
public final class ModelCatalogStore {
    private static let key = ConfigKey("signedCatalog.v1", default: Data())
    private static let lastCheck = ConfigKey("catalogCheckedAt", default: Date.distantPast)
    private let config: ConfigStore?
    private let verificationKey: Data?
    private var snapshot = CatalogSnapshot.bundled
    private var account: [ProviderID: [RemoteModel]] = [:]
    public private(set) var entries: [ProviderID: [CatalogEntry]] = [:]
    public private(set) var shutdowns: [ProviderID: [String: String]] = [:]
    public private(set) var checking = false
    public private(set) var checkSucceeded: Bool?
    public var tariffs: [String: Tariff] { snapshot.tariffs }
    public var rateDate: String { snapshot.reviewed }
    public var supportsUpdates: Bool { verificationKey?.count == 32 }

    public init(config: ConfigStore? = nil, verificationKey: Data? = nil) {
        self.config = config
        self.verificationKey = verificationKey
        if let config, let verificationKey,
           let saved = try? SignedCatalog.decode(config.value(for: Self.key), verificationKey: verificationKey),
           saved.revision > snapshot.revision, saved.reviewed >= snapshot.reviewed {
            snapshot = saved
        }
        rebuild()
    }

    public func entries(for provider: ProviderID) -> [CatalogEntry] {
        entries[provider] ?? ModelCatalog.curated(for: provider)
    }

    public func update(_ provider: ProviderID, remote: [RemoteModel]) {
        account[provider] = remote.isEmpty ? nil : remote
        rebuild()
    }

    private func rebuild() {
        for provider in ProviderID.allCases {
            let curated = snapshot.entries.filter { $0.provider == provider }
            var dates = snapshot.retired
            var choices = curated
            if let remote = account[provider] {
                choices = ModelCatalog.merge(curated: curated, remote: remote, provider: provider)
                for item in remote {
                    if let day = item.shutdownDate, CatalogSnapshot.isDay(day) { dates[item.id] = day }
                }
            }
            shutdowns[provider] = dates
            entries[provider] = choices
        }
    }

    public func retired(_ selection: EngineSelection, at now: Date) -> Bool {
        guard let date = shutdowns[selection.provider]?[selection.model] else { return false }
        return date <= String(now.ISO8601Format().prefix(10))
    }

    public func install(_ data: Data) throws {
        guard let verificationKey else { throw CatalogSnapshot.Failure.invalid }
        let candidate = try SignedCatalog.decode(data, verificationKey: verificationKey)
        guard candidate.revision > snapshot.revision, candidate.reviewed >= snapshot.reviewed else {
            if candidate.revision == snapshot.revision, config?.value(for: Self.key) == data { return }
            throw CatalogSnapshot.Failure.outdated
        }
        config?.set(data, for: Self.key)
        snapshot = candidate
        rebuild()
    }

    /// Manual checks bypass only the time interval. No app data is sent.
    public func refresh(manual: Bool = false) async {
        guard supportsUpdates, !checking, let config,
              manual || Date().timeIntervalSince(config.value(for: Self.lastCheck)) >= 86400 else { return }
        checking = true
        defer { checking = false }
        do {
            try install(await Self.download())
            checkSucceeded = true
        } catch { checkSucceeded = false }
        config.set(Date(), for: Self.lastCheck)
    }

    @concurrent private static func download() async throws -> Data {
        let session = ProviderSession.make()
        defer { session.finishTasksAndInvalidate() }
        let url = URL(string: "https://jnjambrin0.github.io/Afino/catalog/v1.json")!
        let (bytes, response) = try await session.bytes(for: URLRequest(url: url, timeoutInterval: 15))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw CatalogSnapshot.Failure.invalid }
        var data = Data()
        for try await byte in bytes {
            guard data.count < 512 * 1024 else { throw CatalogSnapshot.Failure.invalid }
            data.append(byte)
        }
        return data
    }
}
