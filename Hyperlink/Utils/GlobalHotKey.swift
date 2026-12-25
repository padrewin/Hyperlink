import Carbon
import Cocoa

/// A system-wide shortcut. Unlike an `NSEvent` monitor, it keeps the key press from also
/// reaching the frontmost app (⇧⌘C opens the Inspector in Firefox, for example), and the
/// app never sees any other key the user types.
final class GlobalHotKey {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let onPress: () -> Void

    init(onPress: @escaping () -> Void) {
        self.onPress = onPress
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), { _, _, userData in
            guard let userData else { return OSStatus(eventNotHandledErr) }
            Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue().onPress()
            return noErr
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    deinit {
        unregister()
        if let handler { RemoveEventHandler(handler) }
    }

    var isRegistered: Bool { hotKey != nil }

    func register(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) {
        unregister()
        guard Self.isValid(keyCode: keyCode, modifiers: modifiers) else {
            print("Shortcut needs ⌘, ⌥, ⌃ or ⇧")
            return
        }
        let id = EventHotKeyID(signature: OSType(0x48_4C_4E_4B), id: 1) // "HLNK"
        let status = RegisterEventHotKey(UInt32(keyCode), Self.carbonModifiers(modifiers), id,
                                         GetEventDispatcherTarget(), 0, &hotKey)
        if status != noErr { print("Could not register the shortcut: \(status)") }
    }

    func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
    }

    /// Without this check a plain letter could be registered, and stop working everywhere else.
    static func isValid(keyCode: UInt16, modifiers: NSEvent.ModifierFlags) -> Bool {
        carbonModifiers(modifiers) != 0 || functionKeys.contains(Int(keyCode))
    }

    private static let functionKeys: Set<Int> = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20
    ]

    private static func carbonModifiers(_ flags: NSEvent.ModifierFlags) -> UInt32 {
        var result = 0
        if flags.contains(.command) { result |= cmdKey }
        if flags.contains(.shift) { result |= shiftKey }
        if flags.contains(.option) { result |= optionKey }
        if flags.contains(.control) { result |= controlKey }
        return UInt32(result)
    }
}
