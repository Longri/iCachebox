import CacheboxCore
import Foundation
import Observation

/// What the map draws of a track: the points of its segments, the colour, and a version that changes when the
/// points do (the track being recorded grows with every fix; the others stay as they are).
struct TrackShape: Identifiable, Equatable {
    let id: String
    /// -1 for the track being recorded, else the index into the colours of the map.
    let colorIndex: Int
    let version: Int
    let segments: [[TrackPoint]]
}

/// A track of the list in "Tracks": what the list shows, without all the points.
struct TrackSummary: Identifiable, Equatable {
    let url: URL
    let length: Double
    let climb: Double
    let duration: TimeInterval?
    let pointCount: Int
    let start: Date?
    let bounds: TrackBounds?
    let modified: Date

    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }

    init(url: URL, length: Double, climb: Double, duration: TimeInterval?, pointCount: Int, start: Date?,
         bounds: TrackBounds?, modified: Date) {
        self.url = url
        self.length = length
        self.climb = climb
        self.duration = duration
        self.pointCount = pointCount
        self.start = start
        self.bounds = bounds
        self.modified = modified
    }

    init(url: URL, track: Track, modified: Date) {
        self.init(url: url, length: track.length, climb: track.ascent, duration: track.duration,
                  pointCount: track.pointCount, start: track.startTime, bounds: track.bounds, modified: modified)
    }

    /// The same numbers under another file name (a rename changes nothing in the file).
    func renamed(to url: URL) -> TrackSummary {
        TrackSummary(url: url, length: length, climb: climb, duration: duration, pointCount: pointCount,
                     start: start, bounds: bounds, modified: modified)
    }
}

/// Records a track and keeps the list of the recorded ones (Cachebox `TrackRecorder`, `TrackList`).
///
/// A recording writes into a GPX file in `Documents/Tracks` after every point (`TrackFileWriter`), so that an app
/// the system ended in the background loses nothing; what makes a point is decided by `TrackRecorderLogic`. The
/// files are the whole storage: the name of a track is its file name, and the list is what the folder holds.
/// Which tracks the map shows is remembered in UserDefaults `tracks.visible` (by file name), the point spacing
/// in `tracks.distance` and "start with the app" in `tracks.startWithApp` (Cachebox `TrackRecorderStartup`).
@MainActor
@Observable
final class TrackModel {
    enum Phase: Equatable { case idle, recording, paused }

    private(set) var phase = Phase.idle
    /// The track being recorded, also while paused.
    private(set) var current: Track?
    private(set) var currentURL: URL?
    private(set) var startedAt: Date?
    private(set) var length = 0.0
    private(set) var climb = 0.0
    private(set) var pointCount = 0
    /// Counts the changes of `current`, for `TrackShape.version`.
    private(set) var revision = 0
    private(set) var summaries: [TrackSummary] = []
    /// The tracks the map shows (the points of the recorded ones are only held for these).
    private(set) var loaded: [URL: Track] = [:]
    private(set) var isLoading = false
    /// Something the user should be told: a recording that was cut short, a file that could not be written.
    var message: String?
    /// The file dialog for "load a GPX track" is up (set by the menu entry, shown by `TracksView`).
    var showsImporter = false

    var distance: Int {
        didSet { UserDefaults.standard.set(distance, forKey: Keys.distance) }
    }
    var startsWithApp: Bool {
        didSet { UserDefaults.standard.set(startsWithApp, forKey: Keys.startWithApp) }
    }

    /// Called when recording starts, pauses or stops: the position has to keep running in the background only
    /// while a track is recorded.
    @ObservationIgnored var onActivityChange: (() -> Void)?

    @ObservationIgnored let store: TrackStore
    @ObservationIgnored private var logic = TrackRecorderLogic()
    @ObservationIgnored private var writer: TrackFileWriter?
    @ObservationIgnored private var visible: Set<String>
    @ObservationIgnored private var loadGeneration = 0

    enum Keys {
        static let distance = "tracks.distance"
        static let startWithApp = "tracks.startWithApp"
        static let visible = "tracks.visible"
        static let activeFile = "tracks.activeFile"
    }

    init(directory: URL? = nil, defaults: UserDefaults = .standard) {
        let folder = directory ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Tracks", isDirectory: true)
        store = TrackStore(directory: folder)
        let saved = defaults.integer(forKey: Keys.distance)
        distance = TrackRecorderLogic.distances.contains(saved) ? saved : TrackRecorderLogic.defaultDistance
        startsWithApp = defaults.bool(forKey: Keys.startWithApp)
        visible = Set(defaults.stringArray(forKey: Keys.visible) ?? [])
        // A recording that was not ended by the user: the app was ended (memory, a crash, an update). The file
        // is complete GPX up to the last point, so it only has to be closed - and shown, so that it is found.
        if let active = defaults.string(forKey: Keys.activeFile) {
            defaults.removeObject(forKey: Keys.activeFile)
            if FileManager.default.fileExists(atPath: folder.appendingPathComponent(active).path) {
                visible.insert(active)
                saveVisible()
                message = "Die Aufzeichnung „\((active as NSString).deletingPathExtension)“ wurde unterbrochen, "
                    + "weil die App beendet wurde. Alles bis dahin ist gespeichert."
            }
        }
    }

    var isActive: Bool { phase != .idle }
    /// The position has to be followed: a paused recording needs nothing.
    var needsPosition: Bool { phase == .recording }

    // MARK: - Recording

    /// Starts a new track. The first fix that comes in becomes its first point.
    func start(now: Date = Date()) {
        guard phase == .idle else { return }
        do {
            let writer = try TrackFileWriter(directory: store.directory, stem: TrackFormat.fileStem(now),
                                             startedAt: now)
            self.writer = writer
            currentURL = writer.url
            UserDefaults.standard.set(writer.url.lastPathComponent, forKey: Keys.activeFile)
        } catch {
            message = "Die Aufzeichnung konnte nicht beginnen: \(error.localizedDescription)"
            return
        }
        logic = TrackRecorderLogic(distance: Double(distance))
        current = Track(name: currentURL?.deletingPathExtension().lastPathComponent ?? "", segments: [])
        startedAt = now
        length = 0
        climb = 0
        pointCount = 0
        revision += 1
        phase = .recording
        onActivityChange?()
    }

    func pause() {
        guard phase == .recording else { return }
        logic.pause()
        phase = .paused
        onActivityChange?()
    }

    func resume() {
        guard phase == .paused else { return }
        logic.resume()
        phase = .recording
        onActivityChange?()
    }

    /// Ends the recording. The track joins the list and the map keeps showing it; one without a single point
    /// (stopped before a fix came) is thrown away.
    func stop() {
        guard phase != .idle else { return }
        writer?.close()
        writer = nil
        UserDefaults.standard.removeObject(forKey: Keys.activeFile)
        let url = currentURL, track = current
        phase = .idle
        current = nil
        currentURL = nil
        startedAt = nil
        revision += 1
        if let url, let track {
            if track.isEmpty {
                try? store.delete(url)
                message = "Es wurde noch keine Position aufgezeichnet, die Datei ist wieder gelöscht."
            } else {
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate ?? Date()
                summaries.insert(TrackSummary(url: url, track: track, modified: modified), at: 0)
                loaded[url] = track
                visible.insert(url.lastPathComponent)
                saveVisible()
            }
        }
        onActivityChange?()
    }

    /// A new position from the location service.
    func handle(_ fix: TrackFix) {
        guard phase == .recording, let writer, let startedAt else { return }
        // the first fix after the start of the location service can be an old one from the cache
        guard fix.time >= startedAt.addingTimeInterval(-5) else { return }
        guard let (point, begins) = logic.accept(fix) else { return }
        do {
            try writer.appendPoint(point, startsSegment: begins)
        } catch {
            // a full disk or a vanished file: stop recording instead of showing points that are not saved
            message = "Die Aufzeichnung wurde angehalten, weil nicht mehr geschrieben werden kann: "
                + error.localizedDescription
            stop()
            return
        }
        if var track = current {
            if begins || track.segments.isEmpty {
                track.segments.append([point])
            } else {
                track.segments[track.segments.count - 1].append(point)
            }
            current = track
        }
        length = logic.length
        climb = logic.climb
        pointCount = logic.pointCount
        revision += 1
    }

    // MARK: - The list

    /// Reads the folder again: the summary of every track, and the points of those the map shows.
    func reload() async {
        loadGeneration += 1
        let generation = loadGeneration
        isLoading = true
        let store = store, visible = visible, active = currentURL?.lastPathComponent
        let result = await Task.detached(priority: .utility) { () -> ([TrackSummary], [URL: Track]) in
            var summaries: [TrackSummary] = []
            var tracks: [URL: Track] = [:]
            for url in store.files() where url.lastPathComponent != active {
                let track = (try? TrackGPXReader.read(contentsOf: url)) ?? Track(name: url.lastPathComponent)
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate ?? .distantPast
                summaries.append(TrackSummary(url: url, track: track, modified: modified))
                if visible.contains(url.lastPathComponent), !track.isEmpty { tracks[url] = track }
            }
            return (summaries, tracks)
        }.value
        guard generation == loadGeneration else { return }
        summaries = result.0
        loaded = result.1
        isLoading = false
    }

    /// Loads GPX tracks from other places into `Documents/Tracks` and shows them on the map. Files that are not
    /// tracks are reported in `message` and the rest still loads. `removeSource` is for the app's own Inbox copy of a
    /// file that was shared to the app. Returns the new files.
    @discardableResult
    func importFiles(_ sources: [URL], removeSource: Bool = false) async -> [URL] {
        let store = store
        let outcome = await Task.detached(priority: .userInitiated) { () -> ([URL], [String]) in
            var imported: [URL] = []
            var failures: [String] = []
            for source in sources {
                // a file from the file dialog belongs to another app until the access is asked for
                let scoped = source.startAccessingSecurityScopedResource()
                defer {
                    if scoped { source.stopAccessingSecurityScopedResource() }
                    if removeSource { try? FileManager.default.removeItem(at: source) }
                }
                do {
                    imported.append(try store.importTrack(from: source).url)
                } catch let error as TrackImportError {
                    failures.append(error.localizedDescription)
                } catch {
                    failures.append("„\(source.deletingPathExtension().lastPathComponent)“ ließ sich nicht laden: "
                                    + error.localizedDescription)
                }
            }
            return (imported, failures)
        }.value
        for url in outcome.0 { visible.insert(url.lastPathComponent) }
        if !outcome.0.isEmpty { saveVisible() }
        if !outcome.1.isEmpty { message = outcome.1.joined(separator: "\n\n") }
        await reload()
        return outcome.0
    }

    func isVisible(_ url: URL) -> Bool { visible.contains(url.lastPathComponent) }

    func setVisible(_ url: URL, _ shown: Bool) {
        if shown { visible.insert(url.lastPathComponent) } else { visible.remove(url.lastPathComponent) }
        saveVisible()
        if !shown {
            loaded[url] = nil
        } else if loaded[url] == nil {
            Task {
                let track = await Task.detached(priority: .utility) { try? TrackGPXReader.read(contentsOf: url) }.value
                if let track, !track.isEmpty, isVisible(url) { loaded[url] = track }
            }
        }
    }

    /// Gives the file another name; false if the name is empty or taken.
    @discardableResult
    func rename(_ url: URL, to name: String) -> Bool {
        guard url != currentURL, let target = store.rename(url, to: name) else { return false }
        if target == url { return true }
        let wasVisible = visible.remove(url.lastPathComponent) != nil
        if wasVisible { visible.insert(target.lastPathComponent) }
        saveVisible()
        if let index = summaries.firstIndex(where: { $0.url == url }) {
            summaries[index] = summaries[index].renamed(to: target)
        }
        if let track = loaded.removeValue(forKey: url) { loaded[target] = track }
        return true
    }

    func delete(_ url: URL) {
        guard url != currentURL else { return }
        do {
            try store.delete(url)
        } catch {
            message = "Der Track konnte nicht gelöscht werden: \(error.localizedDescription)"
            return
        }
        visible.remove(url.lastPathComponent)
        saveVisible()
        summaries.removeAll { $0.url == url }
        loaded[url] = nil
    }

    // MARK: - The map

    /// The tracks to draw: the one being recorded and the visible recorded ones.
    var shapes: [TrackShape] {
        var result = loaded.sorted { $0.key.lastPathComponent < $1.key.lastPathComponent }.map { url, track in
            TrackShape(id: url.lastPathComponent, colorIndex: Self.colorIndex(of: url.lastPathComponent),
                       version: 0, segments: track.segments)
        }
        if let current, !current.isEmpty {
            result.append(TrackShape(id: "current", colorIndex: -1, version: revision, segments: current.segments))
        }
        return result
    }

    /// Always the same colour for the same name.
    static func colorIndex(of name: String, count: Int = 6) -> Int {
        Int(name.utf8.reduce(UInt32(7)) { ($0 &* 31) &+ UInt32($1) } % UInt32(count))
    }

    private func saveVisible() {
        UserDefaults.standard.set(visible.sorted(), forKey: Keys.visible)
    }
}
