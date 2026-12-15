import CacheboxCore
import SwiftUI

/// Details of the selected cache, read from its list for the cache views and the compass (Cachebox
/// `CachesDAO.loadDetail`), and the dialogs about it, which the cache button also opens from other views.
@MainActor
@Observable
final class SelectedCacheDetails {
    /// Everything of one cache read from its list.
    struct Details {
        var cache: Geocache
        var waypoints: [Waypoint]
        var logs: [CacheLog]
        var trackables: [Trackable]
        /// Images of the listing (Cachebox: spoiler).
        var spoilers: [CacheImage] = []
        /// Images the description points at; the downloaded ones are shown from the device.
        var descriptionImages: [CacheImage] = []
        /// Images of the logs, by log id.
        var logImages: [String: [CacheImage]] = [:]
        /// When the logs were last fetched from geocaching.com.
        var logsUpdated: Date?
    }

    private(set) var value: Details?
    /// Code whose details could not be read (e.g. deleted meanwhile).
    private(set) var missingCode: String?
    /// Main button 2 › Hinweis (Cachebox `ShowHint`).
    var showHint = false
    /// Main button 2 › Notizen (Cachebox `ShowNotes`).
    var editingNote = false
    /// "Aus der Liste löschen" in the cache menu.
    var confirmDelete = false

    func load(code: String?, list: URL?) async {
        guard let code, let list else {
            value = nil
            return
        }
        let loaded = await Task.detached(priority: .userInitiated) { () -> Details? in
            guard let database = try? CacheDatabase(url: list, userDataURL: CacheListModel.userDataURL),
                  let cache = try? database.cache(code: code) else { return nil }
            let updated = database.info(CacheRefresh.updatedKey(code)).flatMap(Double.init)
            return Details(cache: cache, waypoints: (try? database.waypoints(cacheCode: code)) ?? [],
                           logs: (try? database.logs(cacheCode: code)) ?? [],
                           trackables: (try? database.trackables(cacheCode: code)) ?? [],
                           spoilers: (try? database.images(cacheCode: code, kind: .spoiler)) ?? [],
                           descriptionImages: (try? database.images(cacheCode: code, kind: .description)) ?? [],
                           logImages: (try? database.logImages(cacheCode: code)) ?? [:],
                           logsUpdated: updated.map { Date(timeIntervalSince1970: $0) })
        }.value
        guard !Task.isCancelled else { return }
        value = loaded
        missingCode = loaded == nil ? code : nil
    }

    func noteChanged(_ note: String, code: String) {
        if value?.cache.code == code { value?.cache.note = note }
    }
}

/// Main button 2: description, waypoints, logs and spoiler of the selected cache (Cachebox: the views behind the
/// cache button). The segmented control switches like the button's menu and swipes.
struct CacheDetailView: View {
    /// The views of the cache button, in the order of the segmented control.
    private static let parts: [MainView] = [.description, .waypoints, .logs, .spoiler]

    @Environment(AppState.self) private var state
    @State private var descriptionHeight: CGFloat = 200
    @State private var gallery: GalleryRequest?
    /// The trackable of the listing whose details are open.
    @State private var shownTrackable: TrackableCode?

    private var details: SelectedCacheDetails.Details? { state.selectedDetails }

    var body: some View {
        NavigationStack {
            Group {
                if let summary = state.selectedCache {
                    content(summary)
                } else {
                    ContentUnavailableView {
                        Label("Kein Cache gewählt", systemImage: "doc.text")
                    } description: {
                        Text("Wähle einen Cache in der Cacheliste.")
                    } actions: {
                        Button("Zur Cacheliste") { state.show(.cacheList) }
                    }
                }
            }
            .navigationTitle(state.selectedCache?.name ?? "Cache")
            .navigationBarTitleDisplayMode(.inline)
        }
        .fullScreenCover(item: $gallery) { request in
            CacheImageGallery(images: request.images, index: request.index)
                .environment(state)
        }
        .sheet(item: $shownTrackable) { code in
            TrackableDetailView(code: code.id)
        }
    }

    /// Which images the gallery shows, and which one first.
    struct GalleryRequest: Identifiable {
        var id: String { (images.first?.id ?? "") + "#\(index)" }
        var images: [CacheImage]
        var index: Int
    }

    /// What the running refresh does, and what it brought in afterwards.
    @ViewBuilder
    private var refreshBanner: some View {
        let refresh = state.cacheRefresh
        if refresh.isRunning {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(refresh.phase.text).font(.footnote)
                Spacer()
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        } else if let error = refresh.errorMessage {
            banner(error, systemImage: "exclamationmark.triangle", color: .orange) {
                state.cacheRefresh.errorMessage = nil
            }
        } else if let message = refresh.message {
            banner(message, systemImage: "checkmark.circle", color: .green) {
                state.cacheRefresh.message = nil
            }
        }
    }

    private func banner(_ text: String, systemImage: String, color: Color,
                        close: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: systemImage).foregroundStyle(color)
            Text(text).font(.footnote)
            Spacer()
            Button("Schließen", systemImage: "xmark", action: close)
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    private var part: Binding<MainView> {
        Binding(get: { Self.parts.contains(state.view) ? state.view : state.lastViews[.cache] ?? .description },
                set: { state.show($0) })
    }

    @ViewBuilder
    private func content(_ summary: CacheSummary) -> some View {
        VStack(spacing: 0) {
            Picker("Ansicht", selection: part) {
                ForEach(Self.parts, id: \.self) { Text($0 == .description ? "Beschr." : $0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding()

            refreshBanner

            if let details {
                switch part.wrappedValue {
                case .waypoints: waypoints(details)
                case .logs: logs(details)
                case .spoiler: spoilers(details)
                default: description(details, summary)
                }
            } else if state.details.missingCode == summary.code {
                ContentUnavailableView("Cache nicht gefunden", systemImage: "exclamationmark.triangle",
                                       description: Text("\(summary.code) ist nicht mehr in der Liste "
                                                         + "„\(state.lists.currentName ?? "")“."))
            } else {
                ProgressView().frame(maxHeight: .infinity)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Hinweis", systemImage: "lightbulb") { state.perform(.hint) }
                    .disabled(!state.isEnabled(.hint))
                CacheboxMenuButton {
                    // the menu of the shown part, as on the cache button (waypoints: add, then the cache menu)
                    state.contextMenu(for: part.wrappedValue)
                        ?? ViewContextMenu(title: summary.name, entries: state.cacheEntries(summary))
                } label: {
                    Label("Aktionen", systemImage: "ellipsis.circle")
                }
            }
        }
        .alert("„\(summary.name)“ löschen?", isPresented: Bindable(state.details).confirmDelete) {
            Button("Löschen", role: .destructive) {
                state.lists.deleteCaches([summary.code])
                state.refreshSelection()
                state.show(.cacheList)
            }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Der Cache wird mit Wegpunkten, Logs und deiner Notiz aus der Liste entfernt.")
        }
    }

    // MARK: - Description

    private func description(_ details: SelectedCacheDetails.Details, _ summary: CacheSummary) -> some View {
        let cache = details.cache
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    CacheTypeIcon(type: cache.type, isFound: summary.isFound, isFavorite: summary.isFavorite,
                                  isArchived: cache.isArchived, isUnavailable: !cache.isAvailable,
                                  isSolved: summary.isSolved)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(cache.name).font(.headline)
                        Text("\(cache.code) · \(cache.type.title) · von \(cache.owner)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                status(cache)
                facts(cache, details)
                if descriptionHTML(cache).isEmpty { missingListing }
                if !cache.note.isEmpty {
                    GroupBox("Meine Notiz") {
                        Text(cache.note).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .onTapGesture { state.details.editingNote = true }
                }
                if !cache.attributes.isEmpty { CacheAttributeIcons(attributes: cache.attributes) }
                if !descriptionHTML(cache).isEmpty {
                    Divider()
                    HTMLView(html: HTMLImages.offline(descriptionHTML(cache), images: details.descriptionImages,
                                                      base: CacheDatabase.imageBase, scheme: HTMLView.imageScheme),
                             height: $descriptionHeight)
                        .frame(height: descriptionHeight)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.bottom)
        }
    }

    /// A cache that came out of the cache search has no listing yet - the search answers with the overview
    /// only (`CacheDownloadView`). Rather than an empty page the view says what is missing and offers to
    /// fetch it; nothing is fetched without being asked (connector document, section 6).
    @ViewBuilder
    private var missingListing: some View {
        let canFetch = state.web.isEnabled && state.web.isSignedIn
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Label("Beschreibung fehlt noch", systemImage: "doc.text.magnifyingglass")
                    .font(.headline)
                Text(canFetch
                     ? "Zu diesem Cache stehen Beschreibung, Hinweis und Wegpunkte noch nicht in der Liste. "
                       + "iCacheBox kann sie zusammen mit den Logs und den Bildern des Listings von "
                       + "geocaching.com holen."
                     : "Zu diesem Cache stehen Beschreibung, Hinweis und Wegpunkte noch nicht in der Liste. "
                       + "Zum Nachladen muss der Zugriff auf geocaching.com eingeschaltet und angemeldet sein "
                       + "(Mehr › Einstellungen).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if canFetch {
                    Button("Jetzt nachladen", systemImage: "arrow.down.circle") {
                        state.refreshSelectedCache()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!state.canRefreshSelectedCache)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func status(_ cache: Geocache) -> some View {
        if cache.isArchived {
            Label("Archiviert", systemImage: "archivebox.fill").foregroundStyle(.red)
        } else if !cache.isAvailable {
            Label("Vorübergehend deaktiviert", systemImage: "pause.circle.fill").foregroundStyle(.orange)
        }
    }

    private func facts(_ cache: Geocache, _ details: SelectedCacheDetails.Details) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
            GridRow {
                Text("Schwierigkeit").foregroundStyle(.secondary)
                Text("\(CacheSummary.rating(cache.difficulty)) · Gelände \(CacheSummary.rating(cache.terrain))")
            }
            GridRow {
                Text("Größe").foregroundStyle(.secondary)
                Text(cache.container.title)
            }
            GridRow {
                Text("Koordinaten").foregroundStyle(.secondary)
                VStack(alignment: .leading) {
                    Text(cache.target.formatted).monospacedDigit().textSelection(.enabled)
                    if cache.correctedCoordinate != nil {
                        Text("korrigiert, Original \(cache.coordinate.formatted)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            if let hidden = cache.hidden {
                GridRow {
                    Text(cache.type.isEvent ? "Datum" : "Versteckt").foregroundStyle(.secondary)
                    Text(hidden.formatted(date: .abbreviated, time: .omitted))
                }
            }
            if !cache.state.isEmpty || !cache.country.isEmpty {
                GridRow {
                    Text("Region").foregroundStyle(.secondary)
                    Text([cache.state, cache.country].filter { !$0.isEmpty }.joined(separator: ", "))
                }
            }
            if let points = cache.favoritePoints {
                GridRow {
                    Text("Favoriten").foregroundStyle(.secondary)
                    Text("\(points) Punkte")
                }
            }
            if !details.trackables.isEmpty {
                GridRow {
                    Text("Trackables").foregroundStyle(.secondary)
                    // a tap opens the trackable, where it can be looked up and logged
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(details.trackables) { trackable in
                            Button { shownTrackable = TrackableCode(trackable.code) } label: {
                                HStack(spacing: 6) {
                                    Image("tb")
                                        .resizable()
                                        .interpolation(.high)
                                        .frame(width: 16, height: 16)
                                    Text(trackable.name.isEmpty ? trackable.code : trackable.name)
                                        .multilineTextAlignment(.leading)
                                    Image(systemName: "chevron.right")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            if !cache.gpxFile.isEmpty {
                GridRow {
                    Text("Importiert aus").foregroundStyle(.secondary)
                    Text(cache.gpxFile)
                }
            }
        }
        .font(.subheadline)
    }

    /// Short and long description as one HTML text; plain text gets its line breaks kept.
    private func descriptionHTML(_ cache: Geocache) -> String {
        func part(_ text: String, _ isHTML: Bool) -> String {
            text.isEmpty ? "" : (isHTML ? text : text.htmlEscapedParagraphs)
        }
        return [part(cache.shortDescription, cache.shortDescriptionIsHTML),
                part(cache.longDescription, cache.longDescriptionIsHTML)]
            .filter { !$0.isEmpty }
            .joined(separator: "<hr>")
    }

    // MARK: - Waypoints and logs

    /// Cachebox `WayPointsView`: the cache in the first row, below it its waypoints. Tapping a row makes it the
    /// navigation target (Cachebox `setSelectedWaypoint`), the cache row takes the target back to the cache; the
    /// target carries the scope mark. Long press opens the Cachebox context menu of that waypoint.
    private func waypoints(_ details: SelectedCacheDetails.Details) -> some View {
        let target = state.selectedWaypoint
        return List {
            Section {
                // "Solved" also with a final that has coordinates, like `CacheSummary.isSolved`
                let hasFinal = details.waypoints.contains {
                    $0.type == .final && $0.coordinate.map { $0.latitude != 0 || $0.longitude != 0 } == true
                }
                Button {
                    state.selectWaypoint(nil)
                } label: {
                    waypointRow(icon: details.cache.type.iconName(solved: details.cache.correctedCoordinate != nil || hasFinal),
                                title: "Cache", code: details.cache.code, coordinate: details.cache.target,
                                comment: "", isTarget: target == nil && state.target?.isParking != true)
                }
                .buttonStyle(.plain)
                .accessibilityHint(target == nil && state.target?.isParking != true ? ""
                                   : "Wählt den Cache als Ziel")
            }
            Section {
                ForEach(details.waypoints) { waypoint in
                    Button {
                        state.selectWaypoint(waypoint)
                    } label: {
                        waypointRow(icon: waypoint.type.iconName,
                                    title: waypoint.title.isEmpty ? waypoint.type.title : waypoint.title,
                                    code: "\(waypoint.code) · \(waypoint.type.title)"
                                        + (waypoint.isStart ? " · Start" : "")
                                        + (waypoint.isUserCreated ? " · eigener" : ""),
                                    coordinate: waypoint.coordinate, comment: waypoint.comment, clue: waypoint.clue,
                                    isTarget: waypoint.code == target?.code)
                    }
                    .buttonStyle(.plain)
                    .disabled(waypoint.coordinate?.isValid != true)
                    .accessibilityHint(waypoint.coordinate?.isValid == true ? "Wählt diesen Wegpunkt als Ziel" : "")
                    // Cachebox `WayPointsView.getContextMenu` for the selected waypoint (here: the pressed one)
                    .contextMenu {
                        Button("Anzeigen", systemImage: "eye") {
                            state.editWaypoint(waypoint, showsCoordinateDialog: false)
                        }
                        Button("Ändern", systemImage: "pencil") {
                            state.editWaypoint(waypoint, showsCoordinateDialog: true)
                        }
                        if waypoint.coordinate?.isValid == true, waypoint.code != target?.code {
                            Button("Als Ziel wählen", systemImage: "scope") { state.selectWaypoint(waypoint) }
                        }
                        if waypoint.isUserCreated {
                            Button("Löschen", systemImage: "trash", role: .destructive) {
                                state.waypointToDelete = waypoint
                            }
                        }
                    }
                }
            } footer: {
                if details.waypoints.isEmpty { Text("Keine zusätzlichen Wegpunkte.") }
            }
            Section {
                // Cachebox has these only in the context menu; here they are also buttons under the list
                Button("Wegpunkt hinzufügen", systemImage: "plus.circle") { state.addWaypoint() }
                if state.featureLevel >= .advanced {
                    Button("Projektion", systemImage: "arrow.up.right.circle") { state.startProjection() }
                    Button("Vom GPS", systemImage: "location.circle") { state.startMeasuring() }
                }
            }
        }
    }

    private func waypointRow(icon: String, title: String, code: String, coordinate: Coordinate?,
                             comment: String, clue: String = "", isTarget: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 12) {
            CacheboxIcon(name: icon, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(code).font(.caption).foregroundStyle(.secondary)
                Text(coordinate?.formatted ?? "Koordinaten verborgen")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(coordinate == nil ? .secondary : .primary)
                if !comment.isEmpty {
                    Text(comment).font(.caption).foregroundStyle(.secondary)
                }
                if !clue.isEmpty {
                    Text("Hinweis: \(clue)").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                if let coordinate, let here = state.location.coordinate {
                    Text(Format.distance(here.distance(to: coordinate)))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if isTarget {
                    Image(systemName: "scope")
                        .foregroundStyle(.tint)
                        .accessibilityLabel("Ziel")
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isTarget ? .isSelected : [])
    }

    private func logs(_ details: SelectedCacheDetails.Details) -> some View {
        List {
            ForEach(details.logs) { log in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: log.type.symbol).foregroundStyle(log.type.color)
                        Text(log.finder).font(.subheadline.weight(.semibold))
                        if let findCount = log.findCount {
                            Text("(\(findCount))").font(.caption).foregroundStyle(.secondary)
                        }
                        if log.usedFavoritePoint {
                            Image("FavPoi").resizable().interpolation(.high).frame(width: 15, height: 15)
                                .accessibilityLabel("Favoritenpunkt")
                        }
                        Spacer()
                        if let date = log.date {
                            Text(date.formatted(date: .numeric, time: .omitted))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text(log.type.title).font(.caption).foregroundStyle(.secondary)
                    RichTextView(text: log.text)
                    logImages(details.logImages[log.id] ?? [])
                }
                .accessibilityElement(children: .contain)
            }
            if let updated = details.logsUpdated {
                Text("Logs von geocaching.com, \(updated.formatted(date: .numeric, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
            }
        }
        .overlay {
            if details.logs.isEmpty {
                ContentUnavailableView("Keine Logs", systemImage: "text.bubble",
                                       description: Text("Die importierte Datei enthielt keine Logs zu diesem Cache."))
            }
        }
    }

    /// The images of one log, in a row below its text.
    @ViewBuilder
    private func logImages(_ images: [CacheImage]) -> some View {
        if !images.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(images) { image in
                        Button {
                            gallery = GalleryRequest(images: images,
                                                     index: images.firstIndex(of: image) ?? 0)
                        } label: {
                            CacheImageThumbnail(image: image, side: 72)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    /// The images of the listing (Cachebox: spoiler).
    @ViewBuilder
    private func spoilers(_ details: SelectedCacheDetails.Details) -> some View {
        if details.spoilers.isEmpty {
            ContentUnavailableView {
                Label("Keine Spoilerbilder", systemImage: "photo")
            } description: {
                Text(state.web.isEnabled
                     ? "Hole die Bilder über „Cache aktualisieren“ im Menü des Caches."
                     : "Bilder kommen von geocaching.com. Schalte den Zugriff in Mehr › Einstellungen ein.")
            }
        } else {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
                    ForEach(details.spoilers) { image in
                        Button {
                            gallery = GalleryRequest(images: details.spoilers,
                                                     index: details.spoilers.firstIndex(of: image) ?? 0)
                        } label: {
                            VStack(spacing: 4) {
                                CacheImageThumbnail(image: image, side: 100)
                                Text(image.title)
                                    .font(.caption2)
                                    .lineLimit(1)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
        }
    }
}

/// Edits the user's own note of a cache (kept on re-import).
struct NoteEditor: View {
    let code: String
    @State var text: String
    let onSave: (String) -> Void

    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .padding(.horizontal)
                .navigationTitle("Notiz")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Sichern") {
                            state.lists.setNote(text, code: code)
                            onSave(text)
                            dismiss()
                        }
                    }
                }
        }
    }
}
