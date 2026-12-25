import XCTest

final class LinkCleanerTests: XCTestCase {
    private func check(_ url: String, _ expected: String, line: UInt = #line) {
        XCTAssertEqual(LinkCleaner.clean(url), expected, line: line)
    }

    func testRemovesTrackingParameters() {
        check("https://a.com/?utm_source=x&utm_medium=y", "https://a.com/")
        check("https://a.com/p?id=1&fbclid=abc&page=2", "https://a.com/p?id=1&page=2")
        check("https://a.com/p?UTM_Source=x&id=1", "https://a.com/p?id=1")
        check("https://a.com/p?gclid", "https://a.com/p")
    }

    func testKeepsEverythingElseExactly() {
        for url in ["https://a.com/p?q=a+b%20c&empty=&&x", "https://a.com/p?", "https://a.com/#utm_source=x",
                    "https://a.com/p?q=utm_source", "about:blank", "file:///a?utm_source=x", ""] {
            check(url, url)
        }
        check("https://a.com/p?q=a+b%2F&utm_id=1&x=ș#part?utm_id=2", "https://a.com/p?q=a+b%2F&x=ș#part?utm_id=2")
    }

    func testGenericNamesOnlyOnTheirSites() {
        check("https://youtu.be/abc?si=x&t=10", "https://youtu.be/abc?t=10")
        check("https://www.youtube.com/watch?v=abc&pp=x", "https://www.youtube.com/watch?v=abc")
        check("https://x.com/a/status/1?s=20&t=y", "https://x.com/a/status/1")
        for url in ["https://a.com/?s=search&t=1&si=2", "https://netflix.com/?s=1", "https://notyoutube.com/?si=1"] {
            check(url, url)
        }
    }

    func testLeavesSignedLinksAlone() {
        let url = "https://s3.amazonaws.com/f?utm_source=x&X-Amz-Signature=abc"
        check(url, url)
    }
}
