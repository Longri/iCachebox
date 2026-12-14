import CacheboxCore
import SwiftUI

/// Tracks (Cachebox `ShowTracks`/`TrackListView`, left of the navigation button): record a track, and the list of
/// the recorded ones. A track is a GPX file; the map draws the recorded one in blue and the ones switched on here
/// in their own colour. A tap on a track opens its menu: show it on the map, switch it on or off, rename, share
/// the file, delete.
///
/// Deviations from Cachebox: the recorder is a panel at the top of this view (Cachebox has it in the map menu –
/// the map menu has the same entries here); "save" is "share", which also reaches the Files app and other
/// apps; "unload" is "hide on the map" because the file stays where it is. GPX files from other places are
/// loaded with "Load a GPX track" or "Share › iCacheBox" (a copy goes into the folder, switched on on the map).
/// No generating of tracks yet. The files live in `Documents/Tracks`; the Files app does not show that folder.
struct TracksView: View {
    @Environment(AppState.self) private var state
    @State private var renaming: TrackSummary?
    @State private var newName = ""
    @State private var deleting: TrackSummary?

    private var tracks: TrackModel { state.tracks }

    var body: some View {
        NavigationStack {
            List {
                CacheboxListText("Aufzeichnung", isHeader: true)
                recorder
                Button {
                    tracks.showsImporter = true
                } label: {
                    Label("GPX-Track laden …", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .foregroundStyle(Color(white: 0.12))
                }
                .cacheboxListRow(index: 2)
                CacheboxListText("Aufgezeichnete und geladene Tracks", isHeader: true)
                if tracks.summaries.isEmpty {
                    CacheboxListText(tracks.isLoading ? "Lade …"
                                     : "Noch kein Track da. Eine Aufzeichnung schreibt die Punkte in eine GPX-Datei, "
                                     + "auch bei gesperrtem Bildschirm; eine GPX-Datei von woanders lädst du mit "
                                     + "„GPX-Track laden“.")
                }
                ForEach(Array(tracks.summaries.enumerated()), id: \.element.id) { index, summary in
                    CacheboxMenuButton {
                        ViewContextMenu(title: summary.name, entries: entries(for: summary))
                    } label: {
                        TrackRow(summary: summary, isShown: tracks.isVisible(summary.url))
                    }
                    .cacheboxListRow(index: index)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button("Löschen", systemImage: "trash", role: .destructive) { deleting = summary }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button("Auf der Karte", systemImage: "map") { state.showTrackOnMap(summary) }
                            .tint(.cacheboxFrame)
                    }
                }
                CacheboxListText("Jeder Track ist eine GPX-Datei. Über „Teilen“ im Menü einer Zeile bekommst du sie "
                                 + "in die Dateien-App, per AirDrop oder in eine andere App.")
            }
            .cacheboxPage()
            .navigationTitle("Tracks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    CacheboxMenuButton {
                        ViewContextMenu(title: "Tracks", entries: state.trackEntries)
                    } label: {
                        Label("Aktionen", systemImage: "ellipsis.circle")
                    }
                }
            }
            .toolbarBackground(Color.cacheboxFrame, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .environment(\.colorScheme, .light)
        }
        .task { await tracks.reload() }
        .fileImporter(isPresented: Binding(get: { tracks.showsImporter }, set: { tracks.showsImporter = $0 }),
                      allowedContentTypes: [ImportView.gpxType, .xml], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            Task { await tracks.importFiles(urls) }
        }
        .alert("Track umbenennen", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
               presenting: renaming) { summary in
            TextField("Name", text: $newName)
            Button("Umbenennen") {
                if !tracks.rename(summary.url, to: newName) {
                    tracks.message = "Der Name ist leer oder schon vergeben."
                }
            }
            Button("Abbrechen", role: .cancel) {}
        }
        .alert("„\(deleting?.name ?? "")“ löschen?", isPresented: Binding(get: { deleting != nil },
                                                                          set: { if !$0 { deleting = nil } }),
               presenting: deleting) { summary in
            Button("Löschen", role: .destructive) { tracks.delete(summary.url) }
            Button("Abbrechen", role: .cancel) {}
        } message: { summary in
            Text("Die GPX-Datei mit \(Format.count(summary.pointCount, "Punkt", "Punkten")) wird gelöscht. "
                 + "Das lässt sich nicht rückgängig machen.")
        }
    }

    // MARK: - The recorder

    @ViewBuilder
    private var recorder: some View {
        switch tracks.phase {
        case .idle:
            Button {
                state.startTrackRecording()
            } label: {
                Label("Aufzeichnung starten", systemImage: "record.circle")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(Color(white: 0.12))
            }
            .cacheboxListRow(index: 0)
            CacheboxListText("Alle \(tracks.distance) m wird ein Punkt gespeichert (Mehr › Einstellungen › Tracks). "
                             + "Die Aufzeichnung läuft weiter, wenn du eine andere App öffnest oder den Bildschirm "
                             + "sperrst; iOS zeigt dann die blaue Standortanzeige.")
        case .recording, .paused:
            RecorderStatus(tracks: tracks)
                .cacheboxListRow(index: 0)
            HStack(spacing: 12) {
                if tracks.phase == .recording {
                    Button { tracks.pause() } label: {
                        Label("Pause", systemImage: "pause.fill").frame(maxWidth: .infinity)
                    }
                } else {
                    Button { tracks.resume() } label: {
                        Label("Fortsetzen", systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                }
                Button(role: .destructive) { tracks.stop() } label: {
                    Label("Beenden", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
            }
            .foregroundStyle(Color(white: 0.12))
            .cacheboxListRow(index: 1)
        }
    }

    private func entries(for summary: TrackSummary) -> [MenuEntry] {
        let shown = tracks.isVisible(summary.url)
        return [
            MenuEntry("Auf der Karte zeigen", systemImage: "scope", id: "show") {
                state.showTrackOnMap(summary)
            },
            MenuEntry("Auf der Karte anzeigen", systemImage: "eye", id: "visible", isChecked: shown,
                      runsImmediately: true) {
                tracks.setVisible(summary.url, !shown)
            },
            .divider("manage"),
            MenuEntry("Umbenennen", systemImage: "pencil", id: "rename") {
                newName = summary.name
                renaming = summary
            },
            MenuEntry("Teilen", systemImage: "square.and.arrow.up", id: "share") {
                ShareSheet.present([summary.url])
            },
            MenuEntry("Löschen", systemImage: "trash", id: "delete", role: .destructive) { deleting = summary },
        ]
    }
}

/// What the running recording has so far.
private struct RecorderStatus: View {
    let tracks: TrackModel

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Image(systemName: tracks.phase == .recording ? "record.circle.fill" : "pause.circle.fill")
                    .foregroundStyle(tracks.phase == .recording ? .red : Color(white: 0.4))
                Text(tracks.phase == .recording ? "Aufzeichnung läuft" : "Aufzeichnung angehalten")
                    .font(.callout.weight(.semibold))
                Spacer(minLength: 0)
                if let start = tracks.startedAt {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(TrackFormatting.duration(context.date.timeIntervalSince(start)))
                            .font(.callout.monospacedDigit())
                    }
                }
            }
            if tracks.pointCount == 0 {
                Text(tracks.phase == .recording ? "Warte auf die erste Position …" : "Noch keine Position aufgezeichnet.")
                    .font(.footnote)
            } else {
                Text(TrackFormatting.numbers(length: tracks.length, climb: tracks.climb, points: tracks.pointCount))
                    .font(.footnote)
            }
        }
        .foregroundStyle(Color(white: 0.12))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct TrackRow: View {
    let summary: TrackSummary
    let isShown: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isShown ? "eye" : "eye.slash")
                .foregroundStyle(isShown ? Color.cacheboxFrame : Color(white: 0.5))
                .frame(width: 22)
                .accessibilityLabel(isShown ? "Auf der Karte" : "Nicht auf der Karte")
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.name)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(TrackFormatting.numbers(length: summary.length, climb: summary.climb,
                                             points: summary.pointCount, duration: summary.duration))
                    .font(.footnote)
                if let start = summary.start ?? Optional(summary.modified), start > .distantPast {
                    Text(start.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(Color(white: 0.4))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Color(white: 0.12))
        .contentShape(Rectangle())
    }
}

enum TrackFormatting {
    /// "1,2 km · ↑ 35 m · 412 Punkte · 1:05:30"
    static func numbers(length: Double, climb: Double, points: Int, duration: TimeInterval? = nil) -> String {
        var parts = [Format.distance(length)]
        if climb >= 1 { parts.append("↑ \(Int(climb.rounded())) m") }
        parts.append(Format.count(points, "Punkt", "Punkte"))
        if let duration, duration >= 1 { parts.append(Self.duration(duration)) }
        return parts.joined(separator: " · ")
    }

    /// `1:05:30`, below an hour `5:30`.
    static func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let h = total / 3600, m = total % 3600 / 60, s = total % 60
        func two(_ v: Int) -> String { v < 10 ? "0\(v)" : "\(v)" }
        return h > 0 ? "\(h):\(two(m)):\(two(s))" : "\(m):\(two(s))"
    }
}

extension AppState {
    /// Cachebox `TrackRecorder.startRecording` (only with the position allowed: without it nothing would come in).
    func startTrackRecording() {
        guard !tracks.isActive else { return }
        if location.isDenied {
            tracks.message = "Ohne Zugriff auf den Standort kann nichts aufgezeichnet werden. "
                + "Erlaube ihn in den iOS-Einstellungen unter iCacheBox."
            return
        }
        location.start()
        tracks.start()
    }

    /// Start, pause or continue and stop of the recorder (Cachebox: the map menu's "Track aufzeichnen").
    var trackRecorderEntries: [MenuEntry] {
        let phase = tracks.phase
        return [
            MenuEntry("Aufzeichnung starten", systemImage: "record.circle", id: "track-start",
                      isDisabled: phase != .idle) { [weak self] in self?.startTrackRecording() },
            phase == .paused
                ? MenuEntry("Fortsetzen", systemImage: "play.fill", id: "track-pause") { [weak self] in self?.tracks.resume() }
                : MenuEntry("Pause", systemImage: "pause.fill", id: "track-pause",
                            isDisabled: phase != .recording) { [weak self] in self?.tracks.pause() },
            MenuEntry("Beenden", systemImage: "stop.fill", id: "track-stop",
                      isDisabled: phase == .idle) { [weak self] in self?.tracks.stop() },
        ]
    }

    /// The menu of the Tracks view (Cachebox `ShowTracks.getContextMenu`: load, generate - not built yet).
    var trackEntries: [MenuEntry] {
        trackRecorderEntries + [
            .divider("track-list"),
            MenuEntry("GPX-Track laden …", systemImage: "square.and.arrow.down", id: "track-load") { [weak self] in
                self?.tracks.showsImporter = true
            },
            MenuEntry("Liste aktualisieren", systemImage: "arrow.clockwise", id: "track-reload") { [weak self] in
                guard let self else { return }
                Task { await self.tracks.reload() }
            },
        ]
    }

    /// Centres the map on the track so that all of it is on the screen.
    func showTrackOnMap(_ summary: TrackSummary) {
        guard let bounds = summary.bounds else {
            tracks.message = "Der Track hat keine Punkte."
            return
        }
        tracks.setVisible(summary.url, true)
        showOnMap(bounds.center, zoom: Self.zoomToFit(bounds))
    }

    /// The tile zoom level at which a box of 300 × 450 pt holds the bounds (Mercator, a tile is 256 pt at level 0).
    static func zoomToFit(_ bounds: TrackBounds) -> Double {
        let lonSpan = max(bounds.maxLongitude - bounds.minLongitude, 0.00001)
        let latSpan = max(bounds.maxLatitude - bounds.minLatitude, 0.00001)
        let cosine = max(cos(bounds.center.latitude * .pi / 180), 0.01)
        let byLongitude = log2(300 * 360 / (256 * lonSpan))
        let byLatitude = log2(450 * 360 * cosine / (256 * latSpan))
        return min(max(floor(min(byLongitude, byLatitude)), 6), 17)
    }
}
