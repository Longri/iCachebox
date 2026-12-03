import Foundation
import Testing
@testable import CacheboxCore

@Suite("HTML im Logtext")
struct HTMLTextTests {
    // MARK: - What is markup at all

    /// A log written by hand stays exactly as it is - line breaks included.
    @Test func textWithoutMarkupStaysAsItIs() {
        let log = "Gefunden!\nDer war gut versteckt.\n\nDanke & Gruß"
        #expect(HTMLText.looksLikeMarkup(log) == false)
        let blocks = HTMLText.blocks(log)
        #expect(blocks.count == 1)
        #expect(blocks[0].text == log)
    }

    /// A lonely `<` or `&` is not markup; it has to look like a tag or an entity.
    @Test func aLonelyAngleBracketIsNoTag() {
        #expect(HTMLText.looksLikeMarkup("5 < 6 und 3 > 2") == false)
        #expect(HTMLText.looksLikeMarkup("Fisher & Sons") == false)
        #expect(HTMLText.looksLikeMarkup("<3 für diesen Cache") == false)
        #expect(HTMLText.looksLikeMarkup("Danke <b>sehr</b>") == true)
        #expect(HTMLText.looksLikeMarkup("Harz &#8211; Runde") == true)
    }

    // MARK: - Blocks

    /// What the screenshot showed: the tags belong to the display, not to the text.
    @Test func paragraphsBecomeBlocks() {
        let html = "<p>Gut gefunden und sehr schönes Versteck.</p>\n<p>Tftc :) </p>"
        let blocks = HTMLText.blocks(html)
        #expect(blocks.count == 2)
        #expect(blocks[0].text == "Gut gefunden und sehr schönes Versteck.")
        #expect(blocks[1].text == "Tftc :)")
    }

    @Test func lineBreakStaysInsideItsBlock() {
        let blocks = HTMLText.blocks("<p>Zeile 1<br>Zeile 2<br/>Zeile 3</p>")
        #expect(blocks.count == 1)
        #expect(blocks[0].text == "Zeile 1\nZeile 2\nZeile 3")
    }

    /// Line breaks in the source are whitespace - unless the text has no block tags at all, then they are
    /// what the writer meant.
    @Test func sourceLineBreaksFollowTheTags() {
        #expect(HTMLText.blocks("<p>Ein langer\n  Satz über\n  zwei Zeilen.</p>")[0].text
                == "Ein langer Satz über zwei Zeilen.")
        #expect(HTMLText.blocks("Zeile 1\nZeile 2 mit <b>fett</b>")[0].text == "Zeile 1\nZeile 2 mit fett")
    }

    @Test func listsKeepTheirMarkersAndIndent() {
        let blocks = HTMLText.blocks("<ul><li>Eins</li><li>Zwei</li></ul>")
        #expect(blocks.count == 2)
        #expect(blocks[0].kind == .item(marker: "•"))
        #expect(blocks[0].indent == 1)
        #expect(blocks.map(\.text) == ["Eins", "Zwei"])

        let numbered = HTMLText.blocks("<ol><li>Erst</li><li>Dann</li></ol>")
        #expect(numbered.map(\.kind) == [.item(marker: "1."), .item(marker: "2.")])
    }

    @Test func headingsQuotesAndRules() {
        let blocks = HTMLText.blocks("<h3>Titel</h3><blockquote>Zitat</blockquote><hr><p>Text</p>")
        #expect(blocks.map(\.kind) == [.heading(3), .quote, .rule, .paragraph])
        #expect(blocks[0].runs[0].style.bold)
        #expect(blocks[0].runs[0].style.size > 1)
        #expect(blocks[1].indent == 1)
        #expect(blocks[2].runs.isEmpty)
    }

    // MARK: - Styles

    @Test func readsTheUsualTags() {
        let blocks = HTMLText.blocks("<b>fett</b> <i>kursiv</i> <u>unter</u> <s>durch</s> <code>code</code>")
        let runs = blocks[0].runs
        #expect(runs.first(where: { $0.text == "fett" })?.style.bold == true)
        #expect(runs.first(where: { $0.text == "kursiv" })?.style.italic == true)
        #expect(runs.first(where: { $0.text == "unter" })?.style.underline == true)
        #expect(runs.first(where: { $0.text == "durch" })?.style.strikethrough == true)
        #expect(runs.first(where: { $0.text == "code" })?.style.monospaced == true)
        #expect(blocks[0].text == "fett kursiv unter durch code")
    }

    @Test func readsColoursFromFontAndStyle() {
        let old = HTMLText.blocks("<font color=\"#ff0000\">rot</font>")[0].runs[0]
        #expect(old.style.color == HTMLColor(red: 1, green: 0, blue: 0))

        let css = HTMLText.blocks("<span style=\"color: green; font-weight: bold\">grün</span>")[0].runs[0]
        #expect(css.style.color == HTMLColor(css: "green"))
        #expect(css.style.bold)

        let background = HTMLText.blocks("<span style='background-color:rgb(255,255,0)'>gelb</span>")[0].runs[0]
        #expect(background.style.background == HTMLColor(red: 1, green: 1, blue: 0))
    }

    @Test func readsSizes() {
        #expect(HTMLText.blocks("<font size=\"5\">groß</font>")[0].runs[0].style.size == 1.5)
        #expect(HTMLText.blocks("<span style=\"font-size: 24px\">groß</span>")[0].runs[0].style.size == 1.5)
        #expect(HTMLText.blocks("<span style=\"font-size: 50%\">klein</span>")[0].runs[0].style.size == 0.5)
        // nothing may blow up the line height without end
        #expect(HTMLText.blocks("<span style=\"font-size: 400px\">riesig</span>")[0].runs[0].style.size == 3)
    }

    @Test func linksBecomeAddresses() {
        let absolute = HTMLText.blocks("<a href=\"https://www.openstreetmap.org\">Karte</a>")[0].runs[0]
        #expect(absolute.style.link == "https://www.openstreetmap.org")
        let relative = HTMLText.blocks("<a href='/geocache/GCB157'>der Cache</a>")[0].runs[0]
        #expect(relative.style.link == "https://www.geocaching.com/geocache/GCB157")
    }

    /// An image inside a log text: its description, and a tap goes to the picture.
    @Test func imagesBecomeALink() {
        let run = HTMLText.blocks("<img src=\"http://img.geocaching.com/x.jpg\" alt=\"Aussicht\">")[0].runs[0]
        #expect(run.text == "Aussicht")
        #expect(run.style.link == "http://img.geocaching.com/x.jpg")
        #expect(HTMLText.blocks("<img src=\"/y.jpg\">")[0].text == "Bild")
    }

    // MARK: - Robustness

    @Test func entitiesBecomeTheirCharacters() {
        #expect(HTMLText.blocks("<p>Harz &#8211; Runde &amp; mehr &uuml;ber&nbsp;Nacht</p>")[0].text
                == "Harz – Runde & mehr über\u{00A0}Nacht")
        #expect(HTMLText.decodeEntities("&#x2013; &unknown; &amp") == "– &unknown; &amp")
    }

    /// geocaching.com's pages are not always tidy; a tag that is never closed must not swallow the rest.
    @Test func survivesBrokenMarkup() {
        let blocks = HTMLText.blocks("<b>fett<p>neu</p><i>schief</b></i><div>Ende")
        #expect(blocks.map(\.text) == ["fett", "neu", "schief", "Ende"])
        #expect(HTMLText.blocks("<<>><p>Text</p>").last?.text == "Text")
        #expect(HTMLText.blocks("").isEmpty)
    }

    @Test func scriptsAndCommentsAreDropped() {
        let blocks = HTMLText.blocks("<!-- versteckt --><script>alarm()</script><p>Sichtbar</p>")
        #expect(blocks.count == 1)
        #expect(blocks[0].text == "Sichtbar")
    }

    @Test func plainGivesTheTextOfEveryBlock() {
        #expect(HTMLText.plain("<p>Eins</p><p>Zwei</p>") == "Eins\nZwei")
    }

    // MARK: - Colours

    @Test func readsTheColourNotations() {
        #expect(HTMLColor(css: "#abc") == HTMLColor(red: 0xAA / 255, green: 0xBB / 255, blue: 0xCC / 255))
        #expect(HTMLColor(css: "#00FF00") == HTMLColor(red: 0, green: 1, blue: 0))
        #expect(HTMLColor(css: "rgba(255, 0, 0, 0.5)") == HTMLColor(red: 1, green: 0, blue: 0, alpha: 0.5))
        #expect(HTMLColor(css: "DarkGreen") == HTMLColor(red: 0, green: 100 / 255, blue: 0))
        #expect(HTMLColor(css: "transparent")?.alpha == 0)
        #expect(HTMLColor(css: "schwarz") == nil)
        #expect(HTMLColor(css: "") == nil)
    }

    /// A log written in black on geocaching.com's white page has to stay readable in the dark mode here -
    /// and a colour that already contrasts is left alone.
    @Test func coloursAreLiftedOffTheBackground() {
        let dark = HTMLColor(red: 0.11, green: 0.11, blue: 0.12)
        let lifted = HTMLColor.black.readable(on: dark)
        #expect(lifted.contrast(to: dark) >= 3.5)
        #expect(lifted.luminance > HTMLColor.black.luminance)
        #expect(HTMLColor.white.readable(on: dark) == .white)

        let pale = HTMLColor(css: "#ffffcc")!
        #expect(pale.readable(on: .white).contrast(to: .white) >= 3.5)
        #expect(HTMLColor(css: "darkgreen")!.readable(on: .white) == HTMLColor(css: "darkgreen"))
    }
}
