import Foundation
import Testing
@testable import CacheboxCore

// The page below is made up. It is shaped like a cache page of geocaching.com - the ids and the waypoint
// table are the ones c:geo reads too - but holds no text of a real cache.

private let cachePage = """
<html><body>
<script>var userToken = 'ERFUNDEN-TOKEN-123';</script>
<div class="UserSuppliedContent">
  <span id="ctl00_ContentBody_ShortDescription">Eine <b>kurze</b> Runde an der Weser.</span>
</div>
<div class="UserSuppliedContent">
  <span id="ctl00_ContentBody_LongDescription">
    <div class="box">Erst <span class="hl">hierhin</span>, dann dorthin.</div>
    <p>Viel Spa&#223;!</p>
  </span>
</div>
<p id="ctl00_ContentBody_hints"></p>
<div id="div_hint" class="section-content">Hagre qrz Fgrva<br>arora [Weser]</div>
<table class="TableSpaced" id="ctl00_ContentBody_Waypoints">
  <tbody>
    <tr class="BorderBottom">
      <td>&nbsp;</td>
      <td>PK</td>
      <td>PKB119</td>
      <td><img src="/images/wpttypes/sm/pkg.gif" alt="Parking Area" /></td>
      <td><a href="/seek/wpt.aspx?x=1">Parkplatz am Deich</a></td>
      <td>N 53&#176; 04.733 E 008&#176; 49.300</td>
    </tr>
    <tr>
      <td>&nbsp;</td>
      <td colspan="5">Hier passt auch ein Bus hin.</td>
    </tr>
    <tr class="BorderBottom">
      <td>&nbsp;</td>
      <td>S1</td>
      <td>S1B119</td>
      <td><img src="/images/wpttypes/sm/puzzle.gif" alt="Question to Answer" /></td>
      <td><a href="/seek/wpt.aspx?x=2">Station 1</a></td>
      <td>N 53&#176; 05.000 E 008&#176; 50.000</td>
    </tr>
    <tr class="BorderBottom">
      <td>&nbsp;</td>
      <td>FI</td>
      <td>FIB119</td>
      <td><img src="/images/wpttypes/sm/flag.gif" alt="Final Location" /></td>
      <td><a href="/seek/wpt.aspx?x=3">Finale</a></td>
      <td>???</td>
    </tr>
  </tbody>
</table>
</body></html>
"""

@Suite("Listing der Cache-Seite")
struct GCWebListingTests {
    @Test func readsBothDescriptions() {
        let listing = GCWebParser.listing(in: cachePage, cacheCode: "GCB119")
        #expect(listing.shortDescription == "Eine <b>kurze</b> Runde an der Weser.")
        #expect(listing.longDescription.contains("<div class=\"box\">Erst <span class=\"hl\">hierhin</span>"))
        #expect(listing.longDescription.contains("<p>Viel Spa&#223;!</p>"))
        #expect(!listing.isEmpty)
    }

    @Test func keepsNestedTagsInsteadOfStoppingAtTheFirstClosingSpan() {
        // the trap of a regular expression up to the next </span>: the listing would end after "hierhin"
        let listing = GCWebParser.listing(in: cachePage, cacheCode: "GCB119")
        #expect(listing.longDescription.hasSuffix("</p>"))
    }

    @Test func decodesTheHint() {
        let listing = GCWebParser.listing(in: cachePage, cacheCode: "GCB119")
        #expect(listing.hint == "Unter dem Stein\nneben [Weser]")
    }

    @Test func readsTheWaypointsWithTypeCoordinateAndNote() throws {
        let waypoints = GCWebParser.listing(in: cachePage, cacheCode: "GCB119").waypoints
        #expect(waypoints.count == 3)
        let parking = try #require(waypoints.first)
        #expect(parking.code == "PKB119")
        #expect(parking.cacheCode == "GCB119")
        #expect(parking.title == "Parkplatz am Deich")
        #expect(parking.type == .parking)
        #expect(parking.comment == "Hier passt auch ein Bus hin.")
        #expect(parking.coordinate?.latitude == 53.0 + 4.733 / 60)
        #expect(parking.isUserCreated == false)
        #expect(waypoints[1].type == .question)
        #expect(waypoints[1].comment.isEmpty)
        #expect(waypoints[2].type == .final)
        #expect(waypoints[2].coordinate == nil)           // "???" - the final is not published
    }

    @Test func takesTheTypeFromTheIconWhenTheAltTextSaysNothing() {
        let row = """
            <table id="ctl00_ContentBody_Waypoints"><tr>
            <td>TH</td><td>THB119</td>
            <td><img src="/images/wpttypes/sm/trailhead.gif" alt="" /></td>
            <td>Einstieg</td><td>N 53 05.000 E 008 50.000</td>
            </tr></table>
            """
        let waypoints = GCWebParser.waypoints(in: row, cacheCode: "GCB119")
        #expect(waypoints.count == 1)
        #expect(waypoints.first?.type == .trailhead)
        #expect(waypoints.first?.title == "Einstieg")
    }

    @Test func buildsTheCodeFromThePrefixWhenTheLookupColumnIsMissing() {
        let row = """
            <table id="ctl00_ContentBody_Waypoints"><tr>
            <td>RP</td>
            <td><img src="/images/wpttypes/sm/waypoint.gif" alt="Reference Point" /></td>
            <td>Blick von der Brücke</td><td>N 53 05.000 E 008 50.000</td>
            </tr></table>
            """
        let waypoints = GCWebParser.waypoints(in: row, cacheCode: "GCB119")
        #expect(waypoints.first?.code == "RPB119")
        #expect(waypoints.first?.type == .reference)
    }

    @Test func aPageWithoutAListingStaysEmpty() {
        let listing = GCWebParser.listing(in: "<html><body>Nichts hier.</body></html>", cacheCode: "GCB119")
        #expect(listing.isEmpty)
        #expect(listing.waypoints.isEmpty)
    }

    @Test func aPageWithoutWaypointsKeepsTheRest() {
        let page = """
            <span id="ctl00_ContentBody_LongDescription">Nur Text.</span></div>
            <div id="div_hint" class="section-content">Hagre qrz Onhz</div>
            """
        let listing = GCWebParser.listing(in: page, cacheCode: "GCB119")
        #expect(listing.longDescription == "Nur Text.")
        #expect(listing.hint == "Unter dem Baum")
        #expect(listing.waypoints.isEmpty)
    }

    @Test func readsAnEmptyElementWithoutHanging() {
        let page = "<div id=\"div_hint\" class=\"section-content\"></div>"
        #expect(GCWebParser.listing(in: page, cacheCode: "GCB119").hint.isEmpty)
    }

    @Test func doesNotTakeADivisionForADiv() {
        let page = "<div id=\"ctl00_ContentBody_ShortDescription\">Die <divx>Hausnummer</divx> 7.</div>"
        #expect(GCWebParser.element(id: "ctl00_ContentBody_ShortDescription", in: page)
            == "Die <divx>Hausnummer</divx> 7.")
    }
}

@Suite("ROT13 mit Klammern")
struct ROT13BracketTests {
    @Test func leavesBracketedTextAlone() {
        #expect(rot13KeepingBracketed("Hagre qrz [Weser]-Fgrva") == "Unter dem [Weser]-Stein")
    }

    @Test func isItsOwnReverseOutsideBrackets() {
        let text = "Unter dem [Weser]-Stein, 3 Schritte"
        #expect(rot13KeepingBracketed(rot13KeepingBracketed(text)) == text)
    }

    @Test func survivesAnUnclosedBracket() {
        #expect(rot13KeepingBracketed("Hagre [qrz") == "Unter [qrz")
    }
}
