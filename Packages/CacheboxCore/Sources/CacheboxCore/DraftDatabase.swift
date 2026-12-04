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

    /// Schema version in `PRAGMA user_version`. 1: first schema.
    static let schemaVersion = 1

    public init(url: URL) throws {
        self.url = url
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        db = try SQLiteConnection(url: url)
        try db.execute("PRAGMA journal_mode = WAL;")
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
            log_reference TEXT NOT NULL DEFAULT ''
        );
        CREATE INDEX IF NOT EXISTS drafts_cache ON drafts(cache_code);
        CREATE INDEX IF NOT EXISTS drafts_date ON drafts(date);
        """

    private static let columns = """
        id, cache_code, cache_name, cache_type, list_name, date, type, text, found_number, favorite_point,
        uploaded, uploaded_at, log_reference
        """

    private static func draft(_ r: SQLiteConnection.Row) -> LogDraft {
        LogDraft(id: Int64(r.int(0)), cacheCode: r.string(1), cacheName: r.string(2),
                 cacheType: CacheType(rawValue: r.string(3)) ?? .other, listName: r.string(4),
                 date: r.date(5) ?? Date(), type: LogType(rawValue: r.string(6)) ?? .note, text: r.string(7),
                 foundNumber: r.int(8), usedFavoritePoint: r.bool(9), isUploaded: r.bool(10),
                 uploadedAt: r.date(11), logReference: r.string(12))
    }

    // MARK: - Reading

    /// All drafts, newest first (Cachebox sorts the same way).
    public func drafts() throws -> [LogDraft] {
        try db.prepare("SELECT \(Self.columns) FROM drafts ORDER BY date DESC, id DESC").rows([], Self.draft)
    }

    /// The drafts that have not gone to geocaching.com yet, oldest first - they are uploaded in the order
    /// they were written (Cachebox `LoadingType.CanUpload`).
    public func pending() throws -> [LogDraft] {
        try db.prepare("SELECT \(Self.columns) FROM drafts WHERE uploaded = 0 ORDER BY date, id")
            .rows([], Self.draft)
    }

    public func draft(id: Int64) throws -> LogDraft? {
        try db.prepare("SELECT \(Self.columns) FROM drafts WHERE id = ?").first([id], Self.draft)
    }

    /// The drafts of one cache, newest first.
    public func drafts(cacheCode: String) throws -> [LogDraft] {
        try db.prepare("SELECT \(Self.columns) FROM drafts WHERE cache_code = ? ORDER BY date DESC, id DESC")
            .rows([cacheCode], Self.draft)
    }

    public func count() throws -> Int {
        try db.prepare("SELECT COUNT(*) FROM drafts").first { $0.int(0) } ?? 0
    }

    public func pendingCount() throws -> Int {
        try db.prepare("SELECT COUNT(*) FROM drafts WHERE uploaded = 0").first { $0.int(0) } ?? 0
    }

    // MARK: - Writing

    /// Writes a draft and answers with it, with its row id. A draft with `id == 0` is a new one.
    @discardableResult
    public func save(_ draft: LogDraft) throws -> LogDraft {
        var draft = draft
        if draft.id == 0 {
            try db.prepare("""
                INSERT INTO drafts (cache_code, cache_name, cache_type, list_name, date, type, text,
                                    found_number, favorite_point, uploaded, uploaded_at, log_reference)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """).run([draft.cacheCode, draft.cacheName, draft.cacheType.rawValue, draft.listName,
                          draft.date, draft.type.rawValue, draft.text, draft.foundNumber,
                          draft.usedFavoritePoint, draft.isUploaded, draft.uploadedAt, draft.logReference])
            draft.id = try db.prepare("SELECT last_insert_rowid()").first { Int64($0.int(0)) } ?? 0
        } else {
            try db.prepare("""
                UPDATE drafts SET cache_code = ?, cache_name = ?, cache_type = ?, list_name = ?, date = ?,
                                  type = ?, text = ?, found_number = ?, favorite_point = ?, uploaded = ?,
                                  uploaded_at = ?, log_reference = ?
                WHERE id = ?
                """).run([draft.cacheCode, draft.cacheName, draft.cacheType.rawValue, draft.listName,
                          draft.date, draft.type.rawValue, draft.text, draft.foundNumber,
                          draft.usedFavoritePoint, draft.isUploaded, draft.uploadedAt, draft.logReference,
                          draft.id])
        }
        return draft
    }

    public func delete(id: Int64) throws {
        try db.prepare("DELETE FROM drafts WHERE id = ?").run([id])
    }

    public func deleteAll() throws {
        try db.prepare("DELETE FROM drafts").run()
    }

    /// Throws away the drafts of one cache that have one of these types and are not uploaded yet.
    ///
    /// Cachebox does this when a new find or DNF is written: a cache is either found or not found, so the
    /// other kind must go (`DraftsView.afterEdit`, `deleteDraftByCacheId`). A draft that is already on
    /// geocaching.com stays - it is a record of what was sent.
    public func deletePending(cacheCode: String, types: [LogType]) throws {
        guard !types.isEmpty else { return }
        let list = types.map { "'\($0.rawValue)'" }.joined(separator: ", ")
        try db.prepare("DELETE FROM drafts WHERE cache_code = ? AND uploaded = 0 AND type IN (\(list))")
            .run([cacheCode])
    }

    /// Marks a draft as uploaded or as waiting again (Cachebox `setUploaded`).
    public func setUploaded(_ uploaded: Bool, id: Int64, reference: String? = nil) throws {
        try db.prepare("""
            UPDATE drafts SET uploaded = ?, uploaded_at = ?, log_reference = COALESCE(?, log_reference)
            WHERE id = ?
            """).run([uploaded, uploaded ? Date() : nil, reference, id])
    }

    /// Marks every draft as uploaded or as waiting (Cachebox `setAllDraftsUploaded`).
    public func setAllUploaded(_ uploaded: Bool) throws {
        try db.prepare("UPDATE drafts SET uploaded = ?, uploaded_at = ? WHERE uploaded <> ?")
            .run([uploaded, uploaded ? Date() : nil, uploaded])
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
