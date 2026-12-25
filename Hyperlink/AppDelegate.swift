import Cocoa
import SwiftUI
import ServiceManagement
import UserNotifications
import ApplicationServices

class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate, UNUserNotificationCenterDelegate {
    
    var statusBarItem: NSStatusItem!
    private var updateMenuItem: NSMenuItem!
    private let accessibilityMenuItem = NSMenuItem(title: "Permission Needed…", action: #selector(requestAccessibility), keyEquivalent: "")
    private let kAccessibilityNotificationID = "ACCESSIBILITY_NEEDED"
    private let kUpdateNotificationID = "UPDATE_AVAILABLE"
    private var settingsWindow: NSWindow?
    private var welcomeWindow: NSWindow?
    var viewModel: SettingsViewModel!
    private var isSimulatingKeyPress = false
    private let keystrokeCopier = KeystrokeURLCopier()
    
    private var localShortcutMonitor: Any?
    private lazy var copyURLHotKey = GlobalHotKey(id: 1) { [weak self] in self?.copyLink(asMarkdown: false) }
    private lazy var copyMarkdownHotKey = GlobalHotKey(id: 2) { [weak self] in self?.copyLink(asMarkdown: true) }
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Ascunde aplicația din Dock
        NSApp.setActivationPolicy(.accessory)
        UNUserNotificationCenter.current().delegate = self
        
        print("URLGrabber started")
        
        viewModel = SettingsViewModel(appDelegate: self)
        setupMenuBar()
        viewModel.sparkleUpdater.onPendingUpdate = { [weak self] in self?.showPendingUpdate(version: $0) }
        monitorLocalShortcut()
        updateHotKeys()
        print("Shortcut: \(viewModel.shortcut.displayString)")
        
        if viewModel.isFirstLaunch {
            // The welcome window explains the permissions before macOS asks for them.
            showWelcome()
        } else {
            checkAccessibilityPermissions()
            requestNotificationPermission()
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.updateLoginItemSettings()
        }
        
        NSWorkspace.shared.notificationCenter.addObserver(self,
                                                          selector: #selector(updateHotKeys),
                                                          name: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil)
        
    }
    
    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
            if granted {
                print("Notification permission granted")
            } else {
                print("Notification permission denied: \(error?.localizedDescription ?? "not allowed")")
            }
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
        if response.actionIdentifier == UNNotificationDefaultActionIdentifier {
            switch response.notification.request.identifier {
            case kUpdateNotificationID: DispatchQueue.main.async { self.checkForUpdates() }
            case kAccessibilityNotificationID: DispatchQueue.main.async { self.requestAccessibility() }
            default: break
            }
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
        
        let icon = NSImage(named: "MenuBarIcon")
        icon?.accessibilityDescription = "Hyperlink"
        statusBarItem.button?.image = icon
        
        let menu = NSMenu()
        menu.delegate = self
        accessibilityMenuItem.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "Warning")
        menu.addItem(accessibilityMenuItem)
        updateMenuItem = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        menu.addItem(updateMenuItem)
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ","))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit Hyperlink", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusBarItem.menu = menu
    }
    
    // MARK: - Windows
    
    @objc func openSettings() {
        if settingsWindow == nil {
            let window = makeWindow(SettingsView(viewModel: viewModel), title: "Hyperlink Settings")
            window.styleMask.insert([.miniaturizable, .resizable])
            window.setContentSize(NSSize(width: 620, height: 632))
            window.contentMinSize = NSSize(width: 560, height: 440)
            window.center()
            settingsWindow = window
        }
        show(settingsWindow)
    }
    
    func showWelcome() {
        if welcomeWindow == nil {
            let view = WelcomeView(viewModel: viewModel) { [weak self] in self?.welcomeWindow?.close() }
            let window = makeWindow(view, title: "Welcome to Hyperlink")
            window.center()
            welcomeWindow = window
        }
        show(welcomeWindow)
    }
    
    private func makeWindow(_ view: some View, title: String) -> NSWindow {
        let controller = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: controller)
        window.title = title
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        return window
    }
    
    private func show(_ window: NSWindow?) {
        // The Dock icon is only there while a window is open.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
    
    func windowWillClose(_ notification: Notification) {
        // Released rather than kept hidden, so the views stop checking the permissions.
        // Not right away, because the click that closes the window may still be running.
        let closing = notification.object as? NSWindow
        DispatchQueue.main.async { [self] in
            if settingsWindow === closing { settingsWindow = nil }
            if welcomeWindow === closing { welcomeWindow = nil }
            if settingsWindow == nil, welcomeWindow == nil { NSApp.setActivationPolicy(.accessory) }
        }
    }
    
    // MARK: - Shortcuts
    
    /// Only gets keys while Hyperlink itself is in front, to show the hint.
    private func monitorLocalShortcut() {
        localShortcutMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, !self.isSimulatingKeyPress, !self.viewModel.isRecordingShortcut else { return event }
            let pressed = Shortcut(event: event)
            guard pressed == self.viewModel.shortcut || pressed == self.viewModel.activeMarkdownShortcut else { return event }
            self.showHintNotification(body: "Switch to your browser to copy a link 🎯")
            return nil
        }
    }
    
    /// The shortcuts are only taken over while an enabled browser is in front,
    /// so they keep their usual meaning in every other app.
    @objc func updateHotKeys() {
        copyURLHotKey.unregister()
        copyMarkdownHotKey.unregister()
        
        let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        guard !isSimulatingKeyPress,
              let browser = Browser.all.first(where: { $0.bundleID == bundleID }),
              viewModel.enabledBrowsers.contains(browser.name) else { return }
        copyURLHotKey.register(viewModel.shortcut)
        if let shortcut = viewModel.activeMarkdownShortcut { copyMarkdownHotKey.register(shortcut) }
    }
    
    // MARK: - Copying
    
    private func copyLink(asMarkdown: Bool) {
        guard !isSimulatingKeyPress else { return }
        guard let app = NSWorkspace.shared.frontmostApplication,
              let browser = Browser.all.first(where: { $0.bundleID == app.bundleIdentifier }),
              viewModel.enabledBrowsers.contains(browser.name) else {
            print("Error: the frontmost app isn't an enabled browser")
            return
        }
        print("Frontmost app: \(browser.name), Bundle ID: \(browser.bundleID)")

        // Release the shortcuts meanwhile, so they can't catch the keystrokes we simulate.
        isSimulatingKeyPress = true
        updateHotKeys()
        Task { @MainActor in
            await copyLink(of: app, browser: browser, asMarkdown: asMarkdown)
            // Simulated events can arrive slightly later.
            try? await Task.sleep(nanoseconds: 300_000_000)
            isSimulatingKeyPress = false
            updateHotKeys()
        }
    }
    
    @MainActor
    private func copyLink(of app: NSRunningApplication, browser: Browser, asMarkdown: Bool) async {
        let fetched: CopiedLink?
        do {
            fetched = try await fetchLink(from: app, browser: browser)
        } catch {
            print("\(browser.name) isn't responding")
            showProblem("\(browser.name) isn't responding")
            return
        }
        if var link = fetched {
            if viewModel.removeTrackingParameters { link.url = LinkCleaner.clean(link.url) }
            let text = asMarkdown ? link.markdown : link.url
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            // Only the site: people attach this log to public issues.
            print("Copied a link to \(link.host)")
            
            if viewModel.playsSound { CopySound.play(viewModel.selectedSoundName) }
            switch viewModel.copyMessage {
            case .onScreen: CopyConfirmation.shared.show(asMarkdown ? "Markdown copied" : "Link copied", detail: link.host)
            case .notification: showNotification(body: text)
            case .none: break
            }
            return
        }
        print("Could not get a URL from \(browser.name)")
        if Permissions.canPressKeys {
            showProblem("Couldn't get the link from \(browser.name)")
        } else {
            // Shown even if notifications are off here: nothing works until this is solved.
            showHintNotification(body: "Hyperlink needs your permission to copy from \(browser.name). Click here to allow it.",
                                 identifier: kAccessibilityNotificationID)
        }
    }
    
    @MainActor
    private func showProblem(_ message: String) {
        switch viewModel.copyMessage {
        case .onScreen: CopyConfirmation.shared.show(message, isProblem: true)
        case .notification: showHintNotification(body: message + ".")
        case .none: break
        }
    }

    @MainActor
    private func fetchLink(from app: NSRunningApplication, browser: Browser) async throws -> CopiedLink? {
        if !browser.usesKeystrokes, let link = try await Self.askForLink(browser) { return link }
        
        // Without it macOS silently ignores the keystrokes.
        guard Permissions.canPressKeys else {
            print("\(AccessibilitySetting.current.name) isn't allowed, can't send keystrokes")
            return nil
        }
        
        let method: KeystrokeURLCopier.Method = switch browser.name {
        case "Firefox": .addressBar(escapeAfter: true)
        // Dia only became scriptable in later versions; older ones have their own shortcut.
        case "Zen", "Dia": .copyURLShortcut
        default: .addressBar(escapeAfter: false)
        }
        let title = Self.windowTitle(of: app)
        guard let url = await keystrokeCopier.copyURL(from: app, using: method) else { return nil }
        return CopiedLink(url: url, title: title)
    }
    
    /// The page's title, for browsers that can't be asked for it.
    private static func windowTitle(of app: NSRunningApplication) -> String {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        // The browser may be busy, and this runs on the main thread.
        AXUIElementSetMessagingTimeout(element, 0.5)
        var window: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedWindowAttribute as CFString, &window) == .success,
              let window, CFGetTypeID(window) == AXUIElementGetTypeID() else { return "" }
        var title: CFTypeRef?
        AXUIElementSetMessagingTimeout(window as! AXUIElement, 0.5)
        AXUIElementCopyAttributeValue(window as! AXUIElement, kAXTitleAttribute as CFString, &title)
        return title as? String ?? ""
    }
    
    private struct NotResponding: Error {}
    
    /// Without a limit, a frozen browser would keep the shortcuts busy for two minutes.
    nonisolated private static func askForLink(_ browser: Browser) async throws -> CopiedLink? {
        let notResponding = "not responding"
        let (tab, title) = browser.name == "Safari" ? ("current tab", "name") : ("active tab", "title")
        let script = """
        try
            with timeout of 5 seconds
                tell application id "\(browser.bundleID)"
                    set theURL to URL of \(tab) of first window
                    if theURL is missing value then return ""
                    set theTitle to ""
                    try
                        set theTitle to \(title) of \(tab) of first window
                        if theTitle is missing value then set theTitle to ""
                    end try
                    return theURL & linefeed & theTitle
                end tell
            end timeout
        on error number -1712
            return "\(notResponding)"
        end try
        """
        guard let output = await runAppleScript(script) else { return nil }
        if output == notResponding { throw NotResponding() }
        let lines = output.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        return CopiedLink(url: String(lines[0]), title: lines.count > 1 ? String(lines[1]) : "")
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
                let succeeded = task.terminationStatus == 0 && !result.isEmpty
                if !succeeded { print("osascript failed with status \(task.terminationStatus)") }
                continuation.resume(returning: succeeded ? result : nil)
            }
        }
    }

    private func showHintNotification(body: String, identifier: String = UUID().uuidString) {
        showNotification(body: body, identifier: identifier, sound: UNNotificationSound(named: UNNotificationSoundName("error.caf")))
    }

    private func showNotification(body: String, identifier: String = UUID().uuidString, sound: UNNotificationSound? = nil) {
        let content = UNMutableNotificationContent()
        content.title = "Hyperlink"
        content.body = body
        content.sound = sound
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
    }

    func updateLoginItemSettings() {
        let service = SMAppService.mainApp
        if viewModel.launchOnLogin {
            if service.status != .enabled { try? service.register() }
        } else if service.status == .enabled {
            try? service.unregister()
        }
    }
    
    @MainActor func checkAccessibilityPermissions() {
        print("\(AccessibilitySetting.current.name) allowed: \(Permissions.canPressKeys)")
        let needed = Browser.all.contains {
            $0.usesKeystrokes && $0.applicationURL != nil && viewModel.enabledBrowsers.contains($0.name)
        }
        Task { @MainActor in await viewModel.permissions.requestAccessibilityAtLaunch(needed: needed) }
    }
    
    @objc private func requestAccessibility() {
        Task { @MainActor in await viewModel.permissions.requestAccessibility() }
    }
    
    func menuNeedsUpdate(_ menu: NSMenu) {
        accessibilityMenuItem.isHidden = Permissions.canPressKeys
    }
}
