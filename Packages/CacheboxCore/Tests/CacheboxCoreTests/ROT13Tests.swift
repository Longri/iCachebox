import Foundation
import Testing
@testable import CacheboxCore

@Suite("ROT13")
struct ROT13Tests {
    @Test func movesEveryLetterThirteenPlaces() {
        #expect(rot13("abcdefghijklmnopqrstuvwxyz") == "nopqrstuvwxyzabcdefghijklm")
        #expect(rot13("ABCDEFGHIJKLMNOPQRSTUVWXYZ") == "NOPQRSTUVWXYZABCDEFGHIJKLM")
    }

    /// Everything that is not an ASCII letter stays as it is, as in Cachebox `UnitFormatter.Rot13`.
    @Test func leavesEverythingElseAlone() {
        #expect(rot13("Unter dem 3. Stein, 2 m östlich!") == "Hagre qrz 3. Fgrva, 2 z öfgyvpu!")
        #expect(rot13("N 53° 33.123 E 009° 59.456") == "A 53° 33.123 R 009° 59.456")
    }

    /// Encoding and decoding are the same step – that is what the hint dialog's button does.
    @Test func twiceGivesTheTextBack() {
        let hint = "Schau in die Astgabel der alten Eiche (nicht die Buche!)"
        #expect(hint.rot13.rot13 == hint)
        #expect(hint.rot13 != hint)
    }

    @Test func takesAnEmptyText() {
        #expect(rot13("") == "")
    }
}
