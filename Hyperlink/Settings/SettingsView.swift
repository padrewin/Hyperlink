import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @State private var selection = Pane.general

    enum Pane: String, CaseIterable, Identifiable {
        case general, browsers, about

        var id: Self { self }
        var title: String { rawValue.capitalized }
        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .browsers: "globe"
            case .about: "info.circle"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            PaneBar(selection: $selection)
            Group {
                switch selection {
                case .general: GeneralPane(viewModel: viewModel, permissions: viewModel.permissions)
                case .browsers: BrowsersPane(viewModel: viewModel, permissions: viewModel.permissions)
                case .about: AboutPane(viewModel: viewModel)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .contentMargins(.top, 8, for: .scrollContent)
            // Fades out below the bar, so nothing ever shows behind it or the window's buttons.
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 10)
                    Color.black
                }
            }
        }
        // The bar sits level with the window's buttons.
        .ignoresSafeArea(.container, edges: .top)
        .frame(minWidth: 560, minHeight: 440)
        .translucentWindow()
    }
}

private struct PaneBar: View {
    @Binding var selection: SettingsView.Pane
    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(SettingsView.Pane.allCases.enumerated()), id: \.element) { index, pane in
                let isSelected = selection == pane
                Button {
                    selection = pane
                } label: {
                    Label(pane.title, systemImage: pane.symbol)
                        .fontWeight(.medium)
                        .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background {
                            if isSelected {
                                Capsule().fill(.tint).matchedGeometryEffect(id: "selection", in: namespace)
                            }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        // Only here: two translucent panes fading into each other are unreadable.
        .animation(.smooth(duration: 0.3), value: selection)
        .padding(4)
        .glassCapsule()
        // Clear of the window's buttons on the left.
        .padding(.horizontal, 84)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - General

private struct GeneralPane: View {
    @ObservedObject var viewModel: SettingsViewModel
    @ObservedObject var permissions: Permissions

    var body: some View {
        Form {
            Section {
                LabeledContent("Copy URL") {
                    ShortcutRecorder(shortcut: viewModel.shortcut, reserved: viewModel.markdownShortcut,
                                     viewModel: viewModel, onRecord: viewModel.setShortcut)
                }
                LabeledContent {
                    HStack(spacing: 12) {
                        if viewModel.markdownShortcutEnabled {
                            ShortcutRecorder(shortcut: viewModel.markdownShortcut, reserved: viewModel.shortcut,
                                             viewModel: viewModel, onRecord: viewModel.setMarkdownShortcut)
                        }
                        Toggle("Copy as Markdown", isOn: Binding(
                            get: { viewModel.markdownShortcutEnabled }, set: viewModel.setMarkdownShortcutEnabled))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                    }
                } label: {
                    Text("Copy as Markdown")
                    Text(verbatim: "[title](link), for GitHub, Notion and others.")
                }
            } header: {
                Text("Shortcuts")
            } footer: {
                Text("They only work while one of your browsers is in front.")
            }

            Section("When a Link Is Copied") {
                Toggle(isOn: $viewModel.removeTrackingParameters) {
                    Text("Remove tracking from links")
                    Text("Leaves out parts like utm_source and fbclid.")
                }
                Picker("Show", selection: $viewModel.copyMessage) {
                    Text("A message on screen").tag(CopyMessage.onScreen)
                    Text("A notification").tag(CopyMessage.notification)
                    Text("Nothing").tag(CopyMessage.none)
                }
                if viewModel.copyMessage == .notification, permissions.notifications != .allowed, permissions.notifications != .unknown {
                    LabeledContent("Notifications") {
                        PermissionLabel(status: permissions.notifications) {
                            Task { await permissions.requestNotifications() }
                        }
                    }
                }
                Toggle("Play a sound", isOn: $viewModel.playsSound)
                if viewModel.playsSound {
                    LabeledContent("Sound") {
                        HStack {
                            Button("Play", systemImage: "play.fill") { CopySound.play(viewModel.selectedSoundName) }
                                .labelStyle(.iconOnly)
                                .buttonStyle(.borderless)
                            Picker("Sound", selection: $viewModel.selectedSoundName) {
                                Text("Copy").tag("copy-sound")
                                Text("Scissors").tag("scissors")
                                Text("Page Chime").tag("page-chime")
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                }
            }

            Section("Permissions") {
                LabeledContent {
                    PermissionLabel(status: permissions.accessibility ? .allowed : .denied, action: { Task { await permissions.requestAccessibility() } })
                } label: {
                    Text(AccessibilitySetting.current.name)
                    Text("Needed for Firefox and Zen, and when a browser doesn't answer.")
                }
            }

            Section("App") {
                Toggle("Launch at login", isOn: Binding(get: { viewModel.launchOnLogin }, set: viewModel.setLaunchOnLogin))
            }
        }
        .refreshing(permissions)
    }
}

// MARK: - Browsers

private struct BrowsersPane: View {
    @ObservedObject var viewModel: SettingsViewModel
    @ObservedObject var permissions: Permissions
    private let installed = Browser.all.filter { $0.applicationURL != nil }
    private let missing = Browser.all.filter { $0.applicationURL == nil }

    var body: some View {
        Form {
            Section {
                ForEach(installed) { browser in
                    HStack {
                        row(browser)
                        Spacer()
                        if viewModel.enabledBrowsers.contains(browser.name) { permission(browser) }
                        toggle(browser)
                    }
                }
            } footer: {
                Text("macOS asks once for each browser if Hyperlink may read its current tab. If a browser shows nothing here, open it to see its permission.")
            }
            if !missing.isEmpty {
                Section("Not Installed") {
                    ForEach(missing) { browser in
                        HStack {
                            row(browser)
                            Spacer()
                            toggle(browser)
                        }
                    }
                }
            }
        }
        .refreshing(permissions, browsers: installed.filter { !$0.usesKeystrokes }.map(\.bundleID))
    }

    private func row(_ browser: Browser) -> some View {
        HStack {
            if let url = browser.applicationURL {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 24, height: 24)
            } else {
                Image(browser.name.lowercased() + "-logo").resizable().scaledToFit().frame(width: 24, height: 24)
            }
            Text(browser.name)
        }
    }

    private func toggle(_ browser: Browser) -> some View {
        Toggle(browser.name, isOn: Binding(
            get: { viewModel.enabledBrowsers.contains(browser.name) },
            set: { viewModel.setBrowser(browser, enabled: $0) }
        ))
        .labelsHidden()
    }

    @ViewBuilder
    private func permission(_ browser: Browser) -> some View {
        if browser.usesKeystrokes {
            PermissionLabel(status: permissions.accessibility ? .allowed : .denied, action: { Task { await permissions.requestAccessibility() } })
        } else {
            PermissionLabel(status: permissions.automation[browser.bundleID] ?? .unknown) {
                Task { await permissions.requestAutomation(browser.bundleID) }
            }
        }
    }
}

// MARK: - About

private struct AboutPane: View {
    @ObservedObject var viewModel: SettingsViewModel
    @State private var confirmsReset = false
    @State private var copiedDiagnostics = false

    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 6) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 88, height: 88)
                    Text("Hyperlink").font(.title.weight(.semibold))
                    Text("Version \(version)").foregroundStyle(.secondary)
                    Button("Check for Updates…", action: viewModel.checkForUpdates)
                        .glassButton()
                        .controlSize(.large)
                        .padding(.top, 6)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                Toggle("Check for updates automatically", isOn: Binding(
                    get: { viewModel.checkUpdatesAutomatically }, set: { viewModel.setAutoUpdateCheck(enabled: $0) }))
            }

            Section("Help") {
                Link("Documentation", destination: URL(string: "https://github.com/padrewin/Hyperlink/wiki")!)
                // These open the forms in .github/ISSUE_TEMPLATE.
                Link("Report an Issue", destination: URL(string: "https://github.com/padrewin/Hyperlink/issues/new?template=1_Bug_Report.yml")!)
                Link("Suggest a Feature", destination: URL(string: "https://github.com/padrewin/Hyperlink/issues/new?template=2_Feature_Request.yml")!)
                Link("View on GitHub", destination: URL(string: "https://github.com/padrewin/Hyperlink")!)
                LabeledContent("Welcome window") { Button("Show", action: viewModel.showWelcome) }
            }

            Section("Troubleshooting") {
                LabeledContent("Diagnostics") {
                    Button(copiedDiagnostics ? "Copied" : "Copy") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(viewModel.diagnosticInfo, forType: .string)
                        copiedDiagnostics = true
                    }
                }
                Toggle(isOn: Binding(get: { viewModel.debugLoggingEnabled }, set: { viewModel.setDebugLogging(enabled: $0) })) {
                    Text("Debug logging")
                    Text("The log includes the links you copy.")
                }
                if viewModel.debugLoggingEnabled {
                    LabeledContent("Debug log") { Button("Save…", action: viewModel.saveDebugFile) }
                }
                LabeledContent("Reset all settings") {
                    Button("Reset…", role: .destructive) { confirmsReset = true }
                }
            }
        }
        .alert("Reset all settings?", isPresented: $confirmsReset) {
            Button("Reset", role: .destructive, action: viewModel.resetToDefaults)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Shortcuts, browsers, links and feedback go back to their defaults.")
        }
    }
}
