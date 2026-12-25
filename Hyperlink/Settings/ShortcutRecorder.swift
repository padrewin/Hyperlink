import Carbon
import SwiftUI

struct ShortcutRecorder: View {
    let shortcut: Shortcut
    /// Already used for something else, so it can't be chosen here.
    let reserved: Shortcut
    @ObservedObject var viewModel: SettingsViewModel
    let onRecord: (Shortcut) -> Void

    @State private var monitor: Any?
    @State private var problem: String?

    private var isRecording: Bool { monitor != nil }

    var body: some View {
        HStack {
            if let problem {
                Text(problem).font(.callout).foregroundStyle(.red)
            } else if isRecording {
                Text("Esc to cancel").font(.callout).foregroundStyle(.secondary)
            }
            Button {
                isRecording ? stop() : start()
            } label: {
                Text(isRecording ? "Type shortcut…" : shortcut.displayString).frame(minWidth: 70)
            }
            .accessibilityLabel(isRecording ? "Type the new shortcut" : "Change shortcut, now \(shortcut.displayString)")
        }
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
    }

    private func start() {
        // Another recorder may be active.
        guard !viewModel.isRecordingShortcut else { return }
        problem = nil
        viewModel.isRecordingShortcut = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            record(Shortcut(event: event))
            return nil
        }
    }

    private func stop() {
        problem = nil
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        viewModel.isRecordingShortcut = false
    }

    private func record(_ pressed: Shortcut) {
        if pressed.modifiers.isEmpty, Int(pressed.keyCode) == kVK_Escape {
            stop()
        } else if !pressed.isValid {
            problem = "Add ⌘, ⌥, ⌃ or ⇧"
        } else if pressed == reserved {
            problem = "Already in use"
        } else {
            onRecord(pressed)
            stop()
        }
    }
}
