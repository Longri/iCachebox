import Foundation
import Testing
@testable import CacheboxCore

@Suite("Sync stamps")
struct SyncStampTests {
    @Test func sortsByTimeThenCounterThenDevice() {
        let a = SyncStamp(millis: 1000, counter: 0, device: "aaa")
        #expect(a < SyncStamp(millis: 1001, counter: 0, device: "aaa"))
        #expect(a < SyncStamp(millis: 1000, counter: 1, device: "aaa"))
        #expect(a < SyncStamp(millis: 1000, counter: 0, device: "bbb"))
        #expect(SyncStamp.distantPast < a)
    }

    /// The text form is what SQLite sorts and compares, so sorting the text has to sort the stamps.
    @Test func textRoundTripSortsTheSameWay() throws {
        let stamps = [SyncStamp(millis: 9, counter: 0, device: "a1"),
                      SyncStamp(millis: 10, counter: 0, device: "a1"),
                      SyncStamp(millis: 10, counter: 2, device: "a1"),
                      SyncStamp(millis: 1_765_000_000_000, counter: 0, device: "a1")]
        #expect(stamps.map(\.text).sorted() == stamps.map(\.text))
        for stamp in stamps { #expect(SyncStamp(text: stamp.text) == stamp) }
        #expect(SyncStamp(text: "nonsense") == nil)
        #expect(SyncStamp(text: "000000000009-0000-") == nil)   // no device
    }

    @Test func clockNeverGoesBackwards() {
        var now = Date(timeIntervalSince1970: 1000)
        let clock = SyncClock(device: "dev1", wallClock: { now })
        let first = clock.now()
        let second = clock.now()
        #expect(second > first)                                  // same millisecond, counter up
        #expect(second.millis == first.millis && second.counter == first.counter + 1)

        now = Date(timeIntervalSince1970: 900)                   // the clock of the phone was set back
        let third = clock.now()
        #expect(third > second)
        #expect(third.millis == second.millis)

        now = Date(timeIntervalSince1970: 2000)
        let fourth = clock.now()
        #expect(fourth.millis == 2_000_000 && fourth.counter == 0)
    }

    /// A stamp that came in from another device pulls this clock up, so the next change here is newer.
    @Test func observingAForeignStampPullsTheClockUp() {
        let clock = SyncClock(device: "dev1", wallClock: { Date(timeIntervalSince1970: 1000) })
        let foreign = SyncStamp(millis: 5_000_000, counter: 7, device: "dev2")
        clock.observe(foreign)
        let mine = clock.now()
        #expect(mine > foreign)
        #expect(mine.device == "dev1")
    }
}

@Suite("User database")
struct UserDatabaseTests {
    static func fresh(device: String = "dev1", at time: Double = 1_765_000_000) throws -> UserDatabase {
        let folder = try Fixture.folder()
        return try UserDatabase(url: folder.appending(path: "UserData.db3"), device: device,
                                wallClock: { Date(timeIntervalSince1970: time) })
    }

    @Test func storesWhatTheUserSaidAndWhatTheyDidNot() throws {
        let user = try Self.fresh()
        #expect(try user.userData(code: "GC1") == nil)

        try user.setNote("Bank am Brunnen", code: "GC1")
        try user.setFound(true, code: "GC1")
        let data = try #require(try user.userData(code: "GC1"))
        #expect(data.note?.value == "Bank am Brunnen")
        #expect(data.isFound?.value == true)
        #expect(data.isFavorite == nil)              // never said anything about that
        #expect(data.correctedCoordinate == nil)

        // an empty note is a statement of its own ("I cleared it"), not the absence of one
        try user.setNote("", code: "GC1")
        #expect(try user.userData(code: "GC1")?.note?.value == "")
        #expect(try user.userData(code: "GC1")?.note != nil)
    }

    /// Taking a correction back has to beat a correction that comes in with a later import.
    @Test func removingACorrectionIsAStatement() throws {
        let user = try Self.fresh()
        try user.setCorrectedCoordinate(Coordinate(latitude: 53, longitude: 8), code: "GC1")
        #expect(try user.userData(code: "GC1")?.correctedCoordinate?.value?.latitude == 53)
        try user.setCorrectedCoordinate(nil, code: "GC1")
        let data = try #require(try user.userData(code: "GC1"))
        #expect(data.correctedCoordinate != nil && data.correctedCoordinate?.value == nil)
    }

    @Test func everyLocalChangeWaitsToBeSent() throws {
        let user = try Self.fresh()
        try user.setNote("x", code: "GC1")
        try user.setFound(true, code: "GC2")
        let waypoint = try user.saveWaypoint(Waypoint(code: "C0X", cacheCode: "GC1", title: "Stage"))
        try user.setSetting("53,8", key: "parking")
        let pending = try user.pendingChanges()
        #expect(pending.map(\.entity).sorted { $0.rawValue < $1.rawValue }
                .map(\.rawValue) == ["cache", "cache", "setting", "waypoint"])
        #expect(pending.contains { $0.id == waypoint.uuid })

        // sent: taken off the list - but only the version that was sent
        try user.clearPending(pending)
        #expect(try user.pendingCount() == 0)
        try user.setNote("y", code: "GC1")
        let again = try user.pendingChanges()
        #expect(again.count == 1)
        try user.clearPending([SyncChange(entity: .cache, id: "GC1", stamp: .distantPast)])
        #expect(try user.pendingCount() == 1)   // a stale stamp clears nothing
    }

    @Test func onlyOneStartWaypointPerCache() throws {
        let user = try Self.fresh()
        let first = try user.saveWaypoint(Waypoint(code: "C0X", cacheCode: "GC1", title: "A", type: .stage,
                                                   isStart: true))
        _ = try user.saveWaypoint(Waypoint(code: "C1X", cacheCode: "GC1", title: "B", type: .stage,
                                           isStart: true))
        #expect(try user.waypoints(cacheCode: "GC1").filter(\.isStart).map(\.code) == ["C1X"])
        // the one that lost its start is a change of its own and has to travel too
        #expect(try user.pendingChanges().contains { $0.id == first.uuid })
    }

    @Test func deletingLeavesAGravestoneThatCanBePurged() throws {
        let user = try Self.fresh()
        let waypoint = try user.saveWaypoint(Waypoint(code: "C0X", cacheCode: "GC1", title: "Stage"))
        let uuid = try #require(waypoint.uuid)
        try user.deleteWaypoint(uuid: uuid)
        #expect(try user.waypoints(cacheCode: "GC1").isEmpty)
        #expect(try user.allWaypoints(includingDeleted: true).count == 1)
        #expect(try user.waypoint(uuid: uuid)?.isDeleted == true)

        // not purged while it still has to be sent
        #expect(try user.purgeTombstones(olderThan: Date(timeIntervalSince1970: 1_800_000_000)) == 0)
        try user.clearPending(try user.pendingChanges())
        #expect(try user.purgeTombstones(olderThan: Date(timeIntervalSince1970: 1_700_000_000)) == 0)
        #expect(try user.purgeTombstones(olderThan: Date(timeIntervalSince1970: 1_800_000_000)) == 1)
        #expect(try user.allWaypoints(includingDeleted: true).isEmpty)
    }

    @Test func theClockSurvivesARestart() throws {
        let folder = try Fixture.folder()
        let url = folder.appending(path: "UserData.db3")
        var stamp: SyncStamp
        do {
            let user = try UserDatabase(url: url, device: "dev1",
                                        wallClock: { Date(timeIntervalSince1970: 2000) })
            try user.setNote("x", code: "GC1")
            stamp = user.clock.lastStamp
            try user.checkpoint()
        }
        // the phone's clock was set back by an hour in between
        let again = try UserDatabase(url: url, device: "dev1", wallClock: { Date(timeIntervalSince1970: 1000) })
        try again.setNote("y", code: "GC1")
        #expect(again.clock.lastStamp > stamp)
    }
}

@Suite("Merging changes of two devices")
struct SyncMergeTests {
    /// The case that decides whether field-wise merging was worth it: one device wrote the note, the
    /// other ticked the cache as found. Record-wise "last writer wins" would throw one of them away.
    @Test func twoDevicesChangeDifferentFields() throws {
        let phone = try UserDatabaseTests.fresh(device: "phone", at: 1_765_000_000)
        let pad = try UserDatabaseTests.fresh(device: "ipad", at: 1_765_000_060)

        try phone.setNote("Bank am Brunnen", code: "GC1")
        try pad.setFound(true, code: "GC1")

        let fromPad = try #require(try pad.userData(code: "GC1"))
        try phone.apply(fromPad)
        let merged = try #require(try phone.userData(code: "GC1"))
        #expect(merged.note?.value == "Bank am Brunnen")
        #expect(merged.isFound?.value == true)
        // what came in must not be sent straight back
        #expect(try phone.pendingChanges().count == 1)
    }

    @Test func theNewerChangeOfTheSameFieldWins() throws {
        let phone = try UserDatabaseTests.fresh(device: "phone", at: 1_765_000_000)
        let pad = try UserDatabaseTests.fresh(device: "ipad", at: 1_765_000_060)
        try phone.setNote("alt", code: "GC1")
        try pad.setNote("neu", code: "GC1")

        try phone.apply(try #require(try pad.userData(code: "GC1")))
        #expect(try phone.userData(code: "GC1")?.note?.value == "neu")

        // and the other way round: the older one does not win just because it arrives later
        try pad.apply(try #require(try phone.userData(code: "GC1")))
        #expect(try pad.userData(code: "GC1")?.note?.value == "neu")
    }

    /// Without the gravestone the other device would send the waypoint back and it would rise again.
    @Test func aDeletionTravels() throws {
        let phone = try UserDatabaseTests.fresh(device: "phone", at: 1_765_000_000)
        let pad = try UserDatabaseTests.fresh(device: "ipad", at: 1_765_000_060)
        let waypoint = try phone.saveWaypoint(Waypoint(code: "C0X", cacheCode: "GC1", title: "Stage 1",
                                                       coordinate: Coordinate(latitude: 53, longitude: 8)))
        let uuid = try #require(waypoint.uuid)
        try pad.apply(try #require(try phone.waypoint(uuid: uuid)))
        #expect(try pad.waypoints(cacheCode: "GC1").count == 1)

        try phone.deleteWaypoint(uuid: uuid)
        try pad.apply(try #require(try phone.waypoint(uuid: uuid)))
        #expect(try pad.waypoints(cacheCode: "GC1").isEmpty)

        // the pad sends its copy back; it is older than the deletion and does not revive it
        try phone.apply(StoredWaypoint(waypoint: waypoint, stamp: SyncStamp(millis: 1, device: "ipad")))
        #expect(try phone.waypoints(cacheCode: "GC1").isEmpty)
    }

    /// Editing a waypoint after deleting it brings it back - the change is newer than the deletion.
    @Test func aChangeNewerThanTheDeletionRevivesIt() throws {
        let phone = try UserDatabaseTests.fresh(device: "phone", at: 1_765_000_000)
        var waypoint = try phone.saveWaypoint(Waypoint(code: "C0X", cacheCode: "GC1", title: "Stage 1"))
        let uuid = try #require(waypoint.uuid)
        try phone.deleteWaypoint(uuid: uuid)
        let gravestone = try #require(try phone.waypoint(uuid: uuid))

        waypoint.title = "Stage 1 neu"
        let newer = StoredWaypoint(waypoint: waypoint, stamp: SyncStamp(millis: 1_900_000_000_000, device: "ipad"))
        #expect(gravestone.merged(with: newer).isDeleted == false)
        #expect(gravestone.merged(with: newer).waypoint.title == "Stage 1 neu")
    }

    @Test func settingsTakeTheNewerValue() throws {
        let phone = try UserDatabaseTests.fresh(device: "phone", at: 1_765_000_000)
        try phone.setSetting("53,8", key: "parking")
        try phone.apply(StoredSetting(key: "parking", value: "54,9",
                                      stamp: SyncStamp(millis: 1_900_000_000_000, device: "ipad")))
        #expect(try phone.setting("parking") == "54,9")
        try phone.apply(StoredSetting(key: "parking", value: "alt", stamp: SyncStamp(millis: 1, device: "ipad")))
        #expect(try phone.setting("parking") == "54,9")
    }
}

@Suite("User data wins over the list")
struct UserDataInListTests {
    @Test func whatTheUserSaidBeatsWhatTheImportWrote() throws {
        let (list, user) = try Fixture.databases()
        var cache = Geocache(code: "GC1", name: "Test", coordinate: Coordinate(latitude: 53, longitude: 8))
        cache.isFound = true                       // the GPX says the user found it
        try list.upsert(cache)
        #expect(try list.summaries().first?.isFound == true)
        #expect(try list.cache(code: "GC1")?.isFound == true)

        try user.setFound(false, code: "GC1")      // the user says otherwise
        #expect(try list.summaries().first?.isFound == false)
        #expect(try list.cache(code: "GC1")?.isFound == false)

        try user.setNote("meine Notiz", code: "GC1")
        #expect(try list.cache(code: "GC1")?.note == "meine Notiz")
    }

    @Test func aUserFinalMakesTheCacheSolved() throws {
        let (list, user) = try Fixture.databases()
        try list.upsert(Geocache(code: "GC1", name: "Mystery", coordinate: Coordinate(latitude: 53, longitude: 8),
                                 type: .mystery))
        #expect(try list.summaries().first?.isSolved == false)

        let final = Coordinate(latitude: 53.1, longitude: 8.1)
        let waypoint = try user.saveWaypoint(Waypoint(code: "C0X", cacheCode: "GC1", title: "Final",
                                                      type: .final, coordinate: final))
        var summary = try #require(try list.summaries().first)
        #expect(summary.isSolved && summary.finalCoordinate == final && summary.target == final)
        #expect(summary.waypointCount == 1)

        try user.deleteWaypoint(uuid: try #require(waypoint.uuid))
        summary = try #require(try list.summaries().first)
        #expect(!summary.isSolved && summary.waypointCount == 0)
    }

    /// The user's data outlives the list it was made in - that is the whole point of the split.
    @Test func deletingTheCacheKeepsWhatTheUserSaid() throws {
        let (list, user) = try Fixture.databases()
        try list.upsert(Geocache(code: "GC1", name: "Test", coordinate: Coordinate(latitude: 53, longitude: 8)))
        try user.setNote("meine Notiz", code: "GC1")
        try user.saveWaypoint(Waypoint(code: "C0X", cacheCode: "GC1", title: "Stage"))

        try list.deleteCaches(codes: ["GC1"])
        #expect(try list.count() == 0)
        #expect(try user.userData(code: "GC1")?.note?.value == "meine Notiz")

        try list.upsert(Geocache(code: "GC1", name: "Test", coordinate: Coordinate(latitude: 53, longitude: 8)))
        #expect(try list.cache(code: "GC1")?.note == "meine Notiz")
        #expect(try list.waypoints(cacheCode: "GC1").map(\.title) == ["Stage"])
    }

    /// A list opened without a user database behaves like one whose user has said nothing.
    @Test func aListWithoutUserDataStillWorks() throws {
        let list = try CacheDatabase(url: try Fixture.folder().appending(path: "solo.db3"))
        var cache = Geocache(code: "GC1", name: "Test", coordinate: Coordinate(latitude: 53, longitude: 8))
        cache.isFound = true
        try list.upsert(cache)
        #expect(try list.summaries().first?.isFound == true)
        #expect(try list.waypoints(cacheCode: "GC1").isEmpty)
        #expect(try list.freeWaypointCode(cacheCode: "GC1") == "C01")
    }
}

@Suite("Carrying the user's data out of the lists")
struct UserDataMigrationTests {
    /// Builds a list the way the app wrote them before the split: everything inside the list file.
    static func oldList(at url: URL, note: String = "", found: Bool = false, favorite: Bool = false,
                        corrected: Coordinate? = nil, userWaypoint: String? = nil) throws {
        let list = try CacheDatabase(url: url)
        try list.upsert(Geocache(code: "GC1", name: "Test", coordinate: Coordinate(latitude: 53, longitude: 8)))
        try list.upsert(Geocache(code: "GC2", name: "Zweiter", coordinate: Coordinate(latitude: 54, longitude: 9)))
        try list.db.prepare("""
            UPDATE caches SET note = ?, found = ?, favorite = ?, corrected_latitude = ?, corrected_longitude = ?
            WHERE code = 'GC1'
            """).run([note, found, favorite, corrected?.latitude, corrected?.longitude])
        // the listing's own waypoint stays in the list
        try list.db.prepare("""
            INSERT INTO waypoints (cache_code, code, title, type, latitude, longitude, user_created)
            VALUES ('GC1', 'PKGC1', 'Parken', 'parking', 53.01, 8.01, 0)
            """).run()
        if let userWaypoint {
            try list.db.prepare("""
                INSERT INTO waypoints (cache_code, code, title, comment, clue, type, latitude, longitude,
                                       user_created, is_start)
                VALUES ('GC1', ?, 'Station 1', 'am Schild', 'unten', 'stage', 53.1, 8.1, 1, 1)
                """).run([userWaypoint])
        }
        try list.checkpoint()
    }

    @Test func carriesEverythingOverOnceAndOnlyRealStatements() throws {
        let folder = try Fixture.folder()
        let listURL = folder.appending(path: "Bremen.db3")
        try Self.oldList(at: listURL, note: "Bank am Brunnen", found: true,
                         corrected: Coordinate(latitude: 53.5, longitude: 8.5), userWaypoint: "C0GC1")
        let user = try UserDatabase(url: folder.appending(path: "UserData.db3"), device: "dev1")

        let result = try UserDataMigration.run(lists: [listURL], into: user)
        #expect(result == .init(lists: 1, caches: 1, waypoints: 1, duplicateWaypoints: 0))

        let data = try #require(try user.userData(code: "GC1"))
        #expect(data.note?.value == "Bank am Brunnen")
        #expect(data.isFound?.value == true)
        #expect(data.correctedCoordinate?.value?.latitude == 53.5)
        #expect(data.isFavorite == nil)                       // never a favourite: not a statement
        #expect(try user.userData(code: "GC2") == nil)        // nothing was ever said about it

        let waypoint = try #require(try user.waypoints(cacheCode: "GC1").first)
        #expect(waypoint.title == "Station 1" && waypoint.comment == "am Schild" && waypoint.clue == "unten")
        #expect(waypoint.isStart && waypoint.isUserCreated && waypoint.uuid != nil)

        // the list keeps the listing's waypoint and is rid of the user's
        let list = try CacheDatabase(url: listURL, userDataURL: user.url)
        #expect(try list.db.prepare("SELECT COUNT(*) FROM waypoints").first { $0.int(0) } == 1)
        #expect(try list.waypoints(cacheCode: "GC1").map(\.code).sorted() == ["C0GC1", "PKGC1"])
        #expect(try list.cache(code: "GC1")?.note == "Bank am Brunnen")

        // running again does nothing
        #expect(try UserDataMigration.run(lists: [listURL], into: user) == .init())
    }

    /// The same cache in two lists: one note, not two - and the newer list wins.
    @Test func theNewerListWinsAndWaypointsAreNotDoubled() throws {
        let folder = try Fixture.folder()
        let older = folder.appending(path: "Alt.db3")
        let newer = folder.appending(path: "Neu.db3")
        try Self.oldList(at: older, note: "alte Notiz", userWaypoint: "C0GC1")
        try Self.oldList(at: newer, note: "neue Notiz", favorite: true, userWaypoint: "C0GC1")
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_000_000)],
                                              ofItemAtPath: older.path)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 2_000_000)],
                                              ofItemAtPath: newer.path)

        let user = try UserDatabase(url: folder.appending(path: "UserData.db3"), device: "dev1")
        let result = try UserDataMigration.run(lists: [newer, older], into: user)
        #expect(result == .init(lists: 2, caches: 2, waypoints: 1, duplicateWaypoints: 1))
        #expect(try user.userData(code: "GC1")?.note?.value == "neue Notiz")
        #expect(try user.userData(code: "GC1")?.isFavorite?.value == true)
        #expect(try user.waypoints(cacheCode: "GC1").count == 1)
    }
}

@Suite("Drafts across devices")
struct DraftSyncTests {
    static func fresh() throws -> DraftDatabase {
        try DraftDatabase(url: try Fixture.folder().appending(path: "Drafts.db3"))
    }

    @Test func everyDraftGetsAnIdentityOfItsOwn() throws {
        let drafts = try Self.fresh()
        let first = try drafts.save(LogDraft(cacheCode: "GC1", text: "Gefunden"))
        let second = try drafts.save(LogDraft(cacheCode: "GC2", text: "Auch"))
        #expect(!first.uuid.isEmpty && first.uuid != second.uuid)
        #expect(try drafts.draft(id: first.id)?.uuid == first.uuid)

        var edited = first
        edited.text = "Gefunden, danke!"
        let saved = try drafts.save(edited)
        #expect(saved.uuid == first.uuid)             // editing keeps the identity
        #expect(try drafts.drafts().count == 2)
    }

    @Test func deletingLeavesAGravestone() throws {
        let drafts = try Self.fresh()
        let draft = try drafts.save(LogDraft(cacheCode: "GC1", text: "Gefunden"))
        try drafts.delete(id: draft.id)
        #expect(try drafts.drafts().isEmpty)
        #expect(try drafts.count() == 0)
        #expect(try drafts.draft(id: draft.id) == nil)
        // the row is still there, so that the deletion can travel
        #expect(try drafts.db.prepare("SELECT COUNT(*) FROM drafts").first { $0.int(0) } == 1)
        #expect(try drafts.purgeDeleted(olderThan: Date(timeIntervalSince1970: 1)) == 0)
        #expect(try drafts.purgeDeleted(olderThan: Date().addingTimeInterval(60)) == 1)
    }

    @Test func migratesDraftsOfVersion1() throws {
        let url = try Fixture.folder().appending(path: "Drafts.db3")
        do {
            let db = try SQLiteConnection(url: url)
            try db.execute("""
                CREATE TABLE drafts (
                    id INTEGER PRIMARY KEY AUTOINCREMENT, cache_code TEXT NOT NULL,
                    cache_name TEXT NOT NULL DEFAULT '', cache_type TEXT NOT NULL DEFAULT 'other',
                    list_name TEXT NOT NULL DEFAULT '', date REAL NOT NULL, type TEXT NOT NULL,
                    text TEXT NOT NULL DEFAULT '', found_number INTEGER NOT NULL DEFAULT 0,
                    favorite_point INTEGER NOT NULL DEFAULT 0, uploaded INTEGER NOT NULL DEFAULT 0,
                    uploaded_at REAL, log_reference TEXT NOT NULL DEFAULT '');
                INSERT INTO drafts (cache_code, date, type, text) VALUES ('GC1', 1765000000, 'found', 'Alt');
                PRAGMA user_version = 1;
                """)
        }
        let drafts = try DraftDatabase(url: url)
        let draft = try #require(try drafts.drafts().first)
        #expect(draft.text == "Alt" && !draft.uuid.isEmpty)
        let uuid = draft.uuid
        _ = try DraftDatabase(url: url)               // opening again does not hand out a new identity
        #expect(try drafts.drafts().first?.uuid == uuid)
    }
}
