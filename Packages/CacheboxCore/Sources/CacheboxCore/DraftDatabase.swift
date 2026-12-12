import Foundation

/// Where the written logs wait: one SQLite file for all of them, next to the cache lists.
///
/// Cachebox keeps its drafts the same way (`DraftsDatabase`, table `Fieldnotes`), in a database of its own
/// rather than in the list: a draft has to outlive the list its cache came from, and a user logs caches
/// out of several lists in one day. The schema is iCacheBox's own, not Cachebox's.
///
/// Not thread-safe; open one instance per task.
public final class DraftDatabase {
    public let url: URL
    let db: SQLiteConnection

    /// Hands out the stamps for the sync. Shared with the user database when there is one, so that both
    /// run off one clock.
    let clock: SyncClock

    /// Schema version in `PRAGMA user_version`. 1: first schema; 2: uuid, stamp and gravestone, so that a
    /// draft is the same draft on every device; 3: the pictures that go with a log; 4: logs the user
    /// wrote on a trackable, which wait the same way.
    static let schemaVersion = 4

    public init(url: URL, clock: SyncClock? = nil) throws {
        self.url = url
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let connection = try SQLiteConnection(url: url)
        try connection.execute("PRAGMA journal_mode = WAL;")
        db = connection
        self.clock = clock ?? .shared()
        try migrate()
    }

    private func migrate() throws {
        guard db.userVersion < Self.schemaVersion else { return }
        try db.transaction {
            guard db.userVersion < Self.schemaVersion else { return }
            try db.execute(Self.createSchema)
            try addColumn("uuid", as: "TEXT")
            try addColumn("stamp", as: "TEXT")
            try addColumn("deleted_at", as: "TEXT")
            // Drafts written before this version have no identity of their own yet. The row id was it,
            // and that is the one thing two devices are guaranteed to disagree on.
            let old = try db.prepare("SELECT id FROM drafts WHERE uuid IS NULL OR uuid = ''").rows { $0.int(0) }
            let fill = try db.prepare("UPDATE drafts SET uuid = ?, stamp = ? WHERE id = ?")
            for id in old { try fill.run([UUID().uuidString, clock.now().text, id]) }
            try db.execute("CREATE UNIQUE INDEX IF NOT EXISTS drafts_uuid ON drafts(uuid);")
            try db.execute(Self.createImageSchema)
            try db.execute(Self.createTrackableSchema)
            try db.execute(Self.createDraftTrackableSchema)
            try db.execute("PRAGMA user_version = \(Self.schemaVersion);")
        }
    }

    private func addColumn(_ name: String, as definition: String) throws {
        let columns = try db.prepare("PRAGMA table_info(drafts)").rows { $0.string(1) }
        guard !columns.isEmpty, !columns.contains(name) else { return }
        try db.execute("ALTER TABLE drafts ADD COLUMN \(name) \(definition);")
    }

    private static let createSchema = """
        CREATE TABLE IF NOT EXISTS drafts (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            cache_code TEXT NOT NULL,
            cache_name TEXT NOT NULL DEFAULT '',
            cache_type TEXT NOT NULL DEFAULT 'other',
            list_name TEXT NOT NULL DEFAULT '',
            date REAL NOT NULL,
            type TEXT NOT NULL,
            text TEXT NOT NULL DEFAULT '',
            found_number INTEGER NOT NULL DEFAULT 0,
            favorite_point INTEGER NOT NULL DEFAULT 0,
            uploaded INTEGER NOT NULL DEFAULT 0,
            uploaded_at REAL,
            log_reference TEXT NOT NULL DEFAULT '',
            uuid TEXT,
            stamp TEXT,
            deleted_at TEXT
        );
        CREATE INDEX IF NOT EXISTS drafts_cache ON drafts(cache_code);
        CREATE INDEX IF NOT EXISTS drafts_date ON drafts(date);
        """

    /// The pictures of a log, kept by the draft's uuid rather than its row id: the file folder is named
    /// after the uuid too, so the two never drift apart.
    private static let createImageSchema = """
        CREATE TABLE IF NOT EXISTS draft_images (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            draft_uuid TEXT NOT NULL,
            file_name TEXT NOT NULL,
            name TEXT NOT NULL DEFAULT '',
            detail TEXT NOT NULL DEFAULT '',
            guid TEXT NOT NULL DEFAULT '',
            url TEXT NOT NULL DEFAULT '',
            sort_index INTEGER NOT NULL DEFAULT 0
        );
        CREATE INDEX IF NOT EXISTS draft_images_draft ON draft_images(draft_uuid);
        """

    /// Logs the user wrote on a trackable. Their own table rather than a column on `drafts`: a trackable
    /// log has no cache type, no find number and no favourite point, but a tracking code and a log type
    /// of its own - sharing one table would mean half the columns are always empty.
    private static let createTrackableSchema = """
        CREATE TABLE IF NOT EXISTS trackable_drafts (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            uuid TEXT NOT NULL,
            trackable_code TEXT NOT NULL,
            trackable_name TEXT NOT NULL DEFAULT '',
            icon_url TEXT NOT NULL DEFAULT '',
            tracking_code TEXT NOT NULL DEFAULT '',
            type TEXT NOT NULL,
            date REAL NOT NULL,
            text TEXT NOT NULL DEFAULT '',
            cache_code TEXT NOT NULL DEFAULT '',
            cache_name TEXT NOT NULL DEFAULT '',
            uploaded INTEGER NOT NULL DEFAULT 0,
            uploaded_at REAL,
            log_reference TEXT NOT NULL DEFAULT '',
            stamp TEXT,
            deleted_at TEXT
        );
        CREATE UNIQUE INDEX IF NOT EXISTS trackable_drafts_uuid ON trackable_drafts(uuid);
        CREATE INDEX IF NOT EXISTS trackable_drafts_code ON trackable_drafts(trackable_code);
        """

    /// What a cache log is to do with the trackables the user carries, kept by the draft's uuid like
    /// its pictures. Written only when the user chose something other than "leave it alone".
    private static let createDraftTrackableSchema = """
        CREATE TABLE IF NOT EXISTS draft_trackables (
            draft_uuid TEXT NOT NULL,
            trackable_code TEXT NOT NULL,
            trackable_name TEXT NOT NULL DEFAULT '',
            action TEXT NOT NULL,
            PRIMARY KEY (draft_uuid, trackable_code)
        );
        """

    private static let columns = """
        id, cache_code, cache_name, cache_type, list_name, date, type, text, found_number, favorite_point,
        uploaded, uploaded_at, log_reference, uuid
        """

    private static func draft(_ r: SQLiteConnection.Row) -> LogDraft {
        LogDraft(id: Int64(r.int(0)), cacheCode: r.string(1), cacheName: r.string(2),
                 cacheType: CacheType(rawValue: r.string(3)) ?? .other, listName: r.string(4),
                 date: r.date(5) ?? Date(), type: LogType(rawValue: r.string(6)) ?? .note, text: r.string(7),
                 foundNumber: r.int(8), usedFavoritePoint: r.bool(9), isUploaded: r.bool(10),
                 uploadedAt: r.date(11), logReference: r.string(12), uuid: r.string(13))
    }

    // MARK: - Reading

    /// All drafts, newest first (Cachebox sorts the same way).
    public func drafts() throws -> [LogDraft] {
        try db.prepare("SELECT \(Self.columns) FROM drafts WHERE deleted_at IS NULL ORDER BY date DESC, id DESC").rows([], Self.draft)
    }

    /// The drafts that have not gone to geocaching.com yet, oldest first - they are uploaded in the order
    /// they were written (Cachebox `LoadingType.CanUpload`).
    public func pending() throws -> [LogDraft] {
        try db.prepare("SELECT \(Self.columns) FROM drafts WHERE uploaded = 0 AND deleted_at IS NULL ORDER BY date, id")
            .rows([], Self.draft)
    }

    public func draft(id: Int64) throws -> LogDraft? {
        try db.prepare("SELECT \(Self.columns) FROM drafts WHERE id = ? AND deleted_at IS NULL").first([id], Self.draft)
    }

    /// The drafts of one cache, newest first.
    public func drafts(cacheCode: String) throws -> [LogDraft] {
        try db.prepare("SELECT \(Self.columns) FROM drafts WHERE cache_code = ? AND deleted_at IS NULL ORDER BY date DESC, id DESC")
            .rows([cacheCode], Self.draft)
    }

    public func count() throws -> Int {
        try db.prepare("SELECT COUNT(*) FROM drafts WHERE deleted_at IS NULL").first { $0.int(0) } ?? 0
    }

    public func pendingCount() throws -> Int {
        try db.prepare("SELECT COUNT(*) FROM drafts WHERE uploaded = 0 AND deleted_at IS NULL").first { $0.int(0) } ?? 0
    }

    // MARK: - Writing

    /// Writes a draft and answers with it, with its row id. A draft with `id == 0` is a new one.
    @discardableResult
    public func save(_ draft: LogDraft) throws -> LogDraft {
        var draft = draft
        if draft.uuid.isEmpty { draft.uuid = UUID().uuidString }
        let stamp = clock.now().text
        if draft.id == 0 {
            try db.prepare("""
                INSERT INTO drafts (cache_code, cache_name, cache_type, list_name, date, type, text,
                                    found_number, favorite_point, uploaded, uploaded_at, log_reference,
                                    uuid, stamp)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """).run([draft.cacheCode, draft.cacheName, draft.cacheType.rawValue, draft.listName,
                          draft.date, draft.type.rawValue, draft.text, draft.foundNumber,
                          draft.usedFavoritePoint, draft.isUploaded, draft.uploadedAt, draft.logReference,
                          draft.uuid, stamp])
            draft.id = try db.prepare("SELECT last_insert_rowid()").first { Int64($0.int(0)) } ?? 0
        } else {
            try db.prepare("""
                UPDATE drafts SET cache_code = ?, cache_name = ?, cache_type = ?, list_name = ?, date = ?,
                                  type = ?, text = ?, found_number = ?, favorite_point = ?, uploaded = ?,
                                  uploaded_at = ?, log_reference = ?, uuid = ?, stamp = ?
                WHERE id = ?
                """).run([draft.cacheCode, draft.cacheName, draft.cacheType.rawValue, draft.listName,
                          draft.date, draft.type.rawValue, draft.text, draft.foundNumber,
                          draft.usedFavoritePoint, draft.isUploaded, draft.uploadedAt, draft.logReference,
                          draft.uuid, stamp, draft.id])
        }
        return draft
    }

    /// Marks a draft as deleted instead of removing the row: the other devices have to hear about the
    /// deletion, and a row that is simply gone says nothing (see `StoredWaypoint`). `purgeDeleted` clears
    /// the gravestones out much later.
    public func delete(id: Int64) throws {
        let stamp = clock.now().text
        try db.prepare("UPDATE drafts SET deleted_at = ?, stamp = ? WHERE id = ?").run([stamp, stamp, id])
    }

    public func deleteAll() throws {
        let stamp = clock.now().text
        try db.prepare("UPDATE drafts SET deleted_at = ?, stamp = ? WHERE deleted_at IS NULL")
            .run([stamp, stamp])
    }

    /// Throws away the gravestones of drafts deleted long ago.
    @discardableResult
    public func purgeDeleted(olderThan date: Date) throws -> Int {
        let limit = SyncStamp(millis: Int64(date.timeIntervalSince1970 * 1000), counter: 0, device: "")
        try db.prepare("DELETE FROM drafts WHERE deleted_at IS NOT NULL AND deleted_at < ?").run([limit.text])
        return db.changes
    }

    /// Throws away the drafts of one cache that have one of these types and are not uploaded yet.
    ///
    /// Cachebox does this when a new find or DNF is written: a cache is either found or not found, so the
    /// other kind must go (`DraftsView.afterEdit`, `deleteDraftByCacheId`). A draft that is already on
    /// geocaching.com stays - it is a record of what was sent.
    public func deletePending(cacheCode: String, types: [LogType]) throws {
        guard !types.isEmpty else { return }
        let list = types.map { "'\($0.rawValue)'" }.joined(separator: ", ")
        let stamp = clock.now().text
        try db.prepare("""
            UPDATE drafts SET deleted_at = ?, stamp = ?
            WHERE cache_code = ? AND uploaded = 0 AND deleted_at IS NULL AND type IN (\(list))
            """).run([stamp, stamp, cacheCode])
    }

    /// Marks a draft as uploaded or as waiting again (Cachebox `setUploaded`).
    public func setUploaded(_ uploaded: Bool, id: Int64, reference: String? = nil) throws {
        try db.prepare("""
            UPDATE drafts SET uploaded = ?, uploaded_at = ?, log_reference = COALESCE(?, log_reference),
                              stamp = ?
            WHERE id = ?
            """).run([uploaded, uploaded ? Date() : nil, reference, clock.now().text, id])
    }

    /// Marks every draft as uploaded or as waiting (Cachebox `setAllDraftsUploaded`).
    public func setAllUploaded(_ uploaded: Bool) throws {
        try db.prepare("""
            UPDATE drafts SET uploaded = ?, uploaded_at = ?, stamp = ?
            WHERE uploaded <> ? AND deleted_at IS NULL
            """).run([uploaded, uploaded ? Date() : nil, clock.now().text, uploaded])
    }

    public func transaction<T>(_ body: () throws -> T) throws -> T { try db.transaction(body) }

    // MARK: - Field notes file

    /// Writes the drafts that are still waiting as a field-note file (Cachebox `createGeoCacheVisits`,
    /// file `geocache_visits.txt`).
    ///
    /// That is the format Garmin devices write and geocaching.com reads under "Drafts › Upload": one line
    /// per log, `GC-Code,Zeit in UTC,Logtyp,"Text"`, UTF-8 with a byte-order mark. It is the way to get the
    /// logs to geocaching.com without this app ever talking to it.
    @discardableResult
    public func writeFieldNotes(to url: URL, pendingOnly: Bool = true) throws -> Int {
        let drafts = try (pendingOnly ? pending() : self.drafts().reversed().map { $0 })
        var text = ""
        for draft in drafts where draft.isGeocachingCom {
            text += Self.fieldNoteLine(draft) + "\n"
        }
        var data = Data([0xEF, 0xBB, 0xBF])     // the BOM Cachebox writes, and Garmin does
        data.append(Data(text.utf8))
        try data.write(to: url, options: .atomic)
        return drafts.filter(\.isGeocachingCom).count
    }

    /// One line of the field-note file. Quotation marks in the text are doubled, as CSV wants; line breaks
    /// stay inside the quotes (that is how the devices write them, too).
    static func fieldNoteLine(_ draft: LogDraft) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
        let text = draft.text.replacingOccurrences(of: "\"", with: "\"\"")
        return "\(draft.cacheCode),\(formatter.string(from: draft.date)),\(draft.type.fieldNoteName),\"\(text)\""
    }
}

// MARK: - The pictures of a log

extension DraftDatabase {
    private static let imageColumns = "id, draft_uuid, file_name, name, detail, guid, url, sort_index"

    private static func image(_ r: SQLiteConnection.Row) -> LogDraftImage {
        LogDraftImage(id: Int64(r.int(0)), draftUUID: r.string(1), fileName: r.string(2), name: r.string(3),
                      detail: r.string(4), guid: r.string(5), url: r.string(6), sortIndex: r.int(7))
    }

    /// The pictures of one draft, in the order the user put them in.
    public func images(of draftUUID: String) throws -> [LogDraftImage] {
        guard !draftUUID.isEmpty else { return [] }
        return try db.prepare("""
            SELECT \(Self.imageColumns) FROM draft_images WHERE draft_uuid = ?
            ORDER BY sort_index, id
            """).rows([draftUUID], Self.image)
    }

    /// How many pictures each draft has, by draft uuid - one query for the whole list.
    public func imageCounts() throws -> [String: Int] {
        let rows = try db.prepare("SELECT draft_uuid, COUNT(*) FROM draft_images GROUP BY draft_uuid")
            .rows { ($0.string(0), $0.int(1)) }
        return Dictionary(uniqueKeysWithValues: rows)
    }

    /// Every picture that is waiting to go out, for the whole upload run.
    public func pendingImages() throws -> [LogDraftImage] {
        try db.prepare("""
            SELECT \(Self.imageColumns) FROM draft_images WHERE guid = '' ORDER BY draft_uuid, sort_index, id
            """).rows([], Self.image)
    }

    @discardableResult
    public func save(_ image: LogDraftImage) throws -> LogDraftImage {
        var image = image
        if image.id == 0 {
            if image.sortIndex == 0 {
                image.sortIndex = try db.prepare("""
                    SELECT COALESCE(MAX(sort_index), -1) + 1 FROM draft_images WHERE draft_uuid = ?
                    """).first([image.draftUUID]) { $0.int(0) } ?? 0
            }
            try db.prepare("""
                INSERT INTO draft_images (draft_uuid, file_name, name, detail, guid, url, sort_index)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """).run([image.draftUUID, image.fileName, image.name, image.detail, image.guid, image.url,
                          image.sortIndex])
            image.id = try db.prepare("SELECT last_insert_rowid()").first { Int64($0.int(0)) } ?? 0
        } else {
            try db.prepare("""
                UPDATE draft_images SET draft_uuid = ?, file_name = ?, name = ?, detail = ?, guid = ?,
                                        url = ?, sort_index = ? WHERE id = ?
                """).run([image.draftUUID, image.fileName, image.name, image.detail, image.guid, image.url,
                          image.sortIndex, image.id])
        }
        return image
    }

    /// Notes that geocaching.com has taken the picture.
    public func setUploaded(imageID: Int64, guid: String, url: String) throws {
        try db.prepare("UPDATE draft_images SET guid = ?, url = ? WHERE id = ?").run([guid, url, imageID])
    }

    /// Removes the row. The file itself is the caller's business (`LogImageStore.delete`) - the database
    /// knows nothing about the folder.
    public func deleteImage(id: Int64) throws {
        try db.prepare("DELETE FROM draft_images WHERE id = ?").run([id])
    }

    public func deleteImages(of draftUUID: String) throws {
        try db.prepare("DELETE FROM draft_images WHERE draft_uuid = ?").run([draftUUID])
    }

    /// Puts the pictures of a draft in this order.
    public func reorderImages(_ images: [LogDraftImage]) throws {
        let statement = try db.prepare("UPDATE draft_images SET sort_index = ? WHERE id = ?")
        for (index, image) in images.enumerated() { try statement.run([index, image.id]) }
    }

    /// The uuids of every draft that is still there - what `LogImageStore.purge` needs.
    public func allDraftUUIDs() throws -> Set<String> {
        Set(try db.prepare("SELECT uuid FROM drafts WHERE uuid IS NOT NULL").rows { $0.string(0) })
    }
}
