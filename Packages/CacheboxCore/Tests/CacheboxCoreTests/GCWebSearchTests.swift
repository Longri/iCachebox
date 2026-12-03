import Foundation
import Testing
@testable import CacheboxCore

// The answers below are made up. They are shaped like what `/api/proxy/web/search/v2` hands out (the shape
// is documented in c:geo's `GCWebAPI.MapSearchResult`), but hold no data of a real account or a real cache.

private let searchPage = """
{
  "results": [
    {
      "id": 1234567,
      "name": "Am Deich",
      "code": "GCTEST1",
      "premiumOnly": false,
      "favoritePoints": 42,
      "geocacheType": 2,
      "containerType": 2,
      "difficulty": 1.5,
      "terrain": 2,
      "userFound": true,
      "userDidNotFind": false,
      "cacheStatus": 0,
      "postedCoordinates": { "latitude": 53.0758, "longitude": 8.8072 },
      "detailsUrl": "/geocache/GCTEST1",
      "placedDate": "2013-08-22T00:00:00",
      "owner": { "code": "PRTEST", "username": "Testerin" },
      "lastFoundDate": "2026-11-28T18:00:49",
      "trackableCount": 0,
      "region": "Bremen",
      "country": "Germany",
      "attributes": [
        { "id": 24, "name": "Wheelchair accessible", "isApplicable": false },
        { "id": 13, "name": "Available 24/7", "isApplicable": true }
      ]
    },
    {
      "id": 2234567,
      "name": "Hinter dem Wall",
      "code": "GCTEST2",
      "premiumOnly": false,
      "favoritePoints": 3,
      "geocacheType": 8,
      "containerType": 3,
      "difficulty": 4,
      "terrain": 1.5,
      "userFound": false,
      "cacheStatus": 1,
      "postedCoordinates": { "latitude": 53.0800, "longitude": 8.8100 },
      "userCorrectedCoordinates": { "latitude": 53.0900, "longitude": 8.8200 },
      "placedDate": "2019-04-01T00:00:00",
      "owner": { "code": "PRZWEI", "username": "Zweiter" },
      "region": "Bremen",
      "country": "Germany",
      "attributes": []
    },
    {
      "id": 3234567,
      "name": "Nur für Premium",
      "code": "GCTEST3",
      "premiumOnly": true,
      "geocacheType": 3,
      "containerType": 1,
      "difficulty": 2,
      "terrain": 2,
      "cacheStatus": 0,
      "region": "Bremen",
      "country": "Germany"
    }
  ],
  "total": 3
}
"""

private let bremen = Coordinate(latitude: 53.0758, longitude: 8.8072)

@Suite struct GCCacheSearchParameterTests {
    private func items(_ search: GCCacheSearch, take: Int = 100, skip: Int = 0) -> [String: String] {
        var map: [String: String] = [:]
        for item in search.queryItems(take: take, skip: skip) { map[item.name] = item.value }
        return map
    }

    @Test func sendsOriginSortingAndPaging() {
        let map = items(GCCacheSearch(origin: bremen), take: 25, skip: 50)
        #expect(map["origin"] == "53.075800,8.807200")
        #expect(map["dorigin"] == "53.075800,8.807200")
        #expect(map["sort"] == "distance")
        #expect(map["asc"] == "true")
        #expect(map["take"] == "25")
        #expect(map["skip"] == "50")
        #expect(map["app"] == "icachebox")
    }

    /// Very small values must not end up as "1.6e-05"; geocaching.com does not read that (c:geo
    /// `formatCoordinates`).
    @Test func writesSmallCoordinatesAsPlainDecimals() {
        let map = items(GCCacheSearch(origin: Coordinate(latitude: -0.0000163, longitude: 0.000002)))
        #expect(map["origin"] == "-0.000016,0.000002")
    }

    @Test func translatesTheThreeCheckboxes() {
        var search = GCCacheSearch(origin: bremen, onlyAvailable: true, excludeOwn: true, excludeFound: true)
        var map = items(search)
        #expect(map["sd"] == "0")
        #expect(map["sa"] == "0")
        #expect(map["ho"] == "1")
        #expect(map["hf"] == "1")

        search.onlyAvailable = false
        search.excludeOwn = false
        search.excludeFound = false
        map = items(search)
        #expect(map["sd"] == nil)
        #expect(map["sa"] == "1")
        #expect(map["ho"] == nil)
        #expect(map["hf"] == nil)
    }

    @Test func sendsNameOwnerFavouritesAndTypes() {
        let search = GCCacheSearch(origin: bremen, name: " Am Deich ", owner: " Testerin ",
                                   types: [.traditional, .mystery], minimumFavoritePoints: 10)
        let map = items(search)
        #expect(map["cn"] == "Am Deich")
        #expect(map["hb"] == "Testerin")
        #expect(map["fp"] == "10")
        #expect(map["ct"] == "2,8")
    }

    /// A full range needs no parameter at all; anything narrower is sent in half steps.
    @Test func sendsDifficultyAndTerrainOnlyWhenNarrowed() {
        #expect(items(GCCacheSearch(origin: bremen))["d"] == nil)
        var search = GCCacheSearch(origin: bremen)
        search.difficulty = 2...4.5
        search.terrain = 1...3
        let map = items(search)
        #expect(map["d"] == "2.0-4.5")
        #expect(map["t"] == "1.0-3.0")
    }

    /// geocaching.com reads "before" and "after" literally, so a day either side is added (c:geo).
    @Test func translatesThePublishedDate() {
        let day = DateComponents(calendar: Calendar(identifier: .gregorian),
                                 timeZone: TimeZone(secondsFromGMT: 0),
                                 year: 2024, month: 3, day: 15, hour: 12).date!
        var search = GCCacheSearch(origin: bremen, placedComparison: .any, placed: day)
        #expect(items(search)["pbd"] == nil)
        #expect(items(search)["pad"] == nil)

        search.placedComparison = .before
        #expect(items(search)["pbd"] == "2024-03-16")

        search.placedComparison = .after
        #expect(items(search)["pad"] == "2024-03-14")

        search.placedComparison = .exactly
        #expect(items(search)["psd"] == "2024-03-15")
        #expect(items(search)["ped"] == "2024-03-15")
    }

    /// Lab caches have no number at geocaching.com, so asking for them alone asks for no type at all
    /// instead of sending an empty `ct`.
    @Test func leavesTypesWithoutANumberOut() {
        #expect(items(GCCacheSearch(origin: bremen, types: [.lab]))["ct"] == nil)
    }

    @Test func mapsTheTypeNumbersBothWays() {
        for type in CacheType.allCases {
            guard let id = type.groundspeakID else { continue }
            #expect(CacheType(groundspeakID: id) == type)
        }
        #expect(CacheType(groundspeakID: 3774) == .hq)      // HQ celebration
        #expect(CacheType(groundspeakID: 999_999) == .other)
        #expect(ContainerSize(groundspeakID: 8) == .small)
        #expect(ContainerSize(groundspeakID: 1) == .notChosen)
    }
}

@Suite struct GCWebSearchParserTests {
    @Test func readsTheTokenOfTheProxy() throws {
        let token = try #require(GCWebParser.token(Data("""
        {"access_token":"abc.def","token_type":"Bearer","expires_in":1800}
        """.utf8)))
        #expect(token.header == "Bearer abc.def")
        #expect(token.expiresIn == 1800)
        #expect(GCWebParser.token(Data("{}".utf8)) == nil)
    }

    @Test func readsTheCachesOfOnePage() throws {
        let page = try GCWebParser.searchPage(Data(searchPage.utf8))
        #expect(page.total == 3)
        #expect(page.premiumOnly == 1)          // the one without coordinates
        #expect(page.caches.count == 2)

        let first = try #require(page.caches.first)
        #expect(first.code == "GCTEST1")
        #expect(first.name == "Am Deich")
        #expect(first.type == .traditional)
        #expect(first.container == .micro)
        #expect(first.difficulty == 1.5)
        #expect(first.terrain == 2)
        #expect(first.owner == "Testerin")
        #expect(first.favoritePoints == 42)
        #expect(first.isFound)
        #expect(first.isAvailable)
        #expect(!first.isArchived)
        #expect(first.state == "Bremen")
        #expect(first.country == "Germany")
        #expect(first.sourceID == 1_234_567)
        #expect(first.url == "https://www.geocaching.com/geocache/GCTEST1")
        #expect(first.attributes.count == 2)
        #expect(first.attributes.first == CacheAttribute(id: 24, isPositive: false,
                                                         name: "Wheelchair accessible"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        #expect(calendar.dateComponents([.year, .month, .day], from: try #require(first.hidden)) ==
                DateComponents(year: 2013, month: 8, day: 22))
    }

    /// A disabled cache, and one whose coordinates the user has corrected.
    @Test func readsStateAndCorrectedCoordinates() throws {
        let second = try #require(try GCWebParser.searchPage(Data(searchPage.utf8)).caches.last)
        #expect(second.code == "GCTEST2")
        #expect(second.type == .mystery)
        #expect(!second.isAvailable)
        #expect(!second.isArchived)
        #expect(second.correctedCoordinate == Coordinate(latitude: 53.09, longitude: 8.82))
        #expect(second.target == Coordinate(latitude: 53.09, longitude: 8.82))
    }

    /// The listing itself is not in the search; nothing is faked into those fields.
    @Test func leavesDescriptionAndHintEmpty() throws {
        let first = try #require(try GCWebParser.searchPage(Data(searchPage.utf8)).caches.first)
        #expect(first.longDescription.isEmpty)
        #expect(first.shortDescription.isEmpty)
        #expect(first.hint.isEmpty)
    }

    @Test func stopsWhenTheAnswerChanged() {
        #expect(throws: GCWebError.parserChanged("Suchergebnis ist kein JSON")) {
            try GCWebParser.searchPage(Data("<html>nope</html>".utf8))
        }
        #expect(throws: GCWebError.parserChanged("Suchergebnis ohne \"results\"")) {
            try GCWebParser.searchPage(Data("{\"total\": 7}".utf8))
        }
    }

    @Test func buildsTheSearchAddress() {
        let url = GCWebParser.searchURL(items: [URLQueryItem(name: "take", value: "10")],
                                        web: URL(string: "https://www.geocaching.com")!)
        #expect(url.absoluteString == "https://www.geocaching.com/api/proxy/web/search/v2?take=10")
    }
}

@Suite struct GCWebSearchProviderTests {
    private let tokenAnswer = StubHTTPClient.Answer(
        json: "{\"access_token\":\"tok\",\"token_type\":\"Bearer\",\"expires_in\":1800}")

    private func provider(_ answers: [StubHTTPClient.Answer]) -> (GCWebProvider, StubHTTPClient) {
        let http = StubHTTPClient(answers)
        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "cookie-value")),
                                   http: http)
        return (GCWebProvider(session: session), http)
    }

    /// The token is fetched once and then carried in `Authorization`; the cookie goes along as always.
    @Test func fetchesTheTokenOnceAndSendsIt() async throws {
        let (provider, http) = provider([tokenAnswer, .init(json: searchPage), .init(json: searchPage)])
        _ = try await provider.search(GCCacheSearch(origin: bremen, radius: 0, limit: 2))
        _ = try await provider.search(GCCacheSearch(origin: bremen, radius: 0, limit: 2))

        let requests = await http.requests()
        #expect(requests.count == 3)
        #expect(requests[0].url?.path() == "/account/oauth/token")
        #expect(requests[1].url?.path() == "/api/proxy/web/search/v2")
        #expect(requests[1].value(forHTTPHeaderField: "Authorization") == "Bearer tok")
        #expect(requests[1].value(forHTTPHeaderField: "Cookie") == "gspkauth=cookie-value")
        #expect(requests[2].value(forHTTPHeaderField: "Authorization") == "Bearer tok")
    }

    /// A spent token answers 401; exactly one new one is fetched and the request is repeated.
    @Test func fetchesANewTokenAfterA401() async throws {
        let (provider, http) = provider([tokenAnswer, .init(status: 401), tokenAnswer,
                                         .init(json: searchPage)])
        let outcome = try await provider.search(GCCacheSearch(origin: bremen, radius: 0, limit: 2))
        #expect(outcome.caches.count == 2)
        let requests = await http.requests()
        #expect(requests.count == 4)
        #expect(requests[2].url?.path() == "/account/oauth/token")
    }

    /// A 401 that a new token does not cure is a spent session - and is said so, not retried for ever.
    @Test func givesUpWhenANewTokenDoesNotHelp() async {
        let (provider, http) = provider([tokenAnswer, .init(status: 401), tokenAnswer, .init(status: 401)])
        await #expect(throws: (any Error).self) {
            try await provider.search(GCCacheSearch(origin: bremen, radius: 0, limit: 2))
        }
        #expect(await http.requestCount() == 4)
    }

    /// The results come sorted by distance, so the first cache outside the radius ends the search - and the
    /// next page is never asked for.
    @Test func stopsAtTheRadius() async throws {
        // GCTEST1 sits on the origin, GCTEST2 about 500 m away
        let (provider, http) = provider([tokenAnswer, .init(json: searchPage)])
        let outcome = try await provider.search(GCCacheSearch(origin: bremen, radius: 100, limit: 50))
        #expect(outcome.caches.map(\.code) == ["GCTEST1"])
        #expect(outcome.reachedRadius)
        #expect(await http.requestCount() == 2)
    }

    /// The limit is the user's; it decides how big a page is asked for.
    @Test func asksForNoMoreThanTheLimit() async throws {
        let (provider, http) = provider([tokenAnswer, .init(json: searchPage)])
        let outcome = try await provider.search(GCCacheSearch(origin: bremen, radius: 0, limit: 1))
        #expect(outcome.caches.map(\.code) == ["GCTEST1"])
        #expect(outcome.reachedLimit)
        let url = try #require(await http.requests().last?.url)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.first { $0.name == "take" }?.value == "1")
    }

    /// Caches only premium members may see come without coordinates; they are counted, not stored at 0/0.
    @Test func countsThePremiumOnlyOnesItHadToLeaveOut() async throws {
        let (provider, _) = provider([tokenAnswer, .init(json: searchPage)])
        let outcome = try await provider.search(GCCacheSearch(origin: bremen, radius: 0, limit: 50))
        #expect(outcome.premiumOnly == 1)
        #expect(outcome.total == 3)
        #expect(!outcome.caches.contains { $0.code == "GCTEST3" })
    }

    /// A page that comes back short is the end of the results - no further page is asked for.
    @Test func stopsAtTheEndOfTheResults() async throws {
        let (provider, http) = provider([tokenAnswer, .init(json: searchPage)])
        let outcome = try await provider.search(GCCacheSearch(origin: bremen, radius: 0, limit: 500))
        #expect(outcome.caches.count == 2)
        #expect(!outcome.reachedLimit)
        #expect(await http.requestCount() == 2)
    }

    /// More than one page: `skip` moves on and everything lands in one result.
    @Test func walksThroughThePages() async throws {
        let page = { (codes: [String], total: Int) in
            let results = codes.map { code in
                """
                {"id":1,"code":"\(code)","name":"\(code)","geocacheType":2,"containerType":2,
                 "difficulty":1,"terrain":1,"cacheStatus":0,
                 "postedCoordinates":{"latitude":53.0758,"longitude":8.8072}}
                """
            }
            return StubHTTPClient.Answer(
                json: "{\"results\":[\(results.joined(separator: ","))],\"total\":\(total)}")
        }
        let first = page((1...100).map { "GCA\($0)" }, 150)
        let second = page((1...20).map { "GCB\($0)" }, 150)
        let (provider, http) = provider([tokenAnswer, first, second])

        let outcome = try await provider.search(GCCacheSearch(origin: bremen, radius: 0, limit: 150))
        #expect(outcome.caches.count == 120)
        #expect(await http.requestCount() == 3)
        let url = try #require(await http.requests().last?.url)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.first { $0.name == "skip" }?.value == "100")
    }
}

// MARK: - Over real HTTP against a test server

@Suite struct GCWebSearchEndToEndTests {
    /// The whole way once through a real socket: token with the cookie, then the search with the token,
    /// and the server only answers if both are there.
    @Test func fetchesTheTokenAndSearchesWithIt() async throws {
        let server = try TinyHTTPServer { request in
            let signedIn = (request.headers["cookie"] ?? "").contains("gspkauth=secret")
            switch request.path {
            case "/account/oauth/token":
                guard signedIn else {
                    return .init(status: 302, headers: ["Location": "/account/signin?returnUrl=%2f"])
                }
                return .init(json: "{\"access_token\":\"tok\",\"token_type\":\"Bearer\",\"expires_in\":1800}")
            case "/api/proxy/web/search/v2":
                guard request.headers["authorization"] == "Bearer tok" else {
                    return .init(status: 401, json: "{}")
                }
                #expect(request.query["app"] == "icachebox")
                #expect(request.query["sort"] == "distance")
                return .init(json: searchPage)
            default:
                return .init(status: 404, json: "nope", contentType: "text/html")
            }
        }
        try await server.start()
        defer { server.stop() }

        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "secret")),
                                   addresses: .init(web: server.baseURL, imageCDN: server.baseURL))
        let outcome = try await GCWebProvider(session: session)
            .search(GCCacheSearch(origin: bremen, radius: 0, limit: 50))
        #expect(outcome.caches.map(\.code) == ["GCTEST1", "GCTEST2"])
        #expect(outcome.premiumOnly == 1)
    }

    /// Without a session the token page sends the visitor to the sign-in form; that has to come out as
    /// "please sign in again", not as a transport error.
    @Test func saysTheSessionIsSpentWhenTheTokenPageBounces() async throws {
        let server = try TinyHTTPServer { request in
            request.path == "/account/signin"
                ? .init(json: "<html><form name=\"signinForm\"></form></html>", contentType: "text/html")
                : .init(status: 302, headers: ["Location": "/account/signin?returnUrl=%2f"])
        }
        try await server.start()
        defer { server.stop() }

        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "alt")),
                                   addresses: .init(web: server.baseURL, imageCDN: server.baseURL))
        await #expect(throws: (any Error).self) {
            try await GCWebProvider(session: session).search(GCCacheSearch(origin: bremen))
        }
        do {
            _ = try await GCWebProvider(session: session).search(GCCacheSearch(origin: bremen))
        } catch let error as GCWebError {
            #expect(error.isSessionExpired)
        }
    }
}
