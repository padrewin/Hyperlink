import Cocoa
import UserNotifications

/// What macOS allows Hyperlink to do. macOS doesn't announce changes, so the windows
/// that show this refresh it while they are open.
@MainActor
final class Permissions: ObservableObject {
    enum Status {
        case allowed, denied, notAsked
        /// macOS can only tell while the browser is running.
        case unknown
    }

    @Published private(set) var accessibility = false
    @Published private(set) var notifications = Status.unknown
    /// By bundle identifier.
    @Published private(set) var automation: [String: Status] = [:]

    nonisolated init() {}

    func refresh(browsers: [String] = []) async {
        let trusted = Self.canPressKeys
        if accessibility != trusted { accessibility = trusted }

        let settings = await UNUserNotificationCenter.current().notificationSettings()
        let status: Status = switch settings.authorizationStatus {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .allowed
        }
        if notifications != status { notifications = status }

        for bundleID in browsers {
            let status = await Self.automationStatus(bundleID, ask: false)
            // Keep the last known answer after the browser quits.
            if status != .unknown || automation[bundleID] == nil, automation[bundleID] != status {
                automation[bundleID] = status
            }
        }
    }

    // MARK: - Pressing keys

    /// Whether Hyperlink may press keys in the browser.
    static var canPressKeys: Bool {
        guard AXIsProcessTrusted() else { return false }
        return AccessibilitySetting.current != .protectionOverride || canPostEvents
    }

    /// Added with "Choose Apps": macOS calls Hyperlink trusted and yet drops every key it presses.
    static var isLimitedToChosenApps: Bool { AXIsProcessTrusted() && !canPressKeys }

    private static var lastProbe: (date: Date, result: Bool)?

    /// The first check can keep saying no in a running app after the user has allowed it,
    /// so a no is confirmed by creating an event tap, which needs the same permission.
    private static var canPostEvents: Bool {
        if CGPreflightPostEventAccess() { return true }
        if let lastProbe, Date().timeIntervalSince(lastProbe.date) < 2 { return lastProbe.result }
        let tap = CGEvent.tapCreate(tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                                    eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue),
                                    callback: { _, _, event, _ in Unmanaged.passUnretained(event) }, userInfo: nil)
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        lastProbe = (Date(), tap != nil)
        return tap != nil
    }

    /// At launch, if the permission is missing.
    func requestAccessibilityAtLaunch(needed: Bool) async {
        // Right after the Mac starts, macOS can briefly say no to an app that is allowed.
        for _ in 0..<15 {
            if Self.canPressKeys { return }
            try? await Task.sleep(for: .seconds(1))
        }
        if AccessibilitySetting.current == .protectionOverride {
            // A lot to ask for, so only from those who need it, and once per version.
            let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
            guard needed, UserDefaults.standard.string(forKey: "LastPermissionRequest") != build else { return }
            UserDefaults.standard.set(build, forKey: "LastPermissionRequest")
        }
        await requestAccessibility()
    }

    /// After an update macOS can still list Hyperlink as allowed and yet refuse it, because the
    /// permission belongs to the previous version's signature. Removing that entry first is what
    /// makes macOS ask again; it only affects Hyperlink, and only when it isn't allowed anyway.
    func requestAccessibility() async {
        guard !Self.canPressKeys else { return }
        let isManual = AccessibilitySetting.current == .protectionOverride
        if isManual, !Self.explainProtectionOverride() { return }

        let wasReset = await Self.resetAccessibility()
        print("Asking for \(AccessibilitySetting.current.name) (old entry removed: \(wasReset))")
        // On macOS 27.3 this shows nothing, but it puts Hyperlink under "Recently Requested".
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        if !AXIsProcessTrustedWithOptions(options as CFDictionary), isManual || !wasReset {
            // Kept its old name through both renamings.
            Self.openSettings("Privacy_Accessibility")
        }
    }

    private static func explainProtectionOverride() -> Bool {
        let alert = NSAlert()
        alert.messageText = isLimitedToChosenApps
            ? "“Choose Apps” isn’t enough for Hyperlink"
            : "Allow Hyperlink to copy from Firefox and Zen"
        alert.informativeText = """
            In \(AccessibilitySetting.protectionOverride.name):

            1. Click +
            2. Choose Hyperlink under Recently Requested, or find it with Choose App…
            3. Click Override System Protections, not Choose Apps

            macOS will warn you about everything an app could do with this. Hyperlink uses it \
            to press the copy keys and read the page’s title, only when you use your shortcut.

            Other browsers usually work without it.
            """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }

    nonisolated private static func resetAccessibility() async -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let task = Process()
                task.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
                task.arguments = ["reset", "Accessibility", bundleID]
                task.standardOutput = FileHandle.nullDevice
                task.standardError = FileHandle.nullDevice
                do {
                    try task.run()
                    task.waitUntilExit()
                    continuation.resume(returning: task.terminationStatus == 0)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    func requestNotifications() async {
        if notifications == .denied {
            if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        } else {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        }
        await refresh()
    }

    func requestAutomation(_ bundleID: String) async {
        if automation[bundleID] == .denied {
            Self.openSettings("Privacy_Automation")
        } else {
            automation[bundleID] = await Self.automationStatus(bundleID, ask: true)
        }
    }

    private static func openSettings(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Off the main thread: it blocks until the user answers.
    nonisolated private static func automationStatus(_ bundleID: String, ask: Bool) async -> Status {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
                let result = AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, ask)
                switch Int(result) {
                case Int(noErr): continuation.resume(returning: .allowed)
                case errAEEventNotPermitted: continuation.resume(returning: .denied)
                case -1744: continuation.resume(returning: .notAsked) // errAEEventWouldRequireUserConsent
                default: continuation.resume(returning: .unknown)
                }
            }
        }
    }
}
