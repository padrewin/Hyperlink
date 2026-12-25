import SwiftUI

/// The small message that appears for a moment at the top of the screen.
/// It never takes the focus or the clicks away from the browser.
@MainActor
final class CopyConfirmation {
    static let shared = CopyConfirmation()

    private var panel: NSPanel?
    private var hiding: Task<Void, Never>?

    func show(_ message: String, detail: String = "", isProblem: Bool = false) {
        // The screen of the window that has the keyboard, so the browser's.
        guard let screen = NSScreen.main else { return }
        let content = NSHostingView(rootView: Pill(message: message, detail: detail, isProblem: isProblem))
        let size = content.fittingSize
        let area = screen.visibleFrame

        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.contentView = content
        panel.setFrame(NSRect(x: area.midX - size.width / 2, y: area.maxY - size.height, width: size.width, height: size.height),
                       display: true)
        panel.orderFrontRegardless()
        fade(panel, to: 1, duration: 0.15)
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: detail.isEmpty ? message : "\(message), \(detail)",
            .priority: NSAccessibilityPriorityLevel.high.rawValue
        ])

        hiding?.cancel()
        hiding = Task {
            try? await Task.sleep(for: .seconds(isProblem ? 3 : 1.4))
            guard !Task.isCancelled else { return }
            fade(panel, to: 0, duration: 0.25)
            try? await Task.sleep(for: .seconds(0.3))
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
            self.panel = nil
        }
    }

    private func fade(_ panel: NSPanel, to alpha: CGFloat, duration: TimeInterval) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            panel.animator().alphaValue = alpha
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.alphaValue = 0
        return panel
    }
}

private struct Pill: View {
    let message: String
    let detail: String
    let isProblem: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isProblem ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isProblem ? .orange : .green)
                .font(.title3)
            Text(message).fontWeight(.semibold)
            if !detail.isEmpty {
                Text(detail).foregroundStyle(.secondary).truncationMode(.middle).frame(maxWidth: 260)
            }
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassCapsule()
        // Room for the glass's shadow.
        .padding(20)
    }
}
