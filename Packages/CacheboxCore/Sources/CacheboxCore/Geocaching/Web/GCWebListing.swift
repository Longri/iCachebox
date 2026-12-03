import Foundation

/// Reads the listing of a cache out of its own page: description, hint and waypoints.
///
/// A cache from the search (`GCWebSearch`) has none of these - the search answers with the overview only.
/// They stand on the cache page, and `GCWebProvider.fetch` fetches that page anyway for the `userToken` and
/// the listing images, so reading them costs no further request.
///
/// c:geo reads the same page (`GCParser.parseCacheFromText`, Apache-2.0, commit
/// 5c2242e7016c2c4280c8eea476c560dc06451e41) with regular expressions over the whole text; no code is taken
/// from there. Here each element is looked up by its id and read with its nesting counted, because a
/// description holds `<div>`s and `<span>`s of its own, and the waypoint table is read by the shape of its
/// cells rather than by their position (as with the pocket queries in `GCPocketQuery.swift`).
extension GCWebParser {
    /// What the cache page holds beyond logs and images.
    public struct Listing: Equatable, Sendable {
        public var shortDescription: String
        public var longDescription: String
        /// Already decoded: the page carries the hint ROT13-encoded (`rot13KeepingBracketed`).
        public var hint: String
        public var waypoints: [Waypoint]

        public init(shortDescription: String = "", longDescription: String = "", hint: String = "",
                    waypoints: [Waypoint] = []) {
            self.shortDescription = shortDescription
            self.longDescription = longDescription
            self.hint = hint
            self.waypoints = waypoints
        }

        /// Nothing came off the page. Then nothing is written either, so that a changed page cannot empty a
        /// listing that is already there.
        public var isEmpty: Bool {
            shortDescription.isEmpty && longDescription.isEmpty && hint.isEmpty && waypoints.isEmpty
        }
    }

    /// Reads description, hint and waypoints out of the cache page. Never throws: what is not found stays
    /// empty, because a single missing piece must not cost the caller its logs.
    public static func listing(in html: String, cacheCode: String) -> Listing {
        Listing(shortDescription: element(id: "ctl00_ContentBody_ShortDescription", in: html) ?? "",
                longDescription: element(id: "ctl00_ContentBody_LongDescription", in: html) ?? "",
                hint: hint(in: html),
                waypoints: waypoints(in: html, cacheCode: cacheCode))
    }

    /// The hint, decoded. The page shows it encoded as long as the address carries no `decrypt=y` - and it
    /// must not carry one, see `cachePageURL`.
    static func hint(in html: String) -> String {
        guard let inner = element(id: "div_hint", in: html) else { return "" }
        let text = plainText(inner.replacingOccurrences(of: "<br[^>]*>", with: "\n",
                                                        options: [.regularExpression, .caseInsensitive]))
        return text.isEmpty ? "" : rot13KeepingBracketed(text)
    }

    // MARK: - Waypoints

    static func waypoints(in html: String, cacheCode: String) -> [Waypoint] {
        guard let table = element(id: "ctl00_ContentBody_Waypoints", in: html) else { return [] }
        // "GCB119" -> "B119": a waypoint's lookup code is two characters plus this, as in Cachebox
        // `createFreeGcCode` and in the GPX files.
        let suffix = cacheCode.count > 2 ? String(cacheCode.dropFirst(2)).uppercased() : cacheCode.uppercased()
        var waypoints: [Waypoint] = []
        for row in allGroups("<tr[^>]*>(.*?)</tr>", in: table).compactMap(\.first) {
            let cells = allGroups("<td[^>]*>(.*?)</td>", in: row).compactMap(\.first)
            guard !cells.isEmpty else { continue }
            guard let icon = typeIcon(in: row) else {
                // A row without a type icon carries the note of the row above it.
                if !waypoints.isEmpty,
                   let note = cells.map({ plainText($0) }).max(by: { $0.count < $1.count }), note.count > 1 {
                    waypoints[waypoints.count - 1].comment = note
                }
                continue
            }
            var prefix = ""
            var code = ""
            var coordinate: Coordinate?
            var texts: [String] = []
            for cell in cells {
                let text = plainText(cell)
                if text.isEmpty { continue }
                if text.count == suffix.count + 2, text.uppercased().hasSuffix(suffix) {
                    code = text.uppercased()
                } else if text.count <= 2, text.allSatisfy({ $0.isLetter || $0.isNumber }) {
                    prefix = text.uppercased()
                } else if coordinate == nil, let parsed = Coordinate(parsing: text) {
                    coordinate = parsed
                } else {
                    texts.append(text)
                }
            }
            if code.isEmpty, !prefix.isEmpty { code = prefix + suffix }
            guard !code.isEmpty else { continue }
            let name = texts.max(by: { $0.count < $1.count }) ?? code
            waypoints.append(Waypoint(code: code, cacheCode: cacheCode, title: name,
                                      type: waypointType(icon: icon.file, name: icon.alt),
                                      coordinate: coordinate))
        }
        return waypoints
    }

    /// The waypoint symbol of a table row: the file name of the icon and its `alt` text.
    private static func typeIcon(in row: String) -> (file: String, alt: String)? {
        guard row.lowercased().contains("wpttypes"),
              let file = firstMatch("wpttypes/(?:sm/)?([A-Za-z0-9_-]+)\\.[A-Za-z]+", in: row) else { return nil }
        let alt = firstMatch("<img[^>]*\\salt=[\"']([^\"']*)[\"']", in: row) ?? ""
        return (file, plainText(alt))
    }

    /// The `alt` text of the icon is the English name of the type, the same one the GPX file writes. Only if
    /// it says nothing does the icon's file name decide.
    static func waypointType(icon: String, name: String) -> WaypointType {
        let fromName = WaypointType(gpxName: name)
        if fromName != .other { return fromName }
        switch icon.lowercased() {
        case "pkg": return .parking
        case "stage": return .stage
        case "puzzle": return .question
        case "flag": return .final
        case "trailhead": return .trailhead
        case "waypoint": return .reference
        default: return .other
        }
    }

    // MARK: - Elements

    /// The content of the element carrying this id, with its own nesting counted.
    ///
    /// A regular expression up to the next `</span>` - the way c:geo reads the description - stops at the
    /// first nested one; a listing full of `<span>`s would then arrive cut off.
    static func element(id: String, in html: String) -> String? {
        guard let attribute = ["\"", "'"].lazy.compactMap({ html.range(of: "id=\($0)\(id)\($0)") }).first,
              let open = html[..<attribute.lowerBound].lastIndex(of: "<") else { return nil }
        let name = String(html[html.index(after: open)...].prefix { $0.isLetter || $0.isNumber })
        guard !name.isEmpty, let tagEnd = html[attribute.upperBound...].firstIndex(of: ">") else { return nil }
        let start = html.index(after: tagEnd)
        guard html[html.index(before: tagEnd)] != "/" else { return "" }        // <div id="x" />

        let openTag = "<" + name
        let closeTag = "</" + name
        var depth = 1
        var cursor = start
        while cursor < html.endIndex {
            let next = html.range(of: openTag, options: .caseInsensitive, range: cursor..<html.endIndex)
            let close = html.range(of: closeTag, options: .caseInsensitive, range: cursor..<html.endIndex)
            guard let close else { return nil }
            if let next, next.lowerBound < close.lowerBound {
                // "<div" must not match "<division"
                if endsTagName(html, at: next.upperBound) { depth += 1 }
                cursor = next.upperBound
                continue
            }
            guard endsTagName(html, at: close.upperBound) else {       // nor "</div" a "</division>"
                cursor = close.upperBound
                continue
            }
            depth -= 1
            if depth == 0 { return String(html[start..<close.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines) }
            cursor = close.upperBound
        }
        return nil
    }

    private static func endsTagName(_ html: String, at index: String.Index) -> Bool {
        guard index < html.endIndex else { return false }
        return html[index].isWhitespace || html[index] == ">" || html[index] == "/"
    }
}
