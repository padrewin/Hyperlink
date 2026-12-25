import Cocoa
import SwiftUI
import Carbon
import ServiceManagement
import UserNotifications
import ApplicationServices

class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    
    var statusBarItem: NSStatusItem!
    private var updateMenuItem: NSMenuItem!
    private let kUpdateNotificationID = "UPDATE_AVAILABLE"
    var settingsWindow: NSWindow?
    var viewModel: SettingsViewModel!
    var isSimulatingKeyPress = false
    private let keystrokeCopier = KeystrokeURLCopier()
    
    // Local shortcut manager
    var localShortcutMonitor: Any? = nil
    private lazy var hotKey = GlobalHotKey { [weak self] in self?.getCurrentURL() }
    var shortcutKeyCode: UInt16 = 0
    var shortcutModifiers: UInt32 = 0
    
    // Browser identifiers
    let browsers = [
        "Safari": "com.apple.Safari",
        "Chrome": "com.google.Chrome",
        "Arc": "company.thebrowser.Browser",
        "Edge": "com.microsoft.edgemac",
        "Brave": "com.brave.Browser",
        "Firefox": "org.mozilla.firefox",
        "Opera": "com.operasoftware.Opera",
        "Vivaldi": "com.vivaldi.Vivaldi",
        "Zen": "app.zen-browser.zen",
        "SigmaOS": "com.sigmaos.sigmaos.macos",
        "Dia": "company.thebrowser.dia"
    ]
    
    // User defaults keys
    let kEnabledBrowsersKey = "EnabledBrowsers"
    let kLaunchOnLoginKey = "LaunchOnLogin"
    let kShortcutKeyCodeKey = "ShortcutKeyCode"
    let kShortcutModifiersKey = "ShortcutModifiers"
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ascunde aplicația din Dock
        NSApp.setActivationPolicy(.accessory)
        UNUserNotificationCenter.current().delegate = self
        
        print("URLGrabber started")
        
        setupDefaultsIfNeeded()
        viewModel = SettingsViewModel(appDelegate: self)
        setupMenuBar()
        viewModel.sparkleUpdater.onPendingUpdate = { [weak self] in self?.showPendingUpdate(version: $0) }
        checkAccessibilityPermissions()
        registerShortcut()
        
        let category = UNNotificationCategory(
            identifier: "HYPERLINK_HINT",
            actions: [],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        UNUserNotificationCenter.current().setNotificationCategories([category])
        
        if #available(macOS 10.14, *) {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
                if granted {
                    print("Notification permission granted")
                } else {
                    print("Notification permission denied: \(error?.localizedDescription ?? "Unknown error")")
                }
            }
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.updateLoginItemSettings()
        }
        
        NSWorkspace.shared.notificationCenter.addObserver(self,
                                                          selector: #selector(updateHotKey),
                                                          name: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil)
        
        // Ascultă notificările pentru schimbarea iconiței menubar
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(updateMenuBarIcon),
                                               name: NSNotification.Name("MenubarIconChanged"),
                                               object: nil)
    }
    
    func setupDefaultsIfNeeded() {
        let defaults = UserDefaults.standard
        
        if defaults.object(forKey: kEnabledBrowsersKey) == nil {
            defaults.set(Array(browsers.keys), forKey: kEnabledBrowsersKey)
        }
        
        if defaults.object(forKey: kLaunchOnLoginKey) == nil {
            defaults.set(false, forKey: kLaunchOnLoginKey)
        }
        
        if defaults.object(forKey: kShortcutKeyCodeKey) == nil {
            defaults.set(UInt16(kVK_ANSI_C), forKey: kShortcutKeyCodeKey)
        }
        
        if defaults.object(forKey: kShortcutModifiersKey) == nil {
            let defaultModifiers = NSEvent.ModifierFlags.command.rawValue | NSEvent.ModifierFlags.shift.rawValue
            defaults.set(UInt32(defaultModifiers), forKey: kShortcutModifiersKey)
        }
    }
    
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
    
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        if response.notification.request.identifier == kUpdateNotificationID,
           response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            DispatchQueue.main.async { self.checkForUpdates() }
        }
        completionHandler()
    }
    
    @objc func checkForUpdates() {
        viewModel.checkForUpdates()
    }
    
    /// Sparkle's window can open unnoticed behind others, since Hyperlink is never the frontmost app.
    private func showPendingUpdate(version: String?) {
        let center = UNUserNotificationCenter.current()
        guard let version else {
            updateMenuItem.title = "Check for Updates…"
            center.removeDeliveredNotifications(withIdentifiers: [kUpdateNotificationID])
            return
        }
        print("Update available: \(version)")
        updateMenuItem.title = "Update to \(version)…"
        
        let content = UNMutableNotificationContent()
        content.title = "Hyperlink \(version) is available"
        content.body = "Click to see what's new and install it."
        center.add(UNNotificationRequest(identifier: kUpdateNotificationID, content: content, trigger: nil))
    }
    
    func setupMenuBar() {
        statusBarItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        
        if let button = statusBarItem.button {
            let iconName = UserDefaults.standard.string(forKey: "SelectedMenubarIcon") ?? "EXTL"
            if let icon = NSImage(named: iconName) {
                icon.isTemplate = true
                button.image = icon
            } else {
                // Fallback la simbolul "link" (atenție la litere mici)
                button.image = NSImage(systemSymbolName: "link", accessibilityDescription: "URL Grabber")
            }
        }
        
        let menu = NSMenu()
        updateMenuItem = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        menu.addItem(updateMenuItem)
        menu.addItem(NSMenuItem(title: "Preferences", action: #selector(openSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusBarItem.menu = menu
    }
    
    @objc func updateMenuBarIcon() {
        if let button = statusBarItem.button {
            let iconName = UserDefaults.standard.string(forKey: "SelectedMenubarIcon") ?? "EXTL"
            if let icon = NSImage(named: iconName) {
                icon.isTemplate = true
                button.image = icon
            }
        }
    }
    
    @objc func openSettings() {
        if settingsWindow == nil {
            let contentView = MainAppView(viewModel: viewModel)
            let hostingController = NSHostingController(rootView: contentView)
            
            settingsWindow = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 800, height: 500),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )

            // These settings are good
            settingsWindow?.titleVisibility = .hidden
            settingsWindow?.titlebarAppearsTransparent = true
            settingsWindow?.styleMask.insert(.fullSizeContentView)
            settingsWindow?.isMovableByWindowBackground = true
            
            // Centrează fereastra folosind visibleFrame pentru a o poziționa central (orizontal și vertical)
            if let screen = NSScreen.main {
                let screenFrame = screen.visibleFrame
                let windowFrame = settingsWindow!.frame
                let centerX = screenFrame.origin.x + (screenFrame.size.width - windowFrame.size.width) / 2
                let centerY = screenFrame.origin.y + (screenFrame.size.height - windowFrame.size.height) / 2
                settingsWindow?.setFrameOrigin(NSPoint(x: centerX, y: centerY))
            }
            
            settingsWindow?.contentViewController = hostingController
            settingsWindow?.isReleasedWhenClosed = false
            settingsWindow?.minSize = NSSize(width: 800, height: 500)
        }
        
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    
    func registerShortcut() {
        if let monitor = localShortcutMonitor {
            NSEvent.removeMonitor(monitor)
            localShortcutMonitor = nil
        }
        
        let defaults = UserDefaults.standard
        shortcutKeyCode = UInt16(defaults.integer(forKey: kShortcutKeyCodeKey))
        shortcutModifiers = UInt32(defaults.integer(forKey: kShortcutModifiersKey))
        
        print("📌 Registered shortcut: \(prettyPrintShortcut(modifiers: shortcutModifiers, keyCode: shortcutKeyCode))")
        
        updateHotKey()
        
        // Only used while Hyperlink itself is in front, to show the hint.
        localShortcutMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }
            if self.isSimulatingKeyPress { return event }

            if self.matchesShortcut(event) {
                print("✅ Local shortcut matched")
                self.getCurrentURL()
                return nil
            }
            return event
        }
    }
    
    /// The shortcut is only taken over while an enabled browser is in front,
    /// so it keeps its usual meaning in every other app.
    @objc func updateHotKey() {
        let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let enabledBrowsers = UserDefaults.standard.stringArray(forKey: kEnabledBrowsersKey) ?? []
        let browserName = browsers.first(where: { $0.value == bundleID })?.key
        
        if let browserName, enabledBrowsers.contains(browserName), !isSimulatingKeyPress {
            hotKey.register(keyCode: shortcutKeyCode, modifiers: NSEvent.ModifierFlags(rawValue: UInt(shortcutModifiers)))
        } else {
            hotKey.unregister()
        }
    }
    
    /// Caps Lock is ignored, otherwise the shortcut stops working while it's on.
    private func matchesShortcut(_ event: NSEvent) -> Bool {
        let saved = NSEvent.ModifierFlags(rawValue: UInt(shortcutModifiers))
        let pressed = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        return event.keyCode == shortcutKeyCode && pressed.subtracting(.capsLock) == saved.subtracting(.capsLock)
    }
    
    func prettyPrintShortcut(modifiers: UInt32, keyCode: UInt16) -> String {
        var parts: [String] = []
        let flags = NSEvent.ModifierFlags(rawValue: UInt(modifiers))
        
        if flags.contains(.command) { parts.append("⌘") }
        if flags.contains(.control) { parts.append("⌃") }
        if flags.contains(.option)  { parts.append("⌥") }
        if flags.contains(.shift)   { parts.append("⇧") }
        
        // KeyCode to string (simplificat pentru taste comune)
        let keyMap: [UInt16: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
            8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
            17: "T", 31: "O", 45: "N", 46: "M", 124: "→", 123: "←", 125: "↓", 126: "↑"
        ]
        
        let key = keyMap[keyCode] ?? "KeyCode \(keyCode)"
        parts.append(key)
        
        return parts.joined(separator: " + ")
    }
    
    @objc func getCurrentURL() {
        guard !isSimulatingKeyPress else { return }
        guard let frontmostApp = NSWorkspace.shared.frontmostApplication else {
            print("Error: Could not get frontmost application")
            return
        }
        let bundleID = frontmostApp.bundleIdentifier ?? ""
        print("Frontmost app: \(frontmostApp.localizedName ?? "Unknown"), Bundle ID: \(bundleID)")

        // 🧱 Fallback dacă Hyperlink e frontmost
        if bundleID == Bundle.main.bundleIdentifier {
            showHintNotification(body: "Switch to your browser to copy a link 🎯")
            return
        }

        guard let browserName = browsers.first(where: { $0.value == bundleID })?.key else {
            print("Error: Not a supported browser: \(bundleID)")
            return
        }
        let enabledBrowsers = UserDefaults.standard.stringArray(forKey: kEnabledBrowsersKey) ?? []
        guard enabledBrowsers.contains(browserName) else {
            print("Error: Browser \(browserName) is not enabled")
            return
        }

        // Release the shortcut meanwhile, so it can't catch the keystrokes we simulate.
        isSimulatingKeyPress = true
        updateHotKey()
        Task { @MainActor in
            if let url = await fetchURL(from: frontmostApp, browserName: browserName) {
                ClipboardManager.shared.copyURLToClipboard(
                    url,
                    playSound: viewModel.urlCopyBehavior.contains(.playSound),
                    showNotification: viewModel.urlCopyBehavior.contains(.showNotification)
                )
            } else {
                print("Could not get a URL from \(browserName)")
                if viewModel.urlCopyBehavior.contains(.showNotification) {
                    showHintNotification(body: "Couldn't get the link from \(browserName). Please try again.")
                }
            }
            // Simulated events can arrive slightly later.
            try? await Task.sleep(nanoseconds: 300_000_000)
            isSimulatingKeyPress = false
            updateHotKey()
        }
    }

    @MainActor
    private func fetchURL(from app: NSRunningApplication, browserName: String) async -> String? {
        switch browserName {
        case "Firefox":
            // Firefox doesn't expose its tabs to AppleScript.
            return await keystrokeCopier.copyURL(from: app, using: .addressBar(escapeAfter: true))
        case "Zen":
            return await keystrokeCopier.copyURL(from: app, using: .copyURLShortcut)
        default:
            let tab = browserName == "Safari" ? "current tab" : "active tab"
            let script = "tell application id \"\(app.bundleIdentifier ?? "")\" to get URL of \(tab) of first window"
            if let url = await Self.runAppleScript(script) { return url }
            // Dia only became scriptable in later versions; older ones have their own shortcut.
            return await keystrokeCopier.copyURL(from: app, using: browserName == "Dia" ? .copyURLShortcut : .addressBar(escapeAfter: false))
        }
    }

    /// Runs off the main thread: osascript can block for a long time, e.g. on the Automation prompt.
    nonisolated private static func runAppleScript(_ script: String) async -> String? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let task = Process()
                let output = Pipe()
                task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                task.arguments = ["-e", script]
                task.standardOutput = output
                task.standardError = FileHandle.nullDevice
                do {
                    try task.run()
                } catch {
                    print("Failed to execute osascript: \(error)")
                    continuation.resume(returning: nil)
                    return
                }
                let data = output.fileHandleForReading.readDataToEndOfFile()
                task.waitUntilExit()

                let result = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                let succeeded = task.terminationStatus == 0 && !result.isEmpty && result != "missing value"
                if !succeeded { print("osascript failed with status \(task.terminationStatus)") }
                continuation.resume(returning: succeeded ? result : nil)
            }
        }
    }

    private func showHintNotification(body: String) {
        let content = UNMutableNotificationContent()
        content.title = "Hyperlink"
        content.body = body
        content.sound = UNNotificationSound(named: UNNotificationSoundName("error.caf"))
        content.categoryIdentifier = "HYPERLINK_HINT"

        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            if let error { print("❌ Failed to show notification: \(error)") }
        }
    }

    func updateLoginItemSettings() {
        let launchOnLogin = UserDefaults.standard.bool(forKey: kLaunchOnLoginKey)
        if #available(macOS 13.0, *) {
            do {
                let appService = SMAppService.mainApp
                if launchOnLogin {
                    if appService.status != .enabled {
                        try? appService.register()
                    }
                } else {
                    if appService.status == .enabled {
                        try? appService.unregister()
                    }
                }
            }
        } else {
            print("Launch at login for older macOS requires a helper app")
        }
    }
    
    /// macOS shows its own prompt, with a button to System Settings, if permission is missing.
    func checkAccessibilityPermissions() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        print("Accessibility trusted: \(AXIsProcessTrustedWithOptions(options as CFDictionary))")
    }
}
