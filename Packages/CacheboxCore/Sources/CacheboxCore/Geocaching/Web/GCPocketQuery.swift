import Foundation

// The addresses below come from the public c:geo sources (Apache-2.0, github.com/cgeo/cgeo, commit
// 5c2242e7016c2c4280c8eea476c560dc06451e41 of 29.11.2026), files `GCParser.searchPocketQueries` /
// `getDownloadablePocketQueries` and `GCList.getDownloadUrl`. No code was copied; the parsing below is
// written from scratch and deliberately more tolerant than c:geo's fixed column indices.
//
// A pocket query is the user's own query on their own account, and the download link is the very one the
// website offers. It is still not a documented interface, so it sits behind the same switch as the logs.

/// One pocket query of the signed-in user, as the list on `/pocket/default.aspx` shows it.
///
/// Only queries that are already generated appear - those are the ones with a download link. A query that
/// is only defined but never ran has nothing to fetch.
public struct GCPocketQuery: Identifiable, Equatable, Hashable, Sendable {
    /// The `g` of the download address; identifies the query.
    public var guid: String
    public var name: String
    /// How many caches the query holds, as far as the page said so.
    public var cacheCount: Int?
    /// When it was generated last.
    public var generatedAt: Date?
    /// How many days the file stays downloadable (geocaching.com keeps it for seven days).
    public var daysRemaining: Int?

    public var id: String { guid }

    public init(guid: String, name: String, cacheCount: Int? = nil, generatedAt: Date? = nil,
                daysRemaining: Int? = nil) {
        self.guid = guid
        self.name = name
        self.cacheCount = cacheCount
        self.generatedAt = generatedAt
        self.daysRemaining = daysRemaining
    }

    /// A file name for the downloaded ZIP: the name of the query, stripped of anything a path cannot hold.
    public var fileName: String {
        let allowed = name.unicodeScalars.map { scalar -> Character in
            CharacterSet(charactersIn: "/\\:*?\"<>|\n\r\t").contains(scalar) ? "-" : Character(scalar)
        }
        let cleaned = String(allowed).trimmingCharacters(in: .whitespaces)
        return (cleaned.isEmpty ? "PocketQuery" : String(cleaned.prefix(80))) + ".zip"
    }
}

extension GCWebParser {
    /// The page that lists the pocket queries (c:geo `GCParser.searchPocketQueries`).
    public static func pocketQueryListURL(web: URL) -> URL {
        web.appending(path: "/pocket/default.aspx")
    }

    /// The download of one generated query (c:geo `GCList.getDownloadUrl`). `src=web` is what the website
    /// itself appends.
    public static func pocketQueryDownloadURL(guid: String, web: URL) -> URL {
        web.appending(path: "/pocket/downloadpq.ashx")
            .appending(queryItems: [URLQueryItem(name: "g", value: guid),
                                    URLQueryItem(name: "src", value: "web")])
    }

    /// Reads the table of generated pocket queries out of `/pocket/default.aspx`.
    ///
    /// c:geo takes the columns by their number (2 = link, 4 = count, 5 = date); that breaks as soon as the
    /// page gains a column. Here every row is searched for a download link, and count and date are taken
    /// from the cells behind it by their shape. A page without the table and without a single download link
    /// is a changed page and stops with `parserChanged` instead of looking like an empty account.
    public static func pocketQueries(in html: String, dateFormat: String = defaultDateFormat) throws
        -> [GCPocketQuery] {
        let table = tableSection(id: "uxOfflinePQTable", in: html)
        let section = table ?? html
        guard table != nil || section.contains("downloadpq.ashx") else {
            throw GCWebError.parserChanged("Pocket-Query-Seite")
        }
        let formatter = dateFormatter(dateFormat)
        var queries: [GCPocketQuery] = []
        var seen = Set<String>()
        for row in tableRows(in: section) {
            let cells = tableCells(in: row)
            guard let linkIndex = cells.firstIndex(where: { $0.contains("downloadpq.ashx") }),
                  let guid = firstMatch("downloadpq\\.ashx\\?(?:[^\"'>]*&(?:amp;)?)?g=([0-9a-fA-F-]+)",
                                        in: cells[linkIndex]),
                  seen.insert(guid).inserted else { continue }
            let name = plainText(cells[linkIndex])
            let rest = cells[(linkIndex + 1)...]
            var count: Int?
            var generatedAt: Date?
            var daysRemaining: Int?
            for cell in rest {
                let text = plainText(cell)
                if count == nil, let number = Int(text.replacingOccurrences(of: ",", with: "")), !text.isEmpty {
                    count = number
                    continue
                }
                guard generatedAt == nil else { continue }
                // "11/28/2026 (3)" - the date the query ran and the days the file is still kept
                if let stamp = firstMatch("(\\d{1,4}[./-]\\d{1,2}[./-]\\d{2,4})", in: text),
                   let parsed = date(stamp, formatter: formatter) {
                    generatedAt = parsed
                    daysRemaining = firstMatch("\\(\\s*(\\d+)", in: text).flatMap(Int.init)
                }
            }
            queries.append(GCPocketQuery(guid: guid, name: name.isEmpty ? guid : name, cacheCount: count,
                                         generatedAt: generatedAt, daysRemaining: daysRemaining))
        }
        return queries
    }

    // MARK: - A little HTML

    /// The `<table>` with this id, up to its first `</table>`. The tables of this page hold no nested ones.
    static func tableSection(id: String, in html: String) -> String? {
        guard let idRange = html.range(of: "id=\"\(id)\"") ?? html.range(of: "id='\(id)'") else { return nil }
        // back to the start of the tag the id belongs to
        guard let start = html[..<idRange.lowerBound].range(of: "<table", options: .backwards) else { return nil }
        let end = html.range(of: "</table", range: idRange.upperBound..<html.endIndex)?.lowerBound ?? html.endIndex
        return String(html[start.lowerBound..<end])
    }

    static func tableRows(in html: String) -> [String] {
        allGroups("<tr[^>]*>(.*?)</tr\\s*>", in: html).compactMap(\.first)
    }

    static func tableCells(in row: String) -> [String] {
        allGroups("<t[dh][^>]*>(.*?)</t[dh]\\s*>", in: row).compactMap(\.first)
    }
}
