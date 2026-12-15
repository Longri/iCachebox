import CacheboxCore
import SwiftUI
import UniformTypeIdentifiers

/// GPX import: choose the target list, then one or more GPX files or pocket query ZIPs
/// (Cachebox: Import dialog, "Pocket Query, Spoiler, …"), in the Cachebox day skin. Progress and result appear in
/// `ImportStatusCard`.
struct ImportView: View {
    /// Shown as a sheet from the cache list (closes itself after choosing files).
    var isSheet = false

    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var target = Target.current
    @State private var newName = ""
    @State private var showPicker = false
    @State private var showPocketQueries = false
    @State private var showDownload = false

    enum Target: Hashable {
        case current, existing(String), new
    }

    static let gpxType = UTType(importedAs: "com.topografix.gpx", conformingTo: .xml)

    private var lists: CacheListModel { state.lists }

    var body: some View {
        List {
            CacheboxListText("Ziel", isHeader: true)
            Picker("Importieren in", selection: $target) {
                if let current = lists.currentName {
                    Text("\(current) (geöffnet)").tag(Target.current)
                }
                ForEach(lists.lists.filter { $0.name != lists.currentName }) { list in
                    Text(list.name).tag(Target.existing(list.name))
                }
                Text("Neue Liste").tag(Target.new)
            }
            .cacheboxListRow(index: 0)
            if target == .new || lists.currentName == nil {
                TextField("Name der neuen Liste", text: $newName, prompt: Text(CacheListModel.defaultListName))
                    .cacheboxListRow(index: 1)
            }
            CacheboxListText("Vorhandene Caches werden aktualisiert. Deine Notizen, Favoriten, Fund-Markierungen und "
                             + "korrigierten Koordinaten bleiben erhalten.")
            CacheboxDivider().cacheboxListDivider()
            Button {
                showPicker = true
            } label: {
                Label("Dateien wählen …", systemImage: "doc.badge.plus")
            }
            .disabled(lists.importStatus?.isRunning == true)
            .cacheboxListRow(index: 0)
            CacheboxListText("GPX-Dateien (GPX 1.0 und 1.1 mit Groundspeak-Erweiterung, z. B. von geocaching.com, GSAK "
                             + "oder c:geo) und Pocket-Query-ZIPs. Mehrere Dateien auf einmal sind möglich; "
                             + "Wegpunktdateien („-wpts.gpx“) werden ihren Caches zugeordnet.")
            CacheboxDivider().cacheboxListDivider()
            Button {
                showPocketQueries = true
            } label: {
                Label("Pocket Queries von geocaching.com …", systemImage: "tray.and.arrow.down")
            }
            .cacheboxListRow(index: 0)
            CacheboxListText("Holt die fertigen Pocket Queries deines Kontos, ohne Umweg über die Dateien. "
                             + "Dafür muss der Zugriff auf geocaching.com eingeschaltet sein "
                             + "(Mehr › Einstellungen).")
            CacheboxDivider().cacheboxListDivider()
            Button {
                showDownload = true
            } label: {
                Label("Caches von geocaching.com suchen …", systemImage: "antenna.radiowaves.left.and.right")
            }
            .cacheboxListRow(index: 0)
            CacheboxListText("Sucht Caches um einen Punkt herum (Cachebox: „Import über Position“) und legt sie "
                             + "in einer Liste ab. Beschreibung, Hinweis, Wegpunkte und Logs sind dabei nicht "
                             + "dabei – die holt „Cache aktualisieren“ beim einzelnen Cache.")
            CacheboxListText("Tipp", isHeader: true)
            Text("Eine GPX- oder ZIP-Datei lässt sich auch aus Dateien, Mail oder Safari mit "
                 + "„Teilen › iCacheBox“ öffnen. Sie landet dann in der geöffneten Liste.")
                .font(.footnote)
                .cacheboxListRow(index: 0)
        }
        .cacheboxPage()
        .navigationTitle("GPX importieren")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isSheet {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            }
        }
        .sheet(isPresented: $showPocketQueries) {
            NavigationStack { PocketQueryView(isSheet: true) }
        }
        .sheet(isPresented: $showDownload) {
            CacheDownloadView().presentationBackground(Color.cacheboxActivity)
        }
        .fileImporter(isPresented: $showPicker, allowedContentTypes: [Self.gpxType, .zip, .xml, MapLibrary.mapType],
                      allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            start(urls)
        }
        .onAppear { if lists.currentName == nil { target = .new } }
    }

    private func start(_ urls: [URL]) {
        // maps and themes can come through here as well; the content tells a ZIP with a map from a pocket query
        let mapFiles = urls.filter { [.map, .theme].contains(MapLibrary.kind(of: $0)) }
        if !mapFiles.isEmpty { state.mapLibrary.importFiles(mapFiles) }
        let urls = urls.filter { !mapFiles.contains($0) }
        guard !urls.isEmpty else {
            if isSheet { dismiss() }
            return
        }
        let name: String?
        switch target {
        case .current where lists.currentName != nil: name = lists.currentName
        case .existing(let existing): name = existing
        default:
            let typed = newName.trimmingCharacters(in: .whitespaces)
            name = typed.isEmpty ? uniqueNewName() : typed
        }
        // a GPX track that was picked here goes to the tracks; the rest are caches
        let tracksPicked = urls.filter { TrackGPXReader.looksLikeTrack(at: $0) }
        if !tracksPicked.isEmpty { Task { await state.tracks.importFiles(tracksPicked) } }
        let cachesPicked = urls.filter { !tracksPicked.contains($0) }
        guard !cachesPicked.isEmpty else {
            state.show(.tracks)
            if isSheet { dismiss() }
            return
        }
        lists.importFiles(cachesPicked, into: name)
        state.show(.cacheList)
        if isSheet { dismiss() }
    }

    /// "Meine Caches", or "Meine Caches 2" if that exists.
    private func uniqueNewName() -> String {
        let base = CacheListModel.defaultListName
        let names = Set(lists.lists.map { $0.name.lowercased() })
        guard names.contains(base.lowercased()) else { return base }
        var number = 2
        while names.contains("\(base) \(number)".lowercased()) { number += 1 }
        return "\(base) \(number)"
    }
}

/// Progress and result of the running import, floating above the tabs.
struct ImportStatusCard: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if let status = state.lists.importStatus {
            VStack(alignment: .leading, spacing: 8) {
                if let error = status.error {
                    Label("Import fehlgeschlagen", systemImage: "exclamationmark.triangle.fill")
                        .font(.headline)
                        .foregroundStyle(.red)
                    Text(error).font(.subheadline)
                } else if let result = status.result {
                    Label("Import in „\(status.listName)“ fertig", systemImage: "checkmark.circle.fill")
                        .font(.headline)
                        .foregroundStyle(.green)
                    Text(summary(result)).font(.subheadline)
                } else {
                    Label("Importiere in „\(status.listName)“ …", systemImage: "square.and.arrow.down")
                        .font(.headline)
                    if let progress = status.progress, progress.total > 0 {
                        ProgressView(value: Double(min(progress.done, progress.total)), total: Double(progress.total))
                        Text("\(progress.file): \(progress.done) von \(progress.total) · "
                             + Format.count(progress.caches, "Cache", "Caches"))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    } else {
                        ProgressView()
                    }
                }
                HStack {
                    Spacer()
                    if status.isRunning {
                        Button("Abbrechen", role: .cancel) { state.lists.cancelImport() }
                    } else {
                        Button("OK") { state.lists.importStatus = nil }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .padding()
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            .shadow(radius: 8, y: 2)
            .padding(.horizontal)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    /// "3 neue Caches, 2 aktualisiert, 5 Wegpunkte, 40 Logs" (Cachebox: toast "N Caches / M Logs").
    private func summary(_ result: GPXImportResult) -> String {
        var parts = [Format.count(result.newCaches, "neuer Cache", "neue Caches")]
        if result.updatedCaches > 0 { parts.append("\(result.updatedCaches) aktualisiert") }
        if result.waypoints > 0 { parts.append(Format.count(result.waypoints, "Wegpunkt", "Wegpunkte")) }
        if result.logs > 0 { parts.append(Format.count(result.logs, "Log", "Logs")) }
        var text = parts.joined(separator: ", ")
        if result.orphanWaypoints > 0 {
            text += result.orphanWaypoints == 1
                ? ". 1 Wegpunkt ohne passenden Cache wurde übersprungen."
                : ". \(result.orphanWaypoints) Wegpunkte ohne passenden Cache wurden übersprungen."
        }
        if result.caches == 0 && result.waypoints == 0 {
            text = "Die Datei enthielt keine Geocaches."
        }
        return text
    }
}
