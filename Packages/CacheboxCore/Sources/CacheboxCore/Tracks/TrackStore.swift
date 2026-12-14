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

    /// Takes a GPX file from somewhere else (Files, Mail, "Share › iCacheBox") into the folder: the track has to
    /// have points, the file is copied byte for byte (extensions of other apps stay), and a name that is taken
    /// gets " 2", " 3", … – a loaded file never replaces another.
    public func importTrack(from source: URL) throws -> (url: URL, track: Track) {
        let data = try Data(contentsOf: source)
        let base = Self.sanitized(source.deletingPathExtension().lastPathComponent)
        let stem = base.isEmpty ? "Track" : base
        let track: Track
        do {
            track = try TrackGPXReader.read(data: data, name: stem)
        } catch {
            throw TrackImportError.notGPX(name: stem)
        }
        guard !track.isEmpty else { throw TrackImportError.noTrack(name: stem) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var target = directory.appendingPathComponent(stem + ".gpx")
        var number = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = directory.appendingPathComponent("\(stem) \(number).gpx")
            number += 1
        }
        try data.write(to: target, options: .atomic)
        return (target, Track(name: target.deletingPathExtension().lastPathComponent, segments: track.segments))
    }

    public func delete(_ url: URL) throws {
        try FileManager.default.removeItem(at: url)
    }
}

/// Why a file could not be loaded as a track.
public enum TrackImportError: LocalizedError, Equatable {
    case notGPX(name: String)
    case noTrack(name: String)

    public var errorDescription: String? {
        switch self {
        case .notGPX(let name):
            "„\(name)“ ist keine lesbare GPX-Datei."
        case .noTrack(let name):
            "„\(name)“ enthält weder einen Track noch eine Route mit Punkten. Einzelne Wegpunkte "
                + "werden nicht geladen."
        }
    }
}
