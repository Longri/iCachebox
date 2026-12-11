import CacheboxCore
import Foundation

// The pictures of a written log, from the device into the draft database and on to geocaching.com.
//
// Cachebox keeps them with the draft too and sends them over the official API. Here the files lie beside
// the drafts in `Documents/LogImages/<draft uuid>/`, and go out after the log itself (`GCWebLogImage`:
// a picture is hung on a log that already has its `GL…` code).

extension LogDraftModel {
    nonisolated static var imageStore: LogImageStore { .documents() }

    /// The pictures of one draft, in the order the user put them in.
    func images(of draftUUID: String) async -> [LogDraftImage] {
        guard !draftUUID.isEmpty else { return [] }
        return await Self.read { try $0.images(of: draftUUID) } ?? []
    }

    /// Writes a picture next to the draft and notes it in the database.
    ///
    /// The bytes are made smaller first (`LogImagePreparer`); what fails there never reaches the disk.
    @discardableResult
    func addImage(_ data: Data, to draftUUID: String, name: String = "",
                  detail: String = "") async -> LogDraftImage? {
        guard !draftUUID.isEmpty else { return nil }
        guard let prepared = LogImagePreparer.prepare(data) else {
            errorMessage = "Das Bild konnte nicht gelesen werden."
            return nil
        }
        let store = Self.imageStore
        let saved = await Self.read { database in
            let fileName = try store.save(prepared.data, for: draftUUID, ending: prepared.ending)
            return try database.save(LogDraftImage(draftUUID: draftUUID, fileName: fileName, name: name,
                                                   detail: detail))
        }
        if saved != nil { countImages(of: draftUUID, by: 1) }
        return saved
    }

    /// Keeps the badge of the draft list right away: it is read with the list, and nothing reads the list
    /// again while the editor is open.
    private func countImages(of draftUUID: String, by step: Int) {
        setImageCount(max(0, (imageCounts[draftUUID] ?? 0) + step), of: draftUUID)
    }

    /// Keeps a changed title or text.
    func saveImage(_ image: LogDraftImage) async {
        await Self.read { try $0.save(image) }
    }

    func reorderImages(_ images: [LogDraftImage]) async {
        await Self.read { try $0.reorderImages(images) }
    }

    /// Takes a picture off a draft: the row, the file, and - if it is already on geocaching.com and the
    /// user is signed in - the picture there too.
    func removeImage(_ image: LogDraftImage, logReference: String = "",
                     account: GeocachingWebAccount? = nil) async {
        if image.isUploaded, logReference.hasPrefix("GL"), let account, account.isSignedIn {
            do {
                try await account.provider.deleteImage(guid: image.guid, from: logReference)
            } catch {
                // The picture stays on geocaching.com; saying so is better than quietly dropping the row
                // here and leaving the user to wonder why the log still shows it.
                account.handle(error)
                errorMessage = "Das Bild wurde hier entfernt, auf geocaching.com aber nicht: "
                    + error.localizedDescription
            }
        }
        let store = Self.imageStore
        await Self.read { database in
            store.delete(image)
            try database.deleteImage(id: image.id)
        }
        countImages(of: image.draftUUID, by: -1)
    }

    /// Forgets that the pictures of a draft are on geocaching.com. Called after the log there was
    /// deleted: its pictures went with it, so they have to go out again next time.
    func forgetUploadedImages(of draft: LogDraft) async {
        guard !draft.uuid.isEmpty else { return }
        await Self.read { database in
            for image in try database.images(of: draft.uuid) where image.isUploaded {
                var back = image
                back.guid = ""
                back.url = ""
                try database.save(back)
            }
        }
    }

    /// Throws away the picture folders of drafts that are gone. Runs once at start, like the other
    /// tidying-up: a deleted draft leaves a gravestone but no reason to keep its photos.
    func purgeImageFolders() async {
        let store = Self.imageStore
        await Self.read { database in
            store.purge(keeping: try database.allDraftUUIDs())
        }
    }

    // MARK: - Sending them

    /// Hangs the waiting pictures of a draft on the log that was just posted.
    ///
    /// Answers with how many went out. A picture that is refused does not take the log with it - the log
    /// is already there, and losing it over a photo would be the worse trade; what went wrong is collected
    /// and shown afterwards.
    func uploadImages(of draft: LogDraft, account: GeocachingWebAccount) async -> (sent: Int, failed: [String]) {
        guard draft.logReference.hasPrefix("GL"), !draft.uuid.isEmpty else { return (0, []) }
        let waiting = await images(of: draft.uuid).filter { !$0.isUploaded }
        guard !waiting.isEmpty else { return (0, []) }
        let store = Self.imageStore
        var sent = 0
        var failed: [String] = []
        for (index, image) in waiting.enumerated() {
            if cancelled { break }
            setProgress(UploadProgress(done: index, total: waiting.count,
                                       cacheName: draft.cacheName.isEmpty ? draft.cacheCode : draft.cacheName,
                                       detail: "Bild \(index + 1) von \(waiting.count)"))
            do {
                let bytes = try store.data(of: image)
                let uploaded = try await account.provider.uploadImage(
                    bytes, fileName: image.fileName, name: image.name, description: image.detail,
                    to: draft.logReference)
                await Self.read { try $0.setUploaded(imageID: image.id, guid: uploaded.guid,
                                                     url: uploaded.url) }
                sent += 1
            } catch {
                failed.append(error.localizedDescription)
                account.handle(error)
                if let error = error as? GCWebError, Self.stopsTheRun(error) { break }
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return (sent, failed)
    }

    /// The pictures that went out, as entries for the cache's own image list, so that the log shows them
    /// right away without a round trip to geocaching.com. The file is copied into the cache's image folder,
    /// so it is there offline too.
    nonisolated static func cacheImages(for draft: LogDraft, images: [LogDraftImage]) -> [CacheImage] {
        let store = imageStore
        let cacheStore = CacheImageStore.documents()
        var out: [CacheImage] = []
        for (index, image) in images.enumerated() where image.isUploaded {
            var entry = CacheImage(id: image.guid, cacheCode: draft.cacheCode, logID: draft.logReference,
                                   kind: .log, url: image.url, title: image.name, detail: image.detail,
                                   sortIndex: index)
            if let bytes = try? store.data(of: image),
               let fileName = try? cacheStore.save(bytes, for: entry) {
                entry.fileName = fileName
            }
            out.append(entry)
        }
        return out
    }
}
