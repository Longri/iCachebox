import Foundation

/// A function of the solver: what it is called (Cachebox has English and German names and short forms for most,
/// and old formulas use all of them), what it takes, and what it does. The descriptions are written for this
/// app; the names and what each function computes follow Cachebox so that a formula written there still works.
public struct SolverFunction: Sendable, Identifiable {
    public enum Category: String, Sendable, CaseIterable {
        case text = "Text", numbers = "Zahlen", coordinates = "Koordinaten"
    }

    public var id: String { name }
    /// The name that is offered and inserted.
    public let name: String
    /// Every other spelling that is read (compared without regard to case; "Länge" also as "Laenge").
    public let aliases: [String]
    public let category: Category
    /// Short German title for the menu.
    public let title: String
    /// What the function does, with an example.
    public let summary: String
    /// The names of the parameters, for the call that is inserted: `Mid(text; position; anzahl)`.
    public let parameters: [String]
    /// How many parameters it takes: `minimumCount...maximumCount`.
    let arity: ClosedRange<Int>
    let run: @Sendable ([String]) throws -> String

    /// The call as it is inserted into a line, with the parameter names as placeholders.
    public var template: String { "\(name)(\(parameters.joined(separator: "; ")))" }

    func matches(_ word: String) -> Bool {
        let wanted = SolverFunction.key(word)
        return ([name] + aliases).contains { SolverFunction.key($0) == wanted }
    }

    static func key(_ name: String) -> String {
        name.lowercased().replacingOccurrences(of: "ä", with: "ae").replacingOccurrences(of: "ö", with: "oe")
            .replacingOccurrences(of: "ü", with: "ue").replacingOccurrences(of: "ß", with: "ss")
    }
}

public extension SolverFunction {
    /// All functions, in the order of Cachebox's three groups.
    static let all: [SolverFunction] = Library.all

    static func named(_ word: String) -> SolverFunction? { all.first { $0.matches(word) } }

    static func functions(in category: Category) -> [SolverFunction] { all.filter { $0.category == category } }
}

// MARK: - The library

private enum Library {
    static let all: [SolverFunction] = text + numbers + coordinates

    private static func make(_ name: String, _ aliases: [String], _ category: SolverFunction.Category,
                             _ title: String, _ summary: String, _ parameters: [String], count: ClosedRange<Int>? = nil,
                             run: @escaping @Sendable ([String]) throws -> String) -> SolverFunction {
        SolverFunction(name: name, aliases: aliases, category: category, title: title, summary: summary,
                       parameters: parameters, arity: count ?? parameters.count...parameters.count, run: run)
    }

    // MARK: Text

    static let text: [SolverFunction] = [
        make("AlphaSum", ["AS", "Buchstabenwortwert"], .text, "Buchstabenwert",
             "Zählt die Buchstaben nach ihrer Stelle im Alphabet zusammen (A=1 … Z=26, Ä=27, Ö=28, Ü=29, ß=30). "
             + "Beispiel: AlphaSum(\"abc\") = 6", ["text"]) { p in
            String(p[0].lowercased().reduce(0) { $0 + letterValue($1) })
        },
        make("AlphaCT", ["ACT", "AlphaQS", "AQS", "Buchstaben Quersummensumme"], .text, "Buchstaben-Quersumme",
             "Die Quersummen der Alphabetstellen aller Buchstaben, zusammengezählt. Beispiel: AlphaCT(\"xyz\") = 21",
             ["text"]) { p in
            String(p[0].lowercased().reduce(0) { sum, c in
                let value = letterValue(c)
                return value >= 1 && value <= 26 ? sum + digitSum(value) : sum
            })
        },
        make("AlphaPos", ["AP"], .text, "Alphabetstelle",
             "Die Stelle des ersten Zeichens im Alphabet, 0 wenn es kein Buchstabe ist. Beispiel: AlphaPos(\"c\") = 3",
             ["text"]) { p in
            String(p[0].trimmingCharacters(in: .whitespaces).lowercased().first.map(letterValue) ?? 0)
        },
        make("PhoneCode", ["HandyCode", "Telefoncode", "PC", "HC"], .text, "Handy-Taste",
             "Die Taste einer Handytastatur, auf der das erste Zeichen liegt (ABC=2 … WXYZ=9), 0 wenn es kein "
             + "Buchstabe ist. Beispiel: PhoneCode(\"s\") = 7", ["text"]) { p in
            String(p[0].trimmingCharacters(in: .whitespaces).lowercased().first.map(phoneKey) ?? 0)
        },
        make("PhoneSum", ["HandySum", "PS", "HS"], .text, "Handy-Summe",
             "Die Tasten einer Handytastatur für alle Buchstaben, zusammengezählt. Beispiel: PhoneSum(\"abc\") = 6",
             ["text"]) { p in
            String(p[0].lowercased().reduce(0) { $0 + phoneKey($1) })
        },
        make("Length", ["Len", "Länge"], .text, "Länge",
             "Die Anzahl der Zeichen. Beispiel: Length(\"hallo\") = 5", ["text"]) { p in String(p[0].count) },
        make("Reverse", ["Umkehren"], .text, "Umkehren",
             "Kehrt den Text um. Beispiel: Reverse(\"abc\") = cba", ["text"]) { p in String(p[0].reversed()) },
        make("Rot13", [], .text, "ROT13",
             "Verschiebt jeden Buchstaben um 13 Stellen; zweimal angewendet kommt der Text zurück. "
             + "Beispiel: Rot13(\"abc\") = nop", ["text"]) { p in rot13(p[0]) },
        make("Mid", [], .text, "Teil eines Textes",
             "Ein Stück des Textes ab der Position (die erste ist 1), ohne Anzahl ein Zeichen. "
             + "Beispiel: Mid(\"abcdef\"; 2; 3) = bcd", ["text", "position", "anzahl"], count: 2...3) { p in
            let characters = Array(p[0])
            let position = Int(try SolverNumber.require(p[1]).rounded(.towardZero))
            var count = 1
            if p.count == 3 {
                count = Int(try SolverNumber.require(p[2]).rounded(.towardZero))
                if count < 0 { count = 1 }   // like Cachebox: a negative count is the default of one character
            }
            guard position >= 1, position <= characters.count, position + count - 1 <= characters.count else {
                throw SolverError("Mid: Position \(position) und Anzahl \(count) passen nicht in den Text „\(p[0])“ "
                                  + "(\(characters.count) Zeichen).")
            }
            return String(characters[(position - 1)..<(position - 1 + count)])
        },
    ]

    // MARK: Numbers

    static let numbers: [SolverFunction] = [
        make("Crosstotal", ["Quersumme", "CT", "QS"], .numbers, "Quersumme",
             "Die Summe aller Ziffern. Beispiel: Quersumme(123456) = 21", ["zahl"]) { p in
            String(digits(p[0]).reduce(0, +))
        },
        make("ICrosstotal", ["IQuersumme", "ICT", "IQS"], .numbers, "Iterierte Quersumme",
             "Die Quersumme, bis nur eine Ziffer übrig ist. Beispiel: IQS(123456) = 3", ["zahl"]) { p in
            var value = p[0].trimmingCharacters(in: .whitespaces)
            while value.count > 1 { value = String(digits(value).reduce(0, +)) }
            return value
        },
        make("Crossproduct", ["Querprodukt", "CP", "QP"], .numbers, "Querprodukt",
             "Das Produkt aller Ziffern. Beispiel: Querprodukt(1234) = 24", ["zahl"]) { p in try product(of: p[0]) },
        make("ICrossproduct", ["IQuerprodukt", "ICP", "IQP"], .numbers, "Iteriertes Querprodukt",
             "Das Querprodukt, bis nur eine Ziffer übrig ist. Beispiel: IQP(1234) = 8", ["zahl"]) { p in
            var value = p[0].trimmingCharacters(in: .whitespaces)
            while value.count > 1 { value = try product(of: value) }
            return value
        },
        make("Rom2Dec", [], .numbers, "Römische Zahl",
             "Macht aus einer römischen Zahl eine Dezimalzahl. Beispiel: Rom2Dec(\"XIV\") = 14", ["römische Zahl"]) { p in
            try romanValue(p[0])
        },
        make("Primenumber", ["Primzahl"], .numbers, "n-te Primzahl",
             "Die n-te Primzahl. Beispiel: Primzahl(5) = 11", ["n"]) { p in
            let n = Int(try SolverNumber.require(p[0]).rounded(.towardZero))
            guard n >= 1, n <= 1_000_000 else { throw SolverError("Primzahl: n muss zwischen 1 und 1000000 liegen.") }
            var count = 0, candidate = 1
            while count < n { candidate += 1; if isPrime(candidate) { count += 1 } }
            return String(candidate)
        },
        make("PrimeIndex", ["PrimIndex"], .numbers, "Stelle einer Primzahl",
             "Die Stelle einer Primzahl in der Reihe der Primzahlen, 0 wenn die Zahl keine Primzahl ist. "
             + "Beispiel: PrimIndex(11) = 5", ["primzahl"]) { p in
            let n = Int(try SolverNumber.require(p[0]).rounded(.towardZero))
            guard n <= 20_000_000 else { throw SolverError("PrimIndex: Die Zahl darf höchstens 20000000 sein.") }
            guard n >= 2, isPrime(n) else { return "0" }
            var index = 0
            for candidate in 2...n where isPrime(candidate) { index += 1 }
            return String(index)
        },
        make("Int", ["Ganzzahl"], .numbers, "Ganzzahl",
             "Die Zahl ohne die Stellen nach dem Komma (nicht gerundet). Beispiel: Int(-5.8) = -5", ["zahl"]) { p in
            try SolverNumber.format(try SolverNumber.require(p[0]).rounded(.towardZero))
        },
        make("Round", ["Runden"], .numbers, "Runden",
             "Rundet auf die Zahl der Nachkommastellen und schreibt sie alle hin. Beispiel: Runden(1,8672; 2) = 1.87",
             ["zahl", "nachkommastellen"]) { p in
            let digits = try SolverNumber.require(p[1])
            guard digits == digits.rounded(), digits >= 0, digits <= 15 else {
                throw SolverError("Runden: Die Nachkommastellen müssen eine ganze Zahl von 0 bis 15 sein.")
            }
            return try SolverNumber.rounded(try SolverNumber.require(p[0]), digits: Int(digits))
        },
        make("Pi", [], .numbers, "Pi", "Die Kreiszahl. Beispiel: Pi() = 3.141592653589793", []) { _ in "\(Double.pi)" },
    ]

    // MARK: Coordinates

    static let coordinates: [SolverFunction] = [
        make("Projection", ["Projektion"], .coordinates, "Projektion",
             "Der Punkt, der von der Koordinate aus in der Richtung (Grad, 0 = Nord) die Entfernung (Meter) "
             + "entfernt liegt. Beispiel: Projektion(\"N 53° 04.548 E 008° 48.432\"; 100; 45)",
             ["koordinate", "entfernung", "winkel"]) { p in
            let start = try coordinate(p[0], "Projektion", 1)
            let distance = try SolverNumber.require(p[1]), angle = try SolverNumber.require(p[2])
            return try result(start.projected(bearing: angle, distance: distance), "Projektion")
        },
        make("Intersection", ["Schnittpunkt"], .coordinates, "Schnittpunkt",
             "Der Schnittpunkt der Linie von Koordinate 1 nach 2 mit der von 3 nach 4. "
             + "Beispiel: Schnittpunkt(k1; k2; k3; k4)", ["koordinate 1", "koordinate 2", "koordinate 3", "koordinate 4"]) { p in
            let points = try (0..<4).map { try coordinate(p[$0], "Schnittpunkt", $0 + 1) }
            guard let cut = SolverGeodesy.intersection(points[0], points[1], points[2], points[3]) else {
                throw SolverError("Schnittpunkt: Die beiden Linien schneiden sich nicht in einem Punkt.")
            }
            return try result(cut, "Schnittpunkt")
        },
        make("Crossbearing", ["Kreuzpeilung"], .coordinates, "Kreuzpeilung",
             "Der Punkt, den man von zwei Orten aus unter je einem Winkel anpeilt. "
             + "Beispiel: Kreuzpeilung(k1; winkel1; k2; winkel2)", ["koordinate 1", "winkel 1", "koordinate 2", "winkel 2"]) { p in
            let first = try coordinate(p[0], "Kreuzpeilung", 1), second = try coordinate(p[2], "Kreuzpeilung", 3)
            let a = try SolverNumber.require(p[1]), b = try SolverNumber.require(p[3])
            guard let cut = SolverGeodesy.crossbearing(first, a, second, b) else {
                throw SolverError("Kreuzpeilung: Die beiden Richtungen schneiden sich nicht in einem Punkt.")
            }
            return try result(cut, "Kreuzpeilung")
        },
        make("Bearing", ["Peilung"], .coordinates, "Peilung",
             "Der Winkel (Grad, 0 = Nord) von Koordinate 1 zu Koordinate 2. Beispiel: Peilung(k1; k2)",
             ["koordinate 1", "koordinate 2"]) { p in
            let from = try coordinate(p[0], "Peilung", 1), to = try coordinate(p[1], "Peilung", 2)
            return try SolverNumber.format((from.bearing(to: to) * 1e6).rounded() / 1e6)
        },
        make("Distance", ["Abstand"], .coordinates, "Abstand",
             "Der Abstand der beiden Koordinaten in Metern. Beispiel: Abstand(k1; k2)",
             ["koordinate 1", "koordinate 2"]) { p in
            let from = try coordinate(p[0], "Abstand", 1), to = try coordinate(p[1], "Abstand", 2)
            return try SolverNumber.format((from.distance(to: to) * 1000).rounded() / 1000)
        },
        make("ReverseWherIgo", [], .coordinates, "Reverse WherIgo",
             "Löst die Koordinate eines Reverse-WherIgo aus drei sechsstelligen Zahlen. "
             + "Beispiel: ReverseWherIgo(a; b; c)", ["a", "b", "c"]) { p in try reverseWherIgo(p[0], p[1], p[2]) },
        make("AddLatLon", [], .coordinates, "Zu Breite und Länge addieren",
             "Addiert ganze Zahlen zu Breite und Länge, in Tausendsteln einer Minute (+2 = 0,002 Minuten). "
             + "Beispiel: AddLatLon(koordinate; 2; 7)", ["koordinate", "breite", "länge"]) { p in
            let start = try coordinate(p[0], "AddLatLon", 1)
            let lat = try SolverNumber.require(p[1]), lon = try SolverNumber.require(p[2])
            guard lat == lat.rounded(), lon == lon.rounded() else {
                throw SolverError("AddLatLon: Breite und Länge müssen ganze Zahlen sein.")
            }
            return try result(Coordinate(latitude: start.latitude + lat / 60_000, longitude: start.longitude + lon / 60_000),
                              "AddLatLon")
        },
    ]

    // MARK: Helpers

    private static func letterValue(_ c: Character) -> Int {
        switch c {
        case "a"..."z": Int(c.asciiValue! - 96)
        case "ä": 27
        case "ö": 28
        case "ü": 29
        case "ß": 30
        default: 0
        }
    }

    /// The key of a handy keypad (ABC 2, DEF 3, GHI 4, JKL 5, MNO 6, PQRS 7, TUV 8, WXYZ 9); 0 for other characters.
    private static func phoneKey(_ c: Character) -> Int {
        switch c {
        case "a", "b", "c": 2
        case "d", "e", "f": 3
        case "g", "h", "i": 4
        case "j", "k", "l": 5
        case "m", "n", "o": 6
        case "p", "q", "r", "s": 7
        case "t", "u", "v": 8
        case "w", "x", "y", "z": 9
        default: 0
        }
    }

    private static func digits(_ text: String) -> [Int] {
        text.compactMap { $0.isASCII ? $0.wholeNumberValue : nil }
    }

    private static func digitSum(_ value: Int) -> Int { digits(String(value)).reduce(0, +) }

    private static func product(of text: String) throws -> String {
        var result = 1
        for digit in digits(text) {
            let (next, overflow) = result.multipliedReportingOverflow(by: digit)
            if overflow { throw SolverError("Das Querprodukt ist zu groß.") }
            result = next
        }
        return String(result)
    }

    private static func romanValue(_ text: String) throws -> String {
        let values: [Character: Int] = ["I": 1, "V": 5, "X": 10, "L": 50, "C": 100, "D": 500, "M": 1000]
        let numerals = text.trimmingCharacters(in: .whitespaces).uppercased().map { values[$0] }
        guard !numerals.isEmpty, !numerals.contains(nil) else {
            throw SolverError("„\(text)“ ist keine römische Zahl.")
        }
        let numbers = numerals.compactMap { $0 }
        var total = 0
        for (index, number) in numbers.enumerated() {
            total += index + 1 < numbers.count && number < numbers[index + 1] ? -number : number
        }
        return String(total)
    }

    private static func isPrime(_ n: Int) -> Bool {
        if n < 2 { return false }
        if n < 4 { return true }
        if n % 2 == 0 { return false }
        var divisor = 3
        while divisor * divisor <= n {
            if n % divisor == 0 { return false }
            divisor += 2
        }
        return true
    }

    private static func coordinate(_ text: String, _ function: String, _ position: Int) throws -> Coordinate {
        guard let coordinate = Coordinate(parsing: text), coordinate.isValid else {
            throw SolverError("\(function): Parameter \(position) ist keine gültige Koordinate: [\(text)]")
        }
        return coordinate
    }

    private static func result(_ coordinate: Coordinate, _ function: String) throws -> String {
        guard coordinate.latitude.isFinite, coordinate.longitude.isFinite,
              abs(coordinate.latitude) <= 90, abs(coordinate.longitude) <= 180 else {
            throw SolverError("\(function): Das Ergebnis ist keine gültige Koordinate.")
        }
        return coordinate.formatted
    }

    /// Reverse WherIgo (Cachebox `FunctionReverseWherIgo`): the coordinate is hidden in three six-digit numbers.
    private static func reverseWherIgo(_ a: String, _ b: String, _ c: String) throws -> String {
        let parts = [a, b, c].map { Array($0.trimmingCharacters(in: .whitespaces)) }
        for (index, part) in parts.enumerated() where part.count != 6 || !part.allSatisfy({ $0.isASCII && $0.isNumber }) {
            throw SolverError("ReverseWherIgo: Parameter \(index + 1) muss aus 6 Ziffern bestehen: [\(String(part))]")
        }
        let (a, b, c) = (parts[0], parts[1], parts[2])
        let hemispheres: [Character: (String, String)] = ["1": ("N", "E"), "2": ("S", "E"), "3": ("N", "W"), "4": ("S", "W")]
        guard let (ns, ew) = hemispheres[a[3]] else {
            throw SolverError("ReverseWherIgo: Die 4. Ziffer von \(String(a)) muss 1, 2, 3 oder 4 sein.")
        }
        let parity = (c[1].wholeNumberValue! + c[4].wholeNumberValue!) % 2
        let text: String
        if parity == 0 {
            text = "\(ns)\(a[2])\(b[4]).\(b[1])\(c[3])\(a[0])\(c[4])\(a[5]) \(ew)\(a[1])\(c[0])\(c[5]).\(b[3])\(b[0])\(a[4])\(c[1])\(b[5])"
        } else {
            text = "\(ns)\(b[0])\(a[5]).\(a[2])\(c[0])\(c[3])\(c[4])\(a[0]) \(ew)\(b[4])\(c[5])\(a[4]).\(a[1])\(b[3])\(b[5])\(c[1])\(b[1])"
        }
        guard let coordinate = Coordinate(parsing: text), coordinate.isValid else {
            throw SolverError("ReverseWherIgo: Das ist keine gültige Koordinate: [\(text)]")
        }
        return try result(coordinate, "ReverseWherIgo")
    }
}
