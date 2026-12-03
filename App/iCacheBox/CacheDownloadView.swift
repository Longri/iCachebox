import CacheboxCore
import MapKit
import Observation
import SwiftUI

/// "Caches herunterladen" - the dialog Cachebox calls `ImportGCPosition` ("Import über Position"): a search
/// centre with the three buttons Vom GPS / Von Karte / Ort, radius, limit, name, owner, date of publication,
/// the target list and the three check boxes, and an Import button at the bottom.
///
/// Cachebox asks the official API for this (`GroundspeakAPI.searchGeoCaches`). There is no key for iOS, so the
/// search goes the same way as logs and pocket queries: the small interface the search page of geocaching.com
/// talks to itself (`GCCacheSearch`). It therefore sits behind the same switch and runs only on "Suchen".
///
/// Deviations from Cachebox: the place search uses `MKLocalSearch` instead of Nominatim; the date is picked
/// instead of typed; what comes back has no listing text, hint, waypoints or logs (the search does not carry
/// them) - "Logs aktualisieren" fetches those for a single cache as before.
struct CacheDownloadView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    @State private var model = CacheDownloadModel()
    @State private var editsCoordinate = false

    private static let controlHeight: CGFloat = 50

    var body: some View {
        ZStack {
            form
            if editsCoordinate {
                CoordinateEditor(coordinate: model.search.origin) { new in
                    model.setOrigin(new, source: .entered)
                    withAnimation(.easeOut(duration: 0.2)) { editsCoordinate = false }
                } onCancel: {
                    withAnimation(.easeOut(duration: 0.2)) { editsCoordinate = false }
                }
                .transition(.move(edge: .bottom))
                .zIndex(2)
            }
        }
        .environment(\.colorScheme, .light)   // Cachebox day skin
        .interactiveDismissDisabled(model.isRunning)
        .onAppear { model.prepare(state) }
    }

    // MARK: - Form

    private var form: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if let hint = blockedReason {
                        notice(hint)
                    }
                    coordinateButton
                    sourceButtons
                    if model.source == .place { placeSearch }
                    radiusLine
                    numberLine("Max. Caches", text: $model.limitText)
                    label("Titel").padding(.top, 6)
                    CacheboxTextField(text: $model.search.name, accessibilityLabel: "Titel")
                    label("Owner").padding(.top, 6)
                    CacheboxTextField(text: $model.search.owner, accessibilityLabel: "Owner")
                    publishedLine
                    label("Liste").padding(.top, 6)
                    CacheboxTextField(text: $model.listName, accessibilityLabel: "Liste")
                    checkBoxes
                    status
                }
                .padding(8)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
        .background(Color.cacheboxActivity.ignoresSafeArea())
    }

    /// Title bar like a Cachebox dialog (`dialog-title`).
    private var header: some View {
        Text("Caches herunterladen")
            .font(.headline)
            .foregroundStyle(Color.black)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Color.cacheboxFrame)
            .accessibilityAddTraits(.isHeader)
    }

    private var buttons: some View {
        HStack(spacing: 6) {
            Button {
                search()
            } label: {
                Text(model.isRunning ? "Läuft …" : "Suchen")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .disabled(model.isRunning || blockedReason != nil)
            Button {
                if model.isRunning { model.cancel() } else { dismiss() }
            } label: {
                Text(model.isRunning ? "Abbruch" : (model.result == nil ? "Abbruch" : "Fertig"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .font(.title3.weight(.semibold))
        .foregroundStyle(Color(white: 0.08))
        .buttonStyle(CacheboxButtonStyle())
        .frame(height: 56)
        .padding(8)
        .background(Color.cacheboxActivity)
    }

    // MARK: - Pieces

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(Color(white: 0.15))
            .padding(.leading, 4)
    }

    private func notice(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Color(red: 0.55, green: 0.1, blue: 0))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 4)
            .padding(.leading, 4)
    }

    /// Cachebox `CoordinateButton`: the centre of the search, a tap opens the coordinate input.
    private var coordinateButton: some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) { editsCoordinate = true }
        } label: {
            Text(model.search.origin.formatted)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Color(white: 0.08))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: Self.controlHeight)
        }
        .buttonStyle(CoordinateButtonStyle())
        .accessibilityLabel("Mittelpunkt der Suche")
        .accessibilityValue(model.search.origin.formatted)
    }

    /// Cachebox `tglBtnGPS` / `tglBtnMap` / `tglBtnWeb`.
    private var sourceButtons: some View {
        HStack(spacing: 6) {
            ForEach(CacheDownloadModel.Source.pickable, id: \.self) { source in
                Button {
                    model.choose(source, state: state)
                } label: {
                    CacheboxToggleLabel(title: source.title, isOn: model.source == source)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(CacheboxButtonStyle())
                .accessibilityAddTraits(model.source == source ? .isSelected : [])
            }
        }
        .frame(height: Self.controlHeight)
        .padding(.top, 4)
    }

    /// Not in Cachebox, which sends the typed place to Nominatim; here `MKLocalSearch` answers.
    private var placeSearch: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                CacheboxTextField(text: $model.placeQuery, accessibilityLabel: "Ort")
                Button {
                    model.searchPlace()
                } label: {
                    Text("Suchen")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(white: 0.08))
                        .frame(width: 92).frame(minHeight: Self.controlHeight)
                }
                .buttonStyle(CacheboxButtonStyle())
                .disabled(model.placeQuery.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            ForEach(Array(model.places.enumerated()), id: \.offset) { index, place in
                Button {
                    model.setOrigin(place.coordinate, source: .place)
                    model.places = []
                } label: {
                    Text(place.name)
                        .font(.subheadline)
                        .foregroundStyle(Color(white: 0.08))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 40)
                }
                .buttonStyle(.plain)
                .background { CacheboxRowBox(index: index, isSelected: false) }
            }
            if let message = model.placeMessage {
                Text(message).font(.footnote).foregroundStyle(Color(white: 0.3)).padding(.leading, 4)
            }
        }
        .padding(.top, 4)
    }

    /// Cachebox: label, field, unit, minus and plus.
    private var radiusLine: some View {
        VStack(alignment: .leading, spacing: 4) {
            label("Radius").padding(.top, 6)
            HStack(spacing: 6) {
                CacheboxTextField(text: $model.radiusText, keyboard: .numberPad, accessibilityLabel: "Radius")
                Text("km")
                    .font(.subheadline)
                    .foregroundStyle(Color(white: 0.15))
                Button { model.stepRadius(-1) } label: { stepLabel("−") }
                    .buttonStyle(CacheboxButtonStyle())
                    .accessibilityLabel("Radius verkleinern")
                Button { model.stepRadius(1) } label: { stepLabel("+") }
                    .buttonStyle(CacheboxButtonStyle())
                    .accessibilityLabel("Radius vergrößern")
            }
            .frame(minHeight: Self.controlHeight)
        }
    }

    private func stepLabel(_ text: String) -> some View {
        Text(text)
            .font(.title2.weight(.bold))
            .foregroundStyle(Color(white: 0.08))
            .frame(width: 56).frame(minHeight: Self.controlHeight)
    }

    private func numberLine(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            label(title).padding(.top, 6)
            CacheboxTextField(text: text, keyboard: .numberPad, accessibilityLabel: title)
        }
    }

    /// Cachebox `btnBeforeAfterEqual`: a tap cycles X → <= → = → >=.
    private var publishedLine: some View {
        VStack(alignment: .leading, spacing: 4) {
            label("veröffentlicht").padding(.top, 6)
            HStack(spacing: 6) {
                Button {
                    model.cyclePlaced()
                } label: {
                    Text(model.search.placedComparison.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Color(white: 0.08))
                        .frame(width: 72).frame(minHeight: Self.controlHeight)
                }
                .buttonStyle(CacheboxButtonStyle())
                .accessibilityLabel("Vergleich des Veröffentlichungsdatums")
                .accessibilityValue(model.search.placedComparison.rawValue)
                DatePicker("Datum", selection: $model.search.placed, displayedComponents: .date)
                    .labelsHidden()
                    .disabled(model.search.placedComparison == .any)
                    .opacity(model.search.placedComparison == .any ? 0.4 : 1)
                Spacer(minLength: 0)
            }
            .frame(minHeight: Self.controlHeight)
        }
    }

    private var checkBoxes: some View {
        VStack(spacing: 4) {
            checkBox("Nur verfügbare", isOn: $model.search.onlyAvailable, note: nil)
            checkBox("Keine eigenen", isOn: $model.search.excludeOwn, note: premiumNote)
            checkBox("Keine Funde", isOn: $model.search.excludeFound, note: premiumNote)
        }
        .padding(.top, 8)
    }

    private var premiumNote: String? {
        state.web.isPremiumMember ? nil : "nur für Premium-Mitglieder"
    }

    private func checkBox(_ title: String, isOn: Binding<Bool>, note: String?) -> some View {
        HStack(spacing: 8) {
            CacheboxCheckBox(isOn: isOn).frame(width: 56)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.subheadline).foregroundStyle(Color(white: 0.15))
                if let note {
                    Text(note).font(.caption2).foregroundStyle(Color(white: 0.4))
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var status: some View {
        if let error = model.error {
            notice(error)
        } else if model.isRunning {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(model.found == 0 ? "Suche läuft …" : "\(model.found) Caches gefunden …")
                    .font(.footnote)
                    .foregroundStyle(Color(white: 0.2))
            }
            .padding(.top, 8)
            .padding(.leading, 4)
        } else if let result = model.result {
            Text(result)
                .font(.footnote)
                .foregroundStyle(Color(white: 0.2))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .padding(.leading, 4)
        }
    }

    /// Why the Import button is off: the switch, the sign-in or a missing position.
    private var blockedReason: String? {
        if !state.web.isEnabled {
            "Der Zugriff auf geocaching.com ist ausgeschaltet. In Mehr › Einstellungen lässt er sich "
                + "einschalten."
        } else if !state.web.isSignedIn {
            "Dafür musst du bei geocaching.com angemeldet sein (Mehr › Geocaching-Konto)."
        } else {
            nil
        }
    }

    private func search() {
        Task { await model.run(state) }
    }
}

// MARK: - Model

/// Holds what the dialog was filled with and runs the search.
@MainActor
@Observable
final class CacheDownloadModel {
    /// Where the centre of the search comes from (Cachebox `searchState`).
    enum Source: Hashable {
        case gps, map, place, entered

        static let pickable: [Source] = [.gps, .map, .place]

        var title: String {
            switch self {
            case .gps: "Vom GPS"
            case .map: "Von Karte"
            case .place: "Ort"
            case .entered: "Eingabe"
            }
        }
    }

    struct Place: Hashable {
        var name: String
        var coordinate: Coordinate
    }

    private enum Key {
        static let radius = "download.radius"
        static let limit = "download.limit"
        static let onlyAvailable = "download.onlyAvailable"
        static let excludeOwn = "download.excludeOwn"
        static let excludeFound = "download.excludeFound"
    }

    var search = GCCacheSearch(origin: Coordinate(latitude: 0, longitude: 0))
    var source: Source = .gps
    var listName = ""
    var radiusText = "20"
    var limitText = "50"
    var placeQuery = ""
    var places: [Place] = []
    var placeMessage: String?
    private(set) var isRunning = false
    private(set) var found = 0
    private(set) var result: String?
    private(set) var error: String?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var prepared = false

    /// Fills the dialog as Cachebox does: the map centre if the map is the view we came from, else the own
    /// position; radius, limit and the check boxes as they were left last time.
    func prepare(_ state: AppState) {
        guard !prepared else { return }
        prepared = true
        let defaults = UserDefaults.standard
        let radius = defaults.object(forKey: Key.radius) as? Int ?? 20
        let limit = defaults.object(forKey: Key.limit) as? Int ?? 50
        radiusText = String(radius)
        limitText = String(limit)
        search.radius = Double(radius) * 1000
        search.limit = limit
        search.onlyAvailable = defaults.object(forKey: Key.onlyAvailable) as? Bool ?? true
        search.excludeOwn = defaults.bool(forKey: Key.excludeOwn)
        search.excludeFound = defaults.bool(forKey: Key.excludeFound)
        listName = state.lists.currentName ?? "GC-Suche"
        if state.view == .map, let center = state.map.visibleCenter {
            source = .map
            search.origin = center
        } else if let here = state.location.coordinate {
            source = .gps
            search.origin = here
        } else if let center = state.map.visibleCenter {
            source = .map
            search.origin = center
        } else if let cache = state.selectedCache {
            source = .entered
            search.origin = cache.target
        }
    }

    func choose(_ source: Source, state: AppState) {
        switch source {
        case .gps:
            if let here = state.location.coordinate {
                setOrigin(here, source: .gps)
            } else {
                error = "Noch keine GPS-Position."
            }
        case .map:
            if let center = state.map.visibleCenter {
                setOrigin(center, source: .map)
            } else {
                error = "Die Karte war noch nicht offen."
            }
        case .place, .entered:
            self.source = source
        }
    }

    func setOrigin(_ coordinate: Coordinate, source: Source) {
        search.origin = coordinate
        self.source = source
        error = nil
    }

    func stepRadius(_ direction: Int) {
        let value = max(1, min(100, (Int(radiusText) ?? 20) + direction))
        radiusText = String(value)
    }

    func cyclePlaced() {
        let order = GCCacheSearch.PlacedComparison.allCases
        let index = order.firstIndex(of: search.placedComparison) ?? 0
        search.placedComparison = order[(index + 1) % order.count]
    }

    /// Cachebox sends the typed place to Nominatim; `MKLocalSearch` is the iOS way and needs no third party.
    func searchPlace() {
        let text = placeQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        placeMessage = "Wird gesucht …"
        places = []
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        Task {
            do {
                let response = try await MKLocalSearch(request: request).start()
                places = response.mapItems.prefix(8).map { item in
                    Place(name: Self.name(of: item),
                          coordinate: Coordinate(latitude: item.placemark.coordinate.latitude,
                                                 longitude: item.placemark.coordinate.longitude))
                }
                placeMessage = places.isEmpty ? "Nichts gefunden." : nil
            } catch {
                places = []
                placeMessage = "Die Ortssuche hat nicht geantwortet."
            }
        }
    }

    private static func name(of item: MKMapItem) -> String {
        let placemark = item.placemark
        let parts = [item.name, placemark.locality, placemark.administrativeArea, placemark.country]
        return parts.compactMap { $0 }.reduce(into: [String]()) { result, part in
            if !result.contains(part) { result.append(part) }
        }.joined(separator: ", ")
    }

    func cancel() {
        task?.cancel()
    }

    /// Searches and writes what came back into the list.
    func run(_ state: AppState) async {
        guard !isRunning else { return }
        error = nil
        result = nil
        found = 0
        let radius = max(1, min(100, Int(radiusText) ?? 20))
        let limit = max(1, min(1000, Int(limitText) ?? 50))
        radiusText = String(radius)
        limitText = String(limit)
        search.radius = Double(radius) * 1000
        search.limit = limit
        let defaults = UserDefaults.standard
        defaults.set(radius, forKey: Key.radius)
        defaults.set(limit, forKey: Key.limit)
        defaults.set(search.onlyAvailable, forKey: Key.onlyAvailable)
        defaults.set(search.excludeOwn, forKey: Key.excludeOwn)
        defaults.set(search.excludeFound, forKey: Key.excludeFound)

        guard search.origin.isValid else {
            error = "Der Mittelpunkt der Suche fehlt."
            return
        }
        isRunning = true
        let web = state.web
        let query = search
        let list = listName.trimmingCharacters(in: .whitespaces)
        task = Task {
            do {
                try web.check()
                let outcome = try await web.provider.search(query) { [weak self] count in
                    Task { @MainActor in self?.found = count }
                }
                if Task.isCancelled && outcome.caches.isEmpty {
                    isRunning = false
                    return
                }
                var caches = outcome.caches
                for index in caches.indices { caches[index].gpxFile = "geocaching.com" }
                let written = await state.lists.importCaches(caches, into: list.isEmpty ? nil : list)
                result = Self.summary(outcome, written: written, radius: radius)
            } catch {
                self.error = error.localizedDescription
                web.handle(error)
            }
            isRunning = false
        }
        await task?.value
    }

    private static func summary(_ outcome: GCWebProvider.SearchOutcome, written: GPXImportResult,
                                radius: Int) -> String {
        var first = "\(written.caches) Caches geladen, \(written.newCaches) neu"
        if written.updatedCaches > 0 { first += ", \(written.updatedCaches) aktualisiert" }
        var parts = [first]
        if outcome.premiumOnly > 0 {
            parts.append("\(outcome.premiumOnly) nur für Premium-Mitglieder (ohne Koordinaten) übersprungen")
        }
        if outcome.reachedLimit {
            parts.append("Die Obergrenze ist erreicht – geocaching.com hat \(outcome.total) Treffer")
        } else if outcome.reachedRadius {
            parts.append("Weiter als \(radius) km draußen wurde nicht geladen")
        }
        parts.append("Beschreibung, Hinweis und Wegpunkte holt „Logs aktualisieren“ beim einzelnen Cache.")
        return parts.joined(separator: ". ")
    }
}
