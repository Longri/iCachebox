import Foundation

/// Reads the pages and the JSON of geocaching.com's web pages.
///
/// Everything in here works on text that is already there, so it can be tested without a network
/// (connector document, section 10: "Unit-Tests mit synthetischen Fixtures"). The shapes follow c:geo
/// (Apache-2.0, commit 5c2242e7016c2c4280c8eea476c560dc06451e41), `GCParser` and `GCConstants`.
public enum GCWebParser {
    /// What geocaching.com uses when the account says nothing else (c:geo `DEFAULT_GC_DATE`).
    public static let defaultDateFormat = "MM/dd/yyyy"

    /// How many logs the logbook is asked for at once (c:geo `NUMBER_OF_LOGS`). Not a known server limit.
    public static let logsPerRequest = 35

    // MARK: - Session

    /// The answer is a JavaScript file that sets one object; the JSON sits between the first `{` and the
    /// last `;` (c:geo `GCLogin.parseServerParams`).
    public static func serverParameters(_ javascript: String) -> GCWebUser? {
        guard let start = javascript.firstIndex(of: "{"), let end = javascript.lastIndex(of: ";"),
              start < end else { return nil }
        let json = String(javascript[start..<end])
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let info = object["user:info"] as? [String: Any] else { return nil }
        return GCWebUser(username: info["username"] as? String ?? "",
                         referenceCode: info["referenceCode"] as? String ?? "",
                         userType: info["userType"] as? String ?? "",
                         isLoggedIn: info["isLoggedIn"] as? Bool ?? false,
                         dateFormat: info["dateFormat"] as? String ?? "",
                         avatarURL: info["avatarUrl"] as? String ?? "")
    }

    /// Whether an address is the sign-in page. Being sent there means the session is spent.
    public static func isSignInURL(_ url: URL) -> Bool {
        let path = url.path(percentEncoded: false).lowercased()
        return path.hasPrefix("/account/signin") || path.hasPrefix("/account/login")
    }

    /// geocaching.com answers an expired session with the sign-in page and status 200.
    public static func isSignInPage(_ data: Data) -> Bool {
        guard data.count < 2_000_000, let text = String(data: data, encoding: .utf8) else { return false }
        let lowered = text.lowercased()
        return lowered.contains("id=\"signin-form\"") || lowered.contains("/account/signin?returnurl")
            || (lowered.contains("<form") && lowered.contains("name=\"signinform\""))
    }

    // MARK: - Cache page

    /// The token the logbook wants, out of the cache page (c:geo `PATTERN_USERTOKEN`).
    public static func userToken(in html: String) -> String? {
        firstMatch("userToken\\s*=\\s*'([^']+)'", in: html)
    }

    /// Address of the cache page.
    ///
    /// Without `decrypt=y`, which c:geo appends: that parameter sends a signed-in visitor in a circle -
    /// the page renders, answers 302 to its own address and expects the preference to stick (the real
    /// session on the device went round five times and gave up). It is of no use here anyway, because the
    /// hint comes from the GPX file and iCacheBox decodes it itself (`ROT13.swift`); of this page only the
    /// `userToken`, the listing images and the gallery count are read.
    public static func cachePageURL(code: String, web: URL) -> URL {
        web.appending(path: "/geocache/\(code)")
    }

    /// The gallery of the cache: its guid and how many images it holds (c:geo `PATTERN_GALLERY_COUNT`).
    public static func gallery(in html: String) -> (guid: String, count: Int)? {
        guard let groups = groups("/seek/gallery\\.aspx\\?guid=([0-9a-fA-F-]+)[^(]*\\((\\d+)\\)", in: html),
              groups.count == 2 else { return nil }
        return (groups[0], Int(groups[1]) ?? 0)
    }

    /// The guid of a cache out of an address stored with it (older GPX files write
    /// `cache_details.aspx?guid=…` into `<url>`).
    public static func guid(inURL url: String) -> String? {
        firstMatch("[?&]guid=([0-9a-fA-F-]+)", in: url)
    }

    /// Which hosts a cache image may come from. Normally geocaching.com's two image hosts; against a test
    /// server of one's own it is that server.
    public static func imageHostPattern(for imageCDN: URL) -> String {
        let host = imageCDN.host() ?? ""
        guard !host.hasSuffix("geocaching.com") else { return "img(?:cdn)?\\.geocaching\\.com" }
        let port = imageCDN.port.map { ":\($0)" } ?? ""
        return NSRegularExpression.escapedPattern(for: host + port)
    }

    /// The images of the listing itself (Cachebox: spoiler) out of the cache page.
    ///
    /// Deliberately more tolerant than c:geo's `PATTERN_SPOILER_IMAGE`, which expects the old list markup:
    /// every link to a full-size cache image counts, its link text is the title. Log images
    /// (`/cache/log/…`) are left out - those come from the logbook with their log.
    public static func spoilerImages(in html: String, cacheCode: String,
                                     imageHost: String = "img(?:cdn)?\\.geocaching\\.com") -> [CacheImage] {
        // The link text is the title. As in c:geo, a `data-title` holding its own markup is skipped first -
        // its `>` would otherwise end the tag for the regular expression.
        let pattern = "<a[^>]*?\\shref=[\"'](https?://\(imageHost)/cache/(?!log/)[^\"'.]+"
            + "\\.(?:jpg|jpeg|png|gif|bmp|JPG|JPEG|PNG|GIF|BMP))[\"'][^>]*>(?:[^>]*</strong>[^>]+>)?(.*?)</a>"
        var images: [CacheImage] = []
        var seen = Set<String>()
        for match in allGroups(pattern, in: html) where match.count == 2 {
            let url = match[0]
            guard seen.insert(url).inserted else { continue }
            let title = plainText(match[1])
            images.append(CacheImage(id: url, cacheCode: cacheCode, kind: .spoiler, url: url,
                                     title: title.isEmpty ? "Spoiler \(images.count + 1)" : title,
                                     sortIndex: images.count))
        }
        return images
    }

    // MARK: - Logbook

    /// Address of the logbook (c:geo `GCParser.getLogs`): `decrypt=false` keeps encrypted logs encrypted,
    /// as they are meant to be.
    public static func logbookURL(token: String, take: Int = logsPerRequest, from index: Int = 1, web: URL) -> URL {
        web.appending(path: "/seek/geocache.logbook").appending(queryItems: [
            URLQueryItem(name: "tkn", value: token),
            URLQueryItem(name: "idx", value: String(index)),
            URLQueryItem(name: "num", value: String(take)),
            URLQueryItem(name: "decrypt", value: "false"),
        ])
    }

    /// What one call of the logbook gave.
    public struct Logbook: Equatable, Sendable {
        public var logs: [CacheLog]
        public var images: [CacheImage]

        public init(logs: [CacheLog] = [], images: [CacheImage] = []) {
            self.logs = logs
            self.images = images
        }
    }

    /// Reads the logbook JSON. A single unreadable entry is skipped; a wrong shape of the whole answer
    /// stops with `parserChanged` so that nothing half-read is stored.
    public static func logbook(_ data: Data, cacheCode: String, dateFormat: String,
                               imageCDN: URL) throws -> Logbook {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GCWebError.parserChanged("Logbuch ist kein JSON")
        }
        let status = object["status"] as? String ?? ""
        guard status == "success" else { throw GCWebError.parserChanged("Logbuch meldet „\(status)“") }
        guard let entries = object["data"] as? [[String: Any]] else {
            throw GCWebError.parserChanged("Logbuch ohne „data“")
        }
        let formatter = dateFormatter(dateFormat)
        var logs: [CacheLog] = []
        var images: [CacheImage] = []
        for entry in entries {
            guard let id = logID(entry["LogID"]) else { continue }
            let latLon = entry["LatLonString"] as? String ?? ""
            let body = removingControlCharacters(entry["LogText"] as? String ?? "")
            // Coordinates of a log have no place of their own in the model yet, so they go in front of the
            // text as c:geo does it.
            let text = latLon.isEmpty ? body : latLon + "\n\n" + body
            let visited = (entry["Visited"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let log = CacheLog(id: id, cacheCode: cacheCode,
                               date: date(visited, formatter: formatter),
                               type: LogType(gpxName: entry["LogType"] as? String ?? ""),
                               finder: removingControlCharacters(entry["UserName"] as? String ?? ""),
                               text: text,
                               findCount: entry["GeocacheFindCount"] as? Int,
                               usedFavoritePoint: entry["FavoritePointUsed"] as? Bool ?? false)
            logs.append(log)
            for (index, item) in ((entry["Images"] as? [[String: Any]]) ?? []).enumerated() {
                guard let fileName = item["FileName"] as? String, !fileName.isEmpty else { continue }
                let guid = item["ImageGuid"] as? String ?? ""
                let url = imageCDN.appending(path: "/cache/log/large/\(fileName)").absoluteString
                var detail = item["Descr"] as? String ?? ""
                // the server puts its own copyright line in where there is no description
                if detail.contains("Geocaching®") && detail.count < 60 { detail = "" }
                images.append(CacheImage(id: guid.isEmpty ? url : guid, cacheCode: cacheCode, logID: id,
                                         kind: .log, url: url,
                                         title: removingControlCharacters(item["Name"] as? String ?? ""),
                                         detail: detail, sortIndex: index))
            }
        }
        return Logbook(logs: logs, images: images)
    }

    /// The same id a GPX file writes into `<groundspeak:log id="…">`, so that a log from the web and the
    /// same log from an import are one row and not two.
    static func logID(_ value: Any?) -> String? {
        if let number = value as? Int { return String(number) }
        if let number = value as? Int64 { return String(number) }
        if let number = value as? NSNumber { return String(number.int64Value) }
        if let text = value as? String, !text.isEmpty { return text }
        return nil
    }

    /// The account's own date format first; the usual ones after it, so that a changed setting does not
    /// make every date disappear.
    static func date(_ text: String, formatter: DateFormatter) -> Date? {
        guard !text.isEmpty else { return nil }
        if let date = formatter.date(from: text) { return date }
        for format in ["MM/dd/yyyy", "dd/MM/yyyy", "yyyy-MM-dd", "dd.MM.yyyy", "dd MMM yy", "MMM/dd/yyyy"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    static func dateFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = format.isEmpty ? defaultDateFormat : format
        return formatter
    }

    static func removingControlCharacters(_ text: String) -> String {
        String(text.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) || $0 == "\n" || $0 == "\t" })
    }

    /// Link text without its tags and with the usual entities resolved.
    static func plainText(_ html: String) -> String {
        var text = html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        text = numericEntities(in: text)
        for (entity, character) in [("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""),
                                    ("&apos;", "'"), ("&nbsp;", " ")] {
            text = text.replacingOccurrences(of: entity, with: character)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// `&#8211;` and `&#x2013;` become the character they mean - the pocket query names are full of them.
    static func numericEntities(in text: String) -> String {
        guard text.contains("&#") else { return text }
        var result = text
        for match in allGroups("&#(x?)([0-9a-fA-F]{1,6});", in: text) where match.count == 2 {
            let value = match[0].isEmpty ? UInt32(match[1]) : UInt32(match[1], radix: 16)
            guard let value, let scalar = Unicode.Scalar(value) else { continue }
            result = result.replacingOccurrences(of: "&#\(match[0])\(match[1]);", with: String(Character(scalar)))
        }
        return result
    }

    // MARK: - Regular expressions

    private static func regex(_ pattern: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators])
    }

    static func firstMatch(_ pattern: String, in text: String) -> String? {
        groups(pattern, in: text)?.first
    }

    /// The capture groups of the first match.
    static func groups(_ pattern: String, in text: String) -> [String]? {
        guard let regex = regex(pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<match.numberOfRanges).compactMap { index in
            Range(match.range(at: index), in: text).map { String(text[$0]) }
        }
    }

    /// The capture groups of every match.
    static func allGroups(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = regex(pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (1..<match.numberOfRanges).compactMap { index in
                Range(match.range(at: index), in: text).map { String(text[$0]) }
            }
        }
    }
}
