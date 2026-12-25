import Carbon
import Cocoa

/// A system-wide shortcut. Unlike an `NSEvent` monitor, it keeps the key press from also
/// reaching the frontmost app (⇧⌘C opens the Inspector in Firefox, for example), and the
/// app never sees any other key the user types.
final class GlobalHotKey {
    private let id: UInt32
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let onPress: () -> Void

    /// `id` must be different for each shortcut.
    init(id: UInt32, onPress: @escaping () -> Void) {
        self.id = id
        self.onPress = onPress
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, userData in
            guard let userData else { return OSStatus(eventNotHandledErr) }
            let this = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
            // Every handler gets the presses of every shortcut.
            var pressed = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed)
            guard pressed.id == this.id else { return OSStatus(eventNotHandledErr) }
            this.onPress()
            return noErr
        }, 1, &eventType, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    deinit {
        unregister()
        if let handler { RemoveEventHandler(handler) }
    }

    func register(_ shortcut: Shortcut) {
        unregister()
        guard shortcut.isValid else {
            print("Shortcut needs ⌘, ⌥, ⌃ or ⇧")
            return
        }
        let hotKeyID = EventHotKeyID(signature: OSType(0x48_4C_4E_4B), id: id) // "HLNK"
        let status = RegisterEventHotKey(UInt32(shortcut.keyCode), shortcut.carbonModifiers, hotKeyID,
                                         GetEventDispatcherTarget(), 0, &hotKey)
        if status != noErr { print("Could not register \(shortcut.displayString): \(status)") }
    }

    func unregister() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
    }
}
