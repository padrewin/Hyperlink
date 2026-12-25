import Foundation
import Sparkle

/// The feed URL and the public key used to verify updates are in Info.plist.
class SparkleUpdater: NSObject, SPUStandardUserDriverDelegate {
    /// Called with the new version when an update was found in the background and Sparkle
    /// didn't bring its window to the front, and with nil once the user has dealt with it.
    var onPendingUpdate: ((String?) -> Void)?

    private var updaterController: SPUStandardUpdaterController?

    override init() {
        super.init()
        updaterController = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
    }

    var automaticallyChecksForUpdates: Bool {
        get { updaterController?.updater.automaticallyChecksForUpdates ?? false }
        set { updaterController?.updater.automaticallyChecksForUpdates = newValue }
    }

    /// Also brings an update that is already waiting to the front.
    func checkForUpdates() {
        updaterController?.updater.checkForUpdates()
    }

    func checkForUpdatesInBackground() {
        updaterController?.updater.checkForUpdatesInBackground()
    }

    // MARK: - SPUStandardUserDriverDelegate

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate {
            onPendingUpdate?(update.displayVersionString)
        }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        onPendingUpdate?(nil)
    }

    func standardUserDriverWillFinishUpdateSession() {
        onPendingUpdate?(nil)
    }
}
