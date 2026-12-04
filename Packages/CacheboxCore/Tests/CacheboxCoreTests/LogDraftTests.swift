import Foundation
import Testing
@testable import CacheboxCore

// Everything below is made up; nothing here talks to geocaching.com.

@Suite struct LogDraftTests {
    private func database() throws -> DraftDatabase {
        let folder = URL(filePath: NSTemporaryDirectory()).appending(path: UUID().uuidString)
        return try DraftDatabase(url: folder.appending(path: "Drafts.db3"))
    }

    private func draft(_ code: String = "GCTEST1", type: LogType = .found, date: Date = Date(),
                       text: String = "Gefunden, danke!") -> LogDraft {
        LogDraft(cacheCode: code, cacheName: "Testcache", cacheType: .traditional, listName: "Liste",
                 date: date, type: type, text: text, foundNumber: 42)
    }

    // MARK: - Log types

    @Test func theGroundspeakIdsAreTheOnesCacheboxSends() {
        #expect(LogType.found.gcLogTypeID == 2)
        #expect(LogType.didNotFind.gcLogTypeID == 3)
        #expect(LogType.note.gcLogTypeID == 4)
        #expect(LogType.attended.gcLogTypeID == 10)
        #expect(LogType.webcamPhoto.gcLogTypeID == 11)
        #expect(LogType.needsMaintenance.gcLogTypeID == 45)
        #expect(LogType.ownerMaintenance.gcLogTypeID == 46)
    }

    @Test func anIdFindsItsTypeAgain() {
        for type in LogType.allCases where type != .other {
            #expect(LogType(gcLogTypeID: type.gcLogTypeID) == type, "\(type)")
        }
        #expect(LogType(gcLogTypeID: 999) == nil)
    }

    @Test func aFindCountsAsAFindAnEventOnlyWhenItWasAttended() {
        #expect(LogType.found.countsAsFound)
        #expect(LogType.attended.countsAsFound)
        #expect(LogType.webcamPhoto.countsAsFound)
        #expect(!LogType.willAttend.countsAsFound)
        #expect(!LogType.didNotFind.countsAsFound)
        #expect(!LogType.note.countsAsFound)
    }

    @Test func theOfferedTypesFollowTheCacheType() {
        #expect(LogType.userTypes(for: .traditional).first == .found)
        #expect(LogType.userTypes(for: .event).prefix(2) == [.willAttend, .attended])
        #expect(LogType.userTypes(for: .webcam).first == .webcamPhoto)
        #expect(LogType.userTypes(for: .traditional).contains(.note))
        // an Opencaching cache has no "Wartung nötig" and no "Notiz" on geocaching.com
        #expect(!LogType.userTypes(for: .traditional, isGeocachingCom: false).contains(.note))
        #expect(LogType.userTypes(for: .traditional, isOwner: true).contains(.ownerMaintenance))
        #expect(!LogType.userTypes(for: .traditional).contains(.ownerMaintenance))
    }

    // MARK: - The database

    @Test func aNewDraftGetsAnIdAndComesBack() throws {
        let database = try database()
        let saved = try database.save(draft())
        #expect(saved.id > 0)
        let all = try database.drafts()
        #expect(all.count == 1)
        #expect(all.first?.cacheCode == "GCTEST1")
        #expect(all.first?.foundNumber == 42)
        #expect(all.first?.type == .found)
        #expect(all.first?.isUploaded == false)
    }

    @Test func savingAgainChangesTheSameRow() throws {
        let database = try database()
        var saved = try database.save(draft())
        saved.text = "Anderer Text"
        let again = try database.save(saved)
        #expect(again.id == saved.id)
        #expect(try database.count() == 1)
        #expect(try database.draft(id: saved.id)?.text == "Anderer Text")
    }

    @Test func theWaitingOnesComeOldestFirst() throws {
        let database = try database()
        let now = Date()
        try database.save(draft("GC2", date: now))
        let old = try database.save(draft("GC1", date: now.addingTimeInterval(-3600)))
        try database.setUploaded(true, id: try database.save(draft("GC3", date: now)).id, reference: "GL9")
        let pending = try database.pending()
        #expect(pending.map(\.cacheCode) == ["GC1", "GC2"])
        #expect(pending.first?.id == old.id)
        #expect(try database.pendingCount() == 2)
        // the newest one is on top of the list the user sees
        #expect(try database.drafts().first?.cacheCode != "GC1")
    }

    @Test func aFindThrowsAwayTheWaitingDNFOfTheSameCache() throws {
        let database = try database()
        try database.save(draft("GCTEST1", type: .didNotFind))
        let sent = try database.save(draft("GCTEST1", type: .didNotFind, text: "schon hochgeladen"))
        try database.setUploaded(true, id: sent.id, reference: "GL1")
        try database.save(draft("GCOTHER", type: .didNotFind))
        try database.deletePending(cacheCode: "GCTEST1", types: [.didNotFind])
        let rest = try database.drafts()
        // the one already on geocaching.com stays - it is the record of what was sent
        #expect(rest.count == 2)
        #expect(rest.contains { $0.id == sent.id })
        #expect(rest.contains { $0.cacheCode == "GCOTHER" })
    }

    @Test func markingAsUploadedKeepsTheLogCode() throws {
        let database = try database()
        let saved = try database.save(draft())
        try database.setUploaded(true, id: saved.id, reference: "GL12345")
        let back = try #require(try database.draft(id: saved.id))
        #expect(back.isUploaded)
        #expect(back.logReference == "GL12345")
        #expect(back.uploadedAt != nil)
        #expect(back.logURL?.absoluteString == "https://coord.info/GL12345")
        // setting it back to waiting leaves the code, so the log can still be opened
        try database.setUploaded(false, id: saved.id)
        let waiting = try #require(try database.draft(id: saved.id))
        #expect(!waiting.isUploaded)
        #expect(waiting.logReference == "GL12345")
    }

    @Test func allOfThemAtOnce() throws {
        let database = try database()
        try database.save(draft("GC1"))
        try database.save(draft("GC2"))
        try database.setAllUploaded(true)
        #expect(try database.pendingCount() == 0)
        try database.setAllUploaded(false)
        #expect(try database.pendingCount() == 2)
        try database.deleteAll()
        #expect(try database.count() == 0)
    }

    @Test func draftsOfOneCache() throws {
        let database = try database()
        try database.save(draft("GC1"))
        try database.save(draft("GC2", type: .note))
        #expect(try database.drafts(cacheCode: "GC2").count == 1)
        #expect(try database.drafts(cacheCode: "GC2").first?.type == .note)
    }

    // MARK: - The field-note file

    @Test func oneLineLooksLikeAGarminFieldNote() {
        let date = Date(timeIntervalSince1970: 1_765_000_000)      // 2025-12-06 05:46:40 UTC
        var entry = draft(type: .found, date: date, text: "Schöner Platz")
        entry.cacheCode = "GC1ABCD"
        #expect(DraftDatabase.fieldNoteLine(entry)
                == "GC1ABCD,2025-12-06T05:46:40Z,Found it,\"Schöner Platz\"")
    }

    @Test func quotationMarksAreDoubledAsCSVWants() {
        var entry = draft(type: .note, text: "Er sagte \"hallo\"")
        entry.cacheCode = "GC1"
        #expect(DraftDatabase.fieldNoteLine(entry).hasSuffix("Write note,\"Er sagte \"\"hallo\"\"\""))
    }

    @Test func theFileStartsWithABomAndHoldsTheWaitingDrafts() throws {
        let database = try database()
        try database.save(draft("GC1", type: .found))
        let sent = try database.save(draft("GC2", type: .note))
        try database.setUploaded(true, id: sent.id, reference: "GL1")
        // a cache that is not from geocaching.com has no business in this file
        try database.save(draft("OC1234", type: .found))
        let file = URL(filePath: NSTemporaryDirectory()).appending(path: "\(UUID().uuidString).txt")
        let written = try database.writeFieldNotes(to: file)
        #expect(written == 1)
        let data = try Data(contentsOf: file)
        #expect(data.starts(with: [0xEF, 0xBB, 0xBF]))
        let text = String(decoding: data.dropFirst(3), as: UTF8.self)
        #expect(text.contains("GC1,"))
        #expect(!text.contains("GC2,"))
        #expect(!text.contains("OC1234"))
        try? FileManager.default.removeItem(at: file)
    }
}
