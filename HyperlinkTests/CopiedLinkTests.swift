import XCTest

final class CopiedLinkTests: XCTestCase {
    private func markdown(_ title: String, _ url: String = "https://a.com") -> String {
        CopiedLink(url: url, title: title).markdown
    }

    func testMarkdown() {
        XCTAssertEqual(markdown("Title"), "[Title](https://a.com)")
        XCTAssertEqual(markdown("  Two\n lines "), "[Two lines](https://a.com)")
        XCTAssertEqual(markdown(""), "[https://a.com](https://a.com)")
    }

    func testMarkdownCannotBeBroken() {
        XCTAssertEqual(markdown("[a] `b` <c> \\"), "[\\[a\\] \\`b\\` \\<c> \\\\](https://a.com)")
        XCTAssertEqual(markdown("T", "https://a.com/x_(y) z"), "[T](https://a.com/x_%28y%29%20z)")
    }

    func testHost() {
        XCTAssertEqual(CopiedLink(url: "https://www.example.com/a", title: "").host, "example.com")
        XCTAssertEqual(CopiedLink(url: "https://docs.example.com:8080/a", title: "").host, "docs.example.com")
        XCTAssertEqual(CopiedLink(url: "about:blank", title: "").host, "")
    }
}
