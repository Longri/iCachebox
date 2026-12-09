import Foundation

/// What the sync needs from the user database: what changed here, and how to take in what changed
/// elsewhere. No transport in here - this works the same whether the other side is CloudKit, a server
/// or a file in iCloud Drive.
extension UserDatabase {
    // MARK: - Outgoing

    /// Everything that changed on this device and has not been sent yet.
    ///
    /// This is a list of its own and not just "everything newer than the last sync": applying an
    /// incoming change writes a foreign stamp into the row, and asking the rows by stamp would send that
    /// change straight back to where it came from.
    public func pendingChanges() throws -> [SyncChange] {
        try db.prepare("SELECT entity, id, stamp FROM pending ORDER BY stamp").rows { r in
            SyncChange(entity: SyncChange.Entity(rawValue: r.string(0)) ?? .cache, id: r.string(1),
                       stamp: SyncStamp(text: r.string(2)) ?? .distantPast)
        }
    }

    public func pendingCount() throws -> Int {
        try db.prepare("SELECT COUNT(*) FROM pending").first { $0.int(0) } ?? 0
    }

    /// Takes changes off the outgoing list once the other side has them.
    ///
    /// Only if the row has not changed again in the meantime: the stamp has to be the one that was sent.
    /// Otherwise a change made while the upload was running would be lost without ever being sent.
    public func clearPending(_ changes: [SyncChange]) throws {
        guard !changes.isEmpty else { return }
        try db.transaction {
            let delete = try db.prepare("DELETE FROM pending WHERE entity = ? AND id = ? AND stamp = ?")
            for change in changes { try delete.run([change.entity.rawValue, change.id, change.stamp.text]) }
        }
    }

    /// Marks everything there is as waiting to be sent - for the first sync of a device, where the other
    /// side has nothing yet.
    public func markEverythingPending() throws {
        try db.transaction {
            for data in try allUserData() {
                guard let stamp = data.stamp else { continue }
                try db.prepare("INSERT OR REPLACE INTO pending (entity, id, stamp) VALUES ('cache', ?, ?)")
                    .run([data.code, stamp.text])
            }
            for stored in try allWaypoints(includingDeleted: true) {
                guard let uuid = stored.waypoint.uuid else { continue }
                try db.prepare("INSERT OR REPLACE INTO pending (entity, id, stamp) VALUES ('waypoint', ?, ?)")
                    .run([uuid, stored.stamp.text])
            }
            for setting in try allSettings() {
                try db.prepare("INSERT OR REPLACE INTO pending (entity, id, stamp) VALUES ('setting', ?, ?)")
                    .run([setting.key, setting.stamp.text])
            }
        }
    }

    // MARK: - Incoming

    /// Takes in a cache's user data from another device: field by field, the newer stamp wins.
    ///
    /// Nothing lands on the outgoing list here - what came in must not be sent back. The clock is told
    /// about the foreign stamp, so that the next change made here lies after it.
    public func apply(_ remote: CacheUserData) throws {
        try db.transaction {
            let merged = try userData(code: remote.code)?.merged(with: remote) ?? remote
            try write(merged)
            if let stamp = remote.stamp { clock.observe(stamp) }
        }
    }

    /// Takes in a waypoint from another device, gravestone included.
    public func apply(_ remote: StoredWaypoint) throws {
        guard let uuid = remote.waypoint.uuid else { return }
        try db.transaction {
            let merged = try waypoint(uuid: uuid)?.merged(with: remote) ?? remote
            try write(merged)
            clock.observe(remote.stamp)
            if let deleted = remote.deletedAt { clock.observe(deleted) }
        }
    }

    public func apply(_ remote: StoredSetting) throws {
        try db.transaction {
            try db.prepare("""
                INSERT INTO settings (key, value, stamp) VALUES (?, ?, ?)
                ON CONFLICT(key) DO UPDATE SET value = excluded.value, stamp = excluded.stamp
                WHERE stamp < excluded.stamp
                """).run([remote.key, remote.value, remote.stamp.text])
            clock.observe(remote.stamp)
        }
    }

    // MARK: - Writing a whole row (merge result, migration)

    /// Writes a complete user-data row as it stands, without touching the outgoing list.
    func write(_ data: CacheUserData) throws {
        try db.prepare("""
            INSERT INTO cache_user_data
                (code, note, note_stamp, found, found_stamp, favorite, favorite_stamp,
                 corrected_latitude, corrected_longitude, corrected_stamp, solution, solution_stamp)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(code) DO UPDATE SET
                note = excluded.note, note_stamp = excluded.note_stamp,
                found = excluded.found, found_stamp = excluded.found_stamp,
                favorite = excluded.favorite, favorite_stamp = excluded.favorite_stamp,
                corrected_latitude = excluded.corrected_latitude,
                corrected_longitude = excluded.corrected_longitude,
                corrected_stamp = excluded.corrected_stamp,
                solution = excluded.solution, solution_stamp = excluded.solution_stamp
            """).run([data.code,
                      data.note?.value, data.note?.stamp.text,
                      data.isFound?.value, data.isFound?.stamp.text,
                      data.isFavorite?.value, data.isFavorite?.stamp.text,
                      data.correctedCoordinate?.value?.latitude, data.correctedCoordinate?.value?.longitude,
                      data.correctedCoordinate?.stamp.text,
                      data.solution?.value, data.solution?.stamp.text])
    }

    /// Writes a complete waypoint row as it stands, without touching the outgoing list.
    func write(_ stored: StoredWaypoint) throws {
        guard let uuid = stored.waypoint.uuid else { return }
        let waypoint = stored.waypoint
        try db.prepare("""
            INSERT INTO user_waypoints
                (uuid, cache_code, code, title, comment, clue, type, latitude, longitude, is_start, stamp,
                 deleted_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(uuid) DO UPDATE SET
                cache_code = excluded.cache_code, code = excluded.code, title = excluded.title,
                comment = excluded.comment, clue = excluded.clue, type = excluded.type,
                latitude = excluded.latitude, longitude = excluded.longitude,
                is_start = excluded.is_start, stamp = excluded.stamp, deleted_at = excluded.deleted_at
            """).run([uuid, waypoint.cacheCode, waypoint.code, waypoint.title, waypoint.comment,
                      waypoint.clue, waypoint.type.rawValue, waypoint.coordinate?.latitude,
                      waypoint.coordinate?.longitude, waypoint.isStart, stored.stamp.text,
                      stored.deletedAt?.text])
    }

    // MARK: - Housekeeping

    /// Throws away the gravestones of waypoints deleted long ago.
    ///
    /// They only have to live long enough for every device to have seen them. A device that has been
    /// switched off for longer than this would bring its copy back - half a year is far past the point
    /// where that is worth worrying about, and far enough that nobody loses a deletion in practice.
    @discardableResult
    public func purgeTombstones(olderThan date: Date) throws -> Int {
        let limit = SyncStamp(millis: Int64(date.timeIntervalSince1970 * 1000), counter: 0, device: "")
        try db.prepare("""
            DELETE FROM user_waypoints WHERE deleted_at IS NOT NULL AND deleted_at < ?
              AND uuid NOT IN (SELECT id FROM pending WHERE entity = 'waypoint')
            """).run([limit.text])
        return db.changes
    }

    /// What the sync has stored about the other side (a CloudKit change token, a cursor of a server).
    public func syncState(_ key: String) throws -> String? {
        try db.prepare("SELECT value FROM sync_state WHERE key = ?").first([key]) { $0.optionalString(0) } ?? nil
    }

    public func setSyncState(_ value: String?, key: String) throws {
        if let value {
            try db.prepare("INSERT OR REPLACE INTO sync_state (key, value) VALUES (?, ?)").run([key, value])
        } else {
            try db.prepare("DELETE FROM sync_state WHERE key = ?").run([key])
        }
    }
}
