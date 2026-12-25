import XCTest

final class AccessibilitySettingTests: XCTestCase {
    func testNameByVersion() {
        let expected: [(Int, Int, AccessibilitySetting)] = [
            (15, 0, .accessibility), (26, 5, .accessibility), (27, 0, .deviceControl), (27, 2, .deviceControl),
            (27, 3, .protectionOverride), (27, 10, .protectionOverride), (28, 0, .protectionOverride)
        ]
        for (major, minor, setting) in expected {
            let version = OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 1)
            XCTAssertEqual(AccessibilitySetting(for: version), setting, "\(major).\(minor)")
        }
    }
}
