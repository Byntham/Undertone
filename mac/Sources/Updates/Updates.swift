import Desktop
import Foundation
import Observation
import Sparkle

@MainActor
@Observable
public final class Updates: NSObject {
    public private(set) var available: String?
    public private(set) var problem: String?
    public var installsAutomatically = false {
        didSet { controller?.updater.automaticallyDownloadsUpdates = installsAutomatically }
    }
    @ObservationIgnored public var isDictating: () -> Bool = { false }
    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var relaunch: (() -> Void)?

    public static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
    }

    public func start() {
        let controller = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: self, userDriverDelegate: self)
        do {
            try controller.updater.start()
        } catch {
            problem = "Updates aren’t working: \(error.localizedDescription)"
            Log.note("updates could not start: \(error.localizedDescription)")
            return
        }
        installsAutomatically = controller.updater.automaticallyDownloadsUpdates
        self.controller = controller
        Log.note("updates on")
    }

    public func check() {
        controller?.checkForUpdates(nil)
    }

    public func dictationEnded() {
        guard let relaunch, !isDictating() else { return }
        self.relaunch = nil
        relaunch()
    }
}

extension Updates: SPUUpdaterDelegate {
    public func updater(
        _ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
        untilInvokingBlock installHandler: @escaping () -> Void
    ) -> Bool {
        guard isDictating() else { return false }
        Log.note("update waits for the dictation to finish")
        relaunch = installHandler
        return true
    }
}

extension Updates: SPUStandardUserDriverDelegate {
    public nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    public nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        immediateFocus
    }

    public nonisolated func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        let version = update.displayVersionString
        MainActor.assumeIsolated { available = version }
    }

    public nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated { available = nil }
    }
}
