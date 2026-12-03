import Foundation
import Testing
@testable import CacheboxCore

// The page below is made up. It is shaped like the table c:geo's `getDownloadablePocketQueries` reads
// (`uxOfflinePQTable`), but holds no data of a real account.

private let pocketQueryPage = """
<html><body>
<table id="pqRepeater" class="Table"><tr><th>Name</th></tr>
 <tr><td><a href="/pocket/gcquery.aspx?guid=99999999-9999-9999-9999-999999999999"
            title="Noch nie erzeugt">Noch nie erzeugt</a></td></tr>
</table>
<table class="Table" id="uxOfflinePQTable" cellpadding="0">
 <tr><th>&nbsp;</th><th>&nbsp;</th><th>Name</th><th>Size</th><th>Caches</th><th>Last Generated</th></tr>
 <tr class="BorderBottom">
  <td><input type="checkbox" name="uxGuid"></td>
  <td><img src="/images/icons/16/gpx.png" alt="GPX"></td>
  <td><a href="/pocket/downloadpq.ashx?g=11111111-aaaa-bbbb-cccc-222222222222&amp;src=web">Harz &#8211; Runde</a></td>
  <td>1.2 MB</td>
  <td>487</td>
  <td>28.11.2026 (3 days remaining)</td>
 </tr>
 <tr class="BorderBottom AlternatingRow">
  <td><input type="checkbox" name="uxGuid"></td>
  <td><img src="/images/icons/16/gpx.png" alt="GPX"></td>
  <td><a href="/pocket/downloadpq.ashx?g=33333333-dddd-eeee-ffff-444444444444&amp;src=web">Hamburg Mitte</a></td>
  <td>640.5 KB</td>
  <td>1,000</td>
  <td>26.11.2026 (1 day remaining)</td>
 </tr>
 <tr>
  <td colspan="6">Total: 2 queries</td>
 </tr>
</table>
</body></html>
"""

private let emptyPocketQueryPage = """
<html><body><table id="uxOfflinePQTable">
 <tr><th>Name</th><th>Size</th></tr>
 <tr><td colspan="2">No pocket queries are ready for download.</td></tr>
</table></body></html>
"""

@Suite struct GCPocketQueryParserTests {
    @Test func readsTheQueriesOfTheOfflineTable() throws {
        let queries = try GCWebParser.pocketQueries(in: pocketQueryPage, dateFormat: "dd.MM.yyyy")
        #expect(queries.count == 2)

        let first = try #require(queries.first)
        #expect(first.guid == "11111111-aaaa-bbbb-cccc-222222222222")
        #expect(first.name == "Harz – Runde")
        #expect(first.cacheCount == 487)
        #expect(first.daysRemaining == 3)
        let date = try #require(first.generatedAt)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        #expect(calendar.dateComponents([.year, .month, .day], from: date) ==
                DateComponents(year: 2026, month: 11, day: 28))

        // a thousands separator in the count is read as well
        #expect(queries.last?.cacheCount == 1000)
        #expect(queries.last?.daysRemaining == 1)
    }

    /// The queries that were never generated (`pqRepeater`) have nothing to download and stay out.
    @Test func leavesQueriesThatWereNeverGeneratedOut() throws {
        let queries = try GCWebParser.pocketQueries(in: pocketQueryPage)
        #expect(!queries.contains { $0.name.contains("Noch nie erzeugt") })
    }

    /// A basic member, or someone whose files have expired, sees the table without rows - that is an empty
    /// list, not an error.
    @Test func readsAnEmptyTableAsNoQueries() throws {
        #expect(try GCWebParser.pocketQueries(in: emptyPocketQueryPage).isEmpty)
    }

    /// A page without the table and without a single download link stops instead of looking like an empty
    /// account (connector document, section 6).
    @Test func stopsWhenThePageChanged() {
        #expect(throws: GCWebError.parserChanged("Pocket-Query-Seite")) {
            try GCWebParser.pocketQueries(in: "<html><body><p>Nichts hier.</p></body></html>")
        }
    }

    /// The columns are found by their shape, so an extra column in front does not shift everything.
    @Test func survivesAnExtraColumn() throws {
        let page = pocketQueryPage.replacingOccurrences(
            of: "<td><input type=\"checkbox\" name=\"uxGuid\"></td>",
            with: "<td><input type=\"checkbox\" name=\"uxGuid\"></td><td>neu</td>")
        let queries = try GCWebParser.pocketQueries(in: page, dateFormat: "dd.MM.yyyy")
        #expect(queries.count == 2)
        #expect(queries.first?.cacheCount == 487)
    }

    /// Names on the page come with numeric entities; they are read as the character they mean.
    @Test func readsNumericEntitiesInNames() throws {
        let queries = try GCWebParser.pocketQueries(in: pocketQueryPage)
        #expect(queries.first?.name == "Harz – Runde")
    }

    @Test func buildsTheDownloadAddress() {
        let url = GCWebParser.pocketQueryDownloadURL(guid: "abc-123",
                                                     web: URL(string: "https://www.geocaching.com")!)
        #expect(url.absoluteString == "https://www.geocaching.com/pocket/downloadpq.ashx?g=abc-123&src=web")
    }

    @Test func makesAFileNameOutOfTheQueryName() {
        #expect(GCPocketQuery(guid: "g", name: "Harz/Runde: 1").fileName == "Harz-Runde- 1.zip")
        #expect(GCPocketQuery(guid: "g", name: "  ").fileName == "PocketQuery.zip")
    }
}

@Suite struct GCPocketQueryProviderTests {
    private func provider(_ answers: [StubHTTPClient.Answer]) -> (GCWebProvider, StubHTTPClient) {
        let http = StubHTTPClient(answers)
        let session = GCWebSession(store: GCWebMemoryCookieStore(cookie: GCWebCookie(value: "cookie-value")),
                                   http: http)
        return (GCWebProvider(session: session), http)
    }

    private let serverParameters = """
    var serverParameters = {"user:info": {"username":"Testerin","userType":"Premium","isLoggedIn":true,
                                          "dateFormat":"dd.MM.yyyy"}};
    """

    /// Newest first; the account's own date format is used to read the dates.
    @Test func fetchesAndSortsTheQueries() async throws {
        let (provider, http) = provider([.init(json: pocketQueryPage), .init(json: serverParameters)])
        let queries = try await provider.pocketQueries()
        #expect(queries.map(\.name) == ["Harz – Runde", "Hamburg Mitte"])
        let first = try #require(await http.requests().first?.url?.absoluteString)
        #expect(first == "https://www.geocaching.com/pocket/default.aspx")
    }

    @Test func writesTheDownloadedZip() async throws {
        let (provider, _) = provider([.init(json: "PK\u{03}\u{04}ein ZIP")])
        let directory = URL.temporaryDirectory.appending(path: "pq-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }

        let file = try await provider.downloadPocketQuery(
            GCPocketQuery(guid: "11111111", name: "Harz"), into: directory)
        #expect(file.lastPathComponent == "Harz.zip")
        #expect(try Data(contentsOf: file).count == 11)
    }

    /// geocaching.com answers with HTML and status 200 when it does not want to hand the file over; that
    /// must not reach the import as a cache file.
    @Test func refusesAnAnswerThatIsNoZip() async {
        let (provider, _) = provider([.init(json: "<html>Nope</html>")])
        let directory = URL.temporaryDirectory.appending(path: "pq-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }

        await #expect(throws: GCWebError.parserChanged("die Antwort ist keine ZIP-Datei")) {
            try await provider.downloadPocketQuery(GCPocketQuery(guid: "1", name: "Harz"), into: directory)
        }
    }
}
