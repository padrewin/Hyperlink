import Foundation

struct CopiedLink: Hashable {
    var url: String
    var title: String

    /// The site, as people know it.
    var host: String {
        let host = URL(string: url)?.host() ?? ""
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// `[title](url)`, escaped so that no title or address can break the link.
    var markdown: String {
        var text = title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if text.isEmpty { text = url }
        for character in ["\\", "[", "]", "<", "`"] {
            text = text.replacingOccurrences(of: character, with: "\\" + character)
        }
        let address = url
            .replacingOccurrences(of: " ", with: "%20")
            .replacingOccurrences(of: "(", with: "%28")
            .replacingOccurrences(of: ")", with: "%29")
        return "[\(text)](\(address))"
    }
}
