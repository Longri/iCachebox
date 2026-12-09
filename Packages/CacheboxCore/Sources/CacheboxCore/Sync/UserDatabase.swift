import Foundation

/// Everything the user said themself, in one file that does not belong to any list: notes, finds,
/// favourite marks, corrected coordinates, solutions, the waypoints they made, and the settings that
/// should be the same on every device.
///
/// Not in Cachebox, which keeps all of this inside the list database. Two reasons to pull it out, and the
/// first one holds even with a single device: the same cache in two lists has two notes there, and
/// deleting a list silently takes the user's own work with it. The second is the sync - a note has to be
/// one thing that two devices can agree on, not one thing per list per device.
///
/// What stays in the list database is everything that geocaching.com can hand out again (listing, logs,
/// attributes, images). That half is cheap to lose and is never synced.
///
/// Not thread-safe; open one instance per task, like `CacheDatabase`.
public final class UserDatabase {
    public let url: URL
    let db: SQLiteConnection
    /// Hands out the stamps for local changes and remembers the newest one it has seen.
    public let clock: SyncClock

    /// Called right after something was changed here and put on the outgoing list, so that a sync can
    /// send it without being asked. Nothing is called for changes that came in from elsewhere - those
    /// must not travel back.
    public var onLocalChange: ((SyncChange) -> Void)?

    /// Schema version in `PRAGMA user_version`. 1: first schema; 2: the system fields CloudKit hands back
    /// with every record.
    static let schemaVersion = 2

    /// Default place of the file, next to the lists folder rather than inside it: it outlives every list.
    public static func defaultURL(documents: URL) -> URL {
        documents.appending(path: "UserData.db3")
    }

    public init(url: URL, device: String = SyncDevice.id, wallClock: @escaping () -> Date = Date.init) throws {
        self.url = url
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let connection = try SQLiteConnection(url: url)
        try connection.execute("PRAGMA journal_mode = WAL;")
        db = connection
        try Self.migrate(connection)
        // The clock has to survive a restart: a device whose clock was set back would otherwise hand out
        // stamps it has used before, and the other device would ignore its changes as old news.
        let stored = (try? connection.prepare("SELECT value FROM sync_state WHERE key = 'clock'")
            .first { $0.string(0) }) ?? nil
        clock = SyncClock(device: device, last: stored.flatMap { SyncStamp(text: $0) }, wallClock: wallClock) { stamp in
            try? connection.prepare("INSERT OR REPLACE INTO sync_state (key, value) VALUES ('clock', ?)")
                .run([stamp.text])
        }
    }

    /// Static, because it runs before the clock exists - the clock needs the schema to read its last stamp.
    private static func migrate(_ db: SQLiteConnection) throws {
        guard db.userVersion < schemaVersion else { return }
        try db.transaction {
            guard db.userVersion < schemaVersion else { return }
            try db.execute(createSchema)
            try db.execute("PRAGMA user_version = \(schemaVersion);")
        }
    }

    /// The same tables the list database attaches as `userdata`, so that both agree on the shape.
    static let createSchema = """
        CREATE TABLE IF NOT EXISTS cache_user_data (
            code TEXT PRIMARY KEY,
            note TEXT, note_stamp TEXT,
            found INTEGER, found_stamp TEXT,
            favorite INTEGER, favorite_stamp TEXT,
            corrected_latitude REAL, corrected_longitude REAL, corrected_stamp TEXT,
            solution TEXT, solution_stamp TEXT
        );
        CREATE TABLE IF NOT EXISTS user_waypoints (
            uuid TEXT PRIMARY KEY,
            cache_code TEXT NOT NULL,
            code TEXT NOT NULL DEFAULT '',
            title TEXT NOT NULL DEFAULT '',
            comment TEXT NOT NULL DEFAULT '',
            clue TEXT NOT NULL DEFAULT '',
            type TEXT NOT NULL DEFAULT 'other',
            latitude REAL, longitude REAL,
            is_start INTEGER NOT NULL DEFAULT 0,
            stamp TEXT NOT NULL,
            deleted_at TEXT
        );
        CREATE INDEX IF NOT EXISTS user_waypoints_cache ON user_waypoints(cache_code, deleted_at);
        CREATE TABLE IF NOT EXISTS settings (
            key TEXT PRIMARY KEY,
            value TEXT,
            stamp TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS pending (
            entity TEXT NOT NULL,
            id TEXT NOT NULL,
            stamp TEXT NOT NULL,
            PRIMARY KEY (entity, id)
        );
        CREATE TABLE IF NOT EXISTS sync_state (key TEXT PRIMARY KEY, value TEXT);
        CREATE TABLE IF NOT EXISTS cloud_records (record_name TEXT PRIMARY KEY, system_fields BLOB NOT NULL);
        """

    // MARK: - Reading

    private static let userDataColumns = """
        code, note, note_stamp, found, found_stamp, favorite, favorite_stamp,
        corrected_latitude, corrected_longitude, corrected_stamp, solution, solution_stamp
        """

    static func userData(_ r: SQLiteConnection.Row) -> CacheUserData {
        var data = CacheUserData(code: r.string(0))
        if let stamp = r.optionalString(2).flatMap(SyncStamp.init(text:)) { data.note = Stamped(r.string(1), stamp) }
        if let stamp = r.optionalString(4).flatMap(SyncStamp.init(text:)) { data.isFound = Stamped(r.bool(3), stamp) }
        if let stamp = r.optionalString(6).flatMap(SyncStamp.init(text:)) {
            data.isFavorite = Stamped(r.bool(5), stamp)
        }
        if let stamp = r.optionalString(9).flatMap(SyncStamp.init(text:)) {
            let coordinate = r.isNull(7) ? nil : Coordinate(latitude: r.double(7), longitude: r.double(8))
            data.correctedCoordinate = Stamped(coordinate, stamp)
        }
        if let stamp = r.optionalString(11).flatMap(SyncStamp.init(text:)) {
            data.solution = Stamped(r.string(10), stamp)
        }
        return data
    }

    public func userData(code: String) throws -> CacheUserData? {
        try db.prepare("SELECT \(Self.userDataColumns) FROM cache_user_data WHERE code = ?")
            .first([code], Self.userData)
    }

    /// Every cache the user has said something about (for the first upload and for the tests).
    public func allUserData() throws -> [CacheUserData] {
        try db.prepare("SELECT \(Self.userDataColumns) FROM cache_user_data ORDER BY code")
            .rows([], Self.userData)
    }

    static func storedWaypoint(_ r: SQLiteConnection.Row) -> StoredWaypoint {
        var waypoint = Waypoint(code: r.string(2), cacheCode: r.string(1), title: r.string(3),
                                comment: r.string(4), clue: r.string(5),
                                type: WaypointType(rawValue: r.string(6)) ?? .other,
                                coordinate: r.isNull(7) ? nil : Coordinate(latitude: r.double(7),
                                                                           longitude: r.double(8)),
                                isUserCreated: true, isStart: r.bool(9))
        waypoint.uuid = r.string(0)
        return StoredWaypoint(waypoint: waypoint,
                              stamp: SyncStamp(text: r.string(10)) ?? .distantPast,
                              deletedAt: r.optionalString(11).flatMap(SyncStamp.init(text:)))
    }

    private static let waypointColumns = """
        uuid, cache_code, code, title, comment, clue, type, latitude, longitude, is_start, stamp, deleted_at
        """

    /// The user's waypoints of one cache, without the deleted ones.
    public func waypoints(cacheCode: String) throws -> [Waypoint] {
        try db.prepare("""
            SELECT \(Self.waypointColumns) FROM user_waypoints
            WHERE cache_code = ? AND deleted_at IS NULL ORDER BY code
            """).rows([cacheCode], Self.storedWaypoint).map(\.waypoint)
    }

    /// Every waypoint row including the gravestones (for the sync and the tests).
    public func allWaypoints(includingDeleted: Bool = false) throws -> [StoredWaypoint] {
        let sql = "SELECT \(Self.waypointColumns) FROM user_waypoints"
            + (includingDeleted ? "" : " WHERE deleted_at IS NULL") + " ORDER BY cache_code, code"
        return try db.prepare(sql).rows([], Self.storedWaypoint)
    }

    public func waypoint(uuid: String) throws -> StoredWaypoint? {
        try db.prepare("SELECT \(Self.waypointColumns) FROM user_waypoints WHERE uuid = ?")
            .first([uuid], Self.storedWaypoint)
    }

    /// Waypoint codes the user has used, so that a new one does not collide (`CacheDatabase.freeWaypointCode`).
    public func usedWaypointCodes() throws -> [String] {
        try db.prepare("SELECT code FROM user_waypoints").rows { $0.string(0) }
    }

    public func setting(_ key: String) throws -> String? {
        try db.prepare("SELECT value FROM settings WHERE key = ?").first([key]) { $0.optionalString(0) } ?? nil
    }

    public func allSettings() throws -> [StoredSetting] {
        try db.prepare("SELECT key, value, stamp FROM settings ORDER BY key").rows {
            StoredSetting(key: $0.string(0), value: $0.optionalString(1),
                          stamp: SyncStamp(text: $0.string(2)) ?? .distantPast)
        }
    }

    // MARK: - Writing, by the user on this device

    /// Notes that something changed here, so that the sync knows what to send even after it has written
    /// changes that came in from elsewhere (those must not be sent straight back).
    private func markPending(_ entity: SyncChange.Entity, _ id: String, _ stamp: SyncStamp) throws {
        try db.prepare("INSERT OR REPLACE INTO pending (entity, id, stamp) VALUES (?, ?, ?)")
            .run([entity.rawValue, id, stamp.text])
        onLocalChange?(SyncChange(entity: entity, id: id, stamp: stamp))
    }

    public func setNote(_ note: String, code: String) throws {
        try setCacheFields(["note"], stamp: "note_stamp", values: [note], code: code)
    }

    public func setFound(_ found: Bool, code: String) throws {
        try setCacheFields(["found"], stamp: "found_stamp", values: [found], code: code)
    }

    public func setFavorite(_ favorite: Bool, code: String) throws {
        try setCacheFields(["favorite"], stamp: "favorite_stamp", values: [favorite], code: code)
    }

    /// Sets or takes back the corrected coordinates. `nil` is stored as a value of its own: "the user
    /// removed the correction", which beats a correction that an import brings along later.
    public func setCorrectedCoordinate(_ coordinate: Coordinate?, code: String) throws {
        try setCacheFields(["corrected_latitude", "corrected_longitude"], stamp: "corrected_stamp",
                           values: [coordinate?.latitude, coordinate?.longitude], code: code)
    }

    public func setSolution(_ text: String, code: String) throws {
        try setCacheFields(["solution"], stamp: "solution_stamp", values: [text], code: code)
    }

    /// Writes some columns of a cache row and their stamp column with a fresh stamp, and remembers that
    /// the row has to go to the other devices.
    private func setCacheFields(_ columns: [String], stamp stampColumn: String, values: [Any?],
                                code: String) throws {
        try db.transaction {
            let stamp = clock.now()
            let all = columns + [stampColumn]
            let placeholders = all.map { _ in "?" }.joined(separator: ", ")
            let assignments = all.map { "\($0) = excluded.\($0)" }.joined(separator: ", ")
            try db.prepare("""
                INSERT INTO cache_user_data (code, \(all.joined(separator: ", ")))
                VALUES (?, \(placeholders))
                ON CONFLICT(code) DO UPDATE SET \(assignments)
                """).run([code] + values + [stamp.text])
            try markPending(.cache, code, stamp)
        }
    }

    /// Writes a waypoint the user made or changed and answers with it, with its uuid filled in.
    ///
    /// The uuid is the identity, not the code: `freeWaypointCode` counts up locally, so two devices both
    /// hand out "C0" for different waypoints. The code stays as the name the user sees.
    @discardableResult
    public func saveWaypoint(_ waypoint: Waypoint) throws -> Waypoint {
        var waypoint = waypoint
        waypoint.isUserCreated = true
        if waypoint.uuid == nil { waypoint.uuid = UUID().uuidString }
        guard let uuid = waypoint.uuid else { return waypoint }
        try db.transaction {
            let stamp = clock.now()
            try db.prepare("""
                INSERT INTO user_waypoints
                    (uuid, cache_code, code, title, comment, clue, type, latitude, longitude, is_start, stamp,
                     deleted_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL)
                ON CONFLICT(uuid) DO UPDATE SET
                    cache_code = excluded.cache_code, code = excluded.code, title = excluded.title,
                    comment = excluded.comment, clue = excluded.clue, type = excluded.type,
                    latitude = excluded.latitude, longitude = excluded.longitude,
                    is_start = excluded.is_start, stamp = excluded.stamp, deleted_at = NULL
                """).run([uuid, waypoint.cacheCode, waypoint.code, waypoint.title, waypoint.comment,
                          waypoint.clue, waypoint.type.rawValue, waypoint.coordinate?.latitude,
                          waypoint.coordinate?.longitude, waypoint.isStart, stamp.text])
            try markPending(.waypoint, uuid, stamp)
            // At most one start waypoint per cache (Cachebox `resetStartWaypoint`). Each of the others is
            // a change of its own, so each gets its own stamp and goes to the other devices too.
            if waypoint.isStart {
                let others = try db.prepare("""
                    SELECT uuid FROM user_waypoints
                    WHERE cache_code = ? AND uuid <> ? AND is_start = 1 AND deleted_at IS NULL
                    """).rows([waypoint.cacheCode, uuid]) { $0.string(0) }
                for other in others {
                    let stamp = clock.now()
                    try db.prepare("UPDATE user_waypoints SET is_start = 0, stamp = ? WHERE uuid = ?")
                        .run([stamp.text, other])
                    try markPending(.waypoint, other, stamp)
                }
            }
        }
        return waypoint
    }

    /// Marks a waypoint as deleted instead of removing the row (see `StoredWaypoint`).
    public func deleteWaypoint(uuid: String) throws {
        try db.transaction {
            let stamp = clock.now()
            try db.prepare("UPDATE user_waypoints SET deleted_at = ?, stamp = ? WHERE uuid = ?")
                .run([stamp.text, stamp.text, uuid])
            try markPending(.waypoint, uuid, stamp)
        }
    }

    public func setSetting(_ value: String?, key: String) throws {
        try db.transaction {
            let stamp = clock.now()
            try db.prepare("""
                INSERT INTO settings (key, value, stamp) VALUES (?, ?, ?)
                ON CONFLICT(key) DO UPDATE SET value = excluded.value, stamp = excluded.stamp
                """).run([key, value, stamp.text])
            try markPending(.setting, key, stamp)
        }
    }

    // MARK: - What the server last said about a record

    /// CloudKit's own fields of a record (its change tag above all), kept so that the next save says
    /// which version it is built on. Without them every second save of the same thing comes back as a
    /// conflict, and the round trip to resolve it is paid for nothing.
    public func systemFields(for recordName: String) throws -> Data? {
        try db.prepare("SELECT system_fields FROM cloud_records WHERE record_name = ?")
            .first([recordName]) { $0.data(0) } ?? nil
    }

    public func setSystemFields(_ data: Data, for recordName: String) throws {
        try db.prepare("INSERT OR REPLACE INTO cloud_records (record_name, system_fields) VALUES (?, ?)")
            .run([recordName, data])
    }

    public func removeSystemFields(for recordName: String) throws {
        try db.prepare("DELETE FROM cloud_records WHERE record_name = ?").run([recordName])
    }

    /// Forgets everything about the server side: after signing out of iCloud, or when the user wipes the
    /// cloud copy. The user's own data is untouched - only the memory of what was sent where.
    public func forgetCloudState() throws {
        try db.transaction {
            try db.execute("DELETE FROM cloud_records;")
            try db.prepare("DELETE FROM sync_state WHERE key <> 'clock'").run()
        }
    }

    public func transaction<T>(_ body: () throws -> T) throws -> T { try db.transaction(body) }

    public func checkpoint() throws { try db.execute("PRAGMA wal_checkpoint(TRUNCATE)") }
}
