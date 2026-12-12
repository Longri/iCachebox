import Foundation
import Testing
@testable import CacheboxCore

// Everything below is made up: the pages, the JSON, the codes. Where a test goes over HTTP it runs
// against a test server on 127.0.0.1. Nothing here talks to geocaching.com.

@Suite struct GCWebTrackableTests {
    private let web = URL(string: "https://www.geocaching.com")!

    // MARK: - Addresses

    @Test func theAddressesAreTheOnesTheWebsiteUses() {
        #expect(GCWebTrackable.inventoryURL(web: web).absoluteString
                == "https://www.geocaching.com/api/proxy/trackables?inCollection=false&inInventory=true&take=50&skip=0")
        #expect(GCWebTrackable.cacheInventoryURL(cacheCode: "GCB157", web: web, take: 50, skip: 50)
                .absoluteString
                == "https://www.geocaching.com/api/proxy/web/v1/trackables/geocache/GCB157?take=50&skip=50")
        #expect(GCWebTrackable.detailsURL(tracker: "TB1ABCD", web: web).absoluteString
                == "https://www.geocaching.com/track/details.aspx?tracker=TB1ABCD")
        #expect(GCWebTrackable.logPageURL(code: "TB1ABCD", web: web).absoluteString
                == "https://www.geocaching.com/live/trackable/TB1ABCD/log")
        #expect(GCWebTrackable.createLogURL(web: web).absoluteString
                == "https://www.geocaching.com/api/live/v1/trpc/web.logs.createTrackableLog?batch=1")
        #expect(GCWebTrackable.updateLogURL(web: web).absoluteString
                == "https://www.geocaching.com/api/live/v1/trpc/web.logs.updateTrackableLog?batch=1")
        #expect(GCWebTrackable.deleteLogURL(web: web).absoluteString
                == "https://www.geocaching.com/api/live/v1/trpc/web.logs.deleteTrackableLog?batch=1")
    }

    /// The tracking number under the tag is not a `TB…` code, and the app has to tell them apart: the
    /// page takes both, but only one of them may be shown around.
    @Test func aTrackingNumberIsNotATrackableCode() {
        #expect(Trackable.isTrackableCode("TB1ABCD"))
        #expect(Trackable.isTrackableCode("tb7xyz9"))
        #expect(!Trackable.isTrackableCode("TB1ILOS"))      // I, L, O, S and U never occur in a code
        #expect(!Trackable.isTrackableCode("GC1ABCD"))
        #expect(!Trackable.isTrackableCode("TB"))
        #expect(!Trackable.isTrackableCode("GEHEIM12"))
    }

    @Test func theTrackingCodeIsNeverShownInFull() {
        let trackable = Trackable(code: "TB1ABCD", name: "Reiselustig", trackingCode: "ABC123")
        #expect(trackable.hasTrackingCode)
        #expect(trackable.maskedTrackingCode == "••••23")
        #expect(Trackable(code: "TB1ABCD", name: "x").maskedTrackingCode.isEmpty)
    }

    // MARK: - The JSON interface

    private static let inventoryJSON = """
        [{"referenceCode":"TB1ABCD","name":"Reiselustiger Bär","iconUrl":"/images/wpttypes/21.gif",
          "trackingNumber":"GEHEIM1","distanceTraveledInKilometers":1234.5,
          "currentGoal":"Nach Island","description":"Ein kleiner Bär.","isMissing":false,"isActive":true,
          "isLocked":false,"trackableType":{"id":21,"name":"Travel Bug Dog Tag","imageName":"21.gif"},
          "owner":{"userName":"Ottilie"},"holder":{"userName":"Testerin"}},
         {"referenceCode":"TB2EFGH","name":"M\\u00fcnze","trackingNumber":"GEHEIM2","isActive":false},
         {"name":"ohne Code"}]
        """

    @Test func readsTheOwnInventory() throws {
        let page = try GCWebTrackable.inventory(Data(Self.inventoryJSON.utf8), isInInventory: true)
        #expect(page.total == nil)
        #expect(page.trackables.count == 2)              // the entry without a code is dropped
        let bear = page.trackables[0]
        #expect(bear.code == "TB1ABCD")
        #expect(bear.name == "Reiselustiger Bär")
        #expect(bear.trackingCode == "GEHEIM1")
        #expect(bear.isInInventory)
        #expect(bear.type == "Travel Bug Dog Tag")
        #expect(bear.owner == "Ottilie")
        #expect(bear.holder == "Testerin")
        #expect(bear.goal == "Nach Island")
        #expect(bear.distanceKilometres == 1234.5)
        #expect(!bear.isArchived)
        #expect(page.trackables[1].name == "Münze")
        #expect(page.trackables[1].isArchived)           // isActive = false
    }

    @Test func readsWhatLiesInACache() throws {
        let json = """
            {"total":2,"data":[{"referenceCode":"TB1ABCD","name":"Bär"},
                               {"referenceCode":"TB2EFGH","name":"Münze"}]}
            """
        let page = try GCWebTrackable.inventory(Data(json.utf8), cacheCode: "GCB157")
        #expect(page.total == 2)
        #expect(page.trackables.map(\.code) == ["TB1ABCD", "TB2EFGH"])
        #expect(page.trackables.allSatisfy { $0.cacheCode == "GCB157" })
        // nobody but the holder gets the number under the tag
        #expect(page.trackables.allSatisfy { $0.trackingCode.isEmpty })
    }

    @Test func aListOfAnotherShapeStopsInsteadOfGuessing() {
        #expect(throws: GCWebError.parserChanged("Trackable-Liste ist kein JSON")) {
            try GCWebTrackable.inventory(Data("<html>".utf8))
        }
        #expect(throws: GCWebError.parserChanged("Trackable-Liste hat eine andere Form")) {
            try GCWebTrackable.inventory(Data(#"{"items":[]}"#.utf8))
        }
    }

    // MARK: - The trackable's own page

    /// An invented page with the marks the real one carries (the element ids of geocaching.com's old
    /// ASP.NET pages, as c:geo reads them).
    private static let detailsPage = """
        <html><head><title> (TB1ABCD) Reiselustiger Bär</title></head><body>
        <h2><img id="ctl00_ContentBody_BugTypeImage" class="TravelBugHeaderIcon"
             src="/images/wpttypes/21.gif" alt="Travel Bug Dog Tag">
            <span id="ctl00_ContentBody_lbHeading">Reiselustiger B&#228;r</span></h2>
        <p>Use <span class="CoordInfoCode">TB1ABCD</span> to reference this item.</p>
        <dl>
          <dt>Owner:</dt>
          <dd><a id="ctl00_ContentBody_BugDetails_BugOwner"
                 href="https://www.geocaching.com/p/?guid=aaa-bbb">Ottilie</a></dd>
          <dt>Current Location:</dt>
          <dd><a id="ctl00_ContentBody_BugDetails_BugLocation" title="Im Wald" data-name="Im Wald"
                 data-status="Cache" href="https://www.geocaching.com/geocache/GCB157">Im Wald</a></dd>
          <dt>Origin:</dt>
          <dd><span id="ctl00_ContentBody_BugDetails_BugOrigin">Hamburg, Germany</span></dd>
          <dt>Released:</dt>
          <dd><span id="ctl00_ContentBody_BugDetails_BugReleaseDate">Saturday, 28 March 2009</span></dd>
        </dl>
        <p>(1.234,5km<span> travelled</span>) <a href="map_gm.aspx">View Map</a></p>
        <div id="TrackableGoal"><h3>Current Goal</h3><p>Nach Island reisen.</p></div>
        <div id="TrackableDetails"><h3>About This Item</h3>
          <p><img id="ctl00_ContentBody_BugDetails_BugImage" class="BugImage"
                  src="https://img.geocaching.com/display/track/abc.jpg"></p>
          <p>Ein kleiner <b>B&#228;r</b> aus Filz.</p></div> <div class="Clear"></div>
        <table class="TrackableItemLogTable Table">
         <tr class="Data BorderTop AlternatingRow">
          <th><img src="/images/logtypes/13.png" alt="Retrieved It From a Cache">&nbsp;11/27/2026</th>
          <td><a href="/p/?guid=ccc-ddd">Testerin</a> retrieved it from
              <a href="https://www.geocaching.com/geocache/GCB157">Im Wald</a></td>
          <td><a href="/live/log/TL00001">visit log</a></td>
         </tr>
         <tr><td><div class="TrackLogText"><p>Mitgenommen, danke!</p></div></td></tr>
         <tr class="Data BorderTop">
          <th><img src="/images/logtypes/48.png" alt="Discovered It">&nbsp;11/20/2026</th>
          <td><a href="/p/?guid=eee-fff">Wanderer</a> discovered it</td>
          <td><a href="/live/log/TL00002">visit log</a></td>
         </tr>
         <tr><td><div class="TrackLogText">Sch&#246;nes Teil.</div></td></tr>
        </table>
        </body></html>
        """

    /// A relative picture address belongs to the host that served the page - otherwise a test server
    /// would hand out pictures of the real geocaching.com, and the app would go there behind its back.
    @Test func picturesComeFromTheHostThatServedThePage() throws {
        let test = URL(string: "http://localhost:8099")!
        let trackable = try #require(GCWebTrackable.details(in: Self.detailsPage, tracker: "TB1ABCD",
                                                            dateFormat: "MM/dd/yyyy", web: test))
        #expect(trackable.iconURL == "http://localhost:8099/images/wpttypes/21.gif")
        // an address that is whole already is left alone
        #expect(trackable.imageURL == "https://img.geocaching.com/large/track/abc.jpg")

        let json = Data(#"[{"referenceCode":"TB1ABCD","name":"B","iconUrl":"/images/wpt.gif"}]"#.utf8)
        let read = try GCWebTrackable.inventory(json, isInInventory: true, web: test)
        #expect(read.trackables.first?.iconURL == "http://localhost:8099/images/wpt.gif")
    }

    @Test func readsEverythingOffTheTrackablePage() throws {
        let trackable = try #require(GCWebTrackable.details(in: Self.detailsPage, tracker: "TB1ABCD",
                                                            dateFormat: "MM/dd/yyyy"))
        #expect(trackable.code == "TB1ABCD")
        #expect(trackable.name == "Reiselustiger Bär")
        #expect(trackable.type == "Travel Bug Dog Tag")
        #expect(trackable.iconURL == "https://www.geocaching.com/images/wpttypes/21.gif")
        #expect(trackable.owner == "Ottilie")
        #expect(trackable.origin == "Hamburg, Germany")
        // the box's own heading ("Current Goal") does not run into the text
        #expect(trackable.goal == "Nach Island reisen.")
        #expect(!trackable.details.contains("About This Item"))
        #expect(trackable.details.contains("Ein kleiner Bär aus Filz."))
        #expect(trackable.imageURL == "https://img.geocaching.com/large/track/abc.jpg")
        #expect(trackable.spotted == .cache)
        #expect(trackable.spottedName == "Im Wald")
        #expect(trackable.cacheCode == "GCB157")
        #expect(trackable.distanceKilometres == 1234.5)
        #expect(!trackable.isLocked)
        #expect(!trackable.isArchived)
        // the user asked with the public code, so no tracking number was learned
        #expect(trackable.trackingCode.isEmpty)

        var released = Calendar(identifier: .gregorian)
        released.timeZone = TimeZone(identifier: "UTC")!
        let day = released.dateComponents([.year, .month, .day], from: try #require(trackable.released))
        #expect(day.year == 2009 && day.month == 3 && day.day == 28)
    }

    /// Asking with the secret number is how a finder who only has the tag gets anywhere - and then the
    /// app may keep that number, because the user plainly has the trackable in hand.
    @Test func askingWithTheSecretNumberKeepsIt() throws {
        let trackable = try #require(GCWebTrackable.details(in: Self.detailsPage, tracker: "geheim1",
                                                            dateFormat: "MM/dd/yyyy"))
        #expect(trackable.code == "TB1ABCD")
        #expect(trackable.trackingCode == "GEHEIM1")
    }

    @Test func readsTheLogsOfATrackable() throws {
        let logs = GCWebTrackable.logs(in: Self.detailsPage, trackableCode: "TB1ABCD",
                                       dateFormat: "MM/dd/yyyy")
        #expect(logs.count == 2)
        #expect(logs[0].id == "TL00001")
        #expect(logs[0].type == .retrieved)
        #expect(logs[0].author == "Testerin")
        #expect(logs[0].cacheCode == "GCB157")
        #expect(logs[0].cacheName == "Im Wald")
        #expect(logs[0].text == "<p>Mitgenommen, danke!</p>")   // HTML, as a cache log keeps it
        #expect(logs[1].id == "TL00002")
        #expect(logs[1].type == .discovered)
        #expect(logs[1].author == "Wanderer")
        #expect(logs[1].cacheCode.isEmpty)
        #expect(logs[1].text == "Sch&#246;nes Teil.")
    }

    @Test func aPageWithoutATrackableGivesNothing() {
        #expect(GCWebTrackable.details(in: "<html>nichts</html>", dateFormat: "MM/dd/yyyy") == nil)
        #expect(GCWebTrackable.logs(in: "<html>nichts</html>", trackableCode: "TB1ABCD",
                                    dateFormat: "MM/dd/yyyy").isEmpty)
    }

    @Test func findsTheCacheATrackableLiesInOnItsLogPage() {
        let page = """
            <script>{"props":{"pageProps":{"trackable":{"referenceCode":"TB1ABCD"},
            "currentGeocache":{"id":42,"referenceCode":"GCB157","name":"Im Wald"},"_sentry":1}}}</script>
            """
        #expect(GCWebTrackable.currentGeocache(in: page) == "GCB157")
        #expect(GCWebTrackable.currentGeocache(in: "<html>nichts</html>") == nil)
    }

    // MARK: - What may be logged

    @Test func offersTheLogTypesCacheboxOffers() {
        let inCache = Trackable(code: "TB1ABCD", name: "Bär", cacheCode: "GCB157")
        #expect(trackableLogTypes(for: inCache, user: "Testerin") == [.note, .markMissing])

        var withCode = inCache
        withCode.trackingCode = "GEHEIM1"
        #expect(trackableLogTypes(for: withCode, user: "Testerin")
                == [.note, .markMissing, .retrieved, .discovered])

        let mine = Trackable(code: "TB1ABCD", name: "Bär", isInInventory: true, holder: "Testerin")
        #expect(trackableLogTypes(for: mine, user: "Testerin")
                == [.note, .dropped, .visited, .markMissing, .moveToCollection, .moveToInventory])

        let elsewhere = Trackable(code: "TB1ABCD", name: "Bär", holder: "Wanderer")
        #expect(trackableLogTypes(for: elsewhere, user: "Testerin")
                == [.note, .markMissing, .moveToCollection, .moveToInventory])
        var elsewhereWithCode = elsewhere
        elsewhereWithCode.trackingCode = "GEHEIM1"
        #expect(trackableLogTypes(for: elsewhereWithCode, user: "Testerin").contains(.grabbed))

        var locked = mine
        locked.isLocked = true
        #expect(trackableLogTypes(for: locked, user: "Testerin").isEmpty)
    }

    @Test func theLogTypeIdsAreTheOnesGeocachingComUses() {
        #expect(TrackableLogType.note.gcLogTypeID == 4)
        #expect(TrackableLogType.discovered.gcLogTypeID == 48)
        #expect(TrackableLogType.visited.gcLogTypeID == 75)
        #expect(TrackableLogType.dropped.gcLogTypeID == 14)
        #expect(TrackableLogType.grabbed.gcLogTypeID == 19)
        #expect(TrackableLogType.retrieved.gcLogTypeID == 13)
        #expect(TrackableLogType.markMissing.gcLogTypeID == 16)
        #expect(TrackableLogType.archived.gcLogTypeID == 5)
        for type in TrackableLogType.allCases {
            #expect(TrackableLogType(gcLogTypeID: type.gcLogTypeID) == type)
        }
    }

    // MARK: - The body of a log

    @Test func theBodyCarriesTypeTextAndDate() throws {
        let post = GCWebTrackable.Post(trackableCode: "TB1ABCD", type: .discovered,
                                       date: Date(timeIntervalSince1970: 1_764_000_000),
                                       text: "Gesehen!", trackingCode: "GEHEIM1")
        let json = try object(GCWebTrackable.createLogBody(post))
        let entry = try #require(json["0"] as? [String: Any])
        #expect(entry["referenceCode"] as? String == "TB1ABCD")
        let body = try #require(entry["body"] as? [String: Any])
        #expect(body["logType"] as? Int == 48)
        #expect(body["logText"] as? String == "Gesehen!")
        #expect(body["trackingCode"] as? String == "GEHEIM1")
        #expect((body["images"] as? [Any])?.isEmpty == true)
        // only a "retrieved" log names a cache
        #expect(body["geocacheReferenceCode"] == nil)
    }

    @Test func onlyALogThatHappensAtACacheNamesOne() throws {
        var post = GCWebTrackable.Post(trackableCode: "TB1ABCD", type: .retrieved, date: Date(),
                                       text: "Mitgenommen", trackingCode: "GEHEIM1",
                                       cacheCode: "GCB157")
        for type in [TrackableLogType.retrieved, .dropped, .visited, .discovered] {
            post.type = type
            let entry = try #require(try object(GCWebTrackable.createLogBody(post))["0"] as? [String: Any])
            #expect((entry["body"] as? [String: Any])?["geocacheReferenceCode"] as? String == "GCB157")
        }
        for type in [TrackableLogType.note, .grabbed, .markMissing, .archived] {
            post.type = type
            let entry = try #require(try object(GCWebTrackable.createLogBody(post))["0"] as? [String: Any])
            #expect((entry["body"] as? [String: Any])?["geocacheReferenceCode"] == nil)
        }
    }

    /// The page writes numbers in whichever language the account is set to.
    @Test func readsADistanceInEitherLanguage() {
        #expect(GCWebTrackable.number("1.234,5") == 1234.5)
        #expect(GCWebTrackable.number("1,234.5") == 1234.5)
        #expect(GCWebTrackable.number("1234.5") == 1234.5)
        #expect(GCWebTrackable.number("12,5") == 12.5)
        #expect(GCWebTrackable.number("1.234") == 1234)         // three digits group thousands
        #expect(GCWebTrackable.number("1,234") == 1234)
        #expect(GCWebTrackable.number("7") == 7)
        #expect(GCWebTrackable.number("") == nil)
    }

    @Test func aLogWithoutATrackingCodeDoesNotSendTheField() throws {
        let post = GCWebTrackable.Post(trackableCode: "TB1ABCD", type: .note, date: Date(), text: "Hallo")
        let entry = try #require(try object(GCWebTrackable.createLogBody(post))["0"] as? [String: Any])
        #expect((entry["body"] as? [String: Any])?["trackingCode"] == nil)
    }

    @Test func changingALogPutsItsOwnCodeInFront() throws {
        let post = GCWebTrackable.Post(trackableCode: "TB1ABCD", type: .note, date: Date(), text: "Neu")
        let entry = try #require(
            try object(GCWebTrackable.updateLogBody(post, logReference: "TL00001"))["0"] as? [String: Any])
        #expect(entry["referenceCode"] as? String == "TL00001")
    }

    /// The one place a cache log touches trackables: what happens to the ones the user carries.
    @Test func aCacheLogSaysWhatHappensToTheInventory() throws {
        let post = GCWebLog.Post(cacheCode: "GCB157", type: .found, date: Date(), text: "Gefunden",
                                 trackableActions: [.init(code: "TB1ABCD", type: .visited),
                                                    .init(code: "TB2EFGH", type: .dropped)])
        let entry = try #require(try object(GCWebLog.createLogBody(post))["0"] as? [String: Any])
        let list = try #require((entry["body"] as? [String: Any])?["trackables"] as? [[String: Any]])
        #expect(list.count == 2)
        #expect(list[0]["trackableCode"] as? String == "TB1ABCD")
        #expect(list[0]["trackableLogTypeId"] as? Int == 75)
        #expect(list[1]["trackableLogTypeId"] as? Int == 14)

        // without a choice the field stays an empty array, as the website sends it
        let plain = GCWebLog.Post(cacheCode: "GCB157", type: .found, date: Date(), text: "Gefunden")
        let plainEntry = try #require(try object(GCWebLog.createLogBody(plain))["0"] as? [String: Any])
        #expect(((plainEntry["body"] as? [String: Any])?["trackables"] as? [Any])?.isEmpty == true)
    }

    private func object(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    // MARK: - The whole way over real HTTP against a test server

    @Test func fetchesInventoryDetailsAndLogsOverTheWire() async throws {
        let server = try TinyHTTPServer { request in
            switch request.path {
            case "/account/oauth/token":
                return .init(json: #"{"token_type":"bearer","access_token":"T0K","expires_in":3600}"#)
            case "/api/proxy/trackables":
                return .init(json: Self.inventoryJSON)
            case "/api/proxy/web/v1/trackables/geocache/GCB157":
                return .init(json: #"{"total":1,"data":[{"referenceCode":"TB1ABCD","name":"Bär"}]}"#)
            case "/track/details.aspx":
                return .init(json: Self.detailsPage, contentType: "text/html; charset=utf-8")
            default:
                return .init(status: 404, json: "nope")
            }
        }
        try await server.start()
        defer { server.stop() }
        let provider = Self.provider(server)

        let inventory = try await provider.inventory()
        #expect(inventory.map(\.code) == ["TB1ABCD", "TB2EFGH"])
        #expect(inventory[0].trackingCode == "GEHEIM1")

        let inCache = try await provider.trackables(cacheCode: "GCB157")
        #expect(inCache.map(\.code) == ["TB1ABCD"])

        let found = try await provider.trackable(tracker: "TB1ABCD")
        #expect(found.trackable.name == "Reiselustiger Bär")
        #expect(found.logs.count == 2)
    }

    @Test func postsATrackableLogOverTheWire() async throws {
        let seen = Seen()
        let server = try TinyHTTPServer { request in
            switch request.path {
            case "/account/oauth/token":
                return .init(json: #"{"token_type":"bearer","access_token":"T0K","expires_in":3600}"#)
            case "/api/auth/csrf":
                return .init(json: #"{"csrfToken":"CSRF-1"}"#)
            case "/api/live/v1/trpc/web.logs.createTrackableLog":
                seen.note("log", request)
                return .init(json: #"[{"result":{"data":{"logReferenceCode":"TL00009"}}}]"#)
            default:
                seen.note("extra", request)
                return .init(status: 404, json: "nope")
            }
        }
        try await server.start()
        defer { server.stop() }

        let posted = try await Self.provider(server).createTrackableLog(
            .init(trackableCode: "TB1ABCD", type: .discovered, date: Date(), text: "Gesehen!",
                  trackingCode: "GEHEIM1"))
        #expect(posted.referenceCode == "TL00009")
        let log = try #require(seen.request("log"))
        #expect(log.method == "POST")
        #expect(log.headers["csrf-token"] == "CSRF-1")
        #expect(log.query["batch"] == "1")
        #expect(String(decoding: log.body, as: UTF8.self).contains("GEHEIM1"))
        #expect(seen.request("extra") == nil)
    }

    /// A "retrieved" log has to name the cache the trackable came out of. When the caller does not know
    /// it, the log page does - and that is one extra request, not a refusal.
    @Test func aRetrievedLogAsksThePageWhichCacheItCameFrom() async throws {
        let seen = Seen()
        let server = try TinyHTTPServer { request in
            switch request.path {
            case "/account/oauth/token":
                return .init(json: #"{"token_type":"bearer","access_token":"T0K","expires_in":3600}"#)
            case "/api/auth/csrf":
                return .init(json: #"{"csrfToken":"C"}"#)
            case "/live/trackable/TB1ABCD/log":
                seen.note("page", request)
                return .init(json: #"<script>{"currentGeocache":{"referenceCode":"GCB157"}}</script>"#,
                             contentType: "text/html; charset=utf-8")
            case "/api/live/v1/trpc/web.logs.createTrackableLog":
                seen.note("log", request)
                return .init(json: #"[{"result":{"data":{"logReferenceCode":"TL00010"}}}]"#)
            default:
                return .init(status: 404, json: "nope")
            }
        }
        try await server.start()
        defer { server.stop() }

        _ = try await Self.provider(server).createTrackableLog(
            .init(trackableCode: "TB1ABCD", type: .retrieved, date: Date(), text: "Mitgenommen",
                  trackingCode: "GEHEIM1"))
        #expect(seen.request("page") != nil)
        #expect(String(decoding: try #require(seen.request("log")).body, as: UTF8.self)
                .contains("GCB157"))
    }

    /// Nothing goes out that geocaching.com would refuse anyway.
    @Test func anIncompleteLogNeverLeavesTheApp() async throws {
        let server = try TinyHTTPServer { _ in .init(status: 500, json: "should not be asked") }
        try await server.start()
        defer { server.stop() }
        let provider = Self.provider(server)

        await #expect(throws: GCWebError.logIncomplete("Das Log hat noch keinen Text.")) {
            try await provider.createTrackableLog(
                .init(trackableCode: "TB1ABCD", type: .note, date: Date(), text: "   "))
        }
        await #expect(throws: GCWebError.logIncomplete(
            "„Entdeckt“ geht nur mit der Nummer unter dem Anhänger.")) {
            try await provider.createTrackableLog(
                .init(trackableCode: "TB1ABCD", type: .discovered, date: Date(), text: "Gesehen"))
        }
        await #expect(throws: GCWebError.logIncomplete("„Abgelegt“ braucht einen Cache.")) {
            try await provider.createTrackableLog(
                .init(trackableCode: "TB1ABCD", type: .dropped, date: Date(), text: "Abgelegt"))
        }
        await #expect(throws: GCWebError.logIncomplete("Das Log hat keine Kennung von geocaching.com.")) {
            try await provider.deleteTrackableLog("GL1TEST")
        }
    }

    private static func provider(_ server: TinyHTTPServer) -> GCWebProvider {
        GCWebProvider(session: GCWebSession(
            store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "secret")),
            addresses: .init(web: server.baseURL, imageCDN: server.baseURL)))
    }

    private final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var requests: [String: TinyHTTPServer.Request] = [:]
        func note(_ name: String, _ request: TinyHTTPServer.Request) {
            lock.withLock { requests[name] = request }
        }
        func request(_ name: String) -> TinyHTTPServer.Request? { lock.withLock { requests[name] } }
    }
}
