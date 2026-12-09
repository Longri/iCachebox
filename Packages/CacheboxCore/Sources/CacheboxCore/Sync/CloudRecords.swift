import CloudKit
import Foundation

/// How the user's data looks as CloudKit records, and how it reads back.
///
/// Only the shape lives here, no engine and no network: a `CKRecord` can be made and read without an
/// account, so all of this is testable, while `CKSyncEngine` (in the app) cannot be.
///
/// Every field keeps its own stamp in the record, right next to the value. That is what makes the
/// field-wise merge survive the trip: CloudKit hands out whole records, and without the stamps the
/// receiver could only ask "which record is newer" - and would throw away a note that was written on the
/// other device a minute after the find was ticked here.
public enum CloudRecord {
    /// The one zone of the private database. A zone of its own, not the default one: only a custom zone
    /// can be fetched by change token, and `CKSyncEngine` works on it.
    public static let zoneName = "UserData"

    public static let cacheType = "CacheUserData"
    public static let waypointType = "UserWaypoint"
    public static let settingType = "UserSetting"

    public static var zoneID: CKRecordZone.ID { CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName) }

    public static func recordID(_ change: SyncChange) -> CKRecord.ID {
        CKRecord.ID(recordName: change.id, zoneID: zoneID)
    }

    public static func recordType(_ entity: SyncChange.Entity) -> String {
        switch entity {
        case .cache: cacheType
        case .waypoint: waypointType
        case .setting: settingType
        }
    }

    /// Which kind of thing a record holds, or `nil` for a type this version does not know - a record
    /// written by a newer version of the app is left alone rather than guessed at.
    public static func entity(of record: CKRecord) -> SyncChange.Entity? {
        switch record.recordType {
        case cacheType: .cache
        case waypointType: .waypoint
        case settingType: .setting
        default: nil
        }
    }
}

// MARK: - Cache data

extension CacheUserData {
    /// Writes the fields into a record. A field the user never set is written as `nil`, which removes it
    /// from the record - "never said anything" has to stay distinguishable from "said something empty".
    public func apply(to record: CKRecord) {
        record["note"] = note?.value
        record["noteStamp"] = note?.stamp.text
        record["found"] = isFound.map { $0.value ? 1 : 0 } as Int?
        record["foundStamp"] = isFound?.stamp.text
        record["favorite"] = isFavorite.map { $0.value ? 1 : 0 } as Int?
        record["favoriteStamp"] = isFavorite?.stamp.text
        record["correctedLatitude"] = correctedCoordinate?.value?.latitude
        record["correctedLongitude"] = correctedCoordinate?.value?.longitude
        record["correctedStamp"] = correctedCoordinate?.stamp.text
        record["solution"] = solution?.value
        record["solutionStamp"] = solution?.stamp.text
    }

    /// Reads the fields back. `nil` if the record is not of this type.
    ///
    /// A value without its stamp is dropped: it could not be compared with anything and would win or
    /// lose at random. A stamp without a value is kept where the absence of a value means something -
    /// corrected coordinates that were taken back.
    public init?(_ record: CKRecord) {
        guard record.recordType == CloudRecord.cacheType else { return nil }
        self.init(code: record.recordID.recordName)
        if let stamp = (record["noteStamp"] as? String).flatMap(SyncStamp.init(text:)),
           let value = record["note"] as? String {
            note = Stamped(value, stamp)
        }
        if let stamp = (record["foundStamp"] as? String).flatMap(SyncStamp.init(text:)),
           let value = record["found"] as? Int {
            isFound = Stamped(value != 0, stamp)
        }
        if let stamp = (record["favoriteStamp"] as? String).flatMap(SyncStamp.init(text:)),
           let value = record["favorite"] as? Int {
            isFavorite = Stamped(value != 0, stamp)
        }
        if let stamp = (record["correctedStamp"] as? String).flatMap(SyncStamp.init(text:)) {
            let latitude = record["correctedLatitude"] as? Double
            let longitude = record["correctedLongitude"] as? Double
            if let latitude, let longitude {
                correctedCoordinate = Stamped(Coordinate(latitude: latitude, longitude: longitude), stamp)
            } else {
                correctedCoordinate = Stamped(nil, stamp)   // the user took the correction back
            }
        }
        if let stamp = (record["solutionStamp"] as? String).flatMap(SyncStamp.init(text:)),
           let value = record["solution"] as? String {
            solution = Stamped(value, stamp)
        }
    }
}

// MARK: - Waypoints

extension StoredWaypoint {
    public func apply(to record: CKRecord) {
        record["cacheCode"] = waypoint.cacheCode
        record["code"] = waypoint.code
        record["title"] = waypoint.title
        record["comment"] = waypoint.comment
        record["clue"] = waypoint.clue
        record["type"] = waypoint.type.rawValue
        record["latitude"] = waypoint.coordinate?.latitude
        record["longitude"] = waypoint.coordinate?.longitude
        record["isStart"] = waypoint.isStart ? 1 : 0
        record["stamp"] = stamp.text
        record["deletedAt"] = deletedAt?.text
    }

    /// `nil` if the record is not a waypoint or carries no stamp - without one it cannot take part in a
    /// merge, and guessing a stamp would make it beat or lose to everything.
    public init?(_ record: CKRecord) {
        guard record.recordType == CloudRecord.waypointType,
              let stamp = (record["stamp"] as? String).flatMap(SyncStamp.init(text:)),
              let cacheCode = record["cacheCode"] as? String else { return nil }
        let latitude = record["latitude"] as? Double
        let longitude = record["longitude"] as? Double
        var waypoint = Waypoint(
            code: record["code"] as? String ?? "",
            cacheCode: cacheCode,
            title: record["title"] as? String ?? "",
            comment: record["comment"] as? String ?? "",
            clue: record["clue"] as? String ?? "",
            type: WaypointType(rawValue: record["type"] as? String ?? "") ?? .other,
            coordinate: latitude.flatMap { lat in longitude.map { Coordinate(latitude: lat, longitude: $0) } },
            isUserCreated: true,
            isStart: (record["isStart"] as? Int ?? 0) != 0)
        waypoint.uuid = record.recordID.recordName
        self.init(waypoint: waypoint, stamp: stamp,
                  deletedAt: (record["deletedAt"] as? String).flatMap(SyncStamp.init(text:)))
    }
}

// MARK: - Settings

extension StoredSetting {
    public func apply(to record: CKRecord) {
        record["value"] = value
        record["stamp"] = stamp.text
    }

    public init?(_ record: CKRecord) {
        guard record.recordType == CloudRecord.settingType,
              let stamp = (record["stamp"] as? String).flatMap(SyncStamp.init(text:)) else { return nil }
        self.init(key: record.recordID.recordName, value: record["value"] as? String, stamp: stamp)
    }
}

// MARK: - Reading and writing a database through CloudKit

extension UserDatabase {
    /// Builds the record for something on the outgoing list, into `record` if CloudKit handed one back
    /// (then it carries the change tag the server needs).
    ///
    /// `nil` means the thing is gone from the database - then there is nothing to send. That is rare:
    /// rows are not deleted here, they get a gravestone.
    public func record(for change: SyncChange, into record: CKRecord? = nil) throws -> CKRecord? {
        let id = CloudRecord.recordID(change)
        let record = record ?? CKRecord(recordType: CloudRecord.recordType(change.entity), recordID: id)
        switch change.entity {
        case .cache:
            guard let data = try userData(code: change.id) else { return nil }
            data.apply(to: record)
        case .waypoint:
            guard let stored = try waypoint(uuid: change.id) else { return nil }
            stored.apply(to: record)
        case .setting:
            guard let setting = try allSettings().first(where: { $0.key == change.id }) else { return nil }
            setting.apply(to: record)
        }
        return record
    }

    /// Takes in a record that came down from CloudKit, whatever it holds. Unknown types are ignored, so
    /// that a record written by a newer version of the app is not mangled.
    @discardableResult
    public func apply(_ record: CKRecord) throws -> Bool {
        switch CloudRecord.entity(of: record) {
        case .cache:
            guard let data = CacheUserData(record) else { return false }
            try apply(data)
        case .waypoint:
            guard let stored = StoredWaypoint(record) else { return false }
            try apply(stored)
        case .setting:
            guard let setting = StoredSetting(record) else { return false }
            try apply(setting)
        case nil:
            return false
        }
        return true
    }

    /// A record CloudKit says is deleted. Deleting a cache's user data or a setting means the user wiped
    /// their cloud data somewhere, so it goes here too; a waypoint has its own gravestone and is deleted
    /// through that, so a server-side deletion of one is taken at face value.
    public func applyDeletion(of recordID: CKRecord.ID, type: String?) throws {
        switch type {
        case CloudRecord.waypointType, nil:
            try db.prepare("DELETE FROM user_waypoints WHERE uuid = ?").run([recordID.recordName])
        case CloudRecord.cacheType:
            try db.prepare("DELETE FROM cache_user_data WHERE code = ?").run([recordID.recordName])
        case CloudRecord.settingType:
            try db.prepare("DELETE FROM settings WHERE key = ?").run([recordID.recordName])
        default:
            break
        }
    }
}

// MARK: - Crossing between the sync engine and the database

public extension CKRecord {
    /// CloudKit's own fields of this record (id, zone, change tag), as bytes to keep.
    var encodedSystemFields: Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    /// An empty record carrying the system fields that were kept, ready to be filled and saved again.
    static func withSystemFields(_ data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }
}

/// Something that came down from CloudKit, already read out of its `CKRecord`.
///
/// `CKRecord` is a reference type that cannot be handed between actors, and the sync engine calls its
/// delegate off the main actor while the database lives on it. Reading the record where it arrives and
/// passing this across solves both at once - and keeps everything that touches the database testable.
public enum CloudChange: Sendable {
    case cache(CacheUserData, systemFields: Data)
    case waypoint(StoredWaypoint, systemFields: Data)
    case setting(StoredSetting, systemFields: Data)
    /// CloudKit says the record is gone. `type` is `nil` when the server did not say which kind it was.
    case deleted(recordName: String, type: String?)

    public init?(_ record: CKRecord) {
        let fields = record.encodedSystemFields
        switch CloudRecord.entity(of: record) {
        case .cache:
            guard let data = CacheUserData(record) else { return nil }
            self = .cache(data, systemFields: fields)
        case .waypoint:
            guard let stored = StoredWaypoint(record) else { return nil }
            self = .waypoint(stored, systemFields: fields)
        case .setting:
            guard let setting = StoredSetting(record) else { return nil }
            self = .setting(setting, systemFields: fields)
        case nil:
            return nil
        }
    }

    public var recordName: String {
        switch self {
        case .cache(let data, _): data.code
        case .waypoint(let stored, _): stored.waypoint.uuid ?? ""
        case .setting(let setting, _): setting.key
        case .deleted(let name, _): name
        }
    }
}

/// Something of ours that is to go up to CloudKit, read out of the database on the main actor so that
/// the record can be built where the engine wants it.
public struct CloudUpload: Sendable {
    public enum Payload: Sendable {
        case cache(CacheUserData)
        case waypoint(StoredWaypoint)
        case setting(StoredSetting)
    }

    public var recordName: String
    public var recordType: String
    /// What the server last said about this record; `nil` the first time it goes up.
    public var systemFields: Data?
    public var payload: Payload

    /// Builds the record to save. On top of the kept system fields where there are any, so that the
    /// server can see which version this was built on.
    public func makeRecord() -> CKRecord {
        let record = systemFields.flatMap(CKRecord.withSystemFields)
            ?? CKRecord(recordType: recordType,
                        recordID: CKRecord.ID(recordName: recordName, zoneID: CloudRecord.zoneID))
        switch payload {
        case .cache(let data): data.apply(to: record)
        case .waypoint(let stored): stored.apply(to: record)
        case .setting(let setting): setting.apply(to: record)
        }
        return record
    }
}

public extension UserDatabase {
    /// What to send for something on the outgoing list, or `nil` if it is not in the database any more.
    func upload(for change: SyncChange) throws -> CloudUpload? {
        let payload: CloudUpload.Payload
        switch change.entity {
        case .cache:
            guard let data = try userData(code: change.id) else { return nil }
            payload = .cache(data)
        case .waypoint:
            guard let stored = try waypoint(uuid: change.id) else { return nil }
            payload = .waypoint(stored)
        case .setting:
            guard let setting = try allSettings().first(where: { $0.key == change.id }) else { return nil }
            payload = .setting(setting)
        }
        return CloudUpload(recordName: change.id, recordType: CloudRecord.recordType(change.entity),
                           systemFields: try systemFields(for: change.id), payload: payload)
    }

    /// What to send for a record name, without being told which kind of thing it is.
    ///
    /// CloudKit hands back record names, not our entity kinds, and a record can have to go up again
    /// without standing on the outgoing list (after a conflict, say). The three tables are asked in
    /// turn; a name belongs to at most one of them - a GC code, a UUID and a settings key cannot
    /// collide.
    func upload(forRecordName name: String) throws -> CloudUpload? {
        for entity in [SyncChange.Entity.cache, .waypoint, .setting] {
            if let upload = try upload(for: SyncChange(entity: entity, id: name, stamp: .distantPast)) {
                return upload
            }
        }
        return nil
    }

    /// Takes a record off the outgoing list once the server has it, whatever kind it is - and only if
    /// it has not been written again since it went out.
    func clearPending(recordName: String, stamp: SyncStamp) throws {
        try db.prepare("DELETE FROM pending WHERE id = ? AND stamp = ?").run([recordName, stamp.text])
    }

    /// Takes in what came down and remembers what the server said about the record.
    func apply(_ change: CloudChange) throws {
        switch change {
        case .cache(let data, let fields):
            try apply(data)
            try setSystemFields(fields, for: data.code)
        case .waypoint(let stored, let fields):
            try apply(stored)
            if let uuid = stored.waypoint.uuid { try setSystemFields(fields, for: uuid) }
        case .setting(let setting, let fields):
            try apply(setting)
            try setSystemFields(fields, for: setting.key)
        case .deleted(let name, let type):
            try applyDeletion(of: CKRecord.ID(recordName: name, zoneID: CloudRecord.zoneID), type: type)
            try removeSystemFields(for: name)
        }
    }
}
