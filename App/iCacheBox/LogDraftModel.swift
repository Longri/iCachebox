import CacheboxCore
import Foundation
import Observation

/// The logs the user wrote and what happens to them (Cachebox `DraftsView`, `Drafts`, `UploadDraftsOrLogs`).
///
/// The drafts live in one SQLite file of their own, `Documents/Drafts.db3`, not in a cache list: a log has to
/// outlive the list its cache came from, and in one day a user logs caches out of several lists. Database
/// work runs off the main actor with its own connection, as everywhere else in this app.
@MainActor
@Observable
final class LogDraftModel {
    nonisolated static let url = URL.documentsDirectory.appending(path: "Drafts.db3")

    /// All drafts, newest first.
    private(set) var drafts: [LogDraft] = []
    /// How many pictures each draft has, by draft uuid - read once with the list, not row by row.
    private(set) var imageCounts: [String: Int] = [:]
    private(set) var isLoading = false
    /// The upload that is running (Cachebox shows a `ProgressDialog` with the cache name).
    private(set) var upload: UploadProgress?
    /// Shown as a banner over the view once something is through.
    var message: String?
    var errorMessage: String?

    /// How many caches the user has found (Cachebox setting `foundOffset`): the next find log says this plus one.
    var foundCount: Int {
        didSet { UserDefaults.standard.set(foundCount, forKey: Key.foundCount) }
    }

    private enum Key {
        static let foundCount = "drafts.foundCount"
    }

    struct UploadProgress: Equatable {
        var done: Int
        var total: Int
        var cacheName: String
        /// What is going on right now, when it is not simply the next log ("Bild 2 von 3").
        var detail: String = ""
        var isCancelled = false

        var text: String {
            detail.isEmpty ? "\(done + 1) von \(total): \(cacheName)" : "\(cacheName): \(detail)"
        }
    }

    @ObservationIgnored private var cancelUpload = false

    /// Whether the user has asked the run to stop (the picture upload asks between pictures).
    var cancelled: Bool { cancelUpload }

    /// What the progress row shows. The picture upload lives in `LogDraftImages.swift` and reports here.
    func setProgress(_ progress: UploadProgress?) { upload = progress }

    /// Sets the picture count of one draft (the list reads them all at once; the editor keeps the badge of
    /// the draft it is working on right).
    func setImageCount(_ count: Int, of draftUUID: String) {
        if count > 0 { imageCounts[draftUUID] = count } else { imageCounts.removeValue(forKey: draftUUID) }
    }

    init() {
        foundCount = UserDefaults.standard.integer(forKey: Key.foundCount)
    }

    var pendingCount: Int { drafts.filter(\.isPending).count }
    var isUploading: Bool { upload != nil }

    // MARK: - Reading and writing

    func load() async {
        isLoading = true
        defer { isLoading = false }
        drafts = await Self.read { try $0.drafts() } ?? []
        imageCounts = await Self.read { try $0.imageCounts() } ?? [:]
    }

    /// Runs `body` on a draft database of its own, off the main actor.
    @discardableResult
    nonisolated static func read<T: Sendable>(_ body: @Sendable @escaping (DraftDatabase) throws -> T)
        async -> T? {
        await Task.detached(priority: .userInitiated) { () -> T? in
            guard let database = try? DraftDatabase(url: Self.url) else { return nil }
            return try? body(database)
        }.value
    }

    /// Writes a draft and reloads the list.
    @discardableResult
    func save(_ draft: LogDraft) async -> LogDraft? {
        let saved = await Self.read { try $0.save(draft) }
        await load()
        return saved
    }

    func delete(_ draft: LogDraft) async {
        await Self.read { try $0.delete(id: draft.id) }
        await load()
    }

    func deleteAll() async {
        await Self.read { try $0.deleteAll() }
        await load()
    }

    func setUploaded(_ uploaded: Bool, draft: LogDraft) async {
        await Self.read { try $0.setUploaded(uploaded, id: draft.id) }
        await load()
    }

    func setAllUploaded(_ uploaded: Bool) async {
        await Self.read { try $0.setAllUploaded(uploaded) }
        await load()
    }

    /// Throws away the waiting drafts of a cache that contradict a new one (Cachebox deletes the old find
    /// when a DNF is written and the other way round).
    func deletePending(cacheCode: String, types: [LogType]) async {
        await Self.read { try $0.deletePending(cacheCode: cacheCode, types: types) }
    }

    /// Writes the waiting drafts as a field-note file and answers with it (Cachebox `createGeoCacheVisits`).
    func writeFieldNotes() async -> URL? {
        let file = URL.documentsDirectory.appending(path: "geocache_visits.txt")
        let written = await Self.read { try $0.writeFieldNotes(to: file) }
        guard let written, written > 0 else { return nil }
        return file
    }

    // MARK: - Upload

    /// Posts one draft to geocaching.com. Answers with the log it became, or `nil` if it did not go.
    @discardableResult
    func upload(_ draft: LogDraft, account: GeocachingWebAccount) async -> LogDraft? {
        guard upload == nil else { return nil }
        upload = UploadProgress(done: 0, total: 1, cacheName: draft.cacheName)
        defer { upload = nil }
        message = nil
        errorMessage = nil
        do {
            let posted = try await post(draft, account: account)
            message = "Log für \(draft.cacheCode) hochgeladen." + Self.imageNote(lastImageResult)
            if !lastImageResult.failed.isEmpty {
                errorMessage = lastImageResult.failed.joined(separator: "\n")
            }
            await load()
            return posted
        } catch {
            account.handle(error)
            errorMessage = error.localizedDescription
            await load()
            return nil
        }
    }

    /// Posts every waiting draft, one after another (Cachebox `UploadDraftsOrLogs.upload`): the first error
    /// does not stop the run, but an expired session or a rate limit does - the rest would only fail too.
    func uploadAll(account: GeocachingWebAccount) async -> [LogDraft] {
        guard upload == nil else { return [] }
        let waiting = drafts.filter(\.isPending).reversed().map { $0 }   // oldest first, as Cachebox does
        guard !waiting.isEmpty else { return [] }
        message = nil
        errorMessage = nil
        cancelUpload = false
        var posted: [LogDraft] = []
        var failed: [String] = []
        var pictures = 0
        for (index, draft) in waiting.enumerated() {
            if cancelUpload { break }
            upload = UploadProgress(done: index, total: waiting.count, cacheName: draft.cacheName)
            do {
                posted.append(try await post(draft, account: account))
                pictures += lastImageResult.sent
                failed += lastImageResult.failed.map { "\(draft.cacheCode) (Bild): \($0)" }
            } catch {
                failed.append("\(draft.cacheCode): \(error.localizedDescription)")
                account.handle(error)
                if let error = error as? GCWebError, Self.stopsTheRun(error) { break }
            }
            // a short breath between the requests, as everywhere else in this app
            try? await Task.sleep(for: .milliseconds(250))
        }
        upload = nil
        var parts: [String] = []
        if !posted.isEmpty { parts.append("\(posted.count) Log\(posted.count == 1 ? "" : "s") hochgeladen") }
        if pictures > 0 { parts.append("\(pictures) Bild\(pictures == 1 ? "" : "er")") }
        if !failed.isEmpty { parts.append("\(failed.count) nicht angenommen") }
        if cancelUpload { parts.append("abgebrochen") }
        // Nothing got through: the red banner says what went wrong, a green one beside it would only confuse.
        message = posted.isEmpty ? nil : parts.joined(separator: ", ")
        errorMessage = failed.isEmpty ? nil : failed.joined(separator: "\n")
        await load()
        return posted
    }

    func cancel() {
        cancelUpload = true
        upload?.isCancelled = true
    }

    /// Whether the rest of the run would fail too.
    static func stopsTheRun(_ error: GCWebError) -> Bool {
        if error.isSessionExpired { return true }
        switch error {
        case .forbidden, .notEnabled, .notSignedIn, .rateLimited: return true
        default: return false
        }
    }

    /// Posts one draft and writes the result: the draft is marked as uploaded, and the log itself goes into
    /// the cache list, so that it stands in the logs of the cache right away (Cachebox writes the returned
    /// log entry into its database too).
    private func post(_ draft: LogDraft, account: GeocachingWebAccount) async throws -> LogDraft {
        try account.check()
        // Changing a posted log writes the picture list as it comes, so the ones that are already on the
        // log have to be named again - leaving them out would take them off.
        let known = draft.logReference.hasPrefix("GL")
            ? await images(of: draft.uuid).filter(\.isUploaded).map(\.guid) : []
        // the trackables of the inventory the user chose in the editor; they ride along with the log
        // itself, so they cost no request of their own (Cachebox `EditDraft`)
        let uuid = draft.uuid
        let chosen = await Self.read { try $0.draftTrackables(of: uuid) } ?? []
        let uploaded = try await account.provider.upload(draft, isPremiumMember: account.isPremiumMember,
                                                         imageGUIDs: known,
                                                         trackableActions: chosen.map {
                                                             GCWebLog.TrackableAction(code: $0.code,
                                                                                      type: $0.action)
                                                         })
        let finder = account.username ?? ""
        let foundNumber = draft.foundNumber
        await Self.read { try $0.setUploaded(true, id: uploaded.id, reference: uploaded.logReference) }
        // The pictures only now: they are hung on the log's own code, which did not exist a moment ago.
        let pictures = await uploadImages(of: uploaded, account: account)
        lastImageResult = pictures
        let images = Self.cacheImages(for: uploaded, images: await images(of: uploaded.uuid))
        if let list = listURL(of: draft) {
            let log = CacheLog(id: uploaded.logReference, cacheCode: uploaded.cacheCode, date: uploaded.date,
                               type: uploaded.type, finder: finder, text: uploaded.text,
                               findCount: foundNumber > 0 ? foundNumber : nil,
                               usedFavoritePoint: uploaded.usedFavoritePoint)
            await Task.detached(priority: .utility) {
                guard let database = try? CacheDatabase(url: list, userDataURL: CacheListModel.userDataURL) else { return }
                try? database.mergeLogs([log])
                for image in images { try? database.upsert(image) }
            }.value
        }
        return uploaded
    }

    /// What the pictures of the last posted log did, so the banner can say it.
    @ObservationIgnored private(set) var lastImageResult: (sent: Int, failed: [String]) = (0, [])

    /// What the banner adds about the pictures of one log.
    static func imageNote(_ result: (sent: Int, failed: [String])) -> String {
        guard result.sent > 0 || !result.failed.isEmpty else { return "" }
        var parts: [String] = []
        if result.sent > 0 { parts.append("\(result.sent) Bild\(result.sent == 1 ? "" : "er")") }
        if !result.failed.isEmpty {
            parts.append("\(result.failed.count) Bild\(result.failed.count == 1 ? "" : "er") nicht")
        }
        return " (" + parts.joined(separator: ", ") + ")"
    }

    /// The list file the draft's cache was in, if it is still there.
    /// Takes a log that was deleted on geocaching.com out of the list as well, with its pictures, so that
    /// the cache does not go on showing a log that is not there any more.
    func removeFromList(_ draft: LogDraft) async {
        guard let list = listURL(of: draft), !draft.logReference.isEmpty else { return }
        let code = draft.cacheCode
        let reference = draft.logReference
        await Task.detached(priority: .utility) {
            guard let database = try? CacheDatabase(url: list, userDataURL: CacheListModel.userDataURL),
                  let files = try? database.deleteLog(id: reference, cacheCode: code) else { return }
            let store = CacheImageStore.documents()
            for file in files { store.delete(fileName: file, cacheCode: code) }
        }.value
    }

    func listURL(of draft: LogDraft) -> URL? {
        guard !draft.listName.isEmpty else { return nil }
        let url = CacheListStore(folder: CacheListModel.folder).url(of: draft.listName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}
