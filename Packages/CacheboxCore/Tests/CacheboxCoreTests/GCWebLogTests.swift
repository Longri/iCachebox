import Foundation
import Testing
@testable import CacheboxCore

// Everything below is made up and, where it goes over HTTP, runs against a test server on 127.0.0.1;
// nothing here talks to geocaching.com.

@Suite struct GCWebLogTests {
    private let web = URL(string: "https://www.geocaching.com")!

    private func object(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// The `body` of the one entry of the batch.
    private func body(_ data: Data) throws -> [String: Any] {
        let entry = try #require(try object(data)["0"] as? [String: Any])
        return try #require(entry["body"] as? [String: Any])
    }

    // MARK: - Addresses

    @Test func theAddressesAreTheOnesOfTheWebsite() {
        #expect(GCWebLog.csrfURL(web: web).absoluteString == "https://www.geocaching.com/api/auth/csrf")
        #expect(GCWebLog.createLogURL(web: web).absoluteString
                == "https://www.geocaching.com/api/live/v1/trpc/web.logs.createGeocacheLog?batch=1")
        #expect(GCWebLog.logPageURL(cacheCode: "GC1ABCD", web: web).absoluteString
                == "https://www.geocaching.com/live/geocache/GC1ABCD/log")
    }

    // MARK: - The request

    @Test func theBodyCarriesTheLogInTheBatchWrapper() throws {
        let post = GCWebLog.Post(cacheCode: "GC1ABCD", type: .found, date: Date(), text: "Gefunden!",
                                 usedFavoritePoint: true)
        let data = try GCWebLog.createLogBody(post)
        let entry = try #require(try object(data)["0"] as? [String: Any])
        #expect(entry["referenceCode"] as? String == "GC1ABCD")
        let body = try body(data)
        #expect(body["logType"] as? Int == 2)
        #expect(body["logText"] as? String == "Gefunden!")
        #expect(body["usedFavoritePoint"] as? Bool == true)
        // the server wants both fields, even empty
        #expect((body["images"] as? [Any])?.isEmpty == true)
        #expect((body["trackables"] as? [Any])?.isEmpty == true)
        #expect(body["geocacheReferenceCode"] as? String == "")
    }

    @Test func aBasicAccountSendsNoFavouritePointAtAll() throws {
        let post = GCWebLog.Post(cacheCode: "GC1", type: .note, date: Date(), text: "Notiz")
        #expect(try body(GCWebLog.createLogBody(post))["usedFavoritePoint"] == nil)
    }

    @Test func theDateIsNoonUtcOfTheChosenDay() {
        var parts = DateComponents()
        parts.year = 2026
        parts.month = 12
        parts.day = 4
        parts.hour = 23
        parts.minute = 30
        let evening = Calendar.current.date(from: parts)!
        // the day the user picked, not the day UTC happens to be on at that moment
        #expect(GCWebLog.dateText(evening) == "2026-12-04T12:00:00.000Z")
    }

    @Test func aMorningAndAnEveningOfTheSameDayGiveTheSameDate() {
        var parts = DateComponents()
        parts.year = 2026
        parts.month = 7
        parts.day = 1
        parts.hour = 0
        parts.minute = 15
        let morning = Calendar.current.date(from: parts)!
        parts.hour = 23
        let evening = Calendar.current.date(from: parts)!
        #expect(GCWebLog.dateText(morning) == GCWebLog.dateText(evening))
        #expect(GCWebLog.dateText(morning) == "2026-07-01T12:00:00.000Z")
    }

    // MARK: - The answers

    @Test func theCsrfTokenComesOutOfTheJson() {
        #expect(GCWebLog.csrfToken(Data(#"{"csrfToken":"abc123"}"#.utf8)) == "abc123")
        #expect(GCWebLog.csrfToken(Data(#"{"csrfToken":""}"#.utf8)) == nil)
        #expect(GCWebLog.csrfToken(Data("<html>nope</html>".utf8)) == nil)
    }

    @Test func theLogTypesComeOffTheLogPage() {
        let page = """
            <html><script>window.__INITIAL__ = {"geocache":{"referenceCode":"GC1"},
            "logTypes":[{"value":2},{"value":3},{"value":4},{"value":45},{"value":47}],
            "totalTrackables":"0"};</script></html>
            """
        // "Update Coordinates" (47) is left out, as in c:geo
        #expect(GCWebLog.availableLogTypes(in: page) == [.found, .didNotFind, .note, .needsMaintenance])
    }

    @Test func anEventPageOffersAttended() {
        #expect(GCWebLog.availableLogTypes(in: #"{"logTypes":[{"value":9},{"value":10},{"value":4}]}"#)
                == [.willAttend, .attended, .note])
    }

    @Test func aPageWithoutLogTypesGivesNothing() {
        #expect(GCWebLog.availableLogTypes(in: "<html>nothing here</html>").isEmpty)
    }

    @Test func theAnswerCarriesTheLogCode() throws {
        let answer = """
            [{"result":{"data":{"guid":"abc","logReferenceCode":"GL1XYZ","logType":2,
            "usedFavoritePoint":true}}}]
            """
        let posted = try GCWebLog.posted(Data(answer.utf8))
        #expect(posted.referenceCode == "GL1XYZ")
        #expect(posted.usedFavoritePoint)
    }

    @Test func aComplaintOfTheServerBecomesItsOwnError() {
        let answer = #"[{"error":{"json":{"message":"You have already logged this geocache","code":-32600}}}]"#
        #expect(throws: GCWebError.logRefused("You have already logged this geocache")) {
            try GCWebLog.posted(Data(answer.utf8))
        }
    }

    @Test func anAnswerOfAnotherShapeStopsInsteadOfPretendingItWorked() {
        #expect(throws: GCWebError.self) { try GCWebLog.posted(Data(#"[{"result":{"data":{}}}]"#.utf8)) }
        #expect(throws: GCWebError.self) { try GCWebLog.posted(Data("<html>oops</html>".utf8)) }
    }

    // MARK: - The whole way over real HTTP against a test server

    @Test func postsALogAndGetsItsCodeBack() async throws {
        let seen = Seen()
        let server = try TinyHTTPServer { request in
            switch request.path {
            case "/account/oauth/token":
                return .init(json: #"{"token_type":"bearer","access_token":"T0K","expires_in":3600}"#)
            case "/api/auth/csrf":
                seen.note("csrf", request)
                return .init(json: #"{"csrfToken":"CSRF-1"}"#)
            case "/api/live/v1/trpc/web.logs.createGeocacheLog":
                seen.note("log", request)
                return .init(json: #"[{"result":{"data":{"logReferenceCode":"GL1TEST"}}}]"#)
            default:
                return .init(status: 404, json: "nope")
            }
        }
        try await server.start()
        defer { server.stop() }

        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "secret")),
                                   addresses: .init(web: server.baseURL, imageCDN: server.baseURL))
        let provider = GCWebProvider(session: session)
        let draft = LogDraft(cacheCode: "GC1ABCD", cacheName: "Test", date: Date(), type: .found,
                             text: "Gefunden, danke!", usedFavoritePoint: true)
        let uploaded = try await provider.upload(draft, isPremiumMember: true)

        #expect(uploaded.isUploaded)
        #expect(uploaded.logReference == "GL1TEST")
        #expect(uploaded.uploadedAt != nil)

        let csrf = try #require(seen.request("csrf"))
        #expect(csrf.headers["cookie"]?.contains("gspkauth=secret") == true)
        #expect(csrf.headers["authorization"] == "bearer T0K")
        let log = try #require(seen.request("log"))
        #expect(log.method == "POST")
        #expect(log.query["batch"] == "1")
        #expect(log.headers["csrf-token"] == "CSRF-1")
        #expect(log.headers["content-type"] == "application/json")
        let body = try #require(try JSONSerialization.jsonObject(with: log.body) as? [String: Any])
        let entry = try #require(body["0"] as? [String: Any])
        #expect(entry["referenceCode"] as? String == "GC1ABCD")
        #expect((entry["body"] as? [String: Any])?["logType"] as? Int == 2)
    }

    @Test func aRefusedLogSaysWhatTheServerSaid() async throws {
        let server = try TinyHTTPServer { request in
            switch request.path {
            case "/account/oauth/token":
                return .init(json: #"{"token_type":"bearer","access_token":"T0K","expires_in":3600}"#)
            case "/api/auth/csrf":
                return .init(json: #"{"csrfToken":"CSRF-1"}"#)
            default:
                return .init(json: #"[{"error":{"json":{"message":"Log type not allowed"}}}]"#)
            }
        }
        try await server.start()
        defer { server.stop() }

        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "secret")),
                                   addresses: .init(web: server.baseURL, imageCDN: server.baseURL))
        let provider = GCWebProvider(session: session)
        let draft = LogDraft(cacheCode: "GC1", date: Date(), type: .found, text: "Text")
        await #expect(throws: GCWebError.logRefused("Log type not allowed")) {
            try await provider.upload(draft, isPremiumMember: false)
        }
    }

    @Test func anEmptyLogNeverLeavesTheApp() async throws {
        let server = try TinyHTTPServer { _ in .init(status: 500, json: "should not be asked") }
        try await server.start()
        defer { server.stop() }
        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "secret")),
                                   addresses: .init(web: server.baseURL, imageCDN: server.baseURL))
        let provider = GCWebProvider(session: session)
        await #expect(throws: GCWebError.logIncomplete("Das Log hat noch keinen Text.")) {
            try await provider.createLog(.init(cacheCode: "GC1", type: .found, date: Date(), text: "   "))
        }
    }

    @Test func aCacheThatIsNotFromGeocachingComIsNotPosted() async throws {
        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "secret")))
        let provider = GCWebProvider(session: session)
        let draft = LogDraft(cacheCode: "OC1234", date: Date(), type: .found, text: "Gefunden")
        await #expect(throws: GCWebError.logIncomplete("OC1234 ist kein Cache von geocaching.com.")) {
            try await provider.upload(draft, isPremiumMember: false)
        }
    }

    /// Keeps the requests the test server saw, so the test can look at them afterwards.
    private final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var requests: [String: TinyHTTPServer.Request] = [:]

        func note(_ name: String, _ request: TinyHTTPServer.Request) {
            lock.withLock { requests[name] = request }
        }

        func request(_ name: String) -> TinyHTTPServer.Request? { lock.withLock { requests[name] } }
    }
}
