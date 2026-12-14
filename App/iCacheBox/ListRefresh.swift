import CacheboxCore
import Foundation
import Observation

/// Fetches the pages of many caches of a list, one after another, and writes everything they hold into the
/// list: favourite points, state, D/T, size, owner, coordinates, description, hint, waypoints.
///
/// Not in Cachebox - there the official API fetches a whole list in batches of 50 codes. Without a key
/// there is no batch call (c:geo has none either), so one cache is one request to its own page. That is
/// slow and it is a lot of traffic for geocaching.com, so: the user starts it by hand, sees how far it has
/// got and can stop it at any moment, the requests run strictly one after the other with a short pause
/// between them, and the page is read once for everything - no second pass later for the hint or the logs.
///
/// Logs are not fetched here (that would double the requests); "Cache aktualisieren" on a single cache still
/// does that. The pictures are fetched only if the user ticks it (`includesImages`): the spoilers of the
/// listing and the images the description points at, one after another, so a tour can be read without a
/// network. Each picture is a request of its own, which is why it is off until asked for.
@MainActor
@Observable
final class ListRefresh {
    /// How far the run has got. `total` never changes while it runs.
    struct Progress: Equatable {
        var done = 0
        var total = 0
        /// The cache being fetched right now.
        var code = ""
        var name = ""
        /// Caches whose page changed something here.
        var changed = 0
        /// Caches only premium members may see.
        var premiumOnly = 0
        /// Caches whose page could not be read; the run goes on.
        var failed = 0
        /// Pictures that were fetched, and those that did not come (the run goes on).
        var images = 0
        var imagesFailed = 0
        var started = Date()

        var fraction: Double { total > 0 ? Double(done) / Double(total) : 0 }

        /// How long the rest will take, from the pace so far. Nothing before the second cache - a single
        /// one says too little.
        var remaining: TimeInterval? {
            guard done >= 2, done < total else { return nil }
            let perCache = Date().timeIntervalSince(started) / Double(done)
            return perCache * Double(total - done)
        }
    }

    private(set) var progress: Progress?
    /// Shown as a banner when the run is through.
    var summary: String?
    var errorMessage: String?
    /// The sheet with the progress bar is up.
    var isShowing = false

    /// Whether a run also fetches the pictures of every cache. Remembered, but off to begin with: a list of
    /// hundreds of caches then means thousands of requests and a lot of room on the phone.
    var includesImages: Bool = UserDefaults.standard.bool(forKey: "listRefresh.images") {
        didSet { UserDefaults.standard.set(includesImages, forKey: "listRefresh.images") }
    }

    private var task: Task<Void, Never>?

    var isRunning: Bool { task != nil }

    /// The pause between two caches. The server is asked no faster than this (connector document,
    /// section 6: "schonender Umgang mit dem Dienst").
    static let pause: Duration = .milliseconds(250)

    /// Fetches the pages of these caches, in the order given.
    func start(codes: [String], list: URL, account: GeocachingWebAccount) {
        guard task == nil, !codes.isEmpty else { return }
        summary = nil
        errorMessage = nil
        progress = Progress(total: codes.count, started: Date())
        isShowing = true
        task = Task { [weak self] in
            await self?.run(codes: codes, list: list, account: account)
            self?.task = nil
        }
    }

    /// Forgets the last run, so the dialog opens on its start screen again instead of on the result of
    /// the run before.
    func clear() {
        guard task == nil else { return }
        progress = nil
        summary = nil
        errorMessage = nil
    }

    /// Stops the run after the cache in flight. What is written stays written.
    func cancel() {
        task?.cancel()
        task = nil
    }

    private func run(codes: [String], list: URL, account: GeocachingWebAccount) async {
        var stopped: String?
        var failedInARow = 0
        let withImages = includesImages
        caches: for code in codes {
            if Task.isCancelled { break }
            progress?.code = code
            do {
                try account.check()
                let fetched = try await account.provider.fetchPage(cacheCode: code, includeSpoilers: true)
                let store = account.images
                let (written, pending) = try await Task.detached(priority: .userInitiated) {
                    () throws -> (CacheRefresh.Written, [CacheImage]) in
                    let database = try CacheDatabase(url: list, userDataURL: CacheListModel.userDataURL)
                    let written = try CacheRefresh.write(fetched.listing, overview: fetched.overview,
                                                         code: code, into: database)
                    // the spoilers of the listing and the pictures of the description are noted; their files
                    // are fetched below, and only if the user asked for them
                    for file in try database.replaceImages(fetched.spoilers, cacheCode: code, kind: .spoiler) {
                        store.delete(fileName: file, cacheCode: code)
                    }
                    for file in try database.noteDescriptionImages(cacheCode: code) {
                        store.delete(fileName: file, cacheCode: code)
                    }
                    let missing = try database.images(cacheCode: code).filter { $0.kind != .log && !$0.isDownloaded }
                    return (written, missing)
                }.value
                failedInARow = 0
                progress?.name = fetched.overview.name ?? ""
                if !written.overview.isEmpty || written.description || written.hint || written.waypoints > 0 {
                    progress?.changed += 1
                }
                if withImages {
                    for image in pending {
                        if Task.isCancelled { break }
                        do {
                            let fileName = try await CacheRefresh.fetchFile(image, account: account, store: store)
                            try await Task.detached(priority: .utility) {
                                try CacheDatabase(url: list, userDataURL: CacheListModel.userDataURL)
                                    .setImageFile(fileName, id: image.id, cacheCode: image.cacheCode)
                            }.value
                            progress?.images += 1
                        } catch {
                            // a picture that will not come must not stop the rest - unless the server says no
                            if let error = error as? GCWebError, error.isSessionExpired || error == .forbidden
                                || Self.isRateLimit(error) {
                                account.handle(error)
                                stopped = error.localizedDescription
                                break caches
                            }
                            progress?.imagesFailed += 1
                        }
                        if !Task.isCancelled { try? await Task.sleep(for: Self.pause) }
                    }
                }
            } catch let error as GCWebError where error == .premiumOnly {
                progress?.premiumOnly += 1
            } catch {
                if let error = error as? GCWebError, error.isSessionExpired || error == .forbidden
                    || Self.isRateLimit(error) {
                    account.handle(error)
                    stopped = error.localizedDescription
                    break
                }
                progress?.failed += 1
                failedInARow += 1
                // a whole list of unreadable pages means something is wrong with the session, not with
                // this one cache - better to stop than to hammer the server
                if failedInARow >= 5 {
                    stopped = "Fünf Caches hintereinander kamen nicht an: " + error.localizedDescription
                    break
                }
            }
            progress?.done += 1
            if !Task.isCancelled { try? await Task.sleep(for: Self.pause) }
        }
        finish(stopped: stopped, cancelled: Task.isCancelled)
    }

    /// 429: the run stops instead of knocking again.
    private static func isRateLimit(_ error: GCWebError) -> Bool {
        if case .rateLimited = error { true } else { false }
    }

    private func finish(stopped: String?, cancelled: Bool) {
        guard let progress else { return }
        errorMessage = stopped
        summary = Self.summary(progress, stopped: stopped != nil, cancelled: cancelled)
    }

    /// "120 von 300 Caches geladen, 14 geändert, 2 nur für Premium-Mitglieder, 1 Fehler"
    static func summary(_ progress: Progress, stopped: Bool, cancelled: Bool) -> String {
        var parts: [String] = []
        let count = progress.done
        if stopped || cancelled {
            parts.append("\(count) von \(progress.total) Caches geladen")
        } else {
            parts.append("\(count) Cache\(count == 1 ? "" : "s") geladen")
        }
        if progress.changed > 0 { parts.append("\(progress.changed) geändert") }
        if progress.premiumOnly > 0 {
            parts.append("\(progress.premiumOnly) nur für Premium-Mitglieder")
        }
        if progress.failed > 0 {
            parts.append("\(progress.failed) Fehler")
        }
        if progress.images > 0 { parts.append("\(progress.images) Bild\(progress.images == 1 ? "" : "er")") }
        if progress.imagesFailed > 0 { parts.append("\(progress.imagesFailed) Bilder nicht geladen") }
        if cancelled && !stopped { parts.append("abgebrochen") }
        return parts.joined(separator: ", ")
    }
}
