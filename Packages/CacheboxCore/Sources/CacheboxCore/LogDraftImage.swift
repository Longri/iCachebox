import Foundation

// A picture the user wants to hang on a log.
//
// Cachebox knows these as the images of a draft (`Draft.addImage`, `EditDraft` with its camera button) and
// sends them with the log over the official API (`GroundspeakAPI.uploadImage`, `POST /v1/geocachelogs/<ref>/images`
// with the bytes base64-encoded in the JSON). Without a key that way is shut, so the picture goes the way
// the website's own log page sends it - see `GCWebLogImage`.
//
// The file itself stays on the device, under `Documents/LogImages/<draft uuid>/`. It is not part of the
// iCloud sync: the sync carries what the user *said* (notes, finds, own waypoints), and a photo of a
// logbook page is neither small nor worth the quota. Once the log is posted, geocaching.com holds the
// picture anyway and `url` says where.

/// One picture that belongs to a written log (Cachebox: an image of a draft).
public struct LogDraftImage: Identifiable, Hashable, Codable, Sendable {
    /// Row id in the draft database; 0 while it has not been saved yet.
    public var id: Int64
    /// The draft this picture hangs on - by its uuid, not its row id, so that it survives a reimport.
    public var draftUUID: String
    /// Name of the file below `Documents/LogImages/<draftUUID>/`.
    public var fileName: String
    /// The title geocaching.com shows under the picture.
    public var name: String
    /// The longer text below it.
    public var detail: String
    /// What geocaching.com called the picture once it was taken - the `guid` of the upload answer.
    /// Empty while the picture has not gone out.
    public var guid: String
    /// Where the picture lies on geocaching.com, once it is there (`https://img.geocaching.com/<guid>.jpg`).
    public var url: String
    /// The order the user put them in.
    public var sortIndex: Int

    public init(id: Int64 = 0, draftUUID: String, fileName: String, name: String = "", detail: String = "",
                guid: String = "", url: String = "", sortIndex: Int = 0) {
        self.id = id
        self.draftUUID = draftUUID
        self.fileName = fileName
        self.name = name
        self.detail = detail
        self.guid = guid
        self.url = url
        self.sortIndex = sortIndex
    }

    /// `true` once geocaching.com has the picture.
    public var isUploaded: Bool { !guid.isEmpty }

    /// Whether the title or the text has to go out separately (the upload itself takes neither).
    public var hasCaption: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Where the pictures of the written logs lie: one folder per draft below `Documents/LogImages`.
///
/// Built like `CacheImageStore`, but the other way round: that one keeps what was downloaded, this one what
/// the user made. The name of a file is never taken from outside - it is made here.
public struct LogImageStore: Sendable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    /// The usual place: `Documents/LogImages`.
    public static func documents() -> LogImageStore {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return LogImageStore(root: documents.appending(path: "LogImages"))
    }

    public func folder(for draftUUID: String) -> URL {
        root.appending(path: safe(draftUUID))
    }

    public func fileURL(_ image: LogDraftImage) -> URL {
        folder(for: image.draftUUID).appending(path: safeFile(image.fileName))
    }

    public func exists(_ image: LogDraftImage) -> Bool {
        FileManager.default.fileExists(atPath: fileURL(image).path)
    }

    public func data(of image: LogDraftImage) throws -> Data {
        try Data(contentsOf: fileURL(image))
    }

    /// Writes a picture and answers with its file name for the database.
    ///
    /// The name is a fresh uuid, not anything the picture brought with it: a name out of the photo library
    /// has no business in a file path, and two pictures taken in the same second must not collide.
    @discardableResult
    public func save(_ data: Data, for draftUUID: String, ending: String = "jpg") throws -> String {
        let folder = folder(for: draftUUID)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "\(UUID().uuidString.lowercased()).\(safe(ending))"
        try data.write(to: folder.appending(path: name), options: .atomic)
        return name
    }

    public func delete(_ image: LogDraftImage) {
        try? FileManager.default.removeItem(at: fileURL(image))
    }

    public func deleteAll(draftUUID: String) {
        try? FileManager.default.removeItem(at: folder(for: draftUUID))
    }

    /// How much room the log pictures take, in bytes.
    public func sizeOnDisk() -> Int64 {
        guard let walker = FileManager.default.enumerator(at: root,
                                                          includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in walker {
            total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    /// Throws away the folders of drafts that are gone (called after a draft is deleted for good).
    public func purge(keeping draftUUIDs: Set<String>) {
        let kept = Set(draftUUIDs.map(safe))
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: root.path) else { return }
        for name in names where !kept.contains(name) {
            try? FileManager.default.removeItem(at: root.appending(path: name))
        }
    }

    /// One path element with nothing in it that could mean a folder of its own.
    func safe(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = String(name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
        return cleaned.isEmpty ? "_" : cleaned
    }

    func safeFile(_ name: String) -> String {
        let parts = name.split(separator: ".", maxSplits: 1)
        guard parts.count == 2 else { return safe(name) }
        return safe(String(parts[0])) + "." + safe(String(parts[1]))
    }
}
