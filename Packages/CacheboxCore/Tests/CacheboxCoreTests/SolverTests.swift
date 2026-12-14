import Foundation
import Testing
@testable import CacheboxCore

/// The expected results of the first groups were taken from Cachebox itself: its solver package was compiled
/// outside the repository and fed the same lines. Where this solver deliberately differs the test says so.
@Suite("Solver")
struct SolverTests {
    private func results(_ lines: String..., lookup: @escaping Solver.CoordinateLookup = { _ in nil }) -> [String] {
        Solver(lookup: lookup).solve(lines).lines.map(\.result)
    }

    private func last(_ lines: String..., lookup: @escaping Solver.CoordinateLookup = { _ in nil }) -> String {
        Solver(lookup: lookup).solve(lines).lines.last?.result ?? ""
    }

    // MARK: Arithmetic - as in Cachebox

    @Test func operatorsBindInTheOrderOfCachebox() {
        #expect(results("A=5", "B=A+2*3", "C=(A+B)*2", "D=A-B-C") == ["5", "11", "32", "-38"])
        #expect(last("10/4") == "2.5")
        #expect(last("5-3") == "2")
        #expect(last("1000000*1000000") == "1000000000000")      // Cachebox wraps around at 32 bits
    }

    /// `^` goes left to right in Cachebox, so does it here.
    @Test func powerGoesLeftToRight() {
        #expect(last("2^3^2") == "64")
        #expect(last("2^0.5") == "1.4142135623730951")
    }

    /// `A:3` writes the number with leading zeros up to three places; it binds looser than + and -.
    @Test func colonPadsWithZeros() {
        #expect(results("A=5", "G=A:3") == ["5", "005"])
        #expect(last("1+2:4") == "0003")
    }

    @Test func decimalCommaIsReadAsPoint() {
        #expect(last("1,5+1") == "2.5")
        #expect(last("0.1+0.2") == "0.30000000000000004")
        #expect(last("1/3") == "0.3333333333333333")
    }

    @Test func variablesIgnoreCase() {
        #expect(results("a=1", "A=2", "a+A", "b=3") == ["1", "2", "4", "3"])
        #expect(last("A=2", "a+B") == "fehlt: B")
    }

    // MARK: Putting things together

    @Test func thingsNextToEachOtherArePutTogether() {
        #expect(results("A=5", "B=11", "A B") == ["5", "11", "511"])
        #expect(last("A=5", "M=\"x\" A \"y\"") == "x5y")
        #expect(last("1 2+3 4") == "154")                 // "1", then 2+3, then "4"
        #expect(last("(1+2)(3+4)") == "37")
        #expect(last("\"a\"\"b\"") == "ab")
    }

    /// The things a person writes for a coordinate: a text with the fixed part and the variables in between.
    @Test func buildsACoordinateFromAFormula() {
        let output = Solver().solve(["A=3", "B=4", "\"N 53° 12.\" (A+B)*2 A", "\"N 53° 0\" A \".\" B 5 0"])
        #expect(output.lines[2].result == "N 53° 12.143")
        #expect(output.lines[3].result == "N 53° 03.450")
        #expect(output.coordinate(atLine: 3) == nil)       // only latitude: needs the next line
    }

    /// Cachebox drops the leading zeros of a number that is only written down; this solver does not.
    @Test func aNumberThatIsOnlyWrittenKeepsItsDigits() {
        #expect(results("U=007", "V=U+1", "W=007 8") == ["007", "8", "0078"])
        #expect(last("T=1.50") == "1.50")
    }

    // MARK: Missing variables and errors

    @Test func unknownNamesAreMissingVariables() {
        let output = Solver().solve(["N 53° 12", "A=Foo", "B=A+1", "C=Foo+Bar"])
        #expect(output.lines[0].kind == .missing)
        #expect(output.lines[0].result == "fehlt: 53°, N")
        #expect(output.lines[1].result == "fehlt: Foo")
        #expect(output.missingVariables == ["53°", "Bar", "Foo", "N"])
        // a variable that hangs on a missing one is an error, not a second "missing"
        #expect(output.lines[2].kind == .error)
    }

    @Test func missingVariablesCanBeSetLater() {
        let output = Solver().solve(["A=B+1", "B=2"])
        #expect(output.lines[0].result == "fehlt: B")
        #expect(output.lines[1].result == "2")
        // the order matters, as in Cachebox: lines are worked through from the top
        #expect(Solver().solve(["B=2", "A=B+1"]).lines[1].result == "3")
    }

    @Test func emptyAssignmentSetsAnEmptyVariable() {
        let output = Solver().solve(["A=", "B=\"x\" A \"y\""])
        #expect(output.lines[0].kind == .value)
        #expect(output.lines[0].result == "")
        #expect(output.lines[1].result == "xy")
        #expect(output.missingVariables.isEmpty)
    }

    @Test func errorsAreMarkedAndTravelThroughVariables() {
        let output = Solver().solve(["A=1+", "B=A+1", "C=(", "D=)", "E=7/0", "F=\"abc", "G=Länge()", "H=5=A", "5=A"])
        #expect(output.lines.map(\.kind) == [.error, .error, .error, .error, .error, .error, .error, .error, .error])
        #expect(output.lines.allSatisfy { $0.result.hasPrefix("Fehler:") })
        #expect(output.lines[1].result == output.lines[0].result)
    }

    @Test func commentsAndBlankLinesAreEmpty() {
        let output = Solver().solve(["# nur ein Kommentar", "", "   ", "A=3 # und ein Rest", "A \"#1\" # Rest"])
        #expect(output.lines.map(\.kind) == [.empty, .empty, .empty, .value, .value])
        #expect(output.lines[3].result == "3")
        #expect(output.lines[4].result == "3#1")           // a # inside a text is no comment
    }

    @Test func typographicQuotesFromTheKeyboardAreAccepted() {
        #expect(last("„N 53°“ “ 12”") == "N 53° 12")
    }

    @Test func unaryMinusWorks() {
        #expect(results("A=5", "-A", "A*-1", "3--2", "--3", "2^-1", "-2^2") == ["5", "-5", "-5", "5", "3", "0.5", "-4"])
    }

    @Test func divisionByZeroIsAnError() {
        let output = Solver().solve(["1/0"])
        #expect(output.lines[0].kind == .error)
    }

    // MARK: Functions

    @Test func textFunctions() {
        #expect(results("AS(\"abc\")", "AlphaSum(\"Zä ß\")", "AlphaCT(\"xyz\")", "AlphaPos(\"c\")", "AlphaPos(\"\")",
                        "AlphaPos(\"7\")") == ["6", "83", "21", "3", "0", "0"])
        #expect(results("HandyCode(\"a\")", "PhoneCode(\"s\")", "PhoneCode(\"z\")", "PhoneSum(\"abc\")") == ["2", "7", "9", "6"])
        #expect(results("Length(\"hello\")", "Length(\"\")", "Länge(12345)", "Laenge(\"ab\")", "Len(\"abc\")") == ["5", "0", "5", "2", "3"])
        #expect(results("Reverse(\"abc\")", "Reverse(123)", "Rot13(\"Hello\")", "Rot13(\"Aä1\")") == ["cba", "321", "Uryyb", "Nä1"])
        #expect(results("Mid(\"abcdef\";2;3)", "Mid(\"abcdef\";2)", "Mid(\"abcdef\";1;0)", "Mid(\"x\";1;1)") == ["bcd", "b", "", "x"])
    }

    @Test func midRefusesWhatDoesNotFit() {
        #expect(last("Mid(\"abcdef\";9)").hasPrefix("Fehler:"))
        #expect(last("Mid(\"abcdef\";0)").hasPrefix("Fehler:"))
        #expect(last("Mid(\"abcdef\";5;9)").hasPrefix("Fehler:"))
    }

    @Test func numberFunctions() {
        #expect(results("QS(1234)", "Crosstotal(5678)", "qs(99)", "QS(-12)", "QS(1.5)") == ["10", "26", "18", "3", "6"])
        #expect(results("IQS(999)", "IQS(0)", "IQP(1234)", "IQP(0)", "Querprodukt(1234)") == ["9", "0", "8", "0", "24"])
        #expect(results("Rom2Dec(\"XIV\")", "Rom2Dec(\"MCMXCIV\")", "Rom2Dec(\"xl\")") == ["14", "1994", "40"])
        #expect(results("Primzahl(5)", "Primzahl(1)", "PrimeIndex(11)", "PrimeIndex(12)", "PrimIndex(2)") == ["11", "2", "5", "0", "1"])
        #expect(results("Int(-5.8)", "Int(7)", "Ganzzahl(5.9)", "Pi()") == ["-5", "7", "5", "3.141592653589793"])
    }

    /// Cachebox formats with the device's locale ("1,87" on a German phone) and rounds as `printf` does; here
    /// it is a point on every device, and halves go up.
    @Test func roundUsesAPointAndRoundsHalvesUp() {
        #expect(results("Round(1.8672;2)", "Round(1,8672;2)", "Runden(2.5;0)", "Round(-2.5;0)", "Round(1.005;2)", "Round(2;2)")
                == ["1.87", "1.87", "3", "-3", "1.01", "2.00"])
        #expect(last("Round(1.5;-1)").hasPrefix("Fehler:"))
        #expect(results("A=Round(1.8672;2)", "A+1") == ["1.87", "2.87"])
    }

    @Test func functionsAcceptEveryKindOfBracket() {
        #expect(results("QS[123]", "QS{12}", "Pi ()", "Length (\"abc\")") == ["6", "3", "3.141592653589793", "3"])
    }

    @Test func wrongNumberOfParametersIsAnError() {
        #expect(last("QS(1;2)").hasPrefix("Fehler:"))
        #expect(last("Pi(1)").hasPrefix("Fehler:"))
        #expect(last("Mid(\"abc\")").hasPrefix("Fehler:"))
    }

    @Test func errorsInsideAParameterTravelOutward() {
        #expect(last("QS(Mid(\"abc\";9))").hasPrefix("Fehler:"))
        #expect(last("Int(\"x\")").hasPrefix("Fehler:"))
        #expect(last("Rom2Dec(\"hello\")").hasPrefix("Fehler:"))
        #expect(last("Primzahl(0)").hasPrefix("Fehler:"))
    }

    @Test func aVariableMayBeNamedLikeAFunction() {
        #expect(results("AS=5", "AS+1", "AS(\"abc\")") == ["5", "6", "6"])
    }

    // MARK: Coordinates

    private let home = "N 53° 04.548 E 008° 48.432"

    @Test func bearingAndDistance() {
        let hamburg = "N 53° 33.018 E 009° 59.580"
        let bearing = Double(last("Peilung(\"\(home)\"; \"\(hamburg)\")")) ?? 0
        let distance = Double(last("Abstand(\"\(home)\"; \"\(hamburg)\")")) ?? 0
        #expect(abs(bearing - 55) < 2)
        #expect(abs(distance - 94_400) < 1_000)
    }

    @Test func projectionAndBackAgain() {
        let moved = last("Projektion(\"\(home)\"; 1000; 90)")
        #expect(moved.hasPrefix("N 53° 04.5"))
        let distance = Double(last("Abstand(\"\(home)\"; \"\(moved)\")")) ?? 0
        let bearing = Double(last("Bearing(\"\(home)\"; \"\(moved)\")")) ?? 0
        #expect(abs(distance - 1000) < 2)
        #expect(abs(bearing - 90) < 0.1)
    }

    @Test func coordinatesComeFromLookup() {
        let lookup: Solver.CoordinateLookup = { code in
            code.uppercased() == "GC1ABC" ? Coordinate(latitude: 53.0758, longitude: 8.8072) : nil
        }
        #expect(last("$GC1ABC", lookup: lookup) == "N 53° 04.548 E 008° 48.432")
        #expect(last("$gc1abc", lookup: lookup) == "N 53° 04.548 E 008° 48.432")
        #expect(last("$GC9999", lookup: lookup).hasPrefix("Fehler:"))
        let moved = last("Projektion($GC1ABC; 100; 0)", lookup: lookup)
        #expect(moved.hasPrefix("N 53° 04.6"))
    }

    @Test func aWaypointCannotBeSetFromTheSolver() {
        let lookup: Solver.CoordinateLookup = { _ in Coordinate(latitude: 53, longitude: 8) }
        #expect(last("$GC1ABC=\"\(home)\"", lookup: lookup).hasPrefix("Fehler:"))
    }

    @Test func badCoordinateIsAnErrorThatNamesTheParameter() {
        let message = last("Projektion(\"unsinn\"; 1; 1)")
        #expect(message.hasPrefix("Fehler:") && message.contains("Parameter 1"))
    }

    /// Aviation Formulary, "intersecting radials": from 51.8853°N 0.2545°E on 108.55° and from 49.0034°N 2.5735°E
    /// on 32.44° they meet at 50.9078°N 4.5084°E.
    @Test func crossbearingMeetsWhereTwoRadialsDo() throws {
        let one = "N 51° 53.118 E 000° 15.270", two = "N 49° 00.204 E 002° 34.410"
        let text = last("Kreuzpeilung(\"\(one)\"; 108.55; \"\(two)\"; 32.44)")
        let point = try #require(Coordinate(parsing: text))
        #expect(abs(point.latitude - 50.9078) < 0.001)
        #expect(abs(point.longitude - 4.5084) < 0.001)
    }

    @Test func parallelRadialsDoNotMeetBeforeTheyCrossTheGlobe() {
        // two radials leaving the equator due north meet at the pole; that is a point, so it is no error
        #expect(!last("Kreuzpeilung(\"N 10° 00.000 E 010° 00.000\"; 0; \"N 10° 00.000 E 020° 00.000\"; 0)").isEmpty)
        // the same line twice has no single crossing point
        #expect(last("Schnittpunkt(\"\(home)\"; \"N 53° 10.000 E 008° 50.000\"; \"\(home)\"; \"N 53° 10.000 E 008° 50.000\")")
            .hasPrefix("Fehler:"))
    }

    @Test func intersectionOfTwoShortLines() throws {
        // a cross made of two lines of 200 m: the cut is the middle
        let middle = Coordinate(latitude: 53.0758, longitude: 8.8072)
        let (north, south) = (middle.projected(bearing: 0, distance: 200), middle.projected(bearing: 180, distance: 200))
        let (east, west) = (middle.projected(bearing: 90, distance: 200), middle.projected(bearing: 270, distance: 200))
        let text = last("Schnittpunkt(\"\(north.formatted)\"; \"\(south.formatted)\"; \"\(west.formatted)\"; \"\(east.formatted)\")")
        let cut = try #require(Coordinate(parsing: text))
        #expect(cut.distance(to: middle) < 3)
    }

    @Test func addLatLonAddsThousandthsOfMinutes() {
        #expect(last("AddLatLon(\"\(home)\"; 2; 7)") == "N 53° 04.550 E 008° 48.439")
        #expect(last("AddLatLon(\"\(home)\"; 1.5; 7)").hasPrefix("Fehler:"))
    }

    /// Worked through by hand from the rule (Cachebox `FunctionReverseWherIgo`): the 4th digit of the first number
    /// names the hemispheres, the parity of the 2nd and 5th digit of the third one picks one of two layouts.
    @Test func reverseWherIgoReadsThreeNumbers() {
        // a=105173 b=246831 c=927540: c2+c5 = 2+4 is even, so  N a3 b5 . b2 c4 a1 c5 a6   E a2 c1 c6 . b4 b1 a5 c2 b6
        //                                                         = N53.45143               E090.82721
        #expect(last("ReverseWherIgo(105173; 246831; 927540)") == "N 53° 27.086 E 090° 49.633")
        // a=105173 b=146801 c=927550: 2+5 is odd, so  N b1 a6 . a3 c1 c4 c5 a1   E b5 c6 a5 . a2 b4 b6 c2 b2
        //                                               = N13.59551               E007.08124
        #expect(last("ReverseWherIgo(105173; 146801; 927550)") == "N 13° 35.731 E 007° 04.874")
        #expect(last("ReverseWherIgo(12345; 1; 2)").hasPrefix("Fehler:"))             // not six digits
        #expect(last("ReverseWherIgo(105973; 246831; 927540)").hasPrefix("Fehler:"))   // 4th digit is 9
    }

    // MARK: Output of a whole run

    @Test func coordinateOfALineOrOfTwoLines() throws {
        let output = Solver().solve(["lat=\"N 53° 04.548\"", "lon=\"E 008° 48.432\"", "lat", "lat \" \" lon", "\"unsinn\""])
        // latitude alone is no coordinate, but the first line together with the second one is
        let both = try #require(output.coordinate(atLine: 0))
        #expect(abs(both.latitude - 53.0758) < 1e-6 && abs(both.longitude - 8.8072) < 1e-6)
        #expect(output.coordinate(atLine: 3) != nil)
        #expect(output.coordinate(atLine: 4) == nil)
        #expect(output.coordinate(atLine: 99) == nil)
    }

    @Test func variableOfALineIsReported() {
        let output = Solver().solve(["Abc=5", "Abc+1"])
        #expect(output.lines[0].variable == "Abc")
        #expect(output.lines[1].variable == nil)
    }

    @Test func linesOfTheStoredText() {
        #expect(Solver.lines(of: "A=1\nB=2\n") == ["A=1", "B=2"])
        #expect(Solver.lines(of: "A=1\r\nB=2") == ["A=1", "B=2"])
        #expect(Solver.lines(of: "") == [])
        #expect(Solver.text(of: ["A=1", "B=2", "", "  "]) == "A=1\nB=2")
        #expect(Solver.text(of: ["", "A=1", ""]) == "\nA=1")          // an empty line in the middle or at the top stays
    }

    @Test func everyFunctionHasADescriptionAndWorksUnderEveryName() {
        for function in SolverFunction.all {
            #expect(!function.summary.isEmpty && !function.title.isEmpty)
            for name in [function.name] + function.aliases where !name.contains(" ") {
                #expect(SolverFunction.named(name)?.name == function.name, "\(name)")
            }
        }
        #expect(Set(SolverFunction.all.map(\.name)).count == SolverFunction.all.count)
        #expect(SolverFunction.functions(in: .coordinates).count == 7)
    }

    /// A realistic mystery: the coordinate is hidden in the letters of a word and a few sums.
    @Test func aWholeMystery() {
        let lines = [
            "# Rätsel: Wort ist EICHE",
            "wort=\"EICHE\"",
            "a=AlphaSum(wort)",          // 5+9+3+8+5 = 30
            "b=Quersumme(a)",            // 3
            "c=IQS(1999)",               // 1999 -> 28 -> 10 -> 1
            "\"N 53° 0\" b \".\" a c 4",
            "\"E 008° 4\" c \".\" (a+b)*10 2",
        ]
        let output = Solver().solve(lines)
        #expect(output.lines[2].result == "30")
        #expect(output.lines[3].result == "3")
        #expect(output.lines[4].result == "1")
        #expect(output.lines[5].result == "N 53° 03.3014")
        #expect(output.lines[6].result == "E 008° 41.3302")
        #expect(output.missingVariables.isEmpty)
    }
}
