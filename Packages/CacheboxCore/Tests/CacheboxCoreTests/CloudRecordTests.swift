import CloudKit
import Foundation
import Testing
@testable import CacheboxCore

/// The shape the user's data takes in CloudKit, and the way back out of it.
///
/// A `CKRecord` can be made and read without an account or a network, so everything up to the engine is
/// tested here. `CKSyncEngine` itself (in the app) cannot be: it talks to iCloud.
@Suite("CloudKit records")
struct CloudRecordTests {
    static func record(_ type: String, _ name: String = "GC1") -> CKRecord {
        CKRecord(recordType: type, recordID: CKRecord.ID(recordName: name, zoneID: CloudRecord.zoneID))
    }

    static func stamp(_ millis: Int64, _ device: String = "dev1") -> SyncStamp {
        SyncStamp(millis: millis, counter: 0, device: device)
    }

    @Test func cacheDataSurvivesTheRoundTrip() throws {
        var data = CacheUserData(code: "GC1")
        data.note = Stamped("Dose hinter der Bank", Self.stamp(100))
        data.isFound = Stamped(true, Self.stamp(200))
        data.isFavorite = Stamped(true, Self.stamp(300))
        data.correctedCoordinate = Stamped(Coordinate(latitude: 51.5, longitude: 11.25), Self.stamp(400))
        data.solution = Stamped("A = 7", Self.stamp(500))

        let record = Self.record(CloudRecord.cacheType)
        data.apply(to: record)
        let back = try #require(CacheUserData(record))
        #expect(back == data)
    }

    /// A field the user never touched must come back as "never touched", not as an empty value - the
    /// difference decides who wins when two devices meet.
    @Test func fieldsNeverSetStayUnset() throws {
        var data = CacheUserData(code: "GC1")
        data.isFound = Stamped(true, Self.stamp(100))

        let record = Self.record(CloudRecord.cacheType)
        data.apply(to: record)
        let back = try #require(CacheUserData(record))
        #expect(back.isFound?.value == true)
        #expect(back.note == nil)
        #expect(back.isFavorite == nil)
        #expect(back.correctedCoordinate == nil)
        #expect(back.solution == nil)
    }

    /// Taking a correction back is a statement of its own: a stamp with no coordinate. If that were
    /// read as "nothing said", the old correction on the other device would stand for ever.
    @Test func takingACorrectionBackTravels() throws {
        var data = CacheUserData(code: "GC1")
        data.correctedCoordinate = Stamped(nil, Self.stamp(400))

        let record = Self.record(CloudRecord.cacheType)
        data.apply(to: record)
        let back = try #require(CacheUserData(record))
        #expect(back.correctedCoordinate?.stamp == Self.stamp(400))
        #expect(back.correctedCoordinate?.value == nil)
    }

    /// A value whose stamp got lost cannot take part in a merge - it would win or lose at random.
    @Test func aValueWithoutItsStampIsDropped() throws {
        let record = Self.record(CloudRecord.cacheType)
        record["note"] = "ohne Stempel"
        record["found"] = 1
        record["foundStamp"] = Self.stamp(200).text
        let back = try #require(CacheUserData(record))
        #expect(back.note == nil)
        #expect(back.isFound?.value == true)
    }

    @Test func waypointSurvivesTheRoundTripWithItsGravestone() throws {
        var waypoint = Waypoint(code: "C01", cacheCode: "GC1", title: "Station 1",
                                comment: "Am Geländer", clue: "Zahl ablesen", type: .stage,
                                coordinate: Coordinate(latitude: 51.74, longitude: 11.02),
                                isUserCreated: true, isStart: true)
        waypoint.uuid = "A1B2C3"
        let stored = StoredWaypoint(waypoint: waypoint, stamp: Self.stamp(100), deletedAt: Self.stamp(300))

        let record = Self.record(CloudRecord.waypointType, "A1B2C3")
        stored.apply(to: record)
        let back = try #require(StoredWaypoint(record))
        #expect(back == stored)
        #expect(back.waypoint.uuid == "A1B2C3")
        #expect(back.isDeleted)
    }

    @Test func aWaypointWithoutAStampIsNotRead() {
        let record = Self.record(CloudRecord.waypointType, "A1B2C3")
        record["cacheCode"] = "GC1"
        #expect(StoredWaypoint(record) == nil)
    }

    @Test func settingSurvivesTheRoundTrip() throws {
        let setting = StoredSetting(key: "map.scale", value: "150", stamp: Self.stamp(100))
        let record = Self.record(CloudRecord.settingType, "map.scale")
        setting.apply(to: record)
        #expect(StoredSetting(record) == setting)
    }

    /// A record type this version does not know is left alone rather than guessed at - a newer version
    /// of the app may write things this one has never heard of.
    @Test func unknownRecordTypesAreIgnored() {
        let record = Self.record("SomethingNewer")
        #expect(CloudRecord.entity(of: record) == nil)
        #expect(CloudChange(record) == nil)
        #expect(CacheUserData(record) == nil)
        #expect(StoredWaypoint(record) == nil)
        #expect(StoredSetting(record) == nil)
    }

    /// The system fields are what tells the server which version the next save was built on. Without
    /// them every second save of the same record comes back as a conflict.
    @Test func systemFieldsCarryTheRecordIdentity() throws {
        let record = Self.record(CloudRecord.cacheType, "GC99")
        let restored = try #require(CKRecord.withSystemFields(record.encodedSystemFields))
        #expect(restored.recordID == record.recordID)
        #expect(restored.recordType == CloudRecord.cacheType)
    }

    @Test func anUploadIsBuiltOnTheKeptSystemFields() throws {
        let record = Self.record(CloudRecord.cacheType, "GC1")
        var data = CacheUserData(code: "GC1")
        data.note = Stamped("Notiz", Self.stamp(100))
        let upload = CloudUpload(recordName: "GC1", recordType: CloudRecord.cacheType,
                                 systemFields: record.encodedSystemFields, payload: .cache(data))
        let built = upload.makeRecord()
        #expect(built.recordID == record.recordID)
        #expect(built["note"] as? String == "Notiz")
    }
}

@Suite("Database through CloudKit")
struct CloudDatabaseTests {
    static func fresh(device: String = "dev1", at time: Double = 1_765_000_000) throws -> UserDatabase {
        let folder = try Fixture.folder()
        return try UserDatabase(url: folder.appending(path: "UserData.db3"), device: device,
                                wallClock: { Date(timeIntervalSince1970: time) })
    }

    /// Which kind of thing a record name stands for is not written in the name, so all three tables are
    /// asked. This is the path a retry after a conflict takes, where the outgoing list cannot help.
    @Test func anUploadIsFoundByItsRecordNameAlone() throws {
        let user = try Self.fresh()
        try user.setNote("Notiz", code: "GC1")
        let waypoint = try user.saveWaypoint(Waypoint(code: "C01", cacheCode: "GC1", title: "Station 1",
                                                      type: .stage, isUserCreated: true))
        try user.setSetting("150", key: "map.scale")

        let cache = try #require(try user.upload(forRecordName: "GC1"))
        #expect(cache.recordType == CloudRecord.cacheType)
        let uuid = try #require(waypoint.uuid)
        let point = try #require(try user.upload(forRecordName: uuid))
        #expect(point.recordType == CloudRecord.waypointType)
        let setting = try #require(try user.upload(forRecordName: "map.scale"))
        #expect(setting.recordType == CloudRecord.settingType)
        #expect(try user.upload(forRecordName: "nichts davon") == nil)
    }

    /// The whole point, through the shape the data really travels in: the phone writes the note, the
    /// pad ticks the find, and after the records have crossed both devices hold both.
    @Test func twoDevicesMeetThroughRecords() throws {
        let phone = try Self.fresh(device: "phone1")
        let pad = try Self.fresh(device: "pad001", at: 1_765_000_100)
        try phone.setNote("Dose hinter der Bank", code: "GC1")
        try pad.setFound(true, code: "GC1")

        let fromPhone = try #require(try phone.upload(forRecordName: "GC1")).makeRecord()
        let fromPad = try #require(try pad.upload(forRecordName: "GC1")).makeRecord()
        let phoneChange = try #require(CloudChange(fromPhone))
        let padChange = try #require(CloudChange(fromPad))
        try pad.apply(phoneChange)
        try phone.apply(padChange)

        for (name, device) in [("Telefon", phone), ("Tablet", pad)] {
            let data = try #require(try device.userData(code: "GC1"), "\(name) hat keine Daten")
            #expect(data.note?.value == "Dose hinter der Bank", "\(name): Notiz fehlt")
            #expect(data.isFound?.value == true, "\(name): Fund fehlt")
        }
    }

    /// What the phone ran into on the first real download: a batch arrives, the caller puts one
    /// transaction around the lot so a failure in the middle leaves nothing half-written - and every
    /// apply brings its own. SQLite has no nested transactions, so the second BEGIN threw "cannot
    /// start a transaction within a transaction" and the whole batch was dropped, with the engine's
    /// change token moved on regardless: those records would never have come again.
    @Test func aWholeBatchIsWrittenInsideOneTransaction() throws {
        let phone = try Self.fresh(device: "phone1")
        try phone.setNote("Dose hinter der Bank", code: "GC1")
        try phone.setFound(true, code: "GC2")
        try phone.setFavorite(true, code: "GC3")
        let records = try ["GC1", "GC2", "GC3"].map {
            try #require(try phone.upload(forRecordName: $0)).makeRecord()
        }
        let changes = try records.map { try #require(CloudChange($0)) }

        let fresh = try Self.fresh(device: "pad001", at: 1_765_000_100)
        try fresh.transaction {
            for change in changes { try fresh.apply(change) }
        }

        #expect(try fresh.userData(code: "GC1")?.note?.value == "Dose hinter der Bank")
        #expect(try fresh.userData(code: "GC2")?.isFound?.value == true)
        #expect(try fresh.userData(code: "GC3")?.isFavorite?.value == true)
    }

    /// A failure inside the batch must take only its own part back, not the records written before it.
    @Test func anInnerFailureLeavesTheRestOfTheBatchStanding() throws {
        let db = try Self.fresh()
        try db.transaction {
            try db.setNote("bleibt", code: "GC1")
            try? db.transaction {
                try db.setNote("geht weg", code: "GC2")
                throw SQLiteError(code: 1, message: "absichtlich")
            }
        }
        #expect(try db.userData(code: "GC1")?.note?.value == "bleibt")
        #expect(try db.userData(code: "GC2")?.note == nil)
    }

    /// What came in from elsewhere must not be sent straight back, and the system fields the server
    /// gave us have to be kept for the next save.
    @Test func whatCameInIsNotSentBackButItsFieldsAreKept() throws {
        let other = try Self.fresh(device: "other1")
        try other.setNote("von drüben", code: "GC1")
        let record = try #require(try other.upload(forRecordName: "GC1")).makeRecord()

        let mine = try Self.fresh(device: "mine01")
        let change = try #require(CloudChange(record))
        try mine.apply(change)
        #expect(try mine.userData(code: "GC1")?.note?.value == "von drüben")
        #expect(try mine.pendingCount() == 0)
        #expect(try mine.systemFields(for: "GC1") != nil)
    }

    /// A deletion that comes down from the server takes the row and what we knew about it with it.
    @Test func aDeletionFromTheServerIsTakenIn() throws {
        let user = try Self.fresh()
        let waypoint = try user.saveWaypoint(Waypoint(code: "C01", cacheCode: "GC1", title: "Station 1",
                                                      type: .stage, isUserCreated: true))
        let uuid = try #require(waypoint.uuid)
        try user.setSystemFields(Data([1, 2, 3]), for: uuid)

        try user.apply(.deleted(recordName: uuid, type: CloudRecord.waypointType))
        #expect(try user.waypoint(uuid: uuid) == nil)
        #expect(try user.systemFields(for: uuid) == nil)
    }

    /// Taking something off the outgoing list by record name, the way the engine reports it back - and
    /// only if nothing was written in the meantime.
    @Test func theOutgoingListIsClearedByRecordName() throws {
        let user = try Self.fresh()
        try user.setNote("erste", code: "GC1")
        let sent = try #require(try user.pendingChanges().first)

        try user.setNote("zweite", code: "GC1")          // written again while the upload was running
        try user.clearPending(recordName: "GC1", stamp: sent.stamp)
        #expect(try user.pendingCount() == 1, "die neuere Änderung muss stehen bleiben")

        let now = try #require(try user.pendingChanges().first)
        try user.clearPending(recordName: "GC1", stamp: now.stamp)
        #expect(try user.pendingCount() == 0)
    }

    /// Signing out of iCloud, or a wiped cloud copy: everything about the server goes, the user's own
    /// data stays, and the clock keeps running so later stamps still sort after the earlier ones.
    @Test func forgettingTheCloudKeepsTheDataAndTheClock() throws {
        let user = try Self.fresh()
        try user.setNote("Notiz", code: "GC1")
        try user.setSystemFields(Data([1, 2, 3]), for: "GC1")
        try user.setSyncState("etwas", key: "cloudState")
        let before = user.clock.now()

        try user.forgetCloudState()
        #expect(try user.userData(code: "GC1")?.note?.value == "Notiz")
        #expect(try user.systemFields(for: "GC1") == nil)
        #expect(try user.syncState("cloudState") == nil)
        #expect(user.clock.now() > before)
    }
}
