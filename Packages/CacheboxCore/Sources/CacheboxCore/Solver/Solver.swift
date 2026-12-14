import Foundation

/// The solver of Cachebox ("Solver 2"): a list of lines, each with a formula, and next to each line what comes
/// out of it. Variables are set with `A=5` and are read by name; the lines are worked through from top to bottom.
///
///     A=3                         3
///     B=A*2+1                     7
///     "N 53° 0" A "." B 5 0       N 53° 03.750        (things next to each other are put together)
///     Quersumme(1234)             10
///     Projektion($GC1234; 100; 45)  N …               ($CODE is the coordinate of a cache or waypoint)
///
/// Written for iCacheBox, not ported: Cachebox's `SolverLine` cuts the text up with placeholders, this one reads it
/// with a small parser. What a formula means is the same as there - the cases in `SolverTests` were checked against
/// Cachebox itself - with the differences listed below.
///
/// - Unary minus works (`A*-1`), a number that is only written down keeps its digits (`007` stays `007` until it is
///   calculated with), division by zero is an error instead of "Infinity", and every number is written with a point.
/// - `^` is left to right like in Cachebox (`2^3^2` = 64), unlike in mathematics.
/// - A comment is everything after `#` (outside a quoted text), at every time; Cachebox cuts off one character too
///   many and only when it loads the lines.
/// - `$CODE = coordinate` (writing a waypoint from the solver) is not possible; it would change a waypoint every
///   time a line is looked at. The result of a line is put into a waypoint on request instead.
public struct Solver: Sendable {
    /// Finds the coordinate of a cache or waypoint by its code (`$GC1234`); nil if there is none.
    public typealias CoordinateLookup = @Sendable (_ code: String) -> Coordinate?

    private let lookup: CoordinateLookup

    public init(lookup: @escaping CoordinateLookup = { _ in nil }) {
        self.lookup = lookup
    }

    /// What comes out of one line.
    public struct Line: Equatable, Sendable {
        public enum Kind: Equatable, Sendable {
            /// A blank line or a comment.
            case empty
            case value
            case error
            /// The line uses names nobody has set yet; `result` lists them.
            case missing
        }

        public var text: String
        public var result: String
        public var kind: Kind
        /// The variable this line sets (in the spelling used in the line), if it does.
        public var variable: String?

        public init(text: String, result: String, kind: Kind, variable: String?) {
            self.text = text
            self.result = result
            self.kind = kind
            self.variable = variable
        }
    }

    public struct Output: Equatable, Sendable {
        public var lines: [Line]
        /// Every name that is used but never set, in alphabetical order.
        public var missingVariables: [String]

        public init(lines: [Line], missingVariables: [String]) {
            self.lines = lines
            self.missingVariables = missingVariables
        }

        /// The coordinate a line makes, like Cachebox's "add waypoint" and "map centre" use it: the result of the
        /// line, or - if that is only half of one - the results of this line and the next one put together
        /// (latitude in the first, longitude in the second).
        public func coordinate(atLine index: Int) -> Coordinate? {
            guard lines.indices.contains(index) else { return nil }
            func text(_ line: Line) -> String? { line.kind == .value ? line.result : nil }
            guard let first = text(lines[index]) else { return nil }
            if let coordinate = Coordinate(parsing: first), coordinate.isValid { return coordinate }
            guard lines.indices.contains(index + 1), let second = text(lines[index + 1]) else { return nil }
            if let coordinate = Coordinate(parsing: first + " " + second), coordinate.isValid { return coordinate }
            return nil
        }
    }

    /// Works through the lines.
    public func solve(_ lines: [String]) -> Output {
        var run = Run(lookup: lookup)
        let results = lines.map { run.evaluate($0) }
        return Output(lines: results, missingVariables: run.missing.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending })
    }

    /// Works through the stored text (one line per line).
    public func solve(text: String) -> Output { solve(Solver.lines(of: text)) }

    /// The stored text as lines; a trailing line break does not make an empty line.
    public static func lines(of text: String) -> [String] {
        var lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        if lines.last == "" { lines.removeLast() }
        return lines
    }

    /// The lines as the text that is stored: without the empty line the screen keeps at the end.
    public static func text(of lines: [String]) -> String {
        var lines = lines
        while lines.last?.trimmingCharacters(in: .whitespaces).isEmpty == true { lines.removeLast() }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Reading and evaluating a line

/// One pass over all lines: the variables set so far and the names that were missing.
private struct Run {
    let lookup: Solver.CoordinateLookup
    /// The value of a variable, or the error its line ended in (so it is not reported as missing later).
    var variables: [String: Result<String, SolverError>] = [:]
    var missing: Set<String> = []

    mutating func evaluate(_ text: String) -> Solver.Line {
        let tokens: [Token]
        do { tokens = try Token.read(text) } catch let error as SolverError {
            return .init(text: text, result: error.message, kind: .error, variable: nil)
        } catch { return .init(text: text, result: "\(error)", kind: .error, variable: nil) }
        guard !tokens.isEmpty else { return .init(text: text, result: "", kind: .empty, variable: nil) }

        var parser = Parser(tokens: tokens, run: self)
        var variable: String?
        var outcome: Result<String, SolverError>
        do {
            if tokens.count >= 2, tokens[1] == .equals, case .word(let name) = tokens[0] {
                guard Parser.isVariableName(name) else { throw SolverError("Ungültiger Variablenname: \(name)") }
                parser.position = 2
                variable = name
                let value = try parser.expression(emptyAllowed: true)
                try parser.finish()
                outcome = .success(value)
            } else if tokens.count >= 2, tokens[1] == .equals, case .coordinate(let code) = tokens[0] {
                throw SolverError("Ein Wegpunkt lässt sich im Solver nicht setzen ($\(code)=…). "
                                  + "Lege dafür aus dem Ergebnis einen Wegpunkt an.")
            } else {
                outcome = .success(try parser.expression(emptyAllowed: false))
                try parser.finish()
            }
        } catch let error as SolverError {
            outcome = .failure(error)
        } catch {
            outcome = .failure(SolverError("\(error)"))
        }
        missing.formUnion(parser.missing)

        let kind: Solver.Line.Kind
        var result: String
        if !parser.missing.isEmpty {
            // like Cachebox, a line with names nobody has set shows only that, whatever else is wrong with it
            kind = .missing
            result = "fehlt: " + parser.missing.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }.joined(separator: ", ")
            if let variable {
                self.variables[variable.lowercased()] = .failure(SolverError("\(variable) hängt von fehlenden Variablen ab."))
            }
        } else {
            switch outcome {
            case .success(let value): kind = .value; result = value
            case .failure(let error): kind = .error; result = error.message
            }
            if let variable { self.variables[variable.lowercased()] = outcome }
        }
        return .init(text: text, result: result, kind: kind, variable: variable)
    }
}

// MARK: - Tokens

private enum Token: Equatable {
    case number(String)        // as written, with a point
    case word(String)
    case string(String)
    case coordinate(String)    // $CODE, without the $
    case op(Character)         // + - * / ^ :
    case equals
    case open, close, semicolon

    /// What can start a part of a line - the things that are put together when they stand next to each other.
    var startsOperand: Bool {
        switch self {
        case .number, .word, .string, .coordinate, .open: true
        default: false
        }
    }

    static let delimiters: Set<Character> = ["(", ")", "[", "]", "{", "}", "\"", ";", "=", ":", "+", "-", "*", "/", "^", "#"]

    static func read(_ line: String) throws -> [Token] {
        // the keyboard of a phone writes typographic quotes
        let characters = Array(line.map { "“”„".contains($0) ? "\"" : $0 })
        var tokens: [Token] = []
        var index = 0
        while index < characters.count {
            let c = characters[index]
            if c.isWhitespace { index += 1; continue }
            switch c {
            case "#": return tokens                            // a comment runs to the end of the line
            case "(", "[", "{": tokens.append(.open)
            case ")", "]", "}": tokens.append(.close)
            case ";": tokens.append(.semicolon)
            case "=": tokens.append(.equals)
            case "+", "-", "*", "/", "^", ":": tokens.append(.op(c))
            case "\"":
                guard let end = characters[(index + 1)...].firstIndex(of: "\"") else {
                    throw SolverError("Das Anführungszeichen \" wird nicht geschlossen.")
                }
                tokens.append(.string(String(characters[(index + 1)..<end])))
                index = end
            default:
                var end = index
                while end < characters.count, !characters[end].isWhitespace, !delimiters.contains(characters[end]) { end += 1 }
                let run = String(characters[index..<end])
                if run.first == "$" {
                    tokens.append(.coordinate(String(run.dropFirst())))
                } else if SolverNumber.isLiteral(run.replacingOccurrences(of: ",", with: ".")) {
                    tokens.append(.number(run.replacingOccurrences(of: ",", with: ".")))
                } else {
                    tokens.append(.word(run))
                }
                index = end - 1
            }
            index += 1
        }
        return tokens
    }
}

// MARK: - Parser and evaluator

/// Reads the tokens of one line and calculates as it goes. From the loosest binding to the tightest:
/// things next to each other are put together, `:` (zero-padding), `+ -`, `* /`, `^`, minus in front, the parts.
private struct Parser {
    let tokens: [Token]
    var run: Run
    var position = 0
    var missing: Set<String> = []

    init(tokens: [Token], run: Run) {
        self.tokens = tokens
        self.run = run
    }

    var peek: Token? { position < tokens.count ? tokens[position] : nil }

    static func isVariableName(_ name: String) -> Bool {
        guard let first = name.first, first.isLetter || first == "_" else { return false }
        return name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    /// Everything must have been read; what is left is a bracket or an `=` in the wrong place.
    func finish() throws {
        guard let token = peek else { return }
        switch token {
        case .close: throw SolverError("Eine Klammer wird geschlossen, die nie geöffnet wurde.")
        case .equals: throw SolverError("Links vom = muss eine Variable stehen.")
        case .semicolon: throw SolverError("Das ; steht außerhalb einer Funktion.")
        default: throw SolverError("Das kann nicht gelesen werden.")
        }
    }

    // concatenation: several operands next to each other
    mutating func expression(emptyAllowed: Bool) throws -> String {
        guard let first = peek, first.startsOperand || first == .op("-") || first == .op("+") else {
            if emptyAllowed { return "" }
            throw SolverError("Hier fehlt etwas zum Rechnen.")
        }
        var text = try colon()
        while let next = peek, next.startsOperand { text += try colon() }
        return text
    }

    // `A:3` writes A with leading zeros up to three characters
    private mutating func colon() throws -> String {
        var left = try sum()
        while peek == .op(":") {
            position += 1
            let width = try SolverNumber.require(try sum())
            let number = try SolverNumber.format(try SolverNumber.require(left))
            left = String(repeating: "0", count: max(0, Int(width) - number.count)) + number
        }
        return left
    }

    private mutating func sum() throws -> String {
        var left = try product()
        while let token = peek, token == .op("+") || token == .op("-") {
            position += 1
            let right = try SolverNumber.require(try product())
            let value = try SolverNumber.require(left)
            left = try SolverNumber.format(token == .op("+") ? value + right : value - right)
        }
        return left
    }

    private mutating func product() throws -> String {
        var left = try unary()
        while let token = peek, token == .op("*") || token == .op("/") {
            position += 1
            let right = try SolverNumber.require(try unary())
            let value = try SolverNumber.require(left)
            if token == .op("/"), right == 0 { throw SolverError("Division durch 0.") }
            left = try SolverNumber.format(token == .op("*") ? value * right : value / right)
        }
        return left
    }

    private mutating func unary() throws -> String {
        if peek == .op("-") {
            position += 1
            return try SolverNumber.format(-(try SolverNumber.require(try unary())))
        }
        if peek == .op("+") { position += 1; return try unary() }
        return try power()
    }

    // `2^3^2` is (2^3)^2 = 64, left to right, as in Cachebox
    private mutating func power() throws -> String {
        var left = try primary()
        while peek == .op("^") {
            position += 1
            let exponent = try SolverNumber.require(try signedPrimary())
            let base = try SolverNumber.require(left)
            left = try SolverNumber.format(pow(base, exponent))
        }
        return left
    }

    private mutating func signedPrimary() throws -> String {
        if peek == .op("-") {
            position += 1
            return try SolverNumber.format(-(try SolverNumber.require(try signedPrimary())))
        }
        return try primary()
    }

    private mutating func primary() throws -> String {
        guard let token = peek else { throw SolverError("Hier fehlt etwas zum Rechnen.") }
        position += 1
        switch token {
        case .number(let text): return text
        case .string(let text): return text
        case .coordinate(let code):
            guard let coordinate = run.lookup(code), coordinate.isValid else {
                throw SolverError("Cache oder Wegpunkt [\(code)] nicht gefunden.")
            }
            return coordinate.formatted
        case .open:
            let text = try arguments(allowEmpty: false).joined()
            return text
        case .word(let name):
            if peek == .open, let function = SolverFunction.named(name) {
                position += 1
                return try call(function, arguments: try arguments(allowEmpty: true))
            }
            return try variable(name)
        case .op, .equals, .close, .semicolon:
            position -= 1
            throw SolverError("Hier fehlt etwas zum Rechnen.")
        }
    }

    private mutating func variable(_ name: String) throws -> String {
        switch run.variables[name.lowercased()] {
        case .success(let value): return value
        case .failure(let error): throw error
        case nil:
            missing.insert(name)
            return ""
        }
    }

    /// The parts of a bracket, split at `;`, up to its closing bracket (the opening one is read already).
    private mutating func arguments(allowEmpty: Bool) throws -> [String] {
        var parts: [String] = []
        if allowEmpty, peek == .close { position += 1; return [] }
        while true {
            parts.append(try expression(emptyAllowed: true))
            if peek == .semicolon { position += 1; continue }
            guard peek == .close else { throw SolverError("Es fehlt eine schließende Klammer.") }
            position += 1
            return parts
        }
    }

    private func call(_ function: SolverFunction, arguments: [String]) throws -> String {
        guard function.arity.contains(arguments.count) else {
            let count = function.arity.lowerBound == function.arity.upperBound
                ? "\(function.arity.lowerBound)" : "\(function.arity.lowerBound)–\(function.arity.upperBound)"
            throw SolverError("Die Funktion \(function.name) braucht \(count) Parameter, hier sind es \(arguments.count).")
        }
        return try function.run(arguments)
    }
}
