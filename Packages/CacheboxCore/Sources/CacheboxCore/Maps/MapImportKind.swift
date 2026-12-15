import Foundation

/// What a file the user picked or shared is good for: a Mapsforge map, a render theme, cache data (GPX or a
/// pocket query ZIP), or something this app cannot use. Decided from the file itself, not only from its name,
/// because a shared ZIP can be any of the first three (not in Cachebox, which loads maps from a fixed folder).
public enum MapImportKind: Equatable, Sendable {
    case map, theme, caches, unknown
}

public enum MapImportClassifier {
    /// A render theme's root element is searched in this many bytes at the start of the file: themes begin with
    /// a licence comment that can be long.
    static let sniffLength = 64 * 1024
    /// A ZIP entry larger than this is not read to look for the theme marker (real themes are well under 2 MB).
    static let maxThemeSize: UInt64 = 16 << 20

    public static func kind(of url: URL) -> MapImportKind {
        switch url.pathExtension.lowercased() {
        case "map": return .map
        case "xml": return isRenderTheme(at: url) ? .theme : .unknown
        case "gpx": return .caches
        case "zip": return kind(ofArchive: url)
        default: return .unknown
        }
    }

    /// Decided from the central directory, plus one look into the XML files when a ZIP holds no map: a map wins
    /// over everything, then GPX (pocket queries, which never contain maps), then a render theme.
    public static func kind(ofArchive url: URL) -> MapImportKind {
        guard let archive = try? ZipArchive(url: url) else { return .unknown }
        let files = archive.entries.filter { !$0.isDirectory && !isJunk($0.path) }
        func has(_ ext: String) -> Bool { files.contains { $0.path.lowercased().hasSuffix("." + ext) } }
        if has("map") { return .map }
        if has("gpx") { return .caches }
        for entry in files where entry.path.lowercased().hasSuffix(".xml") && entry.uncompressedSize <= maxThemeSize {
            let temporary = FileManager.default.temporaryDirectory.appending(path: "theme-sniff-\(UUID().uuidString).xml")
            defer { try? FileManager.default.removeItem(at: temporary) }
            if (try? archive.extract(entry, to: temporary)) != nil, isRenderTheme(at: temporary) { return .theme }
        }
        return .unknown
    }

    /// True if the file is a Mapsforge render theme (root element `<rendertheme>`).
    public static func isRenderTheme(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: sniffLength) else { return false }
        return String(decoding: data, as: UTF8.self).contains("<rendertheme")
    }

    /// What macOS puts into a ZIP next to the real files; it is never installed.
    public static func isJunk(_ path: String) -> Bool {
        let parts = path.split(separator: "/")
        guard let last = parts.last else { return true }
        return parts.contains("__MACOSX") || last.hasPrefix("._") || last == ".DS_Store"
    }
}
