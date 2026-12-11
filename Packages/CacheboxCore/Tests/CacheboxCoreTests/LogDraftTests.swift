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

// MARK: - The pictures of a log

@Suite struct LogDraftImageTests {
    private func database() throws -> (DraftDatabase, URL) {
        let url = URL.temporaryDirectory.appending(path: "drafts-\(UUID().uuidString).db3")
        return (try DraftDatabase(url: url), url)
    }

    private func store() -> LogImageStore {
        LogImageStore(root: URL.temporaryDirectory.appending(path: "logimages-\(UUID().uuidString)"))
    }

    @Test func picturesAreKeptByDraftAndInOrder() throws {
        let (db, url) = try database()
        defer { try? FileManager.default.removeItem(at: url) }
        let draft = try db.save(LogDraft(cacheCode: "GC1", text: "Gefunden"))
        let other = try db.save(LogDraft(cacheCode: "GC2", text: "Auch gefunden"))

        let first = try db.save(LogDraftImage(draftUUID: draft.uuid, fileName: "a.jpg", name: "Erstes"))
        let second = try db.save(LogDraftImage(draftUUID: draft.uuid, fileName: "b.jpg", name: "Zweites"))
        _ = try db.save(LogDraftImage(draftUUID: other.uuid, fileName: "c.jpg"))

        // a new picture goes behind the ones that are there
        #expect(first.sortIndex == 0)
        #expect(second.sortIndex == 1)
        #expect(try db.images(of: draft.uuid).map(\.name) == ["Erstes", "Zweites"])
        #expect(try db.images(of: other.uuid).count == 1)
        #expect(try db.imageCounts()[draft.uuid] == 2)
        // a draft with no uuid asks nothing of the database
        #expect(try db.images(of: "").isEmpty)
    }

    @Test func reorderingPutsThemInTheGivenOrder() throws {
        let (db, url) = try database()
        defer { try? FileManager.default.removeItem(at: url) }
        let draft = try db.save(LogDraft(cacheCode: "GC1", text: "x"))
        let a = try db.save(LogDraftImage(draftUUID: draft.uuid, fileName: "a.jpg", name: "A"))
        let b = try db.save(LogDraftImage(draftUUID: draft.uuid, fileName: "b.jpg", name: "B"))
        let c = try db.save(LogDraftImage(draftUUID: draft.uuid, fileName: "c.jpg", name: "C"))

        try db.reorderImages([c, a, b])
        #expect(try db.images(of: draft.uuid).map(\.name) == ["C", "A", "B"])
    }

    @Test func onlyThePicturesThatHaveNotGoneOutAreWaiting() throws {
        let (db, url) = try database()
        defer { try? FileManager.default.removeItem(at: url) }
        let draft = try db.save(LogDraft(cacheCode: "GC1", text: "x"))
        let sent = try db.save(LogDraftImage(draftUUID: draft.uuid, fileName: "a.jpg"))
        _ = try db.save(LogDraftImage(draftUUID: draft.uuid, fileName: "b.jpg"))

        try db.setUploaded(imageID: sent.id, guid: "g-1", url: "https://img.geocaching.com/g-1.jpg")
        let again = try #require(try db.images(of: draft.uuid).first { $0.id == sent.id })
        #expect(again.isUploaded)
        #expect(again.guid == "g-1")
        #expect(try db.pendingImages().map(\.fileName) == ["b.jpg"])
    }

    @Test func deletingTakesTheRowAndNothingElse() throws {
        let (db, url) = try database()
        defer { try? FileManager.default.removeItem(at: url) }
        let draft = try db.save(LogDraft(cacheCode: "GC1", text: "x"))
        let a = try db.save(LogDraftImage(draftUUID: draft.uuid, fileName: "a.jpg"))
        _ = try db.save(LogDraftImage(draftUUID: draft.uuid, fileName: "b.jpg"))

        try db.deleteImage(id: a.id)
        #expect(try db.images(of: draft.uuid).map(\.fileName) == ["b.jpg"])
        try db.deleteImages(of: draft.uuid)
        #expect(try db.images(of: draft.uuid).isEmpty)
    }

    @Test func aDatabaseOfTheOlderSchemaGetsThePictureTable() throws {
        let url = URL.temporaryDirectory.appending(path: "drafts-\(UUID().uuidString).db3")
        defer { try? FileManager.default.removeItem(at: url) }
        // the way an older install looks: drafts are there, the picture table is not
        let old = try SQLiteConnection(url: url)
        try old.execute("""
            CREATE TABLE drafts (id INTEGER PRIMARY KEY AUTOINCREMENT, cache_code TEXT NOT NULL,
                cache_name TEXT NOT NULL DEFAULT '', cache_type TEXT NOT NULL DEFAULT 'other',
                list_name TEXT NOT NULL DEFAULT '', date REAL NOT NULL, type TEXT NOT NULL,
                text TEXT NOT NULL DEFAULT '', found_number INTEGER NOT NULL DEFAULT 0,
                favorite_point INTEGER NOT NULL DEFAULT 0, uploaded INTEGER NOT NULL DEFAULT 0,
                uploaded_at REAL, log_reference TEXT NOT NULL DEFAULT '');
            INSERT INTO drafts (cache_code, date, type, text) VALUES ('GC1', 0, 'found', 'Alt');
            PRAGMA user_version = 1;
            """)

        let db = try DraftDatabase(url: url)
        let draft = try #require(try db.drafts().first)
        #expect(draft.text == "Alt")
        #expect(!draft.uuid.isEmpty)                       // schema 2 gave it an identity
        let image = try db.save(LogDraftImage(draftUUID: draft.uuid, fileName: "a.jpg"))
        #expect(image.id > 0)                              // schema 3 gave it the picture table
        #expect(try db.images(of: draft.uuid).count == 1)
    }

    // MARK: - Where the files lie

    @Test func aPictureGetsAFreshNameAndItsOwnFolder() throws {
        let store = store()
        defer { try? FileManager.default.removeItem(at: store.root) }
        let bytes = Data([0xFF, 0xD8, 0xFF, 0x01, 0x02])

        let first = try store.save(bytes, for: "draft-1")
        let second = try store.save(bytes, for: "draft-1")
        #expect(first != second)                            // same bytes, two pictures
        #expect(first.hasSuffix(".jpg"))

        let image = LogDraftImage(draftUUID: "draft-1", fileName: first)
        #expect(store.exists(image))
        #expect(try store.data(of: image) == bytes)
        #expect(store.fileURL(image).deletingLastPathComponent().lastPathComponent == "draft-1")

        store.delete(image)
        #expect(!store.exists(image))
    }

    @Test func aDraftNameCannotReachOutOfTheFolder() throws {
        let store = store()
        defer { try? FileManager.default.removeItem(at: store.root) }
        let name = try store.save(Data([1, 2, 3]), for: "../../escape")
        let image = LogDraftImage(draftUUID: "../../escape", fileName: name)
        #expect(store.fileURL(image).path.contains("escape"))
        #expect(!store.fileURL(image).path.contains(".."))
        #expect(store.exists(image))
    }

    @Test func purgingKeepsTheFoldersOfTheDraftsThatAreStillThere() throws {
        let store = store()
        defer { try? FileManager.default.removeItem(at: store.root) }
        _ = try store.save(Data([1]), for: "keep")
        let goneName = try store.save(Data([2]), for: "gone")

        store.purge(keeping: ["keep"])
        #expect(store.exists(LogDraftImage(draftUUID: "keep", fileName: "x")) == false)  // name differs
        #expect(FileManager.default.fileExists(atPath: store.folder(for: "keep").path))
        #expect(!FileManager.default.fileExists(atPath: store.folder(for: "gone").path))
        #expect(!store.exists(LogDraftImage(draftUUID: "gone", fileName: goneName)))
    }
}
