import SwiftUI
import Cocoa
import Carbon

// Add extensions and helpers here
extension NSEvent {
    // Handle key event monitoring
    static func addLocalMonitor() -> Any {
        return NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            // Post notification for the key event
            NotificationCenter.default.post(name: Notification.Name("KeyEventReceived"), object: event)
            return event
        }!
    }
}

// Key event monitor class
class KeyEventMonitor {
    private var localMonitor: Any?
    
    init() {
        start()
    }
    
    func start() {
        if localMonitor == nil {
            localMonitor = NSEvent.addLocalMonitor()
        }
    }
    
    func stop() {
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
    }
    
    deinit {
        stop()
    }
}
