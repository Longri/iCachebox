import Foundation
import Testing
@testable import CacheboxCore

// The pages below are made up. They are shaped like a cache page of geocaching.com - the element ids and
// the file names are the ones c:geo reads too - but hold no data of a real cache.

private let cachePage = """
<html><head><title> (GCB119) Weserrunde in Bremen, Germany created by Testerin</title></head><body>
<script>var userToken = 'ERFUNDEN-TOKEN-123';</script>
<h2><svg class="cache-icon"><use xlink:href="/app/ui-icons/sprites/cache-types.svg#icon-3"></use></svg>
  <span id="ctl00_ContentBody_CacheName">Weserrunde</span></h2>
<img src="/images/logtypes/48/2.png" id="ctl00_ContentBody_GeoNav_logTypeImage" alt="Found it" />
<div id="cacheDetails">
  <div id="ctl00_ContentBody_mcd1">Ein Multi-Cache von <a href="/p/?guid=abc">Testerin</a></div>
  <div id="ctl00_ContentBody_mcd2">Versteckt seit: 22.08.2013</div>
  <div class="CacheStarLabels">
    <span id="ctl00_ContentBody_uxLegendScale">Schwierigkeit:
      <img src="/images/stars/stars2_5.gif" alt="2.5 out of 5" /></span>
    <span id="ctl00_ContentBody_Localize12">Gelände:
      <img src="/images/stars/stars3.gif" alt="3 out of 5" /></span>
    <span class="minorCacheDetails"><img src="/images/icons/container/small.gif" alt="Size: small" /></span>
  </div>
  <div id="pnlFavoriteCache"><span class="favorite-value">\u{200b}142\u{200b}</span></div>
</div>
<span id="uxLatLon" class="latlon">N 53° 04.733 E 008° 49.300</span>
<div id="personal-cache-note-root" data-note="Erst beim zweiten Versuch gefunden." data-x="1"></div>
<span id="ctl00_ContentBody_ShortDescription">Eine kurze Runde.</span>
</body></html>
"""

private let disabledPage = """
<html><body>
<span id="ctl00_ContentBody_CacheName">Weserrunde</span>
<div id="ctl00_ContentBody_uxDisabledMessageBody" class="OldWarning">Dieser Cache ist vorübergehend
  deaktiviert.</div>
<div id="cacheDetails"><div id="pnlFavoriteCache"><span class="favorite-value">7</span></div></div>
</body></html>
"""

private let archivedPage = """
<html><body>
<span id="ctl00_ContentBody_CacheName">Weserrunde</span>
<div id="ctl00_ContentBody_archivedMessage" class="OldWarning">Dieser Cache wurde archiviert.</div>
<div id="cacheDetails"></div>
</body></html>
"""

private let correctedPage = """
<html><body>
<span id="ctl00_ContentBody_CacheName">Mysteryrunde</span>
<div id="cacheDetails"></div>
<span id="uxLatLon">N 53° 05.000 E 008° 50.000</span>
<script>var userDefined = {"isUserDefined":true,"newLatLng":"53.08,8.83",
  "oldLatLngDisplay":"N 53° 04.733 E 008° 49.300"};</script>
</body></html>
"""

@Suite("Kopfdaten der Cache-Seite")
struct GCWebOverviewTests {
    @Test func readsTheHeadOfThePage() {
        let overview = GCWebParser.overview(in: cachePage, dateFormat: "dd.MM.yyyy")
        #expect(overview.name == "Weserrunde")
        #expect(overview.type == .multi)
        #expect(overview.container == .small)
        #expect(overview.difficulty == 2.5)
        #expect(overview.terrain == 3)
        #expect(overview.owner == "Testerin")
        #expect(overview.favoritePoints == 142)
        #expect(overview.isAvailable == true)
        #expect(overview.isArchived == false)
        #expect(overview.isFound == true)
        #expect(overview.coordinate?.latitude == 53 + 4.733 / 60)
        #expect(overview.correctedCoordinate == nil)
        #expect(overview.personalNote == "Erst beim zweiten Versuch gefunden.")
        #expect(!overview.isEmpty)
    }

    @Test func readsTheDateItWasHidden() {
        let overview = GCWebParser.overview(in: cachePage, dateFormat: "dd.MM.yyyy")
        let parts = Calendar(identifier: .gregorian).dateComponents(
            in: TimeZone(secondsFromGMT: 0)!, from: try! #require(overview.hidden))
        #expect(parts.year == 2013)
        #expect(parts.month == 8)
        #expect(parts.day == 22)
    }

    /// The page writes the zero-width spaces around the number either way, and bigger numbers carry a
    /// separator; the test server writes the entity, a real page the character.
    @Test func readsTheFavouritePointsInEveryShape() {
        let shapes = ["<span class=\"favorite-value\">\u{200b}142\u{200b}</span>",
                      "<span class=\"favorite-value\">&#8203;142&#8203;</span>",
                      "<span class=\"favorite-value\">142</span>",
                      "<span class=\"favorite-value\"> 142 </span>"]
        for shape in shapes {
            #expect(GCWebParser.favoritePoints(in: shape) == 142, "\(shape)")
        }
        #expect(GCWebParser.favoritePoints(in: "<span class=\"favorite-value\">&#8203;1,234&#8203;</span>") == 1234)
        #expect(GCWebParser.favoritePoints(in: "<span class=\"favorite-value\"></span>") == nil)
        #expect(GCWebParser.favoritePoints(in: "<span>142</span>") == nil)
    }

    @Test func readsTheDisabledState() {
        let overview = GCWebParser.overview(in: disabledPage)
        #expect(overview.isAvailable == false)
        #expect(overview.isArchived == false)
        #expect(overview.favoritePoints == 7)
    }

    @Test func readsTheArchivedState() {
        let overview = GCWebParser.overview(in: archivedPage)
        #expect(overview.isArchived == true)
        #expect(overview.isAvailable == false)
        // nothing on the page says anything about a find, so nothing is claimed
        #expect(overview.isFound == nil)
    }

    @Test func correctedCoordinatesComeWithTheOriginalOne() {
        let overview = GCWebParser.overview(in: correctedPage)
        #expect(overview.correctedCoordinate?.latitude == 53 + 5.0 / 60)
        #expect(overview.coordinate?.latitude == 53 + 4.733 / 60)
    }

    @Test func aPageThatIsNoCachePageSaysNothing() {
        let overview = GCWebParser.overview(in: "<html><body><p>Fehler</p></body></html>")
        #expect(overview.isEmpty)
    }

    @Test func onlyWhatWasReadIsWritten() {
        var cache = Geocache(code: "GCB119", name: "Alter Name",
                             coordinate: Coordinate(latitude: 53, longitude: 8),
                             type: .traditional, container: .micro, difficulty: 1, terrain: 1)
        cache.note = "Meine eigene Notiz"
        cache.isFavorite = true
        cache.favoritePoints = 3
        var empty = GCWebParser.Overview()
        empty.favoritePoints = 142
        empty.apply(to: &cache)
        #expect(cache.favoritePoints == 142)
        #expect(cache.name == "Alter Name")          // the page said nothing about the name
        #expect(cache.type == .traditional)
        #expect(cache.note == "Meine eigene Notiz")  // the note of the user stays
        #expect(cache.isFavorite)                    // and so does the favourite mark
    }

    @Test func theNoteOfTheWebsiteOnlyFillsAnEmptyOne() {
        var cache = Geocache(code: "GCB119", name: "Weserrunde",
                             coordinate: Coordinate(latitude: 53, longitude: 8))
        GCWebParser.overview(in: cachePage, dateFormat: "dd.MM.yyyy").apply(to: &cache)
        #expect(cache.note == "Erst beim zweiten Versuch gefunden.")

        var own = Geocache(code: "GCB119", name: "Weserrunde",
                           coordinate: Coordinate(latitude: 53, longitude: 8))
        own.note = "Hier steht schon etwas."
        GCWebParser.overview(in: cachePage, dateFormat: "dd.MM.yyyy").apply(to: &own)
        #expect(own.note == "Hier steht schon etwas.")
    }

    @Test func aFoundCacheStaysFound() {
        var cache = Geocache(code: "GCB119", name: "Weserrunde",
                             coordinate: Coordinate(latitude: 53, longitude: 8))
        cache.isFound = true
        var overview = GCWebParser.Overview()
        overview.isFound = false
        overview.apply(to: &cache)
        #expect(cache.isFound)
    }

    @Test func namesWhatChanges() {
        var cache = Geocache(code: "GCB119", name: "Weserrunde",
                             coordinate: Coordinate(latitude: 53, longitude: 8))
        cache.favoritePoints = 140
        let overview = GCWebParser.overview(in: cachePage, dateFormat: "dd.MM.yyyy")
        #expect(overview.changes(against: cache) == ["Favoritenpunkte 142", "gefunden"])

        cache.favoritePoints = 7
        cache.isFound = true
        #expect(GCWebParser.overview(in: disabledPage).changes(against: cache) == ["deaktiviert"])
    }

    @Test func sameFavouritePointsAreNoChange() {
        var cache = Geocache(code: "GCB119", name: "Weserrunde",
                             coordinate: Coordinate(latitude: 53, longitude: 8))
        cache.favoritePoints = 142
        cache.isFound = true
        #expect(GCWebParser.overview(in: cachePage, dateFormat: "dd.MM.yyyy").changes(against: cache).isEmpty)
    }
}
