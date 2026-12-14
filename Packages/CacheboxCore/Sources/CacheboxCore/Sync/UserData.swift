import Foundation

/// A value the user set, together with the stamp that says when (`SyncStamp`).
///
/// Every field the user can change carries one of these. When the same field was changed on two devices,
/// the one with the later stamp wins - field by field, not record by record: one device may have written
/// the note while the other ticked the cache as found, and both changes have to survive that.
public struct Stamped<Value: Hashable & Sendable>: Hashable, Sendable {
    public var value: Value
    public var stamp: SyncStamp

    public init(_ value: Value, _ stamp: SyncStamp) {
        self.value = value
        self.stamp = stamp
    }

    /// The later of two values; `nil` counts as "never set" and loses against anything.
    public static func newer(_ a: Self?, _ b: Self?) -> Self? {
        guard let a else { return b }
        guard let b else { return a }
        return b.stamp > a.stamp ? b : a
    }
}

extension Stamped: Codable where Value: Codable {}

/// What the user themself says about one cache, whatever list the cache happens to lie in.
///
/// This is the half of a cache that cannot be fetched again: the note, whether it was found, the
/// favourite mark, corrected coordinates, the solution of a mystery. The other half - name, listing,
/// logs, attributes - comes from geocaching.com and is thrown away and refetched without loss, so it
/// stays in the list database and is never synced.
///
/// Cachebox keeps both halves in the list database together. That works as long as there is one device
/// and one list: the same cache in two lists already has two notes there, and over two devices the
/// question "which note is the real one" has no answer at all. Hence this table, outside the lists.
///
/// A field that is `nil` was never set by the user - then whatever the import wrote into the list
/// counts. A field that is set wins over the list, including an empty note or coordinates taken back
/// (`correctedCoordinate` with a `nil` value is exactly that: "the user removed the correction", which
/// is not the same as "the user never corrected anything").
public struct CacheUserData: Hashable, Sendable, Identifiable {
    public var code: String
    public var id: String { code }
    public var note: Stamped<String>?
    public var isFound: Stamped<Bool>?
    public var isFavorite: Stamped<Bool>?
    public var correctedCoordinate: Stamped<Coordinate?>?
    /// The user's working notes on a mystery: the lines of the solver (`Solver`, shown by `Solver2View`), one per
    /// line of text. Kept here and not in the list, because it is the user's own work and travels with them.
    public var solution: Stamped<String>?

    public init(code: String) { self.code = code }

    public var isEmpty: Bool {
        note == nil && isFound == nil && isFavorite == nil && correctedCoordinate == nil && solution == nil
    }

    /// The newest of each field out of both sides. Neither side has to be newer as a whole.
    public func merged(with other: CacheUserData) -> CacheUserData {
        var result = self
        result.note = .newer(note, other.note)
        result.isFound = .newer(isFound, other.isFound)
        result.isFavorite = .newer(isFavorite, other.isFavorite)
        result.correctedCoordinate = .newer(correctedCoordinate, other.correctedCoordinate)
        result.solution = .newer(solution, other.solution)
        return result
    }

    /// The newest stamp of all fields, for "has this changed since …".
    public var stamp: SyncStamp? {
        [note?.stamp, isFound?.stamp, isFavorite?.stamp, correctedCoordinate?.stamp, solution?.stamp]
            .compactMap { $0 }.max()
    }
}

/// A waypoint the user made, as it is stored and synced: the waypoint, when it was last changed, and -
/// once it is deleted - when that happened.
///
/// A deleted waypoint leaves this gravestone behind instead of disappearing. Without it the other device
/// would send the waypoint back at the next sync and it would rise again; "I deleted this" is a fact
/// that has to travel, like any other. The rows are thrown away for good much later (`purgeTombstones`),
/// once every device has had more than enough time to hear about it.
public struct StoredWaypoint: Hashable, Sendable, Identifiable {
    public var waypoint: Waypoint
    public var stamp: SyncStamp
    public var deletedAt: SyncStamp?

    public var id: String { waypoint.uuid ?? waypoint.id }
    public var isDeleted: Bool { deletedAt != nil }

    public init(waypoint: Waypoint, stamp: SyncStamp, deletedAt: SyncStamp? = nil) {
        self.waypoint = waypoint
        self.stamp = stamp
        self.deletedAt = deletedAt
    }

    /// The newer of two versions of the same waypoint. A waypoint is edited as a whole, so this is
    /// decided per record, not per field - except that a deletion, once it happened, is only undone by a
    /// change that is newer than the deletion itself.
    public func merged(with other: StoredWaypoint) -> StoredWaypoint {
        var result = stamp >= other.stamp ? self : other
        result.deletedAt = [deletedAt, other.deletedAt].compactMap { $0 }.max()
        if let deleted = result.deletedAt, result.stamp > deleted { result.deletedAt = nil }
        return result
    }
}

/// A setting that is the same on all of the user's devices (the parking place, the feature level).
public struct StoredSetting: Hashable, Sendable {
    public var key: String
    /// `nil` means the setting was removed.
    public var value: String?
    public var stamp: SyncStamp

    public init(key: String, value: String?, stamp: SyncStamp) {
        self.key = key
        self.value = value
        self.stamp = stamp
    }
}

/// One thing that changed here and has not gone to the other devices yet.
public struct SyncChange: Hashable, Sendable {
    public enum Entity: String, Sendable, CaseIterable { case cache, waypoint, setting }
    public var entity: Entity
    /// GC code, waypoint uuid or setting key.
    public var id: String
    public var stamp: SyncStamp

    public init(entity: Entity, id: String, stamp: SyncStamp) {
        self.entity = entity
        self.id = id
        self.stamp = stamp
    }
}
