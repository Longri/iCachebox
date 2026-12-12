import Foundation

/// Where the trackables live: one SQLite file next to the cache lists and the drafts.
///
/// Not in a cache list, and not in the user database either. A trackable is neither: it is not a
/// statement of the user's (so it does not belong in `UserData.db3`, which is synced between devices
/// and holds only what the user said), and it does not belong to one list - the same travel bug turns
/// up in several, and the user's own inventory belongs to no list at all. geocaching.com hands it all
/// out again, so losing this file costs nothing but a refresh.
///
/// Cachebox keeps its trackables in the drafts database (`Trackable.writeToDatabase`). Here they get a
/// file of their own, because the drafts database is synced between devices and this is cached web data.
///
/// Not thread-safe; open one instance per task.
public final class TrackableDatabase {
    public let url: URL
    let db: SQLiteConnection

    static let schemaVersion = 1

    public init(url: URL) throws {
        self.url = url
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let connection = try SQLiteConnection(url: url)
        try connection.execute("PRAGMA journal_mode = WAL;")
        db = connection
        try migrate()
    }

    private func migrate() throws {
        guard db.userVersion < Self.schemaVersion else { return }
        try db.transaction {
            guard db.userVersion < Self.schemaVersion else { return }
            try db.execute(Self.createSchema)
            try db.execute("PRAGMA user_version = \(Self.schemaVersion);")
        }
    }

    private static let createSchema = """
        CREATE TABLE IF NOT EXISTS trackables (
            code TEXT PRIMARY KEY,
            name TEXT NOT NULL DEFAULT '',
            cache_code TEXT NOT NULL DEFAULT '',
            tracking_code TEXT NOT NULL DEFAULT '',
            in_inventory INTEGER NOT NULL DEFAULT 0,
            icon_url TEXT NOT NULL DEFAULT '',
            image_url TEXT NOT NULL DEFAULT '',
            type TEXT NOT NULL DEFAULT '',
            owner TEXT NOT NULL DEFAULT '',
            holder TEXT NOT NULL DEFAULT '',
            origin TEXT NOT NULL DEFAULT '',
            goal TEXT NOT NULL DEFAULT '',
            details TEXT NOT NULL DEFAULT '',
            released REAL,
            distance_km REAL,
            spotted_name TEXT NOT NULL DEFAULT '',
            spotted TEXT NOT NULL DEFAULT 'unknown',
            is_missing INTEGER NOT NULL DEFAULT 0,
            is_archived INTEGER NOT NULL DEFAULT 0,
            is_locked INTEGER NOT NULL DEFAULT 0,
            fetched_at REAL
        );
        CREATE INDEX IF NOT EXISTS trackables_cache ON trackables(cache_code);

        CREATE TABLE IF NOT EXISTS trackable_logs (
            id TEXT NOT NULL,
            trackable_code TEXT NOT NULL,
            type TEXT NOT NULL,
            date REAL NOT NULL,
            author TEXT NOT NULL DEFAULT '',
            text TEXT NOT NULL DEFAULT '',
            cache_code TEXT NOT NULL DEFAULT '',
            cache_name TEXT NOT NULL DEFAULT '',
            PRIMARY KEY (trackable_code, id)
        );
        """

    private static let columns = """
        code, name, cache_code, tracking_code, in_inventory, icon_url, image_url, type, owner, holder,
        origin, goal, details, released, distance_km, spotted_name, spotted, is_missing, is_archived,
        is_locked, fetched_at
        """

    private static func trackable(_ r: SQLiteConnection.Row) -> Trackable {
        Trackable(code: r.string(0), name: r.string(1), cacheCode: r.string(2), trackingCode: r.string(3),
                  isInInventory: r.bool(4), iconURL: r.string(5), imageURL: r.string(6),
                  type: r.string(7), owner: r.string(8), holder: r.string(9), origin: r.string(10),
                  goal: r.string(11), details: r.string(12), released: r.date(13),
                  distanceKilometres: r.isNull(14) ? nil : r.double(14), spottedName: r.string(15),
                  spotted: Trackable.Spotted(rawValue: r.string(16)) ?? .unknown,
                  isMissing: r.bool(17), isArchived: r.bool(18), isLocked: r.bool(19),
                  fetchedAt: r.date(20))
    }

    // MARK: - Reading

    /// The user's own inventory, by name.
    public func inventory() throws -> [Trackable] {
        try db.prepare("SELECT \(Self.columns) FROM trackables WHERE in_inventory = 1 ORDER BY name")
            .rows([], Self.trackable)
    }

    /// Everything that is known, by name - the inventory and every trackable whose page was read.
    public func all() throws -> [Trackable] {
        try db.prepare("SELECT \(Self.columns) FROM trackables ORDER BY name").rows([], Self.trackable)
    }

    public func trackable(code: String) throws -> Trackable? {
        try db.prepare("SELECT \(Self.columns) FROM trackables WHERE code = ?")
            .first([code.uppercased()], Self.trackable)
    }

    /// What lies in one cache, as far as this app has been told.
    public func trackables(cacheCode: String) throws -> [Trackable] {
        try db.prepare("SELECT \(Self.columns) FROM trackables WHERE cache_code = ? ORDER BY name")
            .rows([cacheCode], Self.trackable)
    }

    public func logs(trackableCode: String) throws -> [TrackableLog] {
        try db.prepare("""
            SELECT id, trackable_code, type, date, author, text, cache_code, cache_name
            FROM trackable_logs WHERE trackable_code = ? ORDER BY date DESC
            """).rows([trackableCode]) { r in
            TrackableLog(id: r.string(0), trackableCode: r.string(1),
                         type: TrackableLogType(rawValue: r.string(2)) ?? .note,
                         date: r.date(3) ?? Date(), author: r.string(4), text: r.string(5),
                         cacheCode: r.string(6), cacheName: r.string(7))
        }
    }

    // MARK: - Writing

    /// Writes a trackable, keeping what the newcomer does not know.
    ///
    /// The two sources know different things: the list of a cache gives code and name, the trackable's
    /// own page gives everything but the tracking number, and only the inventory carries that number.
    /// So an empty field never overwrites a filled one - otherwise reading a cache's contents would
    /// wipe the number the user typed in.
    public func upsert(_ trackable: Trackable) throws {
        try db.prepare("""
            INSERT INTO trackables (\(Self.columns))
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(code) DO UPDATE SET
                name = CASE WHEN excluded.name <> '' THEN excluded.name ELSE name END,
                cache_code = CASE WHEN excluded.cache_code <> '' THEN excluded.cache_code ELSE cache_code END,
                tracking_code = CASE WHEN excluded.tracking_code <> '' THEN excluded.tracking_code ELSE tracking_code END,
                -- only `replaceInventory` knows what the user carries; a page read says nothing
                -- about it, and taking its `false` would drop the trackable out of the inventory
                in_inventory = CASE WHEN excluded.in_inventory = 1 THEN 1 ELSE in_inventory END,
                icon_url = CASE WHEN excluded.icon_url <> '' THEN excluded.icon_url ELSE icon_url END,
                image_url = CASE WHEN excluded.image_url <> '' THEN excluded.image_url ELSE image_url END,
                type = CASE WHEN excluded.type <> '' THEN excluded.type ELSE type END,
                owner = CASE WHEN excluded.owner <> '' THEN excluded.owner ELSE owner END,
                holder = CASE WHEN excluded.holder <> '' THEN excluded.holder ELSE holder END,
                origin = CASE WHEN excluded.origin <> '' THEN excluded.origin ELSE origin END,
                goal = CASE WHEN excluded.goal <> '' THEN excluded.goal ELSE goal END,
                details = CASE WHEN excluded.details <> '' THEN excluded.details ELSE details END,
                released = COALESCE(excluded.released, released),
                distance_km = COALESCE(excluded.distance_km, distance_km),
                spotted_name = CASE WHEN excluded.spotted_name <> '' THEN excluded.spotted_name ELSE spotted_name END,
                spotted = CASE WHEN excluded.spotted <> 'unknown' THEN excluded.spotted ELSE spotted END,
                is_missing = excluded.is_missing,
                is_archived = excluded.is_archived,
                is_locked = excluded.is_locked,
                fetched_at = COALESCE(excluded.fetched_at, fetched_at)
            """).run([trackable.code.uppercased(), trackable.name, trackable.cacheCode,
                      trackable.trackingCode, trackable.isInInventory, trackable.iconURL,
                      trackable.imageURL, trackable.type, trackable.owner, trackable.holder,
                      trackable.origin, trackable.goal, trackable.details, trackable.released,
                      trackable.distanceKilometres, trackable.spottedName, trackable.spotted.rawValue,
                      trackable.isMissing, trackable.isArchived, trackable.isLocked,
                      trackable.fetchedAt])
    }

    /// Replaces the user's inventory with what geocaching.com just said.
    ///
    /// A trackable the user no longer holds loses its mark but stays in the file: its page may have been
    /// read, and the logs belong to it. The tracking number stays too - the user had the tag in hand.
    public func replaceInventory(_ trackables: [Trackable]) throws {
        try db.transaction {
            try db.prepare("UPDATE trackables SET in_inventory = 0").run()
            for trackable in trackables {
                var held = trackable
                held.isInInventory = true
                // in the inventory it lies in no cache - it is in the user's pocket
                held.cacheCode = ""
                try upsert(held)
                try db.prepare("UPDATE trackables SET cache_code = '' WHERE code = ?")
                    .run([trackable.code.uppercased()])
            }
        }
    }

    /// Replaces what is known to lie in one cache.
    public func replaceCacheInventory(_ trackables: [Trackable], cacheCode: String) throws {
        try db.transaction {
            try db.prepare("UPDATE trackables SET cache_code = '' WHERE cache_code = ?").run([cacheCode])
            for trackable in trackables {
                var inCache = trackable
                inCache.cacheCode = cacheCode
                try upsert(inCache)
            }
        }
    }

    /// Writes the logs of one trackable, replacing what was there: the page always shows the newest ones
    /// in full, so there is nothing to merge.
    public func replaceLogs(_ logs: [TrackableLog], trackableCode: String) throws {
        try db.transaction {
            try db.prepare("DELETE FROM trackable_logs WHERE trackable_code = ?").run([trackableCode])
            let insert = try db.prepare("""
                INSERT OR REPLACE INTO trackable_logs
                    (id, trackable_code, type, date, author, text, cache_code, cache_name)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """)
            for log in logs {
                try insert.run([log.id, trackableCode, log.type.rawValue, log.date, log.author,
                                log.text, log.cacheCode, log.cacheName])
            }
        }
    }

    /// Keeps the number under the tag that the user typed in.
    public func setTrackingCode(_ code: String, for trackableCode: String) throws {
        try db.prepare("UPDATE trackables SET tracking_code = ? WHERE code = ?")
            .run([code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
                  trackableCode.uppercased()])
    }

    public func delete(code: String) throws {
        try db.transaction {
            try db.prepare("DELETE FROM trackable_logs WHERE trackable_code = ?").run([code.uppercased()])
            try db.prepare("DELETE FROM trackables WHERE code = ?").run([code.uppercased()])
        }
    }
}
