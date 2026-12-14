import Foundation
import Testing
@testable import CacheboxCore

@Suite struct LogTemplateTests {
    private var context: LogTemplateContext {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let day = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14))!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 9, minute: 5))!
        return LogTemplateContext(date: day, now: now, finds: 1234, owner: "Mia", cacheName: "Weserrunde",
                                  cacheCode: "GC1ABCD", user: "Longri", calendar: calendar,
                                  locale: Locale(identifier: "de_DE"))
    }

    @Test func fillsTheKnownPlaceholders() {
        let text = LogTemplate.render("TFTC ##owner##! ##cache## (##code##) am ##date## um ##time##, Fund ##finds## – ##user##",
                                      context)
        #expect(text == "TFTC Mia! Weserrunde (GC1ABCD) am 14.12.2026 um 09:05, Fund 1234 – Longri")
        #expect(LogTemplate.render("##datetime##", context) == "14.12.2026 09:05")
    }

    @Test func nameCaseDoesNotMatter() {
        #expect(LogTemplate.render("##OWNER## ##Date##", context) == "Mia 14.12.2026")
    }

    @Test func whatIsNotAPlaceholderStaysAsTyped() {
        #expect(LogTemplate.render("Dose ## 5 und ##unbekannt## und ##", context) == "Dose ## 5 und ##unbekannt## und ##")
        #expect(LogTemplate.render("###owner###", context) == "#Mia#")
        #expect(LogTemplate.render("kein Platzhalter", context) == "kein Platzhalter")
        #expect(LogTemplate.render("", context) == "")
    }

    @Test func unknownValuesBecomeEmpty() {
        var empty = context
        empty.finds = 0
        empty.user = ""
        #expect(LogTemplate.render("Fund ###finds## von ##user##.", empty) == "Fund # von .")
    }

    @Test func theKindFollowsTheLogType() {
        #expect(LogTemplateKind(for: .found) == .found)
        #expect(LogTemplateKind(for: .attended) == .found)
        #expect(LogTemplateKind(for: .didNotFind) == .notFound)
        #expect(LogTemplateKind(for: .note) == .other)
        #expect(LogTemplateKind(for: .needsMaintenance) == .other)
        #expect(Set(LogTemplateKind.allCases.map(\.settingKey)).count == 3)
    }

    @Test func everyPlaceholderTheDialogListsIsFilled() {
        var full = context
        full.owner = "o"; full.cacheName = "c"; full.cacheCode = "k"; full.user = "u"
        for item in LogTemplate.placeholders {
            #expect(LogTemplate.render(item.token, full) != item.token, "\(item.token) is not filled")
        }
        for kind in LogTemplateKind.allCases {
            #expect(!LogTemplate.render(kind.example, full).contains("##"), "\(kind) example has a loose mark")
        }
    }
}
