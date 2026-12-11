import Foundation

/// One cache list: an SQLite file with caches, waypoints, logs and trackables (Cachebox: one database per list).
///
/// Not thread-safe; open one instance per task (SQLite in WAL mode allows readers next to an importing writer).
public final class CacheDatabase {
    public let url: URL
    let db: SQLiteConnection

    /// Schema version stored in `PRAGMA user_version`.
    /// 1: first schema; 2: waypoints got `clue` and `is_start` (waypoint editor); 3 was a dead end (GCVote,
    /// removed again - those lists carry three unused columns); 4: log images and spoiler images.
    static let schemaVersion = 4

    /// Opens a list. `userDataURL` is the file with everything the user said themself (`UserDatabase`);
    /// it is attached as `userdata`, so that one query can read a cache together with the user's note,
    /// find, favourite mark, corrected coordinates and own waypoints.
    ///
    /// Without it an empty in-memory database of the same shape is attached instead. The queries then
    /// read nothing from it and stay exactly as they are - that is cheaper than keeping two versions of
    /// every statement, and it means a list opened on its own (a test, an import into a fresh file)
    /// behaves like one whose user has said nothing yet.
    public init(url: URL, userDataURL: URL? = nil) throws {
        self.url = url
        db = try SQLiteConnection(url: url)
        try db.execute("PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON;")
        try migrate()
        try attachUserData(userDataURL)
    }

    private func attachUserData(_ userDataURL: URL?) throws {
        try db.prepare("ATTACH DATABASE ? AS userdata").run([userDataURL?.path ?? ":memory:"])
        // The in-memory stand-in needs the tables; a real file has them already (`IF NOT EXISTS`).
        if userDataURL == nil {
            try db.execute(UserDatabase.createSchema.replacingOccurrences(of: "TABLE IF NOT EXISTS ",
                                                                          with: "TABLE IF NOT EXISTS userdata.")
                .replacingOccurrences(of: "INDEX IF NOT EXISTS ", with: "INDEX IF NOT EXISTS userdata."))
        }
    }

    /// Brings a list of any older version up to date. Everything in here may run again on a list that is
    /// already up to date: missing tables are created, missing columns added. A list that went through the
    /// GCVote dead end (version 3) keeps its three unused columns.
    private func migrate() throws {
        guard db.userVersion < Self.schemaVersion else { return }
        try db.transaction {
            // read again under the write lock: another connection may have migrated meanwhile
            guard db.userVersion < Self.schemaVersion else { return }
            try db.execute(Self.createSchema)
            try addColumn("clue", to: "waypoints", as: "TEXT NOT NULL DEFAULT ''")
            try addColumn("is_start", to: "waypoints", as: "INTEGER NOT NULL DEFAULT 0")
            try addColumn("find_count", to: "logs", as: "INTEGER")
            try addColumn("favorite_point", to: "logs", as: "INTEGER NOT NULL DEFAULT 0")
            try db.execute("PRAGMA user_version = \(Self.schemaVersion);")
        }
    }

    /// Adds a column unless the table already has it.
    private func addColumn(_ name: String, to table: String, as definition: String) throws {
        let columns = try db.prepare("PRAGMA table_info(\(table))").rows { $0.string(1) }
        guard !columns.isEmpty, !columns.contains(name) else { return }
        try db.execute("ALTER TABLE \(table) ADD COLUMN \(name) \(definition);")
    }

    private static let createSchema = """
        CREATE TABLE IF NOT EXISTS caches (
            code TEXT PRIMARY KEY,
            source_id INTEGER,
            name TEXT NOT NULL,
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            corrected_latitude REAL,
            corrected_longitude REAL,
            type TEXT NOT NULL,
            container TEXT NOT NULL,
            difficulty REAL NOT NULL,
            terrain REAL NOT NULL,
            owner TEXT NOT NULL DEFAULT '',
            placed_by TEXT NOT NULL DEFAULT '',
            hidden REAL,
            available INTEGER NOT NULL DEFAULT 1,
            archived INTEGER NOT NULL DEFAULT 0,
            found INTEGER NOT NULL DEFAULT 0,
            country TEXT NOT NULL DEFAULT '',
            state TEXT NOT NULL DEFAULT '',
            url TEXT NOT NULL DEFAULT '',
            short_description TEXT NOT NULL DEFAULT '',
            short_html INTEGER NOT NULL DEFAULT 0,
            long_description TEXT NOT NULL DEFAULT '',
            long_html INTEGER NOT NULL DEFAULT 0,
            hint TEXT NOT NULL DEFAULT '',
            favorite_points INTEGER,
            attributes TEXT NOT NULL DEFAULT '[]',
            note TEXT NOT NULL DEFAULT '',
            favorite INTEGER NOT NULL DEFAULT 0,
            gpx_file TEXT NOT NULL DEFAULT '',
            updated REAL
        );
        CREATE TABLE IF NOT EXISTS waypoints (
            cache_code TEXT NOT NULL REFERENCES caches(code) ON DELETE CASCADE,
            code TEXT NOT NULL,
            title TEXT NOT NULL DEFAULT '',
            comment TEXT NOT NULL DEFAULT '',
            type TEXT NOT NULL,
            latitude REAL,
            longitude REAL,
            user_created INTEGER NOT NULL DEFAULT 0,
            clue TEXT NOT NULL DEFAULT '',
            is_start INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (cache_code, code)
        );
        CREATE TABLE IF NOT EXISTS logs (
            id TEXT PRIMARY KEY,
            cache_code TEXT NOT NULL REFERENCES caches(code) ON DELETE CASCADE,
            date REAL,
            type TEXT NOT NULL,
            finder TEXT NOT NULL DEFAULT '',
            text TEXT NOT NULL DEFAULT '',
            find_count INTEGER,
            favorite_point INTEGER NOT NULL DEFAULT 0
        );
        CREATE INDEX IF NOT EXISTS logs_cache ON logs(cache_code, date);
        CREATE TABLE IF NOT EXISTS trackables (
            code TEXT NOT NULL,
            cache_code TEXT NOT NULL REFERENCES caches(code) ON DELETE CASCADE,
            name TEXT NOT NULL DEFAULT '',
            PRIMARY KEY (cache_code, code)
        );
        CREATE TABLE IF NOT EXISTS images (
            id TEXT NOT NULL,
            cache_code TEXT NOT NULL REFERENCES caches(code) ON DELETE CASCADE,
            log_id TEXT,
            kind TEXT NOT NULL,
            url TEXT NOT NULL,
            title TEXT NOT NULL DEFAULT '',
            detail TEXT NOT NULL DEFAULT '',
            file_name TEXT,
            sort_index INTEGER NOT NULL DEFAULT 0,
            PRIMARY KEY (cache_code, id)
        );
        CREATE INDEX IF NOT EXISTS images_cache ON images(cache_code, kind, sort_index);
        CREATE INDEX IF NOT EXISTS images_log ON images(cache_code, log_id);
        CREATE TABLE IF NOT EXISTS info (key TEXT PRIMARY KEY, value TEXT);
        """

    // MARK: - Reading

    public func count() throws -> Int {
        try db.prepare("SELECT COUNT(*) FROM caches").first { $0.int(0) } ?? 0
    }

    /// The fields for the cache list, for all caches of the list.
    /// The fields for the cache list, for all caches of the list.
    ///
    /// What the user said wins over what the import wrote: their find, favourite mark and corrected
    /// coordinates come out of `userdata`, the rest out of the list. A user value that was never set is
    /// NULL there, and then the list's own column counts.
    public func summaries() throws -> [CacheSummary] {
        try db.prepare("""
            SELECT c.code, c.name, c.latitude, c.longitude,
                   CASE WHEN u.corrected_stamp IS NOT NULL THEN u.corrected_latitude
                        ELSE c.corrected_latitude END,
                   CASE WHEN u.corrected_stamp IS NOT NULL THEN u.corrected_longitude
                        ELSE c.corrected_longitude END,
                   c.type, c.container, c.difficulty, c.terrain, c.owner, c.hidden, c.available, c.archived,
                   COALESCE(u.found, c.found), COALESCE(u.favorite, c.favorite), c.favorite_points,
                   (SELECT COUNT(*) FROM waypoints w WHERE w.cache_code = c.code AND w.user_created = 0
                      AND NOT EXISTS (SELECT 1 FROM userdata.user_waypoints uw
                                      WHERE uw.cache_code = w.cache_code AND uw.code = w.code
                                        AND uw.deleted_at IS NULL))
                   + (SELECT COUNT(*) FROM userdata.user_waypoints uw
                      WHERE uw.cache_code = c.code AND uw.deleted_at IS NULL),
                   (SELECT COUNT(*) FROM trackables t WHERE t.cache_code = c.code),
                   f.latitude, f.longitude
            FROM caches c
            LEFT JOIN userdata.cache_user_data u ON u.code = c.code
            LEFT JOIN (
                -- first final with coordinates per cache, out of both the list's and the user's waypoints;
                -- SQLite takes the bare columns from the MIN(code) row
                SELECT cache_code, latitude, longitude, MIN(code) FROM (
                    SELECT w.cache_code, w.code, w.latitude, w.longitude FROM waypoints w
                    WHERE w.user_created = 0 AND w.type = 'final'
                      AND NOT EXISTS (SELECT 1 FROM userdata.user_waypoints uw
                                      WHERE uw.cache_code = w.cache_code AND uw.code = w.code
                                        AND uw.deleted_at IS NULL)
                    UNION ALL
                    SELECT cache_code, code, latitude, longitude FROM userdata.user_waypoints
                    WHERE deleted_at IS NULL AND type = 'final'
                )
                WHERE latitude IS NOT NULL AND longitude IS NOT NULL AND NOT (latitude = 0 AND longitude = 0)
                GROUP BY cache_code
            ) f ON f.cache_code = c.code
            """).rows { r in
            let corrected = r.isNull(4) ? nil : Coordinate(latitude: r.double(4), longitude: r.double(5))
            return CacheSummary(
                code: r.string(0), name: r.string(1),
                coordinate: corrected ?? Coordinate(latitude: r.double(2), longitude: r.double(3)),
                hasCorrectedCoordinate: corrected != nil,
                finalCoordinate: r.isNull(19) ? nil : Coordinate(latitude: r.double(19), longitude: r.double(20)),
                type: CacheType(rawValue: r.string(6)) ?? .other,
                container: ContainerSize(rawValue: r.string(7)) ?? .notChosen,
                difficulty: r.double(8), terrain: r.double(9), owner: r.string(10), hidden: r.date(11),
                isAvailable: r.bool(12), isArchived: r.bool(13), isFound: r.bool(14), isFavorite: r.bool(15),
                favoritePoints: r.isNull(16) ? nil : r.int(16), waypointCount: r.int(17), trackableCount: r.int(18))
        }
    }

    public func cache(code: String) throws -> Geocache? {
        try db.prepare("""
            SELECT c.code, c.source_id, c.name, c.latitude, c.longitude,
                   CASE WHEN u.corrected_stamp IS NOT NULL THEN u.corrected_latitude
                        ELSE c.corrected_latitude END,
                   CASE WHEN u.corrected_stamp IS NOT NULL THEN u.corrected_longitude
                        ELSE c.corrected_longitude END,
                   c.type, c.container,
                   c.difficulty, c.terrain, c.owner, c.placed_by, c.hidden, c.available, c.archived,
                   COALESCE(u.found, c.found), c.country, c.state, c.url,
                   c.short_description, c.short_html, c.long_description, c.long_html, c.hint,
                   c.favorite_points, c.attributes,
                   COALESCE(u.note, c.note), COALESCE(u.favorite, c.favorite), c.updated, c.gpx_file
            FROM caches c LEFT JOIN userdata.cache_user_data u ON u.code = c.code
            WHERE c.code = ?
            """).first([code]) { r in
            var cache = Geocache(code: r.string(0), name: r.string(2),
                                 coordinate: Coordinate(latitude: r.double(3), longitude: r.double(4)),
                                 type: CacheType(rawValue: r.string(7)) ?? .other,
                                 container: ContainerSize(rawValue: r.string(8)) ?? .notChosen,
                                 difficulty: r.double(9), terrain: r.double(10))
            cache.sourceID = r.isNull(1) ? nil : r.int(1)
            if !r.isNull(5) { cache.correctedCoordinate = Coordinate(latitude: r.double(5), longitude: r.double(6)) }
            cache.owner = r.string(11)
            cache.placedBy = r.string(12)
            cache.hidden = r.date(13)
            cache.isAvailable = r.bool(14)
            cache.isArchived = r.bool(15)
            cache.isFound = r.bool(16)
            cache.country = r.string(17)
            cache.state = r.string(18)
            cache.url = r.string(19)
            cache.shortDescription = r.string(20)
            cache.shortDescriptionIsHTML = r.bool(21)
            cache.longDescription = r.string(22)
            cache.longDescriptionIsHTML = r.bool(23)
            cache.hint = r.string(24)
            cache.favoritePoints = r.isNull(25) ? nil : r.int(25)
            cache.attributes = (try? JSONDecoder().decode([CacheAttribute].self, from: Data(r.string(26).utf8))) ?? []
            cache.note = r.string(27)
            cache.isFavorite = r.bool(28)
            cache.updated = r.date(29)
            cache.gpxFile = r.string(30)
            return cache
        }
    }

    /// Listing waypoints out of the list, the user's own ones out of the attached user database.
    ///
    /// A waypoint of the user covers the listing's one of the same code - that is what the old
    /// `WHERE user_created = 0` in the import did, now that the two live in different files. Delete the
    /// user's waypoint and the listing's one shows again.
    private static let waypointsSQL = """
        SELECT code, title, comment, type, latitude, longitude, user_created, clue, is_start, NULL AS uuid
        FROM waypoints w WHERE w.cache_code = ? AND w.user_created = 0
          AND NOT EXISTS (SELECT 1 FROM userdata.user_waypoints uw
                          WHERE uw.cache_code = w.cache_code AND uw.code = w.code AND uw.deleted_at IS NULL)
        UNION ALL
        SELECT code, title, comment, type, latitude, longitude, 1, clue, is_start, uuid
        FROM userdata.user_waypoints WHERE cache_code = ? AND deleted_at IS NULL
        ORDER BY code
        """

    private static let usedWaypointCodesSQL = """
        SELECT code FROM waypoints UNION SELECT code FROM userdata.user_waypoints
        """

    /// The waypoints of a cache: the ones that came with the listing out of the list database, the ones
    /// the user made out of `userdata`. The user's ones live outside the list on purpose - they are the
    /// work of an evening on a multi, and deleting the list must not take them along.
    public func waypoints(cacheCode: String) throws -> [Waypoint] {
        try db.prepare(Self.waypointsSQL).rows([cacheCode, cacheCode]) { r in
            Waypoint(code: r.string(0), cacheCode: cacheCode, title: r.string(1), comment: r.string(2),
                     clue: r.string(7), type: WaypointType(rawValue: r.string(3)) ?? .other,
                     coordinate: r.isNull(4) ? nil : Coordinate(latitude: r.double(4), longitude: r.double(5)),
                     isUserCreated: r.bool(6), isStart: r.bool(8), uuid: r.optionalString(9))
        }
    }

    /// Logs of a cache, newest first, each with the number of its images.
    public func logs(cacheCode: String, limit: Int? = nil) throws -> [CacheLog] {
        let sql = """
            SELECT l.id, l.date, l.type, l.finder, l.text, l.find_count, l.favorite_point,
                   (SELECT COUNT(*) FROM images i WHERE i.cache_code = l.cache_code AND i.log_id = l.id)
            FROM logs l WHERE l.cache_code = ? ORDER BY l.date DESC, l.id DESC
            """ + (limit.map { " LIMIT \($0)" } ?? "")
        return try db.prepare(sql).rows([cacheCode]) { r in
            CacheLog(id: r.string(0), cacheCode: cacheCode, date: r.date(1),
                     type: LogType(rawValue: r.string(2)) ?? .other, finder: r.string(3), text: r.string(4),
                     findCount: r.isNull(5) ? nil : r.int(5), usedFavoritePoint: r.bool(6), imageCount: r.int(7))
        }
    }

    /// Images of a cache: spoilers in the order the server listed them, log images by log.
    public func images(cacheCode: String, kind: CacheImageKind? = nil) throws -> [CacheImage] {
        let sql = """
            SELECT id, log_id, kind, url, title, detail, file_name, sort_index FROM images
            WHERE cache_code = ?\(kind == nil ? "" : " AND kind = ?") ORDER BY sort_index, id
            """
        let values: [Any?] = kind == nil ? [cacheCode] : [cacheCode, kind!.rawValue]
        return try db.prepare(sql).rows(values) { r in
            CacheImage(id: r.string(0), cacheCode: cacheCode, logID: r.optionalString(1),
                       kind: CacheImageKind(rawValue: r.string(2)) ?? .log, url: r.string(3), title: r.string(4),
                       detail: r.string(5), fileName: r.optionalString(6), sortIndex: r.int(7))
        }
    }

    /// The images of every log of a cache, by log id.
    public func logImages(cacheCode: String) throws -> [String: [CacheImage]] {
        Dictionary(grouping: try images(cacheCode: cacheCode, kind: .log).filter { $0.logID != nil },
                   by: { $0.logID! })
    }

    public func trackables(cacheCode: String) throws -> [Trackable] {
        try db.prepare("SELECT code, name FROM trackables WHERE cache_code = ? ORDER BY name").rows([cacheCode]) {
            Trackable(code: $0.string(0), name: $0.string(1), cacheCode: cacheCode)
        }
    }

    public func info(_ key: String) -> String? {
        (try? db.prepare("SELECT value FROM info WHERE key = ?").first([key]) { $0.optionalString(0) }) ?? nil
    }

    // MARK: - Writing

    public func setInfo(_ key: String, _ value: String) throws {
        try db.prepare("INSERT OR REPLACE INTO info (key, value) VALUES (?, ?)").run([key, value])
    }

    /// Writes the personal note that geocaching.com has for a cache into the list.
    ///
    /// Not a statement of the user on this device, so it does not go into the user database: a note the
    /// user wrote here wins over it anyway (`COALESCE(u.note, c.note)`), and it must not travel to the
    /// other devices as if it had been typed here - they read it off the website themselves.
    public func setListingNote(_ note: String, code: String) throws {
        try db.prepare("UPDATE caches SET note = ? WHERE code = ?").run([note, code])
    }

    /// Removes caches from this list. What the user said about them stays in the user database: a cache
    /// that comes back with a later import brings its note, its find and its waypoints with it again.
    /// Cachebox loses all of that here, because it keeps the user's data inside the list.
    public func deleteCaches(codes: [String]) throws {
        let statement = try db.prepare("DELETE FROM caches WHERE code = ?")
        try db.transaction { for code in codes { try statement.run([code]) } }
    }

    /// Writes the WAL into the database file (before moving or sharing the file).
    public func checkpoint() throws {
        try db.execute("PRAGMA wal_checkpoint(TRUNCATE)")
    }

    /// Runs `body` in one transaction (much faster for imports).
    public func transaction<T>(_ body: () throws -> T) throws -> T { try db.transaction(body) }

    private lazy var upsertCacheStatement = try? db.prepare("""
        INSERT INTO caches (code, source_id, name, latitude, longitude, type, container, difficulty, terrain, owner,
                            placed_by, hidden, available, archived, found, country, state, url, short_description,
                            short_html, long_description, long_html, hint, favorite_points, attributes, gpx_file,
                            updated)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(code) DO UPDATE SET
            source_id = COALESCE(excluded.source_id, source_id), name = excluded.name,
            latitude = CASE WHEN excluded.latitude = 0 AND excluded.longitude = 0 THEN latitude ELSE excluded.latitude END,
            longitude = CASE WHEN excluded.latitude = 0 AND excluded.longitude = 0 THEN longitude ELSE excluded.longitude END,
            type = excluded.type,
            container = excluded.container, difficulty = excluded.difficulty, terrain = excluded.terrain,
            owner = excluded.owner, placed_by = excluded.placed_by, hidden = COALESCE(excluded.hidden, hidden),
            available = excluded.available, archived = excluded.archived,
            found = MAX(found, excluded.found),
            country = excluded.country, state = excluded.state, url = excluded.url,
            short_description = CASE WHEN excluded.short_description = '' THEN short_description
                                     ELSE excluded.short_description END,
            short_html = CASE WHEN excluded.short_description = '' THEN short_html ELSE excluded.short_html END,
            long_description = CASE WHEN excluded.long_description = '' THEN long_description
                                    ELSE excluded.long_description END,
            long_html = CASE WHEN excluded.long_description = '' THEN long_html ELSE excluded.long_html END,
            hint = excluded.hint, favorite_points = COALESCE(excluded.favorite_points, favorite_points),
            attributes = excluded.attributes, gpx_file = excluded.gpx_file, updated = excluded.updated
        """)

    /// Inserts a cache or updates it from newer data. Kept on update: the user's note, favourite mark and
    /// corrected coordinates; a cache marked as found stays found; empty descriptions and 0/0 coordinates do not
    /// replace stored ones (as in Cachebox).
    public func upsert(_ cache: Geocache) throws {
        guard let statement = upsertCacheStatement else { throw SQLiteError(code: -1, message: "prepare upsert") }
        let attributes = String(decoding: (try? JSONEncoder().encode(cache.attributes)) ?? Data("[]".utf8), as: UTF8.self)
        try statement.run([
            cache.code, cache.sourceID, cache.name, cache.coordinate.latitude, cache.coordinate.longitude,
            cache.type.rawValue, cache.container.rawValue, cache.difficulty, cache.terrain, cache.owner,
            cache.placedBy, cache.hidden, cache.isAvailable, cache.isArchived, cache.isFound, cache.country,
            cache.state, cache.url, cache.shortDescription, cache.shortDescriptionIsHTML, cache.longDescription,
            cache.longDescriptionIsHTML, cache.hint, cache.favoritePoints, attributes, cache.gpxFile,
            cache.updated ?? Date(),
        ])
        if let corrected = cache.correctedCoordinate {
            try db.prepare("UPDATE caches SET corrected_latitude = ?, corrected_longitude = ? WHERE code = ?")
                .run([corrected.latitude, corrected.longitude, cache.code])
        }
    }

    public func cacheExists(_ code: String) throws -> Bool {
        try db.prepare("SELECT 1 FROM caches WHERE code = ?").first([code]) { _ in true } ?? false
    }

    private lazy var upsertWaypointStatement = try? db.prepare("""
        INSERT INTO waypoints (cache_code, code, title, comment, type, latitude, longitude, user_created)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(cache_code, code) DO UPDATE SET
            title = excluded.title, comment = excluded.comment, type = excluded.type,
            latitude = excluded.latitude, longitude = excluded.longitude
        WHERE user_created = 0
        """)

    /// Inserts or updates a waypoint of the listing. Waypoints the user made are not written here at all
    /// any more - they belong to `UserDatabase`, and one of them covers a listing waypoint of the same
    /// code when the two are read back together.
    public func upsert(_ waypoint: Waypoint) throws {
        guard let statement = upsertWaypointStatement else { throw SQLiteError(code: -1, message: "prepare waypoint") }
        try statement.run([waypoint.cacheCode, waypoint.code, waypoint.title, waypoint.comment, waypoint.type.rawValue,
                           waypoint.coordinate?.latitude, waypoint.coordinate?.longitude, false])
    }

    // MARK: - Waypoints of the user

    /// A waypoint code that is not used in this list yet, for a new waypoint of `cacheCode` (Cachebox
    /// `WaypointDAO.createFreeGcCode`): two characters in front of the cache code without its "GC", trying the
    /// first character in the order C, B, X, A, D … 9 and the second in the order 0 … 9, A … Z.
    public func freeWaypointCode(cacheCode: String) throws -> String {
        let suffix = cacheCode.count > 2 ? String(cacheCode.dropFirst(2)) : cacheCode
        let used = Set(try db.prepare(Self.usedWaypointCodesSQL).rows { $0.string(0).uppercased() })
        for first in "CBXADEFGHIJKLMNOPQRSTUVWYZ0123456789" {
            for second in "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ" {
                let code = "\(first)\(second)\(suffix)"
                if !used.contains(code.uppercased()) { return code }
            }
        }
        throw SQLiteError(code: -1, message: "no free waypoint code for \(cacheCode)")
    }

    private lazy var upsertLogStatement = try? db.prepare("""
        INSERT OR REPLACE INTO logs (id, cache_code, date, type, finder, text, find_count, favorite_point)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
        """)

    public func upsert(_ log: CacheLog) throws {
        guard let statement = upsertLogStatement else { throw SQLiteError(code: -1, message: "prepare log") }
        try statement.run([log.id, log.cacheCode, log.date, log.type.rawValue, log.finder, log.text,
                           log.findCount, log.usedFavoritePoint])
    }

    // MARK: - Logs and images from a provider

    /// Writes logs of a cache without ever deleting one: the server answers with the newest logs only, and a
    /// shorter list must not throw older logs away (connector document, "Log-Merge").
    public func mergeLogs(_ logs: [CacheLog]) throws {
        try db.transaction { for log in logs { try upsert(log) } }
    }

    private lazy var upsertImageStatement = try? db.prepare("""
        INSERT INTO images (id, cache_code, log_id, kind, url, title, detail, file_name, sort_index)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(cache_code, id) DO UPDATE SET
            log_id = excluded.log_id, kind = excluded.kind, url = excluded.url, title = excluded.title,
            detail = excluded.detail, sort_index = excluded.sort_index,
            -- a downloaded file stays as long as the address is the same
            file_name = CASE WHEN excluded.url = url THEN file_name ELSE excluded.file_name END
        """)

    public func upsert(_ image: CacheImage) throws {
        guard let statement = upsertImageStatement else { throw SQLiteError(code: -1, message: "prepare image") }
        try statement.run([image.id, image.cacheCode, image.logID, image.kind.rawValue, image.url, image.title,
                           image.detail, image.fileName, image.sortIndex])
    }

    /// Replaces the images of one kind of a cache and answers with the files of the images that are gone, so
    /// that the caller can delete them. Downloaded files of images that are still there are kept.
    @discardableResult
    public func replaceImages(_ images: [CacheImage], cacheCode: String, kind: CacheImageKind) throws -> [String] {
        try db.transaction {
            let keep = Set(images.map(\.id))
            let gone = try db.prepare("SELECT id, file_name FROM images WHERE cache_code = ? AND kind = ?")
                .rows([cacheCode, kind.rawValue]) { (id: $0.string(0), file: $0.optionalString(1)) }
                .filter { !keep.contains($0.id) }
            let delete = try db.prepare("DELETE FROM images WHERE cache_code = ? AND id = ?")
            for image in gone { try delete.run([cacheCode, image.id]) }
            for image in images { try upsert(image) }
            return gone.compactMap(\.file)
        }
    }

    /// Writes the images of the logs that were just read. Only images of exactly those logs are touched:
    /// the server answers with the newest logs only, and the images of older logs must stay (as their logs
    /// do). Answers with the files of the images that are gone.
    @discardableResult
    public func replaceLogImages(_ images: [CacheImage], cacheCode: String, logIDs: [String]) throws -> [String] {
        guard !logIDs.isEmpty else { return [] }
        return try db.transaction {
            let touched = Set(logIDs)
            let keep = Set(images.map(\.id))
            let gone = try db.prepare("""
                SELECT id, log_id, file_name FROM images WHERE cache_code = ? AND kind = 'log'
                """).rows([cacheCode]) { (id: $0.string(0), log: $0.optionalString(1), file: $0.optionalString(2)) }
                .filter { image in
                    guard let log = image.log, touched.contains(log) else { return false }
                    return !keep.contains(image.id)
                }
            let delete = try db.prepare("DELETE FROM images WHERE cache_code = ? AND id = ?")
            for image in gone { try delete.run([cacheCode, image.id]) }
            for image in images { try upsert(image) }
            return gone.compactMap(\.file)
        }
    }

    /// Takes one log and its pictures out of the list, and answers with the files of those pictures so the
    /// caller can delete them. Used when the user deletes a log of their own on geocaching.com again - the
    /// merge above never deletes anything, so without this the log would stand here for ever.
    @discardableResult
    public func deleteLog(id: String, cacheCode: String) throws -> [String] {
        try db.transaction {
            let files = try db.prepare("SELECT file_name FROM images WHERE cache_code = ? AND log_id = ?")
                .rows([cacheCode, id]) { $0.optionalString(0) }
                .compactMap { $0 }
            try db.prepare("DELETE FROM images WHERE cache_code = ? AND log_id = ?").run([cacheCode, id])
            try db.prepare("DELETE FROM logs WHERE id = ? AND cache_code = ?").run([id, cacheCode])
            return files
        }
    }

    /// Notes that an image lies in the cache's image folder (or, with `nil`, that it does not any more).
    public func setImageFile(_ fileName: String?, id: String, cacheCode: String) throws {
        try db.prepare("UPDATE images SET file_name = ? WHERE cache_code = ? AND id = ?")
            .run([fileName, cacheCode, id])
    }

    /// Replaces the trackables of a cache (a GPX file lists all trackables currently in the cache).
    public func replaceTrackables(_ trackables: [Trackable], cacheCode: String) throws {
        try db.prepare("DELETE FROM trackables WHERE cache_code = ?").run([cacheCode])
        let insert = try db.prepare("INSERT OR REPLACE INTO trackables (code, cache_code, name) VALUES (?, ?, ?)")
        for trackable in trackables { try insert.run([trackable.code, cacheCode, trackable.name]) }
    }
}
