import SwiftUI

/// Shows whether macOS allows something and, if not, a button to change that.
struct PermissionLabel: View {
    let status: Permissions.Status
    let action: () -> Void

    var body: some View {
        switch status {
        case .allowed:
            label("Allowed", systemImage: "checkmark.circle.fill", color: .green)
        case .denied:
            HStack {
                label("Not allowed", systemImage: "exclamationmark.triangle.fill", color: .orange)
                Button("Open System Settings…", action: action)
            }
        case .notAsked:
            Button("Allow…", action: action)
        case .unknown:
            EmptyView()
        }
    }

    private func label(_ title: String, systemImage: String, color: Color) -> some View {
        Label { Text(title).foregroundStyle(.secondary) } icon: { Image(systemName: systemImage).foregroundStyle(color) }
    }
}

extension View {
    /// Keeps the permissions up to date while the view is visible.
    func refreshing(_ permissions: Permissions, browsers: [String] = []) -> some View {
        task {
            while !Task.isCancelled {
                await permissions.refresh(browsers: browsers)
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
    }
}
