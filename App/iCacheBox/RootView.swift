import CacheboxCore
import SwiftUI

/// Shows the welcome page on first launch, afterwards the views with the five main buttons below them.
struct RootView: View {
    @State private var state = AppState()
    @AppStorage(StorageKey.onboardingCompleted) private var onboardingCompleted = false

    var body: some View {
        Group {
            if onboardingCompleted {
                MainScreen()
            } else {
                WelcomeView { withAnimation { onboardingCompleted = true } }
            }
        }
        .tint(.cachebox)
        .environment(state)
        // GPX/ZIP opened with "Share › iCacheBox" from Files, Mail or Safari: import into the open list
        .onOpenURL { url in
            // only files are imported; icachebox:// belongs to the sign-in and is caught by
            // ASWebAuthenticationSession itself
            guard url.isFileURL else { return }
            let fromInbox = url.path.contains("/Inbox/")
            // a map, a ZIP with maps or a theme goes to the map folders; only the content tells it from a pocket query
            if [.map, .theme].contains(MapLibrary.kind(of: url)) {
                state.mapLibrary.importFiles([url], removeSource: fromInbox)
                return
            }
            // a GPX file with a track and no caches is a track: it goes to the track list, not to the caches
            if TrackGPXReader.looksLikeTrack(at: url) {
                Task { await state.tracks.importFiles([url], removeSource: fromInbox) }
                state.show(.tracks)
                return
            }
            state.lists.importFiles([url], into: state.lists.currentName, removeAfterImport: fromInbox)
            state.show(.cacheList)
        }
    }
}

/// The shown view above the row of main buttons (Cachebox `CB_TabView`). Each button's views are created when first
/// shown and then kept, like the tabs of a tab bar, so that the map keeps its place and the list its scroll position.
private struct MainScreen: View {
    @Environment(AppState.self) private var state
    @Environment(\.scenePhase) private var scenePhase
    /// Buttons whose views exist.
    @State private var created: Set<MainButton> = []
    /// The keyboard is up: the buttons hide behind it, as a tab bar does.
    @State private var keyboardShown = false

    var body: some View {
        @Bindable var details = state.details
        @Bindable var app = state
        VStack(spacing: 0) {
            // the selected cache and the quick buttons over every view (Cachebox `Slider`)
            CacheboxSlider {
                ZStack {
                    ForEach(MainButton.allCases) { button in
                        if created.contains(button) || state.view.button == button {
                            let isShown = state.view.button == button
                            page(button)
                                .opacity(isShown ? 1 : 0)
                                .allowsHitTesting(isShown)
                                .accessibilityHidden(!isShown)
                        }
                    }
                }
                .overlay(alignment: .top) {
                    VStack(spacing: 8) {
                        ImportStatusCard()
                            .animation(.default, value: state.lists.importStatus)
                        if !state.mapLibrary.importStatusShownInline {
                            MapImportStatusView(inline: false)
                                .animation(.default, value: state.mapLibrary.importStatus)
                        }
                    }
                }
            }
            if !keyboardShown {
                MainButtonBar()
                    .transition(.move(edge: .bottom))
            }
        }
        .onChange(of: state.view.button, initial: true) { created.insert(state.view.button) }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
            // a hardware keyboard only shows its small bar
            let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
            if (frame?.height ?? 0) > 120 { withAnimation(.easeOut(duration: 0.2)) { keyboardShown = true } }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.2)) { keyboardShown = false }
        }
        .task {
            // the approach notification needs the position, also before a view asked for it
            state.updateApproachWatching()
            // the tracks switched on are drawn from the start, not only once the track list has been opened
            Task { await state.tracks.reload() }
            // Cachebox `TrackRecorderStartup`
            if state.tracks.startsWithApp { state.startTrackRecording() }
            // the sign-in of the last launch: name from UserDefaults, numbers from the API
            Task { await state.account.restore() }
            Task { await state.web.restore() }
            // picture folders of drafts that are long gone (a draft deleted while the editor was open
            // leaves its photos behind)
            Task { await state.drafts.purgeImageFolders() }
            await state.openList(state.lists.currentName)
        }
        // details of the selected cache for the cache views, the compass and the menus; again after a change of the
        // selection or its flags and after an import
        .task(id: DetailsKey(cache: state.selectedCache, list: state.lists.currentName,
                             imported: state.lists.current?.lastImport, waypoints: state.waypointRevision)) {
            let list = state.lists.currentName.map { state.lists.store.url(of: $0) }
            await state.details.load(code: state.selectedCache?.code, list: list)
            // the chosen waypoint keeps its new coordinates, or goes when it was deleted; a cancelled load leaves
            // the old details standing, which would drop a waypoint that was just created
            if !Task.isCancelled { state.refreshSelectedWaypoint() }
        }
        // dialogs of the cache button, which can be opened from every view
        // the hint, encoded with ROT13 until the button decodes it (Cachebox `ShowHint`/`Hint`)
        .sheet(isPresented: $details.showHint) {
            HintView(hint: state.selectedDetails?.cache.hint ?? "")
        }
        .sheet(isPresented: $details.editingNote) {
            if let cache = state.selectedDetails?.cache {
                NoteEditor(code: cache.code, text: cache.note) { note in
                    state.details.noteChanged(note, code: cache.code)
                }
            }
        }
        // waypoint editor of the waypoint view and the map (Cachebox `EditWaypoint`)
        .sheet(item: $app.waypointEditor) { request in
            WaypointEditor(request: request) { waypoint in
                // a final out of the solver becomes the target, like in Cachebox (`setSelectedWaypoint`)
                if state.saveWaypoint(waypoint), request.selectsAfterSave { state.selectWaypoint(waypoint) }
            }
        }
        // projection and measuring from the waypoint menu (Cachebox `ProjectionCoordinate`, `MeasureCoordinate`)
        .sheet(item: $app.projection) { request in
            ProjectionEditor(request: request) { state.saveProjection($0) }
        }
        .sheet(item: $app.measuring) { _ in
            MeasureView(location: state.location) { state.saveMeasured($0) }
        }
        .alert("Wegpunkt löschen", isPresented: Binding(get: { state.waypointToDelete != nil },
                                                        set: { if !$0 { state.waypointToDelete = nil } }),
               presenting: state.waypointToDelete) { waypoint in
            Button("Löschen", role: .destructive) { state.deleteWaypoint(waypoint) }
            Button("Abbrechen", role: .cancel) {}
        } message: { waypoint in
            Text("Willst du diesen Wegpunkt wirklich löschen?\n\n\(waypoint.title.isEmpty ? waypoint.code : waypoint.title)")
        }
        .alert("Tracks", isPresented: Binding(get: { state.tracks.message != nil },
                                              set: { if !$0 { state.tracks.message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(state.tracks.message ?? "")
        }
        .alert("Wegpunkt", isPresented: Binding(get: { state.waypointError != nil },
                                                set: { if !$0 { state.waypointError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(state.waypointError ?? "")
        }
        // writing a log (Cachebox `EditDraft`), reachable from every view through the Werkzeuge button
        .sheet(item: $app.logEditor) { request in
            LogEditor(request: request, canPost: state.canUploadDrafts && request.draft.isGeocachingCom,
                      canUseFavoritePoint: state.web.isPremiumMember) { draft, mode in
                Task { await state.saveDraft(draft, mode: mode, isNew: request.isNew) }
            }
        }
        // the quick button of the slider (Cachebox `ShowQuickDraft`): write the log without opening the editor
        .confirmationDialog("Schnell-Entwurf", isPresented: Binding(
            get: { state.quickDraftRequest != nil },
            set: { if !$0 { state.quickDraftRequest = nil } }), presenting: state.quickDraftRequest) { request in
            ForEach(request.types, id: \.self) { type in
                Button(type.title) { state.quickDraft(type: type) }
            }
            Button("Abbrechen", role: .cancel) {}
        } message: { request in
            Text(request.cacheName)
        }
        .alert("Alle Entwürfe löschen", isPresented: $app.deleteAllDrafts) {
            Button("Löschen", role: .destructive) { Task { await state.drafts.deleteAll() } }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Willst du wirklich alle Entwürfe löschen? Nicht hochgeladene Logs sind dann weg.")
        }
        // "Mein Parkplatz" of the list and the "Sonstiges" button (Cachebox `ParkingMenu`)
        .sheet(isPresented: $app.showParking) {
            ParkingView()
                .presentationDetents([.height(330)])
                .presentationBackground(Color.cacheboxActivity)
        }
        .sheet(isPresented: $app.showMapDownload) {
            NavigationStack {
                MapDownloadView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Fertig") { state.showMapDownload = false }
                        }
                    }
            }
            .environment(\.colorScheme, .light)   // the page is in the Cachebox day skin
        }
        .onChange(of: scenePhase) {
            // iOS switches the torch off in the background
            if scenePhase == .active { state.isTorchOn = Torch.isOn }
        }
    }

    @ViewBuilder
    private func page(_ button: MainButton) -> some View {
        switch button {
        case .caches: CachesPage()
        case .cache: CacheDetailView()
        case .navigation: NavigationPage()
        case .tools: ToolsPage()
        case .misc: MoreView()
        }
    }

    private struct DetailsKey: Equatable {
        let cache: CacheSummary?
        let list: String?
        let imported: Date?
        let waypoints: Int
    }
}

/// Map and compass, the views of the navigation button. The map stays under the compass, so that it does not load
/// again when it comes back.
/// The list button shows either the cache list or the trackables (Cachebox: two views on button 1).
private struct CachesPage: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let trackables = state.view == .trackables
        ZStack {
            CacheListView()
                .opacity(trackables ? 0 : 1)
                .allowsHitTesting(!trackables)
                .accessibilityHidden(trackables)
            if trackables {
                TrackableListView()
            }
        }
    }
}

private struct ToolsPage: View {
    @Environment(AppState.self) private var state

    var body: some View {
        // both views stay, so that the drafts keep their place while the solver is shown
        let solver = state.view == .solver2
        ZStack {
            LogDraftsView()
                .opacity(solver ? 0 : 1)
                .allowsHitTesting(!solver)
                .accessibilityHidden(solver)
            if solver {
                Solver2View()
            }
        }
    }
}

private struct NavigationPage: View {
    @Environment(AppState.self) private var state

    var body: some View {
        let covered = state.view == .compass || state.view == .tracks
        ZStack {
            ContentView()
                .opacity(covered ? 0 : 1)
                .allowsHitTesting(!covered)
                .accessibilityHidden(covered)
            if state.view == .compass {
                CompassView()
            } else if state.view == .tracks {
                TracksView()
            }
        }
    }
}

#Preview { RootView() }
