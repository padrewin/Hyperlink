import Cocoa

struct Browser: Identifiable, Hashable {
    /// Also what is saved in the settings, so it must not change.
    let name: String
    let bundleID: String

    var id: String { bundleID }

    /// Firefox-based browsers don't expose their tabs to AppleScript.
    var usesKeystrokes: Bool { name == "Firefox" || name == "Zen" }

    var applicationURL: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) }

    static let all = [
        Browser(name: "Safari", bundleID: "com.apple.Safari"),
        Browser(name: "Chrome", bundleID: "com.google.Chrome"),
        Browser(name: "Arc", bundleID: "company.thebrowser.Browser"),
        Browser(name: "Edge", bundleID: "com.microsoft.edgemac"),
        Browser(name: "Brave", bundleID: "com.brave.Browser"),
        Browser(name: "Firefox", bundleID: "org.mozilla.firefox"),
        Browser(name: "Opera", bundleID: "com.operasoftware.Opera"),
        Browser(name: "Vivaldi", bundleID: "com.vivaldi.Vivaldi"),
        Browser(name: "Zen", bundleID: "app.zen-browser.zen"),
        Browser(name: "SigmaOS", bundleID: "com.sigmaos.sigmaos.macos"),
        Browser(name: "Dia", bundleID: "company.thebrowser.dia")
    ]
}
