import Cocoa
import Carbon

/// Copies the current tab's URL from browsers that can't be asked for it via AppleScript,
/// by simulating the keystrokes a user would press.
///
/// The browser handles those keystrokes asynchronously, so the pasteboard is only trusted
/// once its `changeCount` moves. Reading it after a fixed delay returns whatever was copied
/// before if the browser is slow to respond.
@MainActor
final class KeystrokeURLCopier {
    enum Method {
        /// ⌘L, ⌘C, then optionally Escape to give focus back to the page.
        case addressBar(escapeAfter: Bool)
        /// The browser's own "Copy URL" shortcut (⇧⌘C in Zen and Dia).
        case copyURLShortcut
    }

    private static let maxAttempts = 2
    private static let copyTimeout: TimeInterval = 1.0
    private static let modifierReleaseTimeout: TimeInterval = 1.0

    private var pasteboard: NSPasteboard { .general }

    nonisolated init() {}

    /// Returns the copied URL, or nil if the browser didn't provide one.
    /// On failure the previous contents of the pasteboard are kept.
    func copyURL(from app: NSRunningApplication, using method: Method) async -> String? {
        let savedItems = snapshotPasteboard()
        let initialChangeCount = pasteboard.changeCount

        // The user is usually still holding the shortcut's modifiers at this point.
        await waitForModifierRelease()

        for attempt in 1...Self.maxAttempts {
            let changeCount = pasteboard.changeCount
            // Give the browser more time to focus the address bar on the second attempt.
            guard await sendKeystrokes(method, to: app, focusDelay: attempt == 1 ? 0.12 : 0.35) else { break }

            let url = await waitForURL(after: changeCount)

            if case .addressBar(escapeAfter: true) = method, isFrontmost(app) {
                press(kVK_Escape)
                press(kVK_Escape)
            }
            if let url { return url }
            print("Attempt \(attempt): browser did not copy a URL")
        }

        if pasteboard.changeCount != initialChangeCount {
            restorePasteboard(savedItems)
        }
        return nil
    }

    /// Loose on purpose: browsers may copy decoded (non-ASCII) URLs, which `URL` can reject.
    nonisolated static func looksLikeURL(_ string: String) -> Bool {
        string.range(of: #"^[A-Za-z][A-Za-z0-9+.\-]*:\S+$"#, options: .regularExpression) != nil
    }

    // MARK: - Keystrokes

    /// Returns false if the browser lost focus, so keys are never typed into another app.
    private func sendKeystrokes(_ method: Method, to app: NSRunningApplication, focusDelay: TimeInterval) async -> Bool {
        guard isFrontmost(app) else { return false }
        switch method {
        case .addressBar:
            press(kVK_ANSI_L, flags: .maskCommand)
            await sleep(focusDelay)
            guard isFrontmost(app) else { return false }
            press(kVK_ANSI_C, flags: .maskCommand)
        case .copyURLShortcut:
            press(kVK_ANSI_C, flags: [.maskCommand, .maskShift])
        }
        return true
    }

    private func press(_ keyCode: Int, flags: CGEventFlags = []) {
        let source = CGEventSource(stateID: .combinedSessionState)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(keyCode), keyDown: keyDown)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    private func isFrontmost(_ app: NSRunningApplication) -> Bool {
        NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier
    }

    // MARK: - Waiting

    private func waitForModifierRelease() async {
        let modifiers: CGEventFlags = [.maskCommand, .maskShift, .maskControl, .maskAlternate]
        await poll(timeout: Self.modifierReleaseTimeout) {
            CGEventSource.flagsState(.combinedSessionState).isDisjoint(with: modifiers)
        }
    }

    private func waitForURL(after changeCount: Int) async -> String? {
        var url: String?
        // Browsers clear the pasteboard before writing to it, so keep polling until there's a URL.
        await poll(timeout: Self.copyTimeout) {
            guard self.pasteboard.changeCount != changeCount,
                  let string = self.pasteboard.string(forType: .string)?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                  Self.looksLikeURL(string) else { return false }
            url = string
            return true
        }
        return url
    }

    private func poll(timeout: TimeInterval, until condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition(), Date() < deadline {
            await sleep(0.02)
        }
    }

    private func sleep(_ seconds: TimeInterval) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    // MARK: - Pasteboard

    private func snapshotPasteboard() -> [[NSPasteboard.PasteboardType: Data]] {
        (pasteboard.pasteboardItems ?? []).map { item in
            item.types.reduce(into: [:]) { $0[$1] = item.data(forType: $1) }
        }
    }

    private func restorePasteboard(_ items: [[NSPasteboard.PasteboardType: Data]]) {
        pasteboard.clearContents()
        pasteboard.writeObjects(items.map { contents in
            let item = NSPasteboardItem()
            contents.forEach { item.setData($1, forType: $0) }
            return item
        })
    }
}
