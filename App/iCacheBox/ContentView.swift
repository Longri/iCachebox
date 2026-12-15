import CacheboxCore
import MapKit
import MapsforgeCore
import MapsforgeRender
import SwiftUI

/// Main button 3 › Karte: Mapsforge offline map rendered by the Swift port and shown through MapKit, with map/theme/style
/// selection, a scale and zoom buttons at the bottom (Cachebox `MapScale`, `ZoomButtons`). The caches of the open list (filtered like the list) and the waypoints
/// of the selected cache are drawn on the map; tapping a cache opens its info bubble. The map centers on the cache
/// when it is selected or shown with "Auf der Karte" (Cachebox `MapView.setSelectedCache`). Map, theme, style,
/// position and zoom of the last session come back on the next launch.
///
/// Maps (`*.map`) and external themes (`*.xml` in sub-folders) are taken from the `BundledMaps`
/// folder of the app bundle (`App/BundledMaps`, not in git) and from the downloads (`MapLibrary`).
struct ContentView: View {
    @Environment(AppState.self) private var state
    /// Additional waypoints of the selected cache.
    @State private var waypoints: [Waypoint] = []
    /// GPS/Free button (Cachebox `btnMapState`), kept across launches.
    @State private var mapState = MapState.saved
    @State private var viewport = MapViewport()
    /// Safe area of the map (the slider is above it and the main buttons are below it, so mostly none).
    @State private var safeInsets = EdgeInsets()

    private var model: MapModel { state.map }

    var body: some View {
        ZStack {
            if let renderer = model.renderer {
                MapsforgeMapView(renderer: renderer, center: model.center, mapScale: model.scale,
                                 markers: markers,
                                 location: state.location, tracks: state.tracks, target: state.target?.coordinate,
                                 followsPosition: mapState == .gps, alignsToHeading: model.alignsToCompass,
                                 chromeInsets: chromeInsets,
                                 onSelect: { state.select($0, show: .map, onMap: true) },
                                 onShowDetails: { state.select($0) },
                                 onSelectWaypoint: { state.selectWaypoint($0) },
                                 onSelectParking: { state.selectParking() },
                                 onCameraChange: { model.cameraChanged($0) },
                                 onCenterChange: {
                                     viewport.center = $0
                                     model.visibleCenter = $0
                                 },
                                 onUserPan: { mapState = .free },
                                 onPositionChange: { here in
                                     // walking off the map in GPS mode: change to a map that covers the position
                                     if mapState == .gps { model.follow(here) }
                                 },
                                 onPositionArrow: showOwnPosition,
                                 onTargetArrow: showSelectedCache)
                .ignoresSafeArea()
            } else {
                ContentUnavailableView("Karte nicht geladen", systemImage: "map",
                                       description: Text(model.error ?? "Lade Karte …"))
            }
        }
        .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { safeInsets = $0 }
        .overlay(alignment: .top) { controls }
        .overlay(alignment: .top) {
            if let notice = model.notice {
                Text(notice)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    .padding(.top, MapLayout.panelHeight + 2 * MapLayout.margin)   // under the info panel
                    .padding(.horizontal, 64)   // keep the buttons free
                    .transition(.opacity)
            }
        }
        .animation(.default, value: model.notice)
        .task { await model.reload() }
        .onAppear { state.location.start() }
        // pick up maps and themes downloaded meanwhile (the view stays alive behind the other views)
        .onChange(of: state.view == .map) { if state.view == .map { model.refreshSources() } }
        .onChange(of: state.mapLibrary.revision) { model.refreshSources() }
        // a changed selection (map menu or the menu of the navigation button) reloads the map
        .onChange(of: model.selectedMap) { Task { await model.reload(recenter: true) } }
        .onChange(of: model.selectedTheme) {
            model.selectedStyle = nil
            model.overlays = [:]
            Task { await model.reload() }
        }
        .onChange(of: model.selectedStyle) { Task { await model.reload() } }
        .onChange(of: model.overlays) { Task { await model.reload() } }
        .onChange(of: state.mapFocus, initial: true) {
            guard let focus = state.mapFocus else { return }
            if mapState == .gps {
                // Cachebox keeps a map in GPS mode at the own position when the selection changes
                guard focus.isExplicit else { return }
                mapState = .free
            }
            model.focus(on: focus.coordinate, zoom: focus.zoom)
        }
        .onChange(of: mapState) { mapState.save() }
        // without location access there is nothing to follow
        .onChange(of: state.location.isDenied, initial: true) {
            if state.location.isDenied, mapState == .gps { mapState = .free }
        }
        .task(id: waypointKey) { await loadWaypoints() }
        .task(id: model.notice) {
            guard model.notice != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { model.notice = nil }
        }
    }

    /// Info panel at the top, GPS/Free button to its right and the map menu below the button (Cachebox
    /// `MapView.requestLayout`: info panel and toggle button in the top corners).
    private var controls: some View {
        HStack(alignment: .top, spacing: MapLayout.margin) {
            MapInfoPanel(location: state.location, viewport: viewport, target: state.target?.coordinate,
                         state: mapState)
                .layoutPriority(1)
            Spacer(minLength: 0)
            VStack(spacing: MapLayout.margin) {
                MapStateButton(state: mapState, action: showOwnPosition)
                MapMenu()
            }
        }
        .padding(.horizontal, MapLayout.margin)
        .padding(.top, MapLayout.margin)
        .environment(\.colorScheme, .light)   // the Cachebox colors are light, also in dark mode
    }

    /// Area of the map covered by the SwiftUI controls, for the edge arrows, compass, scale and zoom buttons.
    private var chromeInsets: UIEdgeInsets {
        UIEdgeInsets(top: safeInsets.top + MapLayout.panelHeight + 2 * MapLayout.margin,
                     left: safeInsets.leading,
                     bottom: safeInsets.bottom,
                     right: safeInsets.trailing)
    }

    /// GPS/Free button and the edge arrow of the own position: the map jumps to the own position and follows it
    /// (Cachebox: the button goes to GPS, `setMapState` centers on `Locator.getMyPosition`).
    private func showOwnPosition() {
        let location = state.location
        if location.isDenied {
            model.notice = "Kein Zugriff auf den Standort. Erlauben unter Einstellungen › iCacheBox › Standort."
            return
        }
        location.start()
        mapState = .gps
        if let here = location.coordinate {
            model.focus(on: here)
        } else {
            model.notice = "Warte auf den Standort …"
        }
    }

    /// Edge arrow of the target: the map goes there (Cachebox `MapView` click on `targetArrow`).
    private func showSelectedCache() {
        guard let target = state.target?.coordinate else { return }
        mapState = .free
        model.focus(on: target)
    }

    /// The caches of the list as filtered there (Cachebox draws the filtered `CacheList`), each at its target
    /// (corrected coordinates, else a final with coordinates), plus the selected cache even if the filter hides it,
    /// the waypoints of the selected cache that have coordinates and the parking place.
    private var markers: [MapMarker] {
        let selected = state.selectedCache?.code
        // Whose caches get the "own" look: the name of whichever sign-in there is - the official interface
        // if it ever gets a key, otherwise the one on the website (as `MoreView.accountStatus` does). Asking
        // only the official account meant no cache was ever marked, because there is no key.
        let own: String? = switch state.account.status {
        case .signedIn(let username, _): username.lowercased()
        case .signedOut: state.web.username?.lowercased()
        }
        var markers = state.lists.rows.map { row in
            MapMarker.cache(row.cache, isSelected: row.cache.code == selected,
                            isOwn: own != nil && row.cache.owner.lowercased() == own)
        }
        if let cache = state.selectedCache, !markers.contains(where: { $0.id == cache.code }) {
            markers.append(.cache(cache, isSelected: true, isOwn: own != nil && cache.owner.lowercased() == own))
        }
        let targetCode = state.selectedWaypoint?.code
        for waypoint in waypoints where waypoint.cacheCode == selected {
            if let coordinate = waypoint.coordinate {
                markers.append(.waypoint(waypoint, at: coordinate, isTarget: waypoint.code == targetCode))
            }
        }
        // "Mein Parkplatz" (Cachebox draws its pseudo cache in the list of caches)
        if let parking = state.parking.coordinate {
            markers.append(.parking(at: parking, isTarget: state.targetsParking))
        }
        return markers
    }

    /// Reloads the waypoints for another cache, another list and after an import.
    private var waypointKey: [String?] {
        [state.selectedCache?.code, state.lists.currentName, state.lists.current?.lastImport?.description,
         String(state.waypointRevision)]
    }

    private func loadWaypoints() async {
        guard let code = state.selectedCache?.code, let name = state.lists.currentName else {
            waypoints = []
            return
        }
        let url = state.lists.store.url(of: name)
        waypoints = await Task.detached(priority: .userInitiated) {
            (try? CacheDatabase(url: url, userDataURL: CacheListModel.userDataURL).waypoints(cacheCode: code)) ?? []
        }.value
    }
}

/// Map, theme, style and overlay selection; the same entries as the menu of the navigation button on the map
/// (`AppState.mapEntries`). `ContentView` reloads the map when the selection changes.
struct MapMenu: View {
    @Environment(AppState.self) private var state

    var body: some View {
        CacheboxMenuButton {
            ViewContextMenu(title: "Karte", entries: state.mapEntries)
        } label: {
            Image(systemName: "square.3.layers.3d")
                .font(.title3)
                .frame(width: MapLayout.menuSize, height: MapLayout.menuSize)
                .background(.regularMaterial, in: Circle())
        }
        .accessibilityLabel("Karte und Design")
    }
}

struct ThemeChoice: Hashable, Identifiable {
    enum Source: Hashable {
        case builtIn(String)
        case file(URL)
    }
    let name: String
    let source: Source
    var id: Self { self }
}

@MainActor
@Observable
final class MapModel {
    var renderer: TileRenderer?
    var error: String?

    private(set) var maps: [URL] = []
    private(set) var themes: [ThemeChoice] = []
    var selectedMap: URL?
    var selectedTheme: ThemeChoice
    var selectedStyle: String?
    var overlays: [String: Bool] = [:]
    private(set) var styleMenu: RenderThemeStyleMenu?
    /// Map file of the current renderer (the selection may already point to the next one).
    private(set) var loadedMap: URL?
    private(set) var center = MapCenterRequest(latitude: 53.0758, longitude: 8.8072, resetZoom: true)
    /// Centre of the visible map, for "WP vom Kartenmittelpunkt"; not observed, it changes while panning.
    @ObservationIgnored var visibleCenter: Coordinate?
    /// Short message over the map, e.g. when no map covers the selected cache; hidden after a few seconds.
    var notice: String?
    /// The map turns with the heading, so that the direction the user looks or moves points up (Cachebox
    /// `MapViewBase.setAlignToCompass`, setting `MapNorthOriented` inverted, default off).
    var alignsToCompass = UserDefaults.standard.bool(forKey: Keys.alignToCompass) {
        didSet { UserDefaults.standard.set(alignsToCompass, forKey: Keys.alignToCompass) }
    }
    /// Everything the renderer draws is shown this much bigger (mapsforge `DisplayModel.userScaleFactor`;
    /// Mehr › Einstellungen › Karte, not a Cachebox setting).
    var scale = MapScale.saved {
        didSet { scale.save() }
    }

    let language = Locale.current.language.languageCode?.identifier ?? "en"
    private var generation = 0
    /// `BundledMaps` and the download folders; maps and themes are remembered by their path inside them, because
    /// the app's folders move with every install.
    private var sourceFolders: [URL] = []
    /// Position and zoom of the last session, used by the first load if the map shows that place.
    private var savedCamera = MapCamera.saved
    private var savedCameraMap = UserDefaults.standard.string(forKey: Keys.map)
    /// Area of each map file, read from its header, and the file's date then (a re-imported map has a new one).
    private var bounds: [URL: BoundingBox] = [:]
    private var boundsStamp: [URL: Date] = [:]
    /// Date of the map file the renderer was built from; a newer file under the same name is loaded again.
    private var loadedStamp: Date?
    /// Last place asked for with `focus(on:)` (the selected cache); a map chosen later starts there if it covers it.
    private var focusTarget: LatLong?
    /// A place asked for while no map was loaded or another one was loading; that load starts there.
    private var pendingFocus: LatLong?

    private static let builtInThemes = [ThemeChoice(name: "Default", source: .builtIn("default")),
                                        ThemeChoice(name: "Osmarender", source: .builtIn("osmarender"))]

    private enum Keys {
        static let map = "map.file"
        static let theme = "map.theme"
        static let style = "map.style"
        static let overlays = "map.overlays"
        static let alignToCompass = "map.alignToCompass"
    }

    /// Starts with the map, theme, style and overlays of the last session (Cachebox `currentMapLayer`, theme and
    /// style settings), else with the Bremen test map or the first map.
    init() {
        selectedTheme = Self.builtInThemes[0]
        refreshSources()
        let defaults = UserDefaults.standard
        let lastMap = defaults.string(forKey: Keys.map).flatMap { key in maps.first { sourceKey($0) == key } }
        selectedMap = lastMap ?? maps.first { $0.lastPathComponent.hasPrefix("bremen") } ?? maps.first
        if let key = defaults.string(forKey: Keys.theme), let theme = themes.first(where: { themeKey($0) == key }) {
            selectedTheme = theme
            selectedStyle = defaults.string(forKey: Keys.style)
            overlays = defaults.data(forKey: Keys.overlays)
                .flatMap { try? JSONDecoder().decode([String: Bool].self, from: $0) } ?? [:]
        }
    }

    /// Path of a map or theme file inside its source folder, e.g. `Elevate/Elevate.xml`.
    private func sourceKey(_ url: URL) -> String {
        let path = url.resolvingSymlinksInPath().path
        for folder in sourceFolders {
            let prefix = folder.resolvingSymlinksInPath().path + "/"
            if path.hasPrefix(prefix) { return String(path.dropFirst(prefix.count)) }
        }
        return url.lastPathComponent
    }

    private func themeKey(_ theme: ThemeChoice) -> String {
        switch theme.source {
        case .builtIn(let name): "builtin:" + name
        case .file(let url): "file:" + sourceKey(url)
        }
    }

    /// GPS mode: when the own position leaves the shown map and another map covers it, that map is loaded.
    func follow(_ coordinate: Coordinate) {
        let point = LatLong(latitude: coordinate.latitude, longitude: coordinate.longitude)
        guard renderer != nil, let loadedMap, loadedMap == selectedMap, bounds[loadedMap]?.contains(point) == false,
              maps.contains(where: { bounds[$0]?.contains(point) == true }) else { return }
        focus(on: coordinate)
    }

    /// Remembers where the map is for the next launch.
    func cameraChanged(_ camera: MapCamera) {
        guard renderer != nil else { return }
        camera.save()
    }

    /// Scans `BundledMaps` and the download folders for maps and themes. A selection whose file is gone
    /// (deleted download) falls back to the first map or the default theme.
    func refreshSources() {
        let fm = FileManager.default
        var folders = [MapLibrary.mapsFolder, MapLibrary.themesFolder]
        if let bundled = Bundle.main.url(forResource: "BundledMaps", withExtension: nil) { folders.insert(bundled, at: 0) }
        sourceFolders = folders
        let files = folders.flatMap {
            fm.enumerator(at: $0, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)?.allObjects as? [URL] ?? []
        }
        func byName(_ a: URL, _ b: URL) -> Bool {
            a.lastPathComponent.localizedStandardCompare(b.lastPathComponent) == .orderedAscending
        }
        maps = files.filter { $0.pathExtension == "map" }.sorted(by: byName)
        for map in maps where bounds[map] == nil || boundsStamp[map] != Self.modified(map) {
            bounds[map] = (try? MapFile(url: map))?.boundingBox   // reads only the header
            boundsStamp[map] = Self.modified(map)
        }
        themes = Self.builtInThemes + files.filter { $0.pathExtension == "xml" }.sorted(by: byName)
            .map { ThemeChoice(name: $0.deletingPathExtension().lastPathComponent, source: .file($0)) }

        if selectedMap.map({ !maps.contains($0) }) ?? true { selectedMap = maps.first }
        if !themes.contains(selectedTheme) { selectedTheme = themes[0] }
        if maps.isEmpty { error = "Keine Karte vorhanden. Karten gibt es unter Mehr → Karten und Themes." }
        // the shown map was replaced by an import under the same name
        if renderer != nil, let loadedMap, loadedMap == selectedMap, loadedStamp != Self.modified(loadedMap) {
            Task { await reload() }
        }
    }

    private static func modified(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    /// Shows what a file import brought: its first map and its first theme (paths relative to `Documents`,
    /// `Maps/x.map` and `Themes/x`).
    func use(maps importedMaps: [String], themes importedThemes: [String]) {
        refreshSources()
        if let path = importedMaps.first {
            let key = String(path.dropFirst("Maps/".count))
            if let map = maps.first(where: { sourceKey($0) == key }) { selectedMap = map }
        }
        if let path = importedThemes.first {
            let folder = String(path.dropFirst("Themes/".count)) + "/"
            if let theme = themes.first(where: {
                if case .file(let url) = $0.source { sourceKey(url).hasPrefix(folder) } else { false }
            }) { selectedTheme = theme }
        }
    }

    /// Freizeitkarte maps need their own design; Cachebox detects them by "FZK" in the map comment
    /// (`MapsForgeLayer.prepareLayer`).
    private var freizeitkarteTheme: ThemeChoice? {
        let candidates = themes.filter {
            guard case .file(let url) = $0.source else { return false }
            let name = url.deletingPathExtension().lastPathComponent.lowercased()
            return name.hasPrefix("freizeitkarte") || name.hasPrefix("fzk")
        }
        return candidates.first { $0.name == "freizeitkarte-v5" } ?? candidates.first
    }

    /// Centers the map on a place (the selected cache). If the chosen map does not cover it, another map that does
    /// is chosen; if none does, the map still moves there (the marker shows the place) and says that a map is missing.
    func focus(on coordinate: Coordinate, zoom: Double? = nil) {
        let point = LatLong(latitude: coordinate.latitude, longitude: coordinate.longitude)
        focusTarget = point
        let covers = { (map: URL) in self.bounds[map]?.contains(point) == true }
        let covering = selectedMap.flatMap { covers($0) ? $0 : nil } ?? maps.first(where: covers)
        notice = covering == nil && !maps.isEmpty
            ? "Keine Karte für diesen Ort. Karten gibt es unter Mehr › Karten und Themes." : nil
        if let covering, covering != selectedMap {
            pendingFocus = point
            selectedMap = covering   // MapMenu reloads the map, which then starts at the place
        } else if renderer == nil || loadedMap != selectedMap {
            pendingFocus = point     // the first or the running load starts there
        } else {
            center = MapCenterRequest(latitude: point.latitude, longitude: point.longitude, resetZoom: false, zoom: zoom)
        }
    }

    func overlayBinding(_ overlay: RenderThemeStyleLayer) -> Binding<Bool> {
        Binding(get: { self.overlays[overlay.id] ?? overlay.isEnabled },
                set: { self.overlays[overlay.id] = $0 })
    }

    /// Opens map and theme off the main thread and swaps in a new renderer.
    func reload(recenter: Bool = false) async {
        guard let mapURL = selectedMap else { return }
        generation += 1
        let current = generation
        let (theme, style, overlays, language) = (selectedTheme, selectedStyle, overlays, language)
        let stamp = Self.modified(mapURL)
        let result = await Task.detached(priority: .userInitiated) { () -> Result<(TileRenderer, MapFile), Error> in
            Result {
                let map = try MapFile(url: mapURL, language: language)
                let renderTheme: RenderTheme
                switch theme.source {
                case .builtIn(let name):
                    renderTheme = try RenderTheme.builtIn(name)
                case .file(let url):
                    renderTheme = try RenderTheme.load(url: url, menuCallback: { $0.categories(style: style, overlays: overlays) })
                }
                return (TileRenderer(mapFile: map, theme: renderTheme), map)
            }
        }.value
        guard current == generation else { return }   // a newer selection is already loading
        switch result {
        case .success(let (renderer, map)):
            if recenter || self.renderer == nil, map.info.comment?.contains("FZK") == true,
               case .builtIn = selectedTheme.source, let theme = freizeitkarteTheme {
                selectedTheme = theme   // MapMenu reloads with the matching design
            }
            let restored = self.renderer == nil && pendingFocus == nil ? savedCamera.flatMap { camera in
                // the position of the last session, if it was on this map or this map covers it
                savedCameraMap == sourceKey(mapURL)
                    || map.boundingBox.contains(LatLong(latitude: camera.latitude, longitude: camera.longitude))
                    ? camera : nil
            } : nil
            savedCamera = nil
            if let restored {
                center = MapCenterRequest(latitude: restored.latitude, longitude: restored.longitude,
                                          resetZoom: false, zoom: restored.zoom)
            } else if recenter || self.renderer == nil || pendingFocus != nil {
                // a place asked for meanwhile; the selected cache if the map covers it; else Bremen market square
                // for the test map, otherwise the map's own start position
                let start = if let pending = pendingFocus {
                    pending
                } else if let target = focusTarget, map.boundingBox.contains(target) {
                    target
                } else if mapURL.lastPathComponent.hasPrefix("bremen") {
                    LatLong(latitude: 53.0758, longitude: 8.8072)
                } else {
                    map.startPosition
                }
                center = MapCenterRequest(latitude: start.latitude, longitude: start.longitude, resetZoom: true)
            }
            pendingFocus = nil
            styleMenu = renderer.theme.styleMenu
            if let menu = styleMenu, selectedStyle == nil { selectedStyle = menu.defaultValue }
            let defaults = UserDefaults.standard
            defaults.set(sourceKey(mapURL), forKey: Keys.map)
            defaults.set(themeKey(theme), forKey: Keys.theme)
            defaults.set(style ?? styleMenu?.defaultValue, forKey: Keys.style)
            defaults.set(try? JSONEncoder().encode(overlays), forKey: Keys.overlays)
            error = nil
            loadedMap = mapURL
            loadedStamp = stamp
            self.renderer = renderer
        case .failure(let e):
            error = "\(e)"
        }
    }
}
