import Foundation

/// The folder with the GPX files of the tracks (`Documents/Tracks`, Cachebox `TrackFolder`): listing, renaming
/// and deleting. Each file is a track; its name is the track's name.
public struct TrackStore: Sendable {
    public let directory: URL

    public init(directory: URL) { self.directory = directory }

    /// The GPX files, the newest name first (the names carry the date).
    public func files() -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return urls.filter { $0.pathExtension.lowercased() == "gpx" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending }
    }

    /// A name that is safe as a file name: no path separators or control characters, not empty, not hidden.
    public static func sanitized(_ name: String) -> String {
        var text = name.unicodeScalars.map { scalar -> Character in
            if scalar == "/" || scalar == ":" || scalar == "\\" || scalar.properties.generalCategory == .control {
                return "-"
            }
            return Character(scalar)
        }.reduce(into: "") { $0.append($1) }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasPrefix(".") { text.removeFirst() }
        if text.lowercased().hasSuffix(".gpx") { text.removeLast(4) }
        return String(text.prefix(100)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Renames the file; nil if the name is empty or already taken by another file.
    public func rename(_ url: URL, to name: String) -> URL? {
        let stem = Self.sanitized(name)
        guard !stem.isEmpty else { return nil }
        let target = directory.appendingPathComponent(stem + ".gpx")
        if target == url { return url }
        guard !FileManager.default.fileExists(atPath: target.path) else { return nil }
        do {
            try FileManager.default.moveItem(at: url, to: target)
            return target
        } catch {
            return nil
        }
    }

    public func delete(_ url: URL) throws {
        try FileManager.default.removeItem(at: url)
    }
}
