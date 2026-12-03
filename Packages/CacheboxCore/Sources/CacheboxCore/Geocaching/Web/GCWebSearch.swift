import Foundation

// The endpoint and the names of its parameters below come from the public c:geo sources (Apache-2.0,
// github.com/cgeo/cgeo, `GCWebAPI.WebApiSearch` and `GCAuthAPI`, commit
// 5c2242e7016c2c4280c8eea476c560dc06451e41). No code was copied; this is written from scratch against the
// same addresses. iCacheBox names itself in `app=`, as c:geo does, and never claims to be another client.
//
// `/api/proxy/web/search/v2` is what the search page of geocaching.com asks itself. It is not a documented
// interface and not covered by the terms of use, so it sits behind the same switch as the logs and runs only
// when the user taps "Suchen".
//
// Cachebox does the same thing through the official API (`ImportGCPosition` → `GroundspeakAPI.searchGeoCaches`
// with a `Query`). Geocaching HQ has handed out no key for iOS, so the same dialog has to take this way.

/// What the user filled into the download dialog (Cachebox `ImportGCPosition`, there a `Query`).
public struct GCCacheSearch: Sendable, Equatable {
    /// How the date of publication is compared (Cachebox: the `X / <= / = / >=` button).
    public enum PlacedComparison: String, Sendable, CaseIterable, Codable {
        case any, before, exactly, after

        public var title: String {
            switch self {
            case .any: "X"
            case .before: "<="
            case .exactly: "="
            case .after: ">="
            }
        }
    }

    /// Where the search starts. Results come back sorted by their distance from it.
    public var origin: Coordinate
    /// How far out the search reaches, in metres. The server sorts, this cuts off.
    public var radius: Double
    /// How many caches at most (Cachebox `ImportLimit`).
    public var limit: Int
    /// Part of the name. geocaching.com matches whole words, in the given order.
    public var name: String
    /// The owner's name, exactly as geocaching.com spells it (including case).
    public var owner: String
    public var placedComparison: PlacedComparison
    public var placed: Date
    /// Leave out what is disabled or archived (Cachebox `SearchOnlyAvailable`).
    public var onlyAvailable: Bool
    /// Leave out the user's own caches (Cachebox `SearchWithoutOwns`). Premium only.
    public var excludeOwn: Bool
    /// Leave out what the user has already found (Cachebox `SearchWithoutFounds`). Premium only.
    public var excludeFound: Bool
    /// Empty = every type. Not in the Cachebox dialog; the web search can do it, so it is offered.
    public var types: Set<CacheType>
    public var difficulty: ClosedRange<Double>
    public var terrain: ClosedRange<Double>
    /// 0 = no lower bound.
    public var minimumFavoritePoints: Int

    public init(origin: Coordinate, radius: Double = 20_000, limit: Int = 50, name: String = "",
                owner: String = "", placedComparison: PlacedComparison = .any, placed: Date = Date(),
                onlyAvailable: Bool = true, excludeOwn: Bool = false, excludeFound: Bool = false,
                types: Set<CacheType> = [], difficulty: ClosedRange<Double> = 1...5,
                terrain: ClosedRange<Double> = 1...5, minimumFavoritePoints: Int = 0) {
        self.origin = origin
        self.radius = radius
        self.limit = limit
        self.name = name
        self.owner = owner
        self.placedComparison = placedComparison
        self.placed = placed
        self.onlyAvailable = onlyAvailable
        self.excludeOwn = excludeOwn
        self.excludeFound = excludeFound
        self.types = types
        self.difficulty = difficulty
        self.terrain = terrain
        self.minimumFavoritePoints = minimumFavoritePoints
    }

    /// How many caches one request asks for. The server takes up to 1000 (c:geo `MAX_TAKE`); smaller pages
    /// let the radius cut the search off earlier and keep a single answer small.
    public static let pageSize = 100

    /// The parameters of one page of the search.
    ///
    /// Pure, so the whole translation of the dialog into the interface can be tested without a network.
    public func queryItems(take: Int, skip: Int) -> [URLQueryItem] {
        var items: [URLQueryItem] = [
            URLQueryItem(name: "origin", value: Self.coordinates(origin)),
            // without a box geocaching.com wants the reference point of the sorting separately
            URLQueryItem(name: "dorigin", value: Self.coordinates(origin)),
            URLQueryItem(name: "sort", value: "distance"),
            URLQueryItem(name: "asc", value: "true"),
            URLQueryItem(name: "take", value: String(take)),
            URLQueryItem(name: "skip", value: String(skip)),
        ]
        if !types.isEmpty {
            let ids = types.compactMap(\.groundspeakID).sorted()
            if !ids.isEmpty {
                items.append(URLQueryItem(name: "ct", value: ids.map(String.init).joined(separator: ",")))
            }
        }
        if onlyAvailable {
            items.append(URLQueryItem(name: "sd", value: "0"))   // only enabled ones
            items.append(URLQueryItem(name: "sa", value: "0"))   // and no archived ones
        } else {
            items.append(URLQueryItem(name: "sa", value: "1"))
        }
        if excludeOwn { items.append(URLQueryItem(name: "ho", value: "1")) }
        if excludeFound { items.append(URLQueryItem(name: "hf", value: "1")) }
        if minimumFavoritePoints > 0 {
            items.append(URLQueryItem(name: "fp", value: String(minimumFavoritePoints)))
        }
        if let range = Self.range(difficulty) { items.append(URLQueryItem(name: "d", value: range)) }
        if let range = Self.range(terrain) { items.append(URLQueryItem(name: "t", value: range)) }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { items.append(URLQueryItem(name: "cn", value: name)) }
        let owner = owner.trimmingCharacters(in: .whitespacesAndNewlines)
        if !owner.isEmpty { items.append(URLQueryItem(name: "hb", value: owner)) }
        items += placedItems()
        // identify ourselves, as c:geo does out of its arrangement with Groundspeak - under our own name
        items.append(URLQueryItem(name: "app", value: "icachebox"))
        return items.sorted { $0.name < $1.name }
    }

    /// `pbd` / `pad` / `psd`+`ped`, as the search page uses them.
    ///
    /// geocaching.com reads "before" and "after" literally - the named day itself is not in the result - so a
    /// day either side is added, like c:geo does. "exactly" is one day, written as a range.
    private func placedItems() -> [URLQueryItem] {
        guard placedComparison != .any else { return [] }
        let day: TimeInterval = 24 * 60 * 60
        switch placedComparison {
        case .any: return []
        case .before:
            return [URLQueryItem(name: "pbd", value: Self.day(placed.addingTimeInterval(day)))]
        case .after:
            return [URLQueryItem(name: "pad", value: Self.day(placed.addingTimeInterval(-day)))]
        case .exactly:
            return [URLQueryItem(name: "psd", value: Self.day(placed)),
                    URLQueryItem(name: "ped", value: Self.day(placed))]
        }
    }

    /// "lat,lon" as the search page writes it: plain decimals, never `1.6e-05` - geocaching.com does not
    /// read the scientific notation (c:geo `formatCoordinates`).
    static func coordinates(_ coordinate: Coordinate) -> String {
        "\(decimal(coordinate.latitude)),\(decimal(coordinate.longitude))"
    }

    static func decimal(_ value: Double) -> String {
        String(format: "%.6f", value)
    }

    static func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// "1-5" in half steps; nil if the range covers everything and the parameter can stay away.
    static func range(_ range: ClosedRange<Double>) -> String? {
        let from = (max(1, min(5, range.lowerBound)) * 2).rounded() / 2
        let to = (max(1, min(5, range.upperBound)) * 2).rounded() / 2
        guard from > 1 || to < 5 else { return nil }
        return String(format: "%.1f-%.1f", min(from, to), max(from, to))
    }
}

// MARK: - Cache types as geocaching.com numbers them

public extension CacheType {
    /// The number geocaching.com gives this type (`geocacheType` of the search, `ct` of a request).
    /// Lab caches have none - they do not come out of this search.
    var groundspeakID: Int? {
        switch self {
        case .traditional: 2
        case .multi: 3
        case .mystery: 8
        case .letterbox: 5
        case .wherigo: 1858
        case .event: 6
        case .megaEvent: 453
        case .gigaEvent: 7005
        case .cito: 13
        case .communityCelebration: 3653
        case .earth: 137
        case .virtual: 4
        case .webcam: 11
        case .locationless: 12
        case .ape: 9
        case .hq: 3773
        case .gpsAdventures: 1304
        case .lab, .other: nil
        }
    }

    /// Reads the number back. 3774 and 4738 are HQ celebrations, which this app lumps in with HQ.
    init(groundspeakID: Int) {
        switch groundspeakID {
        case 2: self = .traditional
        case 3: self = .multi
        case 8: self = .mystery
        case 5: self = .letterbox
        case 1858: self = .wherigo
        case 6: self = .event
        case 453: self = .megaEvent
        case 7005: self = .gigaEvent
        case 13: self = .cito
        case 3653: self = .communityCelebration
        case 137: self = .earth
        case 4: self = .virtual
        case 11: self = .webcam
        case 12: self = .locationless
        case 9: self = .ape
        case 3773, 3774, 4738: self = .hq
        case 1304: self = .gpsAdventures
        default: self = .other
        }
    }
}

public extension ContainerSize {
    /// How geocaching.com numbers the container sizes (`containerType`).
    init(groundspeakID: Int) {
        switch groundspeakID {
        case 2: self = .micro
        case 8: self = .small
        case 3: self = .regular
        case 4: self = .large
        case 5: self = .virtual
        case 6: self = .other
        default: self = .notChosen
        }
    }
}

// MARK: - Reading the answer

extension GCWebParser {
    /// Where the token for `/api/proxy/…` comes from (c:geo `GCAuthAPI.getAuthorization`).
    public static func tokenURL(web: URL) -> URL {
        web.appending(path: "/account/oauth/token")
    }

    /// The token of `/account/oauth/token`: `header` is what goes into `Authorization`.
    public static func token(_ data: Data) -> (header: String, expiresIn: TimeInterval)? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let value = object["access_token"] as? String, !value.isEmpty else { return nil }
        let type = (object["token_type"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "Bearer"
        let seconds = (object["expires_in"] as? NSNumber)?.doubleValue ?? 1800
        return ("\(type) \(value)", seconds)
    }

    /// The search the website's own page asks (c:geo `/web/search/v2`).
    public static func searchURL(items: [URLQueryItem], web: URL) -> URL {
        web.appending(path: "/api/proxy/web/search/v2").appending(queryItems: items)
    }

    /// One page of the search as caches of this app's own model.
    ///
    /// Only what the search hands out: name, position, type, size, D/T, favourite points, owner, dates,
    /// attributes and state. Listing text, hint, waypoints and logs are not in there - they live on the cache
    /// page, and `GCWebProvider.fetch` goes for them separately.
    ///
    /// A cache without coordinates is one that only premium members may see, asked for by a basic member;
    /// it is counted and left out instead of being stored at 0/0.
    public static func searchPage(_ data: Data) throws -> (caches: [Geocache], total: Int, premiumOnly: Int) {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GCWebError.parserChanged("Suchergebnis ist kein JSON")
        }
        guard let results = object["results"] as? [[String: Any]] else {
            throw GCWebError.parserChanged("Suchergebnis ohne \"results\"")
        }
        let total = (object["total"] as? NSNumber)?.intValue ?? results.count
        var caches: [Geocache] = []
        var premiumOnly = 0
        for result in results {
            guard let code = result["code"] as? String, !code.isEmpty else { continue }
            guard let posted = coordinate(result["postedCoordinates"]) else {
                premiumOnly += 1
                continue
            }
            var cache = Geocache(code: code,
                                 name: (result["name"] as? String) ?? code,
                                 coordinate: posted,
                                 type: CacheType(groundspeakID: number(result["geocacheType"])),
                                 container: ContainerSize(groundspeakID: number(result["containerType"])),
                                 difficulty: double(result["difficulty"]) ?? 1,
                                 terrain: double(result["terrain"]) ?? 1)
            cache.correctedCoordinate = coordinate(result["userCorrectedCoordinates"])
            if let owner = result["owner"] as? [String: Any],
               let name = owner["username"] as? String, !name.isEmpty {
                cache.owner = name
                cache.placedBy = name
            }
            cache.hidden = timestamp(result["placedDate"])
            let status = number(result["cacheStatus"])          // 0 = fine, 1 = disabled, 2 = archived
            cache.isAvailable = status == 0
            cache.isArchived = status == 2
            cache.isFound = (result["userFound"] as? Bool) ?? false
            cache.favoritePoints = (result["favoritePoints"] as? NSNumber)?.intValue
            cache.country = (result["country"] as? String) ?? ""
            cache.state = (result["region"] as? String) ?? ""
            cache.url = "https://www.geocaching.com/geocache/\(code)"
            cache.sourceID = (result["id"] as? NSNumber)?.intValue
            cache.attributes = ((result["attributes"] as? [[String: Any]]) ?? []).compactMap { entry in
                guard let id = (entry["id"] as? NSNumber)?.intValue else { return nil }
                return CacheAttribute(id: id, isPositive: (entry["isApplicable"] as? Bool) ?? true,
                                      name: (entry["name"] as? String) ?? "")
            }
            caches.append(cache)
        }
        return (caches, total, premiumOnly)
    }

    private static func coordinate(_ value: Any?) -> Coordinate? {
        guard let object = value as? [String: Any],
              let latitude = double(object["latitude"]), let longitude = double(object["longitude"])
        else { return nil }
        let coordinate = Coordinate(latitude: latitude, longitude: longitude)
        return coordinate.isValid ? coordinate : nil
    }

    private static func double(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }
    private static func number(_ value: Any?) -> Int { (value as? NSNumber)?.intValue ?? 0 }

    /// The dates of this interface are ISO, not in the account's format: "2013-08-22T00:00:00".
    static func timestamp(_ value: Any?) -> Date? {
        guard let text = value as? String, !text.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        // "2013-08-22T00:00:00", sometimes with fractions or a zone behind it
        for (format, length) in [("yyyy-MM-dd'T'HH:mm:ss", 19), ("yyyy-MM-dd", 10)] where text.count >= length {
            formatter.dateFormat = format
            if let date = formatter.date(from: String(text.prefix(length))) { return date }
        }
        return nil
    }
}

// MARK: - The search itself

extension GCWebProvider {
    /// What one search brought in.
    public struct SearchOutcome: Sendable, Equatable {
        public var caches: [Geocache]
        /// How many geocaching.com says there are in all - usually far more than the limit allows.
        public var total: Int
        /// Caches only premium members may see, left out because they came without coordinates.
        public var premiumOnly: Int
        /// The search stopped because the next cache was farther out than the radius.
        public var reachedRadius: Bool
        /// The search stopped at the user's limit, not at the end of the results.
        public var reachedLimit: Bool

        public init(caches: [Geocache] = [], total: Int = 0, premiumOnly: Int = 0,
                    reachedRadius: Bool = false, reachedLimit: Bool = false) {
            self.caches = caches
            self.total = total
            self.premiumOnly = premiumOnly
            self.reachedRadius = reachedRadius
            self.reachedLimit = reachedLimit
        }
    }

    /// Searches around a point and hands back what fits radius and limit.
    ///
    /// The results come sorted by distance, so the first cache outside the radius ends the search - no page is
    /// asked for that nobody wants. `progress` is called after every page with what is in hand so far.
    public func search(_ search: GCCacheSearch,
                       progress: @Sendable @escaping (Int) -> Void = { _ in }) async throws -> SearchOutcome {
        var outcome = SearchOutcome()
        var skip = 0
        let limit = max(1, search.limit)
        while outcome.caches.count < limit {
            if Task.isCancelled { return outcome }
            let take = min(GCCacheSearch.pageSize, limit - outcome.caches.count)
            let url = GCWebParser.searchURL(items: search.queryItems(take: take, skip: skip),
                                            web: session.addresses.web)
            let page = try GCWebParser.searchPage(try await session.authorizedData(for: url))
            outcome.total = page.total
            outcome.premiumOnly += page.premiumOnly
            let fetched = page.caches.count + page.premiumOnly
            for cache in page.caches {
                if search.radius > 0, search.origin.distance(to: cache.coordinate) > search.radius {
                    outcome.reachedRadius = true
                    return outcome
                }
                outcome.caches.append(cache)
                if outcome.caches.count >= limit { break }
            }
            progress(outcome.caches.count)
            skip += take
            // a page that came back short is the end of the results, whatever "total" says
            if fetched < take || skip >= page.total { return outcome }
        }
        outcome.reachedLimit = true
        return outcome
    }
}
