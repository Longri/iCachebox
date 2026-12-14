import Foundation

/// An error of a solver line. The text always starts with "Fehler:" like the ones Cachebox shows.
struct SolverError: Error, Equatable {
    static let prefix = "Fehler:"
    var message: String
    init(_ text: String) { message = text.hasPrefix(Self.prefix) ? text : "\(Self.prefix) \(text)" }
}

/// Numbers in the solver: text in, text out, always with a point and never with the device's locale.
///
/// Cachebox formats with the device locale in `Round` (`String.format`), so a German phone writes "1,87", which the
/// next line then fails to read as a number. Here every number is written the same way on every device.
enum SolverNumber {
    /// A number as typed: digits with a point or a comma, optionally an exponent. "inf", "nan" and hex are not
    /// numbers here, although `Double("inf")` would take them.
    static func parse(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard isLiteral(trimmed) || (trimmed.first == "-" && isLiteral(String(trimmed.dropFirst()))),
              let value = Double(trimmed) else { return nil }
        return value
    }

    /// Digits with at most one point, then optionally `e`/`E` and an integer exponent; at least one digit.
    static func isLiteral(_ text: String) -> Bool {
        var seenDigit = false, seenPoint = false, index = text.startIndex
        while index < text.endIndex {
            let c = text[index]
            if c.isASCII && c.isNumber {
                seenDigit = true
            } else if c == "." && !seenPoint {
                seenPoint = true
            } else if (c == "e" || c == "E") && seenDigit {
                var rest = text[text.index(after: index)...]
                if rest.first == "+" || rest.first == "-" { rest = rest.dropFirst() }
                return !rest.isEmpty && rest.allSatisfy { $0.isASCII && $0.isNumber }
            } else {
                return false
            }
            index = text.index(after: index)
        }
        return seenDigit
    }

    /// A result: whole numbers without ".0", others as short as they can be written back exactly, and never with
    /// an exponent (a coordinate built out of "1e-05" would not parse).
    static func format(_ value: Double) throws -> String {
        guard value.isFinite else { throw SolverError("Das Ergebnis ist keine Zahl.") }
        if value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
        let shortest = "\(value)"
        guard shortest.contains("e") || shortest.contains("E") else { return shortest }
        // Swift writes very small and very large numbers with an exponent: spell them out instead
        var text = String(format: "%.15f", value)
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text
    }

    /// A number read from the text of an operand or a parameter; the error names what was wrong.
    static func require(_ text: String) throws -> Double {
        guard let value = parse(text) else {
            throw SolverError(text.trimmingCharacters(in: .whitespaces).isEmpty
                              ? "Es fehlt eine Zahl."
                              : "„\(text)“ ist keine Zahl.")
        }
        return value
    }

    /// `Round`: half up on the decimal digits of the shortest representation – what Java prints and what a person
    /// doing the sum on paper gets, so 1.005 becomes 1.01 and 2.5 becomes 3 (C's `printf` would say 1.00 and 2).
    static func rounded(_ value: Double, digits: Int) throws -> String {
        guard value.isFinite, digits >= 0, digits <= 15 else { throw SolverError("Das Ergebnis ist keine Zahl.") }
        var decimal = Decimal(string: "\(value)") ?? Decimal(value)
        var result = Decimal()
        NSDecimalRound(&result, &decimal, digits, .plain)
        var text = NSDecimalNumber(decimal: result).stringValue
        if text == "NaN" { throw SolverError("Das Ergebnis ist keine Zahl.") }
        if digits > 0 {
            if !text.contains(".") { text += "." }
            let have = text.split(separator: ".", omittingEmptySubsequences: false).last?.count ?? 0
            if have < digits { text += String(repeating: "0", count: digits - have) }
        }
        return text == "-0" ? "0" : text
    }
}
