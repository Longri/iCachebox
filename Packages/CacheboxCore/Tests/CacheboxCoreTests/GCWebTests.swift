import Foundation
import Testing
@testable import CacheboxCore

// All fixtures below are made up. They are shaped like the answers c:geo's sources describe, but hold no
// data of a real account or a real cache.

private let serverParameters = """
var serverParameters = {
    "user:info": {"username":"Testerin","referenceCode":"PR1TEST","userType":"Premium","isLoggedIn":true,
                  "dateFormat":"dd.MM.yyyy","publicGuid":"11111111-2222-3333-4444-555555555555",
                  "avatarUrl":"https://img.geocaching.com/avatar/abc.jpg"},
    "app:options": {"localRegion":"de-DE"}
};
"""

private let logbookJSON = """
{"status":"success","data":[
 {"LogID":987654321,"LogType":"Found it","Visited":"24.11.2026","UserName":"Finderin",
  "AccountGuid":"aaaa-bbbb","LogText":"Schöner Cache, danke!","LatLonString":"",
  "GeocacheFindCount":1234,"FavoritePointUsed":true,
  "Images":[{"ImageGuid":"img-guid-1","ImageID":0,"FileName":"img-guid-1.jpg","Name":"Blick vom Deich",
             "Descr":"Aussicht"},
            {"ImageGuid":"img-guid-2","ImageID":0,"FileName":"img-guid-2.jpg","Name":"Dose",
             "Descr":"Diese Datei stammt von Geocaching® und darf nicht weiter"}]},
 {"LogID":987654322,"LogType":"Write note","Visited":"23.11.2026","UserName":"Wanderer",
  "AccountGuid":"cccc","LogText":"Hier war ich auch.","LatLonString":"N 53° 33.000 E 010° 00.000",
  "GeocacheFindCount":7,"FavoritePointUsed":false,"Images":[]},
 {"LogType":"Found it","Visited":"22.11.2026","UserName":"OhneID","LogText":"x","Images":[]}
]}
"""

private let cachePage = """
<html><body>
<script>var userToken = 'TKN-123-abc';</script>
<span id="ctl00_ContentBody_CacheName">Weserrunde</span>
<div id="cacheDetails"><div id="pnlFavoriteCache"><span class="favorite-value">142</span></div></div>
<li><a href="/seek/gallery.aspx?guid=0e670e6a-4b38-45c7-97b7-fa5da0f367a2">View gallery (42)</a></li>
<ul class="OldWarning">
 <li><a href="https://img.geocaching.com/cache/large/1111f8a1-796a-405b-82ba-8685f2e9f024.jpg"
        class="owner-image" data-title="<strong>Das Versteck</strong>">Das Versteck</a>
     <span class="description">nur im Winter</span></li>
 <li><a href='https://imgcdn.geocaching.com/cache/large/2222f8a1-796a-405b-82ba-8685f2e9f024.png'
        class="owner-image">Hinweisbild&nbsp;2</a></li>
 <li><a href="https://img.geocaching.com/cache/log/large/3333f8a1-796a-405b-82ba-8685f2e9f024.jpg">Logbild</a></li>
</ul>
</body></html>
"""

@Suite("Geocaching-Webseite")
struct GCWebParserTests {
    @Test func readsTheSignedInUserFromTheServerParameters() throws {
        let user = try #require(GCWebParser.serverParameters(serverParameters))
        #expect(user.username == "Testerin")
        #expect(user.isLoggedIn)
        #expect(user.dateFormat == "dd.MM.yyyy")
        #expect(user.isPremium)
    }

    @Test func seesTheSignInPage() {
        #expect(GCWebParser.isSignInPage(Data("<form name=\"SignInForm\"><input></form>".utf8)))
        #expect(!GCWebParser.isSignInPage(Data(cachePage.utf8)))
    }

    @Test func findsTheTokenAndTheGalleryOnTheCachePage() throws {
        #expect(GCWebParser.userToken(in: cachePage) == "TKN-123-abc")
        let gallery = try #require(GCWebParser.gallery(in: cachePage))
        #expect(gallery.guid == "0e670e6a-4b38-45c7-97b7-fa5da0f367a2")
        #expect(gallery.count == 42)
        #expect(GCWebParser.userToken(in: "<html>nichts</html>") == nil)
    }

    @Test func findsTheGuidInAnOldGPXAddress() {
        #expect(GCWebParser.guid(inURL: "http://www.geocaching.com/seek/cache_details.aspx?guid=abc-123")
                == "abc-123")
        #expect(GCWebParser.guid(inURL: "https://coord.info/GC1ZE") == nil)
    }

    /// Images of the listing come along, log images do not - those come with their log.
    @Test func readsTheListingImagesWithoutTheLogImages() {
        let images = GCWebParser.spoilerImages(in: cachePage, cacheCode: "GC1ZE")
        #expect(images.count == 2)
        #expect(images[0].url.hasSuffix("1111f8a1-796a-405b-82ba-8685f2e9f024.jpg"))
        #expect(images[0].title == "Das Versteck")
        #expect(images[0].kind == .spoiler)
        #expect(images[0].logID == nil)
        #expect(images[1].title == "Hinweisbild 2")
        #expect(images.allSatisfy { !$0.url.contains("/cache/log/") })
        #expect(images.map(\.sortIndex) == [0, 1])
    }

    @Test func readsLogsAndTheirImages() throws {
        let book = try GCWebParser.logbook(Data(logbookJSON.utf8), cacheCode: "GC1ZE",
                                           dateFormat: "dd.MM.yyyy",
                                           imageCDN: URL(string: "https://imgcdn.geocaching.com")!)
        // the entry without a LogID is left out instead of being stored under a made-up id
        #expect(book.logs.count == 2)

        let first = book.logs[0]
        #expect(first.id == "987654321")
        #expect(first.type == .found)
        #expect(first.finder == "Finderin")
        #expect(first.findCount == 1234)
        #expect(first.usedFavoritePoint)
        #expect(first.text == "Schöner Cache, danke!")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let day = calendar.dateComponents([.year, .month, .day], from: try #require(first.date))
        #expect(day.year == 2026 && day.month == 11 && day.day == 24)

        // coordinates of a log go in front of its text
        #expect(book.logs[1].text.hasPrefix("N 53° 33.000 E 010° 00.000\n\n"))

        #expect(book.images.count == 2)
        #expect(book.images[0].id == "img-guid-1")
        #expect(book.images[0].logID == "987654321")
        #expect(book.images[0].kind == .log)
        #expect(book.images[0].url == "https://imgcdn.geocaching.com/cache/log/large/img-guid-1.jpg")
        #expect(book.images[0].detail == "Aussicht")
        // the server's own copyright line is no description
        #expect(book.images[1].detail.isEmpty)
    }

    /// A date in another format than the account's still arrives.
    @Test func readsADateInAnotherFormat() throws {
        let book = try GCWebParser.logbook(Data(logbookJSON.utf8), cacheCode: "GC1ZE",
                                           dateFormat: "MM/dd/yyyy",
                                           imageCDN: URL(string: "https://imgcdn.geocaching.com")!)
        #expect(book.logs[0].date != nil)
    }

    @Test func stopsWhenTheAnswerIsNotTheLogbookAnyMore() {
        #expect(throws: GCWebError.parserChanged("Logbuch ist kein JSON")) {
            try GCWebParser.logbook(Data("<html>Wartung</html>".utf8), cacheCode: "GC1ZE",
                                    dateFormat: "MM/dd/yyyy", imageCDN: URL(string: "https://x")!)
        }
        #expect(throws: GCWebError.parserChanged("Logbuch meldet „error“")) {
            try GCWebParser.logbook(Data(#"{"status":"error"}"#.utf8), cacheCode: "GC1ZE",
                                    dateFormat: "MM/dd/yyyy", imageCDN: URL(string: "https://x")!)
        }
    }

    @Test func buildsTheLogbookAddressLikeTheWebsiteWantsIt() {
        let url = GCWebParser.logbookURL(token: "TKN", take: 35,
                                         web: URL(string: "https://www.geocaching.com")!)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let values = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
        #expect(url.path == "/seek/geocache.logbook")
        #expect(values == ["tkn": "TKN", "idx": "1", "num": "35", "decrypt": "false"])
    }
}

@Suite("Geocaching-Web-Sitzung")
struct GCWebSessionTests {
    private func session(_ answers: [StubHTTPClient.Answer],
                         cookie: GCWebCookie? = GCWebCookie(value: "cookie-value"))
        -> (GCWebSession, StubHTTPClient) {
        let http = StubHTTPClient(answers)
        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: cookie), http: http)
        return (session, http)
    }

    @Test func sendsTheCookieAndItsOwnName() async throws {
        let (session, http) = session([.init(json: serverParameters)])
        let user = try await session.user()
        #expect(user.username == "Testerin")
        let request = try #require(await http.requests().first)
        #expect(request.value(forHTTPHeaderField: "Cookie") == "gspkauth=cookie-value")
        // never the name of another client
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "iCacheBox")
    }

    @Test func saysSoWhenNobodyIsSignedIn() async {
        let (session, http) = session([], cookie: nil)
        await #expect(throws: GCWebError.notSignedIn) { try await session.user() }
        #expect(await http.requestCount() == 0)
    }

    /// An expired session answers with the sign-in page and status 200.
    @Test func seesAnExpiredSession() async {
        let (session, _) = session([.init(json: "<form name=\"SignInForm\"></form>")])
        let error = await #expect(throws: GCWebError.self) { try await session.user() }
        #expect(error?.isSessionExpired == true)
    }

    /// 429 is passed on with its waiting time; nothing is tried again by itself.
    @Test func passesTheRateLimitOn() async {
        let (session, http) = session([.init(status: 429, headers: ["Retry-After": "120"])])
        await #expect(throws: GCWebError.rateLimited(retryAfter: 120)) { try await session.user() }
        #expect(await http.requestCount() == 1)
    }

    @Test func doesNotTryAgainAfterARefusal() async {
        let (session, http) = session([.init(status: 403)])
        await #expect(throws: GCWebError.forbidden) { try await session.user() }
        #expect(await http.requestCount() == 1)
    }

    /// A sign-in only counts once the server confirms it, and only then is the cookie kept.
    @Test func keepsTheCookieOnlyAfterTheServerConfirmedIt() async throws {
        let store = GCWebMemoryCookieStore()
        let http = StubHTTPClient([.init(json: "<form name=\"SignInForm\"></form>"),
                                   .init(json: serverParameters)])
        let session = GCWebSession(store: store, http: http)

        let error = await #expect(throws: GCWebError.self) {
            try await session.signIn(cookie: GCWebCookie(value: "kaputt"))
        }
        #expect(error?.isSessionExpired == true)
        #expect(try store.load() == nil)

        let user = try await session.signIn(cookie: GCWebCookie(value: "gut"))
        #expect(user.username == "Testerin")
        #expect(try store.load()?.value == "gut")
    }
}

@Suite("Logs und Bilder holen")
struct GCWebProviderTests {
    @Test func readsTheCachePageAndTheLogbookInTwoRequests() async throws {
        let http = StubHTTPClient([.init(json: cachePage),          // cache page
                                   .init(json: serverParameters),   // date format of the account
                                   .init(json: logbookJSON)])       // logbook
        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "c")), http: http)
        let fetched = try await GCWebProvider(session: session).fetch(cacheCode: "GC1ZE")

        #expect(fetched.logs.count == 2)
        #expect(fetched.logImages.count == 2)
        #expect(fetched.spoilers.count == 2)
        #expect(fetched.galleryCount == 42)

        let urls = await http.requests().compactMap(\.url?.path)
        #expect(urls.contains("/geocache/GC1ZE"))
        #expect(urls.contains("/seek/geocache.logbook"))
    }

    /// Refreshing a whole list asks for the page alone - one request per cache, no logbook.
    @Test func readsThePageAloneWithoutTheLogbook() async throws {
        let http = StubHTTPClient([.init(json: cachePage),          // cache page
                                   .init(json: serverParameters)])  // date format of the account
        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "c")), http: http)
        let fetched = try await GCWebProvider(session: session).fetchPage(cacheCode: "GC1ZE")

        #expect(fetched.logs.isEmpty)
        #expect(fetched.overview.favoritePoints == 142)
        #expect(fetched.overview.name == "Weserrunde")
        #expect(fetched.spoilers.count == 2)

        let urls = await http.requests().compactMap(\.url?.path)
        #expect(urls.contains("/geocache/GC1ZE"))
        #expect(!urls.contains("/seek/geocache.logbook"))
    }

    @Test func alsoReadsTheHeadOfThePageOnAFullRefresh() async throws {
        let http = StubHTTPClient([.init(json: cachePage), .init(json: serverParameters),
                                   .init(json: logbookJSON)])
        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "c")), http: http)
        let fetched = try await GCWebProvider(session: session).fetch(cacheCode: "GC1ZE")
        #expect(fetched.overview.favoritePoints == 142)
        #expect(fetched.logs.count == 2)
    }

    @Test func saysSoWhenTheCachePageIsPremiumOnly() async {
        let http = StubHTTPClient([.init(json: "<div class=\"illustration lock-icon\"></div>")])
        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "c")), http: http)
        await #expect(throws: GCWebError.premiumOnly) {
            try await GCWebProvider(session: session).fetch(cacheCode: "GC1ZE")
        }
    }

    @Test func stopsWhenTheTokenIsGone() async {
        let http = StubHTTPClient([.init(json: "<html>ganz neue Seite</html>")])
        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "c")), http: http)
        await #expect(throws: GCWebError.parserChanged("kein userToken auf der Cache-Seite")) {
            try await GCWebProvider(session: session).fetch(cacheCode: "GC1ZE")
        }
    }
}

@Suite("Bildspeicher")
struct CacheImageStoreTests {
    private func store() -> CacheImageStore {
        CacheImageStore(root: URL(fileURLWithPath: NSTemporaryDirectory())
            .appending(path: "icb-images-\(UUID().uuidString)"))
    }

    @Test func writesAnImageUnderANameOfItsOwn() throws {
        let store = store()
        defer { try? FileManager.default.removeItem(at: store.root) }
        var image = CacheImage(id: "i1", cacheCode: "GC1ZE", logID: "1", kind: .log,
                               url: "https://imgcdn.geocaching.com/cache/log/large/abc.JPG")
        image.fileName = try store.save(Data(repeating: 0xFF, count: 100), for: image)

        #expect(image.fileName?.hasSuffix(".jpg") == true)
        #expect(store.exists(image))
        #expect(try #require(store.fileURL(image)).path.contains("/GC1ZE/"))

        store.delete(fileName: try #require(image.fileName), cacheCode: "GC1ZE")
        #expect(!store.exists(image))
    }

    /// A name from the web never becomes a path.
    @Test func keepsStrangeNamesOutOfThePath() throws {
        let store = store()
        defer { try? FileManager.default.removeItem(at: store.root) }
        let image = CacheImage(id: "i", cacheCode: "../../etc", kind: .spoiler,
                               url: "https://img.geocaching.com/cache/large/x.png")
        #expect(!store.folder(for: image.cacheCode).path.contains(".."))
        #expect(!store.fileName(for: image).contains("/"))
    }
}

@Suite("Logs und Bilder speichern")
struct CacheImageDatabaseTests {
    private func database() throws -> CacheDatabase {
        let database = try Fixture.database()
        try database.upsert(Geocache(code: "GC1ZE", name: "Test",
                                     coordinate: Coordinate(latitude: 53, longitude: 8)))
        return database
    }

    /// The server answers with the newest 35 logs; older ones that are only in the list must stay.
    @Test func keepsOlderLogsThatTheServerNoLongerSends() throws {
        let database = try database()
        let old = CacheLog(id: "1000", cacheCode: "GC1ZE", date: Date(timeIntervalSince1970: 1_000_000),
                           type: .found, finder: "Alt", text: "von 1970")
        try database.upsert(old)
        try database.mergeLogs([CacheLog(id: "2000", cacheCode: "GC1ZE", date: Date(), type: .note,
                                         finder: "Neu", text: "frisch", findCount: 9)])

        let logs = try database.logs(cacheCode: "GC1ZE")
        #expect(logs.map(\.id) == ["2000", "1000"])      // newest first
        #expect(logs[0].findCount == 9)
    }

    /// A changed log (edited by its author) replaces the stored one instead of becoming a second row.
    @Test func replacesALogThatChanged() throws {
        let database = try database()
        try database.upsert(CacheLog(id: "1", cacheCode: "GC1ZE", date: Date(), type: .found,
                                     finder: "A", text: "erst so"))
        try database.mergeLogs([CacheLog(id: "1", cacheCode: "GC1ZE", date: Date(), type: .found,
                                         finder: "A", text: "dann so")])
        let logs = try database.logs(cacheCode: "GC1ZE")
        #expect(logs.count == 1)
        #expect(logs[0].text == "dann so")
    }

    /// A log the user deleted on geocaching.com again has to go here too - `mergeLogs` never deletes.
    @Test func deletesOneLogWithItsImages() throws {
        let database = try database()
        try database.upsert(CacheLog(id: "GL1", cacheCode: "GC1ZE", date: Date(), type: .found,
                                     finder: "A", text: "weg damit"))
        try database.upsert(CacheLog(id: "GL2", cacheCode: "GC1ZE", date: Date(), type: .found,
                                     finder: "B", text: "bleibt"))
        try database.upsert(CacheImage(id: "i1", cacheCode: "GC1ZE", logID: "GL1", kind: .log,
                                       url: "http://x/1.jpg", title: "", detail: "",
                                       fileName: "1.jpg", sortIndex: 0))
        try database.upsert(CacheImage(id: "i2", cacheCode: "GC1ZE", logID: "GL2", kind: .log,
                                       url: "http://x/2.jpg", title: "", detail: "",
                                       fileName: "2.jpg", sortIndex: 0))

        let files = try database.deleteLog(id: "GL1", cacheCode: "GC1ZE")

        #expect(files == ["1.jpg"])                                  // the caller deletes this file
        #expect(try database.logs(cacheCode: "GC1ZE").map(\.id) == ["GL2"])
        #expect(try database.images(cacheCode: "GC1ZE", kind: .log).map(\.id) == ["i2"])
    }

    @Test func countsTheImagesOfEveryLog() throws {
        let database = try database()
        try database.upsert(CacheLog(id: "1", cacheCode: "GC1ZE", date: Date(), type: .found,
                                     finder: "A", text: "mit Bild"))
        try database.upsert(CacheImage(id: "i1", cacheCode: "GC1ZE", logID: "1", kind: .log,
                                       url: "https://imgcdn.geocaching.com/cache/log/large/a.jpg"))
        try database.upsert(CacheImage(id: "s1", cacheCode: "GC1ZE", kind: .spoiler,
                                       url: "https://img.geocaching.com/cache/large/b.jpg"))

        #expect(try database.logs(cacheCode: "GC1ZE")[0].imageCount == 1)
        #expect(try database.images(cacheCode: "GC1ZE", kind: .spoiler).count == 1)
        #expect(try database.logImages(cacheCode: "GC1ZE")["1"]?.count == 1)
    }

    /// A refresh keeps downloaded files and names the files of images that are gone.
    @Test func keepsDownloadedFilesAndReportsTheGoneOnes() throws {
        let database = try database()
        var stays = CacheImage(id: "s1", cacheCode: "GC1ZE", kind: .spoiler,
                               url: "https://img.geocaching.com/cache/large/b.jpg")
        stays.fileName = "aaa.jpg"
        var goes = CacheImage(id: "s2", cacheCode: "GC1ZE", kind: .spoiler,
                              url: "https://img.geocaching.com/cache/large/c.jpg")
        goes.fileName = "bbb.jpg"
        try database.replaceImages([stays, goes], cacheCode: "GC1ZE", kind: .spoiler)

        // the second image is not on the listing any more, a third one came
        let fresh = CacheImage(id: "s3", cacheCode: "GC1ZE", kind: .spoiler,
                               url: "https://img.geocaching.com/cache/large/d.jpg")
        let gone = try database.replaceImages([CacheImage(id: "s1", cacheCode: "GC1ZE", kind: .spoiler,
                                                          url: stays.url, title: "neuer Titel"), fresh],
                                              cacheCode: "GC1ZE", kind: .spoiler)
        #expect(gone == ["bbb.jpg"])
        let images = try database.images(cacheCode: "GC1ZE", kind: .spoiler)
        #expect(images.map(\.id) == ["s1", "s3"])
        #expect(images[0].fileName == "aaa.jpg")      // the file is still there
        #expect(images[0].title == "neuer Titel")
        #expect(images[1].fileName == nil)
    }

    /// A list of the version before this feature keeps its logs and gets the image table.
    @Test func migratesAnOlderList() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "icb-mig-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "v2.db3")
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            let db = try SQLiteConnection(url: url)
            try db.execute("""
                CREATE TABLE caches (code TEXT PRIMARY KEY, name TEXT NOT NULL);
                CREATE TABLE logs (id TEXT PRIMARY KEY, cache_code TEXT NOT NULL, date REAL,
                    type TEXT NOT NULL, finder TEXT NOT NULL DEFAULT '', text TEXT NOT NULL DEFAULT '');
                INSERT INTO caches (code, name) VALUES ('GCX', 'Alt');
                INSERT INTO logs (id, cache_code, date, type, finder, text)
                    VALUES ('5', 'GCX', 0, 'found', 'Alt', 'bleibt');
                PRAGMA user_version = 2;
                """)
        }
        let database = try CacheDatabase(url: url)
        let logs = try database.logs(cacheCode: "GCX")
        #expect(logs.map(\.text) == ["bleibt"])
        #expect(logs[0].findCount == nil)
        #expect(try database.images(cacheCode: "GCX").isEmpty)
    }

    /// A list that went through the removed GCVote step stands at version 3 and must not break.
    @Test func migratesAListFromTheGCVoteDeadEnd() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "icb-mig3-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "v3.db3")
        defer { try? FileManager.default.removeItem(at: folder) }
        do {
            let db = try SQLiteConnection(url: url)
            try db.execute("""
                CREATE TABLE caches (code TEXT PRIMARY KEY, name TEXT NOT NULL,
                    gcvote_rating REAL, gcvote_count INTEGER, gcvote_own REAL);
                CREATE TABLE logs (id TEXT PRIMARY KEY, cache_code TEXT NOT NULL, date REAL,
                    type TEXT NOT NULL, finder TEXT NOT NULL DEFAULT '', text TEXT NOT NULL DEFAULT '');
                INSERT INTO caches (code, name) VALUES ('GCX', 'Alt');
                PRAGMA user_version = 3;
                """)
        }
        let database = try CacheDatabase(url: url)
        try database.upsert(CacheImage(id: "i", cacheCode: "GCX", kind: .spoiler, url: "https://x/y.jpg"))
        #expect(try database.images(cacheCode: "GCX").count == 1)
    }
}
