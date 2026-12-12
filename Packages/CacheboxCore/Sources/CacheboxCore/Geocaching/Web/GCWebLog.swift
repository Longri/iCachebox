import Foundation

// Posting a log to geocaching.com over the pages the website itself uses.
//
// Cachebox posts logs over the official API (`GroundspeakAPI.uploadDraftOrLog`, `POST /v1/geocachelogs`
// for a log and `POST /v1/logdrafts` for a draft). Without a key that way is shut (see the project notes),
// so the addresses below are the ones the website's own log page talks to, as they stand in c:geo
// (Apache-2.0, github.com/cgeo/cgeo, commit 5c2242e7016c2c4280c8eea476c560dc06451e41, file GCLogAPI.java).
// No code was copied; this is a Swift implementation written against the same endpoints.
//
// The flow, as c:geo walks it:
//
//   1. `GET  /api/auth/csrf`                                   → {"csrfToken": "…"}
//   2. `POST /api/live/v1/trpc/web.logs.createGeocacheLog?batch=1`
//      header `CSRF-Token`, body {"0":{"referenceCode":"GC…","body":{…}}}
//      → [{"result":{"data":{"logReferenceCode":"GL…", …}}}]
//
// Both requests carry the session cookie and the short-lived bearer token of `/account/oauth/token`,
// like every other request of this provider.
//
// There is no draft (field note) upload here: geocaching.com's own API has `logdrafts`, the website does
// not offer it, and c:geo has none either. A draft stays in the app until it is posted as a log, or it
// leaves as a `geocache_visits.txt` file (`DraftDatabase.writeFieldNotes`), which the website imports.

public enum GCWebLog {
    /// What goes on the wire for one log.
    public struct Post: Equatable, Sendable {
        public var cacheCode: String
        public var type: LogType
        public var date: Date
        public var text: String
        /// Spend a favourite point on the cache. Only premium members have any, and c:geo sends the field
        /// only for them - so does this.
        public var usedFavoritePoint: Bool?
        /// The guids of pictures that are already on geocaching.com (`GCWebLogImage.Uploaded.guid`).
        ///
        /// Empty when a log is first posted: a picture is hung on a log that exists, so it cannot be known
        /// here yet. It matters when a log is edited - leaving it out there would take every picture off
        /// the log, because the server writes the array as it comes.
        public var imageGUIDs: [String]
        /// What is to happen to the trackables the user carries, while this log is written: carried
        /// along ("visited") or left here ("dropped"). This is the one place a cache log touches
        /// trackables at all (c:geo `buildLogBodyNode`, field `trackables`).
        public var trackableActions: [TrackableAction]

        public init(cacheCode: String, type: LogType, date: Date, text: String,
                    usedFavoritePoint: Bool? = nil, imageGUIDs: [String] = [],
                    trackableActions: [TrackableAction] = []) {
            self.cacheCode = cacheCode
            self.type = type
            self.date = date
            self.text = text
            self.usedFavoritePoint = usedFavoritePoint
            self.imageGUIDs = imageGUIDs
            self.trackableActions = trackableActions
        }
    }

    /// One trackable of the user's inventory and what the cache log does with it.
    public struct TrackableAction: Equatable, Sendable, Hashable, Codable {
        public var code: String
        public var type: TrackableLogType

        public init(code: String, type: TrackableLogType) {
            self.code = code
            self.type = type
        }
    }

    /// What the server made of it.
    public struct Posted: Equatable, Sendable {
        /// `GL…` - the log's own code; `https://coord.info/<code>` shows it.
        public var referenceCode: String
        public var usedFavoritePoint: Bool

        public init(referenceCode: String, usedFavoritePoint: Bool = false) {
            self.referenceCode = referenceCode
            self.usedFavoritePoint = usedFavoritePoint
        }
    }

    // MARK: - Addresses

    public static func csrfURL(web: URL) -> URL {
        web.appending(path: "/api/auth/csrf")
    }

    public static func createLogURL(web: URL) -> URL {
        web.appending(path: "/api/live/v1/trpc/web.logs.createGeocacheLog")
            .appending(queryItems: [URLQueryItem(name: "batch", value: "1")])
    }

    /// Changing a log that is already there. Same body as the create call, but the reference code is the
    /// log's own `GL…` instead of the cache's `GC…`.
    public static func updateLogURL(web: URL) -> URL {
        web.appending(path: "/api/live/v1/trpc/web.logs.updateGeocacheLog")
            .appending(queryItems: [URLQueryItem(name: "batch", value: "1")])
    }

    /// Taking a log off geocaching.com again.
    public static func deleteLogURL(web: URL) -> URL {
        web.appending(path: "/api/live/v1/trpc/web.logs.deleteGeocacheLog")
            .appending(queryItems: [URLQueryItem(name: "batch", value: "1")])
    }

    /// The website's log page of a cache. It is read for one thing only: which log types this cache takes
    /// right now (an event wants "Attended", an archived cache takes almost nothing).
    public static func logPageURL(cacheCode: String, web: URL) -> URL {
        web.appending(path: "/live/geocache/\(cacheCode)/log")
    }

    // MARK: - Reading the answers

    /// The CSRF token out of `/api/auth/csrf`.
    public static func csrfToken(_ data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = object["csrfToken"] as? String, !token.isEmpty else { return nil }
        return token
    }

    /// The log types the page offers for this cache (c:geo `GCParser.parseLogTypes`,
    /// `"logTypes":[{"value":2},{"value":3},…]`). "Update Coordinates" is left out, as in c:geo - it is
    /// not a log the user writes here.
    public static func availableLogTypes(in page: String) -> [LogType] {
        guard let range = page.range(of: "\"logTypes\":[", options: .literal),
              let end = page[range.upperBound...].firstIndex(of: "]") else { return [] }
        let list = page[range.upperBound..<end]
        var types: [LogType] = []
        for match in list.numbers(after: "\"value\":") {
            guard let id = Int(match), let type = LogType(gcLogTypeID: id), type != .updateCoordinates,
                  !types.contains(type) else { continue }
            types.append(type)
        }
        return types
    }

    /// The `GL…` code out of the answer, or the server's complaint as an error.
    ///
    /// The answer is an array with one entry per request of the batch; a good one carries
    /// `result.data`, a bad one `error.json.message`.
    public static func posted(_ data: Data) throws -> Posted {
        let json = try? JSONSerialization.jsonObject(with: data)
        let entries = (json as? [Any]) ?? [json as Any]
        for entry in entries {
            guard let entry = entry as? [String: Any] else { continue }
            if let result = entry["result"] as? [String: Any],
               let values = result["data"] as? [String: Any],
               let code = values["logReferenceCode"] as? String, !code.isEmpty {
                return Posted(referenceCode: code,
                              usedFavoritePoint: values["usedFavoritePoint"] as? Bool ?? false)
            }
            if let message = message(in: entry["error"]) {
                throw GCWebError.logRefused(message)
            }
        }
        throw GCWebError.parserChanged("Antwort auf das Log ohne logReferenceCode")
    }

    /// The sentence inside a tRPC error, wherever the server put it.
    private static func message(in error: Any?) -> String? {
        guard let error = error as? [String: Any] else { return nil }
        if let json = error["json"] as? [String: Any], let text = json["message"] as? String, !text.isEmpty {
            return text
        }
        if let text = error["message"] as? String, !text.isEmpty { return text }
        if let data = error["data"] as? [String: Any], let text = data["message"] as? String, !text.isEmpty {
            return text
        }
        return nil
    }

    // MARK: - Building the request

    /// The body of the create request: the tRPC batch wrapper around one log
    /// (c:geo `TrpcRequestBody` and `buildLogBodyNode`).
    ///
    /// `images` carries the guids of pictures that have already been uploaded - empty on a fresh log,
    /// because a picture is hung on a log that exists. `trackables` says what happens to the trackables
    /// in the user's own inventory: each one is carried along or left in this cache.
    public static func createLogBody(_ post: Post) throws -> Data {
        try requestBody(referenceCode: post.cacheCode, post: post)
    }

    /// The body of the update request. The only difference to the create one is which code goes in front:
    /// the log's own, not the cache's.
    public static func updateLogBody(_ post: Post, logReference: String) throws -> Data {
        try requestBody(referenceCode: logReference, post: post)
    }

    private static func requestBody(referenceCode: String, post: Post) throws -> Data {
        var body: [String: Any] = [
            "images": post.imageGUIDs,
            "logDate": dateText(post.date),
            "logText": post.text,
            "logType": post.type.gcLogTypeID,
            "trackables": post.trackableActions.map {
                ["trackableCode": $0.code, "trackableLogTypeId": $0.type.gcLogTypeID] as [String: Any]
            },
            // only used for trackable logs of type "retrieved"; the website sends it empty for cache logs
            "geocacheReferenceCode": "",
        ]
        if let favorite = post.usedFavoritePoint { body["usedFavoritePoint"] = favorite }
        let entry: [String: Any] = ["referenceCode": referenceCode, "body": body]
        return try JSONSerialization.data(withJSONObject: ["0": entry],
                                          options: [.sortedKeys, .withoutEscapingSlashes])
    }

    /// The body of the delete request. geocaching.com wants a reason; the website offers one by default
    /// and so does this.
    public static func deleteLogBody(logReference: String, reason: String) throws -> Data {
        let text = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry: [String: Any] = [
            "referenceCode": logReference,
            "reasonText": text.isEmpty ? defaultDeleteReason : text,
        ]
        return try JSONSerialization.data(withJSONObject: ["0": entry],
                                          options: [.sortedKeys, .withoutEscapingSlashes])
    }

    /// What goes in the field when the user gives no reason (c:geo has the same default, in its own words).
    public static let defaultDeleteReason = "Vom Logschreiber gelöscht."

    /// Whether the server took the delete. It answers with the tRPC wrapper but without a log code, so
    /// the only thing to check is that it did not complain.
    public static func deleted(_ data: Data) throws {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return }
        let entries = (json as? [Any]) ?? [json]
        for entry in entries {
            guard let entry = entry as? [String: Any], let text = message(in: entry["error"]) else { continue }
            throw GCWebError.logRefused(text)
        }
    }

    /// The date of the log, as the website writes it: UTC with milliseconds.
    ///
    /// Deliberately at noon of the chosen day instead of the exact moment: the server keeps only the day,
    /// and a log written at 23:30 in a zone ahead of UTC would otherwise land on the day before. Cachebox
    /// sends the exact time (its API takes the date in the user's own zone), c:geo sends the moment.
    public static func dateText(_ date: Date) -> String {
        let day = Calendar.current.dateComponents([.year, .month, .day], from: date)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let noon = utc.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))
            ?? date
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"
        return formatter.string(from: noon)
    }
}

private extension StringProtocol {
    /// The numbers that follow `key` in this text, in order - e.g. `"value":2` for `"value":`.
    func numbers(after key: String) -> [String] {
        var found: [String] = []
        var rest = self[startIndex...]
        while let range = rest.range(of: key, options: .literal) {
            let number = rest[range.upperBound...].prefix { $0.isNumber || $0 == " " }
                .trimmingCharacters(in: .whitespaces)
            if !number.isEmpty { found.append(number) }
            rest = rest[range.upperBound...]
        }
        return found
    }
}
