import Foundation

/// Reads the head of a cache page: everything about the cache itself that the listing text does not hold -
/// favourite points, state, type, size, D/T, owner, the date it was hidden, the coordinates, whether the
/// user has found it and their personal note.
///
/// Not taken from the page: the trackables in the cache (the app does not show them yet and the page gives
/// them with a guid instead of their TB code), the attributes (they come with every GPX and with the
/// search, and the page names them only by their icon) and whether the user has spent a favourite point on
/// this cache - the favourite mark of a list is the user's own and must not be overwritten from outside.
///
/// This is what "Favoritenpunkte nachladen" is really after. Without an API key there is no batch call for
/// a set of GC codes (c:geo has none either), so the only source for a cache that is already in a list is
/// its own page - and that page is read once, for everything on it, so that no second pass is needed later
/// for the hint, the waypoints or the state.
///
/// The marks are the element ids and file names of geocaching.com, taken from c:geo's `GCConstants`
/// (Apache-2.0, commit 5c2242e7016c2c4280c8eea476c560dc06451e41); no code is copied. Ids are used rather
/// than the visible words, because the page comes in the language of the account.
///
/// Every field is optional on purpose: what the page did not give is not written, so a changed page can
/// never empty what is stored (`apply(to:)`).
extension GCWebParser {
    public struct Overview: Equatable, Sendable {
        public var name: String?
        public var type: CacheType?
        public var container: ContainerSize?
        public var difficulty: Double?
        public var terrain: Double?
        public var owner: String?
        public var hidden: Date?
        public var favoritePoints: Int?
        public var isAvailable: Bool?
        public var isArchived: Bool?
        public var isFound: Bool?
        public var coordinate: Coordinate?
        /// Set when the user has moved the cache on geocaching.com ("corrected coordinates").
        public var correctedCoordinate: Coordinate?
        /// The note the user keeps on geocaching.com. Only written into a cache that has none here.
        public var personalNote: String?

        public init() {}

        /// Nothing at all came off the page - then it was not a cache page, and nothing is written.
        public var isEmpty: Bool { self == Overview() }

        /// Puts what was read onto a cache of the list. A field the page did not hold stays as it is.
        ///
        /// Kept on purpose: the user's note (only an empty one takes the note from geocaching.com), the
        /// favourite mark, the corrected coordinates set here (only geocaching.com's own correction
        /// replaces them) and a cache already marked as found.
        public func apply(to cache: inout Geocache) {
            if let name, !name.isEmpty { cache.name = name }
            if let type { cache.type = type }
            if let container { cache.container = container }
            if let difficulty { cache.difficulty = difficulty }
            if let terrain { cache.terrain = terrain }
            if let owner, !owner.isEmpty {
                cache.owner = owner
                if cache.placedBy.isEmpty { cache.placedBy = owner }
            }
            if let hidden { cache.hidden = hidden }
            if let favoritePoints { cache.favoritePoints = favoritePoints }
            if let isAvailable { cache.isAvailable = isAvailable }
            if let isArchived { cache.isArchived = isArchived }
            if let isFound { cache.isFound = cache.isFound || isFound }
            if let coordinate, coordinate.isValid { cache.coordinate = coordinate }
            if let correctedCoordinate, correctedCoordinate.isValid {
                cache.correctedCoordinate = correctedCoordinate
            }
            if let personalNote, !personalNote.isEmpty,
               cache.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                cache.note = personalNote
            }
        }

        /// What `apply(to:)` would change about this cache, in the words of the message afterwards.
        public func changes(against cache: Geocache) -> [String] {
            var changes: [String] = []
            if let favoritePoints, favoritePoints != cache.favoritePoints {
                changes.append("Favoritenpunkte \(favoritePoints)")
            }
            let available = isAvailable ?? cache.isAvailable
            let archived = isArchived ?? cache.isArchived
            if archived != cache.isArchived {
                changes.append(archived ? "archiviert" : "nicht mehr archiviert")
            } else if available != cache.isAvailable {
                changes.append(available ? "wieder verfügbar" : "deaktiviert")
            }
            if let isFound, isFound, !cache.isFound { changes.append("gefunden") }
            return changes
        }
    }

    /// Reads the head of the cache page. Never throws: a piece that is not there stays `nil`.
    public static func overview(in html: String, dateFormat: String = defaultDateFormat) -> Overview {
        var overview = Overview()
        overview.name = element(id: "ctl00_ContentBody_CacheName", in: html).map(plainText)
        if let id = firstMatch("cache-types\\.svg#icon-(\\d+)", in: html).flatMap({ Int($0) }) {
            overview.type = CacheType(groundspeakID: id)
        }
        if let file = firstMatch("/icons/container/([a-z_]+)\\.", in: html) {
            overview.container = containerSize(iconName: file)
        }
        overview.difficulty = stars(spanID: "ctl00_ContentBody_uxLegendScale", in: html)
        overview.terrain = stars(spanID: "ctl00_ContentBody_Localize\\d+", in: html)
        if let line = element(id: "ctl00_ContentBody_mcd1", in: html) {
            overview.owner = firstMatch("<a[^>]*>(.*?)</a>", in: line).map(plainText)
        }
        if let line = element(id: "ctl00_ContentBody_mcd2", in: html) {
            let text = plainText(line)
            let value = text.contains(":") ? String(text.split(separator: ":", maxSplits: 1).last ?? "") : text
            overview.hidden = date(value.trimmingCharacters(in: .whitespaces),
                                   formatter: dateFormatter(dateFormat))
        }
        overview.favoritePoints = favoritePoints(in: html)
        // The page says it is disabled or archived by showing the message box; both are ids, not words.
        let disabled = html.contains("id=\"ctl00_ContentBody_uxDisabledMessageBody\"")
        let archived = html.contains("id=\"ctl00_ContentBody_archivedMessage\"")
            || html.contains("id=\"ctl00_ContentBody_lockedMessage\"")
        if html.contains("id=\"cacheDetails\"") || html.contains("ctl00_ContentBody_CacheName") {
            overview.isArchived = archived
            overview.isAvailable = !disabled && !archived
        }
        if let type = firstMatch("logtypes/48/(\\d+)\\.png\"\\s+id=\"ctl00_ContentBody_GeoNav_logTypeImage\"",
                                 in: html).flatMap({ Int($0) }) {
            overview.isFound = [2, 10, 11].contains(type)        // found it, attended, webcam photo taken
        }
        coordinates(in: html, into: &overview)
        overview.personalNote = personalNote(in: html)
        return overview
    }

    /// The number in `<span class="favorite-value">`.
    ///
    /// geocaching.com puts zero-width spaces around it, sometimes as the character itself and sometimes as
    /// `&#8203;` - and a thousands separator inside bigger numbers. So the span is read as text first
    /// (which resolves the entities) and then every digit of it makes the number; a pattern of digits with
    /// non-digits around them, as c:geo uses it, would find "8203" in the entity instead.
    static func favoritePoints(in html: String) -> Int? {
        guard let inner = firstMatch("<span class=\"favorite-value\">(.*?)</span>", in: html) else { return nil }
        let digits = plainText(inner).filter(\.isNumber)
        return digits.isEmpty ? nil : Int(digits)
    }

    /// `uxLatLon` holds what the page shows: the user's own correction when there is one, and then the
    /// original stands in the JSON beside it (c:geo `PATTERN_LATLON_ORIG`).
    private static func coordinates(in html: String, into overview: inout Overview) {
        guard let shown = element(id: "uxLatLon", in: html).map(plainText),
              let coordinate = Coordinate(parsing: shown) else { return }
        if let original = firstMatch("\\{\"isUserDefined\":true[^}]+?\"oldLatLngDisplay\":\"([^\"]+)\"",
                                     in: html).flatMap({ Coordinate(parsing: $0) }) {
            overview.coordinate = original
            overview.correctedCoordinate = coordinate
        } else {
            overview.coordinate = coordinate
        }
    }

    /// The note the user keeps on geocaching.com, from either of the two shapes the page uses.
    private static func personalNote(in html: String) -> String? {
        if let attribute = firstMatch("<div id=\"personal-cache-note-root\"[^>]*data-note=\"([^\"]*)\"",
                                      in: html), !attribute.isEmpty {
            return plainText(attribute.replacingOccurrences(of: "&#xD;", with: "")
                .replacingOccurrences(of: "&#xA;", with: "\n"))
        }
        guard let note = element(id: "srOnlyCacheNote", in: html) else { return nil }
        let text = plainText(note.replacingOccurrences(of: "<br[^>]*>", with: "\n",
                                                       options: [.regularExpression, .caseInsensitive]))
        return text.isEmpty ? nil : text
    }

    /// `…/stars/stars3_5.gif` behind the span with this id: 3.5.
    private static func stars(spanID: String, in html: String) -> Double? {
        let pattern = "<span id=\"\(spanID)\"[^>]*>.*?/stars/stars([0-9_]+)\\.gif"
        guard let value = firstMatch(pattern, in: html) else { return nil }
        return Double(value.replacingOccurrences(of: "_", with: "."))
    }

    /// The file name of the container icon (`/icons/container/micro.gif`).
    static func containerSize(iconName: String) -> ContainerSize {
        switch iconName.lowercased() {
        case "micro": .micro
        case "small": .small
        case "regular": .regular
        case "large": .large
        case "virtual": .virtual
        case "other": .other
        default: .notChosen
        }
    }
}
