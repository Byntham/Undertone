import Foundation
import Observation
import Sparkle

@MainActor
@Observable
public final class Updates: NSObject, SPUStandardUserDriverDelegate {
    public private(set) var available: String?
    public var installsAutomatically = false {
        didSet { controller?.updater.automaticallyDownloadsUpdates = installsAutomatically }
    }
    @ObservationIgnored private var controller: SPUStandardUpdaterController?

    public static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
    }

    public func start() {
        let controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
        installsAutomatically = controller.updater.automaticallyDownloadsUpdates
        self.controller = controller
    }

    public func check() {
        controller?.checkForUpdates(nil)
    }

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
