import CacheboxCore
import Foundation
import Observation

/// Fetches the logs of one cache from geocaching.com and writes them into the list, then the images.
///
/// Runs only when the user asks for it - there is no background refresh and no refresh of a whole list
/// (connector document, section 6: "Keine unbegrenzten Hintergrundabfragen").
@MainActor
@Observable
final class CacheRefresh {
    /// What one refresh brought in, for the message afterwards.
    struct Summary: Equatable {
        var logs = 0
        var newLogs = 0
        var logImages = 0
        var spoilers = 0
        /// Images the description points at (`HTMLImages`).
        var descriptionImages = 0
        var downloaded = 0
        var failedDownloads = 0
        /// What the listing added that the cache did not have before - a cache out of the search has none
        /// of it (`CacheDownloadView`).
        var description = false
        var hint = false
        var waypoints = 0
        /// What the head of the page changed about the cache itself ("Favoritenpunkte 42", "deaktiviert").
        var overview: [String] = []
        /// How many trackables lie in the cache right now. Costs one request of its own: the cache page
        /// names them only by guid, so the small JSON interface has to be asked (`GCWebTrackable`).
        var trackables = 0

        var text: String {
            var parts = ["\(logs) Log\(logs == 1 ? "" : "s") geladen"]
            if newLogs > 0 { parts.append("\(newLogs) neu") }
            var listing: [String] = []
            if description { listing.append("Beschreibung") }
            if hint { listing.append("Hinweis") }
            if waypoints > 0 { listing.append("\(waypoints) Wegpunkt\(waypoints == 1 ? "" : "e")") }
            if !listing.isEmpty { parts.append("dazu " + Self.list(listing)) }
            if !overview.isEmpty { parts.append(Self.list(overview)) }
            if trackables > 0 {
                parts.append("\(trackables) Trackable\(trackables == 1 ? "" : "s")")
            }
            let images = logImages + spoilers + descriptionImages
            if images > 0 { parts.append("\(images) Bild\(images == 1 ? "" : "er")") }
            if downloaded > 0 { parts.append("\(downloaded) heruntergeladen") }
            if failedDownloads > 0 { parts.append("\(failedDownloads) nicht geladen") }
            return parts.joined(separator: ", ")
        }

        /// "Beschreibung, Hinweis und 2 Wegpunkte"
        private static func list(_ parts: [String]) -> String {
            guard let last = parts.last, parts.count > 1 else { return parts.first ?? "" }
            return parts.dropLast().joined(separator: ", ") + " und " + last
        }
    }

    enum Phase: Equatable {
        case idle
        case logs
        case images(done: Int, total: Int)

        var text: String {
            switch self {
            case .idle: ""
            case .logs: "Listing und Logs werden geladen …"
            case .images(let done, let total): "Bild \(done + 1) von \(total) …"
            }
        }
    }

    private(set) var phase: Phase = .idle
    /// The cache a refresh is running for.
    private(set) var runningCode: String?
    /// Shown as a banner once the refresh is through.
    var message: String?
    var errorMessage: String?

    var isRunning: Bool { runningCode != nil }

    func isRunning(_ code: String) -> Bool { runningCode == code }

    /// Reads the newest logs of a cache and, if wanted, their images.
    func refresh(code: String, list: URL, account: GeocachingWebAccount,
                 take: Int = GCWebParser.logsPerRequest) async {
        guard runningCode == nil else { return }
        runningCode = code
        phase = .logs
        message = nil
        errorMessage = nil
        defer {
            runningCode = nil
            phase = .idle
        }
        do {
            try account.check()
            let fetched = try await account.provider.fetch(cacheCode: code)
            var summary = Summary(logs: fetched.logs.count, logImages: fetched.logImages.count,
                                  spoilers: fetched.spoilers.count)
            let images = account.images
            let written = try await Task.detached(priority: .userInitiated) {
                () throws -> (newLogs: Int, listing: Written, descriptionImages: Int, pending: [CacheImage]) in
                let database = try CacheDatabase(url: list, userDataURL: CacheListModel.userDataURL)
                let known = Set(try database.logs(cacheCode: code).map(\.id))
                let newLogs = fetched.logs.filter { !known.contains($0.id) }.count
                try database.mergeLogs(fetched.logs)
                let listing = try CacheRefresh.write(fetched.listing, overview: fetched.overview,
                                                     code: code, into: database)
                // images of logs that are gone, and spoilers that are not on the listing any more
                for file in try database.replaceLogImages(fetched.logImages, cacheCode: code,
                                                          logIDs: fetched.logs.map(\.id)) {
                    images.delete(fileName: file, cacheCode: code)
                }
                for file in try database.replaceImages(fetched.spoilers, cacheCode: code, kind: .spoiler) {
                    images.delete(fileName: file, cacheCode: code)
                }
                // the pictures the description points at, so that it can be read without a network
                for file in try database.noteDescriptionImages(cacheCode: code) {
                    images.delete(fileName: file, cacheCode: code)
                }
                try database.setInfo(CacheRefresh.updatedKey(code), String(Date().timeIntervalSince1970))
                let all = try database.images(cacheCode: code)
                return (newLogs, listing, all.filter { $0.kind == .description }.count,
                        all.filter { !$0.isDownloaded })
            }.value
            summary.newLogs = written.newLogs
            summary.description = written.listing.description
            summary.hint = written.listing.hint
            summary.waypoints = written.listing.waypoints
            summary.descriptionImages = written.descriptionImages
            summary.overview = written.listing.overview
            let pending = written.pending

            // what lies in the cache right now - one request, and a refusal is no reason to fail the
            // whole refresh (a basic account sees them, but the interface may still say no)
            if let found = try? await account.provider.trackables(cacheCode: code) {
                summary.trackables = found.count
                await Task.detached(priority: .utility) {
                    if let trackables = try? TrackableDatabase(url: TrackableModel.url) {
                        try? trackables.replaceCacheInventory(found, cacheCode: code)
                    }
                    if let database = try? CacheDatabase(url: list,
                                                         userDataURL: CacheListModel.userDataURL) {
                        try? database.replaceTrackables(found.map {
                            Trackable(code: $0.code, name: $0.name, cacheCode: code)
                        }, cacheCode: code)
                    }
                }.value
            }

            if account.downloadsImages, !pending.isEmpty {
                let downloads = await download(pending, account: account, list: list)
                summary.downloaded = downloads.done
                summary.failedDownloads = downloads.failed
            }
            message = summary.text
        } catch {
            account.handle(error)
            errorMessage = error.localizedDescription
        }
    }

    /// Fetches the images one after another - not in parallel, to stay gentle on the server.
    private func download(_ images: [CacheImage], account: GeocachingWebAccount,
                          list: URL) async -> (done: Int, failed: Int) {
        var done = 0
        var failed = 0
        let store = account.images
        for (index, image) in images.enumerated() {
            if Task.isCancelled { break }
            phase = .images(done: index, total: images.count)
            do {
                let fileName = try await Self.fetchFile(image, account: account, store: store)
                try await Task.detached(priority: .utility) {
                    try CacheDatabase(url: list, userDataURL: CacheListModel.userDataURL).setImageFile(fileName, id: image.id,
                                                              cacheCode: image.cacheCode)
                }.value
                done += 1
            } catch {
                // a single image that will not come must not stop the rest
                failed += 1
                if let error = error as? GCWebError, error.isSessionExpired || error == .forbidden {
                    account.handle(error)
                    break
                }
            }
        }
        return (done, failed)
    }

    /// Images out of a description come from whatever server the owner chose, so they never go through
    /// the signed-in session (it would hand the cookie of geocaching.com to a stranger): they have a
    /// client of their own with no cookie, `https` only and a size limit. Everything else lies on
    /// geocaching.com and goes through the session.
    private static let descriptionFetcher = CacheImageFetcher()

    static func fetchFile(_ image: CacheImage, account: GeocachingWebAccount,
                          store: CacheImageStore) async throws -> String {
        if image.kind == .description {
            guard let url = URL(string: image.url) else { throw GCWebError.parserChanged("Bildadresse") }
            return try store.save(try await descriptionFetcher.fetch(url), for: image)
        }
        return try await account.provider.download(image, into: store)
    }

    /// What the page added to the cache in the list.
    struct Written: Sendable {
        var description = false
        var hint = false
        var waypoints = 0
        /// Changes to the cache itself, in words ("Favoritenpunkte 42", "deaktiviert").
        var overview: [String] = []
    }

    /// Writes the head of the page (favourite points, state, D/T, …), description, hint and waypoints into
    /// the list, and says what was new.
    ///
    /// Only what the page really held is written: `Overview` carries every field as an optional and leaves
    /// out what it could not read, an empty description does not replace one that is there, and
    /// `CacheDatabase.upsert(_ waypoint:)` keeps the waypoints the user made themselves. That is why a
    /// cache that came in as a GPX file loses nothing when it is refreshed.
    nonisolated static func write(_ listing: GCWebParser.Listing, overview: GCWebParser.Overview = .init(),
                                  code: String, into database: CacheDatabase) throws -> Written {
        guard !listing.isEmpty || !overview.isEmpty, var cache = try database.cache(code: code) else {
            return Written()
        }
        var written = Written(overview: overview.changes(against: cache))
        overview.apply(to: &cache)
        if !listing.shortDescription.isEmpty {
            written.description = written.description || cache.shortDescription != listing.shortDescription
            cache.shortDescription = listing.shortDescription
            cache.shortDescriptionIsHTML = true
        }
        if !listing.longDescription.isEmpty {
            written.description = written.description || cache.longDescription != listing.longDescription
            cache.longDescription = listing.longDescription
            cache.longDescriptionIsHTML = true
        }
        if !listing.hint.isEmpty {
            written.hint = cache.hint != listing.hint
            cache.hint = listing.hint
        }
        try database.upsert(cache)
        if let note = overview.personalNote, !note.isEmpty, cache.note == note {
            // `upsert` never touches the note of a cache that is already there, so it is written here
            try database.setListingNote(note, code: code)
        }
        let known = Set(try database.waypoints(cacheCode: code).map(\.code))
        for waypoint in listing.waypoints {
            try database.upsert(waypoint)
            if !known.contains(waypoint.code) { written.waypoints += 1 }
        }
        return written
    }

    nonisolated static func updatedKey(_ code: String) -> String { "logs.updated.\(code)" }
}
