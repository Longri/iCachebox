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
