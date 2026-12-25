import Foundation

/// The list in Privacy & Security that lets Hyperlink press keys. Apple renamed it twice.
enum AccessibilitySetting: String {
    case accessibility = "Accessibility"
    case deviceControl = "Device Control and Data Access"
    /// Here macOS no longer asks by itself: the user has to add the app to the list.
    /// "Accessibility" still exists, but only for assistive apps approved by Apple.
    case protectionOverride = "System & App Protection Override"

    static let current = AccessibilitySetting(for: ProcessInfo.processInfo.operatingSystemVersion)

    init(for version: OperatingSystemVersion) {
        switch (version.majorVersion, version.minorVersion) {
        case (...26, _): self = .accessibility
        case (27, ...2): self = .deviceControl
        default: self = .protectionOverride
        }
    }

    var name: String { rawValue }
}
