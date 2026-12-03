import Foundation

/// ROT13 like Cachebox `UnitFormatter.Rot13`: every letter a…z and A…Z moves 13 places on, everything else stays
/// as it is – digits, punctuation, umlauts and other letters outside the ASCII alphabet. Applying it twice gives
/// the text back, so encoding and decoding are the same step (Cachebox's hint dialog uses exactly that: the hint
/// is shown encoded, and the "decode" button runs it through again).
public func rot13(_ text: String) -> String {
    String(text.unicodeScalars.map { scalar -> Character in
        switch scalar.value {
        case 0x61...0x7A:   // a…z
            return Character(UnicodeScalar((scalar.value - 0x61 + 13) % 26 + 0x61)!)
        case 0x41...0x5A:   // A…Z
            return Character(UnicodeScalar((scalar.value - 0x41 + 13) % 26 + 0x41)!)
        default:
            return Character(scalar)
        }
    })
}

public extension String {
    /// The text with every ASCII letter moved 13 places on (Cachebox `UnitFormatter.Rot13`).
    var rot13: String { CacheboxCore.rot13(self) }
}

/// ROT13 as geocaching.com encodes a hint: letters move 13 places on, but **text in square brackets stays as
/// it is**. The site says so itself next to every hint ("letters in brackets are not encrypted") – an owner
/// puts a word that must stay readable, for example `[Baum]`, into brackets.
///
/// Not in Cachebox: there the hint comes from the GPX file in clear and `UnitFormatter.Rot13` only encodes it
/// for showing. Here it is needed the other way round, to read the hint off the cache page.
public func rot13KeepingBracketed(_ text: String) -> String {
    var open = 0
    return String(text.map { character in
        switch character {
        case "[": open += 1
        case "]": open = max(0, open - 1)
        default: break
        }
        return open > 0 || character == "]" ? character : Character(rot13(String(character)))
    })
}
