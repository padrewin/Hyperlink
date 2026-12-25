import Foundation

/// Removes parameters that only identify where a click came from.
///
/// Works on the text of the URL rather than through `URLComponents`, so everything it
/// doesn't remove stays exactly as the browser gave it.
enum LinkCleaner {
    private static let trackingPrefixes = ["utm_"]

    private static let trackingNames: Set<String> = [
        "fbclid", "gclid", "gclsrc", "dclid", "gbraid", "wbraid", "srsltid", "_gl", "_ga",
        "msclkid", "twclid", "ttclid", "yclid", "li_fat_id", "epik", "igsh", "igshid",
        "mc_cid", "mc_eid", "mkt_tok", "_hsenc", "_hsmi", "__hssc", "__hstc", "__hsfp",
        "vero_id", "oly_anon_id", "oly_enc_id", "wickedid", "_openstat", "_branch_match_id"
    ]

    /// Names that are too generic to remove everywhere.
    private static let trackingNamesByHost: [String: Set<String>] = [
        "youtube.com": ["si", "pp"],
        "youtu.be": ["si"],
        "spotify.com": ["si"],
        "x.com": ["s", "t", "ref_src", "ref_url"],
        "twitter.com": ["s", "t", "ref_src", "ref_url"]
    ]

    /// A signed URL stops working if anything in it changes.
    private static let signatureNames: Set<String> = ["signature", "x-amz-signature", "x-goog-signature"]

    static func clean(_ url: String) -> String {
        let lowercased = url.lowercased()
        guard lowercased.hasPrefix("http://") || lowercased.hasPrefix("https://") else { return url }

        let fragmentStart = url.firstIndex(of: "#") ?? url.endIndex
        guard let queryStart = url[..<fragmentStart].firstIndex(of: "?") else { return url }

        let parameters = url[url.index(after: queryStart)..<fragmentStart]
            .split(separator: "&", omittingEmptySubsequences: false)
        let names = parameters.map { $0.prefix { $0 != "=" }.lowercased() }
        guard signatureNames.isDisjoint(with: names) else { return url }

        let siteNames = trackingNames(forHostOf: url[..<queryStart])
        let kept = zip(parameters, names).filter { _, name in
            !trackingNames.contains(name)
                && !siteNames.contains(name)
                && !trackingPrefixes.contains { name.hasPrefix($0) }
        }.map(\.0)
        guard kept.count != parameters.count else { return url }

        let query = kept.isEmpty ? "" : "?" + kept.joined(separator: "&")
        return url[..<queryStart] + query + url[fragmentStart...]
    }

    private static func trackingNames(forHostOf url: Substring) -> Set<String> {
        guard let host = URL(string: String(url))?.host()?.lowercased() else { return [] }
        return trackingNamesByHost.first { host == $0.key || host.hasSuffix("." + $0.key) }?.value ?? []
    }
}
