import Foundation
import Sparkle

/// The feed URL and the public key used to verify updates are in Info.plist.
class SparkleUpdater: NSObject, SPUStandardUserDriverDelegate {
    /// Called with the new version when an update was found in the background and Sparkle
    /// didn't bring its window to the front, and with nil once the user has dealt with it.
    var onPendingUpdate: ((String?) -> Void)?

    private var updater: SPUUpdater?
    private var waitingCheck: NSKeyValueObservation?

    override init() {
        super.init()
        let userDriver = UserDriver(hostBundle: .main, delegate: self)
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: userDriver, delegate: nil)
        do {
            try updater.start()
        } catch {
            print("Could not start the updater: \(error)")
        }
        self.updater = updater
    }

    var automaticallyChecksForUpdates: Bool {
        get { updater?.automaticallyChecksForUpdates ?? false }
        set { updater?.automaticallyChecksForUpdates = newValue }
    }

    /// Also brings an update that is already waiting to the front.
    func checkForUpdates() {
        guard let updater, waitingCheck == nil else { return }
        if updater.canCheckForUpdates {
            updater.checkForUpdates()
            return
        }
        // Sparkle ignores the request while it checks in the background, as it does after launch.
        waitingCheck = updater.observe(\.canCheckForUpdates, options: .new) { [weak self] _, change in
            guard change.newValue == true else { return }
            DispatchQueue.main.async {
                guard let self, self.waitingCheck != nil else { return }
                self.waitingCheck = nil
                self.checkForUpdates()
            }
        }
    }

    func checkForUpdatesInBackground() {
        updater?.checkForUpdatesInBackground()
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

/// Sparkle's own windows, with a different message for those ahead of the latest release.
private final class UserDriver: SPUStandardUserDriver {
    override func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        super.showUpdateNotFoundWithError(Self.congratulating(error as NSError), acknowledgement: acknowledgement)
    }

    private static func congratulating(_ error: NSError) -> NSError {
        guard let reason = error.userInfo[SPUNoUpdateFoundReasonKey] as? NSNumber,
              reason.int32Value == SPUNoUpdateFoundReason.onNewerThanLatestVersion.rawValue,
              let latest = error.userInfo[SPULatestAppcastItemFoundKey] as? SUAppcastItem else { return error }

        let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        var userInfo = error.userInfo
        userInfo[NSLocalizedDescriptionKey] = "You’re quite extraordinary!"
        userInfo[NSLocalizedRecoverySuggestionErrorKey] = """
            You’re running Hyperlink \(current), which hasn’t even been released yet. \
            Everyone else is still on \(latest.displayVersionString). Lucky you! ✨
            """
        return NSError(domain: error.domain, code: error.code, userInfo: userInfo)
    }
}
