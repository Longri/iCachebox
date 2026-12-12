import Foundation

// The trackable logs the user wrote. They live in the same file as the cache drafts, because they are
// the same kind of thing: written in the field, uploaded when there is a network again. Cachebox keeps
// them together too (`TB_Log` writes a draft into `DraftsDatabase`).

extension DraftDatabase {
    private static let trackableColumns = """
        id, uuid, trackable_code, trackable_name, icon_url, tracking_code, type, date, text,
        cache_code, cache_name, uploaded, uploaded_at, log_reference
        """

    private static func trackableDraft(_ r: SQLiteConnection.Row) -> TrackableLogDraft {
        TrackableLogDraft(id: Int64(r.int(0)), uuid: r.string(1), trackableCode: r.string(2),
                          trackableName: r.string(3), iconURL: r.string(4), trackingCode: r.string(5),
                          type: TrackableLogType(rawValue: r.string(6)) ?? .note,
                          date: r.date(7) ?? Date(), text: r.string(8), cacheCode: r.string(9),
                          cacheName: r.string(10), isUploaded: r.bool(11), uploadedAt: r.date(12),
                          logReference: r.string(13))
    }

    // MARK: - Reading

    /// All trackable drafts, newest first.
    public func trackableDrafts() throws -> [TrackableLogDraft] {
        try db.prepare("""
            SELECT \(Self.trackableColumns) FROM trackable_drafts
            WHERE deleted_at IS NULL ORDER BY date DESC, id DESC
            """).rows([], Self.trackableDraft)
    }

    /// The ones still waiting to go out.
    public func pendingTrackableDrafts() throws -> [TrackableLogDraft] {
        try db.prepare("""
            SELECT \(Self.trackableColumns) FROM trackable_drafts
            WHERE deleted_at IS NULL AND uploaded = 0 ORDER BY date, id
            """).rows([], Self.trackableDraft)
    }

    public func trackableDraft(id: Int64) throws -> TrackableLogDraft? {
        try db.prepare("SELECT \(Self.trackableColumns) FROM trackable_drafts WHERE id = ?")
            .first([id], Self.trackableDraft)
    }

    /// Everything written on one trackable, newest first.
    public func trackableDrafts(trackableCode: String) throws -> [TrackableLogDraft] {
        try db.prepare("""
            SELECT \(Self.trackableColumns) FROM trackable_drafts
            WHERE trackable_code = ? AND deleted_at IS NULL ORDER BY date DESC, id DESC
            """).rows([trackableCode], Self.trackableDraft)
    }

    public func pendingTrackableCount() throws -> Int {
        try db.prepare("SELECT COUNT(*) FROM trackable_drafts WHERE deleted_at IS NULL AND uploaded = 0")
            .first { $0.int(0) } ?? 0
    }

    // MARK: - Writing

    @discardableResult
    public func save(_ draft: TrackableLogDraft) throws -> TrackableLogDraft {
        var draft = draft
        if draft.uuid.isEmpty { draft.uuid = UUID().uuidString }
        let stamp = clock.now().text
        if draft.id == 0 {
            try db.prepare("""
                INSERT INTO trackable_drafts (uuid, trackable_code, trackable_name, icon_url,
                                              tracking_code, type, date, text, cache_code, cache_name,
                                              uploaded, uploaded_at, log_reference, stamp)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """).run([draft.uuid, draft.trackableCode, draft.trackableName, draft.iconURL,
                          draft.trackingCode, draft.type.rawValue, draft.date, draft.text,
                          draft.cacheCode, draft.cacheName, draft.isUploaded, draft.uploadedAt,
                          draft.logReference, stamp])
            draft.id = try db.prepare("SELECT last_insert_rowid()").first { Int64($0.int(0)) } ?? 0
        } else {
            try db.prepare("""
                UPDATE trackable_drafts SET trackable_code = ?, trackable_name = ?, icon_url = ?,
                                            tracking_code = ?, type = ?, date = ?, text = ?,
                                            cache_code = ?, cache_name = ?, uploaded = ?,
                                            uploaded_at = ?, log_reference = ?, stamp = ?
                WHERE id = ?
                """).run([draft.trackableCode, draft.trackableName, draft.iconURL, draft.trackingCode,
                          draft.type.rawValue, draft.date, draft.text, draft.cacheCode, draft.cacheName,
                          draft.isUploaded, draft.uploadedAt, draft.logReference, stamp, draft.id])
        }
        return draft
    }

    /// Marks a trackable draft as deleted, the same way a cache draft is marked.
    public func deleteTrackableDraft(id: Int64) throws {
        let stamp = clock.now().text
        try db.prepare("UPDATE trackable_drafts SET deleted_at = ?, stamp = ? WHERE id = ?")
            .run([stamp, stamp, id])
    }

    public func setTrackableUploaded(_ uploaded: Bool, id: Int64, reference: String? = nil) throws {
        try db.prepare("""
            UPDATE trackable_drafts SET uploaded = ?, uploaded_at = ?,
                                        log_reference = COALESCE(?, log_reference), stamp = ?
            WHERE id = ?
            """).run([uploaded, uploaded ? Date() : nil, reference, clock.now().text, id])
    }
}

// MARK: - What a cache log does with the inventory

extension DraftDatabase {
    /// One trackable of the user's inventory and what the draft is to do with it.
    public struct DraftTrackable: Identifiable, Hashable, Sendable {
        public var code: String
        public var id: String { code }
        public var name: String
        public var action: TrackableLogType

        public init(code: String, name: String = "", action: TrackableLogType) {
            self.code = code
            self.name = name
            self.action = action
        }
    }

    /// What this draft is to do with the trackables the user carries.
    public func draftTrackables(of draftUUID: String) throws -> [DraftTrackable] {
        try db.prepare("""
            SELECT trackable_code, trackable_name, action FROM draft_trackables
            WHERE draft_uuid = ? ORDER BY trackable_name, trackable_code
            """).rows([draftUUID]) {
            DraftTrackable(code: $0.string(0), name: $0.string(1),
                           action: TrackableLogType(rawValue: $0.string(2)) ?? .visited)
        }
    }

    /// Replaces the choice for one draft. An empty list means "leave them all alone".
    public func setDraftTrackables(_ trackables: [DraftTrackable], of draftUUID: String) throws {
        try db.transaction {
            try db.prepare("DELETE FROM draft_trackables WHERE draft_uuid = ?").run([draftUUID])
            let insert = try db.prepare("""
                INSERT OR REPLACE INTO draft_trackables (draft_uuid, trackable_code, trackable_name, action)
                VALUES (?, ?, ?, ?)
                """)
            for entry in trackables {
                try insert.run([draftUUID, entry.code, entry.name, entry.action.rawValue])
            }
        }
    }
}
