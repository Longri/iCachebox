import CacheboxCore
import Foundation
import MapsforgeCore
import UIKit
import UniformTypeIdentifiers

/// Progress and result of a file import, shown in `MapImportStatusView`.
struct MapImportStatus: Equatable {
    var title: String
    /// Share of the work done; nil while it cannot be told.
    var fraction: Double?
    var isRunning = true
    var message: String?
    var error: String?
    /// What came in, as paths relative to `Documents` (`Maps/x.map`, `Themes/x`), for "Auf der Karte zeigen".
    var maps: [String] = []
    var themes: [String] = []
}

/// A map or theme in the app's folders that came from a file and not from the catalog.
struct OwnItem: Identifiable, Equatable {
    let path: String   // relative to Documents, e.g. `Maps/Hamburg.map`, `Themes/Elevate`
    let kind: MapCatalogEntry.Kind
    let size: Int64
    var id: String { path }
    var name: String { URL(filePath: path).deletingPathExtension().lastPathComponent }
}

/// Maps and themes from files (Files app, Mail, Safari, AirDrop, "Open in iCacheBox"): a `.map`, a ZIP with maps
/// or a theme, or a theme's XML. Not in Cachebox, which reads maps from a fixed folder. What comes in lands in the
/// same `Maps` and `Themes` folders as the downloads, so the map menu finds it without any bookkeeping.
extension MapLibrary {
    /// Imports the files one after the other and reports in `importStatus`. `removeSource` is for the app's own
    /// Inbox copy of a file that was shared to the app.
    func importFiles(_ urls: [URL], removeSource: Bool = false) {
        let previous = importTask
        importTask = Task { [weak self] in
            await previous?.value
            await self?.runImport(urls, removeSource: removeSource)
        }
    }

    func cancelImport() { importTask?.cancel() }

    /// `.map` files; declared in `iCacheBox-Info.plist` (Mapsforge has no system type).
    static let mapType = UTType(importedAs: "org.mapsforge.map", conformingTo: .data)

    /// Looks at a file for its use: what `RootView` and `ImportView` ask before they hand it to the cache import.
    nonisolated static func kind(of url: URL) -> MapImportKind {
        // a file from the file dialog belongs to another app until the access is asked for
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var result = MapImportKind.unknown
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { result = MapImportClassifier.kind(of: $0) }
        return result
    }

    private func runImport(_ urls: [URL], removeSource: Bool) async {
        importStatus = MapImportStatus(title: urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) Dateien")
        var background: UIBackgroundTaskIdentifier = .invalid
        background = UIApplication.shared.beginBackgroundTask(withName: "Karte importieren") {
            UIApplication.shared.endBackgroundTask(background)
        }
        defer { UIApplication.shared.endBackgroundTask(background) }

        let owned = Set(installations.values.flatMap(\.files))
        var imported: [String] = []
        var failures: [String] = []
        for url in urls {
            importStatus?.title = url.lastPathComponent
            importStatus?.fraction = 0
            let progress = ImportProgress { [weak self] fraction in
                Task { @MainActor in self?.importStatus?.fraction = fraction }
            }
            let work = Task.detached(priority: .utility) {
                try Self.importOne(url, owned: owned, progress: { progress.report($0) })
            }
            do {
                imported += try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
            } catch is CancellationError {
                failures.append("Abgebrochen.")
                if removeSource { try? FileManager.default.removeItem(at: url) }
                break
            } catch {
                failures.append("„\(url.lastPathComponent)“: \(error.localizedDescription)")
            }
            if removeSource { try? FileManager.default.removeItem(at: url) }
        }

        refreshOwnItems()
        revision += 1
        var status = MapImportStatus(title: importStatus?.title ?? "", fraction: 1, isRunning: false)
        status.maps = imported.filter { $0.hasPrefix("Maps/") }
        status.themes = imported.filter { $0.hasPrefix("Themes/") }
        status.message = Self.summary(maps: status.maps, themes: status.themes)
        if !failures.isEmpty { status.error = failures.joined(separator: "\n") }
        importStatus = status
    }

    /// "Karte „Hamburg“ importiert", "2 Karten und Design „Elevate“ importiert".
    private static func summary(maps: [String], themes: [String]) -> String? {
        func name(_ path: String) -> String { URL(filePath: path).deletingPathExtension().lastPathComponent }
        var parts: [String] = []
        if maps.count == 1 { parts.append("Karte „\(name(maps[0]))“") }
        else if maps.count > 1 { parts.append("\(maps.count) Karten") }
        if themes.count == 1 { parts.append("Design „\(name(themes[0]))“") }
        else if themes.count > 1 { parts.append("\(themes.count) Designs") }
        return parts.isEmpty ? nil : parts.joined(separator: " und ") + " importiert"
    }

    // MARK: - One file

    /// Brings one file in. Returns the paths created, relative to `Documents`.
    private nonisolated static func importOne(_ url: URL, owned: Set<String>,
                                              progress: @escaping @Sendable (Double) -> Void) throws -> [String] {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        // the coordinator makes iCloud Drive load a file that is not on the device yet
        var result: Result<[String], any Error>?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { readURL in
            result = Result { try importCoordinated(readURL, owned: owned, progress: progress) }
        }
        if let coordinationError { throw coordinationError }
        return try result?.get() ?? []
    }

    private nonisolated static func importCoordinated(_ url: URL, owned: Set<String>,
                                                      progress: @escaping @Sendable (Double) -> Void) throws -> [String] {
        switch url.pathExtension.lowercased() {
        case "map":
            return [try copyMap(url, owned: owned, progress: progress)]
        case "zip":
            let archive = try ZipArchive(url: url)
            switch MapImportClassifier.kind(ofArchive: url) {
            case .map, .theme:
                break
            case .caches:
                throw ZipError("Das Archiv enthält Geocaches, keine Karte. Caches importierst du über die Cacheliste.")
            default:
                throw ZipError("Im Archiv ist weder eine Karte (.map) noch ein Design (Render-Theme).")
            }
            let kind: MapCatalogEntry.Kind = MapImportClassifier.kind(ofArchive: url) == .map ? .map : .theme
            let items = archive.entries.filter { !$0.isDirectory && !MapImportClassifier.isJunk($0.path) }
            try requireSpace(items.reduce(0) { $0 + Int64($1.uncompressedSize) })
            let stem = url.deletingPathExtension().lastPathComponent
            return try unpack(archive, kind: kind, folderName: stem, owned: owned, progress: progress,
                              validateMap: validateMap)
        case "xml":
            guard MapImportClassifier.isRenderTheme(at: url) else {
                throw ZipError("Das ist keine Design-Datei für Mapsforge-Karten (Render-Theme).")
            }
            return [try copyTheme(url, owned: owned)]
        default:
            throw ZipError("Dateityp „\(url.pathExtension)“ wird nicht unterstützt (Karte .map, ZIP oder Design .xml).")
        }
    }

    /// A map file is only taken in if its header reads (`MapFile`); anything else would only fail on the map later.
    private nonisolated static func validateMap(_ url: URL) throws {
        do { _ = try MapFile(url: url) } catch {
            throw ZipError("Das ist keine gültige Mapsforge-Karte.")
        }
    }

    /// Copies a `.map` in 4 MB steps (a map can be several GB), checks its header, then puts it in place.
    private nonisolated static func copyMap(_ source: URL, owned: Set<String>,
                                            progress: @Sendable (Double) -> Void) throws -> String {
        let fm = FileManager.default
        let size = (try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        try requireSpace(size)
        let name = source.lastPathComponent
        let part = mapsFolder.appending(path: ".\(name).part")
        defer { try? fm.removeItem(at: part) }
        try? fm.removeItem(at: part)
        guard fm.createFile(atPath: part.path, contents: nil) else { throw ZipError("Datei kann nicht angelegt werden: \(name)") }
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try FileHandle(forWritingTo: part)
        defer { try? output.close() }
        var copied: Int64 = 0
        while true {
            try Task.checkCancellation()
            let more = try autoreleasepool { () -> Bool in
                guard let data = try input.read(upToCount: 4 << 20), !data.isEmpty else { return false }
                try output.write(contentsOf: data)
                copied += Int64(data.count)
                if size > 0 { progress(min(1, Double(copied) / Double(size))) }
                return true
            }
            if !more { break }
        }
        try output.close()
        try validateMap(part)
        let final = freeName(name, in: "Maps", owned: owned)
        let target = mapsFolder.appending(path: final)
        try? fm.removeItem(at: target)
        try fm.moveItem(at: part, to: target)
        return "Maps/\(final)"
    }

    /// A theme's XML on its own gets a folder of its own, like every theme.
    private nonisolated static func copyTheme(_ source: URL, owned: Set<String>) throws -> String {
        let fm = FileManager.default
        let stem = source.deletingPathExtension().lastPathComponent
        let staging = themesFolder.appending(path: ".staging-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? fm.removeItem(at: staging) }
        let folder = staging.appending(path: stem, directoryHint: .isDirectory)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try fm.copyItem(at: source, to: folder.appending(path: source.lastPathComponent))
        let final = freeName(stem, in: "Themes", owned: owned)
        let target = themesFolder.appending(path: final)
        try? fm.removeItem(at: target)
        try fm.moveItem(at: folder, to: target)
        return "Themes/\(final)"
    }

    private nonisolated static func requireSpace(_ needed: Int64) throws {
        let values = try? documents.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let free = values?.volumeAvailableCapacityForImportantUsage, free < needed + (needed / 20) else { return }
        let format = { (bytes: Int64) in ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }
        throw ZipError("Zu wenig Speicher: \(format(needed)) nötig, \(format(free)) frei.")
    }

    // MARK: - What came from files

    /// Rescans `Maps` and `Themes` for what no catalog installation owns.
    func refreshOwnItems() {
        let owned = Set(installations.values.flatMap(\.files))
        let fm = FileManager.default
        var items: [OwnItem] = []
        for (folder, kind) in [(Self.mapsFolder, MapCatalogEntry.Kind.map), (Self.themesFolder, .theme)] {
            let urls = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil,
                                                    options: .skipsHiddenFiles)) ?? []
            for url in urls {
                let path = (kind == .map ? "Maps/" : "Themes/") + url.lastPathComponent
                guard !owned.contains(path), kind == .theme || url.pathExtension.lowercased() == "map" else { continue }
                items.append(OwnItem(path: path, kind: kind, size: Self.diskSize(of: url)))
            }
        }
        items.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if items != ownItems { ownItems = items }
    }

    func deleteOwn(_ item: OwnItem) {
        try? FileManager.default.removeItem(at: Self.documents.appending(path: item.path))
        refreshOwnItems()
        revision += 1
    }
}

/// Passes progress from a worker thread on, at most every half percent, so that SwiftUI is not flooded.
private final class ImportProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var last = -1.0
    private let send: @Sendable (Double) -> Void
    init(_ send: @escaping @Sendable (Double) -> Void) { self.send = send }
    func report(_ fraction: Double) {
        lock.lock()
        let due = fraction - last >= 0.005 || fraction >= 1
        if due { last = fraction }
        lock.unlock()
        if due { send(fraction) }
    }
}
