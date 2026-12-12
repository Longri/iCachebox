import Foundation

// Trackables over the pages geocaching.com's own website uses.
//
// Cachebox does all of this over the official API (`GroundspeakAPI.downloadUsersTrackables`,
// `uploadTrackableLog`, `POST /v1/trackablelogs`). Without a key that way is shut (see the project notes),
// so the addresses below are the ones c:geo reads and writes (Apache-2.0, github.com/cgeo/cgeo, master
// 6743fb9fa47eea8fd4aa1bdf1e3e571cf5f144d2, files GCWebAPI.java, GCParser.java, GCConstants.java and
// GCLogAPI.java, read on 12.12.2026). No code was copied.
//
// Two of them hand out JSON and are a pleasure:
//
//   GET /api/proxy/trackables?inCollection=false&inInventory=true&take=…&skip=…
//       → [{"referenceCode":"TB…","name":"…","iconUrl":"…","trackingNumber":"…"}, …]  (my own inventory)
//   GET /api/proxy/web/v1/trackables/geocache/GC…?take=…&skip=…
//       → {"total":n,"data":[ … same shape … ]}                                        (what lies in a cache)
//
// Both want the short-lived bearer token, like the search.
//
// Everything else a trackable knows - type, owner, goal, description, where it was last seen, and its
// logs - is only on its own page, `/track/details.aspx?tracker=TB…`, as HTML. That page is an old
// ASP.NET one, so the marks are element ids (`ctl00_ContentBody_…`), exactly as c:geo reads them. They
// are the same in every language, which the visible words are not.
//
// Writing goes the way a cache log goes - CSRF token, then tRPC:
//
//   POST /api/live/v1/trpc/web.logs.createTrackableLog?batch=1
//        {"0":{"referenceCode":"TB…","body":{"images":[],"logDate":"…","logText":"…","logType":48,
//              "trackingCode":"…","geocacheReferenceCode":"GC…"}}}
//        → [{"result":{"data":{"logReferenceCode":"TL…"}}}]

public enum GCWebTrackable {
    /// How many entries one page of the JSON interface holds (c:geo `GCWebAPI.MAX_TAKE`).
    public static let pageSize = 50

    // MARK: - Addresses

    /// The signed-in user's own inventory. `inCollection=false` leaves out the ones put away in the
    /// collection - those do not travel.
    public static func inventoryURL(web: URL, take: Int = pageSize, skip: Int = 0) -> URL {
        web.appending(path: "/api/proxy/trackables")
            .appending(queryItems: [
                URLQueryItem(name: "inCollection", value: "false"),
                URLQueryItem(name: "inInventory", value: "true"),
                URLQueryItem(name: "take", value: String(take)),
                URLQueryItem(name: "skip", value: String(skip)),
            ])
    }

    /// What lies in one cache right now.
    public static func cacheInventoryURL(cacheCode: String, web: URL,
                                         take: Int = pageSize, skip: Int = 0) -> URL {
        web.appending(path: "/api/proxy/web/v1/trackables/geocache/\(cacheCode)")
            .appending(queryItems: [
                URLQueryItem(name: "take", value: String(take)),
                URLQueryItem(name: "skip", value: String(skip)),
            ])
    }

    /// The trackable's own page. `tracker` takes the public `TB…` as well as the secret number under the
    /// tag - that is how a user who only has the number finds the trackable at all.
    public static func detailsURL(tracker: String, web: URL) -> URL {
        web.appending(path: "/track/details.aspx")
            .appending(queryItems: [URLQueryItem(name: "tracker", value: tracker)])
    }

    /// The website's own log page of a trackable. Read for one thing: which cache geocaching.com thinks
    /// the trackable lies in, which a "retrieved" log has to name.
    public static func logPageURL(code: String, web: URL) -> URL {
        web.appending(path: "/live/trackable/\(code)/log")
    }

    public static func createLogURL(web: URL) -> URL {
        web.appending(path: "/api/live/v1/trpc/web.logs.createTrackableLog")
            .appending(queryItems: [URLQueryItem(name: "batch", value: "1")])
    }

    public static func updateLogURL(web: URL) -> URL {
        web.appending(path: "/api/live/v1/trpc/web.logs.updateTrackableLog")
            .appending(queryItems: [URLQueryItem(name: "batch", value: "1")])
    }

    public static func deleteLogURL(web: URL) -> URL {
        web.appending(path: "/api/live/v1/trpc/web.logs.deleteTrackableLog")
            .appending(queryItems: [URLQueryItem(name: "batch", value: "1")])
    }

    // MARK: - The JSON interface

    /// The entries of `/api/proxy/trackables` or `/api/proxy/web/v1/trackables/geocache/…`.
    ///
    /// Both shapes are taken: the bare array of the inventory and the `{"total":…,"data":[…]}` of a
    /// cache. An entry without a `TB…` code is dropped - there is nothing to do with it.
    public static func inventory(_ data: Data, cacheCode: String = "",
                                 isInInventory: Bool = false,
                                 web: URL = URL(string: "https://www.geocaching.com")!)
        throws -> (trackables: [Trackable], total: Int?) {
        guard let json = try? JSONSerialization.jsonObject(with: data) else {
            throw GCWebError.parserChanged("Trackable-Liste ist kein JSON")
        }
        var total: Int?
        let entries: [Any]
        if let array = json as? [Any] {
            entries = array
        } else if let object = json as? [String: Any], let array = object["data"] as? [Any] {
            entries = array
            total = object["total"] as? Int
        } else {
            throw GCWebError.parserChanged("Trackable-Liste hat eine andere Form")
        }

        let trackables: [Trackable] = entries.compactMap { entry in
            guard let entry = entry as? [String: Any],
                  let code = entry["referenceCode"] as? String, !code.isEmpty else { return nil }
            return Trackable(code: code,
                             name: GCWebParser.plainText(entry["name"] as? String ?? code),
                             cacheCode: cacheCode,
                             trackingCode: entry["trackingNumber"] as? String ?? "",
                             isInInventory: isInInventory,
                             iconURL: absolute(entry["iconUrl"] as? String ?? "", web: web),
                             type: (entry["trackableType"] as? [String: Any])?["name"] as? String ?? "",
                             owner: (entry["owner"] as? [String: Any])?["userName"] as? String ?? "",
                             holder: (entry["holder"] as? [String: Any])?["userName"] as? String ?? "",
                             goal: GCWebParser.plainText(entry["currentGoal"] as? String ?? ""),
                             details: GCWebParser.plainText(entry["description"] as? String ?? ""),
                             distanceKilometres: entry["distanceTraveledInKilometers"] as? Double,
                             isMissing: entry["isMissing"] as? Bool ?? false,
                             isArchived: !(entry["isActive"] as? Bool ?? true),
                             isLocked: entry["isLocked"] as? Bool ?? false)
        }
        return (trackables, total)
    }

    // MARK: - The trackable's own page

    /// Everything the page says about the trackable itself.
    ///
    /// `tracker` is what the user asked with: when that was the secret number rather than the `TB…`, it
    /// is kept as the tracking code - the user has clearly got the tag in hand.
    public static func details(in page: String, tracker: String = "", dateFormat: String,
                               web: URL = URL(string: "https://www.geocaching.com")!) -> Trackable? {
        guard let code = GCWebParser.firstMatch("CoordInfoCode\">\\s*(TB[0-9A-Z]+)\\s*<", in: page)
                ?? (Trackable.isTrackableCode(tracker) ? tracker.uppercased() : nil) else { return nil }

        var trackable = Trackable(code: code, name: "")
        trackable.name = GCWebParser.plainText(GCWebParser.element(id: "ctl00_ContentBody_lbHeading",
                                                                   in: page) ?? "")
        if !Trackable.isTrackableCode(tracker), !tracker.isEmpty {
            trackable.trackingCode = tracker.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        }

        // the header icon carries both the picture and, as its alt text, the type
        if let tag = GCWebParser.firstMatch("(<img[^>]+id=\"ctl00_ContentBody_BugTypeImage\"[^>]*>)", in: page) {
            trackable.iconURL = absolute(attribute("src", in: tag), web: web)
            trackable.type = GCWebParser.plainText(attribute("alt", in: tag))
        }
        if trackable.type.isEmpty,
           let title = GCWebParser.firstMatch("<title>\\s*\\(TB[0-9A-Z]*\\)\\s*([^<]*)</title>", in: page) {
            trackable.type = GCWebParser.plainText(title)
        }

        trackable.owner = GCWebParser.plainText(
            GCWebParser.element(id: "ctl00_ContentBody_BugDetails_BugOwner", in: page) ?? "")
        trackable.origin = GCWebParser.plainText(
            GCWebParser.element(id: "ctl00_ContentBody_BugDetails_BugOrigin", in: page) ?? "")
        if let released = GCWebParser.element(id: "ctl00_ContentBody_BugDetails_BugReleaseDate", in: page) {
            trackable.released = releaseDate(GCWebParser.plainText(released), dateFormat: dateFormat)
        }

        // where it was last seen: one link, whose data-status says what kind of place that is
        if let tag = GCWebParser.firstMatch(
            "(<a[^>]+id=\"ctl00_ContentBody_BugDetails_BugLocation\"[^>]*>)", in: page) {
            let status = attribute("data-status", in: tag).lowercased()
            trackable.spottedName = GCWebParser.plainText(attribute("data-name", in: tag))
            switch status {
            case "cache":
                trackable.spotted = .cache
                if let gc = GCWebParser.firstMatch("/geocache/(GC[0-9A-Z]+)", in: tag) {
                    trackable.cacheCode = gc
                }
            case "user":
                trackable.spotted = .user
                trackable.holder = trackable.spottedName
            case "owner":
                trackable.spotted = .owner
                trackable.holder = trackable.owner
            default:
                trackable.spotted = .unknown
            }
        }

        if let goal = GCWebParser.element(id: "TrackableGoal", in: page) {
            trackable.goal = GCWebParser.plainText(withoutHeading(goal))
        }
        if let block = GCWebParser.element(id: "TrackableDetails", in: page) {
            if let image = GCWebParser.firstMatch(
                "(<img[^>]+id=\"ctl00_ContentBody_BugDetails_BugImage\"[^>]*>)", in: block) {
                // the page links the display size; the large one is the same file in another folder
                trackable.imageURL = absolute(attribute("src", in: image), web: web)
                    .replacingOccurrences(of: "/display/", with: "/large/")
            }
            let text = GCWebParser.plainText(withoutHeading(block))
            if text != "No additional details available." { trackable.details = text }
        }

        if let distance = GCWebParser.groups("\\(([0-9.,]+)\\s*(km|mi)[^)]*\\)", in: page),
           distance.count == 2, let value = number(distance[0]) {
            trackable.distanceKilometres = distance[1] == "mi" ? value * 1.609344 : value
        }

        trackable.isLocked = page.contains("(locked)")
            && GCWebParser.firstMatch("(<a[^>]+id=\"ctl00_ContentBody_LogLink\"[^>]*>[^<]*\\(locked\\))",
                                      in: page) != nil
        trackable.isArchived = page.range(of: "This trackable (?:item )?has been archived",
                                          options: .regularExpression) != nil
        trackable.fetchedAt = Date()
        return trackable
    }

    /// The logs on the trackable's page, newest first - as many as the page shows.
    ///
    /// The page is read the way the waypoint table is read: not by one long regular expression over the
    /// whole block the way c:geo does it (`PATTERN_TRACKABLE_LOG_INNER`), but by cutting it at the one
    /// mark every log carries, its type icon `/images/logtypes/<id>.png`, and reading each piece on its
    /// own. A log that is missing a piece is skipped rather than shifting every later one.
    public static func logs(in page: String, trackableCode: String, dateFormat: String) -> [TrackableLog] {
        let marker = "/images/logtypes/"
        var pieces: [String] = []
        var rest = Substring(page)
        while let range = rest.range(of: marker) {
            let after = rest[range.upperBound...]
            let next = after.range(of: marker)
            pieces.append(String(next.map { after[..<$0.lowerBound] } ?? after))
            rest = after
        }

        let formatter = GCWebParser.dateFormatter(dateFormat)
        var logs: [TrackableLog] = []
        var seen = Set<String>()
        for piece in pieces {
            guard let number = GCWebParser.firstMatch("^([0-9]+)\\.(?:png|gif)", in: piece),
                  let id = Int(number), let type = TrackableLogType(gcLogTypeID: id) else { continue }
            // the log's own code sits in the link to it; without one this is not a log entry but the
            // little icon the page uses elsewhere
            guard let reference = GCWebParser.firstMatch("/live/log/([A-Za-z0-9-]+)", in: piece)
                    ?? GCWebParser.firstMatch("log\\.aspx\\?LUID=([a-z0-9-]+)", in: piece),
                  !seen.contains(reference) else { continue }

            let dateText = GCWebParser.plainText(
                GCWebParser.firstMatch(">\\s*&nbsp;([^<]+)</th>", in: piece)
                    ?? GCWebParser.firstMatch("</img>\\s*&nbsp;([^<]+)<", in: piece) ?? "")
            guard let date = GCWebParser.date(dateText, formatter: formatter) else { continue }

            var log = TrackableLog(id: reference, trackableCode: trackableCode, type: type, date: date)
            if let author = GCWebParser.groups("\\?guid=[^\"]+\">([^<]+)</a>", in: piece) {
                log.author = GCWebParser.plainText(author[0])
            }
            if let cache = GCWebParser.groups("/geocache/(GC[0-9A-Z]+)[^\"]*\">(?:<span[^>]*>)?([^<]+)",
                                              in: piece), cache.count == 2 {
                log.cacheCode = cache[0]
                log.cacheName = GCWebParser.plainText(cache[1])
            }
            // the text stays as HTML, the way a cache log's text is kept: `RichTextView` draws it
            if let text = GCWebParser.firstMatch("TrackLogText[^>]*>(.*?)</div>", in: piece) {
                log.text = GCWebParser.removingControlCharacters(text)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            logs.append(log)
            seen.insert(reference)
        }
        return logs
    }

    /// The cache geocaching.com believes the trackable lies in, read off its log page.
    ///
    /// A "retrieved" log has to name the cache it came out of, and the user may well not know it. The
    /// page carries it as JSON (c:geo `GCConstants.PATTERN_TB_CURRENT_GEOCACHE_JSON`).
    public static func currentGeocache(in page: String) -> String? {
        guard let block = GCWebParser.firstMatch("\"currentGeocache\":\\{([^}]+)\\}", in: page),
              let code = GCWebParser.firstMatch("\"referenceCode\":\"(GC[0-9A-Z]+)\"", in: "{" + block + "}")
        else { return nil }
        return code
    }

    // MARK: - Writing a log

    /// What goes on the wire for one trackable log.
    public struct Post: Equatable, Sendable {
        public var trackableCode: String
        public var type: TrackableLogType
        public var date: Date
        public var text: String
        /// The number under the tag. geocaching.com wants it for retrieve, grab and discover.
        public var trackingCode: String
        /// The cache this happened at. Mandatory for a "retrieved" log, which names the cache the
        /// trackable came out of.
        public var cacheCode: String
        public var imageGUIDs: [String]

        public init(trackableCode: String, type: TrackableLogType, date: Date, text: String,
                    trackingCode: String = "", cacheCode: String = "", imageGUIDs: [String] = []) {
            self.trackableCode = trackableCode
            self.type = type
            self.date = date
            self.text = text
            self.trackingCode = trackingCode
            self.cacheCode = cacheCode
            self.imageGUIDs = imageGUIDs
        }
    }

    /// The body of the create request: the same tRPC wrapper a cache log uses, with the trackable's code
    /// in front (c:geo `GCWebTrackableLogRequest`).
    public static func createLogBody(_ post: Post) throws -> Data {
        try requestBody(referenceCode: post.trackableCode, post: post)
    }

    /// Changing a log that is already there: the log's own `TL…` goes in front instead.
    public static func updateLogBody(_ post: Post, logReference: String) throws -> Data {
        try requestBody(referenceCode: logReference, post: post)
    }

    private static func requestBody(referenceCode: String, post: Post) throws -> Data {
        var body: [String: Any] = [
            "images": post.imageGUIDs,
            "logDate": GCWebLog.dateText(post.date),
            "logText": post.text,
            "logType": post.type.gcLogTypeID,
        ]
        // the website sends the field as null when there is no code; leaving it out entirely is what
        // c:geo does, and the server takes both
        if !post.trackingCode.isEmpty { body["trackingCode"] = post.trackingCode }
        // The cache goes along with every log that happens at one. For "retrieved" it is mandatory -
        // c:geo reads it off the log page when the user does not know it. For "dropped", "visited" and
        // "discovered" c:geo sends nothing, because it does those through the cache log instead; here
        // they are offered on the trackable itself the way Cachebox offers them, and then the cache has
        // to travel with them. **Not proven against the real geocaching.com** (see the project notes).
        if post.type.needsCache, !post.cacheCode.isEmpty {
            body["geocacheReferenceCode"] = post.cacheCode
        }
        let entry: [String: Any] = ["referenceCode": referenceCode, "body": body]
        return try JSONSerialization.data(withJSONObject: ["0": entry],
                                          options: [.sortedKeys, .withoutEscapingSlashes])
    }

    /// The body of the delete request.
    public static func deleteLogBody(logReference: String, reason: String) throws -> Data {
        try GCWebLog.deleteLogBody(logReference: logReference, reason: reason)
    }

    // MARK: - Small helpers

    /// The value of one attribute inside a single tag.
    static func attribute(_ name: String, in tag: String) -> String {
        GCWebParser.firstMatch("\\b\(name)\\s*=\\s*\"([^\"]*)\"", in: tag)
            ?? GCWebParser.firstMatch("\\b\(name)\\s*=\\s*'([^']*)'", in: tag) ?? ""
    }

    /// A number as the page writes it, in whichever language the account is set to: `1,234.5` and
    /// `1.234,5` are the same distance. Where only one separator stands and exactly three digits follow
    /// it, it groups thousands (`1.234` = 1234); otherwise it is the decimal point. c:geo asks the
    /// device's locale instead, which says nothing about the account's.
    static func number(_ text: String) -> Double? {
        let raw = text.trimmingCharacters(in: .whitespaces)
        let comma = raw.lastIndex(of: ",")
        let dot = raw.lastIndex(of: ".")
        var decimal: String.Index?
        switch (comma, dot) {
        case (let c?, let d?): decimal = c > d ? c : d
        case (let c?, nil): decimal = c
        case (nil, let d?): decimal = d
        case (nil, nil): decimal = nil
        }
        if let separator = decimal, raw.distance(from: raw.index(after: separator), to: raw.endIndex) == 3,
           comma == nil || dot == nil {
            decimal = nil                               // "1.234" and "1,234" group thousands
        }
        var digits = ""
        for index in raw.indices {
            if index == decimal { digits.append(".") } else if raw[index].isNumber { digits.append(raw[index]) }
        }
        return Double(digits)
    }

    /// The block's own heading dropped. geocaching.com writes "Current Goal" and "About This Item"
    /// into the box as an `<h3>`; the app says that itself ("Ziel", "Beschreibung"), so the words
    /// would otherwise run into the first sentence ("Current GoalNach Island reisen.").
    static func withoutHeading(_ html: String) -> String {
        guard let open = html.range(of: "<h3", options: .caseInsensitive),
              let close = html.range(of: "</h3>", options: .caseInsensitive, range: open.upperBound..<html.endIndex)
        else { return html }
        return String(html[html.startIndex..<open.lowerBound]) + String(html[close.upperBound...])
    }

    /// A page-relative address made whole. The page writes `/images/…` for its own files.
    static func absolute(_ url: String, web: URL = URL(string: "https://www.geocaching.com")!) -> String {
        guard url.hasPrefix("/") else { return url }
        var base = web.absoluteString
        while base.hasSuffix("/") { base.removeLast() }
        return base + url
    }

    /// The release date. The page writes it in the member's own date format; older pages write it out
    /// in English ("Saturday, 28 March 2009"), which is what c:geo parses.
    static func releaseDate(_ text: String, dateFormat: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let date = GCWebParser.date(trimmed, formatter: GCWebParser.dateFormatter(dateFormat)) {
            return date
        }
        for format in ["EEEE, dd MMMM yyyy", "EEEE, MMMM dd, yyyy", "dd MMMM yyyy", "MMMM dd, yyyy"] {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "UTC")
            formatter.dateFormat = format
            if let date = formatter.date(from: trimmed) { return date }
        }
        return nil
    }
}
