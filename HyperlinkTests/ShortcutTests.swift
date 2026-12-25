import Carbon
import XCTest

final class ShortcutTests: XCTestCase {
    func testDefaults() {
        XCTAssertEqual(Shortcut.defaultCopyURL.displayString, "⇧⌘C")
        XCTAssertEqual(Shortcut.defaultCopyMarkdown.displayString, "⌥⇧⌘C")
    }

    func testCapsLockIsIgnored() {
        XCTAssertEqual(Shortcut(keyCode: 8, modifiers: [.command, .shift, .capsLock]), .defaultCopyURL)
    }

    func testAPlainLetterIsNotValid() {
        XCTAssertFalse(Shortcut(keyCode: UInt16(kVK_ANSI_C), modifiers: []).isValid)
        XCTAssertTrue(Shortcut(keyCode: UInt16(kVK_F5), modifiers: []).isValid)
    }
}
