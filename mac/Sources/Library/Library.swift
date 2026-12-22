import Bridge
import Clock
import Foundation
import Observation

@MainActor
@Observable
public final class Library {
    public private(set) var settings: Bridge.Settings
    public private(set) var dictations: [Dictated] = []
    public private(set) var statuses: [ProviderKind: ProviderStatus] = [:]
    public private(set) var transcribingAgain: Set<UInt64> = []
    public private(set) var problem: String?
    public private(set) var deleted: Dictated?
    @ObservationIgnored private let deletion = Delay()
    @ObservationIgnored private let engine: Engine
    @ObservationIgnored private var checking: Set<ProviderKind> = []

    public init(engine: Engine) {
        self.engine = engine
        settings = engine.settings()
        refreshDictations()
    }

    public func change(_ edit: (inout Bridge.Settings) -> Void) {
        var changed = settings
        edit(&changed)
        guard changed != settings else { return }
        attempt { try engine.saveSettings(settings: changed) }
        settings = engine.settings()
    }

    public func refreshDictations() {
        attempt { dictations = try engine.history().filter { $0.take != deleted?.take } }
    }

    public func refreshProviders() async {
        await check(ProviderKind.all)
    }

    public func recheckUnavailableProviders() async {
        let unavailable = ProviderKind.all.filter { provider in
            if case .unavailable = statuses[provider] { true } else { false }
        }
        for provider in unavailable { statuses[provider] = nil }
        await check(unavailable)
    }

    private func check(_ providers: [ProviderKind]) async {
        let idle = providers.filter { checking.insert($0).inserted }
        await withTaskGroup(of: (ProviderKind, ProviderStatus).self) { [engine] group in
            for provider in idle {
                group.addTask { (provider, await Self.status(of: provider, from: engine)) }
            }
            for await (provider, status) in group {
                statuses[provider] = status
                checking.remove(provider)
            }
        }
    }

    public func delete(_ dictated: Dictated) {
        finishDeleting()
        deleted = dictated
        refreshDictations()
        deletion.run(after: .seconds(6)) { [weak self] in self?.finishDeleting() }
    }

    public func undoDelete() {
        deletion.cancel()
        deleted = nil
        refreshDictations()
    }

    public func finishDeleting() {
        guard let dictated = deleted else { return }
        deleted = nil
        attempt { try engine.deleteDictation(take: dictated.take) }
        refreshDictations()
    }

    public func recording(of dictated: Dictated) -> URL {
        URL(filePath: engine.recordingPath(take: dictated.take))
    }

    public func transcribeAgain(_ dictated: Dictated) async {
        transcribingAgain.insert(dictated.take)
        let failure = await Self.transcribe(dictated.take, with: engine)
        transcribingAgain.remove(dictated.take)
        refreshDictations()
        if let failure { problem = failure.message }
    }

    public func name(of model: String, from provider: ProviderKind) -> String {
        let known = statuses[provider]?.models.first { $0.id == model }
        return known?.name
            ?? model.split(separator: "-")
            .map { $0.count <= 3 ? $0.uppercased() : $0.capitalized }.joined(separator: " ")
    }

    @concurrent
    private static func status(of provider: ProviderKind, from engine: Engine) async
        -> ProviderStatus
    {
        engine.providerStatus(provider: provider)
    }

    @concurrent
    private static func transcribe(_ take: UInt64, with engine: Engine) async -> Failure? {
        engine.transcribeAgain(take: take)
    }

    private func attempt(_ work: () throws -> Void) {
        do {
            try work()
            problem = nil
        } catch {
            problem = "Undertone couldn’t save that: \(error.plainReason)"
        }
    }
}
