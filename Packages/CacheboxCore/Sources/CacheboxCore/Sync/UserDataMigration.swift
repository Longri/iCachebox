import Foundation

/// Moves what the user said out of the list databases into the one user database, once per list.
///
/// Until now a note, a find, a favourite mark, corrected coordinates and the user's own waypoints lived
/// inside the list the cache happened to be in. This carries them over and then takes the waypoints out
/// of the list, so that there is one place where they are and not one per list.
///
/// It runs again for every list that has not been through it - a list imported from an older version of
/// the app, or restored from a backup, is picked up the next time the app starts. The flag sits in the
/// list's own `info` table, not in the user database, so it travels with the file it belongs to.
public enum UserDataMigration {
    /// The flag in the list's `info` table.
    public static let flagKey = "userDataMigrated"

    public struct Result: Sendable, Equatable {
        public var lists = 0
        public var caches = 0
        public var waypoints = 0
        /// Waypoints that were already there under the same cache and code, out of another list.
        public var duplicateWaypoints = 0

        public init(lists: Int = 0, caches: Int = 0, waypoints: Int = 0, duplicateWaypoints: Int = 0) {
            self.lists = lists
            self.caches = caches
            self.waypoints = waypoints
            self.duplicateWaypoints = duplicateWaypoints
        }

        public var isEmpty: Bool { lists == 0 }
    }

    /// Carries over every list that has not been done yet.
    ///
    /// The lists are taken oldest first, so that when the same cache was changed in two of them, the
    /// newer list wins - its values are written last and carry the later stamp.
    @discardableResult
    public static func run(lists: [URL], into userData: UserDatabase) throws -> Result {
        var result = Result()
        let ordered = lists.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            return (da ?? .distantPast) < (db ?? .distantPast)
        }
        for list in ordered {
            guard let database = try? CacheDatabase(url: list), database.info(flagKey) != "1" else { continue }
            let moved = try move(from: database, into: userData)
            result.lists += 1
            result.caches += moved.caches
            result.waypoints += moved.waypoints
            result.duplicateWaypoints += moved.duplicateWaypoints
        }
        return result
    }

    /// Carries over one list and marks it as done.
    @discardableResult
    static func move(from list: CacheDatabase, into userData: UserDatabase) throws -> Result {
        var result = Result(lists: 1)

        // Only real statements travel. An empty note, "not found" and "not a favourite" are what every
        // cache looks like by default - writing those would turn the absence of a statement into one,
        // and it would beat the real statement sitting in another list.
        let caches = try list.db.prepare("""
            SELECT code, note, found, favorite, corrected_latitude, corrected_longitude FROM caches
            WHERE note <> '' OR found = 1 OR favorite = 1 OR corrected_latitude IS NOT NULL
            """).rows { r in
            (code: r.string(0), note: r.string(1), found: r.bool(2), favorite: r.bool(3),
             corrected: r.isNull(4) ? nil : Coordinate(latitude: r.double(4), longitude: r.double(5)))
        }
        for cache in caches {
            if !cache.note.isEmpty { try userData.setNote(cache.note, code: cache.code) }
            if cache.found { try userData.setFound(true, code: cache.code) }
            if cache.favorite { try userData.setFavorite(true, code: cache.code) }
            if let corrected = cache.corrected { try userData.setCorrectedCoordinate(corrected, code: cache.code) }
            result.caches += 1
        }

        let waypoints = try list.db.prepare("""
            SELECT cache_code, code, title, comment, clue, type, latitude, longitude, is_start
            FROM waypoints WHERE user_created = 1 ORDER BY cache_code, code
            """).rows { r in
            Waypoint(code: r.string(1), cacheCode: r.string(0), title: r.string(2), comment: r.string(3),
                     clue: r.string(4), type: WaypointType(rawValue: r.string(5)) ?? .other,
                     coordinate: r.isNull(6) ? nil : Coordinate(latitude: r.double(6), longitude: r.double(7)),
                     isUserCreated: true, isStart: r.bool(8))
        }
        // The same cache can sit in two lists with the same waypoint in both. They are one waypoint, not
        // two: the first list to be carried over brings it, the next one recognises it by cache and code.
        let known = Set(try userData.allWaypoints(includingDeleted: true).map { "\($0.waypoint.cacheCode)/\($0.waypoint.code)" })
        for waypoint in waypoints {
            if known.contains("\(waypoint.cacheCode)/\(waypoint.code)") {
                result.duplicateWaypoints += 1
            } else {
                try userData.saveWaypoint(waypoint)
                result.waypoints += 1
            }
        }

        // Out of the list, so that there is one truth. The listing's own waypoints stay where they are.
        try list.db.prepare("DELETE FROM waypoints WHERE user_created = 1").run()
        try list.setInfo(flagKey, "1")
        return result
    }
}
