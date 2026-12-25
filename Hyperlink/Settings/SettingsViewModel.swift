import SwiftUI

class SettingsViewModel: ObservableObject {
    
    private let appDelegate: AppDelegate
    let permissions = Permissions()
    
    /// Hyperlink has never run on this Mac before.
    let isFirstLaunch: Bool
    /// Keeps the current shortcut from being acted on while the user types a new one.
    var isRecordingShortcut = false
    
    @Published private(set) var launchOnLogin: Bool
    @Published private(set) var enabledBrowsers: Set<String>
    @Published private(set) var shortcut: Shortcut
    @Published private(set) var markdownShortcut: Shortcut
    @Published private(set) var markdownShortcutEnabled: Bool
    
    var activeMarkdownShortcut: Shortcut? { markdownShortcutEnabled ? markdownShortcut : nil }
    @Published var removeTrackingParameters: Bool {
        didSet { UserDefaults.standard.set(removeTrackingParameters, forKey: "RemoveTrackingParameters") }
    }
    @Published var checkUpdatesAutomatically: Bool = true
    @Published var debugLoggingEnabled: Bool = false
    
    @Published var copyMessage: CopyMessage { didSet { saveFeedback() } }
    @Published var playsSound: Bool { didSet { saveFeedback() } }
    @Published var selectedSoundName: String {
        didSet { UserDefaults.standard.set(selectedSoundName, forKey: "SelectedSoundName") }
    }
    
    let sparkleUpdater = SparkleUpdater()
    
    init(appDelegate: AppDelegate) {
        self.appDelegate = appDelegate
        
        let defaults = UserDefaults.standard
        
        isFirstLaunch = !defaults.bool(forKey: "HasLaunchedOnce")
        launchOnLogin = defaults.bool(forKey: "LaunchOnLogin")
        enabledBrowsers = Set(defaults.stringArray(forKey: "EnabledBrowsers") ?? Browser.all.map(\.name))
        
        shortcut = Self.savedShortcut("Shortcut") ?? .defaultCopyURL
        markdownShortcut = Self.savedShortcut("MarkdownShortcut") ?? .defaultCopyMarkdown
        markdownShortcutEnabled = defaults.object(forKey: "MarkdownShortcutEnabled") as? Bool ?? true
        removeTrackingParameters = defaults.object(forKey: "RemoveTrackingParameters") as? Bool ?? true
        
        // Load auto update check preference
        self.checkUpdatesAutomatically = defaults.object(forKey: "CheckUpdatesAutomatically") as? Bool ?? true
        
        // Saved as flags since the first versions: 1 notification, 2 sound, 4 silent, 8 on screen.
        let feedback = defaults.object(forKey: "URLCopyBehavior") as? Int ?? 8
        copyMessage = feedback & 8 != 0 ? .onScreen : feedback & 1 != 0 ? .notification : .none
        playsSound = feedback & 2 != 0
        selectedSoundName = defaults.string(forKey: "SelectedSoundName") ?? "copy-sound"
        
        self.debugLoggingEnabled = defaults.bool(forKey: "DebugLoggingEnabled")
        
        if debugLoggingEnabled {
            startDebugLogging()
        }
        
        sparkleUpdater.automaticallyChecksForUpdates = checkUpdatesAutomatically
        
        // Don't check on the very first launch
        defaults.set(true, forKey: "HasLaunchedOnce")
        if checkUpdatesAutomatically && !isFirstLaunch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.sparkleUpdater.checkForUpdatesInBackground()
            }
        }
    }
    
    private func saveFeedback() {
        let message = switch copyMessage {
        case .onScreen: 8
        case .notification: 1
        case .none: 0
        }
        UserDefaults.standard.set(message | (playsSound ? 2 : 0), forKey: "URLCopyBehavior")
    }
    
    func setLaunchOnLogin(_ enabled: Bool) {
        launchOnLogin = enabled
        UserDefaults.standard.set(enabled, forKey: "LaunchOnLogin")
        appDelegate.updateLoginItemSettings()
    }
    
    func setBrowser(_ browser: Browser, enabled: Bool) {
        if enabled {
            enabledBrowsers.insert(browser.name)
        } else {
            enabledBrowsers.remove(browser.name)
        }
        UserDefaults.standard.set(enabledBrowsers.sorted(), forKey: "EnabledBrowsers")
        appDelegate.updateHotKeys()
    }
    
    func setShortcut(_ shortcut: Shortcut) {
        self.shortcut = shortcut
        save(shortcut, as: "Shortcut")
        appDelegate.updateHotKeys()
    }
    
    func setMarkdownShortcut(_ shortcut: Shortcut) {
        markdownShortcut = shortcut
        save(shortcut, as: "MarkdownShortcut")
        appDelegate.updateHotKeys()
    }
    
    func setMarkdownShortcutEnabled(_ enabled: Bool) {
        markdownShortcutEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "MarkdownShortcutEnabled")
        appDelegate.updateHotKeys()
    }
    
    private static func savedShortcut(_ name: String) -> Shortcut? {
        let defaults = UserDefaults.standard
        guard let keyCode = defaults.object(forKey: name + "KeyCode") as? Int,
              let modifiers = defaults.object(forKey: name + "Modifiers") as? Int else { return nil }
        return Shortcut(keyCode: UInt16(truncatingIfNeeded: keyCode), modifiers: .init(rawValue: UInt(truncatingIfNeeded: modifiers)))
    }
    
    private func save(_ shortcut: Shortcut, as name: String) {
        UserDefaults.standard.set(Int(shortcut.keyCode), forKey: name + "KeyCode")
        UserDefaults.standard.set(Int(shortcut.modifiers.rawValue), forKey: name + "Modifiers")
    }
    
    func showWelcome() {
        appDelegate.showWelcome()
    }
    
    func checkForUpdates() {
        sparkleUpdater.checkForUpdates()
    }
    
    func setAutoUpdateCheck(enabled: Bool) {
        self.checkUpdatesAutomatically = enabled
        UserDefaults.standard.set(enabled, forKey: "CheckUpdatesAutomatically")
        sparkleUpdater.automaticallyChecksForUpdates = enabled
    }
    
    // Methods for debug functionality
    func setDebugLogging(enabled: Bool) {
        debugLoggingEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "DebugLoggingEnabled")
        
        if enabled {
            startDebugLogging()
        } else {
            stopDebugLogging()
        }
    }
    
    private func startDebugLogging() {
        // Redirect console output to a file
        let logFileURL = getLogFileURL()
        
        // Redirect stdout and stderr to the log file
        freopen(logFileURL.path, "a+", stdout)
        freopen(logFileURL.path, "a+", stderr)
        setvbuf(stdout, nil, _IOLBF, 0) // write each line right away
        
        print("Debug logging started at \(Date())")
    }

    private func stopDebugLogging() {
        // Close file handles and reset to default
        print("Debug logging stopped at \(Date())")
        freopen("/dev/null", "a", stdout)
        freopen("/dev/null", "a", stderr)
    }

    func saveDebugFile() {
        let logFileURL = getLogFileURL()
        
        // Create save panel
        let savePanel = NSSavePanel()
        savePanel.allowedContentTypes = [.plainText]
        savePanel.nameFieldStringValue = "hyperlink_debug_log.txt"
        
        savePanel.begin { result in
            if result == .OK, let url = savePanel.url {
                do {
                    // The save panel has already asked about replacing an existing file
                    if FileManager.default.fileExists(atPath: url.path) {
                        try FileManager.default.removeItem(at: url)
                    }
                    try FileManager.default.copyItem(at: logFileURL, to: url)
                    
                    // Show success alert
                    let alert = NSAlert()
                    alert.messageText = "Debug Log Saved"
                    alert.informativeText = "The debug log has been saved successfully."
                    alert.alertStyle = .informational
                    alert.runModal()
                } catch {
                    // Show error alert
                    let alert = NSAlert()
                    alert.messageText = "Error Saving Log"
                    alert.informativeText = "Could not save the debug log: \(error.localizedDescription)"
                    alert.alertStyle = .warning
                    alert.runModal()
                }
            }
        }
    }

    @MainActor var diagnosticInfo: String {
        let info = Bundle.main.infoDictionary
        return """
        Hyperlink \(info?["CFBundleShortVersionString"] ?? "?") (\(info?["CFBundleVersion"] ?? "?"))
        macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)
        \(AccessibilitySetting.current.name): \(Permissions.isLimitedToChosenApps ? "only chosen apps" : Permissions.canPressKeys ? "allowed" : "not allowed")
        Shortcut: \(shortcut.displayString)
        Markdown shortcut: \(activeMarkdownShortcut?.displayString ?? "off")
        Remove tracking parameters: \(removeTrackingParameters)
        Enabled browsers: \(enabledBrowsers.sorted().joined(separator: ", "))
        Message: \(copyMessage), sound: \(playsSound)
        """
    }

    private func getLogFileURL() -> URL {
        // Not in Documents: macOS would ask for access to it at every new install.
        let directory = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Logs/Hyperlink")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("hyperlink_debug.log")
    }
    
    // Resetting to defaults
    func resetToDefaults() {
        let defaults = UserDefaults.standard
        
        setLaunchOnLogin(false)
        
        enabledBrowsers = Set(Browser.all.map(\.name))
        defaults.set(enabledBrowsers.sorted(), forKey: "EnabledBrowsers")
        
        setShortcut(.defaultCopyURL)
        setMarkdownShortcut(.defaultCopyMarkdown)
        setMarkdownShortcutEnabled(true)
        removeTrackingParameters = true
        
        // Reset other settings
        setAutoUpdateCheck(enabled: true)
        
        copyMessage = .onScreen
        playsSound = false
        selectedSoundName = "copy-sound"
        
        print("All settings have been reset to defaults")
    }
}
