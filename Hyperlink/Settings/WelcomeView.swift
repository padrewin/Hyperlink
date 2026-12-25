import SwiftUI

struct WelcomeView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @ObservedObject private var permissions: Permissions
    private let onDone: () -> Void

    init(viewModel: SettingsViewModel, onDone: @escaping () -> Void) {
        self.viewModel = viewModel
        self.permissions = viewModel.permissions
        self.onDone = onDone
    }

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 80, height: 80)
                Text("Welcome to Hyperlink").font(.largeTitle.bold())
                Text("Press \(viewModel.shortcut.displayString) in your browser to copy the current page's link.")
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)

            Form {
                LabeledContent {
                    PermissionLabel(status: permissions.accessibility ? .allowed : .notAsked, action: { Task { await permissions.requestAccessibility() } })
                } label: {
                    Text(AccessibilitySetting.current.name)
                    Text("Lets Hyperlink copy from Firefox and Zen.")
                }
                LabeledContent {
                    PermissionLabel(status: permissions.notifications) {
                        Task { await permissions.requestNotifications() }
                    }
                } label: {
                    Text("Notifications")
                    Text("Shows you when a link was copied.")
                }
                LabeledContent {
                    Text("Asked on first use").foregroundStyle(.secondary)
                } label: {
                    Text("Browsers")
                    Text("macOS asks once for each browser. Choose Allow.")
                }
                Toggle("Launch at login", isOn: Binding(get: { viewModel.launchOnLogin }, set: viewModel.setLaunchOnLogin))
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 10) {
                Button(action: onDone) { Text("Start Using Hyperlink").frame(minWidth: 200) }
                    .glassButton(prominent: true)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                Text("Hyperlink stays in the menu bar.").font(.callout).foregroundStyle(.secondary)
            }
        }
        .padding(.top, 36)
        .padding(.bottom, 24)
        .frame(width: 480)
        .translucentWindow()
        .refreshing(permissions)
    }
}
