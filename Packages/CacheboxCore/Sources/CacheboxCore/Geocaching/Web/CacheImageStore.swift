import CryptoKit
import Foundation

/// Where the downloaded images of the caches lie: one folder per cache below `Documents/Images`.
///
/// The files are kept apart from the lists on purpose: the same cache can be in several lists, and its
/// images are the same everywhere. The list database only notes the file name.
public struct CacheImageStore: Sendable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    /// The usual place: `Documents/Images`.
    public static func documents() -> CacheImageStore {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return CacheImageStore(root: documents.appending(path: "Images"))
    }

    public func folder(for cacheCode: String) -> URL {
        root.appending(path: safe(cacheCode))
    }

    /// Where an image lies once it is downloaded.
    public func fileURL(_ image: CacheImage) -> URL? {
        guard let fileName = image.fileName else { return nil }
        return folder(for: image.cacheCode).appending(path: fileName)
    }

    /// The file of a downloaded image by cache code and file name, for a request that comes from outside
    /// (the web view asks for `icb-image://<code>/<file>`): both parts are made harmless first, and a file
    /// that is not there answers `nil`.
    public func fileURL(cacheCode: String, fileName: String) -> URL? {
        let url = folder(for: cacheCode).appending(path: safeFile(fileName))
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    public func exists(_ image: CacheImage) -> Bool {
        guard let url = fileURL(image) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    /// Writes an image and answers with its file name for the database.
    ///
    /// The name comes from the address, not from the server's file name: two caches may well have an
    /// image called `image.jpg`, and a name out of a web page has no business in a file path.
    @discardableResult
    public func save(_ data: Data, for image: CacheImage) throws -> String {
        let folder = folder(for: image.cacheCode)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = fileName(for: image)
        try data.write(to: folder.appending(path: name), options: .atomic)
        return name
    }

    public func delete(fileName: String, cacheCode: String) {
        try? FileManager.default.removeItem(at: folder(for: cacheCode).appending(path: safeFile(fileName)))
    }

    public func deleteAll(cacheCode: String) {
        try? FileManager.default.removeItem(at: folder(for: cacheCode))
    }

    /// How much room the images take, in bytes.
    public func sizeOnDisk() -> Int64 {
        guard let walker = FileManager.default.enumerator(at: root,
                                                          includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in walker {
            total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    /// `<sha256 of the address>.<ending>`; the ending comes from the address and is checked against the
    /// endings geocaching.com serves, so that nothing else can end up in the folder.
    func fileName(for image: CacheImage) -> String {
        let digest = SHA256.hash(data: Data(image.url.utf8))
        let hash = digest.map { String(format: "%02x", $0) }.joined()
        let known = ["jpg", "jpeg", "png", "gif", "bmp", "webp", "heic"]
        let ending = (URL(string: image.url)?.pathExtension ?? "").lowercased()
        return "\(hash).\(known.contains(ending) ? ending : "jpg")"
    }

    /// One path element, with nothing in it that could mean a folder of its own: a cache code out of a
    /// GPX file or a web page never becomes `..` or a path.
    func safe(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = String(name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" })
        return cleaned.isEmpty ? "_" : cleaned
    }

    /// A file name as `fileName(for:)` builds it: name and ending, each harmless on its own.
    func safeFile(_ name: String) -> String {
        let parts = name.split(separator: ".", maxSplits: 1)
        guard parts.count == 2 else { return safe(name) }
        return safe(String(parts[0])) + "." + safe(String(parts[1]))
    }
}
