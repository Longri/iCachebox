import CacheboxCore
import CloudKit
import Foundation
import Observation

/// Keeps the user's own data the same on every device of theirs, through their private iCloud database.
///
/// `CKSyncEngine` (iOS 17) does the talking: it keeps the change tokens, retries, batches and back-off,
/// and asks us two things - "what do you want to send" and "here is what came down". Everything that
/// decides anything stays in `UserDatabase`, so what happens on a conflict is tested without a network.
///
/// The outgoing list is ours, not the engine's: `pending` in the database says what has not reached the
/// server, and the engine's own list is filled from it at every start. The engine's list lives in a blob
/// that can be lost (a new install, a reset); ours sits next to the data it talks about.
///
/// Nothing of the caches themselves goes up - no listing, no logs, no images. Only what the user said.
@MainActor
@Observable
final class CloudSync {
    enum Status: Equatable {
        case off
        case noAccount
        case starting
        case syncing
        case idle
        case failed(String)

        var text: String {
            switch self {
            case .off: "Aus"
            case .noAccount: "Nicht bei iCloud angemeldet"
            case .starting: "Wird gestartet …"
            case .syncing: "Gleicht ab …"
            case .idle: "Bereit"
            case .failed(let message): message
            }
        }
    }

    /// Defaults key, so the switch survives a restart. Not a synced setting: whether this device takes
    /// part is this device's business.
    static let enabledKey = "sync.cloud.enabled"
    private static let stateKey = "cloudState"
    private static let zoneKey = "cloudZone"

    private(set) var status: Status = .off
    private(set) var lastSync: Date?
    private(set) var pendingCount = 0
    /// Counts up whenever a run finishes something - by hand, from a push, or after starting over.
    /// The settings page flashes the status row on it, so that a button press is answered even when
    /// the status text itself ends up saying the same as before.
    private(set) var pulse = 0

    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: Self.enabledKey)
            if isEnabled { start() } else { stop() }
        }
    }

    private let defaults: UserDefaults
    private var userData: UserDatabase?
    private var engine: CKSyncEngine?

    /// `CKContainer.default()` is the container named first in the entitlement, so the name lives in
    /// exactly one place. Writing it here as well would be a second truth that can drift, and a
    /// container the entitlement does not grant fails at run time with nothing much to go on.
    ///
    /// Asked for on first use, not at startup: a build whose entitlement is missing the container
    /// would otherwise fall over as the app launches, instead of when the user reaches for the switch.
    @ObservationIgnored private lazy var container: CKContainer = given ?? .default()
    private let given: CKContainer?

    init(defaults: UserDefaults = .standard, container: CKContainer? = nil) {
        self.defaults = defaults
        given = container
        isEnabled = defaults.bool(forKey: Self.enabledKey)
    }

    /// Names the container, for the settings page and for finding one's way around a log.
    var containerName: String { container.containerIdentifier ?? "unbekannt" }

    /// Hands over the database to sync and starts if the user switched it on. Called once the lists are
    /// open, because the migration out of them must have run first - otherwise the first upload would
    /// carry only half of what the user has.
    func use(_ userData: UserDatabase?) {
        self.userData = userData
        userData?.onLocalChange = { [weak self] change in
            Task { @MainActor in self?.send(change) }
        }
        updatePendingCount()
        // Said at every launch, switch on or off: on a device that is not here, this one line
        // separates "the user has not switched it on" from "it is on but nothing happens".
        Self.log("Abgleich \(isEnabled ? "an" : "aus"), Datenbank \(userData == nil ? "fehlt" : "da"), "
                 + "\(pendingCount) offen")
        if isEnabled { start() }
    }

    // MARK: - Running

    private func start() {
        // Both reasons to stand down are silent, and both look from outside like a button that did
        // nothing: say which one it is.
        guard let userData else {
            Self.log("Start ohne Nutzerdatenbank - es gibt nichts abzugleichen")
            return
        }
        guard engine == nil else {
            Self.log("Start übersprungen, die Engine läuft schon")
            return
        }
        status = .starting
        Task {
            let available = await accountIsAvailable(container)
            Self.log("Container \(containerName), Konto \(available ? "da" : "fehlt")")
            guard available else {
                status = .noAccount
                return
            }
            guard isEnabled, self.engine == nil else { return }
            let serialization = try? Self.readState(userData)
            var configuration = CKSyncEngine.Configuration(
                database: container.privateCloudDatabase,
                stateSerialization: serialization,
                delegate: self)
            configuration.automaticallySync = true
            let engine = CKSyncEngine(configuration)
            self.engine = engine

            // The zone has to exist before anything can go into it. Asking for it again is free: the
            // engine drops a zone that is already there.
            if defaults.string(forKey: Self.zoneKey) != containerName {
                Self.log("Zone \(CloudRecord.zoneName) wird angelegt")
                engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: CloudRecord.zoneID))])
            }
            // No state kept means this device has never talked to the server, or was reset: everything
            // it holds has to go up once, not just what changed since.
            if serialization == nil {
                Self.log("kein Stand vom Server, alles wird einmal hochgeladen")
                try? userData.markEverythingPending()
            }
            queueEverythingPending()
            Self.log("bereit, \(pendingCount) offen")
            status = .idle
            pulse += 1
        }
    }

    private func stop() {
        engine = nil
        status = .off
        updatePendingCount()
    }

    /// Forgets the server side and starts over - after signing out of iCloud, or when the user asks for
    /// it. The user's own data is never touched here.
    func reset() {
        Self.log("von vorn: Serverstand wird vergessen")
        engine = nil
        defaults.removeObject(forKey: Self.zoneKey)
        do {
            try userData?.forgetCloudState()
        } catch {
            Self.log("Serverstand liess sich nicht vergessen: \(error)")
        }
        if isEnabled { start() } else { status = .off }
    }

    func syncNow() {
        guard let engine else {
            if isEnabled { start() }
            return
        }
        Task {
            status = .syncing
            Self.log("von Hand angestoßen")
            do {
                try await engine.fetchChanges()
                try await engine.sendChanges()
                // Said even when nothing came: without it a run that found nothing looks exactly
                // like a button that did nothing at all.
                Self.log("von Hand fertig")
                lastSync = Date()
                status = .idle
                pulse += 1
            } catch {
                Self.log("Abgleich fehlgeschlagen: \(error)")
                status = .failed(Self.message(for: error))
            }
            updatePendingCount()
        }
    }

    private func accountIsAvailable(_ container: CKContainer) async -> Bool {
        (try? await container.accountStatus()) == .available
    }

    // MARK: - The outgoing list

    private func send(_ change: SyncChange) {
        pendingCount += 1
        engine?.state.add(pendingRecordZoneChanges: [.saveRecord(Self.recordID(change.id))])
    }

    private func queueEverythingPending() {
        guard let userData, let engine else { return }
        let changes = (try? userData.pendingChanges()) ?? []
        guard !changes.isEmpty else { return }
        engine.state.add(pendingRecordZoneChanges: changes.map { .saveRecord(Self.recordID($0.id)) })
        pendingCount = changes.count
    }

    private func updatePendingCount() {
        pendingCount = (try? userData?.pendingCount()) ?? 0
    }

    /// A line in the console, for finding out what the engine did on a device that is not here.
    /// Record names (GC codes, waypoint UUIDs, settings keys) and counts only - never what the user
    /// wrote. Same style as the rest of the app's diagnostics.
    nonisolated static func log(_ message: String) {
        print("iCloud: \(message)")
    }

    private static func recordID(_ name: String) -> CKRecord.ID {
        CKRecord.ID(recordName: name, zoneID: CloudRecord.zoneID)
    }

    private static func message(for error: Error) -> String {
        guard let error = error as? CKError else { return error.localizedDescription }
        return switch error.code {
        case .networkUnavailable, .networkFailure: "Keine Verbindung zu iCloud"
        case .notAuthenticated: "Nicht bei iCloud angemeldet"
        case .quotaExceeded: "Der iCloud-Speicher ist voll"
        case .managedAccountRestricted: "iCloud ist für dieses Konto gesperrt"
        default: "iCloud: \(error.localizedDescription)"
        }
    }

    // MARK: - Reading and writing on the main actor, for the delegate

    fileprivate func uploads(for names: [String]) -> [String: CloudUpload] {
        guard let userData else { return [:] }
        var result: [String: CloudUpload] = [:]
        for name in names {
            if let upload = try? userData.upload(forRecordName: name) { result[name] = upload }
        }
        return result
    }

    /// Called after records from another device have been written. The database is only half the
    /// job: without this the list, the slider and the detail view keep showing what they read when
    /// they were built, and the user sees nothing arrive - which is exactly how it looked on the
    /// phone after the iPad set a favourite.
    var onRemoteChange: (() -> Void)?

    fileprivate func receive(_ changes: [CloudChange]) {
        guard let userData, !changes.isEmpty else { return }
        Self.log("empfangen: \(changes.map(\.recordName).joined(separator: ", "))")
        do {
            try userData.transaction {
                for change in changes {
                    try userData.apply(change)
                }
            }
            onRemoteChange?()
            pulse += 1
        } catch {
            Self.log("empfangenes konnte nicht geschrieben werden: \(error)")
        }
        lastSync = Date()
    }

    /// What the server took. Their outgoing entries go away, but only if nothing was written in the
    /// meantime: `clearPending` compares the stamp, so a change made while the upload was in flight
    /// stays on the list.
    fileprivate func sent(_ records: [(name: String, stamp: SyncStamp?, systemFields: Data)]) {
        guard let userData, !records.isEmpty else { return }
        Self.log("gesendet: \(records.map(\.name).joined(separator: ", "))")
        try? userData.transaction {
            for record in records {
                try userData.setSystemFields(record.systemFields, for: record.name)
                if let stamp = record.stamp {
                    try userData.clearPending(recordName: record.name, stamp: stamp)
                }
            }
        }
        updatePendingCount()
        lastSync = Date()
    }

    fileprivate func saveState(_ serialization: CKSyncEngine.State.Serialization?) {
        guard let userData else { return }
        defaults.set(containerName, forKey: Self.zoneKey)
        try? Self.writeState(serialization, into: userData)
    }

    fileprivate func note(_ status: Status) {
        self.status = status
    }

    fileprivate var database: UserDatabase? { userData }

    private static func readState(_ userData: UserDatabase) throws -> CKSyncEngine.State.Serialization? {
        guard let text = try userData.syncState(stateKey), let data = Data(base64Encoded: text) else { return nil }
        return try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: data)
    }

    private static func writeState(_ serialization: CKSyncEngine.State.Serialization?,
                                   into userData: UserDatabase) throws {
        let data = try serialization.map { try JSONEncoder().encode($0) }
        try userData.setSyncState(data?.base64EncodedString(), key: stateKey)
    }
}

// MARK: - CKSyncEngineDelegate

// The engine calls off the main actor, and `CKRecord` cannot travel between actors. Every record is
// therefore read - or built - right here, and only the Sendable models cross over.
extension CloudSync: CKSyncEngineDelegate {
    nonisolated func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        switch event {
        case .stateUpdate(let update):
            let serialization = update.stateSerialization
            await saveState(serialization)

        case .accountChange(let change):
            switch change.changeType {
            case .signIn:
                await note(.idle)
            case .signOut, .switchAccounts:
                Self.log("Konto gewechselt oder abgemeldet, Serverstand wird vergessen")
                // Another account's data must not mix with this one's, and ours must not be pushed into
                // theirs. The user's own data stays on the device, only the memory of the server goes.
                await reset()
            @unknown default:
                break
            }

        case .fetchedRecordZoneChanges(let changes):
            var incoming: [CloudChange] = []
            for modification in changes.modifications {
                if let change = CloudChange(modification.record) { incoming.append(change) }
            }
            for deletion in changes.deletions {
                incoming.append(.deleted(recordName: deletion.recordID.recordName, type: deletion.recordType))
            }
            await receive(incoming)

        case .sentDatabaseChanges(let sent):
            // The zone being put on the list is not the zone existing. Only this says the server took
            // it - without it a run that silently failed looks exactly like one that worked.
            for zone in sent.savedZones {
                Self.log("Zone \(zone.zoneID.zoneName) steht auf dem Server")
            }
            for failure in sent.failedZoneSaves {
                Self.log("Zone \(failure.zone.zoneID.zoneName) abgelehnt: "
                         + "\(failure.error.code.rawValue) \(failure.error.localizedDescription)")
            }

        case .fetchedDatabaseChanges(let changes):
            // The zone is gone - someone wiped the cloud copy. Keep what is on the device and offer it
            // all again, rather than take the wipe as "the user deleted everything".
            if !changes.deletions.isEmpty {
                Self.log("Zone auf dem Server weg, es wird von vorn begonnen")
                await reset()
            }

        case .sentRecordZoneChanges(let sent):
            var saved: [(name: String, stamp: SyncStamp?, systemFields: Data)] = []
            for record in sent.savedRecords {
                saved.append((record.recordID.recordName,
                              Self.stamp(of: record),
                              record.encodedSystemFields))
            }
            await self.sent(saved)
            await handleFailures(sent.failedRecordSaves, syncEngine: syncEngine)

        case .willSendChanges:
            await note(.syncing)

        case .didSendChanges, .didFetchChanges:
            await note(.idle)

        default:
            break
        }
    }

    nonisolated func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext,
        syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let scope = context.options.scope
        let changes = syncEngine.state.pendingRecordZoneChanges.filter { change in
            if case .saveRecord(let id) = change { return scope.contains(id) }
            return false
        }
        guard !changes.isEmpty else { return nil }
        let names = changes.compactMap { change -> String? in
            if case .saveRecord(let id) = change { return id.recordName }
            return nil
        }
        let uploads = await self.uploads(for: names)
        // Something on the list that is not in the database any more is taken off it, rather than
        // being offered for ever. Sorted out before the batch is built, because the engine fills it
        // through a plain closure that cannot change anything out here.
        var wanted: [CKSyncEngine.PendingRecordZoneChange] = []
        var gone: [CKSyncEngine.PendingRecordZoneChange] = []
        for change in changes {
            guard case .saveRecord(let id) = change else { continue }
            if uploads[id.recordName] != nil { wanted.append(change) } else { gone.append(change) }
        }
        if !gone.isEmpty {
            Self.log("nicht mehr vorhanden, wird nicht gesendet: \(gone.count)")
            await syncEngine.state.remove(pendingRecordZoneChanges: gone)
        }
        guard !wanted.isEmpty else { return nil }
        Self.log("geht hoch: \(names.prefix(10).joined(separator: ", "))"
                 + (names.count > 10 ? " … (\(names.count))" : ""))
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: wanted) { uploads[$0.recordName]?.makeRecord() }
    }

    /// A save the server refused. The one that matters is `serverRecordChanged`: another device wrote
    /// the same record first. Its version is merged in field by field - that is the whole point of the
    /// stamps - and the result goes up again, built on the server's record so the tag fits.
    private nonisolated func handleFailures(_ failures: [CKSyncEngine.Event.SentRecordZoneChanges.FailedRecordSave],
                                            syncEngine: CKSyncEngine) async {
        var merged: [CloudChange] = []
        var retry: [CKSyncEngine.PendingRecordZoneChange] = []
        var reset = false
        for failure in failures {
            switch failure.error.code {
            case .serverRecordChanged:
                Self.log("Konflikt bei \(failure.record.recordID.recordName), wird zusammengeführt")
                guard let server = failure.error.userInfo[CKRecordChangedErrorServerRecordKey] as? CKRecord,
                      let change = CloudChange(server) else { continue }
                merged.append(change)
                retry.append(.saveRecord(server.recordID))
            case .zoneNotFound, .userDeletedZone:
                Self.log("Zone fehlt beim Senden")
                reset = true
            case .unknownItem:
                break
            case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .requestRateLimited:
                retry.append(.saveRecord(failure.record.recordID))
            default:
                Self.log("abgelehnt: \(failure.record.recordID.recordName) – \(failure.error.code.rawValue) \(failure.error.localizedDescription)")
            }
        }
        if !merged.isEmpty { await receive(merged) }
        if !retry.isEmpty { syncEngine.state.add(pendingRecordZoneChanges: retry) }
        if reset { await self.reset() }
    }

    /// The newest stamp a record carries, to compare with the outgoing list.
    private nonisolated static func stamp(of record: CKRecord) -> SyncStamp? {
        if let change = CloudChange(record) {
            switch change {
            case .cache(let data, _): return data.stamp
            case .waypoint(let stored, _): return stored.stamp
            case .setting(let setting, _): return setting.stamp
            case .deleted: return nil
            }
        }
        return nil
    }
}
