import CacheboxCore
import Foundation
import Observation

/// The trackables: the user's own inventory, what has been looked up, and the logs written on them
/// (Cachebox `TrackableListView`, `TB_Details`, `TB_Log`).
///
/// They live in `Documents/Trackables.db3`, their own file next to the lists and the drafts - a trackable
/// belongs to no list, and the user's inventory to none at all. Database work runs off the main actor
/// with its own connection, as everywhere else in this app.
@MainActor
@Observable
final class TrackableModel {
    nonisolated static let url = URL.documentsDirectory.appending(path: "Trackables.db3")

    /// The user's own inventory, by name.
    private(set) var inventory: [Trackable] = []
    /// How many drafts are waiting on each trackable, by code.
    private(set) var pendingDrafts: [String: Int] = [:]
    private(set) var isLoading = false
    /// What is going on right now, shown as a banner ("3 von 8 geloggt").
    private(set) var progress: String?
    var message: String?
    var errorMessage: String?
    /// Goes up whenever something about a trackable changed, so open views read again.
    private(set) var revision = 0

    /// The trackable the detail sheet is showing, if any.
    var shown: Trackable?
    /// The log the editor is writing, if any.
    var editing: TrackableLogDraft?
    /// The search sheet is open (Cachebox `searchTB`).
    var isSearching = false

    @ObservationIgnored private var cancelRun = false

    var isBusy: Bool { progress != nil }

    // MARK: - Database off the main actor

    @discardableResult
    nonisolated static func read<T: Sendable>(_ body: @Sendable @escaping (TrackableDatabase) throws -> T)
        async -> T? {
        await Task.detached(priority: .userInitiated) { () -> T? in
            guard let database = try? TrackableDatabase(url: Self.url) else { return nil }
            return try? body(database)
        }.value
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        inventory = await Self.read { try $0.inventory() } ?? []
        pendingDrafts = await LogDraftModel.read { database in
            Dictionary(grouping: try database.pendingTrackableDrafts(), by: \.trackableCode)
                .mapValues(\.count)
        } ?? [:]
        revision += 1
    }

    /// Everything one trackable knows, for the detail view.
    func details(of code: String) async -> (trackable: Trackable?, logs: [TrackableLog],
                                            drafts: [TrackableLogDraft]) {
        let stored = await Self.read { database in
            (try database.trackable(code: code), try database.logs(trackableCode: code))
        }
        let drafts = await LogDraftModel.read { try $0.trackableDrafts(trackableCode: code) } ?? []
        return (stored?.0 ?? nil, stored?.1 ?? [], drafts)
    }

    func trackables(ofCache code: String) async -> [Trackable] {
        await Self.read { try $0.trackables(cacheCode: code) } ?? []
    }

    /// Keeps the number under the tag that the user typed in.
    func setTrackingCode(_ code: String, of trackableCode: String) async {
        await Self.read { try $0.setTrackingCode(code, for: trackableCode) }
        await load()
    }

    func forget(_ trackable: Trackable) async {
        await Self.read { try $0.delete(code: trackable.code) }
        await load()
    }

    // MARK: - From geocaching.com

    /// Fetches the user's own inventory (Cachebox `refreshTbList`).
    func refreshInventory(account: GeocachingWebAccount) async {
        guard !isBusy else { return }
        progress = "Inventar wird geholt …"
        defer { progress = nil }
        message = nil
        errorMessage = nil
        do {
            try account.check()
            let found = try await account.provider.inventory()
            await Self.read { try $0.replaceInventory(found) }
            await load()
            message = found.isEmpty ? "Keine Trackables im Inventar."
                : "\(found.count) \(found.count == 1 ? "Trackable" : "Trackables") im Inventar."
        } catch {
            account.handle(error)
            errorMessage = error.localizedDescription
        }
    }

    /// Reads one trackable's page with its logs and keeps it (Cachebox `searchTB` and `TB_Details`).
    ///
    /// `tracker` may be the public `TB…` or the secret number under the tag.
    @discardableResult
    func lookUp(_ tracker: String, account: GeocachingWebAccount) async -> Trackable? {
        guard !isBusy else { return nil }
        progress = "\(tracker.uppercased()) wird geholt …"
        defer { progress = nil }
        message = nil
        errorMessage = nil
        do {
            try account.check()
            let found = try await account.provider.trackable(tracker: tracker)
            await Self.read { database in
                try database.upsert(found.trackable)
                try database.replaceLogs(found.logs, trackableCode: found.trackable.code)
            }
            await load()
            message = "\(found.trackable.name) geladen, \(found.logs.count) Logs."
            return found.trackable
        } catch {
            account.handle(error)
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// What lies in one cache right now. Quiet: no banner, no error - it hangs off opening a cache.
    @discardableResult
    func refreshCacheInventory(cacheCode: String, account: GeocachingWebAccount) async -> Int {
        guard account.isEnabled, account.isSignedIn else { return 0 }
        do {
            let found = try await account.provider.trackables(cacheCode: cacheCode)
            await Self.read { try $0.replaceCacheInventory(found, cacheCode: cacheCode) }
            revision += 1
            return found.count
        } catch {
            return 0
        }
    }

    // MARK: - Writing logs

    /// Saves a log as a draft (Cachebox: "Nur Entwurf").
    @discardableResult
    func save(_ draft: TrackableLogDraft) async -> TrackableLogDraft? {
        let saved = await LogDraftModel.read { try $0.save(draft) }
        await load()
        return saved
    }

    func delete(_ draft: TrackableLogDraft) async {
        await LogDraftModel.read { try $0.deleteTrackableDraft(id: draft.id) }
        await load()
    }

    func setUploaded(_ uploaded: Bool, draft: TrackableLogDraft) async {
        await LogDraftModel.read { try $0.setTrackableUploaded(uploaded, id: draft.id) }
        await load()
    }

    /// Saves a log and sends it right away (Cachebox: "Direkt loggen").
    @discardableResult
    func upload(_ draft: TrackableLogDraft, account: GeocachingWebAccount) async -> Bool {
        guard !isBusy else { return false }
        if let missing = draft.missing {
            errorMessage = missing
            return false
        }
        progress = "\(draft.trackableCode) wird geloggt …"
        defer { progress = nil }
        message = nil
        errorMessage = nil
        do {
            try account.check()
            let saved = await LogDraftModel.read { try $0.save(draft) } ?? draft
            let posted = try await account.provider.upload(saved)
            await LogDraftModel.read {
                try $0.setTrackableUploaded(true, id: posted.id, reference: posted.logReference)
            }
            // what the log did to the trackable: after a drop or a retrieve the inventory has changed
            if [.dropped, .retrieved, .grabbed].contains(draft.type) {
                _ = try? await refreshAfterMove(account: account)
            }
            await load()
            message = "„\(draft.type.label)“ für \(draft.trackableCode) hochgeladen."
            return true
        } catch {
            account.handle(error)
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// Writes the same log on several trackables at once (Cachebox `logTBs`, menu "Alle: Notiz",
    /// "Alle: Besucht", "Alle: Abgelegt").
    ///
    /// Strictly one after the other with a short pause, like every other run of this app over the
    /// website. A refusal stops nothing: the next trackable still gets its log, and the summary says
    /// how many did not make it.
    func logAll(_ trackables: [Trackable], type: TrackableLogType, text: String, cacheCode: String,
                cacheName: String, account: GeocachingWebAccount) async {
        guard !isBusy, !trackables.isEmpty else { return }
        cancelRun = false
        message = nil
        errorMessage = nil
        var done = 0
        var failed: [String] = []
        defer { progress = nil }
        do {
            try account.check()
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        for (index, trackable) in trackables.enumerated() {
            if cancelRun { break }
            progress = "\(index + 1) von \(trackables.count): \(trackable.name)"
            let draft = TrackableLogDraft(trackableCode: trackable.code, trackableName: trackable.name,
                                          iconURL: trackable.iconURL,
                                          trackingCode: trackable.trackingCode, type: type,
                                          date: Date(), text: text, cacheCode: cacheCode,
                                          cacheName: cacheName)
            do {
                let saved = await LogDraftModel.read { try $0.save(draft) } ?? draft
                let posted = try await account.provider.upload(saved)
                await LogDraftModel.read {
                    try $0.setTrackableUploaded(true, id: posted.id, reference: posted.logReference)
                }
                done += 1
            } catch {
                failed.append(trackable.code)
                if let web = error as? GCWebError, web.isSessionExpired || web == .forbidden {
                    account.handle(error)
                    break
                }
            }
            if index + 1 < trackables.count { try? await Task.sleep(for: .milliseconds(250)) }
        }
        if type == .dropped { _ = try? await refreshAfterMove(account: account) }
        await load()
        var text = "\(done) von \(trackables.count) geloggt"
        if !failed.isEmpty { text += ", \(failed.count) nicht: \(failed.joined(separator: ", "))" }
        if cancelRun { text += ", abgebrochen" }
        message = text + "."
    }

    func cancel() { cancelRun = true }

    /// Sends every waiting trackable draft (Cachebox uploads drafts in one go).
    func uploadPending(account: GeocachingWebAccount) async {
        guard !isBusy else { return }
        let waiting = await LogDraftModel.read { try $0.pendingTrackableDrafts() } ?? []
        guard !waiting.isEmpty else { return }
        cancelRun = false
        message = nil
        errorMessage = nil
        var done = 0
        var failed = 0
        defer { progress = nil }
        for (index, draft) in waiting.enumerated() {
            if cancelRun { break }
            progress = "\(index + 1) von \(waiting.count): \(draft.trackableCode)"
            do {
                try account.check()
                let posted = try await account.provider.upload(draft)
                await LogDraftModel.read {
                    try $0.setTrackableUploaded(true, id: posted.id, reference: posted.logReference)
                }
                done += 1
            } catch {
                failed += 1
                if let web = error as? GCWebError, web.isSessionExpired || web == .forbidden {
                    account.handle(error)
                    break
                }
            }
            if index + 1 < waiting.count { try? await Task.sleep(for: .milliseconds(250)) }
        }
        await load()
        message = "\(done) von \(waiting.count) hochgeladen" + (failed > 0 ? ", \(failed) nicht." : ".")
    }

    /// Takes a posted log off geocaching.com again and puts its draft back on the waiting list.
    func deletePosted(_ draft: TrackableLogDraft, account: GeocachingWebAccount) async {
        guard !isBusy, draft.logReference.hasPrefix("TL") else { return }
        progress = "Log wird gelöscht …"
        defer { progress = nil }
        message = nil
        errorMessage = nil
        do {
            try account.check()
            try await account.provider.deleteTrackableLog(draft.logReference)
            var waiting = draft
            waiting.isUploaded = false
            waiting.uploadedAt = nil
            waiting.logReference = ""
            let back = waiting
            await LogDraftModel.read { try $0.save(back) }
            await load()
            message = "Das Log wurde auf geocaching.com gelöscht."
        } catch {
            account.handle(error)
            errorMessage = error.localizedDescription
        }
    }

    /// After a drop, a retrieve or a grab the inventory is a different one - so it is read again.
    private func refreshAfterMove(account: GeocachingWebAccount) async throws {
        let found = try await account.provider.inventory()
        await Self.read { try $0.replaceInventory(found) }
    }
}
