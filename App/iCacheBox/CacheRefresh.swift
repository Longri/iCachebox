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
        var downloaded = 0
        var failedDownloads = 0

        var text: String {
            var parts = ["\(logs) Log\(logs == 1 ? "" : "s") geladen"]
            if newLogs > 0 { parts.append("\(newLogs) neu") }
            let images = logImages + spoilers
            if images > 0 { parts.append("\(images) Bild\(images == 1 ? "" : "er")") }
            if downloaded > 0 { parts.append("\(downloaded) heruntergeladen") }
            if failedDownloads > 0 { parts.append("\(failedDownloads) nicht geladen") }
            return parts.joined(separator: ", ")
        }
    }

    enum Phase: Equatable {
        case idle
        case logs
        case images(done: Int, total: Int)

        var text: String {
            switch self {
            case .idle: ""
            case .logs: "Logs werden geladen …"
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
                () throws -> (newLogs: Int, pending: [CacheImage]) in
                let database = try CacheDatabase(url: list)
                let known = Set(try database.logs(cacheCode: code).map(\.id))
                let newLogs = fetched.logs.filter { !known.contains($0.id) }.count
                try database.mergeLogs(fetched.logs)
                // images of logs that are gone, and spoilers that are not on the listing any more
                for file in try database.replaceLogImages(fetched.logImages, cacheCode: code,
                                                          logIDs: fetched.logs.map(\.id)) {
                    images.delete(fileName: file, cacheCode: code)
                }
                for file in try database.replaceImages(fetched.spoilers, cacheCode: code, kind: .spoiler) {
                    images.delete(fileName: file, cacheCode: code)
                }
                try database.setInfo(CacheRefresh.updatedKey(code), String(Date().timeIntervalSince1970))
                return (newLogs, try database.images(cacheCode: code).filter { !$0.isDownloaded })
            }.value
            summary.newLogs = written.newLogs
            let pending = written.pending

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
                let fileName = try await account.provider.download(image, into: store)
                try await Task.detached(priority: .utility) {
                    try CacheDatabase(url: list).setImageFile(fileName, id: image.id,
                                                              cacheCode: image.cacheCode)
                }.value
                done += 1
            } catch {
                // a single image that will not come must not stop the rest
                failed += 1
                if let error = error as? GCWebError, error == .sessionExpired || error == .forbidden {
                    account.handle(error)
                    break
                }
            }
        }
        return (done, failed)
    }

    nonisolated static func updatedKey(_ code: String) -> String { "logs.updated.\(code)" }
}
